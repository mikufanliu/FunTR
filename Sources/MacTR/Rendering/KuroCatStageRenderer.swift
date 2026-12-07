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

        // 2. Physical Turntable Live Overlay (spinning album cover label + subtle tonearm glow + floating notes)
        let coverImg = (hasLive ? live?.artwork : nil) ?? ArknightsMusicAsset.albums.first?.coverImage
        drawTurntableLiveOverlay(ctx, theme: theme, cover: coverImg, isPlaying: isPlaying, time: time, reducedMotion: reducedMotion)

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

        // 5. Left Compact Typing Telemetry HUD (leaves desk props breathing room)
        drawLeftTypingHUD(ctx, theme: theme, snap: snap, demo: demo, isPlaying: isPlaying)

        // 6. Right Now Playing Banner & Subtle EQ (above/beside the physical turntable, no AI pills)
        drawNowPlayingHUD(ctx, theme: theme, live: live, hasLive: hasLive, isPlaying: isPlaying, time: time, reducedMotion: reducedMotion)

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

    // MARK: - 2. Physical Turntable Live Overlay

    private func drawTurntableLiveOverlay(_ ctx: CGContext, theme: KuroCatDeskTheme,
                                          cover: CGImage?, isPlaying: Bool,
                                          time: Double, reducedMotion: Bool) {
        // 1) For Cafe suitcase turntable, display album cover neatly framed inside the open wooden lid
        if theme == .ghibliCafe, let img = cover {
            let lidFrame = CGRect(x: 1732, y: 112, width: 118, height: 112)
            ctx.saveGState()
            // Subtle shadow under sleeve leaning inside lid
            fillRounded(ctx, lidFrame.offsetBy(dx: 3, dy: 4), radius: 6, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.28))
            let clipPath = CGPath(roundedRect: lidFrame, cornerWidth: 6, cornerHeight: 6, transform: nil)
            ctx.addPath(clipPath)
            ctx.clip()
            drawCGImage(ctx, img, in: lidFrame)
            // Warm sunlit gloss over album sleeve so it blends into Ghibli lighting
            ctx.setFillColor(CGColor(red: 1.0, green: 0.93, blue: 0.78, alpha: 0.08))
            ctx.fill(lidFrame)
            ctx.restoreGState()
            strokeRounded(ctx, lidFrame, radius: 6, color: CGColor(red: 0.96, green: 0.88, blue: 0.72, alpha: 0.55), width: 1.4)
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

    // MARK: - 4. Left Compact Typing Telemetry HUD

    private func drawLeftTypingHUD(_ ctx: CGContext, theme: KuroCatDeskTheme,
                                   snap: KuroCatSnapshot, demo: Bool, isPlaying: Bool) {
        let isTokyo = (theme == .tokyoNeon)
        // Positioned in the open left-center window/desk area so props on far left (flip clock / mushroom lamp) stay unobstructed
        let card = isTokyo
            ? CGRect(x: 244, y: 34, width: 344, height: 298)
            : CGRect(x: 266, y: 34, width: 334, height: 298)

        let cardBg = isTokyo
            ? CGColor(red: 0.06, green: 0.08, blue: 0.14, alpha: 0.74)
            : CGColor(red: 0.14, green: 0.10, blue: 0.08, alpha: 0.68)
        let border = isTokyo
            ? CGColor(red: 0.36, green: 0.90, blue: 0.98, alpha: 0.42)
            : CGColor(red: 0.98, green: 0.84, blue: 0.56, alpha: 0.45)
        let accent = isTokyo
            ? CGColor(red: 0.36, green: 0.92, blue: 0.98, alpha: 1.0)
            : CGColor(red: 0.98, green: 0.80, blue: 0.42, alpha: 1.0)
        let accent2 = isTokyo
            ? CGColor(red: 1.0, green: 0.52, blue: 0.44, alpha: 1.0)
            : CGColor(red: 0.64, green: 0.90, blue: 0.66, alpha: 1.0)
        let white = CGColor(red: 0.98, green: 0.97, blue: 0.95, alpha: 1.0)
        let muted = CGColor(red: 0.82, green: 0.84, blue: 0.88, alpha: 0.82)

        fillRounded(ctx, card, radius: 16, color: cardBg)
        strokeRounded(ctx, card, radius: 16, color: border, width: 1.4)

        let padX = card.minX + 20

        // Top row: Clock (for Cafe) or Date (for Tokyo since flip clock is already on shelf) + Mood Pill
        let df = DateFormatter()
        df.locale = Locale(identifier: "zh_CN")
        if isTokyo {
            df.dateFormat = "MM/dd EEEE"
            Draw.text(ctx, df.string(from: Date()), x: Int(padX), y: Int(card.minY + 18),
                      font: .systemFont(ofSize: 13.5, weight: .bold), color: accent)
        } else {
            df.dateFormat = "HH:mm"
            Draw.text(ctx, df.string(from: Date()), x: Int(padX), y: Int(card.minY + 12),
                      font: .monospacedDigitSystemFont(ofSize: 26, weight: .heavy), color: white)
        }

        let moodText: String
        let moodCol: CGColor
        if snap.isSecureInput {
            moodText = "密码捂眼中"
            moodCol = accent2
        } else if snap.isHunting {
            moodText = "狩猎大眼"
            moodCol = accent2
        } else if snap.isSleeping && !demo {
            moodText = "打盹中"
            moodCol = muted
        } else if isPlaying && KuroCatBridge.shared.autoHeadphonesOnMusic {
            moodText = "戴耳机听歌"
            moodCol = accent
        } else if snap.activeKeyCount > 0 || demo {
            moodText = "狂敲键盘"
            moodCol = accent
        } else {
            moodText = "盯梢中"
            moodCol = accent2
        }
        let pill = CGRect(x: card.maxX - 114, y: card.minY + 14, width: 96, height: 26)
        fillRounded(ctx, pill, radius: 8, color: moodCol.copy(alpha: 0.18)!)
        strokeRounded(ctx, pill, radius: 8, color: moodCol.copy(alpha: 0.72)!, width: 1.0)
        Draw.centeredText(ctx, moodText, cx: Int(pill.midX), y: Int(pill.minY + 6),
                          font: .systemFont(ofSize: 11.5, weight: .bold), color: moodCol)

        // KPM + Today Keystrokes
        let displayKPM = demo ? (kpmHistory.last ?? 142) : snap.kpm
        let displayToday = demo ? 3842 : snap.totalKeystrokesToday

        let numTop = card.minY + 56
        Draw.text(ctx, "实时手速", x: Int(padX), y: Int(numTop),
                  font: .systemFont(ofSize: 11.5, weight: .medium), color: muted)
        Draw.text(ctx, "\(displayKPM)", x: Int(padX), y: Int(numTop + 16),
                  font: .monospacedDigitSystemFont(ofSize: 38, weight: .heavy), color: white)
        Draw.text(ctx, "KPM", x: Int(padX + 86), y: Int(numTop + 38),
                  font: .monospacedSystemFont(ofSize: 12, weight: .bold), color: accent)

        let col2X = card.minX + 180
        Draw.text(ctx, "今日敲击", x: Int(col2X), y: Int(numTop),
                  font: .systemFont(ofSize: 11.5, weight: .medium), color: muted)
        Draw.text(ctx, "\(displayToday)", x: Int(col2X), y: Int(numTop + 16),
                  font: .monospacedDigitSystemFont(ofSize: 38, weight: .heavy), color: accent2)

        // Sparkline Bars
        let chartW = card.width - 40
        let chartBaseY = card.minY + 240
        let chartMaxH: CGFloat = 78.0
        let maxKpm = max(120, kpmHistory.max() ?? 120)
        let barCount = kpmHistory.count
        let gap: CGFloat = 4.0
        let barW = (chartW - gap * CGFloat(barCount - 1)) / CGFloat(barCount)

        for (i, val) in kpmHistory.enumerated() {
            let norm = CGFloat(val) / CGFloat(maxKpm)
            let h = max(5.0, norm * chartMaxH)
            let bx = padX + CGFloat(i) * (barW + gap)
            let br = CGRect(x: bx, y: chartBaseY - h, width: barW, height: h)
            let col = (i == barCount - 1) ? accent : accent.copy(alpha: 0.28 + 0.58 * norm)!
            fillRounded(ctx, br, radius: 2.5, color: col)
        }

        // Footer: permission alert or compact theme summary
        let footerY = card.maxY - 38
        if snap.needsPermission && !demo {
            let warnRect = CGRect(x: padX, y: footerY - 2, width: card.width - 40, height: 26)
            fillRounded(ctx, warnRect, radius: 6, color: accent2.copy(alpha: 0.22)!)
            strokeRounded(ctx, warnRect, radius: 6, color: accent2.copy(alpha: 0.80)!, width: 1.0)
            Draw.centeredText(ctx, "请在「输入监控」勾选 FunTR", cx: Int(warnRect.midX), y: Int(warnRect.minY + 6),
                              font: .systemFont(ofSize: 11.0, weight: .bold), color: accent2)
        } else {
            let statusLine = "\(snap.coatName) · \(theme.rawValue)"
            Draw.text(ctx, ArknightsMusicRenderer.truncate(statusLine, maxWidth: card.width - 40,
                                                           font: .systemFont(ofSize: 11.5, weight: .medium)),
                      x: Int(padX), y: Int(footerY + 6),
                      font: .systemFont(ofSize: 11.5, weight: .medium), color: muted)
        }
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

        // Live EQ mini bars + progress bar
        let barRect = isTokyo
            ? CGRect(x: tx, y: card.maxY - 38, width: tw - 84, height: 6)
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

        // Animated mini audio spectrum bars
        let eqCount = 8
        let eqX = isTokyo ? (card.maxX - 84) : tx
        let eqBaseY = isTokyo ? (card.maxY - 22) : (coverRect.maxY - 2)
        for i in 0..<eqCount {
            let h: CGFloat
            if isPlaying && !reducedMotion {
                let wave = 0.30 + 0.70 * abs(sin(time * (4.2 + Double(i) * 0.45) + Double(i) * 0.9))
                h = CGFloat(wave) * 24.0
            } else {
                h = 4.0
            }
            let r = CGRect(x: eqX + CGFloat(i) * 8.0, y: eqBaseY - h, width: 4.5, height: h)
            fillRounded(ctx, r, radius: 2, color: accent.copy(alpha: isPlaying ? 0.90 : 0.35)!)
        }
    }

    // MARK: - 6. MV-Style Big Subtitle Lyrics (above center cat, high legibility on 9.16" LCD)

    private func drawSubtitleLyrics(_ ctx: CGContext, theme: KuroCatDeskTheme, context: LyricContext) {
        let isTokyo = (theme == .tokyoNeon)
        // Clean sky band between left HUD (maxX ≈ 586) and right HUD (minX = 1244/1280), above cat ears (y ≈ 125)
        let bandMinX: CGFloat = 598
        let bandMaxX: CGFloat = isTokyo ? 1266 : 1230
        let bandW = bandMaxX - bandMinX
        let cx = (bandMinX + bandMaxX) * 0.5

        let curFont = NSFont.systemFont(ofSize: 30.0, weight: .heavy)
        let nextFont = NSFont.systemFont(ofSize: 18.0, weight: .semibold)
        let curStr = ArknightsMusicRenderer.truncate(context.current, maxWidth: bandW - 36, font: curFont)
        let nextStr = (context.next ?? "").isEmpty
            ? ""
            : ArknightsMusicRenderer.truncate(context.next!, maxWidth: bandW - 48, font: nextFont)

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
            ? CGColor(red: 0.72, green: 0.94, blue: 1.0, alpha: 0.78)
            : CGColor(red: 1.0, green: 0.90, blue: 0.70, alpha: 0.80)
        let glowColor = isTokyo
            ? CGColor(red: 0.20, green: 0.85, blue: 1.0, alpha: 0.45)
            : CGColor(red: 1.0, green: 0.76, blue: 0.35, alpha: 0.40)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 8, color: glowColor)
        let curY = nextStr.isEmpty ? Int(pillRect.minY + 10) : Int(pillRect.minY + 8)
        Draw.centeredText(ctx, curStr, cx: Int(cx), y: curY, font: curFont, color: mainColor)
        ctx.restoreGState()

        if !nextStr.isEmpty {
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 4, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.70))
            Draw.centeredText(ctx, nextStr, cx: Int(cx), y: Int(pillRect.minY + 50), font: nextFont, color: nextColor)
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
