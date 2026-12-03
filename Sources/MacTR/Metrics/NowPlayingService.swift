/**
 * NowPlayingService.swift — Real-time system Now Playing metadata & artwork reader (QQ Music, Apple Music, Spotify, Browsers…)
 *
 * Launches `/usr/bin/perl` with the bundled `now-playing.pl` + `libFunTRNowPlaying.dylib`
 * so macOS 15.4+ MediaRemote.framework returns live track metadata and album artwork.
 *
 * Thread-safe, non-blocking, and auto-restarts if the helper exits unexpectedly.
 *
 * @author liuyuxiang
 */

import AppKit
import CoreGraphics
import Foundation

struct NowPlayingTrack: @unchecked Sendable {
    let title: String
    let artist: String
    let album: String
    let appName: String
    let bundleIdentifier: String
    let isPlaying: Bool
    let duration: Double
    let elapsedTime: Double
    let playbackRate: Double
    let timestamp: Double
    let artwork: CGImage?
    let accentRGB: (Double, Double, Double)
    let artworkHash: Int

    /// Interpolates the live playback position at `now` (Unix epoch seconds).
    func currentElapsed(at now: Double = Date().timeIntervalSince1970) -> Double {
        let base = max(0.0, elapsedTime)
        let rate = isPlaying ? max(0.0, playbackRate > 0 ? playbackRate : 1.0) : 0.0
        let delta = (timestamp > 0 && rate > 0) ? max(0.0, now - timestamp) * rate : 0.0
        let raw = base + delta
        if duration > 0 {
            return min(duration, raw)
        }
        return raw
    }

    var progress: Double {
        guard duration > 0.5 else {
            return 0.0
        }
        return max(0.0, min(1.0, currentElapsed() / duration))
    }

