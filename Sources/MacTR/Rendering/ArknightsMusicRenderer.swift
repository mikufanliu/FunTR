/**
 * ArknightsMusicRenderer.swift — 1920 × 480 Monster Siren Records (塞壬唱片-MSR) Frosted Glass & Color-Matched Vinyl Turntable
 *
 * Inspired by QQ Music's Frosted Glass + Color-Matched Translucent Vinyl Platter aesthetic:
 *   · Pure visual turntable & single-row oversized album cover gallery (纯视觉展台，不播放任何音频)
 *   · Mode 1 (.turntableStage):
 *     - Full-Screen Frosted Glass Mesh Backdrop: dynamically tinted by the active album cover's blurred artwork
 *       and dominant color palette, with smooth cross-fading between albums!
 *     - Oversized Color-Tinted Translucent Vinyl Platter (`diameter = 468 px`):
 *       Spins at 33⅓ RPM (`time * 1.45` rad/s) with a translucent color-matched outer vinyl ring (just like QQ Music's
 *       jade/emerald/amber/cobalt vinyl disc), delicate concentric micro-grooves, diagonal specular silk sheen,
 *       and a huge `286 × 286` circular cropped official MSR album cover spinning in the center!
 *     - Clean Floating Editorial Typography & Tracklist (`x: 560 .. 980`):
 *       Frameless frosted-glass style Album Title (`34pt heavy`), `"MSR · HI-RES AUDIO"` pill badge, Subtitle,
 *       highlighted active lyric/track line in the album's theme color, and a sleek minimal waveform!
 *     - Single-Row Oversized Square Album Cover Ribbon (`x: 1010 .. 1920`):
 *       Instead of cramped 2-row tiny thumbnails, displays a single horizontal row of large `328 × 328` high-res
 *       square album covers with a colored vinyl edge peeking out, soft drop shadow, and title caption below!
 *   · Mode 2 (.albumWall):
 *     - Full-screen 1920 × 480 Single-Row Giant Album Sleeve + Half-Slid Color-Matched Vinyl Record Ribbon (`356 × 356` covers).
 *
 * @author liuyuxiang
 */

import AppKit
import CoreGraphics
import Foundation

final class ArknightsMusicRenderer {
    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case turntableStage = "QQ音乐风毛玻璃主题色唱片机 + 单列巨幅封面长卷"
        case albumWall      = "全屏单列巨幅黑胶封套画廊 (356px超大封面 + 半露彩胶)"

