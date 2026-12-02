// ArknightsRelicRenderer.swift — 1920 × 480 Arknights Integrated Strategies Relic Curio Cabinet (肉鸽藏品陈列柜)
//
// Upgraded with authentic in-game Integrated Strategies (集成战略) UI & visual atmosphere:
//   · 5 Official PRTS IS Theme Widescreen Backdrops (`傀影与猩红孤钻`, `水月与深蓝之树`, `探索者的银凇止境`, `萨卡兹的无终奇语`, `岁的界园志异`)
//   · Official IS Theme Emblem Banner Cards (`medalGroupRogue01 ~ 05`) interleaved into the curio shelf
//   · Authentic Originium Ingot (`源石锭` 16 / 12 / 8) price tags + Official Hexagonal IS Theme Medals (`medal_rogue_1_01 ~ 5_01`) on every relic plaque
//   · Radiant SSR / SR / N Sacred Pedestal Halo with rotating mystic rune rings, diagonal light sweep, and levitating 144 × 124 relic icons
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

    private enum ShelfSlot {
        case relic(ArknightsRelicAsset.RelicItem)
        case themeBanner(ArknightsRelicAsset.TopicVisual, Int)
    }

    private var scrollOffsetPx: Double = 0.0
    private var lastRenderTime: Double = 0.0
    private var unitScrollAccum: Double = 0.0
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

        // Build interleaved shelf slots: insert an official IS Theme Emblem Banner Card every 7 relics!
        let topicOrder = ["rogue_1", "rogue_2", "rogue_4", "rogue_3", "rogue_5"]
        var slots: [ShelfSlot] = []
        var bannerCursor = 0
        for (idx, relic) in activeRelics.enumerated() {
            if idx == 2 || (idx > 2 && (idx - 2) % 7 == 0) {
                let tid: String
                switch filter {
                case .all:
                    tid = topicOrder[bannerCursor % topicOrder.count]
                case .rogue4:
                    tid = "rogue_4"
                case .rogue3:
                    tid = "rogue_3"
                case .rogue2:
                    tid = "rogue_2"
                case .rogue1:
                    tid = "rogue_1"
                case .rogue5:
                    tid = "rogue_5"
                }
                if let tv = ArknightsRelicAsset.topicVisuals[tid] {
                    let topicCount = ArknightsRelicAsset.relics.filter { $0.topicId == tid }.count
                    slots.append(.themeBanner(tv, topicCount))
                    bannerCursor += 1
                }
            }
            slots.append(.relic(relic))
        }
        if slots.count % 2 != 0, let first = slots.first {
            slots.append(first)
        }

        let colW: CGFloat = 368.0
        let cardH: CGFloat = 216.0
        let gapX: CGFloat = 14.0
        let pitch = Double(colW + gapX)
        let totalCols = max(1, slots.count / 2)
        let totalCycle = pitch * Double(totalCols)

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if totalCols > 5 && speed > 0.1 {
            let delta = dt * speed
            scrollOffsetPx = (scrollOffsetPx + delta).truncatingRemainder(dividingBy: totalCycle)
            unitScrollAccum += delta
            if unitScrollAccum >= pitch * 5.0 {
                unitScrollAccum -= pitch * 5.0
                completedUnitCount += 1
            }
        } else if totalCols <= 5 {
            scrollOffsetPx = 0.0
        }

        let firstCol = Int(floor(scrollOffsetPx / pitch))
        let subOffset = scrollOffsetPx - Double(firstCol) * pitch
        let leftMargin: Double = 16.0

        drawOfficialISThemeBackdrop(ctx, filter: filter, firstCol: firstCol, time: time)

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 10, y: 8, width: 1900, height: 464))

        for slot in 0..<7 {
            let colIdx = (firstCol + slot) % totalCols
            let drawX = CGFloat(leftMargin + Double(slot) * pitch - subOffset)
            if drawX > 1930 || drawX + colW < -20 {
                continue
            }

            let topSlot = slots[(colIdx * 2) % slots.count]
            let botSlot = slots[(colIdx * 2 + 1) % slots.count]

            let topRect = CGRect(x: drawX, y: 14, width: colW, height: cardH)
            let botRect = CGRect(x: drawX, y: 250, width: colW, height: cardH)

            drawShelfSlot(ctx, slot: topSlot, rect: topRect, index: colIdx * 2, time: time, reducedMotion: reducedMotion)
            drawShelfSlot(ctx, slot: botSlot, rect: botRect, index: colIdx * 2 + 1, time: time, reducedMotion: reducedMotion)
        }

        ctx.restoreGState()
    }

    private func drawShelfSlot(_ ctx: CGContext, slot: ShelfSlot, rect: CGRect, index: Int, time: Double, reducedMotion: Bool) {
        switch slot {
        case .relic(let relic):
            drawRelicPlaque(ctx, relic: relic, rect: rect, index: index, time: time, reducedMotion: reducedMotion)
        case .themeBanner(let visual, let count):
            drawThemeBannerPlaque(ctx, visual: visual, relicCount: count, rect: rect, index: index, time: time)
        }
    }

    // MARK: - 1. Official Integrated Strategies Widescreen Backdrop & Golden Curio Rail

    private func drawOfficialISThemeBackdrop(_ ctx: CGContext, filter: TopicFilter, firstCol: Int, time: Double) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        let topicOrder = ["rogue_1", "rogue_2", "rogue_4", "rogue_3", "rogue_5"]

        let activeTid: String
        switch filter {
        case .all:
            let stage = (firstCol / 4) % topicOrder.count
            activeTid = topicOrder[stage]
        case .rogue4:
            activeTid = "rogue_4"
        case .rogue3:
            activeTid = "rogue_3"
        case .rogue2:
            activeTid = "rogue_2"
        case .rogue1:
            activeTid = "rogue_1"
        case .rogue5:
            activeTid = "rogue_5"
        }

        if let tv = ArknightsRelicAsset.topicVisuals[activeTid] {
            drawCGImage(ctx, tv.bgImage, in: fullRect)
        } else {
            ctx.setFillColor(CGColor(red: 0.05, green: 0.05, blue: 0.07, alpha: 1.0))
            ctx.fill(fullRect)
        }

        // Subtle atmospheric dark-gold & obsidian vignette over the background so cards have rich depth and crystal-clear text
        let topOverlay = CGColor(red: 0.03, green: 0.03, blue: 0.05, alpha: 0.34)
        let midOverlay = CGColor(red: 0.02, green: 0.02, blue: 0.04, alpha: 0.18)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [topOverlay, midOverlay, topOverlay] as CFArray,
                                 locations: [0.0, 0.5, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: 0, y: 0),
                                   end: CGPoint(x: 0, y: 480),
                                   options: [])
        }

        // Ornate antique-brass curio shelf divider rail at y = 240
        let shelfY: CGFloat = 240.0
        Draw.line(ctx,
                  from: CGPoint(x: 14, y: shelfY),
                  to: CGPoint(x: 1906, y: shelfY),
                  color: CGColor(red: 0.78, green: 0.63, blue: 0.34, alpha: 0.52),
                  width: 2.0)
        Draw.line(ctx,
                  from: CGPoint(x: 14, y: shelfY + 2),
                  to: CGPoint(x: 1906, y: shelfY + 2),
                  color: CGColor(red: 0.08, green: 0.07, blue: 0.06, alpha: 0.88),
                  width: 1.5)

        // Outer museum cabinet gold hairline frame
        ctx.setStrokeColor(CGColor(red: 0.72, green: 0.58, blue: 0.32, alpha: 0.58))
        ctx.setLineWidth(1.5)
        ctx.stroke(CGRect(x: 8, y: 6, width: 1904, height: 468))
    }

    // MARK: - 2. Official IS Theme Emblem Banner Card (`medalGroupRogue01 ~ 05`)

    private func drawThemeBannerPlaque(_ ctx: CGContext, visual: ArknightsRelicAsset.TopicVisual,
                                       relicCount: Int, rect: CGRect, index: Int, time: Double) {
        let cornerRadius: CGFloat = 10.0
        let cardPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

        let themeAccent = topicColor(for: visual.id)

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        // 1. Theme backdrop inside the banner plaque
        drawCGImage(ctx, visual.bgImage, in: rect)

        // 2. Rich gradient overlay so the official emblem & typography shine
        let leftWash = CGColor(red: 0.04, green: 0.04, blue: 0.06, alpha: 0.45)
        let rightWash = CGColor(red: 0.04, green: 0.04, blue: 0.06, alpha: 0.88)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [leftWash, rightWash] as CFArray,
                                 locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: rect.minX, y: rect.midY),
                                   end: CGPoint(x: rect.maxX, y: rect.midY),
                                   options: [])
        }

        // 3. Official PRTS IS Theme Logo Artwork (`medalGroupRogue01..05` left emblem)
        let logoW: CGFloat = 212.0
        let logoH: CGFloat = 196.0
        let logoRect = CGRect(x: rect.minX + 6, y: rect.midY - logoH * 0.5, width: logoW, height: logoH)
        drawCGImage(ctx, visual.logoImage, in: logoRect)

        // 4. Right side: Official Hexagonal Theme Medal + Archive Counter + Gold Ingot Badge
        let rightX = rect.minX + 216.0
        let medalSize: CGFloat = 54.0
        let medalRect = CGRect(x: rightX, y: rect.minY + 20, width: medalSize, height: medalSize)
        drawCGImage(ctx, visual.medalImage, in: medalRect)

        Draw.text(ctx, "INTEGRATED STRATEGIES",
                  x: Int(rightX), y: Int(rect.minY + 84),
                  font: .systemFont(ofSize: 9.5, weight: .bold),
                  color: themeAccent)

        Draw.text(ctx, visual.name,
                  x: Int(rightX), y: Int(rect.minY + 100),
                  font: .systemFont(ofSize: 16.5, weight: .heavy),
                  color: CGColor(red: 0.98, green: 0.96, blue: 0.90, alpha: 1.0))

        Draw.line(ctx,
                  from: CGPoint(x: rightX, y: rect.minY + 126),
                  to: CGPoint(x: rect.maxX - 14, y: rect.minY + 126),
                  color: themeAccent.copy(alpha: 0.65) ?? themeAccent,
                  width: 1.2)

        Draw.text(ctx, "珍藏秘宝收录 · \(relicCount) 件",
                  x: Int(rightX), y: Int(rect.minY + 135),
                  font: .systemFont(ofSize: 12.0, weight: .semibold),
                  color: CGColor(red: 0.92, green: 0.84, blue: 0.66, alpha: 0.96))

        // Ingot vault badge at bottom right
        let pillRect = CGRect(x: rightX, y: rect.maxY - 42, width: 136, height: 26)
        let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.setFillColor(CGColor(red: 0.10, green: 0.09, blue: 0.12, alpha: 0.92))
        ctx.addPath(pillPath)
        ctx.fillPath()
        ctx.setStrokeColor(themeAccent.copy(alpha: 0.80) ?? themeAccent)
        ctx.setLineWidth(1.1)
        ctx.addPath(pillPath)
        ctx.strokePath()

        drawCGImage(ctx, ArknightsRelicAsset.originiumIngotImage,
                    in: CGRect(x: pillRect.minX + 7, y: pillRect.minY + 3, width: 20, height: 20))
        Draw.text(ctx, "肉鸽奇珍宝库",
                  x: Int(pillRect.minX + 32), y: Int(pillRect.minY + 5),
                  font: .systemFont(ofSize: 11.5, weight: .bold),
                  color: CGColor(red: 0.96, green: 0.86, blue: 0.52, alpha: 1.0))

        ctx.restoreGState()

        // Double ornate border for the Theme Banner Card
        ctx.setStrokeColor(themeAccent.copy(alpha: 0.90) ?? themeAccent)
        ctx.setLineWidth(2.0)
        ctx.addPath(cardPath)
        ctx.strokePath()
    }

    // MARK: - 3. Single Relic Curio Case (Upgraded with Ingot Cost, Hex Theme Medal & Sacred Pedestal Halo)

    private func drawRelicPlaque(_ ctx: CGContext, relic: ArknightsRelicAsset.RelicItem,
                                 rect: CGRect, index: Int, time: Double, reducedMotion: Bool) {
        let cornerRadius: CGFloat = 10.0
        let cardPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

        // Rarity palette (SUPER_RARE = Radiant Antique Gold, RARE = Arcane Amethyst-Rose, NORMAL = Titanium Cyan-Silver)
        let accentCol: CGColor
        let glowOuterCol: CGColor
        let glowCoreCol: CGColor
        let cardTintTop: CGColor
        let rarityTag: String
        switch relic.rarity {
        case "SUPER_RARE":
            accentCol    = CGColor(red: 0.98, green: 0.79, blue: 0.30, alpha: 1.0)
            glowCoreCol  = CGColor(red: 1.00, green: 0.84, blue: 0.36, alpha: 0.44)
            glowOuterCol = CGColor(red: 0.94, green: 0.62, blue: 0.14, alpha: 0.0)
            cardTintTop  = CGColor(red: 0.22, green: 0.17, blue: 0.10, alpha: 0.88)
            rarityTag    = "SSR 稀世秘宝"
        case "RARE":
            accentCol    = CGColor(red: 0.84, green: 0.54, blue: 0.98, alpha: 1.0)
            glowCoreCol  = CGColor(red: 0.82, green: 0.46, blue: 0.98, alpha: 0.38)
            glowOuterCol = CGColor(red: 0.56, green: 0.24, blue: 0.82, alpha: 0.0)
            cardTintTop  = CGColor(red: 0.18, green: 0.12, blue: 0.23, alpha: 0.88)
            rarityTag    = "SR 珍奇藏品"
        default:
            accentCol    = CGColor(red: 0.56, green: 0.78, blue: 0.92, alpha: 1.0)
            glowCoreCol  = CGColor(red: 0.44, green: 0.72, blue: 0.90, alpha: 0.30)
            glowOuterCol = CGColor(red: 0.24, green: 0.48, blue: 0.68, alpha: 0.0)
            cardTintTop  = CGColor(red: 0.11, green: 0.15, blue: 0.20, alpha: 0.88)
            rarityTag    = "N 妙用藏品"
        }

        let topicCol = topicColor(for: relic.topicId)

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        // 1. Frosted dark-velvet & rarity-tinted glass plaque fill
        let cBot = CGColor(red: 0.065, green: 0.062, blue: 0.082, alpha: 0.92)
        if let cg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [cardTintTop, cBot] as CFArray,
                               locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(cg,
                                   start: CGPoint(x: rect.minX, y: rect.minY),
                                   end: CGPoint(x: rect.maxX, y: rect.maxY),
                                   options: [])
        }

        // Subtle top-right diagonal museum glass sheen
        let sheenPhase = reducedMotion ? 0.5 : (sin(time * 1.1 + Double(index) * 0.7) * 0.5 + 0.5)
        let sheenX = rect.minX + 40.0 + CGFloat(sheenPhase) * (rect.width - 80.0)
        Draw.line(ctx,
                  from: CGPoint(x: sheenX - 35, y: rect.minY),
                  to: CGPoint(x: sheenX + 35, y: rect.maxY),
                  color: accentCol.copy(alpha: 0.07) ?? accentCol,
                  width: 36.0)

        // 2. Left Sacred Pedestal Alcove (`width: 142, height: 194`)
        let alcoveRect = CGRect(x: rect.minX + 9, y: rect.minY + 11, width: 142, height: 194)
        let alcovePath = CGPath(roundedRect: alcoveRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        ctx.setFillColor(CGColor(red: 0.045, green: 0.042, blue: 0.058, alpha: 0.92))
        ctx.addPath(alcovePath)
        ctx.fillPath()
        ctx.setStrokeColor(accentCol.copy(alpha: 0.35) ?? accentCol)
        ctx.setLineWidth(1.0)
        ctx.addPath(alcovePath)
        ctx.strokePath()

        // Radial sacred backlight glow behind the relic icon
        let haloCenter = CGPoint(x: alcoveRect.midX, y: alcoveRect.minY + 84)
        if let radGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                    colors: [glowCoreCol, glowOuterCol] as CFArray,
                                    locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(radGrad,
                                   startCenter: haloCenter, startRadius: 4.0,
                                   endCenter: haloCenter, endRadius: 68.0,
                                   options: [])
        }

        // Rotating arcane dual-ring & diamond compass behind the relic
        ctx.saveGState()
        ctx.translateBy(x: haloCenter.x, y: haloCenter.y)
        let rotAngle = reducedMotion ? 0.0 : CGFloat(time * 0.45 + Double(index) * 0.5)
        ctx.rotate(by: rotAngle)
        ctx.setStrokeColor(accentCol.copy(alpha: 0.42) ?? accentCol)
        ctx.setLineWidth(1.1)
        ctx.strokeEllipse(in: CGRect(x: -50, y: -50, width: 100, height: 100))
        ctx.setStrokeColor(accentCol.copy(alpha: 0.24) ?? accentCol)
        ctx.stroke(CGRect(x: -36, y: -36, width: 72, height: 72))
        ctx.restoreGState()

        // Golden pedestal base arc under the floating relic
        let pedRect = CGRect(x: alcoveRect.midX - 46, y: alcoveRect.minY + 128, width: 92, height: 16)
        ctx.setFillColor(accentCol.copy(alpha: 0.18) ?? accentCol)
        ctx.fillEllipse(in: pedRect)
        ctx.setStrokeColor(accentCol.copy(alpha: 0.55) ?? accentCol)
        ctx.setLineWidth(1.1)
        ctx.strokeEllipse(in: pedRect)

        // Levitating larger 134 × 115 PRTS Relic Illustration (`172 × 148` native aspect)
        let floatY: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 2.2 + Double(index) * 0.85) * 3.2)
        let iconW: CGFloat = 134.0
        let iconH: CGFloat = 115.0
        let iconRect = CGRect(x: alcoveRect.midX - iconW * 0.5,
                              y: alcoveRect.minY + 22 + floatY,
                              width: iconW,
                              height: iconH)
        drawCGImage(ctx, relic.iconImage, in: iconRect)

        // Top-left of alcove: Official Originium Ingot Price Tag (`16 / 12 / 8 源石锭`)
        let costPill = CGRect(x: alcoveRect.minX + 6, y: alcoveRect.minY + 6, width: 54, height: 20)
        let costPath = CGPath(roundedRect: costPill, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(CGColor(red: 0.08, green: 0.07, blue: 0.10, alpha: 0.90))
        ctx.addPath(costPath)
        ctx.fillPath()
        ctx.setStrokeColor(CGColor(red: 0.95, green: 0.80, blue: 0.35, alpha: 0.70))
        ctx.setLineWidth(0.9)
        ctx.addPath(costPath)
        ctx.strokePath()
        drawCGImage(ctx, ArknightsRelicAsset.originiumIngotImage,
                    in: CGRect(x: costPill.minX + 4, y: costPill.minY + 2, width: 16, height: 16))
        Draw.text(ctx, "\(relic.ingotCost)",
                  x: Int(costPill.minX + 23), y: Int(costPill.minY + 3),
                  font: .monospacedDigitSystemFont(ofSize: 11.5, weight: .bold),
                  color: CGColor(red: 0.98, green: 0.88, blue: 0.48, alpha: 1.0))

        // Bottom of alcove: Metallic Rarity Ribbon Pill (`SSR 稀世秘宝` / `SR 珍奇藏品` / `N 妙用藏品`)
        let pillRect = CGRect(x: alcoveRect.minX + 8, y: alcoveRect.maxY - 27, width: alcoveRect.width - 16, height: 21)
        let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(CGColor(red: 0.12, green: 0.10, blue: 0.15, alpha: 0.96))
        ctx.addPath(pillPath)
        ctx.fillPath()
        ctx.setStrokeColor(accentCol.copy(alpha: 0.85) ?? accentCol)
        ctx.setLineWidth(1.1)
        ctx.addPath(pillPath)
        ctx.strokePath()
        Draw.centeredText(ctx, rarityTag,
                          cx: Int(pillRect.midX), y: Int(pillRect.minY + 3),
                          font: .systemFont(ofSize: 10.5, weight: .bold),
                          color: accentCol)

        // 3. Right Metadata Column (`x: rect.minX + 160 .. rect.maxX - 10`)
        let textX = rect.minX + 160.0
        let textW = rect.maxX - textX - 10.0

        // Top row: Official Hexagonal IS Theme Medal (`22 × 22`) + Topic Badge Pill
        if let tv = ArknightsRelicAsset.topicVisuals[relic.topicId] {
            drawCGImage(ctx, tv.medalImage,
                        in: CGRect(x: textX, y: rect.minY + 11, width: 22, height: 22))
        } else {
            ctx.setFillColor(topicCol)
            ctx.fillEllipse(in: CGRect(x: textX, y: rect.minY + 16, width: 9, height: 9))
        }
        Draw.text(ctx, relic.topicName,
                  x: Int(textX + 26), y: Int(rect.minY + 14),
                  font: .systemFont(ofSize: 11.5, weight: .bold),
                  color: topicCol)

        // Relic Title (`18 pt heavy` warm ivory-gold)
        let titleStr = truncateText(relic.name, maxWidth: textW, font: .systemFont(ofSize: 18.0, weight: .heavy))
        Draw.text(ctx, titleStr,
                  x: Int(textX), y: Int(rect.minY + 36),
                  font: .systemFont(ofSize: 18.0, weight: .heavy),
                  color: CGColor(red: 0.99, green: 0.96, blue: 0.88, alpha: 1.0))

        // Ornate diamond + brass divider line under title
        let divY = rect.minY + 63.0
        Draw.line(ctx,
                  from: CGPoint(x: textX, y: divY),
                  to: CGPoint(x: rect.maxX - 12, y: divY),
                  color: accentCol.copy(alpha: 0.55) ?? accentCol,
                  width: 1.1)

        // Tactical Effect Box (`usage` — highlighted in a subtle warm-amber tactical plate so the buff stands out at a glance!)
        let usageLines = wrapText(relic.usage, maxWidth: textW - 12.0, font: .systemFont(ofSize: 12.0, weight: .semibold), maxLines: 3)
        let usageBoxH = CGFloat(usageLines.count) * 16.5 + 8.0
        let usageBoxRect = CGRect(x: textX, y: rect.minY + 69.0, width: textW, height: usageBoxH)
        let usageBoxPath = CGPath(roundedRect: usageBoxRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(accentCol.copy(alpha: 0.11) ?? accentCol)
        ctx.addPath(usageBoxPath)
        ctx.fillPath()
        Draw.line(ctx,
                  from: CGPoint(x: usageBoxRect.minX, y: usageBoxRect.minY + 2),
                  to: CGPoint(x: usageBoxRect.minX, y: usageBoxRect.maxY - 2),
                  color: accentCol,
                  width: 2.5)

        for (idx, line) in usageLines.enumerated() {
            Draw.text(ctx, line,
                      x: Int(textX + 7.0), y: Int(usageBoxRect.minY + 4.0 + CGFloat(idx) * 16.5),
                      font: .systemFont(ofSize: 12.0, weight: .semibold),
                      color: CGColor(red: 0.98, green: 0.90, blue: 0.70, alpha: 0.98))
        }

        // Atmospheric Lore Snippet (`lore` — below tactical effect box)
        let loreStartY = usageBoxRect.maxY + 6.0
        let remainingLines = max(1, Int((rect.maxY - 10.0 - loreStartY) / 14.8))
        let loreLines = wrapText(relic.lore, maxWidth: textW, font: .systemFont(ofSize: 11.0, weight: .regular), maxLines: min(3, remainingLines))
        for (idx, line) in loreLines.enumerated() {
            Draw.text(ctx, line,
                      x: Int(textX), y: Int(loreStartY + CGFloat(idx) * 14.8),
                      font: .systemFont(ofSize: 11.0, weight: .regular),
                      color: CGColor(red: 0.72, green: 0.74, blue: 0.80, alpha: 0.90))
        }

        ctx.restoreGState()

        // Outer metallic border + corner filigrees for SSR / SR relics
        ctx.setStrokeColor(accentCol.copy(alpha: relic.rarity == "SUPER_RARE" ? 0.88 : 0.68) ?? accentCol)
        ctx.setLineWidth(relic.rarity == "SUPER_RARE" ? 1.8 : 1.4)
        ctx.addPath(cardPath)
        ctx.strokePath()
    }

    private func topicColor(for topicId: String) -> CGColor {
        switch topicId {
        case "rogue_4":
            return CGColor(red: 0.96, green: 0.42, blue: 0.38, alpha: 1.0)
        case "rogue_3":
            return CGColor(red: 0.45, green: 0.84, blue: 0.96, alpha: 1.0)
        case "rogue_2":
            return CGColor(red: 0.42, green: 0.68, blue: 0.98, alpha: 1.0)
        case "rogue_5":
            return CGColor(red: 0.96, green: 0.56, blue: 0.78, alpha: 1.0)
        default:
            return CGColor(red: 0.92, green: 0.72, blue: 0.42, alpha: 1.0)
        }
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
        var lines: [String] = []
        var currentLine = ""
        for ch in text {
            let test = currentLine + String(ch)
            let w = (test as NSString).size(withAttributes: [.font: font]).width
            if w > maxWidth && !currentLine.isEmpty {
                lines.append(currentLine)
                if lines.count >= maxLines {
                    if var last = lines.popLast() {
                        if last.count > 1 {
                            last.removeLast()
                        }
                        lines.append(last + "…")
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
