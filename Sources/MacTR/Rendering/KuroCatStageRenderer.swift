// KuroCatStageRenderer.swift — Standalone 1920 × 480 KuroCat Typing Companion Stage (打字小黑猫)
//
// Renders the real-time 2.5D KuroCat typing companion (`KuroCatCore`, MIT License)
// seated on selectable hand-drawn 2D anime desk themes (`KuroCatDeskTheme`:
// 东京夜色工位 / 雨日咖啡书桌), with:
//   · Live turntable animation: spinning album cover label inside the physical vinyl
//     record player + floating music notes + synchronized cat headphones & rhythm sway.
//   · Live flip clock (Tokyo theme) / clean desk telemetry (KPM, today's keystrokes,
//     sparkline bars, mood pill, and live Now Playing track banner + progress bar).
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation
import KuroCatCore

/**
 * 60fps CoreGraphics renderer for the standalone KuroCat Typing Companion (`打字小黑猫`) scene.
 *
 * @author liuyuxiang
 */
final class KuroCatStageRenderer {

    private var kpmHistory: [Int] = Array(repeating: 0, count: 22)
    private var lastSampleTime: Double = 0.0
    private var vinylAngle: CGFloat = 0.0
    private var lastFrameTime: Double = 0.0

    func draw(_ ctx: CGContext, entries agents: [AgentEntry], time: Double,
              demo: Bool, reducedMotion: Bool) {
        let theme = KuroCatDeskTheme.current
        let live = NowPlayingService.shared.currentTrack()
        let hasLive = live?.hasValidTrack == true
        let isPlaying = (hasLive && live?.isPlaying == true) || demo

        let dt: Double
        if lastFrameTime == 0 {
            dt = 1.0 / 30.0
        } else {
            dt = max(0.001, min(0.1, time - lastFrameTime))
        }
        lastFrameTime = time

        if isPlaying && !reducedMotion {
            // 33.3 RPM ≈ 3.49 rad/s; slightly gentle visual spin
            vinylAngle = (vinylAngle + CGFloat(dt * 1.45)).truncatingRemainder(dividingBy: .pi * 2)
        }

        // 1. Hand-drawn 2D Desk Theme Backdrop (1920 × 480)
        drawDeskBackdrop(ctx, theme: theme, time: time, isPlaying: isPlaying, reducedMotion: reducedMotion)

        // 1b. Living Window Weather for Ghibli Cafe (cycles gently: light rain -> heavy rain -> clearing -> warm sunbeams!)
        if theme == .ghibliCafe && !reducedMotion {
            drawCafeWindowWeather(ctx, time: time)
        }

        // 2. Physical Turntable Live Overlay (spinning album cover label + cafe lid album & track plaque + floating notes)
        let coverImg = (hasLive ? live?.artwork : nil) ?? ArknightsMusicAsset.albums.first?.coverImage
        drawTurntableLiveOverlay(ctx, theme: theme, live: live, hasLive: hasLive, cover: coverImg, isPlaying: isPlaying, time: time, reducedMotion: reducedMotion)

        // 3. Tokyo Theme Physical Flip Clock Live Time
        if theme == .tokyoNeon {
            drawTokyoFlipClock(ctx)
        }

        // 4. Center Full-Height KuroCat 2.5D Stage (sits naturally on the center wooden/neon desk)
        let catRect = CGRect(x: 618, y: 28, width: 612, height: 444)
        let snap = KuroCatBridge.shared.stepAndDraw(
            in: ctx,
            targetRect: catRect,
            demo: demo,
            reducedMotion: reducedMotion,
            isMusicPlaying: isPlaying
        )

        if time - lastSampleTime >= 0.45 || lastSampleTime == 0 {
            lastSampleTime = time
            let val = demo ? max(85, Int(135 + 45 * sin(time * 1.7))) : snap.kpm
            kpmHistory.removeFirst()
            kpmHistory.append(val)
        }

        // 5. Left Physical Desk Flip Calendar (sits on the desk left of the cat, zero floating HUD glass)
        drawPhysicalDeskCalendar(ctx, theme: theme, snap: snap, demo: demo)

        // 6. Right Now Playing Banner (Tokyo only; Cafe puts cover + title/artist directly on the suitcase turntable lid!)
        if theme == .tokyoNeon {
            drawNowPlayingHUD(ctx, theme: theme, live: live, hasLive: hasLive, isPlaying: isPlaying, time: time, reducedMotion: reducedMotion)
        }

        // 7. MV-style Top-Center Big Subtitle Lyrics (clean sky band above the cat, max readability)
        if hasLive, let lyrCtx = LyricsService.shared.currentContext(for: live) {
            drawSubtitleLyrics(ctx, theme: theme, context: lyrCtx)
        }
    }

    // MARK: - 1. Desk Theme Backdrop

    private func drawDeskBackdrop(_ ctx: CGContext, theme: KuroCatDeskTheme,
                                  time: Double, isPlaying: Bool, reducedMotion: Bool) {
        if let bg = KuroCatDeskAsset.image(for: theme) {
            drawCGImage(ctx, bg, in: CGRect(x: 0, y: 0, width: 1920, height: 480))
        } else {
            ctx.setFillColor(CGColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1.0))
            ctx.fill(CGRect(x: 0, y: 0, width: 1920, height: 480))
        }