        var id: String {
            return rawValue
        }
    }

    private var cycleCursor: Double = 0.0
    private var lastRenderTime: Double = 0.0
    private(set) var completedUnitCount: Int = 0

    static var layoutMode: LayoutMode {
        get {
            let raw = UserDefaults.standard.string(forKey: "arknightsMusicLayoutMode") ?? LayoutMode.turntableStage.rawValue
            return LayoutMode(rawValue: raw) ?? .turntableStage
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "arknightsMusicLayoutMode")
        }
    }

    static var scrollSpeedPtsPerSec: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsMusicScrollSpeed") == nil {
                return 30.0
            }
            return UserDefaults.standard.double(forKey: "arknightsMusicScrollSpeed")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsMusicScrollSpeed")
        }
    }

    static var enabledAlbumIDs: Set<String> {
        get {
            guard let arr = UserDefaults.standard.stringArray(forKey: "arknightsEnabledAlbums"),
                  !arr.isEmpty else {
                return Set(ArknightsMusicAsset.albums.map(\.id))
            }
            return Set(arr)
        }
        set {
            UserDefaults.standard.set(Array(newValue).sorted(), forKey: "arknightsEnabledAlbums")
        }
    }

    // Cache soft-blurred 24x24 cover images for ultra-smooth frosted glass background rendering
    nonisolated(unsafe) private static var blurredBgCache: [String: CGImage] = [:]
    private static let bgLock = NSLock()

    static var followSystemNowPlaying: Bool {
        get {
            if UserDefaults.standard.object(forKey: "arknightsMusicFollowNowPlaying") == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: "arknightsMusicFollowNowPlaying")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsMusicFollowNowPlaying")
        }
    }

    static func frostedBackdrop(key: String, image: CGImage) -> CGImage {
        bgLock.lock()
        if let cached = blurredBgCache[key] {
            bgLock.unlock()
            return cached
        }
        bgLock.unlock()

        // Downsample cover to a tiny 28×14 grid and let CoreGraphics bilinear interpolation upscale it to 1920×480
        // — this creates a silky, zero-cost Gaussian-like frosted glass color mesh directly from the album cover!
        let w = 28
        let h = 14
        let cs = CGColorSpaceCreateDeviceRGB()
        if let smallCtx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            smallCtx.interpolationQuality = .high
            smallCtx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            if let tinyImg = smallCtx.makeImage() {
                bgLock.lock()
                if blurredBgCache.count > 48 {
                    blurredBgCache.removeAll()
                }
                blurredBgCache[key] = tinyImg
                bgLock.unlock()
                return tinyImg
            }
        }
        return image
    }

    private static func frostedCoverBackdrop(for album: ArknightsMusicAsset.AlbumItem) -> CGImage {
        return frostedBackdrop(key: "msr:\(album.id)", image: album.coverImage)
    }

    func draw(_ ctx: CGContext, time: Double, reducedMotion: Bool) {
        let dt: Double
        if lastRenderTime == 0 || time < lastRenderTime {
            dt = 0.0
        } else {
            dt = min(0.25, time - lastRenderTime)
        }
        lastRenderTime = time

        let enabledSet = Self.enabledAlbumIDs
        let filtered = ArknightsMusicAsset.albums.filter { enabledSet.contains($0.id) }
        let activeAlbums = filtered.isEmpty ? ArknightsMusicAsset.albums : filtered
        guard !activeAlbums.isEmpty else {
            return
        }

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        let prevIdx = Int(floor(cycleCursor))
        if activeAlbums.count > 1 && speed > 0.1 {
            // At default speed 30, each album dwells for ~5.5 seconds before smoothly gliding to the next
            let cyclesPerSec = speed / 180.0
            let nextCursor = cycleCursor + dt * cyclesPerSec
            if Int(floor(nextCursor)) != prevIdx {
                completedUnitCount += 1
            }
            cycleCursor = nextCursor.truncatingRemainder(dividingBy: Double(activeAlbums.count))
        }

        let baseIdx = Int(floor(cycleCursor)) % activeAlbums.count
        let rawPhase = cycleCursor - floor(cycleCursor)

        // Dwell-and-Glide easing: 76% stationary appreciation, 24% silky smoothstep transition
        let dwellRatio: Double = 0.76
        let easedFrac: Double
        if rawPhase < dwellRatio {
            easedFrac = 0.0
        } else {
            let u = (rawPhase - dwellRatio) / (1.0 - dwellRatio)
            easedFrac = u * u * (3.0 - 2.0 * u)
        }

        // Real-time system Now Playing fusion (only while actively playing;
        // when paused or idle, gracefully fall back to the scrolling MSR album turntable!)
        if Self.followSystemNowPlaying,
           Self.layoutMode == .turntableStage,
           let live = NowPlayingService.shared.currentTrack(),
           live.hasValidTrack,
           live.isPlaying {
            drawLiveNowPlayingStage(ctx,
                                    track: live,
                                    albums: activeAlbums,
                                    baseIdx: baseIdx,
                                    frac: easedFrac,
                                    time: time,
                                    reducedMotion: reducedMotion)
            return
        }

        let currAlbum = activeAlbums[baseIdx]
        let nextAlbum = activeAlbums[(baseIdx + 1) % activeAlbums.count]

        let blendedAccent = (
            currAlbum.accentColorRGB.0 * (1.0 - easedFrac) + nextAlbum.accentColorRGB.0 * easedFrac,
            currAlbum.accentColorRGB.1 * (1.0 - easedFrac) + nextAlbum.accentColorRGB.1 * easedFrac,
            currAlbum.accentColorRGB.2 * (1.0 - easedFrac) + nextAlbum.accentColorRGB.2 * easedFrac
        )

        // 1. QQ-Music Style Full-Screen Frosted Glass Album Mesh Backdrop
        drawFrostedGlassBackdrop(ctx, currAlbum: currAlbum, nextAlbum: nextAlbum, frac: easedFrac, accent: blendedAccent, time: time)

        if Self.layoutMode == .turntableStage {
            drawQQStyleTurntableAndSingleRowCovers(ctx,
                                                   albums: activeAlbums,
                                                   baseIdx: baseIdx,
                                                   frac: easedFrac,
                                                   accent: blendedAccent,
                                                   time: time,
                                                   reducedMotion: reducedMotion)
        } else {
            drawSingleRowGiantAlbumRibbon(ctx,
                                          albums: activeAlbums,
                                          baseIdx: baseIdx,
                                          frac: easedFrac,
                                          accent: blendedAccent,
                                          time: time,
                                          reducedMotion: reducedMotion)
        }
    }

    // MARK: - 0. Real-Time System Now Playing Stage (QQ Music / Apple Music / MediaRemote)

    private func drawLiveNowPlayingStage(_ ctx: CGContext,
                                         track: NowPlayingTrack,
                                         albums: [ArknightsMusicAsset.AlbumItem],
                                         baseIdx: Int,
                                         frac: Double,
                                         time: Double,
                                         reducedMotion: Bool) {
        let coverImg = track.artwork ?? albums[0].coverImage
        let accent = track.accentRGB
        let r = CGFloat(accent.0)
        let g = CGFloat(accent.1)
        let b = CGFloat(accent.2)
        let maxC = max(r, max(g, b))
        let boost = maxC > 0.05 ? min(1.4, 0.94 / maxC) : 1.0
        let vr = min(1.0, r * boost)
        let vg = min(1.0, g * boost)
        let vb = min(1.0, b * boost)
        let themeBright = CGColor(red: min(1.0, vr + 0.12), green: min(1.0, vg + 0.12), blue: min(1.0, vb + 0.12), alpha: 1.0)

        // 1. Full-Screen Frosted Glass Backdrop tinted by the live track's album artwork
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        ctx.saveGState()
        ctx.interpolationQuality = .high
        let bgKey = "live:\(track.artworkHash):\(track.title)"
        let bgImg = Self.frostedBackdrop(key: bgKey, image: coverImg)
        drawCGImage(ctx, bgImg, in: fullRect.insetBy(dx: -80, dy: -80))

        let leftVeil  = CGColor(red: r * 0.28 + 0.05, green: g * 0.28 + 0.06, blue: b * 0.28 + 0.08, alpha: 0.76)
        let midVeil   = CGColor(red: r * 0.36 + 0.07, green: g * 0.36 + 0.08, blue: b * 0.36 + 0.10, alpha: 0.68)
        let rightVeil = CGColor(red: r * 0.22 + 0.04, green: g * 0.22 + 0.05, blue: b * 0.22 + 0.07, alpha: 0.80)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [leftVeil, midVeil, rightVeil] as CFArray,
                                 locations: [0.0, 0.45, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 1920, y: 480), options: [])
        }

        let glowCenter = CGPoint(x: 270, y: 240)
        let auraCore = CGColor(red: min(1.0, r * 1.15), green: min(1.0, g * 1.15), blue: min(1.0, b * 1.15), alpha: 0.44)
        let auraEdge = CGColor(red: r, green: g, blue: b, alpha: 0.0)
        if let rad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                colors: [auraCore, auraEdge] as CFArray,
                                locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(rad, startCenter: glowCenter, startRadius: 30,
                                   endCenter: glowCenter, endRadius: 500, options: [])
        }
        for ring in 1...6 {
            let radPx = CGFloat(ring) * 145.0 + CGFloat((track.isPlaying && !reducedMotion) ? sin(time * 0.9 + Double(ring)) * 4.5 : 0.0)
            ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: CGFloat(0.048 - Double(ring) * 0.006)))
            ctx.setLineWidth(1.2)
            ctx.strokeEllipse(in: CGRect(x: glowCenter.x - radPx, y: glowCenter.y - radPx, width: radPx * 2, height: radPx * 2))
        }
        ctx.restoreGState()

        // 2. Left Oversized Color-Matched Translucent Vinyl Disc (`center: (262, 240), r: 226`)
        let center = CGPoint(x: 262.0, y: 240.0)
        let outerRadius: CGFloat = 226.0
        let spinAngle: CGFloat = (reducedMotion || !track.isPlaying) ? 0.0 : CGFloat(time * 1.40)

        ctx.saveGState()
        let shadowRect = CGRect(x: center.x - outerRadius - 8, y: center.y - outerRadius - 8,
                                width: (outerRadius + 8) * 2, height: (outerRadius + 8) * 2)
        ctx.setFillColor(CGColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 0.36))
        ctx.fillEllipse(in: shadowRect.offsetBy(dx: 0, dy: 6))

        let discRect = CGRect(x: center.x - outerRadius, y: center.y - outerRadius,
                              width: outerRadius * 2, height: outerRadius * 2)
        ctx.saveGState()
        ctx.addPath(CGPath(ellipseIn: discRect, transform: nil))
        ctx.clip()
        let vinylEdge = CGColor(red: vr * 0.72 + 0.12, green: vg * 0.72 + 0.14, blue: vb * 0.72 + 0.16, alpha: 0.88)
        let vinylMid  = CGColor(red: vr * 0.92 + 0.08, green: vg * 0.92 + 0.10, blue: vb * 0.92 + 0.12, alpha: 0.78)
        let vinylCore = CGColor(red: vr * 0.58 + 0.05, green: vg * 0.58 + 0.06, blue: vb * 0.58 + 0.08, alpha: 0.94)
        if let vGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [vinylCore, vinylMid, vinylEdge] as CFArray,
                                  locations: [0.55, 0.82, 1.0]) {
            ctx.drawRadialGradient(vGrad, startCenter: center, startRadius: outerRadius * 0.55,
                                   endCenter: center, endRadius: outerRadius,
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: spinAngle)
        for fan in 0..<2 {
            let baseA = CGFloat(fan) * .pi
            for slice in -6...6 {
                let a1 = baseA + CGFloat(slice) * 0.042
                let a2 = a1 + 0.038
                let alpha = CGFloat(max(0.0, 0.16 - abs(Double(slice)) * 0.022))
                let path = CGMutablePath()
                path.move(to: .zero)
                path.addArc(center: .zero, radius: outerRadius, startAngle: a1, endAngle: a2, clockwise: false)
                path.closeSubpath()
                ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: alpha))
                ctx.addPath(path)
                ctx.fillPath()
            }
        }
        for idx in 0..<18 {
            let gr = 150.0 + CGFloat(idx) * 4.1
            let isBand = (idx % 5 == 0)
            let gCol = isBand
                ? CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22)
                : CGColor(red: vr * 0.35, green: vg * 0.35, blue: vb * 0.35, alpha: 0.28)
            ctx.setStrokeColor(gCol)
            ctx.setLineWidth(isBand ? 1.3 : 0.75)
            ctx.strokeEllipse(in: CGRect(x: -gr, y: -gr, width: gr * 2, height: gr * 2))
        }
        ctx.restoreGState()
        ctx.restoreGState()

        ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.42))
        ctx.setLineWidth(2.0)
        ctx.strokeEllipse(in: discRect)

        let collarRadius: CGFloat = 148.0
        ctx.setStrokeColor(CGColor(red: vr * 0.65, green: vg * 0.65, blue: vb * 0.65, alpha: 0.85))
        ctx.setLineWidth(8.0)
        ctx.strokeEllipse(in: CGRect(x: center.x - collarRadius, y: center.y - collarRadius,
                                     width: collarRadius * 2, height: collarRadius * 2))

        let artRadius: CGFloat = 143.0
        let artRect = CGRect(x: -artRadius, y: -artRadius, width: artRadius * 2, height: artRadius * 2)
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: spinAngle)
        ctx.addPath(CGPath(ellipseIn: artRect, transform: nil))
        ctx.clip()
        drawCGImage(ctx, coverImg, in: artRect)
        ctx.restoreGState()

        ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.68))
        ctx.setLineWidth(1.8)
        ctx.strokeEllipse(in: CGRect(x: center.x - artRadius, y: center.y - artRadius,
                                     width: artRadius * 2, height: artRadius * 2))
        ctx.restoreGState()

        // 3. Center Live Track Editorial Display (`x: 532 .. 980`)
        let leftX: CGFloat = 532.0
        let maxW: CGFloat = 445.0

        // Source & Live Status Pill (`QQ音乐 · LIVE PLAYING` / `PAUSED`)
        let sourceLabel = "\(track.appName.uppercased()) · \(track.isPlaying ? "LIVE PLAYING" : "PAUSED")"
        let badgeW = min(maxW, max(144.0, (sourceLabel as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 11.0, weight: .bold)]).width + 26.0))
        let badgeRect = CGRect(x: leftX, y: 40, width: badgeW, height: 24)
        let badgePath = CGPath(roundedRect: badgeRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.setFillColor(themeBright.copy(alpha: 0.22) ?? themeBright)
        ctx.addPath(badgePath)
        ctx.fillPath()
        ctx.setStrokeColor(themeBright.copy(alpha: 0.85) ?? themeBright)
        ctx.setLineWidth(1.2)
        ctx.addPath(badgePath)
        ctx.strokePath()
        Draw.centeredText(ctx, sourceLabel, cx: Int(badgeRect.midX), y: Int(badgeRect.minY + 4),
                          font: .systemFont(ofSize: 11.0, weight: .bold), color: themeBright)

        // Large Track Title (`34pt heavy`)
        let titleFont = NSFont.systemFont(ofSize: 34.0, weight: .heavy)
        let titleStr = truncateText(track.title, maxWidth: maxW, font: titleFont)
        Draw.text(ctx, titleStr, x: Int(leftX), y: 74, font: titleFont,
                  color: CGColor(red: 0.99, green: 0.99, blue: 1.0, alpha: 1.0))

        // Artist & Album Line (`16pt semibold`)
        let artistLine: String
        if !track.artist.isEmpty && !track.album.isEmpty {
            artistLine = "\(track.artist)  ·  \(track.album)"
        } else if !track.artist.isEmpty {
            artistLine = track.artist
        } else {
            artistLine = track.album.isEmpty ? track.appName : track.album
        }
        let artistFont = NSFont.systemFont(ofSize: 16.0, weight: .semibold)
        let artistStr = truncateText(artistLine, maxWidth: maxW, font: artistFont)
        Draw.text(ctx, artistStr, x: Int(leftX), y: 122, font: artistFont,
                  color: CGColor(red: 0.88, green: 0.91, blue: 0.96, alpha: 0.90))

        // Live 3-Line Synced Lyrics (`y: 162 .. 252`: prev dimmed / current highlighted / next preview)
        let nowEpoch = Date().timeIntervalSince1970
        if let lyrCtx = LyricsService.shared.currentContext(for: track, at: nowEpoch) {
            let sideFont = NSFont.systemFont(ofSize: 14.0, weight: .medium)
            let curFont = NSFont.systemFont(ofSize: 18.5, weight: .bold)
            if let prev = lyrCtx.previous, !prev.isEmpty {
                Draw.text(ctx, truncateText(prev, maxWidth: maxW, font: sideFont),
                          x: Int(leftX), y: 164, font: sideFont,
                          color: CGColor(red: 0.86, green: 0.90, blue: 0.96, alpha: 0.44))
            }
            Draw.text(ctx, truncateText("♪  \(lyrCtx.current)", maxWidth: maxW, font: curFont),
                      x: Int(leftX), y: 190, font: curFont,
                      color: themeBright.copy(alpha: 0.98) ?? themeBright)
            if let next = lyrCtx.next, !next.isEmpty {
                Draw.text(ctx, truncateText(next, maxWidth: maxW, font: sideFont),
                          x: Int(leftX), y: 222, font: sideFont,
                          color: CGColor(red: 0.88, green: 0.92, blue: 0.98, alpha: 0.56))
            }
        }

        // Live Progress Bar + Elapsed / Remaining Timestamps (`y: 264 .. 308`)
        let elapsed = track.currentElapsed(at: nowEpoch)
        let duration = max(0.0, track.duration)
        let progress = duration > 0.5 ? max(0.0, min(1.0, elapsed / duration)) : 0.0

        let barRect = CGRect(x: leftX, y: 268, width: maxW, height: 9)
        let barBgPath = CGPath(roundedRect: barRect, cornerWidth: 4.5, cornerHeight: 4.5, transform: nil)
        ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.16))
        ctx.addPath(barBgPath)
        ctx.fillPath()

        let fillW = max(9.0, barRect.width * CGFloat(progress))
        let fillRect = CGRect(x: barRect.minX, y: barRect.minY, width: fillW, height: barRect.height)
        let fillPath = CGPath(roundedRect: fillRect, cornerWidth: 4.5, cornerHeight: 4.5, transform: nil)
        ctx.setFillColor(themeBright)
        ctx.addPath(fillPath)
        ctx.fillPath()

        // Glowing scrubber thumb
        let knobX = min(barRect.maxX, barRect.minX + fillW)
        let knobRect = CGRect(x: knobX - 7, y: barRect.midY - 7, width: 14, height: 14)
        ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.95))
        ctx.fillEllipse(in: knobRect)

        let elapsedStr = Self.formatTime(elapsed)
        let remainStr = duration > 0.5 ? "-\(Self.formatTime(max(0.0, duration - elapsed)))" : "--:--"
        let totalStr = duration > 0.5 ? Self.formatTime(duration) : "--:--"
        let rightTimeStr = "\(remainStr)  /  \(totalStr)"
        let timeFont = NSFont.monospacedDigitSystemFont(ofSize: 13.5, weight: .semibold)
        let rightTimeW = (rightTimeStr as NSString).size(withAttributes: [.font: timeFont]).width
        Draw.text(ctx, elapsedStr, x: Int(leftX), y: 288, font: timeFont,
                  color: CGColor(red: 0.94, green: 0.96, blue: 1.0, alpha: 0.92))
        Draw.text(ctx, rightTimeStr, x: Int(barRect.maxX - rightTimeW), y: 288, font: timeFont,
                  color: CGColor(red: 0.85, green: 0.88, blue: 0.94, alpha: 0.78))

        // Live Acoustic Waveform Bar (`y: 356 .. 418`)
        let barCount = 29
        let barW: CGFloat = 6.5
        let barGap: CGFloat = (maxW - barW * CGFloat(barCount)) / CGFloat(barCount - 1)
        let baseWaveY: CGFloat = 418.0
        for bIdx in 0..<barCount {
            let env = sin(Double(bIdx) / Double(barCount - 1) * .pi)
            let norm: Double
            if reducedMotion || !track.isPlaying {
                norm = 0.22 * env
            } else {
                let wave1 = sin(time * 4.8 + Double(bIdx) * 0.45)
                let wave2 = cos(time * 3.1 - Double(bIdx) * 0.31)
                norm = max(0.10, (0.50 + 0.32 * wave1 + 0.18 * wave2) * env)
            }
            let h = CGFloat(6.0 + norm * 48.0)
            let bx = leftX + CGFloat(bIdx) * (barW + barGap)
            let bRect = CGRect(x: bx, y: baseWaveY - h, width: barW, height: h)
            let bPath = CGPath(roundedRect: bRect, cornerWidth: 3.2, cornerHeight: 3.2, transform: nil)
            ctx.setFillColor(bIdx % 2 == 0 ? themeBright : (themeBright.copy(alpha: 0.52) ?? themeBright))
            ctx.addPath(bPath)
            ctx.fillPath()
        }

        // 4. Right Single-Row Oversized MSR Album Cover Ribbon (`x: 1005 .. 1920`)
        // Keeps the 48 official Monster Siren Records covers gliding alongside the live QQ Music turntable!
        let coverSize: CGFloat = 308.0
        let pitch: Double = 356.0
        let startX: Double = 1030.0
        let cardY: CGFloat = 62.0

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 995, y: 0, width: 925, height: 480))
        for slot in 0...3 {
            let albumIdx = (baseIdx + 1 + slot) % albums.count
            let item = albums[albumIdx]
            let drawX = CGFloat(startX + (Double(slot) - frac) * pitch)
            if drawX > 1940 || drawX + coverSize < 960 {
                continue
            }
            let cardRect = CGRect(x: drawX, y: cardY, width: coverSize, height: coverSize)
            drawSingleRowLargeAlbumCard(ctx,
                                        album: item,
                                        rect: cardRect,
                                        isNextUp: slot == 0,
                                        time: time,
                                        reducedMotion: reducedMotion)
        }
        ctx.restoreGState()
    }

    private static func formatTime(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: - 1. QQ Music Style Frosted Glass Color-Matched Mesh Backdrop

    private func drawFrostedGlassBackdrop(_ ctx: CGContext,
                                          currAlbum: ArknightsMusicAsset.AlbumItem,
                                          nextAlbum: ArknightsMusicAsset.AlbumItem,
                                          frac: Double,
                                          accent: (Double, Double, Double),
                                          time: Double) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)

        ctx.saveGState()
        ctx.interpolationQuality = .high

        // Draw ultra-soft blurred album cover mesh stretched across the canvas
        let bgA = Self.frostedCoverBackdrop(for: currAlbum)
        drawCGImage(ctx, bgA, in: fullRect.insetBy(dx: -80, dy: -80))
        if frac > 0.01 && currAlbum.id != nextAlbum.id {
            let bgB = Self.frostedCoverBackdrop(for: nextAlbum)
            ctx.saveGState()
            ctx.setAlpha(CGFloat(frac))
            drawCGImage(ctx, bgB, in: fullRect.insetBy(dx: -80, dy: -80))
            ctx.restoreGState()
        }

        // Translucent frosted glass atmospheric veil tinted by the album's extracted theme color
        // Keeps the background luminous, airy, and velvety while ensuring crisp contrast on the USB LCD
        let r = CGFloat(accent.0)
        let g = CGFloat(accent.1)
        let b = CGFloat(accent.2)

        let leftVeil  = CGColor(red: r * 0.28 + 0.06, green: g * 0.28 + 0.07, blue: b * 0.28 + 0.09, alpha: 0.76)
        let midVeil   = CGColor(red: r * 0.36 + 0.08, green: g * 0.36 + 0.09, blue: b * 0.36 + 0.11, alpha: 0.68)
        let rightVeil = CGColor(red: r * 0.22 + 0.05, green: g * 0.22 + 0.06, blue: b * 0.22 + 0.08, alpha: 0.80)

        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [leftVeil, midVeil, rightVeil] as CFArray,
                                 locations: [0.0, 0.45, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: 0, y: 0),
                                   end: CGPoint(x: 1920, y: 480),
                                   options: [])
        }

        // Soft glowing theme-colored radial aura behind the vinyl turntable (`x: 270, y: 240`)
        let glowCenter = CGPoint(x: 270, y: 240)
        let auraCore = CGColor(red: min(1.0, r * 1.15), green: min(1.0, g * 1.15), blue: min(1.0, b * 1.15), alpha: 0.42)
        let auraEdge = CGColor(red: r, green: g, blue: b, alpha: 0.0)
        if let rad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                colors: [auraCore, auraEdge] as CFArray,
                                locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(rad,
                                   startCenter: glowCenter, startRadius: 30,
                                   endCenter: glowCenter, endRadius: 480,
                                   options: [])
        }

        // Delicate concentric acoustic soundwave ripples radiating across the frosted glass (just like QQ Music's background rings!)
        for ring in 1...6 {
            let radPx = CGFloat(ring) * 145.0 + CGFloat(sin(time * 0.8 + Double(ring)) * 4.0)
            ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: CGFloat(0.045 - Double(ring) * 0.006)))
            ctx.setLineWidth(1.2)
            ctx.strokeEllipse(in: CGRect(x: glowCenter.x - radPx, y: glowCenter.y - radPx, width: radPx * 2, height: radPx * 2))
        }

        ctx.restoreGState()
    }

    // MARK: - 2. QQ-Music Style Color-Matched Translucent Vinyl Platter + Floating Tracklist + Single-Row Large Covers

    private func drawQQStyleTurntableAndSingleRowCovers(_ ctx: CGContext,
                                                        albums: [ArknightsMusicAsset.AlbumItem],
                                                        baseIdx: Int,
                                                        frac: Double,
                                                        accent: (Double, Double, Double),
                                                        time: Double,
                                                        reducedMotion: Bool) {
        let currAlbum = albums[baseIdx]
        let nextAlbum = albums[(baseIdx + 1) % albums.count]

        // ── A. Left Oversized Color-Matched Translucent Vinyl Disc (`center: (262, 240), diameter: 452 px`) ──
        let discCenter = CGPoint(x: 262.0, y: 240.0)
        let outerRadius: CGFloat = 226.0
        drawColorMatchedTranslucentVinyl(ctx,
                                         center: discCenter,
                                         outerRadius: outerRadius,
                                         currAlbum: currAlbum,
                                         nextAlbum: nextAlbum,
                                         frac: frac,
                                         accent: accent,
                                         time: time,
                                         reducedMotion: reducedMotion)

        // ── B. Center Frameless Editorial Tracklist & Lyric Spotlight (`x: 528 .. 985`) ──
        drawEditorialTrackSpotlight(ctx,
                                    currAlbum: currAlbum,
                                    nextAlbum: nextAlbum,
                                    activeIndex: baseIdx,
                                    totalCount: albums.count,
                                    frac: frac,
                                    accent: accent,
                                    time: time,
                                    reducedMotion: reducedMotion)

        // ── C. Right Single-Row Oversized Square Album Cover Ribbon (`x: 1005 .. 1920`) ──
        // Single row of large `308 × 308` square covers (starts with the next upcoming albums so there's no tiny 2-row clutter!)
        let coverSize: CGFloat = 308.0
        let pitch: Double = 356.0
        let startX: Double = 1030.0
        let cardY: CGFloat = 62.0

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 995, y: 0, width: 925, height: 480))

        for slot in 0...3 {
            let albumIdx = (baseIdx + 1 + slot) % albums.count
            let item = albums[albumIdx]
            let drawX = CGFloat(startX + (Double(slot) - frac) * pitch)
            if drawX > 1940 || drawX + coverSize < 960 {
                continue
            }

            let cardRect = CGRect(x: drawX, y: cardY, width: coverSize, height: coverSize)
            drawSingleRowLargeAlbumCard(ctx,
                                        album: item,
                                        rect: cardRect,
                                        isNextUp: slot == 0,
                                        time: time,
                                        reducedMotion: reducedMotion)
        }

        ctx.restoreGState()
    }

    // MARK: - Translucent Color-Matched Vinyl Record (QQ Music Aesthetic)

    private func drawColorMatchedTranslucentVinyl(_ ctx: CGContext,
                                                  center: CGPoint,
                                                  outerRadius: CGFloat,
                                                  currAlbum: ArknightsMusicAsset.AlbumItem,
                                                  nextAlbum: ArknightsMusicAsset.AlbumItem,
                                                  frac: Double,
                                                  accent: (Double, Double, Double),
                                                  time: Double,
                                                  reducedMotion: Bool) {
        let r = CGFloat(accent.0)
        let g = CGFloat(accent.1)
        let b = CGFloat(accent.2)

        // Boost color saturation & lightness slightly so the translucent vinyl rim glows like jade/amber/crystal glass
        let maxC = max(r, max(g, b))
        let boost = maxC > 0.05 ? min(1.35, 0.88 / maxC) : 1.0
        let vr = min(1.0, r * boost)
        let vg = min(1.0, g * boost)
        let vb = min(1.0, b * boost)

        ctx.saveGState()

        // 1. Soft outer ambient shadow + frosted halo ring around the platter
        let shadowRect = CGRect(x: center.x - outerRadius - 8, y: center.y - outerRadius - 8,
                                width: (outerRadius + 8) * 2, height: (outerRadius + 8) * 2)
        ctx.setFillColor(CGColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 0.35))
        ctx.fillEllipse(in: shadowRect.offsetBy(dx: 0, dy: 6))

        // 2. Translucent Color-Matched Outer Vinyl Ring (`outerRadius = 226`, inner art radius = `144`)
        let discRect = CGRect(x: center.x - outerRadius, y: center.y - outerRadius,
                              width: outerRadius * 2, height: outerRadius * 2)
        let discPath = CGPath(ellipseIn: discRect, transform: nil)
        ctx.saveGState()
        ctx.addPath(discPath)
        ctx.clip()

        // Radial gradient across the colored translucent vinyl body (matching QQ Music's jade/teal/amber vinyl ring!)
        let vinylEdge = CGColor(red: vr * 0.72 + 0.12, green: vg * 0.72 + 0.14, blue: vb * 0.72 + 0.16, alpha: 0.88)
        let vinylMid  = CGColor(red: vr * 0.92 + 0.08, green: vg * 0.92 + 0.10, blue: vb * 0.92 + 0.12, alpha: 0.78)
        let vinylCore = CGColor(red: vr * 0.58 + 0.05, green: vg * 0.58 + 0.06, blue: vb * 0.58 + 0.08, alpha: 0.94)
        if let vGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [vinylCore, vinylMid, vinylEdge] as CFArray,
                                  locations: [0.55, 0.82, 1.0]) {
            ctx.drawRadialGradient(vGrad,
                                   startCenter: center, startRadius: outerRadius * 0.55,
                                   endCenter: center, endRadius: outerRadius,
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }

        // Rotating diagonal silk-sheen light reflections & fine concentric vinyl grooves
        let spinAngle = reducedMotion ? 0.0 : CGFloat(time * 1.40)
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: spinAngle)

        // Two opposing soft white specular reflection fans across the colored vinyl
        for fan in 0..<2 {
            let baseA = CGFloat(fan) * .pi
            for slice in -6...6 {
                let a1 = baseA + CGFloat(slice) * 0.042
                let a2 = a1 + 0.038
                let alpha = CGFloat(max(0.0, 0.16 - abs(Double(slice)) * 0.022))
                let path = CGMutablePath()
                path.move(to: .zero)
                path.addArc(center: .zero, radius: outerRadius, startAngle: a1, endAngle: a2, clockwise: false)
                path.closeSubpath()
                ctx.setFillColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: alpha))
                ctx.addPath(path)
                ctx.fillPath()
            }
        }

        // Delicate concentric vinyl micro-grooves (`r = 148 .. 220`)
        for idx in 0..<18 {
            let gr = 150.0 + CGFloat(idx) * 4.1
            let isBand = (idx % 5 == 0)
            let gCol = isBand
                ? CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22)
                : CGColor(red: vr * 0.35, green: vg * 0.35, blue: vb * 0.35, alpha: 0.28)
            ctx.setStrokeColor(gCol)
            ctx.setLineWidth(isBand ? 1.3 : 0.75)
            ctx.strokeEllipse(in: CGRect(x: -gr, y: -gr, width: gr * 2, height: gr * 2))
        }

        ctx.restoreGState()
        ctx.restoreGState()

        // Outer glass rim highlight
        ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.42))
        ctx.setLineWidth(2.0)
        ctx.strokeEllipse(in: discRect)

        // Inner colored collar ring separating the vinyl grooves from the huge center album artwork (`radius = 146`)
        let collarRadius: CGFloat = 148.0
        let collarRect = CGRect(x: center.x - collarRadius, y: center.y - collarRadius,
                                width: collarRadius * 2, height: collarRadius * 2)
        ctx.setStrokeColor(CGColor(red: vr * 0.65, green: vg * 0.65, blue: vb * 0.65, alpha: 0.85))
        ctx.setLineWidth(8.0)
        ctx.strokeEllipse(in: collarRect)

        // 3. Huge Circular Spinning Official Album Artwork (`diameter = 286 px`, just like QQ Music!)
        let artRadius: CGFloat = 143.0
        let artRect = CGRect(x: -artRadius, y: -artRadius, width: artRadius * 2, height: artRadius * 2)
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: spinAngle)
        ctx.addPath(CGPath(ellipseIn: artRect, transform: nil))
        ctx.clip()

        drawCGImage(ctx, currAlbum.coverImage, in: artRect)
        if frac > 0.01 && currAlbum.id != nextAlbum.id {
            ctx.saveGState()
            ctx.setAlpha(CGFloat(frac))
            drawCGImage(ctx, nextAlbum.coverImage, in: artRect)
            ctx.restoreGState()
        }
        ctx.restoreGState()

        // Crisp inner white/gold hairline ring around the circular album artwork
        ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.65))
        ctx.setLineWidth(1.8)
        ctx.strokeEllipse(in: CGRect(x: center.x - artRadius, y: center.y - artRadius,
                                     width: artRadius * 2, height: artRadius * 2))

        ctx.restoreGState()
    }

    // MARK: - Center Editorial Typography & Highlighted Track/Lyric Lines (QQ Music Layout)

    private func drawEditorialTrackSpotlight(_ ctx: CGContext,
                                             currAlbum: ArknightsMusicAsset.AlbumItem,
                                             nextAlbum: ArknightsMusicAsset.AlbumItem,
                                             activeIndex: Int,
                                             totalCount: Int,
                                             frac: Double,
                                             accent: (Double, Double, Double),
                                             time: Double,
                                             reducedMotion: Bool) {
        let displayAlbum = frac > 0.5 ? nextAlbum : currAlbum
        let textAlpha = CGFloat(1.0 - min(1.0, abs(frac - 0.5) < 0.15 ? (0.15 - abs(frac - 0.5)) * 4.0 : 0.0))

        let r = CGFloat(accent.0)
        let g = CGFloat(accent.1)
        let b = CGFloat(accent.2)
        let maxC = max(r, max(g, b))
        let boost = maxC > 0.05 ? min(1.4, 0.95 / maxC) : 1.0
        let themeBright = CGColor(red: min(1.0, r * boost + 0.12),
                                  green: min(1.0, g * boost + 0.12),
                                  blue: min(1.0, b * boost + 0.12),
                                  alpha: textAlpha)

        let leftX: CGFloat = 532.0
        let maxW: CGFloat = 445.0

        // 1. Top MSR Hi-Res Pill & Archive Counter
        let badgeRect = CGRect(x: leftX, y: 58, width: 112, height: 22)
        let badgePath = CGPath(roundedRect: badgeRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(themeBright.copy(alpha: 0.18) ?? themeBright)
        ctx.addPath(badgePath)
        ctx.fillPath()
        ctx.setStrokeColor(themeBright.copy(alpha: 0.75) ?? themeBright)
        ctx.setLineWidth(1.1)
        ctx.addPath(badgePath)
        ctx.strokePath()

        Draw.centeredText(ctx, "MSR · HI-RES",
                          cx: Int(badgeRect.midX), y: Int(badgeRect.minY + 4),
                          font: .systemFont(ofSize: 10.5, weight: .bold),
                          color: themeBright)

        Draw.text(ctx, String(format: "ALBUM %02d / %02d", activeIndex + 1, totalCount),
                  x: Int(badgeRect.maxX + 12), y: Int(badgeRect.minY + 4),
                  font: .monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold),
                  color: CGColor(red: 0.88, green: 0.90, blue: 0.94, alpha: 0.72 * textAlpha))

        // 2. Large Editorial Album Title (`32pt heavy`, clean white with subtle shadow)
        let titleStr = truncateText(displayAlbum.title, maxWidth: maxW, font: .systemFont(ofSize: 32.0, weight: .heavy))
        Draw.text(ctx, titleStr,
                  x: Int(leftX), y: 94,
                  font: .systemFont(ofSize: 32.0, weight: .heavy),
                  color: CGColor(red: 0.99, green: 0.99, blue: 1.0, alpha: textAlpha))

        // 3. Artist / Subtitle (`15pt medium`)
        let subStr = truncateText(displayAlbum.subtitle, maxWidth: maxW, font: .systemFont(ofSize: 15.0, weight: .medium))
        Draw.text(ctx, subStr,
                  x: Int(leftX), y: 140,
                  font: .systemFont(ofSize: 15.0, weight: .medium),
                  color: CGColor(red: 0.84, green: 0.87, blue: 0.92, alpha: 0.85 * textAlpha))

        // 4. QQ-Music Style Lyric / Featured Track Progression (`y: 196 .. 335`)
        // Highlights the active track line in large bold theme-colored karaoke sweep, with neighboring tracks in soft frosted grey!
        let tracks = displayAlbum.featuredTracks.isEmpty ? [displayAlbum.title] : displayAlbum.featuredTracks
        let activeTrackIdx = Int(floor(time / 2.2)) % max(1, tracks.count)
        let sweepProgress = CGFloat((time / 2.2) - floor(time / 2.2))

        var curY: CGFloat = 194.0
        for idx in 0..<min(4, tracks.count) {
            let tName = tracks[idx]
            let isCurrent = (idx == activeTrackIdx)
            if isCurrent {
                let font = NSFont.systemFont(ofSize: 21.0, weight: .bold)
                let lineStr = truncateText("♪  \(tName)", maxWidth: maxW, font: font)
                // Base white/silver text
                Draw.text(ctx, lineStr,
                          x: Int(leftX), y: Int(curY),
                          font: font,
                          color: CGColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 0.95 * textAlpha))

                // QQ-Music style theme-colored progressive highlight sweep across the active track line!
                let lineW = (lineStr as NSString).size(withAttributes: [.font: font]).width
                let highlightW = lineW * min(1.0, 0.35 + sweepProgress * 0.65)
                ctx.saveGState()
                ctx.clip(to: CGRect(x: leftX, y: curY - 4, width: highlightW, height: 32))
                Draw.text(ctx, lineStr,
                          x: Int(leftX), y: Int(curY),
                          font: font,
                          color: themeBright)
                ctx.restoreGState()
                curY += 40.0
            } else {
                let font = NSFont.systemFont(ofSize: 15.5, weight: .medium)
                let lineStr = truncateText("0\(idx + 1).  \(tName)", maxWidth: maxW, font: font)
                Draw.text(ctx, lineStr,
                          x: Int(leftX), y: Int(curY),
                          font: font,
                          color: CGColor(red: 0.82, green: 0.85, blue: 0.90, alpha: 0.56 * textAlpha))
                curY += 32.0
            }
        }

        // 5. Sleek Frosted-Glass Acoustic Waveform Bar at Bottom (`y: 378 .. 418`)
        let barCount = 28
        let barW: CGFloat = 6.0
        let barGap: CGFloat = 7.5
        let baseWaveY: CGFloat = 418.0
        for bIdx in 0..<barCount {
            let wave1 = sin(time * 4.2 + Double(bIdx) * 0.45)
            let wave2 = cos(time * 2.7 - Double(bIdx) * 0.31)
            let env = sin(Double(bIdx) / Double(barCount - 1) * .pi)
            let norm = reducedMotion ? (0.35 * env) : max(0.12, (0.5 + 0.32 * wave1 + 0.18 * wave2) * env)
            let h = CGFloat(6.0 + norm * 34.0)
            let bx = leftX + CGFloat(bIdx) * (barW + barGap)
            let bRect = CGRect(x: bx, y: baseWaveY - h, width: barW, height: h)
            let bPath = CGPath(roundedRect: bRect, cornerWidth: 3, cornerHeight: 3, transform: nil)
            ctx.setFillColor(bIdx % 2 == 0 ? themeBright : (themeBright.copy(alpha: 0.55) ?? themeBright))
            ctx.addPath(bPath)
            ctx.fillPath()
        }
    }

    // MARK: - Single-Row Oversized Square Album Card (`308 × 308` with Peeking Color-Matched Vinyl)

    private func drawSingleRowLargeAlbumCard(_ ctx: CGContext,
                                             album: ArknightsMusicAsset.AlbumItem,
                                             rect: CGRect,
                                             isNextUp: Bool,
                                             time: Double,
                                             reducedMotion: Bool) {
        let r = CGFloat(album.accentColorRGB.0)
        let g = CGFloat(album.accentColorRGB.1)
        let b = CGFloat(album.accentColorRGB.2)
        let maxC = max(r, max(g, b))
        let boost = maxC > 0.05 ? min(1.35, 0.90 / maxC) : 1.0
        let vr = min(1.0, r * boost)
        let vg = min(1.0, g * boost)
        let vb = min(1.0, b * boost)
        let themeCol = CGColor(red: vr, green: vg, blue: vb, alpha: 1.0)

        // 1. Peeking Color-Matched Translucent Vinyl Disc on the right edge of the square sleeve
        let peekCenter = CGPoint(x: rect.maxX - 88, y: rect.midY)
        let peekRadius = rect.height * 0.44
        let peekRect = CGRect(x: peekCenter.x - peekRadius, y: peekCenter.y - peekRadius,
                              width: peekRadius * 2, height: peekRadius * 2)
        ctx.saveGState()
        ctx.setFillColor(CGColor(red: vr * 0.78 + 0.10, green: vg * 0.78 + 0.12, blue: vb * 0.78 + 0.14, alpha: 0.86))
        ctx.fillEllipse(in: peekRect)
        ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.38))
        ctx.setLineWidth(1.5)
        ctx.strokeEllipse(in: peekRect)
        for gIdx in 1...4 {
            let gr = peekRadius * (0.55 + CGFloat(gIdx) * 0.09)
            ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.18))
            ctx.setLineWidth(0.9)
            ctx.strokeEllipse(in: CGRect(x: peekCenter.x - gr, y: peekCenter.y - gr, width: gr * 2, height: gr * 2))
        }
        ctx.restoreGState()

        // 2. Crisp Oversized Square Album Cover (`308 × 308`)
        let cornerRadius: CGFloat = 14.0
        let coverPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

        // Soft drop shadow under sleeve
        ctx.saveGState()
        ctx.setFillColor(CGColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 0.42))
        ctx.addPath(CGPath(roundedRect: rect.offsetBy(dx: 0, dy: 8), cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil))
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(coverPath)
        ctx.clip()
        drawCGImage(ctx, album.coverImage, in: rect)

        // Subtle bottom gradient inside the square cover only for the bottom 54px so the cover artwork stays 85% unobstructed!
        let botGradRect = CGRect(x: rect.minX, y: rect.maxY - 64, width: rect.width, height: 64)
        if let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [CGColor(red: 0, green: 0, blue: 0, alpha: 0.0),
                                        CGColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 0.78)] as CFArray,
                               locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(bg,
                                   start: CGPoint(x: rect.midX, y: botGradRect.minY),
                                   end: CGPoint(x: rect.midX, y: botGradRect.maxY),
                                   options: [])
        }

        // Top-left `"NEXT UP"` frosted pill on the immediate upcoming album
        if isNextUp {
            let pill = CGRect(x: rect.minX + 12, y: rect.minY + 12, width: 78, height: 22)
            let pPath = CGPath(roundedRect: pill, cornerWidth: 6, cornerHeight: 6, transform: nil)
            ctx.setFillColor(CGColor(red: 0.06, green: 0.07, blue: 0.09, alpha: 0.78))
            ctx.addPath(pPath)
            ctx.fillPath()
            ctx.setStrokeColor(themeCol)
            ctx.setLineWidth(1.2)
            ctx.addPath(pPath)
            ctx.strokePath()
            Draw.centeredText(ctx, "NEXT UP",
                              cx: Int(pill.midX), y: Int(pill.minY + 4),
                              font: .systemFont(ofSize: 10.0, weight: .bold),
                              color: themeCol)
        }

        ctx.restoreGState()

        // Frosted glass border around the square album cover
        ctx.setStrokeColor(isNextUp ? themeCol : CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.35))
        ctx.setLineWidth(isNextUp ? 2.2 : 1.4)
        ctx.addPath(coverPath)
        ctx.strokePath()

        // 3. Clean Caption Below the Square Cover (`y: rect.maxY + 12 .. 450`)
        let titleStr = truncateText(album.title, maxWidth: rect.width, font: .systemFont(ofSize: 18.0, weight: .bold))
        Draw.text(ctx, titleStr,
                  x: Int(rect.minX + 2), y: Int(rect.maxY + 12),
                  font: .systemFont(ofSize: 18.0, weight: .bold),
                  color: CGColor(red: 0.99, green: 0.99, blue: 1.0, alpha: 0.96))

        let trackLine = album.featuredTracks.first ?? album.subtitle
        let subStr = truncateText("♪  \(trackLine)", maxWidth: rect.width, font: .systemFont(ofSize: 13.5, weight: .medium))
        Draw.text(ctx, subStr,
                  x: Int(rect.minX + 2), y: Int(rect.maxY + 37),
                  font: .systemFont(ofSize: 13.5, weight: .medium),
                  color: themeCol)
    }

    // MARK: - Mode 2: Full-Screen Single-Row Giant Album Sleeve + Half-Slid Color-Matched Vinyl Ribbon (`348 × 348` covers)

    private func drawSingleRowGiantAlbumRibbon(_ ctx: CGContext,
                                               albums: [ArknightsMusicAsset.AlbumItem],
                                               baseIdx: Int,
                                               frac: Double,
                                               accent: (Double, Double, Double),
                                               time: Double,
                                               reducedMotion: Bool) {
        let coverSize: CGFloat = 344.0
        let pitch: Double = 468.0
        let startX: Double = 48.0
        let cardY: CGFloat = 42.0

        for slot in -1...4 {
            let wrappedIdx = ((baseIdx + slot) % albums.count + albums.count) % albums.count
            let item = albums[wrappedIdx]
            let drawX = CGFloat(startX + (Double(slot) - frac) * pitch)
            if drawX > 1940 || drawX + 450 < -20 {
                continue
            }

            let rect = CGRect(x: drawX, y: cardY, width: coverSize, height: coverSize)

            // Draw a larger half-slid-out spinning color-matched vinyl disc on the right of each giant 344×344 cover!
            let discCenter = CGPoint(x: rect.maxX + 18, y: rect.midY)
            drawColorMatchedTranslucentVinyl(ctx,
                                             center: discCenter,
                                             outerRadius: 156.0,
                                             currAlbum: item,
                                             nextAlbum: item,
                                             frac: 0.0,
                                             accent: item.accentColorRGB,
                                             time: time + Double(wrappedIdx) * 0.4,
                                             reducedMotion: reducedMotion)

            drawSingleRowLargeAlbumCard(ctx,
                                        album: item,
                                        rect: rect,
                                        isNextUp: slot == 0,
                                        time: time,
                                        reducedMotion: reducedMotion)
        }
    }

    // MARK: - Helpers

    static func truncate(_ text: String, maxWidth: CGFloat, font: NSFont) -> String {
        if (text as NSString).size(withAttributes: [.font: font]).width <= maxWidth {
            return text
        }
        var current = text
        while current.count > 1 {
            current.removeLast()
            let candidate = current + "…"
            if (candidate as NSString).size(withAttributes: [.font: font]).width <= maxWidth {
                return candidate
            }
        }
        return text
    }

    private func truncateText(_ text: String, maxWidth: CGFloat, font: NSFont) -> String {
        return Self.truncate(text, maxWidth: maxWidth, font: font)
    }

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }
}
