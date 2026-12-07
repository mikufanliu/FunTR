// ArknightsRelicRenderer.swift — 1920 × 480 Official Arknights Integrated Strategies "珍藏陈列室 SHOWROOM"
//
// Modeled directly on the official Hypergryph IS web exhibition (`ak.hypergryph.com/is/crimsonsolitaire`):
//   · Deep theater obsidian backdrop with ultra-low-contrast topic crest watermark & misty vignette
//   · Minimalist top header: thin antique-gold hairlines + diamond finials + serif "珍藏陈列室" + tracked "SHOWROOM"
//   · Left museum focal alcove (`x: 34 .. 590`): bare levitating relic specimen with subtle spotlight,
//     serif title, restrained gold effect line, and muted flavor inscription (zero plastic rarity pills)
//   · Right showroom matrix (`x: 640 .. 1882`): 2 rows × 7 columns of pure corner-bracketed 1px dark cells
//     with faint 3-digit archive indices (`001`, `002`, ...) — zero solid card fills, zero rounded boxes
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

    private var scrollOffsetPx: Double = 0.0
    private var lastRenderTime: Double = 0.0
    private var lastFocusIdx: Int = -1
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
            guard enabledSet.contains(relic.id) else {
                return false
            }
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

        // Smooth dwell-advance focus index (changes every ~5.5s at default speed 34)
        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        let focusDur = speed > 0.1 ? max(2.2, 185.0 / speed) : 999999.0
        let focusIdx: Int
        if speed > 0.1 {
            let phase = max(0.0, time) / focusDur
            focusIdx = Int(floor(phase)) % activeRelics.count
            if lastFocusIdx >= 0 && focusIdx != lastFocusIdx {
                completedUnitCount += 1
            }
            lastFocusIdx = focusIdx
        } else {
            focusIdx = 0
        }
        let activeRelic = activeRelics[focusIdx]

        // 1. Deep obsidian theater backdrop + subtle low-contrast official IS emblem watermark
        drawShowroomBackdrop(ctx, relic: activeRelic, time: time)

        // 2. Official top header: — ❖ 珍藏陈列室 ❖ — / SHOWROOM
        drawShowroomHeader(ctx, relic: activeRelic)

        // 3. Left focal museum alcove (`x: 42 .. 590`)
        drawFocalAlcove(ctx, relic: activeRelic, archiveNumber: focusIdx + 1, totalCount: activeRelics.count, time: time, reducedMotion: reducedMotion)

        // 4. Right showroom matrix (`x: 642 .. 1876`): 2 rows × 7 columns of pure 1px L-corner cells
        drawShowroomMatrix(ctx, relics: activeRelics, focusIdx: focusIdx, dt: dt, speed: speed, time: time)
    }

    // MARK: - 1. Deep Obsidian Theater Backdrop

    private func drawShowroomBackdrop(_ ctx: CGContext, relic: ArknightsRelicAsset.RelicItem, time: Double) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        ctx.setFillColor(CGColor(red: 0.025, green: 0.025, blue: 0.028, alpha: 1.0))
        ctx.fill(fullRect)

        // Ultra-subtle official IS topic backdrop ghosted at ~14% opacity
        if let tv = ArknightsRelicAsset.topicVisuals[relic.topicId] {
            ctx.saveGState()
            ctx.setAlpha(0.14)
            drawCGImage(ctx, tv.bgImage, in: fullRect)
            ctx.restoreGState()

            // Official IS emblem crest ghosted softly in the far-left darkness (matching crimsonsolitaire showroom)
            ctx.saveGState()
            ctx.setAlpha(0.09)
            let crestRect = CGRect(x: -36, y: 66, width: 380, height: 350)
            drawCGImage(ctx, tv.logoImage, in: crestRect)
            ctx.restoreGState()
        }

        // Deep obsidian radial vignette keeping edges pitch black
        let cs = CGColorSpaceCreateDeviceRGB()
        if let grad = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(red: 0.02, green: 0.02, blue: 0.025, alpha: 0.15),
                CGColor(red: 0.015, green: 0.015, blue: 0.018, alpha: 0.82),
                CGColor(red: 0.01, green: 0.01, blue: 0.012, alpha: 0.96)
            ] as CFArray,
            locations: [0.0, 0.65, 1.0]
        ) {
            ctx.drawRadialGradient(
                grad,
                startCenter: CGPoint(x: 960, y: 240),
                startRadius: 120,
                endCenter: CGPoint(x: 960, y: 240),
                endRadius: 1080,
                options: [.drawsAfterEndLocation]
            )
        }

        // Subtle atmospheric mist at bottom edge
        if let mist = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(red: 0.14, green: 0.13, blue: 0.12, alpha: 0.0),
                CGColor(red: 0.14, green: 0.13, blue: 0.12, alpha: 0.12)
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawLinearGradient(mist, start: CGPoint(x: 0, y: 380), end: CGPoint(x: 0, y: 480), options: [])
        }
    }

    // MARK: - 2. Official Showroom Header (— ✦ 珍藏陈列室 ✦ — / SHOWROOM)

    private func drawShowroomHeader(_ ctx: CGContext, relic: ArknightsRelicAsset.RelicItem) {
        let goldLine = CGColor(red: 0.56, green: 0.46, blue: 0.30, alpha: 0.48)
        let goldBright = CGColor(red: 0.78, green: 0.65, blue: 0.44, alpha: 0.82)
        let ivory = CGColor(red: 0.92, green: 0.90, blue: 0.86, alpha: 0.94)

        let cy: CGFloat = 28.0
        // Left & right thin header rules flanking the title
        Draw.line(ctx, from: CGPoint(x: 642, y: cy), to: CGPoint(x: 1138, y: cy), color: goldLine, width: 1.0)
        Draw.line(ctx, from: CGPoint(x: 1380, y: cy), to: CGPoint(x: 1876, y: cy), color: goldLine, width: 1.0)

        // Small diamond finials
        drawDiamond(ctx, cx: 1148, cy: cy, r: 3.0, color: goldBright)
        drawDiamond(ctx, cx: 1370, cy: cy, r: 3.0, color: goldBright)

        // Serif Chinese title centered over the right showroom matrix (`cx = 1259`)
        let titleFont = serifFont(size: 20.0, weight: .regular)
        Draw.centeredText(ctx, "珍 藏 陈 列 室", cx: 1259, y: 15, font: titleFont, color: ivory)

        // Tracked muted antique-gold English subtitle
        let subFont = serifFont(size: 10.5, weight: .regular)
        Draw.centeredText(ctx, "S H O W R O O M", cx: 1259, y: 40, font: subFont,
                          color: CGColor(red: 0.66, green: 0.54, blue: 0.36, alpha: 0.78))

        // Top-left faint topic archive line
        let topicStr = relic.topicName.isEmpty ? "INTEGRATED STRATEGIES" : relic.topicName
        Draw.text(ctx, topicStr, x: 48, y: 20, font: serifFont(size: 12.5, weight: .regular),
                  color: CGColor(red: 0.66, green: 0.56, blue: 0.40, alpha: 0.72))
        Draw.line(ctx, from: CGPoint(x: 48, y: 42), to: CGPoint(x: 590, y: 42),
                  color: CGColor(red: 0.56, green: 0.46, blue: 0.30, alpha: 0.25), width: 1.0)
    }

    // MARK: - 3. Left Focal Museum Alcove

    private func drawFocalAlcove(_ ctx: CGContext, relic: ArknightsRelicAsset.RelicItem,
                                 archiveNumber: Int, totalCount: Int,
                                 time: Double, reducedMotion: Bool) {
        let goldAccent = CGColor(red: 0.76, green: 0.62, blue: 0.40, alpha: 0.90)
        let faintBracket = CGColor(red: 0.74, green: 0.61, blue: 0.40, alpha: 0.52)

        // Subtle vertical divider separating focal alcove from the matrix
        Draw.line(ctx, from: CGPoint(x: 616, y: 66), to: CGPoint(x: 616, y: 442),
                  color: CGColor(red: 1.0, green: 0.96, blue: 0.88, alpha: 0.08), width: 1.0)

        // Specimen stage (bare icon framed only by 1px L-brackets, zero filled box)
        let boxRect = CGRect(x: 48, y: 74, width: 214, height: 214)
        drawCornerBrackets(ctx, rect: boxRect, arm: 12, color: faintBracket, width: 1.0)

        // Soft gallery spotlight behind specimen
        let cs = CGColorSpaceCreateDeviceRGB()
        if let spot = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(red: 0.86, green: 0.74, blue: 0.50, alpha: 0.16),
                CGColor(red: 0.86, green: 0.74, blue: 0.50, alpha: 0.0)
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawRadialGradient(
                spot,
                startCenter: CGPoint(x: boxRect.midX, y: boxRect.midY),
                startRadius: 8,
                endCenter: CGPoint(x: boxRect.midX, y: boxRect.midY),
                endRadius: 112,
                options: []
            )
        }

        // Archive index in top-left corner of the bracket (matching official 145/146 style)
        let idxStr = String(format: "%03d", archiveNumber)
        Draw.text(ctx, idxStr, x: Int(boxRect.minX + 8), y: Int(boxRect.minY + 6),
                  font: .monospacedDigitSystemFont(ofSize: 12.5, weight: .regular),
                  color: CGColor(red: 0.62, green: 0.58, blue: 0.52, alpha: 0.62))

        // Bare levitating specimen icon
        let bobY: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 1.4)) * 3.5
        let iconSide: CGFloat = 166.0
        let iconRect = CGRect(
            x: boxRect.midX - iconSide * 0.5,
            y: boxRect.midY - iconSide * 0.5 + bobY,
            width: iconSide,
            height: iconSide
        )
        drawCGImage(ctx, relic.iconImage, in: iconRect)

        // Right column of focal alcove: Typography only (clean, airy, museum label)
        let tx = 286
        let maxW: CGFloat = 304.0

        Draw.text(ctx, "ARCHIVE NO. \(idxStr) / \(String(format: "%03d", totalCount))",
                  x: tx, y: 78,
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .medium),
                  color: CGColor(red: 0.64, green: 0.54, blue: 0.38, alpha: 0.76))

        let nameFont = serifFont(size: 26.0, weight: .semibold)
        Draw.text(ctx, ArknightsMusicRenderer.truncate(relic.name, maxWidth: maxW, font: nameFont),
                  x: tx, y: 104, font: nameFont,
                  color: CGColor(red: 0.95, green: 0.93, blue: 0.89, alpha: 0.98))

        // Thin horizontal gold hairline under title
        Draw.line(ctx, from: CGPoint(x: CGFloat(tx), y: 146), to: CGPoint(x: CGFloat(tx) + 86, y: 146),
                  color: goldAccent, width: 1.2)

        // Usage / effect lines (clean multi-line wrapped)
        let usageFont = NSFont.systemFont(ofSize: 13.5, weight: .medium)
        let usageLines = wrapText(relic.usage, maxWidth: maxW, font: usageFont, maxLines: 4)
        for (i, line) in usageLines.enumerated() {
            Draw.text(ctx, line, x: tx, y: 160 + i * 22, font: usageFont,
                      color: CGColor(red: 0.86, green: 0.78, blue: 0.62, alpha: 0.92))
        }

        // Bottom lore inscription spanning full left alcove width (`x: 48 .. 590`)
        Draw.line(ctx, from: CGPoint(x: 48, y: 314), to: CGPoint(x: 590, y: 314),
                  color: CGColor(red: 1.0, green: 0.95, blue: 0.85, alpha: 0.10), width: 1.0)

        let loreFont = serifFont(size: 13.0, weight: .regular)
        let loreLines = wrapText("“\(relic.lore)”", maxWidth: 542.0, font: loreFont, maxLines: 4)
        for (i, line) in loreLines.enumerated() {
            Draw.text(ctx, line, x: 48, y: 332 + i * 24, font: loreFont,
                      color: CGColor(red: 0.62, green: 0.60, blue: 0.56, alpha: 0.78))
        }
    }

    // MARK: - 4. Right Showroom Matrix (Pure 1px Corner-Bracketed Grid, Zero Filled Cards)

    private func drawShowroomMatrix(_ ctx: CGContext, relics: [ArknightsRelicAsset.RelicItem],
                                    focusIdx: Int, dt: Double, speed: Double, time: Double) {
        // 2 rows × 7 columns visible inside `x: 642 .. 1876`, `y: 66 .. 450`
        let cellW: CGFloat = 162.0
        let cellH: CGFloat = 180.0
        let gapX: CGFloat = 17.0
        let gapY: CGFloat = 20.0
        let pitchX = Double(cellW + gapX)

        // Ensure focus column stays gently centered/visible by scrolling smoothly
        let totalCols = max(1, (relics.count + 1) / 2)
        let totalCycle = pitchX * Double(totalCols)
        if totalCols > 7 && speed > 0.1 {
            // Smoothly follow focus column or continuous slow drift
            let targetOffset = Double(max(0, (focusIdx / 2) - 2)) * pitchX
            let diff = targetOffset - scrollOffsetPx
            if abs(diff) > totalCycle * 0.45 {
                scrollOffsetPx = targetOffset
            } else {
                scrollOffsetPx += diff * min(1.0, dt * 2.4)
            }
        } else {
            scrollOffsetPx = 0.0
        }

        let matrixRect = CGRect(x: 640, y: 62, width: 1242, height: 394)
        ctx.saveGState()
        ctx.clip(to: matrixRect)

        let firstCol = max(0, Int(floor(scrollOffsetPx / pitchX)))
        let subOffset = scrollOffsetPx - Double(firstCol) * pitchX

        let dimBracket = CGColor(red: 0.76, green: 0.72, blue: 0.66, alpha: 0.18)
        let activeBracket = CGColor(red: 0.84, green: 0.70, blue: 0.44, alpha: 0.88)
        let dimIndexCol = CGColor(red: 0.55, green: 0.52, blue: 0.48, alpha: 0.34)
        let activeIndexCol = CGColor(red: 0.86, green: 0.74, blue: 0.48, alpha: 0.92)

        for slot in 0..<9 {
            let colIdx = (firstCol + slot) % totalCols
            let drawX = CGFloat(642.0 + Double(slot) * pitchX - subOffset)
            if drawX > 1890 || drawX + cellW < 620 {
                continue
            }

            for row in 0..<2 {
                let itemIdx = (colIdx * 2 + row) % relics.count
                let relic = relics[itemIdx]
                let isFocused = (itemIdx == focusIdx)
                let drawY = 66.0 + CGFloat(row) * (cellH + gapY)
                let cellRect = CGRect(x: drawX, y: drawY, width: cellW, height: cellH)

                // Ultra-faint translucent dark tint ONLY for the focused cell; others are completely bare!
                if isFocused {
                    ctx.setFillColor(CGColor(red: 0.80, green: 0.68, blue: 0.44, alpha: 0.06))
                    ctx.fill(cellRect)
                }

                // Pure 1px corner L-brackets (exact showroom signature)
                drawCornerBrackets(ctx, rect: cellRect, arm: isFocused ? 11 : 7,
                                   color: isFocused ? activeBracket : dimBracket,
                                   width: isFocused ? 1.4 : 0.9)

                // Top-left faint 3-digit catalog number (`001`, `002`, ...)
                let numStr = String(format: "%03d", itemIdx + 1)
                Draw.text(ctx, numStr, x: Int(cellRect.minX + 8), y: Int(cellRect.minY + 6),
                          font: .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular),
                          color: isFocused ? activeIndexCol : dimIndexCol)

                // Bare relic icon floating in the center of the cell
                let iconSide: CGFloat = isFocused ? 124.0 : 114.0
                let iconRect = CGRect(
                    x: cellRect.midX - iconSide * 0.5,
                    y: cellRect.midY - iconSide * 0.5 + 4,
                    width: iconSide,
                    height: iconSide
                )
                ctx.saveGState()
                ctx.setAlpha(isFocused ? 1.0 : 0.86)
                drawCGImage(ctx, relic.iconImage, in: iconRect)
                ctx.restoreGState()
            }
        }

        ctx.restoreGState()
    }

    // MARK: - Helpers

    private func drawCornerBrackets(_ ctx: CGContext, rect: CGRect, arm: CGFloat, color: CGColor, width: CGFloat) {
        ctx.saveGState()
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        let x0 = rect.minX, x1 = rect.maxX, y0 = rect.minY, y1 = rect.maxY
        // Top-left
        ctx.move(to: CGPoint(x: x0, y: y0 + arm)); ctx.addLine(to: CGPoint(x: x0, y: y0)); ctx.addLine(to: CGPoint(x: x0 + arm, y: y0))
        // Top-right
        ctx.move(to: CGPoint(x: x1 - arm, y: y0)); ctx.addLine(to: CGPoint(x: x1, y: y0)); ctx.addLine(to: CGPoint(x: x1, y: y0 + arm))
        // Bottom-left
        ctx.move(to: CGPoint(x: x0, y: y1 - arm)); ctx.addLine(to: CGPoint(x: x0, y: y1)); ctx.addLine(to: CGPoint(x: x0 + arm, y: y1))
        // Bottom-right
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
                if lines.count >= maxLines {
                    break
                }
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
