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

    /// Preferred default idle/loop action index:
    /// 1) "标准"  2) "形态一" / "待机"  3) first non-"入场"/"进场" action  4) 0.
    /// Prevents intro animations (like 凛御银灰's "入场特效") from looping repeatedly.
    var preferredLoopActionIndex: Int {
        if let i = actions.firstIndex(where: { $0.name.contains("标准") }) {
            return i
        }
        if let i = actions.firstIndex(where: { $0.name.contains("形态一") || $0.name.contains("待机") }) {
            return i
        }
        if let i = actions.firstIndex(where: { !$0.name.contains("入场") && !$0.name.contains("进场") }) {
            return i
        }
        return 0
    }

    var primaryAction: ArknightsOfficialAction? {
        guard !actions.isEmpty else { return nil }
        return actions[preferredLoopActionIndex]
    }
}

final class ArknightsDynamicSkinService: @unchecked Sendable {
    static let shared = ArknightsDynamicSkinService()

    private let lock = NSLock()
    private let ciContext: CIContext = {
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        return CIContext(options: [
            .useSoftwareRenderer: false,
            .workingColorSpace: srgb,
            .outputColorSpace: srgb
        ])
    }()
    private let cacheDir: URL
    private let catalogCacheURL: URL

    private var _catalog: [ArknightsOfficialSkin] = []
    private var _isLoadingCatalog = false
    private var _catalogLoadedFromNetwork = false
    private var _lastCatalogError: String?

    // Active video playback state + next-skin prewarm player for zero-stall instant transitions
    private var player: AVPlayer?
    private var playerItem: AVPlayerItem?
    private var videoOutput: AVPlayerItemVideoOutput?
    private var loopObserver: NSObjectProtocol?
    private var currentSkinCID: String?
    private var currentActionURL: String?
    private var currentVideoFrame: CGImage?
    private var currentVideoReady = false
    private var lastFrameExtractTime: Double = 0

    // Prewarmed next player (starts buffering ~6s before switch so transition is instant!)
    private var prewarmPlayer: AVPlayer?
    private var prewarmItem: AVPlayerItem?
    private var prewarmOutput: AVPlayerItemVideoOutput?
    private var prewarmObserver: NSObjectProtocol?
    private var prewarmCID: String?
    private var prewarmURL: String?

    // Local MP4 disk cache (instant 0ms startup on repeat plays)
    private let videoCacheDir: URL
    private var videoDownloadsInFlight: Set<String> = []

    // Cached still illustrations (at most 6 in RAM) + disk cache
    private var stillCache: [String: CGImage] = [:]
    private var stillInFlight: Set<String> = []

    /// Notification posted on main thread whenever catalog finishes loading so SettingsView refreshes.
    static let catalogDidUpdateNotification = Notification.Name("FunTR.ArknightsOfficialCatalogDidUpdate")

