// ArknightsRelicRenderer.swift — 1920 × 480 Arknights Integrated Strategies Relic Curio Cabinet (肉鸽藏品陈列柜)
//
// Standalone 1920 × 480 scrolling showcase of 130 authentic Integrated Strategies (肉鸽) Relics from PRTS:
//   · Covers all 5 major IS themes:
//     - 傀影与猩红孤钻 (Crimson Solitaire)
//     - 水月与深蓝之树 (Mizuki & Caerula Arbor)
//     - 探索者的银凇止境 (Expeditioners' Joklumarkar)
//     - 萨卡兹的无终奇语 (Sarkaz's Furnaceside Fables)
//     - 岁的界园志异 (Tales Within the Sand / Sui)
//   · Two-row dark-obsidian & antique-brass curio cabinet shelf layout (10 relic cases visible at once)
//   · Each relic case features:
//     - Rarity-graded metallic frame & aura (SUPER_RARE Gold, RARE Violet-Rose, NORMAL Slate-Silver)
//     - Authentic PRTS 172 × 148 relic illustration on a velvet pedestal
//     - Topic badge, relic title, tactical effect (`usage`), and atmospheric lore snippet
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
                return 36.0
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
            case .all:
                return true
            case .rogue4:
                return relic.topicId == "rogue_4"
            case .rogue3:
                return relic.topicId == "rogue_3"
            case .rogue2:
                return relic.topicId == "rogue_2"
            case .rogue1:
                return relic.topicId == "rogue_1"
            case .rogue5:
                return relic.topicId == "rogue_5"
            }
        }
        let activeRelics = baseRelics.isEmpty ? ArknightsRelicAsset.relics : baseRelics

        drawCurioCabinetBackground(ctx, time: time)

        // Two-row curio shelf: each column holds 2 relic plaques (top & bottom)
        let colW: CGFloat = 362.0
        let cardH: CGFloat = 212.0
        let gapX: CGFloat = 16.0
        let pitch = Double(colW + gapX)
        let totalCols = max(1, (activeRelics.count + 1) / 2)
        let totalCycle = pitch * Double(totalCols)

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if totalCols > 5 && speed > 0.1 {
            scrollOffsetPx = (scrollOffsetPx + dt * speed).truncatingRemainder(dividingBy: totalCycle)
        } else if totalCols <= 5 {
            scrollOffsetPx = 0.0
        }

        let firstCol = Int(floor(scrollOffsetPx / pitch))
        let subOffset = scrollOffsetPx - Double(firstCol) * pitch
        let leftMargin: Double = 22.0

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 12, y: 10, width: 1896, height: 460))

        for slot in 0..<7 {
            let colIdx = (firstCol + slot) % totalCols
            let drawX = CGFloat(leftMargin + Double(slot) * pitch - subOffset)
            if drawX > 1930 || drawX + colW < -20 {
                continue
            }

            let topRelic = activeRelics[(colIdx * 2) % activeRelics.count]
            let botRelic = activeRelics[(colIdx * 2 + 1) % activeRelics.count]

            let topRect = CGRect(x: drawX, y: 18, width: colW, height: cardH)
            let botRect = CGRect(x: drawX, y: 250, width: colW, height: cardH)

            drawRelicPlaque(ctx, relic: topRelic, rect: topRect, index: colIdx * 2, time: time, reducedMotion: reducedMotion)
            drawRelicPlaque(ctx, relic: botRelic, rect: botRect, index: colIdx * 2 + 1, time: time, reducedMotion: reducedMotion)
        }

        ctx.restoreGState()
    }

    // MARK: - Curio Cabinet Background & Brass Shelf Divider

    private func drawCurioCabinetBackground(_ ctx: CGContext, time: Double) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        let topCol = CGColor(red: 0.067, green: 0.063, blue: 0.075, alpha: 1.0)
        let midCol = CGColor(red: 0.047, green: 0.045, blue: 0.055, alpha: 1.0)
        let botCol = CGColor(red: 0.063, green: 0.059, blue: 0.071, alpha: 1.0)

        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [topCol, midCol, botCol] as CFArray,
                                 locations: [0.0, 0.5, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: 0, y: 0),
                                   end: CGPoint(x: 0, y: 480),
                                   options: [])
        } else {
            ctx.setFillColor(topCol)
            ctx.fill(fullRect)
        }

        // Subtle antique brass curio shelf rail between Row 1 (y: 18..230) and Row 2 (y: 250..462)
        let shelfY: CGFloat = 240.0
        Draw.line(ctx,
                  from: CGPoint(x: 16, y: shelfY),
                  to: CGPoint(x: 1904, y: shelfY),
                  color: CGColor(red: 0.54, green: 0.44, blue: 0.28, alpha: 0.42),
                  width: 2.0)
        Draw.line(ctx,
                  from: CGPoint(x: 16, y: shelfY + 2),
                  to: CGPoint(x: 1904, y: shelfY + 2),
                  color: CGColor(red: 0.12, green: 0.10, blue: 0.08, alpha: 0.85),
                  width: 1.5)

        // Outer museum cabinet frame
        ctx.setStrokeColor(CGColor(red: 0.48, green: 0.39, blue: 0.25, alpha: 0.65))
        ctx.setLineWidth(1.5)
        ctx.stroke(CGRect(x: 10, y: 10, width: 1900, height: 460))
    }

    // MARK: - Single Relic Curio Case

    private func drawRelicPlaque(_ ctx: CGContext, relic: ArknightsRelicAsset.RelicItem,
                                 rect: CGRect, index: Int, time: Double, reducedMotion: Bool) {
        let cornerRadius: CGFloat = 9.0
        let cardPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

        // Rarity palette (SUPER_RARE = Antique Gold, RARE = Crimson/Violet, NORMAL = Steel Bronze)
        let accentCol: CGColor
        let glowCol: CGColor
        let rarityTag: String
        switch relic.rarity {
        case "SUPER_RARE":
            accentCol = CGColor(red: 0.94, green: 0.76, blue: 0.32, alpha: 1.0)
            glowCol   = CGColor(red: 0.94, green: 0.74, blue: 0.26, alpha: 0.20)
            rarityTag = "SSR 稀世秘宝"
        case "RARE":
            accentCol = CGColor(red: 0.78, green: 0.52, blue: 0.92, alpha: 1.0)
            glowCol   = CGColor(red: 0.68, green: 0.38, blue: 0.86, alpha: 0.17)
            rarityTag = "SR 珍奇藏品"
        default:
            accentCol = CGColor(red: 0.62, green: 0.67, blue: 0.74, alpha: 1.0)
            glowCol   = CGColor(red: 0.50, green: 0.56, blue: 0.64, alpha: 0.14)
            rarityTag = "N 普通藏品"
        }

        // Topic theme tint
        let topicDotCol: CGColor
        switch relic.topicId {
        case "rogue_4":
            topicDotCol = CGColor(red: 0.88, green: 0.26, blue: 0.24, alpha: 1.0)
        case "rogue_3":
            topicDotCol = CGColor(red: 0.32, green: 0.74, blue: 0.88, alpha: 1.0)
        case "rogue_2":
            topicDotCol = CGColor(red: 0.24, green: 0.52, blue: 0.94, alpha: 1.0)
        case "rogue_5":
            topicDotCol = CGColor(red: 0.42, green: 0.82, blue: 0.58, alpha: 1.0)
        default:
            topicDotCol = CGColor(red: 0.86, green: 0.36, blue: 0.48, alpha: 1.0)
        }

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        // Velvet dark-charcoal plaque fill
        let cTop = CGColor(red: 0.118, green: 0.114, blue: 0.133, alpha: 0.96)
        let cBot = CGColor(red: 0.082, green: 0.078, blue: 0.094, alpha: 0.98)
        if let cg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [cTop, cBot] as CFArray,
                               locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(cg,
                                   start: CGPoint(x: rect.midX, y: rect.minY),
                                   end: CGPoint(x: rect.midX, y: rect.maxY),
                                   options: [])
        }

        // Left pedestal alcove for the 172 × 148 PRTS Relic Icon
        let alcoveRect = CGRect(x: rect.minX + 10, y: rect.minY + 12, width: 132, height: 188)
        let alcovePath = CGPath(roundedRect: alcoveRect, cornerWidth: 7, cornerHeight: 7, transform: nil)
        ctx.setFillColor(CGColor(red: 0.062, green: 0.060, blue: 0.072, alpha: 0.95))
        ctx.addPath(alcovePath)
        ctx.fillPath()

        // Rarity halo ring behind relic icon
        let haloRect = CGRect(x: alcoveRect.midX - 48, y: alcoveRect.midY - 54, width: 96, height: 96)
        ctx.setFillColor(glowCol)
        ctx.fillEllipse(in: haloRect)
        ctx.setStrokeColor(accentCol.copy(alpha: 0.40) ?? accentCol)
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: haloRect.insetBy(dx: 6, dy: 6))

        // Gentle floating levitation for the relic icon
        let floatY: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 2.0 + Double(index) * 0.85) * 2.5)
        let iconW: CGFloat = 122.0
        let iconH: CGFloat = 105.0
        let iconRect = CGRect(x: alcoveRect.midX - iconW * 0.5,
                              y: alcoveRect.minY + 26 + floatY,
                              width: iconW,
                              height: iconH)
        drawCGImage(ctx, relic.iconImage, in: iconRect)

        // Rarity badge pill at bottom of alcove
        let pillRect = CGRect(x: alcoveRect.minX + 10, y: alcoveRect.maxY - 28, width: alcoveRect.width - 20, height: 20)
        let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 4, cornerHeight: 4, transform: nil)
        ctx.setFillColor(CGColor(red: 0.14, green: 0.13, blue: 0.16, alpha: 0.95))
        ctx.addPath(pillPath)
        ctx.fillPath()
        ctx.setStrokeColor(accentCol.copy(alpha: 0.75) ?? accentCol)
        ctx.setLineWidth(1.0)
        ctx.addPath(pillPath)
        ctx.strokePath()
        Draw.centeredText(ctx, rarityTag,
                          cx: Int(pillRect.midX), y: Int(pillRect.minY + 3),
                          font: .systemFont(ofSize: 10.5, weight: .bold),
                          color: accentCol)

        // Right metadata column (`x: rect.minX + 154 .. rect.maxX - 12`)
        let textX = rect.minX + 154.0
        let textW = rect.maxX - textX - 12.0

        // 1. Topic tag bar
        ctx.setFillColor(topicDotCol)
        ctx.fillEllipse(in: CGRect(x: textX, y: rect.minY + 17, width: 8, height: 8))
        Draw.text(ctx, relic.topicName,
                  x: Int(textX + 13), y: Int(rect.minY + 13),
                  font: .systemFont(ofSize: 11.0, weight: .semibold),
                  color: CGColor(red: 0.68, green: 0.70, blue: 0.76, alpha: 0.92))

        // 2. Relic Title
        let titleStr = truncateText(relic.name, maxWidth: textW, font: .systemFont(ofSize: 17.5, weight: .bold))
        Draw.text(ctx, titleStr,
                  x: Int(textX), y: Int(rect.minY + 33),
                  font: .systemFont(ofSize: 17.5, weight: .bold),
                  color: CGColor(red: 0.97, green: 0.95, blue: 0.90, alpha: 1.0))

        // Brass divider line under title
        Draw.line(ctx,
                  from: CGPoint(x: textX, y: rect.minY + 60),
                  to: CGPoint(x: rect.maxX - 12, y: rect.minY + 60),
                  color: accentCol.copy(alpha: 0.45) ?? accentCol,
                  width: 1.0)

        // 3. Tactical Effect (`usage` — up to 3 lines in warm amber/gold)
        let usageLines = wrapText(relic.usage, maxWidth: textW, font: .systemFont(ofSize: 12.0, weight: .medium), maxLines: 3)
        for (idx, line) in usageLines.enumerated() {
            Draw.text(ctx, line,
                      x: Int(textX), y: Int(rect.minY + 67 + CGFloat(idx) * 16.5),
                      font: .systemFont(ofSize: 12.0, weight: .medium),
                      color: CGColor(red: 0.92, green: 0.84, blue: 0.68, alpha: 0.96))
        }

        // 4. Atmospheric Lore Snippet (`lore` — up to 4 lines in muted silver-grey italic feel)
        let loreStartY = rect.minY + 69 + CGFloat(usageLines.count) * 16.5 + 6.0
        let remainingLines = max(1, Int((rect.maxY - 12.0 - loreStartY) / 15.0))
        let loreLines = wrapText(relic.lore, maxWidth: textW, font: .systemFont(ofSize: 11.0, weight: .regular), maxLines: min(4, remainingLines))
        for (idx, line) in loreLines.enumerated() {
            Draw.text(ctx, line,
                      x: Int(textX), y: Int(loreStartY + CGFloat(idx) * 15.0),
                      font: .systemFont(ofSize: 11.0, weight: .regular),
                      color: CGColor(red: 0.58, green: 0.60, blue: 0.66, alpha: 0.88))
        }

        ctx.restoreGState()

        // Outer metallic border with top-left corner accent
        ctx.setStrokeColor(accentCol.copy(alpha: 0.65) ?? accentCol)
        ctx.setLineWidth(1.4)
        ctx.addPath(cardPath)
        ctx.strokePath()
    }

    // MARK: - Text Wrapping Helpers

    private func truncateText(_ text: String, maxWidth: CGFloat, font: NSFont) -> String {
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

    private func wrapText(_ text: String, maxWidth: CGFloat, font: NSFont, maxLines: Int) -> [String] {
        guard maxLines > 0, !text.isEmpty else {
            return []
        }
        var lines: [String] = []
        var currentLine = ""
        for ch in text {
            let test = currentLine + String(ch)
            let w = (test as NSString).size(withAttributes: [.font: font]).width
            if w > maxWidth && !currentLine.isEmpty {
                lines.append(currentLine)
                if lines.count >= maxLines {
                    var last = lines[maxLines - 1]
                    if last.count > 1 {
                        last.removeLast()
                        lines[maxLines - 1] = last + "…"
                    }
                    return lines
                }
                currentLine = String(ch)
            } else {
                currentLine = test
            }
        }
        if !currentLine.isEmpty && lines.count < maxLines {
            lines.append(currentLine)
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