    /// True when we have a real track title and the player is actively playing (or recently paused with artwork/title).
    var hasValidTrack: Bool {
        return !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

final class NowPlayingService: @unchecked Sendable {
    static let shared = NowPlayingService()

    private let lock = NSLock()
    private var latestTrack: NowPlayingTrack?
    private var lastArtworkHash: Int = 0
    private var lastArtworkImage: CGImage?
    private var lastAccentRGB: (Double, Double, Double) = (0.35, 0.72, 0.88)
    private var started = false
    private var stopped = false
    private var childProcess: Process?
    private let workerQueue = DispatchQueue(label: "com.funtr.nowplaying.worker", qos: .utility)

    private struct RawPayload: Decodable {
        let title: String?
        let artist: String?
        let album: String?
        let appName: String?
        let bundleIdentifier: String?
        let isPlaying: Bool?
        let duration: Double?
        let elapsedTime: Double?
        let playbackRate: Double?
        let timestamp: Double?
        let artworkBase64: String?
    }

    private init() {}

    /// Starts the background `/usr/bin/perl` MediaRemote watcher (idempotent).
    func startIfNeeded() {
        lock.lock()
        if started {
            lock.unlock()
            return
        }
        started = true
        stopped = false
        lock.unlock()

        workerQueue.async { [weak self] in
            self?.runWatcherLoop()
        }
    }

    /// Synchronously fetches one snapshot (used by `--snapshot` CLI mode so snapshots show live music immediately).
    func fetchOnceSynchronously(timeout: TimeInterval = 2.0) -> NowPlayingTrack? {
        guard let (scriptPath, dylibPath) = resolveHelperPaths() else {
            return currentTrack()
        }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        proc.arguments = [scriptPath, dylibPath, "get"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
        } catch {
            return currentTrack()
        }

        let sem = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            proc.waitUntilExit()
            sem.signal()
        }
        if sem.wait(timeout: .now() + timeout) == .timedOut {
            proc.terminate()
            return currentTrack()
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        if let line = String(data: data, encoding: .utf8)?.split(separator: "\n").first {
            ingestJSONLine(Data(line.utf8))
        }
        return currentTrack()
    }

    func stop() {
        lock.lock()
        stopped = true
        let proc = childProcess
        childProcess = nil
        lock.unlock()
        if let proc = proc, proc.isRunning {
            proc.terminate()
        }
    }

    func currentTrack() -> NowPlayingTrack? {
        startIfNeeded()
        lock.lock()
        let snap = latestTrack
        lock.unlock()
        return snap
    }

    // MARK: - Helper Discovery & Process Loop

    private func resolveHelperPaths() -> (script: String, dylib: String)? {
        let fm = FileManager.default
        if let bundlePath = Bundle.main.bundlePath as String? {
            let bundledScript = (bundlePath as NSString).appendingPathComponent("Contents/Resources/now-playing.pl")
            let bundledDylib = (bundlePath as NSString).appendingPathComponent("Contents/Frameworks/libFunTRNowPlaying.dylib")
            if fm.fileExists(atPath: bundledScript) && fm.fileExists(atPath: bundledDylib) {
                return (bundledScript, bundledDylib)
            }
        }
        // Fallback when running from `swift run` / `swift test` in repo checkout
        let cwd = fm.currentDirectoryPath
        let devScript = (cwd as NSString).appendingPathComponent("packaging/now-playing.pl")
        let devDylib = (cwd as NSString).appendingPathComponent("dist/FunTR.app/Contents/Frameworks/libFunTRNowPlaying.dylib")
        if fm.fileExists(atPath: devScript) && fm.fileExists(atPath: devDylib) {
            return (devScript, devDylib)
        }
        return nil
    }

    private func runWatcherLoop() {
        while true {
            lock.lock()
            let shouldStop = stopped
            lock.unlock()
            if shouldStop {
                return
            }

            guard let (scriptPath, dylibPath) = resolveHelperPaths() else {
                Thread.sleep(forTimeInterval: 5.0)
                continue
            }

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
            proc.arguments = [scriptPath, dylibPath, "watch"]
            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = FileHandle.nullDevice

            do {
                try proc.run()
            } catch {
                Thread.sleep(forTimeInterval: 3.0)
                continue
            }

            lock.lock()
            childProcess = proc
            lock.unlock()

            let handle = pipe.fileHandleForReading
            var buffer = Data()
            while true {
                let chunk = handle.availableData
                if chunk.isEmpty {
                    break
                }
                buffer.append(chunk)
                while let nl = buffer.firstIndex(of: 0x0A) {
                    let lineData = buffer.subdata(in: buffer.startIndex..<nl)
                    buffer.removeSubrange(buffer.startIndex...nl)
                    if !lineData.isEmpty {
                        ingestJSONLine(lineData)
                    }
                }
            }

            proc.waitUntilExit()
            lock.lock()
            if childProcess === proc {
                childProcess = nil
            }
            let exitStop = stopped
            lock.unlock()
            if exitStop {
                return
            }
            Thread.sleep(forTimeInterval: 2.0)
        }
    }

    private func ingestJSONLine(_ data: Data) {
        guard let raw = try? JSONDecoder().decode(RawPayload.self, from: data) else {
            return
        }
        let cleanTitle = (raw.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanTitle.isEmpty {
            lock.lock()
            latestTrack = nil
            lock.unlock()
            return
        }

        let cleanArtist = (raw.artist ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawAlbum = (raw.album ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAlbum = (rawAlbum.lowercased() == "unknown") ? "" : rawAlbum
        let cleanBundle = raw.bundleIdentifier ?? ""
        let cleanApp = Self.friendlyAppName(appName: raw.appName, bundleID: cleanBundle)
        let isPlaying = raw.isPlaying ?? ((raw.playbackRate ?? 0.0) > 0.0)

        var artworkImg: CGImage?
        var accent: (Double, Double, Double) = (0.35, 0.72, 0.88)
        var artHash = 0

        if let b64 = raw.artworkBase64, !b64.isEmpty {
            artHash = b64.hashValue
            lock.lock()
            let cachedSame = (artHash == lastArtworkHash && lastArtworkImage != nil)
            if cachedSame {
                artworkImg = lastArtworkImage
                accent = lastAccentRGB
            }
            lock.unlock()

            if !cachedSame,
               let imgData = Data(base64Encoded: b64, options: .ignoreUnknownCharacters),
               let nsImg = NSImage(data: imgData),
               let cg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                artworkImg = cg
                accent = Self.extractAccentRGB(from: cg)
                lock.lock()
                lastArtworkHash = artHash
                lastArtworkImage = cg
                lastAccentRGB = accent
                lock.unlock()
            }
        } else {
            lock.lock()
            if let prev = latestTrack, prev.title == cleanTitle, prev.artist == cleanArtist {
                artworkImg = prev.artwork
                accent = prev.accentRGB
                artHash = prev.artworkHash
            }
            lock.unlock()
        }

        let track = NowPlayingTrack(
            title: cleanTitle,
            artist: cleanArtist,
            album: cleanAlbum,
            appName: cleanApp,
            bundleIdentifier: cleanBundle,
            isPlaying: isPlaying,
            duration: raw.duration ?? 0.0,
            elapsedTime: raw.elapsedTime ?? 0.0,
            playbackRate: raw.playbackRate ?? (isPlaying ? 1.0 : 0.0),
            timestamp: raw.timestamp ?? Date().timeIntervalSince1970,
            artwork: artworkImg,
            accentRGB: accent,
            artworkHash: artHash
        )

        lock.lock()
        latestTrack = track
        lock.unlock()
    }

    private static func friendlyAppName(appName: String?, bundleID: String) -> String {
        if let name = appName, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        let low = bundleID.lowercased()
        if low.contains("qqmusic") {
            return "QQ音乐"
        }
        if low.contains("neteasemusic") {
            return "网易云音乐"
        }
        if low.contains("apple.music") {
            return "Apple Music"
        }
        if low.contains("spotify") {
            return "Spotify"
        }
        if low.contains("chrome") {
            return "Chrome"
        }
        if low.contains("safari") {
            return "Safari"
        }
        return "NOW PLAYING"
    }

    /// Samples a downscaled 16×16 copy of the album cover to extract a vivid, non-muddy accent RGB.
    private static func extractAccentRGB(from image: CGImage) -> (Double, Double, Double) {
        let size = 16
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return (0.35, 0.72, 0.88)
        }
        ctx.interpolationQuality = .medium
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))

        var sumR = 0.0
        var sumG = 0.0
        var sumB = 0.0
        var totalW = 0.0
        for i in 0..<(size * size) {
            let r = Double(pixels[i * 4]) / 255.0
            let g = Double(pixels[i * 4 + 1]) / 255.0
            let b = Double(pixels[i * 4 + 2]) / 255.0
            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let sat = maxC > 0.01 ? (maxC - minC) / maxC : 0.0
            let lum = 0.299 * r + 0.587 * g + 0.114 * b
            // Prefer moderately bright, saturated colors for frosted glass tint
            let weight = (0.15 + sat * 2.2) * (lum > 0.12 && lum < 0.92 ? 1.0 : 0.25)
            sumR += r * weight
            sumG += g * weight
            sumB += b * weight
            totalW += weight
        }
        guard totalW > 0.001 else {
            return (0.35, 0.72, 0.88)
        }
        return (
            max(0.18, min(0.95, sumR / totalW)),
            max(0.18, min(0.95, sumG / totalW)),
            max(0.18, min(0.95, sumB / totalW))
        )
    }
}
