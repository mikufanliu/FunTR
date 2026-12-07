/**
 * LyricsService.swift — Synced LRC lyrics fetcher, parser, and local cache.
 *
 * Queries LRCLIB first and falls back to NetEase Cloud Music public search + lyric API
 * whenever the active Now Playing track changes. All network work runs asynchronously
 * off the render thread; renders read lock-protected cached lines in O(log n).
 *
 * @author liuyuxiang
 */

import Foundation

struct LyricLine: Sendable {
    let time: Double
    let text: String
}

struct LyricContext: Sendable {
    let previous: String?
    let current: String
    let next: String?
    /// 0.0 ... 1.0 progressive karaoke fill ratio within the current lyric line.
    let progress: Double
}

final class LyricsService: @unchecked Sendable {
    static let shared = LyricsService()

    private enum FetchState {
        case loading
        case ready([LyricLine])
        case empty
    }

    private let lock = NSLock()
    private var cache: [String: FetchState] = [:]
    private let workerQueue = DispatchQueue(label: "com.funtr.lyrics.worker", qos: .utility)
    private let session: URLSession
    private let diskCacheDir: URL

    private init() {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 6.0
        cfg.timeoutIntervalForResource = 8.0
        self.session = URLSession(configuration: cfg)

        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        self.diskCacheDir = base.appendingPathComponent("com.funtr.lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: diskCacheDir, withIntermediateDirectories: true)
    }

    /// Returns a 3-line window (previous / current / next) for `track` at `now`, triggering a background fetch if not cached.
    func currentContext(for track: NowPlayingTrack?, at now: Double = Date().timeIntervalSince1970) -> LyricContext? {
        guard let track, track.hasValidTrack else { return nil }
        let key = Self.cacheKey(title: track.title, artist: track.artist)

        lock.lock()
        let state = cache[key]
        if state == nil {
            cache[key] = .loading
            lock.unlock()
            scheduleFetch(key: key, track: track)
            return nil
        }
        lock.unlock()

        guard case .ready(let lines) = state, !lines.isEmpty else {
            return nil
        }

        // Slight +0.15s lead so the sweep aligns naturally with the vocal beat.
        let elapsed = track.currentElapsed(at: now) + 0.15
        return Self.context(in: lines, at: elapsed, trackDuration: track.duration)
    }

    /// Convenience accessor returning just the active line text.
    func currentLine(for track: NowPlayingTrack?, at now: Double = Date().timeIntervalSince1970) -> String? {
        return currentContext(for: track, at: now)?.current
    }

    /// Synchronously ensures lyrics for `track` are fetched (used by `--snapshot` CLI mode).
    func prefetchSynchronously(for track: NowPlayingTrack?, timeout: TimeInterval = 3.0) {
        guard let track, track.hasValidTrack else { return }
        let key = Self.cacheKey(title: track.title, artist: track.artist)
        lock.lock()
        if case .ready = cache[key] {
            lock.unlock()
            return
        }
        if case .empty = cache[key] {
            lock.unlock()
            return
        }
        cache[key] = .loading
        lock.unlock()

        let sem = DispatchSemaphore(value: 0)
        workerQueue.async { [weak self] in
            self?.performFetch(key: key, track: track)
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + timeout)
    }

    // MARK: - Fetch Pipeline

    private func scheduleFetch(key: String, track: NowPlayingTrack) {
        workerQueue.async { [weak self] in
            self?.performFetch(key: key, track: track)
        }
    }

    private func performFetch(key: String, track: NowPlayingTrack) {
        // 1. Check disk cache first
        let diskURL = diskCacheFile(for: key)
        if let raw = try? String(contentsOf: diskURL, encoding: .utf8) {
            if raw == "__EMPTY__" {
                storeState(key: key, state: .empty)
                return
            }
            let parsed = Self.parseLRC(raw)
            if !parsed.isEmpty {
                storeState(key: key, state: .ready(parsed))
                return
            }
        }

        // 2. Query QQ Music public LRC first (exact timing match for QQ Music playback!)
        var lrc = fetchFromQQMusic(title: track.title, artist: track.artist)

        // 3. Fallback to LRCLIB (exact -> search)
        if lrc == nil || Self.parseLRC(lrc!).isEmpty {
            lrc = fetchFromLRCLIB(title: track.title, artist: track.artist, album: track.album, duration: track.duration)
        }

        // 4. Fallback to NetEase Cloud Music public search + lyric API
        if lrc == nil || Self.parseLRC(lrc!).isEmpty {
            lrc = fetchFromNetEase(title: track.title, artist: track.artist)
        }

        if let rawLrc = lrc {
            let parsed = Self.parseLRC(rawLrc)
            if !parsed.isEmpty {
                try? rawLrc.write(to: diskURL, atomically: true, encoding: .utf8)
                storeState(key: key, state: .ready(parsed))
                return
            }
        }

        // Cache misses in memory (and skip writing permanent empty file so transient offline doesn't stick).
        storeState(key: key, state: .empty)
    }

    private func storeState(key: String, state: FetchState) {
        lock.lock()
        cache[key] = state
        lock.unlock()
    }

    private func fetchFromQQMusic(title: String, artist: String) -> String? {
        let cleanTitle = Self.cleanQueryToken(title)
        let cleanArtist = Self.cleanArtistToken(artist)
        let query = cleanArtist.isEmpty ? cleanTitle : "\(cleanTitle) \(cleanArtist)"

        guard var searchComps = URLComponents(string: "https://c.y.qq.com/soso/fcgi-bin/client_search_cp") else { return nil }
        searchComps.queryItems = [
            URLQueryItem(name: "w", value: query),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "n", value: "5"),
        ]
        guard let searchURL = searchComps.url,
              let searchData = syncGET(url: searchURL, headers: [
                  "Referer": "https://y.qq.com/",
                  "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)",
              ]),
              let root = try? JSONSerialization.jsonObject(with: searchData) as? [String: Any],
              let dataObj = root["data"] as? [String: Any],
              let songObj = dataObj["song"] as? [String: Any],
              let list = songObj["list"] as? [[String: Any]] else {
            return nil
        }

        // Prefer non-instrumental match whose title matches closely
        let picked = list.first { item in
            let name = (item["songname"] as? String ?? "").lowercased()
            return !name.contains("instrumental") && !name.contains("伴奏")
        } ?? list.first

        guard let songmid = picked?["songmid"] as? String, !songmid.isEmpty,
              let lrcURL = URL(string: "https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg?songmid=\(songmid)&format=json&nobase64=1"),
              let lrcData = syncGET(url: lrcURL, headers: [
                  "Referer": "https://y.qq.com/",
                  "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)",
              ]),
              let lrcRoot = try? JSONSerialization.jsonObject(with: lrcData) as? [String: Any],
              let rawLrc = lrcRoot["lyric"] as? String,
              !rawLrc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return rawLrc
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    private func fetchFromLRCLIB(title: String, artist: String, album: String, duration: Double) -> String? {
        let cleanTitle = Self.cleanQueryToken(title)
        let cleanArtist = Self.cleanArtistToken(artist)

        // Exact match endpoint
        if var comps = URLComponents(string: "https://lrclib.net/api/get") {
            var items = [
                URLQueryItem(name: "track_name", value: cleanTitle),
                URLQueryItem(name: "artist_name", value: cleanArtist),
            ]
            if !album.isEmpty {
                items.append(URLQueryItem(name: "album_name", value: album))
            }
            if duration > 10 {
                items.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded()))))
            }
            comps.queryItems = items
            if let url = comps.url,
               let data = syncGET(url: url, headers: ["User-Agent": "FunTR/1.0"]),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let synced = obj["syncedLyrics"] as? String,
               !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return synced
            }
        }

        // Search fallback on LRCLIB
        if var comps = URLComponents(string: "https://lrclib.net/api/search") {
            let q = cleanArtist.isEmpty ? cleanTitle : "\(cleanTitle) \(cleanArtist)"
            comps.queryItems = [URLQueryItem(name: "q", value: q)]
            if let url = comps.url,
               let data = syncGET(url: url, headers: ["User-Agent": "FunTR/1.0"]),
               let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                for item in arr {
                    if let synced = item["syncedLyrics"] as? String,
                       !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        if duration > 10, let d = item["duration"] as? Double, abs(d - duration) > 15 {
                            continue
                        }
                        return synced
                    }
                }
            }
        }
        return nil
    }

    private func fetchFromNetEase(title: String, artist: String) -> String? {
        let cleanTitle = Self.cleanQueryToken(title)
        let cleanArtist = Self.cleanArtistToken(artist)
        let query = cleanArtist.isEmpty ? cleanTitle : "\(cleanTitle) \(cleanArtist)"

        guard var searchComps = URLComponents(string: "https://music.163.com/api/search/get/web") else { return nil }
        searchComps.queryItems = [
            URLQueryItem(name: "s", value: query),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "limit", value: "5"),
        ]
        guard let searchURL = searchComps.url,
              let searchData = syncGET(url: searchURL, headers: [
                  "Referer": "https://music.163.com",
                  "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)",
              ]),
              let root = try? JSONSerialization.jsonObject(with: searchData) as? [String: Any],
              let result = root["result"] as? [String: Any],
              let songs = result["songs"] as? [[String: Any]],
              let firstId = songs.first?["id"] as? Int else {
            return nil
        }

        guard let lyricURL = URL(string: "https://music.163.com/api/song/lyric?id=\(firstId)&lv=1&tv=-1"),
              let lyricData = syncGET(url: lyricURL, headers: [
                  "Referer": "https://music.163.com",
                  "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)",
              ]),
              let lrcRoot = try? JSONSerialization.jsonObject(with: lyricData) as? [String: Any],
              let lrcObj = lrcRoot["lrc"] as? [String: Any],
              let lyricText = lrcObj["lyric"] as? String,
              !lyricText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return lyricText
    }

    private final class ResultBox: @unchecked Sendable {
        var data: Data?
    }

    private func syncGET(url: URL, headers: [String: String]) -> Data? {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 5.0
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        let sem = DispatchSemaphore(value: 0)
        let box = ResultBox()
        let task = session.dataTask(with: req) { data, resp, err in
            if err == nil,
               let http = resp as? HTTPURLResponse,
               (200..<300).contains(http.statusCode) {
                box.data = data
            }
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + 6.0)
        return box.data
    }

    // MARK: - LRC Parsing & Lookup

    static func parseLRC(_ raw: String) -> [LyricLine] {
        guard let tagRegex = try? NSRegularExpression(pattern: #"\[(\d{1,2}):(\d{2})(?:[\.:](\d{1,3}))?\]"#) else {
            return []
        }
        var result: [LyricLine] = []
        let lines = raw.components(separatedBy: .newlines)
        for rawLine in lines {
            let nsLine = rawLine as NSString
            let matches = tagRegex.matches(in: rawLine, range: NSRange(location: 0, length: nsLine.length))
            guard !matches.isEmpty else { continue }

            // Strip all leading/inline timestamps to get clean lyric text
            let text = tagRegex.stringByReplacingMatches(
                in: rawLine,
                range: NSRange(location: 0, length: nsLine.length),
                withTemplate: ""
            ).trimmingCharacters(in: .whitespacesAndNewlines)

            // Skip empty lines or metadata-only credit lines at t=0 if needed
            if text.isEmpty { continue }

            for m in matches {
                let minStr = nsLine.substring(with: m.range(at: 1))
                let secStr = nsLine.substring(with: m.range(at: 2))
                var frac = 0.0
                if m.range(at: 3).location != NSNotFound {
                    let fracStr = nsLine.substring(with: m.range(at: 3))
                    if let fv = Double(fracStr) {
                        switch fracStr.count {
                        case 1: frac = fv / 10.0
                        case 2: frac = fv / 100.0
                        default: frac = fv / 1000.0
                        }
                    }
                }
                let t = (Double(minStr) ?? 0.0) * 60.0 + (Double(secStr) ?? 0.0) + frac
                result.append(LyricLine(time: t, text: text))
            }
        }
        result.sort { $0.time < $1.time }
        return result
    }

    static func context(in lines: [LyricLine], at elapsed: Double, trackDuration: Double = 0) -> LyricContext? {
        guard !lines.isEmpty else { return nil }
        if elapsed < lines[0].time {
            // Before vocal enters, preview the first two lines if within 6 seconds (0% sweep)
            if lines[0].time - elapsed <= 6.0 {
                let nextLine = lines.count > 1 ? lines[1].text : nil
                return LyricContext(previous: nil, current: lines[0].text, next: nextLine, progress: 0.0)
            }
            return nil
        }
        var lo = 0
        var hi = lines.count - 1
        var best = 0
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].time <= elapsed {
                best = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        let prevLine = best > 0 ? lines[best - 1].text : nil
        let nextLine = (best + 1 < lines.count) ? lines[best + 1].text : nil

        let startT = lines[best].time
        let rawSpan: Double
        if best + 1 < lines.count {
            rawSpan = max(0.6, lines[best + 1].time - startT)
        } else if trackDuration > startT + 0.6 {
            rawSpan = min(10.0, trackDuration - startT)
        } else {
            rawSpan = 4.5
        }
        // Cap instrumental-gap tail so a 30s interlude doesn't crawl across one short line
        let effectiveSpan = min(rawSpan, 10.0)
        let prog = max(0.0, min(1.0, (elapsed - startT) / effectiveSpan))

        return LyricContext(previous: prevLine, current: lines[best].text, next: nextLine, progress: prog)
    }

    // MARK: - Helpers

    private static func cacheKey(title: String, artist: String) -> String {
        return "\(title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines))||\(artist.lowercased().trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    private func diskCacheFile(for key: String) -> URL {
        // Stable FNV-1a 64-bit hex filename so it survives restarts without CryptoKit overhead
        var hash: UInt64 = 14695981039346656037
        for b in key.utf8 {
            hash ^= UInt64(b)
            hash = hash &* 1099511628211
        }
        return diskCacheDir.appendingPathComponent(String(format: "%016llx.lrc", hash))
    }

    private static func cleanQueryToken(_ s: String) -> String {
        var out = s.trimmingCharacters(in: .whitespacesAndNewlines)
        // Strip common QQ Music suffixes like "(Live)" or " - 电视剧..." only if trailing
        if let range = out.range(of: #"\s*[\(（][^\)）]*(?:Live|伴奏|纯音乐|Remaster|Remix|Ver\.)[^\)）]*[\)）]$"#, options: [.regularExpression, .caseInsensitive]) {
            out.removeSubrange(range)
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func cleanArtistToken(_ s: String) -> String {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        // QQ Music joins multiple artists with " / " or "、"; primary artist matches LRCLIB much better
        for sep in [" / ", "/", "、", ","] {
            if let first = trimmed.components(separatedBy: sep).first, !first.isEmpty {
                return first.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return trimmed
    }
}
