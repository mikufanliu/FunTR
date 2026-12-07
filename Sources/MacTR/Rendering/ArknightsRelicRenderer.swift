// ArknightsRelicRenderer.swift — 1920 × 480 Official Arknights "珍藏陈列室 SHOWROOM" Center-Focus Sliding Stage
//
// Combines the restrained museum aesthetic of `ak.hypergryph.com/is/crimsonsolitaire` with a dramatic
// center-magnified sliding carousel built for the 1920×480 ultra-wide screen:
//   · Deep obsidian theater backdrop + ultra-low-contrast official IS crest watermark
//   · Official top rule: — ✦ 珍 藏 陈 列 室 ✦ — / S H O W R O O M
//   · Center Spotlight Stage (`cx = 960`): current relic glides smoothly into the center, enlarging to
//     a crisp 268×268 bare specimen inside fine antique-gold L-brackets + subtle spotlight, paired with
//     large readable serif title, gold effect line, and flavor inscription
//   · Symmetrical Flanking Rails (`±540px`, `±770px`): neighboring relics glide smoothly along the track
//     in pure 1px dim corner-bracketed frames with faint 3-digit archive indices (zero solid cards)
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class ArknightsRelicRenderer {
    enum TopicFilter: String, CaseIterable, Identifiable, Sendable {
        case all    = "全部肉鸽主题混排 (159件秘宝藏品)"
        case rogue4 = "萨卡兹的无终奇语 (萨卡兹肉鸽)"
        case rogue3 = "探索者的银凇止境 (萨米肉鸽)"
        case rogue2 = "水月与深蓝之树 (水月肉鸽)"
        case rogue1 = "傀影与猩红孤钻 (傀影肉鸽)"
        case rogue5 = "岁的界园志异 (界园肉鸽)"

        var id: String { rawValue }
    }

    private var cycleCursor: Double = 0.0
    private var lastRenderTime: Double = 0.0
    private(set) var completedUnitCount: Int = 0

    static var topicFilter: TopicFilter {
        get {
            let raw = UserDefaults.standard.string(forKey: "arknightsRelicTopicFilter") ?? TopicFilter.all.rawValue
            return TopicFilter(rawValue: raw) ?? .all
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "arknightsRelicTopicFilter")
        }
    }

    static var scrollSpeedPtsPerSec: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsRelicScrollSpeed") == nil {
                return 34.0
            }
            return UserDefaults.standard.double(forKey: "arknightsRelicScrollSpeed")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsRelicScrollSpeed")
        }
    }

    static var enabledRelicIDs: Set<String> {
        get {
            guard let arr = UserDefaults.standard.stringArray(forKey: "arknightsEnabledRelics"),
                  !arr.isEmpty else {
                return Set(ArknightsRelicAsset.relics.map(\.id))
            }
            return Set(arr)
        }
        set {
            UserDefaults.standard.set(Array(newValue).sorted(), forKey: "arknightsEnabledRelics")
        }
    }

    func draw(_ ctx: CGContext, time: Double, reducedMotion: Bool) {
        let dt: Double
        if lastRenderTime == 0 || time < lastRenderTime {
            dt = 0.0
        } else {
            dt = min(0.25, time - lastRenderTime)
        }
        lastRenderTime = time

        let enabledSet = Self.enabledRelicIDs
        let filter = Self.topicFilter
        let baseRelics = ArknightsRelicAsset.relics.filter { relic in
            guard enabledSet.contains(relic.id) else { return false }
            switch filter {
            case .all:    return true
            case .rogue4: return relic.topicId == "rogue_4"
            case .rogue3: return relic.topicId == "rogue_3"
            case .rogue2: return relic.topicId == "rogue_2"
            case .rogue1: return relic.topicId == "rogue_1"
            case .rogue5: return relic.topicId == "rogue_5"
            }
        }
        let activeRelics = baseRelics.isEmpty ? ArknightsRelicAsset.relics : baseRelics
        guard !activeRelics.isEmpty else { return }

        // Dwell-and-Glide cycle (~5.2s per relic at default speed 34: 74% stationary dwell, 26% silky glide)
        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        let prevIdx = Int(floor(cycleCursor))
        if activeRelics.count > 1 && speed > 0.1 {
            let cyclesPerSec = speed / 180.0
            let nextCursor = cycleCursor + dt * cyclesPerSec
            if Int(floor(nextCursor)) != prevIdx {
                completedUnitCount += 1
            }
            cycleCursor = nextCursor.truncatingRemainder(dividingBy: Double(activeRelics.count))
        }

        let baseIdx = Int(floor(cycleCursor)) % activeRelics.count
        let rawPhase = cycleCursor - floor(cycleCursor)
        let dwellRatio: Double = 0.74
        let easedFrac: Double
        if rawPhase < dwellRatio || activeRelics.count <= 1 {
            easedFrac = 0.0
        } else {
            let t = (rawPhase - dwellRatio) / (1.0 - dwellRatio)
            easedFrac = t * t * (3.0 - 2.0 * t)
        }

        let displayFocusIdx = easedFrac > 0.5 ? (baseIdx + 1) % activeRelics.count : baseIdx
        let activeRelic = activeRelics[displayFocusIdx]

        // 1. Deep theater obsidian backdrop + ultra-faint topic crest
        drawShowroomBackdrop(ctx, relic: activeRelic)

        // 2. Official top header: — ✦ 珍 藏 陈 列 室 ✦ — / S H O W R O O M
        drawShowroomHeader(ctx, relic: activeRelic, index: displayFocusIdx + 1, total: activeRelics.count)

        // 3. Center-Magnified Sliding Carousel Track
        drawSlidingCarousel(ctx, relics: activeRelics, baseIdx: baseIdx, frac: easedFrac,
                            dwellProgress: min(1.0, rawPhase / dwellRatio),
                            time: time, reducedMotion: reducedMotion)
    }

    // MARK: - 1. Deep Obsidian Theater Backdrop

    private func drawShowroomBackdrop(_ ctx: CGContext, relic: ArknightsRelicAsset.RelicItem) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        // Warm charcoal obsidian (lifted slightly from crush-black so dark relics never vanish on USB LCD)
        ctx.setFillColor(CGColor(red: 0.045, green: 0.044, blue: 0.050, alpha: 1.0))
        ctx.fill(fullRect)

        if let tv = ArknightsRelicAsset.topicVisuals[relic.topicId] {
            ctx.saveGState()
            ctx.setAlpha(0.18)
            drawCGImage(ctx, tv.bgImage, in: fullRect)
            ctx.restoreGState()

            ctx.saveGState()
            ctx.setAlpha(0.08)
            drawCGImage(ctx, tv.logoImage, in: CGRect(x: 780, y: 78, width: 360, height: 332))
            ctx.restoreGState()
        }

        // Gentle theater vignette preserving mid-tone separation on USB LCD
        let cs = CGColorSpaceCreateDeviceRGB()
        if let grad = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(red: 0.04, green: 0.04, blue: 0.048, alpha: 0.08),
                CGColor(red: 0.028, green: 0.028, blue: 0.034, alpha: 0.62),
                CGColor(red: 0.020, green: 0.020, blue: 0.024, alpha: 0.86)
            ] as CFArray,
            locations: [0.0, 0.58, 1.0]
        ) {
            ctx.drawRadialGradient(
                grad,
                startCenter: CGPoint(x: 960, y: 250),
                startRadius: 110,
                endCenter: CGPoint(x: 960, y: 250),
                endRadius: 1040,
                options: [.drawsAfterEndLocation]
            )
        }

        // Subtle horizontal museum gallery rail line behind the sliding track
        Draw.line(ctx, from: CGPoint(x: 48, y: 258), to: CGPoint(x: 1872, y: 258),
                  color: CGColor(red: 0.76, green: 0.64, blue: 0.42, alpha: 0.12), width: 1.0)
    }

    // MARK: - 2. Official Showroom Header

    private func drawShowroomHeader(_ ctx: CGContext, relic: ArknightsRelicAsset.RelicItem, index: Int, total: Int) {
        let goldLine = CGColor(red: 0.58, green: 0.48, blue: 0.32, alpha: 0.46)
        let goldBright = CGColor(red: 0.80, green: 0.67, blue: 0.45, alpha: 0.86)
        let ivory = CGColor(red: 0.93, green: 0.91, blue: 0.87, alpha: 0.96)

        let cy: CGFloat = 28.0
        Draw.line(ctx, from: CGPoint(x: 56, y: cy), to: CGPoint(x: 826, y: cy), color: goldLine, width: 1.0)
        Draw.line(ctx, from: CGPoint(x: 1094, y: cy), to: CGPoint(x: 1864, y: cy), color: goldLine, width: 1.0)
        drawDiamond(ctx, cx: 836, cy: cy, r: 3.0, color: goldBright)
        drawDiamond(ctx, cx: 1084, cy: cy, r: 3.0, color: goldBright)

        Draw.centeredText(ctx, "珍 藏 陈 列 室", cx: 960, y: 15, font: serifFont(size: 20.0, weight: .regular), color: ivory)
        Draw.centeredText(ctx, "S H O W R O O M", cx: 960, y: 40, font: serifFont(size: 10.5, weight: .regular),
                          color: CGColor(red: 0.68, green: 0.56, blue: 0.38, alpha: 0.80))

        // Subtle left topic label & right archive counter
        let topicStr = relic.topicName.isEmpty ? "INTEGRATED STRATEGIES" : relic.topicName
        Draw.text(ctx, topicStr, x: 56, y: 40, font: serifFont(size: 11.5, weight: .regular),
                  color: CGColor(red: 0.66, green: 0.58, blue: 0.44, alpha: 0.68))

        let idxStr = String(format: "ARCHIVE  %03d / %03d", index, total)
        let idxFont = NSFont.monospacedDigitSystemFont(ofSize: 11.0, weight: .medium)
        let iw = (idxStr as NSString).size(withAttributes: [.font: idxFont]).width
        Draw.text(ctx, idxStr, x: Int(1864.0 - iw), y: 40, font: idxFont,
                  color: CGColor(red: 0.66, green: 0.58, blue: 0.44, alpha: 0.68))
    }

    // MARK: - 3. Center-Magnified Sliding Carousel

    private func drawSlidingCarousel(_ ctx: CGContext, relics: [ArknightsRelicAsset.RelicItem],
                                     baseIdx: Int, frac: Double, dwellProgress: Double,
                                     time: Double, reducedMotion: Bool) {
        struct SlideItem {
            let relic: ArknightsRelicAsset.RelicItem
            let itemIdx: Int
            let rel: Double
            let focus: CGFloat
            let cx: CGFloat
        }

        // Non-linear horizontal spacing so the center hero card gets a wide 760px spotlight,
        // while ±1 and ±2 sit neatly on the left/right wings and glide smoothly into center!
        func slotCenterX(for rel: Double) -> CGFloat {
            let sign: Double = rel >= 0 ? 1.0 : -1.0
            let a = abs(rel)
            let offsetPx: Double
            if a <= 1.0 {
                // Smoothly expands from center to wing slot 1 at ±555px
                let ease = sin(a * .pi * 0.5)
                offsetPx = ease * 555.0
            } else {
                // Outer wing slots spaced 235px apart
                offsetPx = 555.0 + (a - 1.0) * 235.0
            }
            return 960.0 + CGFloat(sign * offsetPx)
        }

        var items: [SlideItem] = []
        for offset in -3...3 {
            let rel = Double(offset) - frac
            let dist = abs(rel)
            let t = max(0.0, min(1.0, 1.0 - dist / 0.85))
            let focus = CGFloat(t * t * (3.0 - 2.0 * t))
            let cx = slotCenterX(for: rel)
            if cx < -160 || cx > 2080 { continue }
            let idx = ((baseIdx + offset) % relics.count + relics.count) % relics.count
            items.append(SlideItem(relic: relics[idx], itemIdx: idx, rel: rel, focus: focus, cx: cx))
        }

        // Draw far wings first, center spotlight last
        items.sort { abs($0.rel) > abs($1.rel) }

        for item in items {
            if item.focus > 0.15 {
                drawCenterHeroRelic(ctx, relic: item.relic, archiveIdx: item.itemIdx + 1,
                                    cx: item.cx, focus: item.focus, dwellProgress: dwellProgress,
                                    time: time, reducedMotion: reducedMotion)
            } else {
                drawWingSpecimen(ctx, relic: item.relic, archiveIdx: item.itemIdx + 1,
                                 cx: item.cx, dist: abs(item.rel))
            }
        }
    }

    private func drawCenterHeroRelic(_ ctx: CGContext, relic: ArknightsRelicAsset.RelicItem,
                                     archiveIdx: Int, cx: CGFloat, focus: CGFloat,
                                     dwellProgress: Double, time: Double, reducedMotion: Bool) {
        ctx.saveGState()
        ctx.setAlpha(min(1.0, focus * 1.15))

        let goldAccent = CGColor(red: 0.84, green: 0.70, blue: 0.44, alpha: 0.92)
        let goldDim = CGColor(red: 0.76, green: 0.64, blue: 0.42, alpha: 0.46)

        // Centered hero composition spans 820px wide: left = 310×310 specimen box, right = 470px clean serif typography
        let stageW: CGFloat = 820.0
        let leftX = cx - stageW * 0.5
        let boxSize: CGFloat = 240.0 + focus * 72.0 // scales up to 312×312 at full focus
        let boxRect = CGRect(x: leftX, y: 262.0 - boxSize * 0.5, width: boxSize, height: boxSize)

        // Strong, velvety museum backlit diffuser behind the specimen so jet-black/iron relics show crisp silhouettes & details
        let cs = CGColorSpaceCreateDeviceRGB()
        if let spot = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(red: 0.96, green: 0.93, blue: 0.86, alpha: 0.56 * focus),
                CGColor(red: 0.82, green: 0.76, blue: 0.64, alpha: 0.28 * focus),
                CGColor(red: 0.68, green: 0.60, blue: 0.46, alpha: 0.0)
            ] as CFArray,
            locations: [0.0, 0.48, 1.0]
        ) {
            ctx.drawRadialGradient(spot,
                                   startCenter: CGPoint(x: boxRect.midX, y: boxRect.midY),
                                   startRadius: 24,
                                   endCenter: CGPoint(x: boxRect.midX, y: boxRect.midY),
                                   endRadius: boxSize * 0.56, options: [])
        }

        // Ultra-subtle rotating museum astrolabe ring behind specimen
        ctx.saveGState()
        ctx.translateBy(x: boxRect.midX, y: boxRect.midY)
        if !reducedMotion {
            ctx.rotate(by: CGFloat(time * 0.08))
        }
        ctx.setStrokeColor(CGColor(red: 0.82, green: 0.69, blue: 0.44, alpha: 0.16 * focus))
        ctx.setLineWidth(1.0)
        ctx.setLineDash(phase: 0, lengths: [4, 8])
        ctx.addEllipse(in: CGRect(x: -124, y: -124, width: 248, height: 248))
        ctx.strokePath()
        ctx.restoreGState()

        // Crisp 1px antique-gold corner L-brackets (zero filled box)
        drawCornerBrackets(ctx, rect: boxRect, arm: 16, color: goldAccent, width: 1.4)

        // Top-left 3-digit archive number
        let numStr = String(format: "%03d", archiveIdx)
        Draw.text(ctx, numStr, x: Int(boxRect.minX + 12), y: Int(boxRect.minY + 10),
                  font: .monospacedDigitSystemFont(ofSize: 14.0, weight: .medium),
                  color: goldAccent)

        // Oversized 268×268 bare levitating relic specimen with subtle warm rim-light shadow for dark-object legibility
        let bobY: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 1.45)) * 4.0
        let iconSide: CGFloat = boxSize * 0.84
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 16, color: CGColor(red: 1.0, green: 0.94, blue: 0.80, alpha: 0.28 * focus))
        drawCGImage(ctx, relic.iconImage, in: CGRect(
            x: boxRect.midX - iconSide * 0.5,
            y: boxRect.midY - iconSide * 0.5 + bobY,
            width: iconSide, height: iconSide
        ))
        ctx.restoreGState()

        // Right-side typography block (fades in smoothly when near center)
        if focus > 0.35 {
            let textAlpha = min(1.0, (focus - 0.35) / 0.55)
            ctx.saveGState()
            ctx.setAlpha(textAlpha)

            let tx = Int(boxRect.maxX + 34.0)
            let maxW: CGFloat = 468.0

            // Subtle eyebrow with archive number
            Draw.text(ctx, "RELIC SPECIMEN  //  NO.\(numStr)", x: tx, y: 112,
                      font: .monospacedSystemFont(ofSize: 11.5, weight: .semibold),
                      color: goldDim)

            // Large Serif Chinese Name
            let titleFont = serifFont(size: 36.0, weight: .semibold)
            Draw.text(ctx, ArknightsMusicRenderer.truncate(relic.name, maxWidth: maxW, font: titleFont),
                      x: tx, y: 138, font: titleFont,
                      color: CGColor(red: 0.96, green: 0.94, blue: 0.90, alpha: 0.98))

            // Antique gold hairline rule
            Draw.line(ctx, from: CGPoint(x: CGFloat(tx), y: 192), to: CGPoint(x: CGFloat(tx) + 120, y: 192),
                      color: goldAccent, width: 1.4)

            // Crisp readable effect text
            let usageFont = NSFont.systemFont(ofSize: 16.0, weight: .medium)
            let usageLines = wrapText(relic.usage, maxWidth: maxW, font: usageFont, maxLines: 3)
            for (i, line) in usageLines.enumerated() {
                Draw.text(ctx, line, x: tx, y: 210 + i * 26, font: usageFont,
                          color: CGColor(red: 0.90, green: 0.80, blue: 0.58, alpha: 0.96))
            }

            // Flavor lore quote below
            let loreTopY = 304
            Draw.line(ctx, from: CGPoint(x: CGFloat(tx), y: CGFloat(loreTopY - 12)),
                      to: CGPoint(x: CGFloat(tx) + maxW, y: CGFloat(loreTopY - 12)),
                      color: CGColor(red: 1.0, green: 0.95, blue: 0.86, alpha: 0.09), width: 1.0)

            let loreFont = serifFont(size: 13.5, weight: .regular)
            let loreLines = wrapText("“\(relic.lore)”", maxWidth: maxW, font: loreFont, maxLines: 3)
            for (i, line) in loreLines.enumerated() {
                Draw.text(ctx, line, x: tx, y: loreTopY + i * 24, font: loreFont,
                          color: CGColor(red: 0.64, green: 0.62, blue: 0.58, alpha: 0.82))
            }

            // Minimalist dwell progress hairline under text
            let barY: CGFloat = 408.0
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.08))
            ctx.fill(CGRect(x: CGFloat(tx), y: barY, width: 220, height: 2))
            ctx.setFillColor(goldAccent)
            ctx.fill(CGRect(x: CGFloat(tx), y: barY, width: 220 * CGFloat(dwellProgress), height: 2))

            ctx.restoreGState()
        }

        ctx.restoreGState()
    }

    private func drawWingSpecimen(_ ctx: CGContext, relic: ArknightsRelicAsset.RelicItem,
                                  archiveIdx: Int, cx: CGFloat, dist: Double) {
        let scale = CGFloat(max(0.76, 1.0 - max(0.0, dist - 1.0) * 0.14))
        let cellW: CGFloat = 196.0 * scale
        let cellH: CGFloat = 216.0 * scale
        let rect = CGRect(x: cx - cellW * 0.5, y: 262.0 - cellH * 0.5, width: cellW, height: cellH)
        let alpha = CGFloat(max(0.56, 0.88 - max(0.0, dist - 1.0) * 0.22))

        ctx.saveGState()
        ctx.setAlpha(alpha)

        // Diffused warm museum backlight inside each wing cell so dark/black relics stay clearly readable
        let cs = CGColorSpaceCreateDeviceRGB()
        if let spot = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(red: 0.95, green: 0.92, blue: 0.84, alpha: 0.38),
                CGColor(red: 0.80, green: 0.74, blue: 0.62, alpha: 0.14),
                CGColor(red: 0.80, green: 0.74, blue: 0.62, alpha: 0.0)
            ] as CFArray,
            locations: [0.0, 0.52, 1.0]
        ) {
            ctx.drawRadialGradient(spot,
                                   startCenter: CGPoint(x: rect.midX, y: rect.midY - 6),
                                   startRadius: 10,
                                   endCenter: CGPoint(x: rect.midX, y: rect.midY - 6),
                                   endRadius: cellW * 0.48, options: [])
        }

        // Pure 1px dim corner L-brackets (zero filled card)
        drawCornerBrackets(ctx, rect: rect, arm: 9,
                           color: CGColor(red: 0.78, green: 0.72, blue: 0.62, alpha: 0.46), width: 1.0)

        let numStr = String(format: "%03d", archiveIdx)
        Draw.text(ctx, numStr, x: Int(rect.minX + 9), y: Int(rect.minY + 7),
                  font: .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular),
                  color: CGColor(red: 0.70, green: 0.66, blue: 0.60, alpha: 0.74))

        let iconSide = cellW * 0.72
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 10, color: CGColor(red: 1.0, green: 0.95, blue: 0.84, alpha: 0.20))
        drawCGImage(ctx, relic.iconImage, in: CGRect(
            x: rect.midX - iconSide * 0.5,
            y: rect.midY - iconSide * 0.5 - 6,
            width: iconSide, height: iconSide
        ))
        ctx.restoreGState()

        let nf = serifFont(size: 13.0 * scale, weight: .regular)
        Draw.centeredText(ctx, ArknightsMusicRenderer.truncate(relic.name, maxWidth: cellW - 18, font: nf),
                          cx: Int(rect.midX), y: Int(rect.maxY - 28 * scale), font: nf,
                          color: CGColor(red: 0.86, green: 0.84, blue: 0.80, alpha: 0.86))

        ctx.restoreGState()
    }

    // MARK: - Helpers

    private func drawCornerBrackets(_ ctx: CGContext, rect: CGRect, arm: CGFloat, color: CGColor, width: CGFloat) {
        ctx.saveGState()
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        let x0 = rect.minX, x1 = rect.maxX, y0 = rect.minY, y1 = rect.maxY
        ctx.move(to: CGPoint(x: x0, y: y0 + arm)); ctx.addLine(to: CGPoint(x: x0, y: y0)); ctx.addLine(to: CGPoint(x: x0 + arm, y: y0))
        ctx.move(to: CGPoint(x: x1 - arm, y: y0)); ctx.addLine(to: CGPoint(x: x1, y: y0)); ctx.addLine(to: CGPoint(x: x1, y: y0 + arm))
        ctx.move(to: CGPoint(x: x0, y: y1 - arm)); ctx.addLine(to: CGPoint(x: x0, y: y1)); ctx.addLine(to: CGPoint(x: x0 + arm, y: y1))
        ctx.move(to: CGPoint(x: x1 - arm, y: y1)); ctx.addLine(to: CGPoint(x: x1, y: y1)); ctx.addLine(to: CGPoint(x: x1, y: y1 - arm))
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawDiamond(_ ctx: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat, color: CGColor) {
        ctx.saveGState()
        ctx.setFillColor(color)
        ctx.move(to: CGPoint(x: cx, y: cy - r))
        ctx.addLine(to: CGPoint(x: cx + r, y: cy))
        ctx.addLine(to: CGPoint(x: cx, y: cy + r))
        ctx.addLine(to: CGPoint(x: cx - r, y: cy))
        ctx.closePath()
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func serifFont(size: CGFloat, weight: NSFont.Weight) -> NSFont {
        if let song = NSFont(name: weight == .semibold || weight == .bold ? "Songti SC Bold" : "Songti SC Regular", size: size) {
            return song
        }
        return NSFont.systemFont(ofSize: size, weight: weight)
    }

    private func wrapText(_ text: String, maxWidth: CGFloat, font: NSFont, maxLines: Int) -> [String] {
        let cleaned = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return [] }
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        var lines: [String] = []
        var cur = ""
        for ch in cleaned {
            let candidate = cur + String(ch)
            let w = (candidate as NSString).size(withAttributes: attrs).width
            if w > maxWidth && !cur.isEmpty {
                lines.append(cur)
                cur = String(ch)
                if lines.count >= maxLines { break }
            } else {
                cur = candidate
            }
        }
        if lines.count < maxLines && !cur.isEmpty {
            lines.append(cur)
        } else if lines.count == maxLines && !cur.isEmpty {
            lines[maxLines - 1] = ArknightsMusicRenderer.truncate(lines[maxLines - 1] + "…", maxWidth: maxWidth, font: font)
        }
        return lines
    }

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }
}
