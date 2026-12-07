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

        // 5. Left Physical Desk Flip Calendar (sits on the desk left of the cat, zero floating HUD glass)
        drawPhysicalDeskCalendar(ctx, theme: theme, snap: snap, demo: demo)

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

    // MARK: - 4. Left Physical Desk Flip Calendar (object on desk, no floating HUD)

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

        // Placed naturally on the left desk surface (right of bookshelf/lamp, left of the cat)
        let cardW: CGFloat = 216
        let cardH: CGFloat = 206
        let cardX: CGFloat = isTokyo ? 310 : 300
        let cardY: CGFloat = isTokyo ? 236 : 230
        let pageRect = CGRect(x: cardX, y: cardY, width: cardW, height: cardH)

        // 1. Soft grounded contact shadow on the desk surface
        ctx.saveGState()
        let shadowRect = CGRect(x: cardX - 18, y: pageRect.maxY - 12, width: cardW + 36, height: 28)
        let cs = CGColorSpaceCreateDeviceRGB()
        let shCol = CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.62)
        let shClear = CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.0)
        if let grad = CGGradient(colorsSpace: cs, colors: [shCol, shClear] as CFArray, locations: [0.0, 1.0]) {
            ctx.saveGState()
            ctx.translateBy(x: shadowRect.midX, y: shadowRect.midY)
            ctx.scaleBy(x: 1.0, y: 0.24)
            ctx.drawRadialGradient(grad, startCenter: .zero, startRadius: 10,
                                   endCenter: .zero, endRadius: shadowRect.width * 0.54, options: [])
            ctx.restoreGState()
        }
        ctx.restoreGState()

        // 2. Triangular easel stand peeking behind bottom & sides
        let standCol = isTokyo
            ? CGColor(red: 0.12, green: 0.14, blue: 0.20, alpha: 1.0)
            : CGColor(red: 0.30, green: 0.21, blue: 0.14, alpha: 1.0)
        let baseLip = CGRect(x: cardX - 6, y: pageRect.maxY - 10, width: cardW + 12, height: 18)
        fillRounded(ctx, baseLip, radius: 5, color: standCol)
        strokeRounded(ctx, baseLip, radius: 5,
                      color: isTokyo ? CGColor(red: 0.36, green: 0.90, blue: 0.98, alpha: 0.35)
                                     : CGColor(red: 0.95, green: 0.82, blue: 0.60, alpha: 0.35),
                      width: 1.2)

        // Stacked paper thickness edges beneath the front page
        let stack2 = CGRect(x: cardX + 3, y: cardY + 5, width: cardW - 6, height: cardH)
        fillRounded(ctx, stack2, radius: 10, color: CGColor(red: 0.78, green: 0.77, blue: 0.75, alpha: 0.92))
        let stack1 = CGRect(x: cardX + 1.5, y: cardY + 2.5, width: cardW - 3, height: cardH)
        fillRounded(ctx, stack1, radius: 10, color: CGColor(red: 0.86, green: 0.85, blue: 0.82, alpha: 0.96))

        // 3. Front Calendar Paper Card (warm cream paper with subtle ambient tint)
        let paperTop = isTokyo
            ? CGColor(red: 0.93, green: 0.95, blue: 0.98, alpha: 0.98)
            : CGColor(red: 0.98, green: 0.95, blue: 0.89, alpha: 0.99)
        let paperBot = isTokyo
            ? CGColor(red: 0.84, green: 0.88, blue: 0.94, alpha: 0.98)
            : CGColor(red: 0.93, green: 0.88, blue: 0.79, alpha: 0.99)
        let pagePath = CGPath(roundedRect: pageRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
        ctx.saveGState()
        ctx.addPath(pagePath)
        ctx.clip()
        if let grad = CGGradient(colorsSpace: cs, colors: [paperTop, paperBot] as CFArray, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: pageRect.minX, y: pageRect.minY),
                                   end: CGPoint(x: pageRect.minX, y: pageRect.maxY), options: [])
        }

        // Colored Header Band (Tokyo: deep crimson-indigo; Cafe: warm terracotta red)
        let headerH: CGFloat = 52
        let headerRect = CGRect(x: cardX, y: cardY, width: cardW, height: headerH)
        let hTop = isTokyo
            ? CGColor(red: 0.14, green: 0.22, blue: 0.36, alpha: 1.0)
            : CGColor(red: 0.72, green: 0.24, blue: 0.20, alpha: 1.0)
        let hBot = isTokyo
            ? CGColor(red: 0.09, green: 0.14, blue: 0.26, alpha: 1.0)
            : CGColor(red: 0.58, green: 0.18, blue: 0.15, alpha: 1.0)
        if let hGrad = CGGradient(colorsSpace: cs, colors: [hTop, hBot] as CFArray, locations: [0.0, 1.0]) {
            ctx.saveGState()
            ctx.clip(to: headerRect)
            ctx.drawLinearGradient(hGrad, start: CGPoint(x: cardX, y: cardY),
                                   end: CGPoint(x: cardX, y: cardY + headerH), options: [])
            ctx.restoreGState()
        }
        // Thin accent rule below header
        let ruleCol = isTokyo
            ? CGColor(red: 0.34, green: 0.88, blue: 0.98, alpha: 0.95)
            : CGColor(red: 0.95, green: 0.78, blue: 0.44, alpha: 0.95)
        ctx.setFillColor(ruleCol)
        ctx.fill(CGRect(x: cardX, y: cardY + headerH - 2, width: cardW, height: 2.5))
        ctx.restoreGState()

        // Crisp paper rim highlight
        strokeRounded(ctx, pageRect, radius: 10,
                      color: isTokyo ? CGColor(red: 0.62, green: 0.92, blue: 1.0, alpha: 0.45)
                                     : CGColor(red: 1.0, green: 0.94, blue: 0.82, alpha: 0.55),
                      width: 1.2)

        // 4. Twin Metallic Spiral Wire Rings at the Top
        let ringXs: [CGFloat] = [cardX + 44, cardX + cardW - 44]
        for rx in ringXs {
            // Punched hole
            ctx.setFillColor(CGColor(red: 0.05, green: 0.07, blue: 0.12, alpha: 0.90))
            ctx.fillEllipse(in: CGRect(x: rx - 7, y: cardY + 9, width: 14, height: 14))
            // Metallic ring loop (double wire)
            for dx in [-2.8, 2.8] as [CGFloat] {
                let ringRect = CGRect(x: rx + dx - 2.2, y: cardY - 12, width: 4.4, height: 28)
                fillRounded(ctx, ringRect, radius: 2.2, color: CGColor(red: 0.86, green: 0.89, blue: 0.94, alpha: 1.0))
                strokeRounded(ctx, ringRect, radius: 2.2, color: CGColor(red: 0.30, green: 0.34, blue: 0.42, alpha: 0.80), width: 0.8)
            }
        }

        // 5. Typography on the Physical Desk Calendar
        // Header: "2026 · 12月"
        let headerStr = "\(year) · \(month)月"
        Draw.centeredText(ctx, headerStr, cx: Int(pageRect.midX), y: Int(cardY + 22),
                          font: .systemFont(ofSize: 18.0, weight: .heavy),
                          color: CGColor(red: 0.98, green: 0.98, blue: 1.0, alpha: 0.98))

        // Giant Day Number ("7" / "25")
        let inkDark = CGColor(red: 0.11, green: 0.14, blue: 0.20, alpha: 1.0)
        let accentInk = isTokyo
            ? CGColor(red: 0.10, green: 0.48, blue: 0.64, alpha: 1.0)
            : CGColor(red: 0.72, green: 0.24, blue: 0.18, alpha: 1.0)
        Draw.centeredText(ctx, "\(day)", cx: Int(pageRect.midX), y: Int(cardY + 56),
                          font: .monospacedDigitSystemFont(ofSize: 72.0, weight: .black), color: inkDark)

        // Weekday pill / line ("星期一")
        Draw.centeredText(ctx, weekday, cx: Int(pageRect.midX), y: Int(cardY + 138),
                          font: .systemFont(ofSize: 18.0, weight: .heavy), color: accentInk)

        // Subtle divider line
        ctx.setFillColor(CGColor(red: 0.15, green: 0.18, blue: 0.24, alpha: 0.14))
        ctx.fill(CGRect(x: cardX + 26, y: cardY + 166, width: cardW - 52, height: 1.0))

        // Lunar Calendar ("丙午马年 十月廿八")
        let lunarFont = NSFont.systemFont(ofSize: 13.5, weight: .bold)
        Draw.centeredText(ctx, ArknightsMusicRenderer.truncate(lunarShort, maxWidth: cardW - 20, font: lunarFont),
                          cx: Int(pageRect.midX), y: Int(cardY + 174),
                          font: lunarFont, color: CGColor(red: 0.28, green: 0.32, blue: 0.38, alpha: 0.92))

        // For Cafe theme (no physical flip clock on shelf), tuck a tiny clean digital clock badge above the calendar
        if !isTokyo {
            let tf = DateFormatter()
            tf.dateFormat = "HH:mm"
            let clockPill = CGRect(x: cardX + 42, y: cardY - 46, width: 132, height: 32)
            fillRounded(ctx, clockPill, radius: 10, color: CGColor(red: 0.16, green: 0.11, blue: 0.08, alpha: 0.78))
            strokeRounded(ctx, clockPill, radius: 10, color: CGColor(red: 0.98, green: 0.84, blue: 0.56, alpha: 0.45), width: 1.0)
            Draw.centeredText(ctx, tf.string(from: now), cx: Int(clockPill.midX), y: Int(clockPill.minY + 4),
                              font: .monospacedDigitSystemFont(ofSize: 20.0, weight: .heavy),
                              color: CGColor(red: 0.99, green: 0.96, blue: 0.90, alpha: 1.0))
        }

        if snap.needsPermission && !demo {
            let warnRect = CGRect(x: cardX, y: cardY - 30, width: cardW, height: 22)
            fillRounded(ctx, warnRect, radius: 6, color: CGColor(red: 0.85, green: 0.26, blue: 0.22, alpha: 0.85))
            Draw.centeredText(ctx, "输入监控需勾选 FunTR", cx: Int(warnRect.midX), y: Int(warnRect.minY + 4),
                              font: .systemFont(ofSize: 11.0, weight: .bold),
                              color: CGColor(red: 1, green: 1, blue: 1, alpha: 1))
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
        // With the left HUD gone (calendar now sits on the desk below), lyrics have a huge unobstructed sky band!
        // Centered above the cat (cx = 924), spanning up to 900px wide so long lyrics never fold/truncate.
        let bandMinX: CGFloat = 310
        let bandMaxX: CGFloat = isTokyo ? 1256 : 1224
        let maxBandW = bandMaxX - bandMinX
        let cx: CGFloat = min(bandMaxX - 360, max(bandMinX + 360, 924))
        let halfCap = min(cx - bandMinX, bandMaxX - cx)
        let bandW = min(maxBandW, halfCap * 2)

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
            ? CGColor(red: 0.72, green: 0.94, blue: 1.0, alpha: 0.78)
            : CGColor(red: 1.0, green: 0.90, blue: 0.70, alpha: 0.80)
        let glowColor = isTokyo
            ? CGColor(red: 0.20, green: 0.85, blue: 1.0, alpha: 0.45)
            : CGColor(red: 1.0, green: 0.76, blue: 0.35, alpha: 0.40)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 8, color: glowColor)
        let curY = nextStr.isEmpty ? Int(pillRect.minY + (pillH - curSize) * 0.38) : Int(pillRect.minY + 10 + (30.0 - curSize) * 0.45)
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