    private init() {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        cacheDir = caches.appendingPathComponent("com.funtr.akskins", isDirectory: true)
        videoCacheDir = cacheDir.appendingPathComponent("videos", isDirectory: true)
        catalogCacheURL = cacheDir.appendingPathComponent("catalog_v1.json")
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: videoCacheDir, withIntermediateDirectories: true)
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
        // If we have a complete fresh disk cache (< 24h and >= 50 items) and not forceRefresh, reuse it
        if !forceRefresh && _catalog.count >= 50,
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
            if collected.count >= _catalog.count {
                _catalog = collected
            }
            if maxPages >= 20 {
                _catalogLoadedFromNetwork = true
                if let encoded = try? JSONEncoder().encode(_catalog) {
                    try? encoded.write(to: catalogCacheURL, options: .atomic)
                }
            }
            _lastCatalogError = nil
        } else {
            _lastCatalogError = fetchError ?? "未获取到动态集录数据"
        }
        _isLoadingCatalog = false
        lock.unlock()

        DispatchQueue.main.async {
            NotificationCenter.default.post(name: Self.catalogDidUpdateNotification, object: nil)
        }
    }

    // MARK: - Active Video Playback (AVPlayer + Prewarm + Local MP4 Cache)

    private func localVideoURL(for remoteURL: String) -> URL? {
        guard remoteURL.lowercased().hasSuffix(".mp4") else { return nil }
        let fileName = (remoteURL as NSString).lastPathComponent
        guard !fileName.isEmpty else { return nil }
        return videoCacheDir.appendingPathComponent(fileName)
    }

    private func startBackgroundMP4Cache(remoteURL: String) {
        guard let dest = localVideoURL(for: remoteURL),
              !FileManager.default.fileExists(atPath: dest.path),
              let url = URL(string: remoteURL) else {
            return
        }
        lock.lock()
        if videoDownloadsInFlight.contains(remoteURL) {
            lock.unlock()
            return
        }
        videoDownloadsInFlight.insert(remoteURL)
        lock.unlock()

        var req = URLRequest(url: url)
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")
        req.setValue("https://ak.hypergryph.com/archive/dynamicCompile", forHTTPHeaderField: "Referer")

        URLSession.shared.downloadTask(with: req) { [weak self] tmpURL, _, _ in
            guard let self else { return }
            defer {
                self.lock.lock()
                self.videoDownloadsInFlight.remove(remoteURL)
                self.lock.unlock()
            }
            guard let tmpURL else { return }
            try? FileManager.default.removeItem(at: dest)
            try? FileManager.default.moveItem(at: tmpURL, to: dest)
            self.pruneVideoCacheIfNeeded()
        }.resume()
    }

    private func pruneVideoCacheIfNeeded() {
        // Keep at most 14 cached MP4 files (~450MB cap) ordered by modification date
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: videoCacheDir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: .skipsHiddenFiles
        ), urls.count > 14 else {
            return
        }
        let sorted = urls.sorted { a, b in
            let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return da > db
        }
        for old in sorted.dropFirst(14) {
            try? FileManager.default.removeItem(at: old)
        }
    }

    private func makeAVPlayer(remoteURL: String) -> (AVPlayer, AVPlayerItem, AVPlayerItemVideoOutput, NSObjectProtocol)? {
        let playbackURL: URL
        let isLocal: Bool
        if let local = localVideoURL(for: remoteURL), FileManager.default.fileExists(atPath: local.path) {
            playbackURL = local
            isLocal = true
        } else if let remote = URL(string: remoteURL) {
            playbackURL = remote
            isLocal = false
            startBackgroundMP4Cache(remoteURL: remoteURL)
        } else {
            return nil
        }

        let asset: AVURLAsset
        if isLocal {
            asset = AVURLAsset(url: playbackURL)
        } else {
            asset = AVURLAsset(url: playbackURL, options: [
                "AVURLAssetHTTPHeaderFieldsKey": [
                    "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)",
                    "Referer": "https://ak.hypergryph.com/archive/dynamicCompile"
                ]
            ])
        }
        let item = AVPlayerItem(asset: asset)
        if !isLocal {
            item.preferredForwardBufferDuration = 1.2
        }
        let attrs: [String: Int] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
        ]
        let output = AVPlayerItemVideoOutput(pixelBufferAttributes: attrs)
        item.add(output)

        let p = AVPlayer(playerItem: item)
        p.isMuted = true
        // Start moving immediately without waiting for a multi-second remote buffer;
        // stall/loop recovery is handled explicitly via seek completion + watchdog so it never freezes permanently.
        p.automaticallyWaitsToMinimizeStalling = false
        p.actionAtItemEnd = .none

        let obs = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak p] _ in
            guard let p else { return }
            p.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero) { _ in
                p.playImmediately(atRate: 1.0)
            }
        }
        return (p, item, output, obs)
    }

    func prewarmNext(skin: ArknightsOfficialSkin, actionIndex: Int = 0) {
        guard !skin.actions.isEmpty else { return }
        let safeIdx = max(0, min(actionIndex, skin.actions.count - 1))
        let action = skin.actions[safeIdx]

        lock.lock()
        if currentSkinCID == skin.cid && currentActionURL == action.url {
            lock.unlock()
            return
        }
        if prewarmCID == skin.cid && prewarmURL == action.url {
            lock.unlock()
            return
        }
        prewarmCID = skin.cid
        prewarmURL = action.url
        lock.unlock()

        prefetchStill(for: skin)
        startBackgroundMP4Cache(remoteURL: action.url)

        DispatchQueue.main.async { [weak self] in
            self?.setupPrewarmPlayerOnMain(remoteURL: action.url, expectedURL: action.url)
        }
    }

    private func setupPrewarmPlayerOnMain(remoteURL: String, expectedURL: String) {
        tearDownPrewarmOnMain(clearIdentity: false)
        lock.lock()
        guard prewarmURL == expectedURL else {
            lock.unlock()
            return
        }
        lock.unlock()

        guard let (p, item, output, obs) = makeAVPlayer(remoteURL: remoteURL) else { return }
        lock.lock()
        guard prewarmURL == expectedURL else {
            lock.unlock()
            NotificationCenter.default.removeObserver(obs)
            p.pause()
            return
        }
        prewarmPlayer = p
        prewarmItem = item
        prewarmOutput = output
        prewarmObserver = obs
        lock.unlock()

        // Buffer silently without running a second active decoder in parallel (saves ~25-35% CPU during the prewarm window)
        p.pause()
    }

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

        // Fast path: promote prewarmed player instantly with ZERO buffering pause!
        if prewarmCID == skin.cid && prewarmURL == action.url,
           let promotedP = prewarmPlayer,
           let promotedItem = prewarmItem,
           let promotedOut = prewarmOutput,
           let promotedObs = prewarmObserver {
            let oldObs = loopObserver
            let oldPlayer = player
            player = promotedP
            playerItem = promotedItem
            videoOutput = promotedOut
            loopObserver = promotedObs
            prewarmPlayer = nil
            prewarmItem = nil
            prewarmOutput = nil
            prewarmObserver = nil
            prewarmCID = nil
            prewarmURL = nil
            currentSkinCID = skin.cid
            currentActionURL = action.url
            currentVideoFrame = nil
            currentVideoReady = false
            lock.unlock()

            DispatchQueue.main.async {
                if let oldObs { NotificationCenter.default.removeObserver(oldObs) }
                oldPlayer?.pause()
                oldPlayer?.replaceCurrentItem(with: nil)
                promotedP.playImmediately(atRate: 1.0)
            }
            return
        }

        currentSkinCID = skin.cid
        currentActionURL = action.url
        currentVideoReady = false
        currentVideoFrame = nil
        lock.unlock()

        prefetchStill(for: skin)

        DispatchQueue.main.async { [weak self] in
            self?.setupAVPlayerOnMain(remoteURL: action.url, expectedURL: action.url)
        }
    }

    private func setupAVPlayerOnMain(remoteURL: String, expectedURL: String) {
        lock.lock()
        if currentActionURL != expectedURL {
            lock.unlock()
            return
        }
        lock.unlock()

        tearDownPlayerOnMain()

        guard let (p, item, output, obs) = makeAVPlayer(remoteURL: remoteURL) else { return }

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

        p.playImmediately(atRate: 1.0)
    }

    func stopPlayback() {
        lock.lock()
        currentSkinCID = nil
        currentActionURL = nil
        currentVideoReady = false
        currentVideoFrame = nil
        prewarmCID = nil
        prewarmURL = nil
        lock.unlock()
        DispatchQueue.main.async { [weak self] in
            self?.tearDownPlayerOnMain()
            self?.tearDownPrewarmOnMain(clearIdentity: true)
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

    private func tearDownPrewarmOnMain(clearIdentity: Bool) {
        lock.lock()
        let oldObs = prewarmObserver
        let oldPlayer = prewarmPlayer
        prewarmObserver = nil
        prewarmPlayer = nil
        prewarmItem = nil
        prewarmOutput = nil
        if clearIdentity {
            prewarmCID = nil
            prewarmURL = nil
        }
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
        // Match the USB LCD's 15fps ceiling (~62ms) so we never waste GPU->CPU CIImage copies between frames
        if sinceLast >= 0 && sinceLast < 0.062, let cached {
            return cached
        }

        let itemTime = p.currentTime()
        // Watchdog: if playback stalled/paused after buffer underrun or seek, re-kick immediately
        if !reducedMotion && p.timeControlStatus != .playing && p.currentItem?.status == .readyToPlay {
            if let curItem = p.currentItem, curItem.isPlaybackLikelyToKeepUp || !curItem.loadedTimeRanges.isEmpty {
                DispatchQueue.main.async { [weak p] in
                    p?.playImmediately(atRate: 1.0)
                }
            }
        }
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
