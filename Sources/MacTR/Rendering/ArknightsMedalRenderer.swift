// ArknightsMedalRenderer.swift — Full-Screen 1920 × 480 Arknights Etched Medal Showcase Board (光荣之路·蚀刻章陈列墙)
//
// No left sidebar or AI status clutter:
//   · Full-screen interlocking hexagonal Etched Medal Display Board across the entire 1920 × 480 canvas
//   · Supports:
//     - "自定义精选混排 (Custom Honeycomb Wall)": arranges your chosen PRTS etched medals (Large Core, Trimmed Iridescent, Gold & Copper)
//       across a sleek dark-obsidian Rhodes Island / Rhine Lab honeycomb display case with subtle metallic shimmer
//     - Or full-bleed Event Medal Set Banners (`孤星 LONE TRAIL`, `空想花庭`, `愚人号`, `巴别塔`) + interlocking custom medal slots on the right
//   · Configurable in SettingsView (choose board preset + toggle individual medals to display on the wall)
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class ArknightsMedalRenderer {
    enum BoardMode: String, CaseIterable, Identifiable, Sendable {
        case customHoneycomb = "精选蚀刻章无限滚动墙 (136枚蜂巢长卷)"
        case groupCarousel   = "活动蚀刻章套组展板连卷 (12套经典活动长卷)"
        case loneTrail       = "孤星套组展板 + 精选蚀刻章"
        case hortus          = "空想花庭展板 + 精选蚀刻章"
        case stultifera      = "愚人号展板 + 精选蚀刻章"
        case babel           = "巴别塔展板 + 精选蚀刻章"

        var id: String { rawValue }
    }

    private var scrollOffsetPx: Double = 0.0
    private var lastRenderTime: Double = 0.0
    private var unitScrollAccum: Double = 0.0
    private(set) var completedUnitCount: Int = 0

    static var scrollSpeedPtsPerSec: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsMedalScrollSpeed") == nil {
                return 38.0
            }
            return UserDefaults.standard.double(forKey: "arknightsMedalScrollSpeed")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsMedalScrollSpeed")
        }
    }

    static var boardMode: BoardMode {
        get {
            let raw = UserDefaults.standard.string(forKey: "arknightsMedalBoardMode") ?? BoardMode.customHoneycomb.rawValue
            return BoardMode(rawValue: raw) ?? .customHoneycomb
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "arknightsMedalBoardMode")
        }
    }

    static var enabledMedalIDs: Set<String> {
        get {
            guard let arr = UserDefaults.standard.stringArray(forKey: "arknightsEnabledMedals"),
                  !arr.isEmpty else {
                return Set(ArknightsMedalAsset.medals.map(\.id))
            }
            return Set(arr)
        }
        set {
            UserDefaults.standard.set(Array(newValue).sorted(), forKey: "arknightsEnabledMedals")
        }
    }

    private struct HoneycombSlot {
        let cx: CGFloat
        let cy: CGFloat
        let tier: ArknightsMedalAsset.MedalSizeTier
    }

    // 17 interlocking honeycomb slots spanning the entire 1920 × 480 display case (Large Core + Medium Trimmed/Gold + Small Accent)
    private let fullWallSlots: [HoneycombSlot] = [
        // Left cluster
        HoneycombSlot(cx: 132, cy: 146, tier: .medium),
        HoneycombSlot(cx: 132, cy: 334, tier: .medium),
        HoneycombSlot(cx: 298, cy: 240, tier: .large),
        HoneycombSlot(cx: 452, cy: 118, tier: .small),
        HoneycombSlot(cx: 452, cy: 362, tier: .small),
        // Left-Center cluster
        HoneycombSlot(cx: 594, cy: 240, tier: .medium),
        HoneycombSlot(cx: 758, cy: 142, tier: .large),
        HoneycombSlot(cx: 758, cy: 358, tier: .medium),
        // Centerpiece
        HoneycombSlot(cx: 960, cy: 240, tier: .large),
        // Right-Center cluster
        HoneycombSlot(cx: 1162, cy: 142, tier: .medium),
        HoneycombSlot(cx: 1162, cy: 342, tier: .large),
        HoneycombSlot(cx: 1326, cy: 240, tier: .medium),
        // Right cluster
        HoneycombSlot(cx: 1468, cy: 118, tier: .small),
        HoneycombSlot(cx: 1468, cy: 362, tier: .small),
        HoneycombSlot(cx: 1622, cy: 240, tier: .large),
        HoneycombSlot(cx: 1788, cy: 146, tier: .medium),
        HoneycombSlot(cx: 1788, cy: 334, tier: .medium)
    ]

    func draw(_ ctx: CGContext, time: Double, reducedMotion: Bool) {
        let dt: Double
        if lastRenderTime == 0 || time < lastRenderTime {
            dt = 0.0
        } else {
            dt = min(0.25, time - lastRenderTime)
        }
        lastRenderTime = time

        let mode = Self.boardMode
        let enabledSet = Self.enabledMedalIDs
        let selectedMedals = ArknightsMedalAsset.medals.filter { enabledSet.contains($0.id) }
        let activeMedals = selectedMedals.isEmpty ? ArknightsMedalAsset.medals : selectedMedals

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if speed > 0.1 {
            let delta = dt * speed
            scrollOffsetPx += delta
            unitScrollAccum += delta
            if unitScrollAccum >= 1920.0 {
                unitScrollAccum -= 1920.0
                completedUnitCount += 1
            }
        }

        if mode == .customHoneycomb {
            drawCustomHoneycombWall(ctx, medals: activeMedals, time: time, reducedMotion: reducedMotion)
        } else if mode == .groupCarousel {
            drawScrollingGroupBannerCarousel(ctx, medals: activeMedals, time: time, reducedMotion: reducedMotion)
        } else {
            drawEventBannerWithCustomCluster(ctx, mode: mode, medals: activeMedals, time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - Mode 1: Full-Screen 1920 × 480 Custom Interlocking Etched Medal Wall

    private func drawCustomHoneycombWall(_ ctx: CGContext, medals: [ArknightsMedalAsset.MedalItem],
                                         time: Double, reducedMotion: Bool) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)

        // Deep matte obsidian & brushed charcoal Arknights showcase background
        let bgTop = CGColor(red: 0.086, green: 0.088, blue: 0.096, alpha: 1.0)
        let bgBot = CGColor(red: 0.051, green: 0.052, blue: 0.058, alpha: 1.0)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [bgTop, bgBot] as CFArray,
                                 locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: 0, y: 0),
                                   end: CGPoint(x: 0, y: 480),
                                   options: [])
        } else {
            ctx.setFillColor(bgTop)
            ctx.fill(fullRect)
        }

        // Subtle planetary horizon arcs (Lone Trail style) + Rhine Lab / PRTS micro-watermark
        ctx.saveGState()
        for rIdx in 0..<5 {
            let rad = CGFloat(920 + rIdx * 68)
            let arcRect = CGRect(x: 960 - rad, y: -rad * 1.35, width: rad * 2, height: rad * 2)
            ctx.setStrokeColor(CGColor(red: 0.16, green: 0.15, blue: 0.14, alpha: CGFloat(0.28 - Double(rIdx) * 0.04)))
            ctx.setLineWidth(14.0)
            ctx.strokeEllipse(in: arcRect)
        }
        ctx.restoreGState()

        // Left copper accent bar & outer dark gunmetal showcase border
        ctx.setFillColor(CGColor(red: 0.855, green: 0.486, blue: 0.165, alpha: 1.0))
        ctx.fill(CGRect(x: 12, y: 14, width: 5, height: 452))
        ctx.setStrokeColor(CGColor(red: 0.28, green: 0.29, blue: 0.31, alpha: 0.9))
        ctx.setLineWidth(1.5)
        ctx.stroke(CGRect(x: 12, y: 14, width: 1896, height: 452))

        // Subtle top-left & bottom-left Arknights micro-typography watermark
        Draw.text(ctx, "PATH TO GLORY  //  PRTS CUSTOM MEDAL ARCHIVE",
                  x: 32, y: 24,
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .semibold),
                  color: CGColor(red: 0.52, green: 0.53, blue: 0.56, alpha: 0.85))
        // 4-color Rhine Lab micro-bar
        let barColors: [CGColor] = [
            CGColor(red: 0.72, green: 0.24, blue: 0.18, alpha: 0.85),
            CGColor(red: 0.88, green: 0.68, blue: 0.18, alpha: 0.85),
            CGColor(red: 0.28, green: 0.58, blue: 0.45, alpha: 0.85),
            CGColor(red: 0.24, green: 0.52, blue: 0.68, alpha: 0.85)
        ]
        for (bIdx, bCol) in barColors.enumerated() {
            ctx.setFillColor(bCol)
            ctx.fill(CGRect(x: 32 + bIdx * 42, y: 42, width: 40, height: 3))
        }

        // Partition user's enabled medals by tier (falling back gracefully so every slot is filled with a gorgeous medal)
        let largePool = medals.filter { $0.tier == .large }
        let medPool   = medals.filter { $0.tier == .medium }
        let smallPool = medals.filter { $0.tier == .small }

        // Infinite horizontal honeycomb conveyor: tile the 17-slot honeycomb pattern every `tileWidth = 1836` px,
        // advancing medal indices per virtual tile so all 136 medals rotate across the wall seamlessly!
        let tileWidth: CGFloat = 1836.0
        let baseTileIdx = max(0, Int(floor(scrollOffsetPx / Double(tileWidth))))
        let wrappedShift = CGFloat(scrollOffsetPx - Double(baseTileIdx) * Double(tileWidth))

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 17, y: 16, width: 1886, height: 448))

        for tilePass in 0...1 {
            let virtualTile = baseTileIdx + tilePass
            let baseShiftX = CGFloat(tilePass) * tileWidth - wrappedShift

            // 1. Draw subtle connecting honeycomb lattice lines between neighboring slots in this tile
            for i in 0..<fullWallSlots.count {
                for j in (i + 1)..<fullWallSlots.count {
                    let a = fullWallSlots[i]
                    let b = fullWallSlots[j]
                    let dist = hypot(a.cx - b.cx, a.cy - b.cy)
                    if dist < 235 {
                        let ax = a.cx + baseShiftX
                        let bx = b.cx + baseShiftX
                        if max(ax, bx) < -60 || min(ax, bx) > 1980 {
                            continue
                        }
                        Draw.line(ctx,
                                  from: CGPoint(x: ax, y: a.cy),
                                  to: CGPoint(x: bx, y: b.cy),
                                  color: CGColor(red: 0.22, green: 0.21, blue: 0.20, alpha: 0.42),
                                  width: 1.5)
                    }
                }
            }

            // 2. Draw each interlocking recessed hexagon socket + real PRTS Etched Medal
            // Each tile has 5 large slots, 8 medium slots, and 4 small slots: advance by virtualTile so all 136 medals cycle!
            var lIdx = virtualTile * 5
            var mIdx = virtualTile * 8
            var sIdx = virtualTile * 4
            for (slotIdx, slot) in fullWallSlots.enumerated() {
                let globalSlotIdx = virtualTile * fullWallSlots.count + slotIdx
                let chosenMedal: ArknightsMedalAsset.MedalItem
                switch slot.tier {
                case .large:
                    if !largePool.isEmpty {
                        chosenMedal = largePool[lIdx % largePool.count]
                        lIdx += 1
                    } else {
                        chosenMedal = medals[globalSlotIdx % medals.count]
                    }
                case .medium:
                    if !medPool.isEmpty {
                        chosenMedal = medPool[mIdx % medPool.count]
                        mIdx += 1
                    } else {
                        chosenMedal = medals[globalSlotIdx % medals.count]
                    }
                case .small:
                    if !smallPool.isEmpty {
                        chosenMedal = smallPool[sIdx % smallPool.count]
                        sIdx += 1
                    } else if !medPool.isEmpty {
                        chosenMedal = medPool[mIdx % medPool.count]
                        mIdx += 1
                    } else {
                        chosenMedal = medals[globalSlotIdx % medals.count]
                    }
                }

                let drawCX = slot.cx + baseShiftX
                if drawCX < -130 || drawCX > 2050 {
                    continue
                }
                drawMedalInSocket(ctx, medal: chosenMedal, slotTier: slot.tier,
                                  cx: drawCX, cy: slot.cy, index: globalSlotIdx,
                                  time: time, reducedMotion: reducedMotion)
            }
        }
        ctx.restoreGState()
    }

    // MARK: - Mode 1B: Infinite Scrolling Carousel of Official Event Medal Set Banners (孤星 / 空想花庭 / 愚人号 / 巴别塔)

    private func drawScrollingGroupBannerCarousel(_ ctx: CGContext, medals: [ArknightsMedalAsset.MedalItem],
                                                  time: Double, reducedMotion: Bool) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        ctx.setFillColor(CGColor(red: 0.065, green: 0.067, blue: 0.072, alpha: 1.0))
        ctx.fill(fullRect)

        let banners = ArknightsMedalAsset.groupBanners
        guard !banners.isEmpty else {
            return
        }
        let bannerW: CGFloat = 1280.0
        let bannerH: CGFloat = 440.0
        let gapX: CGFloat = 28.0
        let pitch = Double(bannerW + gapX)
        let totalCycle = pitch * Double(banners.count)
        let wrapped = scrollOffsetPx.truncatingRemainder(dividingBy: totalCycle)
        let firstIdx = Int(floor(wrapped / pitch))
        let subOffset = wrapped - Double(firstIdx) * pitch

        for slot in 0..<3 {
            let bIdx = (firstIdx + slot) % banners.count
            let drawX = CGFloat(20.0 + Double(slot) * pitch - subOffset)
            if drawX > 1930 || drawX + bannerW < -20 {
                continue
            }
            let bRect = CGRect(x: drawX, y: 20, width: bannerW, height: bannerH)
            drawCGImage(ctx, banners[bIdx].image, in: bRect)
            ctx.setStrokeColor(CGColor(red: 0.34, green: 0.35, blue: 0.38, alpha: 0.95))
            ctx.setLineWidth(2.0)
            ctx.stroke(bRect)
        }
    }

    // MARK: - Mode 2: Official Event Medal Set Banner + Right Custom Medal Cluster

    private func drawEventBannerWithCustomCluster(_ ctx: CGContext, mode: BoardMode,
                                                  medals: [ArknightsMedalAsset.MedalItem],
                                                  time: Double, reducedMotion: Bool) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        ctx.setFillColor(CGColor(red: 0.065, green: 0.067, blue: 0.072, alpha: 1.0))
        ctx.fill(fullRect)

        let targetID: String
        switch mode {
        case .loneTrail:       targetID = "25side"
        case .hortus:          targetID = "26side"
        case .stultifera:      targetID = "17side"
        case .babel:           targetID = "33side"
        case .customHoneycomb, .groupCarousel: targetID = "25side"
        }

        if let banner = ArknightsMedalAsset.groupBanners.first(where: { $0.id == targetID }) ?? ArknightsMedalAsset.groupBanners.first {
            // Draw the official 1280 × 440 event medal set board on the left/center (`x: 20..1312, y: 18..462`)
            let bannerRect = CGRect(x: 20, y: 18, width: 1292, height: 444)
            drawCGImage(ctx, banner.image, in: bannerRect)
            ctx.setStrokeColor(CGColor(red: 0.34, green: 0.35, blue: 0.38, alpha: 0.95))
            ctx.setLineWidth(2.0)
            ctx.stroke(bannerRect)
        }

        // Right Showcase Extension (`x: 1328..1900, y: 18..462`): Display 5 user-selected Trimmed / Core Medals in interlocking sockets!
        let extRect = CGRect(x: 1328, y: 18, width: 572, height: 444)
        ctx.setFillColor(CGColor(red: 0.095, green: 0.098, blue: 0.106, alpha: 1.0))
        ctx.fill(extRect)
        ctx.setStrokeColor(CGColor(red: 0.34, green: 0.35, blue: 0.38, alpha: 0.95))
        ctx.setLineWidth(2.0)
        ctx.stroke(extRect)

        Draw.text(ctx, "SELECTED TRIM & CORE MEDALS // 精选徽章",
                  x: Int(extRect.minX + 20), y: Int(extRect.minY + 14),
                  font: .monospacedSystemFont(ofSize: 11.5, weight: .bold),
                  color: CGColor(red: 0.855, green: 0.520, blue: 0.220, alpha: 0.92))

        let rightCluster: [(CGFloat, CGFloat, ArknightsMedalAsset.MedalSizeTier)] = [
            (1465, 156, .medium),
            (1465, 344, .medium),
            (1635, 250, .large),
            (1795, 156, .medium),
            (1795, 344, .medium)
        ]

        for (idx, (cx, cy, tier)) in rightCluster.enumerated() {
            let medal = medals[idx % medals.count]
            drawMedalInSocket(ctx, medal: medal, slotTier: tier,
                              cx: cx, cy: cy, index: idx,
                              time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - Single Recessed Hex Socket + Real PRTS Etched Medal + Specular Shimmer

    private func drawMedalInSocket(_ ctx: CGContext, medal: ArknightsMedalAsset.MedalItem,
                                   slotTier: ArknightsMedalAsset.MedalSizeTier,
                                   cx: CGFloat, cy: CGFloat, index: Int,
                                   time: Double, reducedMotion: Bool) {
        let drawW: CGFloat
        let drawH: CGFloat
        let socketRadius: CGFloat

        switch slotTier {
        case .large:
            drawW = 196.0
            drawH = 222.0
            socketRadius = 110.0
        case .medium:
            drawW = 148.0
            drawH = 166.0
            socketRadius = 83.0
        case .small:
            drawW = 104.0
            drawH = 116.0
            socketRadius = 58.0
        }

        // 1. Matte Charcoal Recessed Hexagon Socket backing
        let hexSocket = hexagonPath(cx: cx, cy: cy, radius: socketRadius)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 4), blur: 10,
                      color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.75))
        ctx.setFillColor(CGColor(red: 0.045, green: 0.047, blue: 0.052, alpha: 1.0))
        ctx.addPath(hexSocket)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.setStrokeColor(medal.isTrimmed
            ? CGColor(red: 0.78, green: 0.84, blue: 0.92, alpha: 0.48)
            : CGColor(red: 0.82, green: 0.48, blue: 0.18, alpha: 0.36))
        ctx.setLineWidth(1.6)
        ctx.addPath(hexSocket)
        ctx.strokePath()

        // 2. Gentle breathing float & real PRTS Medal PNG
        let floatY: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 1.5 + Double(index) * 0.85) * 2.2)
        let medalRect = CGRect(x: cx - drawW * 0.5, y: cy - drawH * 0.5 + floatY, width: drawW, height: drawH)
        drawCGImage(ctx, medal.image, in: medalRect)

        // 3. Periodic subtle metallic specular glint sweeping across the medal surface
        if !reducedMotion {
            let cycle = (time * 0.45 + Double(index) * 0.37).truncatingRemainder(dividingBy: 4.5)
            if cycle < 1.0 {
                let u = CGFloat(cycle)
                let shimmerCenter = CGPoint(x: cx - socketRadius * 0.6 + u * socketRadius * 1.2,
                                            y: cy - socketRadius * 0.6 + u * socketRadius * 1.2)
                let alpha = CGFloat(sin(Double(u) * .pi) * (medal.isTrimmed ? 0.32 : 0.20))
                ctx.saveGState()
                ctx.addPath(hexagonPath(cx: cx, cy: cy + floatY, radius: socketRadius * 0.88))
                ctx.clip()
                Draw.line(ctx,
                          from: CGPoint(x: shimmerCenter.x - 55, y: shimmerCenter.y + 55),
                          to: CGPoint(x: shimmerCenter.x + 55, y: shimmerCenter.y - 55),
                          color: CGColor(red: 1.0, green: 0.96, blue: 0.86, alpha: alpha),
                          width: 18.0)
                ctx.restoreGState()
            }
        }
    }

    private func hexagonPath(cx: CGFloat, cy: CGFloat, radius: CGFloat) -> CGPath {
        let p = CGMutablePath()
        for i in 0..<6 {
            let angle = Double(i) * .pi / 3.0
            let pt = CGPoint(x: cx + CGFloat(sin(angle)) * radius,
                             y: cy - CGFloat(cos(angle)) * radius)
            if i == 0 {
                p.move(to: pt)
            } else {
                p.addLine(to: pt)
            }
        }
        p.closeSubpath()
        return p
    }

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }
}
