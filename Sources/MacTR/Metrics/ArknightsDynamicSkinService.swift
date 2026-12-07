// ArknightsDynamicSkinService.swift — Official Hypergryph Arknights "干员动态集录" Catalog & AVPlayer Frame Streamer
//
// Fetches the complete official dynamic skin catalog from:
//   https://ak.hypergryph.com/api/archive/dynComp?page=1..N
// Caches the catalog JSON in ~/Library/Caches/com.funtr.akskins/catalog.json,
// streams native 1920x1080 MP4 / HLS (m3u8) actions via AVPlayer + AVPlayerItemVideoOutput
// (with zero ffmpeg dependency and hardware-accelerated VideoToolbox decoding),
// and also downloads/caches the 1920x1080 official still illustration as instant fallback while buffering.
//
// @author liuyuxiang

import AVFoundation
import CoreGraphics
import CoreImage
import CoreVideo
import Foundation

struct ArknightsOfficialAction: Codable, Hashable, Sendable {
    let name: String
    let url: String
    let duration: Double
}

struct ArknightsOfficialSkin: Codable, Identifiable, Hashable, Sendable {
    let cid: String
    let name: String
    let charName: String
    let codename: String
    let suitName: String
    /// 0 = 限定精二动态立绘 (E2-DYN), 1 = 动态时装 (L2D)
    let type: Int
    let illustURL: String
    let portraitURL: String
    let displayTime: String
    let actions: [ArknightsOfficialAction]

    var id: String { cid }
    var isCostume: Bool { type == 1 }
    var badgeLabel: String { type == 1 ? "L2D 时装" : "限定动态" }

    var displayTitle: String {
        if !charName.isEmpty && !suitName.isEmpty {
            return "\(charName) · \(suitName)"
        }
        return name.replacingOccurrences(of: "\t", with: " ")
    }

    /// Preferred default action: "标准动作" or first available action.
    var primaryAction: ArknightsOfficialAction? {
        actions.first(where: { $0.name.contains("标准") }) ?? actions.first
    }
}

final class ArknightsDynamicSkinService: @unchecked Sendable {
    static let shared = ArknightsDynamicSkinService()

    private let lock = NSLock()
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private let cacheDir: URL
    private let catalogCacheURL: URL

    private var _catalog: [ArknightsOfficialSkin] = []
    private var _isLoadingCatalog = false
    private var _catalogLoadedFromNetwork = false
    private var _lastCatalogError: String?

    // Active video playback state (only 1 AVPlayer alive at a time to keep memory & CPU tiny)
    private var player: AVPlayer?
    private var playerItem: AVPlayerItem?
    private var videoOutput: AVPlayerItemVideoOutput?
    private var loopObserver: NSObjectProtocol?
    private var currentSkinCID: String?
    private var currentActionURL: String?
    private var currentVideoFrame: CGImage?
    private var currentVideoReady = false
    private var lastFrameExtractTime: Double = 0

    // Cached still illustrations (at most 6 in RAM) + disk cache
    private var stillCache: [String: CGImage] = [:]
    private var stillInFlight: Set<String> = []