        // Subtle music-reactive ambient glow around the turntable when playing
        if isPlaying && !reducedMotion {
            let cs = CGColorSpaceCreateDeviceRGB()
            let pulse = CGFloat(0.75 + 0.25 * sin(time * 3.8))
            let center: CGPoint
            let glowColor: CGColor
            switch theme {
            case .tokyoNeon:
                center = CGPoint(x: 1756, y: 318)
                glowColor = CGColor(red: 0.28, green: 0.90, blue: 0.98, alpha: 0.16 * pulse)
            case .ghibliCafe:
                center = CGPoint(x: 1742, y: 266)
                glowColor = CGColor(red: 1.0, green: 0.80, blue: 0.42, alpha: 0.16 * pulse)
            }
            let clear = glowColor.copy(alpha: 0.0)!
            if let grad = CGGradient(colorsSpace: cs, colors: [glowColor, clear] as CFArray, locations: [0.0, 1.0]) {
                ctx.drawRadialGradient(grad, startCenter: center, startRadius: 12,
                                       endCenter: center, endRadius: 190, options: [])
            }
        }
    }

    // MARK: - 1b. Living Window Weather for Ghibli Cafe (Visible Rain Intensity + Clearing Sunbeams)

    private func drawCafeWindowWeather(_ ctx: CGContext, time: Double) {
        // 48-second organic weather cycle so you can clearly see weather shifts:
        //   0.00 .. 0.30 : cozy steady rain
        //   0.30 .. 0.54 : heavy rainstorm (dense fast streaks + cool overcast tint + windowpane droplets)
        //   0.54 .. 0.68 : rain tapering off, sky warming
        //   0.68 .. 1.00 : sunny clearing with warm golden sunbeams + floating dust motes
        let phase = (time.truncatingRemainder(dividingBy: 48.0)) / 48.0

        let rainIntensity: CGFloat
        let sunIntensity: CGFloat
        if phase < 0.30 {
            rainIntensity = 0.55
            sunIntensity = 0.0
        } else if phase < 0.54 {
            let t = (phase - 0.30) / 0.24
            rainIntensity = CGFloat(0.55 + 0.45 * sin(t * .pi))
            sunIntensity = 0.0
        } else if phase < 0.68 {
            let t = (phase - 0.54) / 0.14
            rainIntensity = CGFloat(0.55 * (1.0 - t))
            sunIntensity = CGFloat(0.40 * t)
        } else {
            let t = (phase - 0.68) / 0.32
            rainIntensity = 0.0
            sunIntensity = CGFloat(0.40 + 0.60 * sin(min(1.0, t * 1.1) * .pi))
        }

        // Window glass area in the cafe background (between left wall and right wall, above desk)
        let winRect = CGRect(x: 240, y: 0, width: 1210, height: 325)
        let cs = CGColorSpaceCreateDeviceRGB()

        ctx.saveGState()
        ctx.clip(to: winRect)

        // Subtle atmospheric overcast wash during heavier rain
        if rainIntensity > 0.35 {
            let coolAlpha = (rainIntensity - 0.35) * 0.34
            ctx.setFillColor(CGColor(red: 0.06, green: 0.12, blue: 0.22, alpha: coolAlpha))
            ctx.fill(winRect)
        }

        // Crisp, clearly visible animated diagonal rain streaks scaled by rainIntensity
        if rainIntensity > 0.05 {
            let dropCount = Int(38 + rainIntensity * 72)
            let speed = 420.0 + Double(rainIntensity) * 460.0
            ctx.setLineCap(.round)
            for i in 0..<dropCount {
                let seed = Double(i) * 1.61803398875
                let fracX = (seed * 7.31).truncatingRemainder(dividingBy: 1.0)
                let fracY = ((seed * 3.97) + time * (speed / 360.0) * (0.80 + 0.40 * (seed.truncatingRemainder(dividingBy: 1.0)))).truncatingRemainder(dividingBy: 1.0)
                let x = winRect.minX + CGFloat(fracX) * (winRect.width + 90) - 20
                let y = winRect.minY + CGFloat(fracY) * (winRect.height + 70) - 35
                let len = CGFloat(22.0 + rainIntensity * 34.0) * CGFloat(0.75 + 0.5 * ((seed * 11.3).truncatingRemainder(dividingBy: 1.0)))
                let dx = -len * 0.22
                let dy = len
                let alpha = (0.36 + rainIntensity * 0.40) * CGFloat(0.65 + 0.35 * ((seed * 5.7).truncatingRemainder(dividingBy: 1.0)))
                ctx.setStrokeColor(CGColor(red: 0.90, green: 0.96, blue: 1.0, alpha: alpha))
                ctx.setLineWidth(rainIntensity > 0.70 ? 2.4 : 1.8)
                ctx.move(to: CGPoint(x: x, y: y))
                ctx.addLine(to: CGPoint(x: x + dx, y: y + dy))
                ctx.strokePath()
            }

            // Soft slowly trickling raindrops on the window glass
            let beadCount = Int(10 + rainIntensity * 16)
            for i in 0..<beadCount {
                let s = Double(i) * 3.14159 + 0.7
                let bx = winRect.minX + CGFloat((s * 0.43).truncatingRemainder(dividingBy: 1.0)) * winRect.width
                let by = winRect.minY + CGFloat(((s * 0.29) + time * 0.045).truncatingRemainder(dividingBy: 1.0)) * winRect.height
                let r = CGFloat(2.0 + (s.truncatingRemainder(dividingBy: 1.8)))
                ctx.setFillColor(CGColor(red: 0.94, green: 0.98, blue: 1.0, alpha: 0.30 + rainIntensity * 0.28))
                ctx.fillEllipse(in: CGRect(x: bx - r, y: by - r * 1.4, width: r * 2, height: r * 2.8))
            }
        }

        // Warm golden clearing sunlight + diagonal volumetric sunbeams
        if sunIntensity > 0.03 {
            let topGlow = CGColor(red: 1.0, green: 0.90, blue: 0.56, alpha: sunIntensity * 0.36)
            let botClear = CGColor(red: 1.0, green: 0.84, blue: 0.46, alpha: 0.0)
            if let grad = CGGradient(colorsSpace: cs, colors: [topGlow, botClear] as CFArray, locations: [0.0, 1.0]) {
                ctx.drawLinearGradient(grad, start: CGPoint(x: winRect.minX + 160, y: 0),
                                       end: CGPoint(x: winRect.minX + 540, y: winRect.maxY), options: [])
            }

            // Diagonal volumetric rays streaming through the cafe window
            let rayXs: [CGFloat] = [310, 540, 800, 1080]
            for (idx, rx) in rayXs.enumerated() {
                let shimmer = CGFloat(0.78 + 0.22 * sin(time * 0.8 + Double(idx) * 1.4))
                let rayAlpha = sunIntensity * 0.26 * shimmer
                let rayW: CGFloat = (idx % 2 == 0) ? 115 : 78
                ctx.saveGState()
                let path = CGMutablePath()
                path.move(to: CGPoint(x: rx, y: 0))
                path.addLine(to: CGPoint(x: rx + rayW, y: 0))
                path.addLine(to: CGPoint(x: rx + rayW + 190, y: winRect.maxY))
                path.addLine(to: CGPoint(x: rx + 190, y: winRect.maxY))
                path.closeSubpath()
                ctx.addPath(path)
                ctx.clip()
                let rTop = CGColor(red: 1.0, green: 0.94, blue: 0.70, alpha: rayAlpha)
                let rBot = CGColor(red: 1.0, green: 0.86, blue: 0.52, alpha: 0.0)
                if let rGrad = CGGradient(colorsSpace: cs, colors: [rTop, rBot] as CFArray, locations: [0.0, 1.0]) {
                    ctx.drawLinearGradient(rGrad, start: CGPoint(x: rx, y: 0),
                                           end: CGPoint(x: rx + 190, y: winRect.maxY), options: [])
                }
                ctx.restoreGState()
            }

            // Floating sunlit dust motes
            for i in 0..<24 {
                let s = Double(i) * 2.317
                let mx = winRect.minX + CGFloat(((s * 0.37) + sin(time * 0.18 + s) * 0.04).truncatingRemainder(dividingBy: 1.0)) * winRect.width
                let my = winRect.minY + 26 + CGFloat(((s * 0.61) + time * 0.018).truncatingRemainder(dividingBy: 1.0)) * (winRect.height - 46)
                let tw = CGFloat(0.45 + 0.55 * sin(time * 1.8 + s * 3.0))
                let rad = CGFloat(2.0 + (s.truncatingRemainder(dividingBy: 2.2)))
                ctx.setFillColor(CGColor(red: 1.0, green: 0.95, blue: 0.74, alpha: sunIntensity * 0.72 * tw))
                ctx.fillEllipse(in: CGRect(x: mx - rad, y: my - rad, width: rad * 2, height: rad * 2))
            }
        }

        ctx.restoreGState()
    }

    // MARK: - 2. Physical Turntable Live Overlay

    private func drawTurntableLiveOverlay(_ ctx: CGContext, theme: KuroCatDeskTheme,
                                          live: NowPlayingTrack?, hasLive: Bool,
                                          cover: CGImage?, isPlaying: Bool,
                                          time: Double, reducedMotion: Bool) {
        // 1) For Cafe suitcase turntable, place album cover (left) + title/artist (right) directly on the angled lid surface
        // Measured lid plane from debug-cafe-lid-grid.png: top edge slopes UP-right (dy/dx ≈ -0.233), left edge leans slightly left (dx/dy ≈ -0.09)
        if theme == .ghibliCafe {
            ctx.saveGState()
            // Anchor at the inner-left of the open wooden lid (1702, 134) and align to the exact lid perspective
            ctx.translateBy(x: 1702, y: 134)
            let lidPersp = CGAffineTransform(a: 0.96, b: -0.228, c: -0.085, d: 0.96, tx: 0, ty: 0)
            ctx.concatenate(lidPersp)

            // Album sleeve on the left half of the lid (flat against the wood, no floating box)
            let coverRect = CGRect(x: 4, y: 8, width: 88, height: 88)
            if let img = cover {
                ctx.saveGState()
                fillRounded(ctx, coverRect.offsetBy(dx: 2, dy: 3), radius: 5, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.30))
                let clipPath = CGPath(roundedRect: coverRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
                ctx.addPath(clipPath)
                ctx.clip()
                drawCGImage(ctx, img, in: coverRect)
                ctx.setFillColor(CGColor(red: 1.0, green: 0.93, blue: 0.78, alpha: 0.08))
                ctx.fill(coverRect)
                ctx.restoreGState()
                strokeRounded(ctx, coverRect, radius: 5, color: CGColor(red: 0.96, green: 0.88, blue: 0.72, alpha: 0.55), width: 1.2)
            }

            // Song title & artist painted directly on the wooden lid right next to the cover (zero floating panel!)
            let tx: CGFloat = 102
            let maxW: CGFloat = 114
            let titleStr = hasLive ? live!.title : "等待播放…"
            let artistStr = hasLive ? (live!.artist.isEmpty ? live!.album : live!.artist) : "黑胶待机中"

            let titleF = NSFont.systemFont(ofSize: 16.0, weight: .heavy)
            let artistF = NSFont.systemFont(ofSize: 12.0, weight: .semibold)
            let inkShadow = CGColor(red: 0.06, green: 0.03, blue: 0.01, alpha: 0.82)

            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 3, color: inkShadow)
            Draw.text(ctx, ArknightsMusicRenderer.truncate(titleStr, maxWidth: maxW, font: titleF),
                      x: Int(tx), y: 24, font: titleF,
                      color: CGColor(red: 0.99, green: 0.96, blue: 0.88, alpha: 0.96))
            Draw.text(ctx, ArknightsMusicRenderer.truncate(artistStr, maxWidth: maxW, font: artistF),
                      x: Int(tx), y: 48, font: artistF,
                      color: CGColor(red: 0.96, green: 0.84, blue: 0.58, alpha: 0.90))
            // Subtle progress hairline etched onto the lid below artist
            let lineRect = CGRect(x: tx, y: 72, width: maxW - 8, height: 3.5)
            fillRounded(ctx, lineRect, radius: 1.8, color: CGColor(red: 1.0, green: 0.94, blue: 0.82, alpha: 0.22))
            if let t = live, hasLive, t.progress > 0.005 {
                fillRounded(ctx, CGRect(x: lineRect.minX, y: lineRect.minY, width: max(4, lineRect.width * CGFloat(t.progress)), height: 3.5),
                            radius: 1.8, color: CGColor(red: 0.98, green: 0.82, blue: 0.44, alpha: 0.92))
            }
            ctx.restoreGState()

            ctx.restoreGState()
        }

        // 2) Spinning elliptical album label + subtle rotating vinyl highlight on the turntable platter
        let platterCenter: CGPoint
        let labelRx: CGFloat
        let discRx: CGFloat
        let discRy: CGFloat

        switch theme {
        case .tokyoNeon:
            platterCenter = CGPoint(x: 1756, y: 314)
            labelRx = 42
            discRx = 114
            discRy = 34
        case .ghibliCafe:
            platterCenter = CGPoint(x: 1728, y: 263)
            labelRx = 44
            discRx = 122
            discRy = 33
        }

        // Rotating specular sheen arc on vinyl grooves
        ctx.saveGState()
        ctx.translateBy(x: platterCenter.x, y: platterCenter.y)
        ctx.scaleBy(x: 1.0, y: discRy / discRx)

        if isPlaying {
            ctx.saveGState()
            ctx.rotate(by: vinylAngle)
            let sheenCol = theme == .tokyoNeon
                ? CGColor(red: 0.45, green: 0.95, blue: 1.0, alpha: 0.22)
                : CGColor(red: 1.0, green: 0.94, blue: 0.80, alpha: 0.22)
            ctx.setStrokeColor(sheenCol)
            ctx.setLineWidth(6.0)
            ctx.addArc(center: .zero, radius: discRx * 0.74, startAngle: 0.2, endAngle: 1.15, clockwise: false)
            ctx.strokePath()
            ctx.addArc(center: .zero, radius: discRx * 0.74, startAngle: .pi + 0.2, endAngle: .pi + 1.15, clockwise: false)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // Circular spinning album cover label at center of vinyl
        let labelR = labelRx
        let labelRect = CGRect(x: -labelR, y: -labelR, width: labelR * 2, height: labelR * 2)
        ctx.saveGState()
        ctx.addEllipse(in: labelRect)
        ctx.clip()
        ctx.rotate(by: vinylAngle)
        if let img = cover {
            drawCGImage(ctx, img, in: labelRect)
        } else {
            ctx.setFillColor(CGColor(red: 0.88, green: 0.36, blue: 0.28, alpha: 1.0))
            ctx.fill(labelRect)
        }
        ctx.restoreGState()

        // Center metal spindle pin
        ctx.setFillColor(CGColor(red: 0.88, green: 0.88, blue: 0.90, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: -4, y: -4, width: 8, height: 8))
        ctx.setFillColor(CGColor(red: 0.14, green: 0.14, blue: 0.16, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: -1.6, y: -1.6, width: 3.2, height: 3.2))
        ctx.restoreGState()

        // 3) Gentle floating music notes rising from the turntable when playing
        if isPlaying && !reducedMotion {
            let noteGlyphs = ["♪", "♫", "♩"]
            let noteCol = theme == .tokyoNeon
                ? CGColor(red: 0.42, green: 0.94, blue: 1.0, alpha: 1.0)
                : CGColor(red: 1.0, green: 0.88, blue: 0.56, alpha: 1.0)
            for i in 0..<3 {
                let phase = (time * 0.42 + Double(i) * 0.333).truncatingRemainder(dividingBy: 1.0)
                let alpha = CGFloat(sin(phase * .pi)) * 0.88
                let nx = platterCenter.x - 50 + CGFloat(i) * 44 + CGFloat(sin(phase * 5.2 + Double(i))) * 12
                let ny = platterCenter.y - 36 - CGFloat(phase) * 96
                Draw.text(ctx, noteGlyphs[i], x: Int(nx), y: Int(ny),
                          font: .systemFont(ofSize: 20, weight: .bold),
                          color: noteCol.copy(alpha: alpha)!)
            }
        }
    }

    // MARK: - 3. Tokyo Physical Flip Clock

    private func drawTokyoFlipClock(_ ctx: CGContext) {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let hh = String(format: "%02d", comps.hour ?? 0)
        let mm = String(format: "%02d", comps.minute ?? 0)

        let leftPlate = CGRect(x: 56, y: 63, width: 64, height: 55)
        let rightPlate = CGRect(x: 132, y: 63, width: 64, height: 55)

        for (plate, digits) in [(leftPlate, hh), (rightPlate, mm)] {
            fillRounded(ctx, plate, radius: 5, color: CGColor(red: 0.09, green: 0.10, blue: 0.13, alpha: 0.96))
            strokeRounded(ctx, plate, radius: 5, color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.10), width: 1.0)
            Draw.centeredText(ctx, digits, cx: Int(plate.midX), y: Int(plate.minY + 6),
                              font: .monospacedDigitSystemFont(ofSize: 36, weight: .heavy),
                              color: CGColor(red: 0.96, green: 0.95, blue: 0.92, alpha: 1.0))
            // Classic split-flap horizontal seam
            ctx.saveGState()
            ctx.setStrokeColor(CGColor(red: 0.03, green: 0.03, blue: 0.05, alpha: 0.85))
            ctx.setLineWidth(2.0)
            ctx.move(to: CGPoint(x: plate.minX + 2, y: plate.midY))
            ctx.addLine(to: CGPoint(x: plate.maxX - 2, y: plate.midY))
            ctx.strokePath()
            ctx.restoreGState()
        }
    }

    // MARK: - 4. Left Physical Desk Flip Calendar (gpt-image-2 acrylic prop + perspective-matched text)

    private func drawPhysicalDeskCalendar(_ ctx: CGContext, theme: KuroCatDeskTheme,
                                          snap: KuroCatSnapshot, demo: Bool) {
        let isTokyo = (theme == .tokyoNeon)
        let now = Date()
        let cal = Calendar.current
        let year = cal.component(.year, from: now)
        let month = cal.component(.month, from: now)
        let day = cal.component(.day, from: now)

        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        df.dateFormat = "EEEE"
        let weekday = df.string(from: now)
        let lunarShort = Self.lunarDateString(now)

        if isTokyo {
            // Tokyo Neon theme: transparent acrylic flip calendar angled toward the center cat
            let calW: CGFloat = 248
            let calH: CGFloat = 240
            let calX: CGFloat = 286
            let calY: CGFloat = 218
            let calRect = CGRect(x: calX, y: calY, width: calW, height: calH)

            // 1. Soft grounded contact shadow + subtle cyan desk reflection under the acrylic base
            ctx.saveGState()
            let cs = CGColorSpaceCreateDeviceRGB()
            let shadowRect = CGRect(x: calX + 4, y: calRect.maxY - 26, width: calW - 10, height: 34)
            let shCol = CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.65)
            let shClear = CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.0)
            if let grad = CGGradient(colorsSpace: cs, colors: [shCol, shClear] as CFArray, locations: [0.0, 1.0]) {
                ctx.saveGState()
                ctx.translateBy(x: shadowRect.midX, y: shadowRect.midY)
                ctx.scaleBy(x: 1.0, y: 0.25)
                ctx.drawRadialGradient(grad, startCenter: .zero, startRadius: 12,
                                       endCenter: .zero, endRadius: shadowRect.width * 0.56, options: [])
                ctx.restoreGState()
            }
            let glowCol = CGColor(red: 0.28, green: 0.90, blue: 0.98, alpha: 0.22)
            if let gGrad = CGGradient(colorsSpace: cs, colors: [glowCol, shClear] as CFArray, locations: [0.0, 1.0]) {
                ctx.saveGState()
                ctx.translateBy(x: calRect.midX - 6, y: calRect.maxY - 12)
                ctx.scaleBy(x: 1.0, y: 0.20)
                ctx.drawRadialGradient(gGrad, startCenter: .zero, startRadius: 8,
                                       endCenter: .zero, endRadius: calW * 0.58, options: [])
                ctx.restoreGState()
            }
            ctx.restoreGState()

            if let calImg = KuroCatCalendarAsset.acrylicCalendar {
                drawCGImage(ctx, calImg, in: calRect)
            }

            // Perspective-aligned typography on the right-facing matte-charcoal plate
            let faceCX = calX + calW * 0.555
            let faceCY = calY + calH * 0.505
            let faceW = calW * 0.60

            ctx.saveGState()
            ctx.translateBy(x: faceCX, y: faceCY)
            let persp = CGAffineTransform(a: 0.96, b: -0.115, c: 0.095, d: 0.96, tx: 0, ty: 0)
            ctx.concatenate(persp)

            let accentCol = CGColor(red: 0.44, green: 0.94, blue: 1.0, alpha: 0.96)
            let brightWhite = CGColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 0.96)
            let softMuted = CGColor(red: 0.76, green: 0.82, blue: 0.88, alpha: 0.84)

            Draw.centeredText(ctx, "\(year) · \(month)月", cx: 0, y: -56,
                              font: .systemFont(ofSize: 14.0, weight: .bold), color: accentCol)
            Draw.centeredText(ctx, "\(day)", cx: 0, y: -42,
                              font: .monospacedDigitSystemFont(ofSize: 64.0, weight: .heavy), color: brightWhite)
            ctx.setFillColor(CGColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 0.45))
            ctx.fill(CGRect(x: -faceW * 0.46, y: -4, width: faceW * 0.92, height: 1.5))
            Draw.centeredText(ctx, weekday, cx: 0, y: 28,
                              font: .systemFont(ofSize: 16.0, weight: .bold), color: accentCol)
            let lunarFont = NSFont.systemFont(ofSize: 11.5, weight: .semibold)
            Draw.centeredText(ctx, ArknightsMusicRenderer.truncate(lunarShort, maxWidth: faceW, font: lunarFont),
                              cx: 0, y: 50, font: lunarFont, color: softMuted)
            ctx.restoreGState()

            if snap.needsPermission && !demo {
                let warnRect = CGRect(x: calX + 16, y: calY - 26, width: calW - 32, height: 22)
                fillRounded(ctx, warnRect, radius: 6, color: CGColor(red: 0.85, green: 0.26, blue: 0.22, alpha: 0.85))
                Draw.centeredText(ctx, "输入监控需勾选 FunTR", cx: Int(warnRect.midX), y: Int(warnRect.minY + 4),
                                  font: .systemFont(ofSize: 11.0, weight: .bold),
                                  color: CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            }
        } else {
            // Ghibli Rainy Cafe theme: vintage walnut wood + brass Clock & Calendar combo facing the center cat
            let calH: CGFloat = 286
            let calW: CGFloat = 236
            let calX: CGFloat = 278
            let calY: CGFloat = 174
            let calRect = CGRect(x: calX, y: calY, width: calW, height: calH)

            // Soft grounded warm shadow on the wooden cafe table
            ctx.saveGState()
            let cs = CGColorSpaceCreateDeviceRGB()
            let shadowRect = CGRect(x: calX - 10, y: calRect.maxY - 24, width: calW + 20, height: 34)
            let shCol = CGColor(red: 0.08, green: 0.04, blue: 0.02, alpha: 0.62)
            let shClear = CGColor(red: 0.08, green: 0.04, blue: 0.02, alpha: 0.0)
            if let grad = CGGradient(colorsSpace: cs, colors: [shCol, shClear] as CFArray, locations: [0.0, 1.0]) {
                ctx.saveGState()
                ctx.translateBy(x: shadowRect.midX, y: shadowRect.midY)
                ctx.scaleBy(x: 1.0, y: 0.26)
                ctx.drawRadialGradient(grad, startCenter: .zero, startRadius: 12,
                                       endCenter: .zero, endRadius: shadowRect.width * 0.56, options: [])
                ctx.restoreGState()
            }
            ctx.restoreGState()

            if let cafeImg = KuroCatCalendarAsset.cafeClockCalendar {
                drawCGImage(ctx, cafeImg, in: calRect)
            }

            // 1) Top recessed espresso flip-clock display (`HH:mm`) measured from debug-cafe-cal-grid.png (280x340):
            //    window center = (150/280, 85/340) = (0.536, 0.250), top slope dy/dx = +0.074, vertical sides (c = 0)
            let tf = DateFormatter()
            tf.dateFormat = "HH:mm"
            let clockCX = calX + calW * 0.536
            let clockCY = calY + calH * 0.250
            ctx.saveGState()
            ctx.translateBy(x: clockCX, y: clockCY)
            let clockPersp = CGAffineTransform(a: 0.96, b: 0.074, c: 0.0, d: 0.96, tx: 0, ty: 0)
            ctx.concatenate(clockPersp)
            Draw.centeredText(ctx, tf.string(from: now), cx: 0, y: -17,
                              font: .monospacedDigitSystemFont(ofSize: 28.0, weight: .heavy),
                              color: CGColor(red: 0.99, green: 0.94, blue: 0.84, alpha: 0.96))
            // Subtle split-flap horizontal seam
            ctx.setFillColor(CGColor(red: 0.06, green: 0.04, blue: 0.03, alpha: 0.55))
            ctx.fill(CGRect(x: -44, y: 0, width: 88, height: 1.4))
            ctx.restoreGState()

            // 2) Bottom ivory-cream paper tear-off calendar measured from debug-cafe-cal-grid.png (280x340):
            //    paper center = (150/280, 226.5/340) = (0.536, 0.666), top slope b = +0.060, backward tilt shear c = -0.115
            let pageCX = calX + calW * 0.536
            let pageCY = calY + calH * 0.666
            let pageW = calW * 0.46
            ctx.saveGState()
            ctx.translateBy(x: pageCX, y: pageCY)
            let pagePersp = CGAffineTransform(a: 0.95, b: 0.060, c: -0.115, d: 0.95, tx: 0, ty: 0)
            ctx.concatenate(pagePersp)

            let espressoInk = CGColor(red: 0.20, green: 0.13, blue: 0.09, alpha: 0.96)
            let terracottaInk = CGColor(red: 0.68, green: 0.24, blue: 0.16, alpha: 0.96)
            let warmMuted = CGColor(red: 0.38, green: 0.29, blue: 0.22, alpha: 0.90)

            Draw.centeredText(ctx, "\(year) · \(month)月", cx: 0, y: -46,
                              font: .systemFont(ofSize: 12.0, weight: .bold), color: terracottaInk)
            Draw.centeredText(ctx, "\(day)", cx: 0, y: -34,
                              font: .monospacedDigitSystemFont(ofSize: 50.0, weight: .black), color: espressoInk)
            Draw.centeredText(ctx, weekday, cx: 0, y: 20,
                              font: .systemFont(ofSize: 14.5, weight: .heavy), color: terracottaInk)
            let lunarFont = NSFont.systemFont(ofSize: 10.0, weight: .bold)
            Draw.centeredText(ctx, ArknightsMusicRenderer.truncate(lunarShort, maxWidth: pageW, font: lunarFont),
                              cx: 0, y: 38, font: lunarFont, color: warmMuted)
            ctx.restoreGState()

            if snap.needsPermission && !demo {
                let warnRect = CGRect(x: calX + 12, y: calY - 24, width: calW - 24, height: 22)
                fillRounded(ctx, warnRect, radius: 6, color: CGColor(red: 0.78, green: 0.24, blue: 0.18, alpha: 0.88))
                Draw.centeredText(ctx, "输入监控需勾选 FunTR", cx: Int(warnRect.midX), y: Int(warnRect.minY + 4),
                                  font: .systemFont(ofSize: 11.0, weight: .bold),
                                  color: CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            }
        }
    }

    private static func lunarDateString(_ date: Date) -> String {
        let cal = Calendar(identifier: .chinese)
        let c = cal.dateComponents([.year, .month, .day, .isLeapMonth], from: date)
        guard let y = c.year, let m = c.month, let d = c.day else { return "" }
        let stems = ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]
        let branches = ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
        let zodiac = ["鼠", "牛", "虎", "兔", "龙", "蛇", "马", "羊", "猴", "鸡", "狗", "猪"]
        let months = ["正", "二", "三", "四", "五", "六", "七", "八", "九", "十", "冬", "腊"]
        let days = ["", "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
                    "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
                    "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"]
        let gz = stems[(y - 1) % 10] + branches[(y - 1) % 12]
        let zod = zodiac[(y - 1) % 12]
        let leap = (c.isLeapMonth ?? false) ? "闰" : ""
        let mon = leap + months[(m - 1) % 12] + "月"
        let day = (d >= 1 && d < days.count) ? days[d] : "\(d)"
        return "\(gz)\(zod)年 \(mon)\(day)"
    }

    // MARK: - 5. Right Now Playing HUD (pairs with the physical turntable below/right)

    private func drawNowPlayingHUD(_ ctx: CGContext, theme: KuroCatDeskTheme,
                                   live: NowPlayingTrack?, hasLive: Bool, isPlaying: Bool,
                                   time: Double, reducedMotion: Bool) {
        let isTokyo = (theme == .tokyoNeon)
        // Sits cleanly between the center cat and the right turntable (compact; lyrics live in the big center subtitle)
        let card = isTokyo
            ? CGRect(x: 1280, y: 34, width: 596, height: 150)
            : CGRect(x: 1244, y: 34, width: 392, height: 204)

        let cardBg = isTokyo
            ? CGColor(red: 0.06, green: 0.08, blue: 0.14, alpha: 0.78)
            : CGColor(red: 0.14, green: 0.10, blue: 0.08, alpha: 0.72)
        let border = isTokyo
            ? CGColor(red: 0.36, green: 0.90, blue: 0.98, alpha: 0.44)
            : CGColor(red: 0.98, green: 0.84, blue: 0.56, alpha: 0.46)
        let accent = isTokyo
            ? CGColor(red: 0.36, green: 0.92, blue: 0.98, alpha: 1.0)
            : CGColor(red: 0.98, green: 0.80, blue: 0.42, alpha: 1.0)
        let white = CGColor(red: 0.98, green: 0.97, blue: 0.95, alpha: 1.0)
        let muted = CGColor(red: 0.82, green: 0.84, blue: 0.88, alpha: 0.82)

        fillRounded(ctx, card, radius: 16, color: cardBg)
        strokeRounded(ctx, card, radius: 16, color: border, width: 1.4)

        let padX = card.minX + 18
        let coverSize: CGFloat = isTokyo ? 112 : 96
        let coverRect = CGRect(x: padX, y: card.minY + 19, width: coverSize, height: coverSize)
        let coverImg = (hasLive ? live?.artwork : nil) ?? ArknightsMusicAsset.albums.first?.coverImage

        if let img = coverImg {
            ctx.saveGState()
            let p = CGPath(roundedRect: coverRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
            ctx.addPath(p)
            ctx.clip()
            drawCGImage(ctx, img, in: coverRect)
            ctx.restoreGState()
            strokeRounded(ctx, coverRect, radius: 10, color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.28), width: 1.2)
        }

        let tx = coverRect.maxX + 16
        let tw = card.maxX - 18 - tx

        let srcLabel = hasLive
            ? "\(live!.appName.uppercased()) · \(live!.isPlaying ? "PLAYING" : "PAUSED")"
            : "VINYL DECK · STANDBY"
        Draw.text(ctx, srcLabel, x: Int(tx), y: Int(card.minY + 20),
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .bold), color: accent)

        let titleStr = hasLive ? live!.title : "等待音乐播放…"
        let titleFont = NSFont.systemFont(ofSize: isTokyo ? 21.0 : 18.0, weight: .heavy)
        Draw.text(ctx, ArknightsMusicRenderer.truncate(titleStr, maxWidth: tw, font: titleFont),
                  x: Int(tx), y: Int(card.minY + 42), font: titleFont, color: white)

        let subStr = hasLive ? (live!.artist.isEmpty ? live!.album : live!.artist) : "QQ 音乐 / Apple Music 同步"
        let subFont = NSFont.systemFont(ofSize: 13.0, weight: .medium)
        Draw.text(ctx, ArknightsMusicRenderer.truncate(subStr, maxWidth: tw, font: subFont),
                  x: Int(tx), y: Int(card.minY + (isTokyo ? 72 : 68)), font: subFont, color: muted)

        // Clean progress bar (no bouncing EQ bars per user preference)
        let barRect = isTokyo
            ? CGRect(x: tx, y: card.maxY - 38, width: tw, height: 6)
            : CGRect(x: padX, y: card.maxY - 46, width: card.width - 36, height: 6)

        fillRounded(ctx, barRect, radius: 3, color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.18))
        let prog = hasLive ? CGFloat(live!.progress) : 0.0
        if prog > 0.005 {
            fillRounded(ctx, CGRect(x: barRect.minX, y: barRect.minY, width: max(6, barRect.width * prog), height: 6),
                        radius: 3, color: accent)
        }

        if let t = live, hasLive, t.duration > 0.5 {
            let elapsed = t.currentElapsed()
            let fmt: (Double) -> String = { sec in
                let s = max(0, Int(sec.rounded(.down)))
                return String(format: "%d:%02d", s / 60, s % 60)
            }
            let tf = NSFont.monospacedDigitSystemFont(ofSize: 11.0, weight: .semibold)
            let rightStr = fmt(t.duration)
            let rw = (rightStr as NSString).size(withAttributes: [.font: tf]).width
            Draw.text(ctx, fmt(elapsed), x: Int(barRect.minX), y: Int(barRect.maxY + 7), font: tf, color: muted)
            Draw.text(ctx, rightStr, x: Int(barRect.maxX - rw), y: Int(barRect.maxY + 7), font: tf, color: muted)
        }
    }

    // MARK: - 6. MV-Style Big Subtitle Lyrics (above center cat, high legibility on 9.16" LCD)

    private func drawSubtitleLyrics(_ ctx: CGContext, theme: KuroCatDeskTheme, context: LyricContext) {
        let isTokyo = (theme == .tokyoNeon)
        // Wide unobstructed sky band above the center cat (Cafe has NO right floating HUD now, even wider!)
        let bandMinX: CGFloat = 310
        let bandMaxX: CGFloat = isTokyo ? 1256 : 1620
        let maxBandW = bandMaxX - bandMinX
        let cx: CGFloat = isTokyo ? min(bandMaxX - 360, max(bandMinX + 360, 924)) : 960
        let halfCap = min(cx - bandMinX, bandMaxX - cx)
        let bandW = min(maxBandW, min(960, halfCap * 2))

        // Auto-fit font size down smoothly so long lyrics display in full instead of truncating with "..."
        let maxTextW = bandW - 40
        var curSize: CGFloat = 30.0
        var curFont = NSFont.systemFont(ofSize: curSize, weight: .heavy)
        while curSize > 19.0,
              (context.current as NSString).size(withAttributes: [.font: curFont]).width > maxTextW {
            curSize -= 1.5
            curFont = NSFont.systemFont(ofSize: curSize, weight: .heavy)
        }
        let curStr = ArknightsMusicRenderer.truncate(context.current, maxWidth: maxTextW, font: curFont)

        let rawNext = context.next ?? ""
        var nextSize: CGFloat = 18.0
        var nextFont = NSFont.systemFont(ofSize: nextSize, weight: .semibold)
        if !rawNext.isEmpty {
            while nextSize > 14.0,
                  (rawNext as NSString).size(withAttributes: [.font: nextFont]).width > maxTextW {
                nextSize -= 1.0
                nextFont = NSFont.systemFont(ofSize: nextSize, weight: .semibold)
            }
        }
        let nextStr = rawNext.isEmpty ? "" : ArknightsMusicRenderer.truncate(rawNext, maxWidth: maxTextW, font: nextFont)

        let curW = (curStr as NSString).size(withAttributes: [.font: curFont]).width
        let nextW = nextStr.isEmpty ? 0.0 : (nextStr as NSString).size(withAttributes: [.font: nextFont]).width
        let pillW = min(bandW, max(curW, nextW) + 52)
        let pillH: CGFloat = nextStr.isEmpty ? 54.0 : 86.0
        let pillRect = CGRect(x: cx - pillW * 0.5, y: 18, width: pillW, height: pillH)

        // Subtle feathered frosted backdrop so white subtitles stay razor-sharp over bright sky/window details
        let pillBg = isTokyo
            ? CGColor(red: 0.04, green: 0.06, blue: 0.12, alpha: 0.56)
            : CGColor(red: 0.12, green: 0.08, blue: 0.06, alpha: 0.58)
        let pillBorder = isTokyo
            ? CGColor(red: 0.36, green: 0.90, blue: 0.98, alpha: 0.24)
            : CGColor(red: 0.98, green: 0.84, blue: 0.56, alpha: 0.26)
        fillRounded(ctx, pillRect, radius: 14, color: pillBg)
        strokeRounded(ctx, pillRect, radius: 14, color: pillBorder, width: 1.0)

        let mainColor = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 1.0)
        let nextColor = isTokyo
            ? CGColor(red: 0.72, green: 0.94, blue: 1.0, alpha: 0.76)
            : CGColor(red: 1.0, green: 0.90, blue: 0.70, alpha: 0.78)
        let glowColor = isTokyo
            ? CGColor(red: 0.22, green: 0.88, blue: 1.0, alpha: 0.50)
            : CGColor(red: 1.0, green: 0.76, blue: 0.35, alpha: 0.44)

        let curY = nextStr.isEmpty ? Int(pillRect.minY + (pillH - curSize) * 0.38) : Int(pillRect.minY + 10 + (30.0 - curSize) * 0.45)

        // Crisp full-line highlight synced to real LRC line timestamps (no fake linear word-sweep drift)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 9, color: glowColor)
        Draw.centeredText(ctx, curStr, cx: Int(cx), y: curY, font: curFont, color: mainColor)
        ctx.restoreGState()

        if !nextStr.isEmpty {
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 4, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.70))
            Draw.centeredText(ctx, nextStr, cx: Int(cx), y: Int(pillRect.minY + 51), font: nextFont, color: nextColor)
            ctx.restoreGState()
        }
    }

    // MARK: - Helpers

    private func fillRounded(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, color: CGColor) {
        ctx.saveGState()
        ctx.setFillColor(color)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func strokeRounded(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, color: CGColor, width: CGFloat) {
        ctx.saveGState()
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }
}