    /// Notification posted on main thread whenever catalog finishes loading so SettingsView refreshes.
    static let catalogDidUpdateNotification = Notification.Name("FunTR.ArknightsOfficialCatalogDidUpdate")

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        cacheDir = caches.appendingPathComponent("com.funtr.akskins", isDirectory: true)
        catalogCacheURL = cacheDir.appendingPathComponent("catalog_v1.json")
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        loadCatalogFromDisk()
    }

    // MARK: - Catalog Access

    var catalog: [ArknightsOfficialSkin] {
        lock.lock()
        defer { lock.unlock() }
        return _catalog
    }

    var isLoadingCatalog: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isLoadingCatalog
    }

    var lastCatalogError: String? {
        lock.lock()
        defer { lock.unlock() }
        return _lastCatalogError
    }

    func ensureCatalogLoaded(forceRefresh: Bool = false) {
        lock.lock()
        if _isLoadingCatalog {
            lock.unlock()
            return
        }
        if !forceRefresh && _catalogLoadedFromNetwork && !_catalog.isEmpty {
            lock.unlock()
            return
        }
        // If we have fresh disk cache (< 24h) and not forceRefresh, use it without hammering API
        if !forceRefresh && !_catalog.isEmpty,
           let attrs = try? FileManager.default.attributesOfItem(atPath: catalogCacheURL.path),
           let mtime = attrs[.modificationDate] as? Date,
           Date().timeIntervalSince(mtime) < 86400 {
            _catalogLoadedFromNetwork = true
            lock.unlock()
            return
        }
        _isLoadingCatalog = true
        _lastCatalogError = nil
        lock.unlock()

        DispatchQueue.global(qos: .utility).async { [weak self] in
            self?.fetchFullCatalog()
        }
    }

    /// Synchronously ensures catalog is available (used by `--snapshot` CLI mode).
    func ensureCatalogSynchronously(timeout: TimeInterval = 5.0) {
        if !catalog.isEmpty {
            return
        }
        let sem = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.fetchFullCatalog(maxPages: 3)
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + timeout)
    }

    private func loadCatalogFromDisk() {
        guard let data = try? Data(contentsOf: catalogCacheURL),
              let decoded = try? JSONDecoder().decode([ArknightsOfficialSkin].self, from: data),
              !decoded.isEmpty else {
            return
        }
        lock.lock()
        _catalog = decoded
        lock.unlock()
    }

    private func fetchFullCatalog(maxPages: Int = 30) {
        var collected: [ArknightsOfficialSkin] = []
        var seenCIDs = Set<String>()
        var page = 1
        var fetchError: String?

        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 12
        cfg.timeoutIntervalForResource = 25
        let session = URLSession(configuration: cfg)

        while page <= maxPages {
            guard let url = URL(string: "https://ak.hypergryph.com/api/archive/dynComp?page=\(page)") else {
                break
            }
            var req = URLRequest(url: url)
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")

            final class PageBox: @unchecked Sendable {
                var data: Data?
                var err: Error?
            }
            let box = PageBox()
            let sem = DispatchSemaphore(value: 0)
            session.dataTask(with: req) { data, _, err in
                box.data = data
                box.err = err
                sem.signal()
            }.resume()
            _ = sem.wait(timeout: .now() + 14)

            if let err = box.err {
                fetchError = err.localizedDescription
                break
            }
            guard let data = box.data,
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let payload = root["data"] as? [String: Any],
                  let list = payload["list"] as? [[String: Any]] else {
                break
            }

            for raw in list {
                guard let cid = raw["cid"] as? String, !seenCIDs.contains(cid) else { continue }
                let content = raw["content"] as? [String: Any] ?? [:]
                let rawActions = content["actions"] as? [[String: Any]] ?? []
                var actions: [ArknightsOfficialAction] = []
                for a in rawActions {
                    let aName = (a["name"] as? String) ?? "标准动作"
                    let res = a["resource"] as? [String: Any] ?? [:]
                    if let u = res["url"] as? String, !u.isEmpty {
                        let dur = (res["duration"] as? Double) ?? 12.0
                        actions.append(ArknightsOfficialAction(name: aName, url: u, duration: dur))
                    }
                }
                guard !actions.isEmpty else { continue }
                seenCIDs.insert(cid)

                let illustObj = content["illustSrc"] as? [String: Any]
                let portraitObj = content["portraitSrc"] as? [String: Any]
                let skin = ArknightsOfficialSkin(
                    cid: cid,
                    name: (raw["name"] as? String) ?? cid,
                    charName: (content["charName"] as? String) ?? "",
                    codename: (content["codename"] as? String) ?? "",
                    suitName: (content["suitName"] as? String) ?? "",
                    type: (content["type"] as? Int) ?? 1,
                    illustURL: (illustObj?["url"] as? String) ?? "",
                    portraitURL: (portraitObj?["url"] as? String) ?? "",
                    displayTime: (content["displayTime"] as? String) ?? "",
                    actions: actions
                )
                collected.append(skin)
            }

            // Publish first batch immediately so UI starts playing within <1s
            if page == 1 && !collected.isEmpty {
                lock.lock()
                if _catalog.isEmpty {
                    _catalog = collected
                }
                lock.unlock()
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: Self.catalogDidUpdateNotification, object: nil)
                }
            }

            let isEnd = (payload["end"] as? Bool) ?? true
            if isEnd || list.isEmpty {
                break
            }
            page += 1
        }

        lock.lock()
        if !collected.isEmpty {
            _catalog = collected
            _catalogLoadedFromNetwork = true
            _lastCatalogError = nil
            if let encoded = try? JSONEncoder().encode(collected) {
                try? encoded.write(to: catalogCacheURL, options: .atomic)
            }
        } else {
            _lastCatalogError = fetchError ?? "未获取到动态集录数据"
        }
        _isLoadingCatalog = false
        lock.unlock()

        DispatchQueue.main.async {
            NotificationCenter.default.post(name: Self.catalogDidUpdateNotification, object: nil)
        }
    }

    // MARK: - Active Video Playback (AVPlayer + AVPlayerItemVideoOutput)

    func preparePlayback(for skin: ArknightsOfficialSkin, actionIndex: Int) {
        guard !skin.actions.isEmpty else { return }
        let safeIdx = max(0, min(actionIndex, skin.actions.count - 1))
        let action = skin.actions[safeIdx]

        lock.lock()
        let alreadyPlaying = (currentSkinCID == skin.cid && currentActionURL == action.url)
        if alreadyPlaying {
            lock.unlock()
            return
        }
        currentSkinCID = skin.cid
        currentActionURL = action.url
        currentVideoReady = false
        currentVideoFrame = nil
        lock.unlock()

        // Prefetch still image immediately so there is never a blank frame while AVPlayer buffers
        prefetchStill(for: skin)

        guard let url = URL(string: action.url) else { return }
        DispatchQueue.main.async { [weak self] in
            self?.setupAVPlayerOnMain(url: url, expectedURL: action.url)
        }
    }

    private func setupAVPlayerOnMain(url: URL, expectedURL: String) {
        lock.lock()
        if currentActionURL != expectedURL {
            lock.unlock()
            return
        }
        lock.unlock()

        tearDownPlayerOnMain()

        let asset = AVURLAsset(url: url, options: [
            "AVURLAssetHTTPHeaderFieldsKey": [
                "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)",
                "Referer": "https://ak.hypergryph.com/archive/dynamicCompile"
            ]
        ])
        let item = AVPlayerItem(asset: asset)
        let attrs: [String: Int] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
        ]
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: attrs)
        item.add(output)

        let p = AVPlayer(playerItem: item)
        p.isMuted = true
        p.actionAtItemEnd = .none

        let obs = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak p] _ in
            p?.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            p?.play()
        }

        lock.lock()
        if currentActionURL != expectedURL {
            lock.unlock()
            NotificationCenter.default.removeObserver(obs)
            p.pause()
            return
        }
        player = p
        playerItem = item
        videoOutput = output
        loopObserver = obs
        lock.unlock()

        p.play()
    }

    func stopPlayback() {
        lock.lock()
        currentSkinCID = nil
        currentActionURL = nil
        currentVideoReady = false
        currentVideoFrame = nil
        lock.unlock()
        DispatchQueue.main.async { [weak self] in
            self?.tearDownPlayerOnMain()
        }
    }

    private func tearDownPlayerOnMain() {
        lock.lock()
        let oldObs = loopObserver
        let oldPlayer = player
        loopObserver = nil
        player = nil
        playerItem = nil
        videoOutput = nil
        lock.unlock()

        if let obs = oldObs {
            NotificationCenter.default.removeObserver(obs)
        }
        oldPlayer?.pause()
        oldPlayer?.replaceCurrentItem(with: nil)
    }

    /// Returns the latest decoded video frame (or nil if still buffering).
    /// Safe to call at 20-30Hz from the render thread.
    func latestVideoFrame(for skin: ArknightsOfficialSkin, time: Double, reducedMotion: Bool) -> CGImage? {
        lock.lock()
        guard currentSkinCID == skin.cid,
              let output = videoOutput,
              let p = player else {
            lock.unlock()
            return nil
        }
        let cached = currentVideoFrame
        let sinceLast = time - lastFrameExtractTime
        lock.unlock()

        if reducedMotion && cached != nil {
            return cached
        }
        if sinceLast >= 0 && sinceLast < 0.032, let cached {
            return cached
        }

        let itemTime = p.currentTime()
        if itemTime.isValid && !itemTime.isIndefinite && output.hasNewPixelBuffer(forItemTime: itemTime) {
            if let pb = output.copyPixelBuffer(forItemTime: itemTime, itemTimeForDisplay: nil) {
                let ciImg = CIImage(cvPixelBuffer: pb)
                let rect = CGRect(x: 0, y: 0, width: CVPixelBufferGetWidth(pb), height: CVPixelBufferGetHeight(pb))
                if let cg = ciContext.createCGImage(ciImg, from: rect) {
                    lock.lock()
                    if currentSkinCID == skin.cid {
                        currentVideoFrame = cg
                        currentVideoReady = true
                        lastFrameExtractTime = time
                    }
                    lock.unlock()
                    return cg
                }
            }
        }
        return cached
    }

    var isVideoStreamingReady: Bool {
        lock.lock()
        defer { lock.unlock() }
        return currentVideoReady
    }

    // MARK: - Official 1920x1080 Still Illustration (Instant Fallback + Transition Frame)

    func stillImage(for skin: ArknightsOfficialSkin) -> CGImage? {
        lock.lock()
        if let img = stillCache[skin.cid] {
            lock.unlock()
            return img
        }
        lock.unlock()

        // Check disk cache synchronously if already downloaded
        let diskURL = stillDiskURL(for: skin.cid)
        if let data = try? Data(contentsOf: diskURL),
           let cg = decodeImage(data: data) {
            storeStillInMemory(cid: skin.cid, image: cg)
            return cg
        }

        prefetchStill(for: skin)
        return nil
    }

    /// Synchronously fetches the still image for `--snapshot` CLI mode.
    func prefetchStillSynchronously(for skin: ArknightsOfficialSkin, timeout: TimeInterval = 3.0) {
        if stillImage(for: skin) != nil { return }
        guard !skin.illustURL.isEmpty, let url = URL(string: skin.illustURL) else { return }
        let sem = DispatchSemaphore(value: 0)
        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            if let data, let self, let cg = self.decodeImage(data: data) {
                try? data.write(to: self.stillDiskURL(for: skin.cid), options: .atomic)
                self.storeStillInMemory(cid: skin.cid, image: cg)
            }
            sem.signal()
        }.resume()
        _ = sem.wait(timeout: .now() + timeout)
    }

    func prefetchStill(for skin: ArknightsOfficialSkin) {
        guard !skin.illustURL.isEmpty, let url = URL(string: skin.illustURL) else { return }
        let diskURL = stillDiskURL(for: skin.cid)
        if FileManager.default.fileExists(atPath: diskURL.path) {
            return
        }
        lock.lock()
        if stillCache[skin.cid] != nil || stillInFlight.contains(skin.cid) {
            lock.unlock()
            return
        }
        stillInFlight.insert(skin.cid)
        lock.unlock()

        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let self else { return }
            defer {
                self.lock.lock()
                self.stillInFlight.remove(skin.cid)
                self.lock.unlock()
            }
            guard let data, let cg = self.decodeImage(data: data) else { return }
            try? data.write(to: diskURL, options: .atomic)
            self.storeStillInMemory(cid: skin.cid, image: cg)
        }.resume()
    }

    private func stillDiskURL(for cid: String) -> URL {
        cacheDir.appendingPathComponent("still_\(cid).jpg")
    }

    private func storeStillInMemory(cid: String, image: CGImage) {
        lock.lock()
        if stillCache.count >= 6 {
            stillCache.removeAll(keepingCapacity: true)
        }
        stillCache[cid] = image
        lock.unlock()
    }

    private func decodeImage(data: Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return nil
        }
        return cg
    }
}
