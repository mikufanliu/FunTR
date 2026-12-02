// ArknightsMaterialRenderer.swift — 1920 × 480 Arknights Rhodes Island Engineering Workshop Synthesis Blueprint & Terra Elite Material Curio Cabinet
//
// Features two authentic Arknights visual modes:
//   · Mode 1 (.synthesisBlueprint): 3-Stage Workshop Synthesis Blueprint (`左阶: T3/T2基础原材料矩阵 ═══▶ 中阶: T4精炼半成品反应釜与流光导管 ═══▶ 右阶: T5/T4终极成品悬浮特写展舱`)
//     with a smooth Dwell-and-Glide showcase transition (pauses 78% of each cycle ~5.0s for full inspection, then glides smoothly to the next formula).
//   · Mode 2 (.curioGrid): Two-Row Scrolling Terra Elite Material Curio Shelf (`colW = 368, cardH = 216`) with Tier-colored metallic frames,
//     levitating 124 × 124 high-res icons, tactical usage, Terra material science lore, and a Mini Visual Formula Strip at the bottom right!
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class ArknightsMaterialRenderer {
    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case synthesisBlueprint = "罗德岛加工站 · 3阶全链路合成蓝图 (左原料 ➔ 中精炼 ➔ 右成品特写)"
        case curioGrid          = "泰拉高阶材料陈列柜 (双排蓝/紫/金全图鉴 + 迷你合成公式条)"

        var id: String { rawValue }
    }

    enum TierFilter: String, CaseIterable, Identifiable, Sendable {
        case all   = "全部高阶材料与合成链 (48种)"
        case tier5 = "T5 终极合成金材料 (6种)"
        case tier4 = "T4 高阶精炼紫材料 (21种)"
        case tier3 = "T3 核心掉落蓝材料 (21种)"

        var id: String { rawValue }
    }

    private struct AggregatedIngredient {
        let node: ArknightsMaterialAsset.MaterialNode
        let totalCount: Int
    }

    private var cycleCursor: Double = 0.0
    private var scrollOffsetPx: Double = 0.0
    private var lastRenderTime: Double = 0.0
    private(set) var completedUnitCount: Int = 0

    static var layoutMode: LayoutMode {
        get {
            let raw = UserDefaults.standard.string(forKey: "arknightsMaterialLayoutMode") ?? LayoutMode.synthesisBlueprint.rawValue
            return LayoutMode(rawValue: raw) ?? .synthesisBlueprint
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "arknightsMaterialLayoutMode")
        }
    }

    static var tierFilter: TierFilter {
        get {
            let raw = UserDefaults.standard.string(forKey: "arknightsMaterialTierFilter") ?? TierFilter.all.rawValue
            return TierFilter(rawValue: raw) ?? .all
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "arknightsMaterialTierFilter")
        }
    }

    static var scrollSpeedPtsPerSec: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsMaterialScrollSpeed") == nil {
                return 32.0
            }
            return UserDefaults.standard.double(forKey: "arknightsMaterialScrollSpeed")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsMaterialScrollSpeed")
        }
    }

    static var enabledMaterialIDs: Set<String> {
        get {
            guard let arr = UserDefaults.standard.stringArray(forKey: "arknightsEnabledMaterials"),
                  !arr.isEmpty else {
                return Set(ArknightsMaterialAsset.materials.map(\.id))
            }
            return Set(arr)
        }
        set {
            UserDefaults.standard.set(Array(newValue).sorted(), forKey: "arknightsEnabledMaterials")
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

        let enabledSet = Self.enabledMaterialIDs
        let filter = Self.tierFilter
        let baseMaterials = ArknightsMaterialAsset.materials.filter { item in
            guard enabledSet.contains(item.id) else {
                return false
            }
            switch filter {
            case .all:
                return true
            case .tier5:
                return item.tier == 5
            case .tier4:
                return item.tier == 4
            case .tier3:
                return item.tier == 3
            }
        }
        let activeMaterials = baseMaterials.isEmpty ? ArknightsMaterialAsset.materials : baseMaterials

        if Self.layoutMode == .synthesisBlueprint {
            drawSynthesisBlueprintMode(ctx, materials: activeMaterials, dt: dt, time: time, reducedMotion: reducedMotion)
        } else {
            drawCurioGridMode(ctx, materials: activeMaterials, dt: dt, time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - Mode 1: 1920 × 480 Rhodes Island 3-Stage Workshop Synthesis Blueprint

    private func drawSynthesisBlueprintMode(_ ctx: CGContext, materials: [ArknightsMaterialAsset.MaterialNode],
                                            dt: Double, time: Double, reducedMotion: Bool) {
        let craftable = materials.filter { !$0.directIngredients.isEmpty }
        let showcaseItems = craftable.isEmpty ? materials : craftable
        guard !showcaseItems.isEmpty else {
            return
        }

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        let prevIdx = Int(floor(cycleCursor))
        if showcaseItems.count > 1 && speed > 0.1 {
            let cyclesPerSec = speed / 205.0
            let nextCursor = cycleCursor + dt * cyclesPerSec
            if Int(floor(nextCursor)) != prevIdx {
                completedUnitCount += 1
            }
            cycleCursor = nextCursor.truncatingRemainder(dividingBy: Double(showcaseItems.count))
        }

        let baseIdx = Int(floor(cycleCursor)) % showcaseItems.count
        let nextIdx = (baseIdx + 1) % showcaseItems.count
        let rawPhase = cycleCursor - floor(cycleCursor)

        let dwellRatio: Double = 0.78
        let easedFrac: Double
        if rawPhase < dwellRatio || showcaseItems.count <= 1 {
            easedFrac = 0.0
        } else {
            let t = (rawPhase - dwellRatio) / (1.0 - dwellRatio)
            easedFrac = t * t * (3.0 - 2.0 * t)
        }

        drawWorkshopBackdrop(ctx, activeIndex: baseIdx, transitionFrac: easedFrac, time: time, isBlueprint: true)

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 8, y: 6, width: 1904, height: 468))

        let slideDistance: CGFloat = 1920.0
        let currentOffsetX = -CGFloat(easedFrac) * slideDistance
        drawSingleBlueprintBoard(ctx,
                                 product: showcaseItems[baseIdx],
                                 boardIndex: baseIdx,
                                 totalCount: showcaseItems.count,
                                 offsetX: currentOffsetX,
                                 alpha: CGFloat(1.0 - easedFrac * 0.35),
                                 time: time,
                                 reducedMotion: reducedMotion)

        if easedFrac > 0.005 && nextIdx != baseIdx {
            let nextOffsetX = (1.0 - CGFloat(easedFrac)) * slideDistance
            drawSingleBlueprintBoard(ctx,
                                     product: showcaseItems[nextIdx],
                                     boardIndex: nextIdx,
                                     totalCount: showcaseItems.count,
                                     offsetX: nextOffsetX,
                                     alpha: CGFloat(0.35 + easedFrac * 0.65),
                                     time: time,
                                     reducedMotion: reducedMotion)
        }

        ctx.restoreGState()
    }

    // MARK: - Rhodes Island Engineering Workshop Backdrop & Tactical Blueprint Grid

    private func drawWorkshopBackdrop(_ ctx: CGContext, activeIndex: Int, transitionFrac: Double, time: Double, isBlueprint: Bool) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        let preferredThemeIds = ["rhine", "rhodes_night", "laterano", "kazimierz", "sarkaz", "yan"]
        let allThemes = ArknightsSkinAsset.uiThemes
        var workshopThemes: [ArknightsSkinAsset.UIThemeBackdrop] = []
        for tid in preferredThemeIds {
            if let found = allThemes.first(where: { $0.id == tid }) {
                workshopThemes.append(found)
            }
        }
        if workshopThemes.isEmpty {
            workshopThemes = allThemes
        }

        if !workshopThemes.isEmpty {
            let idxA = activeIndex % workshopThemes.count
            let idxB = (activeIndex + 1) % workshopThemes.count
            drawCGImage(ctx, workshopThemes[idxA].image, in: fullRect)
            if transitionFrac > 0.01 && idxA != idxB {
                ctx.saveGState()
                ctx.setAlpha(CGFloat(transitionFrac))
                drawCGImage(ctx, workshopThemes[idxB].image, in: fullRect)
                ctx.restoreGState()
            }
        } else {
            ctx.setFillColor(CGColor(red: 0.04, green: 0.06, blue: 0.08, alpha: 1.0))
            ctx.fill(fullRect)
        }

        // Dark-cyan & obsidian Rhodes Island Workshop atmospheric tint
        let topWash = CGColor(red: 0.03, green: 0.05, blue: 0.08, alpha: isBlueprint ? 0.78 : 0.42)
        let midWash = CGColor(red: 0.02, green: 0.04, blue: 0.06, alpha: isBlueprint ? 0.66 : 0.24)
        let botWash = CGColor(red: 0.03, green: 0.05, blue: 0.08, alpha: isBlueprint ? 0.82 : 0.46)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [topWash, midWash, botWash] as CFArray,
                                 locations: [0.0, 0.5, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: 0, y: 0),
                                   end: CGPoint(x: 0, y: 480),
                                   options: [])
        }

        // Engineering blueprint technical grid lines
        let gridStroke = CGColor(red: 0.22, green: 0.68, blue: 0.84, alpha: isBlueprint ? 0.085 : 0.045)
        ctx.setStrokeColor(gridStroke)
        ctx.setLineWidth(1.0)
        var gx: CGFloat = 48.0
        while gx < 1920.0 {
            ctx.move(to: CGPoint(x: gx, y: 0))
            ctx.addLine(to: CGPoint(x: gx, y: 480))
            gx += 48.0
        }
        var gy: CGFloat = 48.0
        while gy < 480.0 {
            ctx.move(to: CGPoint(x: 0, y: gy))
            ctx.addLine(to: CGPoint(x: 1920, y: gy))
            gy += 48.0
        }
        ctx.strokePath()

        if isBlueprint {
            // Top & bottom Rhodes Island Workshop telemetry rails
            Draw.line(ctx,
                      from: CGPoint(x: 20, y: 34),
                      to: CGPoint(x: 1900, y: 34),
                      color: CGColor(red: 0.26, green: 0.76, blue: 0.92, alpha: 0.34),
                      width: 1.2)
            Draw.text(ctx, "RHODES ISLAND // ENGINEERING WORKSHOP · SYNTHESIS PROTOCOL",
                      x: 28, y: 12,
                      font: .monospacedSystemFont(ofSize: 10.5, weight: .bold),
                      color: CGColor(red: 0.42, green: 0.84, blue: 0.96, alpha: 0.86))
            Draw.text(ctx, "STAGE 01: RAW EXTRACTION  ═══▶  STAGE 02: INTERMEDIATE REFINING  ═══▶  STAGE 03: MASTER SYNTHESIS",
                      x: 640, y: 12,
                      font: .monospacedSystemFont(ofSize: 10.5, weight: .semibold),
                      color: CGColor(red: 0.96, green: 0.78, blue: 0.36, alpha: 0.88))
        }

        // Outer metallic frame
        ctx.setStrokeColor(CGColor(red: 0.78, green: 0.64, blue: 0.34, alpha: 0.56))
        ctx.setLineWidth(1.5)
        ctx.stroke(CGRect(x: 8, y: 6, width: 1904, height: 468))
    }

    // MARK: - Single 3-Stage Synthesis Blueprint Board (`Left x: 36..620`, `Middle x: 670..1150`, `Right x: 1200..1884`)

    private func drawSingleBlueprintBoard(_ ctx: CGContext, product: ArknightsMaterialAsset.MaterialNode,
                                          boardIndex: Int, totalCount: Int,
                                          offsetX: CGFloat, alpha: CGFloat,
                                          time: Double, reducedMotion: Bool) {
        ctx.saveGState()
        ctx.translateBy(x: offsetX, y: 0)
        ctx.setAlpha(alpha)

        let palette = tierPalette(for: product.tier, category: product.category)

        // Top-right serial indicator on the header rail
        let serialStr = String(format: "FORMULA #%02d / %02d  ·  ID-%@", boardIndex + 1, totalCount, product.id)
        let serialFont = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .bold)
        let serialW = (serialStr as NSString).size(withAttributes: [.font: serialFont]).width
        Draw.text(ctx, serialStr,
                  x: Int(1892.0 - serialW), y: 12,
                  font: serialFont,
                  color: palette.accent)

        // Resolve Stage 1 (Left Raw Ingredients) and Stage 2 (Middle Intermediates / Reactor)
        let directNodes: [AggregatedIngredient] = product.directIngredients.compactMap { ref in
            guard let node = ArknightsMaterialAsset.node(for: ref.itemId) else {
                return nil
            }
            return AggregatedIngredient(node: node, totalCount: ref.count)
        }

        // Check if any direct ingredients themselves have sub-ingredients (e.g. T5 Golden Material -> T4 Intermediates -> T3 Raw Materials, or T4 -> T3 -> T2)
        var expandedStage1: [AggregatedIngredient] = []
        var Stage1IndexById: [String: Int] = [:]
        var hasSubTree = false
        for dItem in directNodes {
            if !dItem.node.directIngredients.isEmpty && product.tier >= 5 && product.category != "T5 精二双芯片" {
                hasSubTree = true
                for subRef in dItem.node.directIngredients {
                    if let subNode = ArknightsMaterialAsset.node(for: subRef.itemId) {
                        let multCount = subRef.count * dItem.totalCount
                        if let existingIdx = Stage1IndexById[subNode.id] {
                            let old = expandedStage1[existingIdx]
                            expandedStage1[existingIdx] = AggregatedIngredient(node: old.node, totalCount: old.totalCount + multCount)
                        } else {
                            Stage1IndexById[subNode.id] = expandedStage1.count
                            expandedStage1.append(AggregatedIngredient(node: subNode, totalCount: multCount))
                        }
                    }
                }
            }
        }

        let leftZoneRect = CGRect(x: 36, y: 44, width: 584, height: 418)
        let midZoneRect  = CGRect(x: 670, y: 44, width: 480, height: 418)
        let rightZoneRect = CGRect(x: 1200, y: 44, width: 684, height: 418)

        if hasSubTree && !expandedStage1.isEmpty {
            // Full 3-Stage T5 Elite Synthesis Tree:
            // Left: Aggregated T3 Blue Raw Materials (2-column matrix)
            // Middle: Direct T4 Purple Intermediates (2-3 stacked sub-assembly cards)
            // Right: T5 Master Product Showcase Chamber
            let leftConnectionY = drawLeftRawIngredientsZone(ctx,
                                                             rect: leftZoneRect,
                                                             title: "STAGE 01 // 核心蓝材原矿矩阵 (T3 RAW INPUTS)",
                                                             subtitle: "底层作战掉落与基础合成配额汇总",
                                                             ingredients: expandedStage1,
                                                             twoColumnMatrix: true,
                                                             time: time,
                                                             reducedMotion: reducedMotion)

            let midConnectionY = drawMiddleIntermediatesZone(ctx,
                                                             rect: midZoneRect,
                                                             title: "STAGE 02 // 高阶紫材半成品精炼 (T4 SUB-ASSEMBLIES)",
                                                             subtitle: "罗德岛加工站中阶合成模块",
                                                             intermediates: directNodes,
                                                             time: time,
                                                             reducedMotion: reducedMotion)

            drawFlowingConduits(ctx,
                                fromX: leftZoneRect.maxX,
                                fromYs: leftConnectionY,
                                toX: midZoneRect.minX,
                                toYs: midConnectionY,
                                color: CGColor(red: 0.34, green: 0.82, blue: 0.98, alpha: 1.0),
                                time: time,
                                reducedMotion: reducedMotion)

            drawFlowingConduits(ctx,
                                fromX: midZoneRect.maxX,
                                fromYs: midConnectionY,
                                toX: rightZoneRect.minX,
                                toYs: [rightZoneRect.midY],
                                color: palette.accent,
                                time: time + 0.45,
                                reducedMotion: reducedMotion)
        } else {
            // T5 Dualchips, T4 Purple Materials, or Craftable T3 Materials:
            // Left: Direct T3 / T2 / Chip-Pack Ingredients in large detailed cards
            // Middle: Rhodes Island Catalytic Synthesis Reactor & Sub-Formula Breakdown
            // Right: Master Product Showcase Chamber
            let leftHeader = product.tier == 5
                ? "STAGE 01 // 职业芯片组与助剂配给 (DIRECT INPUTS)"
                : "STAGE 01 // 直接合成原料配给 (T3 / T2 DIRECT INPUTS)"
            let leftSub = product.tier == 5
                ? "制造站双芯片催化协议输入组件"
                : "罗德岛加工站直属原料投入清单"

            let leftConnectionY = drawLeftRawIngredientsZone(ctx,
                                                             rect: leftZoneRect,
                                                             title: leftHeader,
                                                             subtitle: leftSub,
                                                             ingredients: directNodes,
                                                             twoColumnMatrix: directNodes.count > 3,
                                                             time: time,
                                                             reducedMotion: reducedMotion)

            let midConnectionY = drawMiddleCatalyticReactorZone(ctx,
                                                                rect: midZoneRect,
                                                                product: product,
                                                                directIngredients: directNodes,
                                                                palette: palette,
                                                                time: time,
                                                                reducedMotion: reducedMotion)

            drawFlowingConduits(ctx,
                                fromX: leftZoneRect.maxX,
                                fromYs: leftConnectionY,
                                toX: midZoneRect.minX,
                                toYs: midConnectionY,
                                color: CGColor(red: 0.34, green: 0.82, blue: 0.98, alpha: 1.0),
                                time: time,
                                reducedMotion: reducedMotion)

            drawFlowingConduits(ctx,
                                fromX: midZoneRect.maxX,
                                fromYs: [midZoneRect.midY],
                                toX: rightZoneRect.minX,
                                toYs: [rightZoneRect.midY],
                                color: palette.accent,
                                time: time + 0.45,
                                reducedMotion: reducedMotion)
        }

        // Stage 3 Right Zone: Master Product Showcase Chamber (`x: 1200 .. 1884`)
        drawRightMasterProductChamber(ctx,
                                      rect: rightZoneRect,
                                      product: product,
                                      palette: palette,
                                      time: time,
                                      reducedMotion: reducedMotion)

        ctx.restoreGState()
    }

    // MARK: - Stage 1 Left Zone (`x: 36 .. 620`): Raw T3 / T2 Ingredients Matrix

    private func drawLeftRawIngredientsZone(_ ctx: CGContext, rect: CGRect,
                                            title: String, subtitle: String,
                                            ingredients: [AggregatedIngredient],
                                            twoColumnMatrix: Bool,
                                            time: Double, reducedMotion: Bool) -> [CGFloat] {
        drawZoneFrame(ctx, rect: rect,
                      accentColor: CGColor(red: 0.32, green: 0.78, blue: 0.96, alpha: 1.0),
                      title: title,
                      subtitle: subtitle)

        let contentTop = rect.minY + 56.0
        let contentH = rect.height - 68.0
        var connectionYs: [CGFloat] = []

        guard !ingredients.isEmpty else {
            Draw.centeredText(ctx, "作战行动直接掉落采集材料 · 无需前置合成",
                              cx: Int(rect.midX), y: Int(rect.midY - 8),
                              font: .systemFont(ofSize: 13.5, weight: .semibold),
                              color: CGColor(red: 0.65, green: 0.78, blue: 0.88, alpha: 0.90))
            return [rect.midY]
        }

        if twoColumnMatrix {
            let capped = Array(ingredients.prefix(8))
            let rows = max(1, (capped.count + 1) / 2)
            let gapX: CGFloat = 12.0
            let gapY: CGFloat = 10.0
            let cardW = (rect.width - 28.0 - gapX) * 0.5
            let rawCardH = (contentH - CGFloat(rows - 1) * gapY) / CGFloat(rows)
            let cardH = min(84.0, max(64.0, rawCardH))
            let totalGridH = CGFloat(rows) * cardH + CGFloat(rows - 1) * gapY
            let startY = contentTop + (contentH - totalGridH) * 0.5

            for (idx, item) in capped.enumerated() {
                let r = idx / 2
                let c = idx % 2
                let cx = rect.minX + 14.0 + CGFloat(c) * (cardW + gapX)
                let cy = startY + CGFloat(r) * (cardH + gapY)
                let cardRect = CGRect(x: cx, y: cy, width: cardW, height: cardH)
                drawIngredientModuleCard(ctx, item: item, rect: cardRect, compact: true, index: idx, time: time, reducedMotion: reducedMotion)
                if c == 1 || idx == capped.count - 1 {
                    connectionYs.append(cardRect.midY)
                }
            }
        } else {
            let capped = Array(ingredients.prefix(3))
            let rows = capped.count
            let gapY: CGFloat = 12.0
            let cardW = rect.width - 28.0
            let rawCardH = (contentH - CGFloat(rows - 1) * gapY) / CGFloat(rows)
            let cardH = min(104.0, max(78.0, rawCardH))
            let totalGridH = CGFloat(rows) * cardH + CGFloat(rows - 1) * gapY
            let startY = contentTop + (contentH - totalGridH) * 0.5

            for (idx, item) in capped.enumerated() {
                let cy = startY + CGFloat(idx) * (cardH + gapY)
                let cardRect = CGRect(x: rect.minX + 14.0, y: cy, width: cardW, height: cardH)
                drawIngredientModuleCard(ctx, item: item, rect: cardRect, compact: false, index: idx, time: time, reducedMotion: reducedMotion)
                connectionYs.append(cardRect.midY)
            }
        }

        return connectionYs.isEmpty ? [rect.midY] : connectionYs
    }

    // MARK: - Stage 2 Middle Zone (`x: 670 .. 1150`): T4 Intermediate Sub-Assemblies

    private func drawMiddleIntermediatesZone(_ ctx: CGContext, rect: CGRect,
                                             title: String, subtitle: String,
                                             intermediates: [AggregatedIngredient],
                                             time: Double, reducedMotion: Bool) -> [CGFloat] {
        drawZoneFrame(ctx, rect: rect,
                      accentColor: CGColor(red: 0.84, green: 0.54, blue: 0.98, alpha: 1.0),
                      title: title,
                      subtitle: subtitle)

        let contentTop = rect.minY + 56.0
        let contentH = rect.height - 68.0
        let capped = Array(intermediates.prefix(3))
        let rows = max(1, capped.count)
        let gapY: CGFloat = 12.0
        let cardW = rect.width - 28.0
        let rawCardH = (contentH - CGFloat(rows - 1) * gapY) / CGFloat(rows)
        let cardH = min(106.0, max(82.0, rawCardH))
        let totalH = CGFloat(rows) * cardH + CGFloat(rows - 1) * gapY
        let startY = contentTop + (contentH - totalH) * 0.5

        var midYs: [CGFloat] = []
        for (idx, item) in capped.enumerated() {
            let cy = startY + CGFloat(idx) * (cardH + gapY)
            let cardRect = CGRect(x: rect.minX + 14.0, y: cy, width: cardW, height: cardH)
            drawIntermediateT4Card(ctx, item: item, rect: cardRect, index: idx, time: time, reducedMotion: reducedMotion)
            midYs.append(cardRect.midY)
        }
        return midYs.isEmpty ? [rect.midY] : midYs
    }

    // MARK: - Stage 2 Middle Zone Variant for T4 / Dualchip Products: Catalytic Synthesis Reactor

    private func drawMiddleCatalyticReactorZone(_ ctx: CGContext, rect: CGRect,
                                                product: ArknightsMaterialAsset.MaterialNode,
                                                directIngredients: [AggregatedIngredient],
                                                palette: TierPalette,
                                                time: Double, reducedMotion: Bool) -> [CGFloat] {
        let isDualchip = product.category == "T5 精二双芯片"
        let title = isDualchip
            ? "STAGE 02 // 罗德岛制造站双芯片催化釜"
            : "STAGE 02 // 罗德岛加工站高能精炼反应釜"
        let subtitle = isDualchip
            ? "FACTORY // DUALCHIP CATALYTIC CHAMBER"
            : "WORKSHOP // HIGH-PRESSURE SYNTHESIS REACTOR"

        drawZoneFrame(ctx, rect: rect, accentColor: palette.accent, title: title, subtitle: subtitle)

        let center = CGPoint(x: rect.midX, y: rect.minY + 190.0)

        // Radial energy field inside the reactor
        if let rad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                colors: [palette.glowCore, palette.glowOuter] as CFArray,
                                locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(rad,
                                   startCenter: center, startRadius: 6.0,
                                   endCenter: center, endRadius: 118.0,
                                   options: [])
        }

        // Rotating outer hexagon & calibration rings
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        let rotA = reducedMotion ? 0.0 : CGFloat(time * 0.55)
        ctx.rotate(by: rotA)
        ctx.setStrokeColor(palette.accent.copy(alpha: 0.55) ?? palette.accent)
        ctx.setLineWidth(1.5)
        strokeRegularPolygon(ctx, sides: 6, radius: 88.0)
        ctx.setStrokeColor(palette.accent.copy(alpha: 0.28) ?? palette.accent)
        ctx.setLineWidth(1.1)
        ctx.strokeEllipse(in: CGRect(x: -70, y: -70, width: 140, height: 140))
        ctx.restoreGState()

        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        let rotB = reducedMotion ? 0.0 : -CGFloat(time * 0.85)
        ctx.rotate(by: rotB)
        ctx.setStrokeColor(CGColor(red: 0.36, green: 0.84, blue: 0.98, alpha: 0.45))
        ctx.setLineWidth(1.2)
        strokeRegularPolygon(ctx, sides: 6, radius: 56.0)
        ctx.restoreGState()

        // Orbiting mini ingredient icons converging toward the center reactor core
        let ingCount = max(1, directIngredients.count)
        for (idx, item) in directIngredients.enumerated() {
            let baseAngle = Double(idx) * (2.0 * .pi / Double(ingCount)) - .pi * 0.5
            let animAngle = reducedMotion ? baseAngle : (baseAngle + time * 0.65)
            let orbitR: CGFloat = 76.0
            let ox = center.x + CGFloat(cos(animAngle)) * orbitR
            let oy = center.y + CGFloat(sin(animAngle)) * orbitR

            Draw.line(ctx,
                      from: CGPoint(x: ox, y: oy),
                      to: center,
                      color: palette.accent.copy(alpha: 0.38) ?? palette.accent,
                      width: 1.3)

            let orbRect = CGRect(x: ox - 22, y: oy - 22, width: 44, height: 44)
            ctx.setFillColor(CGColor(red: 0.06, green: 0.08, blue: 0.12, alpha: 0.94))
            ctx.fillEllipse(in: orbRect)
            ctx.setStrokeColor(palette.accent.copy(alpha: 0.85) ?? palette.accent)
            ctx.setLineWidth(1.3)
            ctx.strokeEllipse(in: orbRect)
            drawCGImage(ctx, item.node.iconImage, in: orbRect.insetBy(dx: 4, dy: 4))
        }

        // Center ghost preview of product inside reactor
        let coreRect = CGRect(x: center.x - 34, y: center.y - 34, width: 68, height: 68)
        ctx.setFillColor(CGColor(red: 0.05, green: 0.07, blue: 0.10, alpha: 0.95))
        ctx.fillEllipse(in: coreRect)
        ctx.setStrokeColor(palette.accent)
        ctx.setLineWidth(1.8)
        ctx.strokeEllipse(in: coreRect)
        drawCGImage(ctx, product.iconImage, in: coreRect.insetBy(dx: 6, dy: 6))

        // Bottom reactor telemetry readout plate
        let infoRect = CGRect(x: rect.minX + 16, y: rect.maxY - 102, width: rect.width - 32, height: 88)
        let infoPath = CGPath(roundedRect: infoRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        ctx.setFillColor(CGColor(red: 0.05, green: 0.07, blue: 0.11, alpha: 0.92))
        ctx.addPath(infoPath)
        ctx.fillPath()
        ctx.setStrokeColor(palette.accent.copy(alpha: 0.48) ?? palette.accent)
        ctx.setLineWidth(1.1)
        ctx.addPath(infoPath)
        ctx.strokePath()

        let formulaSummary = directIngredients.map { "\($0.node.name)×\($0.totalCount)" }.joined(separator: "  +  ")
        Draw.text(ctx, "合成反应方程 · SYNTHESIS EQUATION",
                  x: Int(infoRect.minX + 12), y: Int(infoRect.minY + 10),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .bold),
                  color: palette.accent)
        Draw.text(ctx, truncateText(formulaSummary, maxWidth: infoRect.width - 24, font: .systemFont(ofSize: 13.0, weight: .bold)),
                  x: Int(infoRect.minX + 12), y: Int(infoRect.minY + 30),
                  font: .systemFont(ofSize: 13.0, weight: .bold),
                  color: CGColor(red: 0.96, green: 0.95, blue: 0.90, alpha: 1.0))

        let costStr = isDualchip
            ? "制造站工时 36:00:00  ·  消耗心情 \(product.moodCost) 点  ·  产出: \(product.name) ×1"
            : "加工站龙门币消耗 \(product.workshopCostGold) G  ·  消耗心情 \(product.moodCost) 点  ·  副产物基础率 20%"
        Draw.text(ctx, costStr,
                  x: Int(infoRect.minX + 12), y: Int(infoRect.minY + 56),
                  font: .systemFont(ofSize: 11.5, weight: .medium),
                  color: CGColor(red: 0.68, green: 0.80, blue: 0.90, alpha: 0.94))

        return [center.y]
    }

    // MARK: - Stage 3 Right Zone (`x: 1200 .. 1884`): Master Product Showcase Chamber

    private func drawRightMasterProductChamber(_ ctx: CGContext, rect: CGRect,
                                               product: ArknightsMaterialAsset.MaterialNode,
                                               palette: TierPalette,
                                               time: Double, reducedMotion: Bool) {
        drawZoneFrame(ctx, rect: rect,
                      accentColor: palette.accent,
                      title: "STAGE 03 // 终极成品特写展舱 (MASTER PRODUCT CHAMBER)",
                      subtitle: "RHODES ISLAND MATERIAL ARCHIVE · TIER-\(product.tier) VERIFIED")

        // Left Hexagonal Reactor Pedestal inside Right Chamber (`width: 248, height: 344`)
        let pedestalBox = CGRect(x: rect.minX + 14, y: rect.minY + 58, width: 248, height: 346)
        let pedPath = CGPath(roundedRect: pedestalBox, cornerWidth: 10, cornerHeight: 10, transform: nil)
        ctx.setFillColor(CGColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 0.94))
        ctx.addPath(pedPath)
        ctx.fillPath()
        ctx.setStrokeColor(palette.accent.copy(alpha: 0.52) ?? palette.accent)
        ctx.setLineWidth(1.2)
        ctx.addPath(pedPath)
        ctx.strokePath()

        let haloCenter = CGPoint(x: pedestalBox.midX, y: pedestalBox.minY + 148)
        if let radGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                    colors: [palette.glowCore, palette.glowOuter] as CFArray,
                                    locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(radGrad,
                                   startCenter: haloCenter, startRadius: 6.0,
                                   endCenter: haloCenter, endRadius: 116.0,
                                   options: [])
        }

        // Rotating ornate Rhodes Island hexagonal calibration rings
        ctx.saveGState()
        ctx.translateBy(x: haloCenter.x, y: haloCenter.y)
        let rot1 = reducedMotion ? 0.0 : CGFloat(time * 0.42)
        ctx.rotate(by: rot1)
        ctx.setStrokeColor(palette.accent.copy(alpha: 0.56) ?? palette.accent)
        ctx.setLineWidth(1.6)
        strokeRegularPolygon(ctx, sides: 6, radius: 96.0)
        ctx.setStrokeColor(palette.accent.copy(alpha: 0.28) ?? palette.accent)
        ctx.setLineWidth(1.0)
        ctx.strokeEllipse(in: CGRect(x: -82, y: -82, width: 164, height: 164))
        ctx.restoreGState()

        ctx.saveGState()
        ctx.translateBy(x: haloCenter.x, y: haloCenter.y)
        let rot2 = reducedMotion ? 0.0 : -CGFloat(time * 0.68)
        ctx.rotate(by: rot2)
        ctx.setStrokeColor(palette.accent.copy(alpha: 0.36) ?? palette.accent)
        ctx.setLineWidth(1.2)
        ctx.stroke(CGRect(x: -60, y: -60, width: 120, height: 120))
        ctx.restoreGState()

        // Glowing hexagonal pedestal platform underneath the levitating icon
        let baseEllipse = CGRect(x: pedestalBox.midX - 74, y: pedestalBox.minY + 216, width: 148, height: 24)
        ctx.setFillColor(palette.accent.copy(alpha: 0.22) ?? palette.accent)
        ctx.fillEllipse(in: baseEllipse)
        ctx.setStrokeColor(palette.accent.copy(alpha: 0.72) ?? palette.accent)
        ctx.setLineWidth(1.4)
        ctx.strokeEllipse(in: baseEllipse)

        // Levitating 168 × 168 high-res official material illustration
        let floatOffset: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 2.1) * 4.5)
        let iconSize: CGFloat = 168.0
        let iconRect = CGRect(x: haloCenter.x - iconSize * 0.5,
                              y: haloCenter.y - iconSize * 0.5 + floatOffset,
                              width: iconSize,
                              height: iconSize)
        drawCGImage(ctx, product.iconImage, in: iconRect)

        // LMD & Morale Cost Badge inside pedestal bottom
        let lmdPill = CGRect(x: pedestalBox.minX + 14, y: pedestalBox.maxY - 72, width: pedestalBox.width - 28, height: 28)
        let lmdPath = CGPath(roundedRect: lmdPill, cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.setFillColor(CGColor(red: 0.08, green: 0.10, blue: 0.14, alpha: 0.95))
        ctx.addPath(lmdPath)
        ctx.fillPath()
        ctx.setStrokeColor(palette.accent.copy(alpha: 0.65) ?? palette.accent)
        ctx.setLineWidth(1.0)
        ctx.addPath(lmdPath)
        ctx.strokePath()

        drawCGImage(ctx, ArknightsMaterialAsset.lmdIconImage,
                    in: CGRect(x: lmdPill.minX + 8, y: lmdPill.minY + 3, width: 22, height: 22))
        let costBadgeText = product.category == "T5 精二双芯片"
            ? "制造站催化  ·  心情 -\(product.moodCost)"
            : "加工费 \(product.workshopCostGold) 龙门币  ·  心情 -\(product.moodCost)"
        Draw.text(ctx, costBadgeText,
                  x: Int(lmdPill.minX + 35), y: Int(lmdPill.minY + 6),
                  font: .monospacedDigitSystemFont(ofSize: 11.5, weight: .bold),
                  color: CGColor(red: 0.98, green: 0.88, blue: 0.48, alpha: 1.0))

        // Tier Ribbon Pill at bottom of pedestal
        let tierRibbon = CGRect(x: pedestalBox.minX + 14, y: pedestalBox.maxY - 36, width: pedestalBox.width - 28, height: 24)
        let tierPath = CGPath(roundedRect: tierRibbon, cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.setFillColor(palette.cardTintTop)
        ctx.addPath(tierPath)
        ctx.fillPath()
        ctx.setStrokeColor(palette.accent)
        ctx.setLineWidth(1.2)
        ctx.addPath(tierPath)
        ctx.strokePath()
        Draw.centeredText(ctx, palette.badgeText,
                          cx: Int(tierRibbon.midX), y: Int(tierRibbon.minY + 4),
                          font: .systemFont(ofSize: 11.5, weight: .bold),
                          color: palette.accent)

        // Right Column Metadata & Lore (`x: rect.minX + 276 .. rect.maxX - 16`)
        let textX = rect.minX + 276.0
        let textW = rect.maxX - textX - 16.0

        // Category & Code Tag
        Draw.text(ctx, "\(product.category)  ·  ARCHIVE CODE [\(product.iconId)]",
                  x: Int(textX), y: Int(rect.minY + 62),
                  font: .monospacedSystemFont(ofSize: 11.5, weight: .bold),
                  color: palette.accent)

        // Material Name (`24pt heavy`)
        let titleStr = truncateText(product.name, maxWidth: textW, font: .systemFont(ofSize: 24.0, weight: .heavy))
        Draw.text(ctx, titleStr,
                  x: Int(textX), y: Int(rect.minY + 84),
                  font: .systemFont(ofSize: 24.0, weight: .heavy),
                  color: CGColor(red: 0.99, green: 0.97, blue: 0.90, alpha: 1.0))

        // Divider Line
        let divY = rect.minY + 120.0
        Draw.line(ctx,
                  from: CGPoint(x: textX, y: divY),
                  to: CGPoint(x: rect.maxX - 16, y: divY),
                  color: palette.accent.copy(alpha: 0.58) ?? palette.accent,
                  width: 1.3)

        // Highlighted Tactical Usage Plate (`usage`)
        let usageLines = wrapText(product.usage, maxWidth: textW - 18.0, font: .systemFont(ofSize: 13.0, weight: .semibold), maxLines: 3)
        let usageBoxH = CGFloat(max(1, usageLines.count)) * 18.5 + 28.0
        let usageRect = CGRect(x: textX, y: rect.minY + 130.0, width: textW, height: usageBoxH)
        let usagePath = CGPath(roundedRect: usageRect, cornerWidth: 7, cornerHeight: 7, transform: nil)
        ctx.setFillColor(palette.accent.copy(alpha: 0.12) ?? palette.accent)
        ctx.addPath(usagePath)
        ctx.fillPath()
        ctx.setStrokeColor(palette.accent.copy(alpha: 0.45) ?? palette.accent)
        ctx.setLineWidth(1.0)
        ctx.addPath(usagePath)
        ctx.strokePath()
        Draw.line(ctx,
                  from: CGPoint(x: usageRect.minX, y: usageRect.minY + 3),
                  to: CGPoint(x: usageRect.minX, y: usageRect.maxY - 3),
                  color: palette.accent,
                  width: 3.0)

        Draw.text(ctx, "TACTICAL USAGE // 战术与晋升用途",
                  x: Int(textX + 10.0), y: Int(usageRect.minY + 6.0),
                  font: .monospacedSystemFont(ofSize: 10.0, weight: .bold),
                  color: palette.accent)
        for (idx, line) in usageLines.enumerated() {
            Draw.text(ctx, line,
                      x: Int(textX + 10.0), y: Int(usageRect.minY + 23.0 + CGFloat(idx) * 18.5),
                      font: .systemFont(ofSize: 13.0, weight: .semibold),
                      color: CGColor(red: 0.99, green: 0.92, blue: 0.72, alpha: 0.98))
        }

        // Terra Material Science Lore Plate (`description`)
        let loreTopY = usageRect.maxY + 10.0
        let loreBoxH = max(72.0, rect.maxY - 14.0 - loreTopY)
        let loreRect = CGRect(x: textX, y: loreTopY, width: textW, height: loreBoxH)
        let lorePath = CGPath(roundedRect: loreRect, cornerWidth: 7, cornerHeight: 7, transform: nil)
        ctx.setFillColor(CGColor(red: 0.05, green: 0.07, blue: 0.11, alpha: 0.88))
        ctx.addPath(lorePath)
        ctx.fillPath()
        ctx.setStrokeColor(CGColor(red: 0.28, green: 0.42, blue: 0.56, alpha: 0.42))
        ctx.setLineWidth(1.0)
        ctx.addPath(lorePath)
        ctx.strokePath()

        Draw.text(ctx, "TERRA MATERIAL SCIENCE // 泰拉材料学档案记录",
                  x: Int(textX + 10.0), y: Int(loreRect.minY + 7.0),
                  font: .monospacedSystemFont(ofSize: 10.0, weight: .bold),
                  color: CGColor(red: 0.48, green: 0.82, blue: 0.96, alpha: 0.92))

        let maxLoreLines = max(1, Int((loreBoxH - 28.0) / 17.5))
        let loreLines = wrapText(product.description, maxWidth: textW - 20.0, font: .systemFont(ofSize: 12.2, weight: .regular), maxLines: min(6, maxLoreLines))
        for (idx, line) in loreLines.enumerated() {
            Draw.text(ctx, line,
                      x: Int(textX + 10.0), y: Int(loreRect.minY + 25.0 + CGFloat(idx) * 17.5),
                      font: .systemFont(ofSize: 12.2, weight: .regular),
                      color: CGColor(red: 0.78, green: 0.82, blue: 0.88, alpha: 0.95))
        }
    }

    // MARK: - Sub-Card Renderers for Mode 1 Blueprint

    private func drawIngredientModuleCard(_ ctx: CGContext, item: AggregatedIngredient,
                                          rect: CGRect, compact: Bool, index: Int,
                                          time: Double, reducedMotion: Bool) {
        let pal = tierPalette(for: item.node.tier, category: item.node.category)
        let path = CGPath(roundedRect: rect, cornerWidth: 8, cornerHeight: 8, transform: nil)

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()

        let bgBot = CGColor(red: 0.05, green: 0.07, blue: 0.11, alpha: 0.94)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [pal.cardTintTop, bgBot] as CFArray,
                                 locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: rect.minX, y: rect.minY),
                                   end: CGPoint(x: rect.maxX, y: rect.maxY),
                                   options: [])
        }

        let iconDim: CGFloat = compact ? min(58.0, rect.height - 10.0) : min(74.0, rect.height - 12.0)
        let iconRect = CGRect(x: rect.minX + 8.0,
                              y: rect.midY - iconDim * 0.5,
                              width: iconDim,
                              height: iconDim)

        // Subtle radial glow behind ingredient icon
        if let rad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                colors: [pal.glowCore, pal.glowOuter] as CFArray,
                                locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(rad,
                                   startCenter: CGPoint(x: iconRect.midX, y: iconRect.midY), startRadius: 2.0,
                                   endCenter: CGPoint(x: iconRect.midX, y: iconRect.midY), endRadius: iconDim * 0.62,
                                   options: [])
        }
        drawCGImage(ctx, item.node.iconImage, in: iconRect)

        // Count badge pill on top-right
        let countBadgeW: CGFloat = compact ? 44.0 : 52.0
        let countBadgeH: CGFloat = compact ? 22.0 : 25.0
        let countRect = CGRect(x: rect.maxX - countBadgeW - 8.0,
                               y: rect.minY + 8.0,
                               width: countBadgeW,
                               height: countBadgeH)
        let countPath = CGPath(roundedRect: countRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(CGColor(red: 0.08, green: 0.10, blue: 0.15, alpha: 0.96))
        ctx.addPath(countPath)
        ctx.fillPath()
        ctx.setStrokeColor(pal.accent)
        ctx.setLineWidth(1.1)
        ctx.addPath(countPath)
        ctx.strokePath()
        Draw.centeredText(ctx, "×\(item.totalCount)",
                          cx: Int(countRect.midX), y: Int(countRect.minY + (compact ? 3 : 4)),
                          font: .monospacedDigitSystemFont(ofSize: compact ? 12.5 : 13.5, weight: .heavy),
                          color: pal.accent)

        let textX = iconRect.maxX + 8.0
        let textMaxW = countRect.minX - textX - 6.0

        Draw.text(ctx, "T\(item.node.tier) 原材料",
                  x: Int(textX), y: Int(rect.minY + (compact ? 10 : 12)),
                  font: .monospacedSystemFont(ofSize: compact ? 9.5 : 10.5, weight: .bold),
                  color: pal.accent)

        let nameFont = NSFont.systemFont(ofSize: compact ? 14.0 : 16.0, weight: .heavy)
        let nameStr = truncateText(item.node.name, maxWidth: max(60.0, textMaxW + (compact ? 42.0 : 0.0)), font: nameFont)
        Draw.text(ctx, nameStr,
                  x: Int(textX), y: Int(rect.minY + (compact ? 26 : 31)),
                  font: nameFont,
                  color: CGColor(red: 0.98, green: 0.96, blue: 0.90, alpha: 1.0))

        if !compact {
            let subSnippet = truncateText(item.node.usage, maxWidth: rect.maxX - textX - 12.0, font: .systemFont(ofSize: 11.5, weight: .medium))
            Draw.text(ctx, subSnippet,
                      x: Int(textX), y: Int(rect.minY + 56),
                      font: .systemFont(ofSize: 11.5, weight: .medium),
                      color: CGColor(red: 0.72, green: 0.80, blue: 0.88, alpha: 0.92))
        } else if !item.node.directIngredients.isEmpty {
            let subParts = item.node.directIngredients.compactMap { ref -> String? in
                guard let n = ArknightsMaterialAsset.node(for: ref.itemId) else {
                    return nil
                }
                return "\(n.name)×\(ref.count)"
            }.joined(separator: "+")
            Draw.text(ctx, truncateText("合成: \(subParts)", maxWidth: rect.maxX - textX - 8.0, font: .systemFont(ofSize: 10.0, weight: .medium)),
                      x: Int(textX), y: Int(rect.minY + 47),
                      font: .systemFont(ofSize: 10.0, weight: .medium),
                      color: CGColor(red: 0.66, green: 0.78, blue: 0.88, alpha: 0.88))
        } else {
            Draw.text(ctx, "主线作战关卡核心掉落",
                      x: Int(textX), y: Int(rect.minY + 47),
                      font: .systemFont(ofSize: 10.0, weight: .medium),
                      color: CGColor(red: 0.66, green: 0.78, blue: 0.88, alpha: 0.85))
        }

        ctx.restoreGState()

        ctx.setStrokeColor(pal.accent.copy(alpha: 0.65) ?? pal.accent)
        ctx.setLineWidth(1.2)
        ctx.addPath(path)
        ctx.strokePath()
    }

    private func drawIntermediateT4Card(_ ctx: CGContext, item: AggregatedIngredient,
                                        rect: CGRect, index: Int,
                                        time: Double, reducedMotion: Bool) {
        let pal = tierPalette(for: item.node.tier, category: item.node.category)
        let path = CGPath(roundedRect: rect, cornerWidth: 9, cornerHeight: 9, transform: nil)

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()

        let bgBot = CGColor(red: 0.06, green: 0.06, blue: 0.10, alpha: 0.95)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [pal.cardTintTop, bgBot] as CFArray,
                                 locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: rect.minX, y: rect.minY),
                                   end: CGPoint(x: rect.maxX, y: rect.maxY),
                                   options: [])
        }

        let iconSize: CGFloat = min(76.0, rect.height - 14.0)
        let iconRect = CGRect(x: rect.minX + 10.0,
                              y: rect.midY - iconSize * 0.5,
                              width: iconSize,
                              height: iconSize)

        if let rad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                colors: [pal.glowCore, pal.glowOuter] as CFArray,
                                locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(rad,
                                   startCenter: CGPoint(x: iconRect.midX, y: iconRect.midY), startRadius: 3.0,
                                   endCenter: CGPoint(x: iconRect.midX, y: iconRect.midY), endRadius: iconSize * 0.66,
                                   options: [])
        }
        drawCGImage(ctx, item.node.iconImage, in: iconRect)

        let textX = iconRect.maxX + 10.0
        Draw.text(ctx, "T4 精炼半成品  ·  加工费 \(item.node.workshopCostGold)G",
                  x: Int(textX), y: Int(rect.minY + 10),
                  font: .monospacedDigitSystemFont(ofSize: 10.5, weight: .bold),
                  color: pal.accent)

        // Quantity badge on top-right
        let qtyRect = CGRect(x: rect.maxX - 58, y: rect.minY + 8, width: 48, height: 24)
        let qtyPath = CGPath(roundedRect: qtyRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(CGColor(red: 0.10, green: 0.08, blue: 0.15, alpha: 0.96))
        ctx.addPath(qtyPath)
        ctx.fillPath()
        ctx.setStrokeColor(pal.accent)
        ctx.setLineWidth(1.2)
        ctx.addPath(qtyPath)
        ctx.strokePath()
        Draw.centeredText(ctx, "×\(item.totalCount)",
                          cx: Int(qtyRect.midX), y: Int(qtyRect.minY + 3),
                          font: .monospacedDigitSystemFont(ofSize: 13.5, weight: .heavy),
                          color: pal.accent)

        Draw.text(ctx, item.node.name,
                  x: Int(textX), y: Int(rect.minY + 28),
                  font: .systemFont(ofSize: 16.5, weight: .heavy),
                  color: CGColor(red: 0.99, green: 0.96, blue: 0.90, alpha: 1.0))

        // Mini sub-formula strip showing the T3 ingredients that build this T4 intermediate!
        let stripY = rect.maxY - 32.0
        var cursorX = textX
        for (sIdx, subRef) in item.node.directIngredients.enumerated() {
            if let subNode = ArknightsMaterialAsset.node(for: subRef.itemId) {
                if sIdx > 0 {
                    Draw.text(ctx, "+",
                              x: Int(cursorX), y: Int(stripY + 4),
                              font: .monospacedSystemFont(ofSize: 11.0, weight: .bold),
                              color: CGColor(red: 0.72, green: 0.78, blue: 0.88, alpha: 0.85))
                    cursorX += 11.0
                }
                let miniIconRect = CGRect(x: cursorX, y: stripY, width: 22, height: 22)
                drawCGImage(ctx, subNode.iconImage, in: miniIconRect)
                cursorX += 24.0
                let subLabel = "\(subNode.name)×\(subRef.count)"
                let labelFont = NSFont.systemFont(ofSize: 10.5, weight: .semibold)
                Draw.text(ctx, subLabel,
                          x: Int(cursorX), y: Int(stripY + 4),
                          font: labelFont,
                          color: CGColor(red: 0.86, green: 0.88, blue: 0.94, alpha: 0.95))
                cursorX += (subLabel as NSString).size(withAttributes: [.font: labelFont]).width + 6.0
            }
        }

        ctx.restoreGState()

        ctx.setStrokeColor(pal.accent.copy(alpha: 0.80) ?? pal.accent)
        ctx.setLineWidth(1.4)
        ctx.addPath(path)
        ctx.strokePath()
    }

    // MARK: - Animated Flowing Energy Conduits (`═══▶`) Between Synthesis Stages

    private func drawFlowingConduits(_ ctx: CGContext,
                                     fromX: CGFloat, fromYs: [CGFloat],
                                     toX: CGFloat, toYs: [CGFloat],
                                     color: CGColor, time: Double, reducedMotion: Bool) {
        let midX = (fromX + toX) * 0.5
        let hubY: CGFloat
        if toYs.count == 1 {
            hubY = toYs[0]
        } else {
            let sumY = toYs.reduce(0.0, +)
            hubY = sumY / CGFloat(max(1, toYs.count))
        }

        ctx.saveGState()
        for (idx, fy) in fromYs.enumerated() {
            let p0 = CGPoint(x: fromX + 2, y: fy)
            let p1 = CGPoint(x: midX, y: fy)
            let p2 = CGPoint(x: midX, y: hubY)

            ctx.setStrokeColor(color.copy(alpha: 0.34) ?? color)
            ctx.setLineWidth(2.2)
            ctx.move(to: p0)
            ctx.addLine(to: p1)
            ctx.addLine(to: p2)
            ctx.strokePath()

            // Animated energy pulse bead traveling along input branch
            let pulseFrac = reducedMotion ? 0.5 : fmod(time * 0.95 + Double(idx) * 0.23, 1.0)
            let seg1Len = hypot(p1.x - p0.x, p1.y - p0.y)
            let seg2Len = hypot(p2.x - p1.x, p2.y - p1.y)
            let totalLen = max(1.0, seg1Len + seg2Len)
            let dist = CGFloat(pulseFrac) * totalLen
            let pulsePt: CGPoint
            if dist <= seg1Len {
                let t = dist / max(1.0, seg1Len)
                pulsePt = CGPoint(x: p0.x + (p1.x - p0.x) * t, y: p0.y + (p1.y - p0.y) * t)
            } else {
                let t = (dist - seg1Len) / max(1.0, seg2Len)
                pulsePt = CGPoint(x: p1.x + (p2.x - p1.x) * t, y: p1.y + (p2.y - p1.y) * t)
            }
            ctx.setFillColor(color)
            ctx.fillEllipse(in: CGRect(x: pulsePt.x - 3.5, y: pulsePt.y - 3.5, width: 7.0, height: 7.0))
        }

        for (idx, ty) in toYs.enumerated() {
            let p2 = CGPoint(x: midX, y: hubY)
            let p3 = CGPoint(x: midX, y: ty)
            let p4 = CGPoint(x: toX - 3, y: ty)

            ctx.setStrokeColor(color.copy(alpha: 0.46) ?? color)
            ctx.setLineWidth(2.4)
            ctx.move(to: p2)
            ctx.addLine(to: p3)
            ctx.addLine(to: p4)
            ctx.strokePath()

            // Arrowhead at `p4`
            ctx.setFillColor(color)
            ctx.move(to: CGPoint(x: p4.x + 2, y: p4.y))
            ctx.addLine(to: CGPoint(x: p4.x - 7, y: p4.y - 5))
            ctx.addLine(to: CGPoint(x: p4.x - 7, y: p4.y + 5))
            ctx.closePath()
            ctx.fillPath()

            let pulseFrac = reducedMotion ? 0.5 : fmod(time * 1.05 + Double(idx) * 0.31, 1.0)
            let pulseX = p3.x + CGFloat(pulseFrac) * (p4.x - p3.x)
            ctx.setFillColor(CGColor(red: 1.0, green: 0.96, blue: 0.82, alpha: 0.95))
            ctx.fillEllipse(in: CGRect(x: pulseX - 3.5, y: ty - 3.5, width: 7.0, height: 7.0))
        }

        // Center conduit junction node (`═══▶`)
        let hubRect = CGRect(x: midX - 11, y: hubY - 11, width: 22, height: 22)
        ctx.setFillColor(CGColor(red: 0.06, green: 0.09, blue: 0.14, alpha: 0.96))
        ctx.fillEllipse(in: hubRect)
        ctx.setStrokeColor(color)
        ctx.setLineWidth(1.6)
        ctx.strokeEllipse(in: hubRect)
        Draw.centeredText(ctx, "▶",
                          cx: Int(midX + 1), y: Int(hubY - 7),
                          font: .systemFont(ofSize: 10.5, weight: .bold),
                          color: color)
        ctx.restoreGState()
    }

    private func drawZoneFrame(_ ctx: CGContext, rect: CGRect, accentColor: CGColor, title: String, subtitle: String) {
        let path = CGPath(roundedRect: rect, cornerWidth: 11, cornerHeight: 11, transform: nil)
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()

        ctx.setFillColor(CGColor(red: 0.035, green: 0.050, blue: 0.078, alpha: 0.80))
        ctx.fill(rect)

        // Header banner inside zone
        let headerRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 48.0)
        ctx.setFillColor(accentColor.copy(alpha: 0.14) ?? accentColor)
        ctx.fill(headerRect)
        Draw.line(ctx,
                  from: CGPoint(x: rect.minX, y: headerRect.maxY),
                  to: CGPoint(x: rect.maxX, y: headerRect.maxY),
                  color: accentColor.copy(alpha: 0.52) ?? accentColor,
                  width: 1.2)

        Draw.text(ctx, title,
                  x: Int(rect.minX + 14), y: Int(rect.minY + 8),
                  font: .monospacedSystemFont(ofSize: 12.0, weight: .bold),
                  color: accentColor)
        Draw.text(ctx, subtitle,
                  x: Int(rect.minX + 14), y: Int(rect.minY + 26),
                  font: .systemFont(ofSize: 11.0, weight: .medium),
                  color: CGColor(red: 0.76, green: 0.84, blue: 0.92, alpha: 0.90))

        ctx.restoreGState()

        ctx.setStrokeColor(accentColor.copy(alpha: 0.62) ?? accentColor)
        ctx.setLineWidth(1.5)
        ctx.addPath(path)
        ctx.strokePath()
    }

    // MARK: - Mode 2: Two-Row Scrolling Material Curio Shelf (`colW = 368, cardH = 216`) with Mini Formula Strip

    private func drawCurioGridMode(_ ctx: CGContext, materials: [ArknightsMaterialAsset.MaterialNode],
                                   dt: Double, time: Double, reducedMotion: Bool) {
        guard !materials.isEmpty else {
            return
        }

        var slots = materials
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
            scrollOffsetPx = (scrollOffsetPx + dt * speed).truncatingRemainder(dividingBy: totalCycle)
        } else if totalCols <= 5 {
            scrollOffsetPx = 0.0
        }

        let firstCol = Int(floor(scrollOffsetPx / pitch))
        let subOffset = scrollOffsetPx - Double(firstCol) * pitch
        let leftMargin: Double = 16.0

        drawWorkshopBackdrop(ctx, activeIndex: firstCol / 4, transitionFrac: 0.0, time: time, isBlueprint: false)

        // Ornate center shelf rail at y = 240
        Draw.line(ctx,
                  from: CGPoint(x: 14, y: 240),
                  to: CGPoint(x: 1906, y: 240),
                  color: CGColor(red: 0.78, green: 0.63, blue: 0.34, alpha: 0.52),
                  width: 2.0)

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 10, y: 8, width: 1900, height: 464))

        for slot in 0..<7 {
            let colIdx = (firstCol + slot) % totalCols
            let drawX = CGFloat(leftMargin + Double(slot) * pitch - subOffset)
            if drawX > 1930 || drawX + colW < -20 {
                continue
            }

            let topItem = slots[(colIdx * 2) % slots.count]
            let botItem = slots[(colIdx * 2 + 1) % slots.count]

            let topRect = CGRect(x: drawX, y: 14, width: colW, height: cardH)
            let botRect = CGRect(x: drawX, y: 250, width: colW, height: cardH)

            drawMaterialCurioPlaque(ctx, item: topItem, rect: topRect, index: colIdx * 2, time: time, reducedMotion: reducedMotion)
            drawMaterialCurioPlaque(ctx, item: botItem, rect: botRect, index: colIdx * 2 + 1, time: time, reducedMotion: reducedMotion)
        }

        ctx.restoreGState()
    }

    private func drawMaterialCurioPlaque(_ ctx: CGContext, item: ArknightsMaterialAsset.MaterialNode,
                                         rect: CGRect, index: Int, time: Double, reducedMotion: Bool) {
        let cornerRadius: CGFloat = 10.0
        let cardPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        let pal = tierPalette(for: item.tier, category: item.category)

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        let cBot = CGColor(red: 0.055, green: 0.062, blue: 0.088, alpha: 0.93)
        if let cg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [pal.cardTintTop, cBot] as CFArray,
                               locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(cg,
                                   start: CGPoint(x: rect.minX, y: rect.minY),
                                   end: CGPoint(x: rect.maxX, y: rect.maxY),
                                   options: [])
        }

        // Left Alcove (`width: 138, height: 194`)
        let alcoveRect = CGRect(x: rect.minX + 9, y: rect.minY + 11, width: 138, height: 194)
        let alcovePath = CGPath(roundedRect: alcoveRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        ctx.setFillColor(CGColor(red: 0.04, green: 0.045, blue: 0.065, alpha: 0.92))
        ctx.addPath(alcovePath)
        ctx.fillPath()
        ctx.setStrokeColor(pal.accent.copy(alpha: 0.38) ?? pal.accent)
        ctx.setLineWidth(1.0)
        ctx.addPath(alcovePath)
        ctx.strokePath()

        let haloCenter = CGPoint(x: alcoveRect.midX, y: alcoveRect.minY + 86)
        if let radGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                    colors: [pal.glowCore, pal.glowOuter] as CFArray,
                                    locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(radGrad,
                                   startCenter: haloCenter, startRadius: 4.0,
                                   endCenter: haloCenter, endRadius: 68.0,
                                   options: [])
        }

        ctx.saveGState()
        ctx.translateBy(x: haloCenter.x, y: haloCenter.y)
        let rotAngle = reducedMotion ? 0.0 : CGFloat(time * 0.42 + Double(index) * 0.45)
        ctx.rotate(by: rotAngle)
        ctx.setStrokeColor(pal.accent.copy(alpha: 0.42) ?? pal.accent)
        ctx.setLineWidth(1.1)
        strokeRegularPolygon(ctx, sides: 6, radius: 50.0)
        ctx.restoreGState()

        // Levitating 124 × 124 Material Icon
        let floatY: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 2.1 + Double(index) * 0.75) * 3.0)
        let iconSize: CGFloat = 124.0
        let iconRect = CGRect(x: alcoveRect.midX - iconSize * 0.5,
                              y: alcoveRect.minY + 24 + floatY,
                              width: iconSize,
                              height: iconSize)
        drawCGImage(ctx, item.iconImage, in: iconRect)

        // Top-left LMD workshop cost pill if craftable
        if item.workshopCostGold > 0 {
            let costPill = CGRect(x: alcoveRect.minX + 6, y: alcoveRect.minY + 6, width: 64, height: 20)
            let costPath = CGPath(roundedRect: costPill, cornerWidth: 5, cornerHeight: 5, transform: nil)
            ctx.setFillColor(CGColor(red: 0.07, green: 0.08, blue: 0.12, alpha: 0.92))
            ctx.addPath(costPath)
            ctx.fillPath()
            ctx.setStrokeColor(pal.accent.copy(alpha: 0.72) ?? pal.accent)
            ctx.setLineWidth(0.9)
            ctx.addPath(costPath)
            ctx.strokePath()
            drawCGImage(ctx, ArknightsMaterialAsset.lmdIconImage,
                        in: CGRect(x: costPill.minX + 4, y: costPill.minY + 2, width: 16, height: 16))
            Draw.text(ctx, "\(item.workshopCostGold)",
                      x: Int(costPill.minX + 22), y: Int(costPill.minY + 3),
                      font: .monospacedDigitSystemFont(ofSize: 11.0, weight: .bold),
                      color: CGColor(red: 0.98, green: 0.88, blue: 0.48, alpha: 1.0))
        }

        // Bottom Tier Ribbon inside alcove
        let pillRect = CGRect(x: alcoveRect.minX + 8, y: alcoveRect.maxY - 27, width: alcoveRect.width - 16, height: 21)
        let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(CGColor(red: 0.09, green: 0.10, blue: 0.15, alpha: 0.96))
        ctx.addPath(pillPath)
        ctx.fillPath()
        ctx.setStrokeColor(pal.accent.copy(alpha: 0.86) ?? pal.accent)
        ctx.setLineWidth(1.1)
        ctx.addPath(pillPath)
        ctx.strokePath()
        Draw.centeredText(ctx, item.category,
                          cx: Int(pillRect.midX), y: Int(pillRect.minY + 3),
                          font: .systemFont(ofSize: 10.5, weight: .bold),
                          color: pal.accent)

        // Right Column (`x: rect.minX + 156 .. rect.maxX - 10`)
        let textX = rect.minX + 156.0
        let textW = rect.maxX - textX - 10.0

        Draw.text(ctx, "TIER-\(item.tier)  ·  \(item.iconId)",
                  x: Int(textX), y: Int(rect.minY + 12),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .bold),
                  color: pal.accent)

        let titleStr = truncateText(item.name, maxWidth: textW, font: .systemFont(ofSize: 17.5, weight: .heavy))
        Draw.text(ctx, titleStr,
                  x: Int(textX), y: Int(rect.minY + 30),
                  font: .systemFont(ofSize: 17.5, weight: .heavy),
                  color: CGColor(red: 0.99, green: 0.96, blue: 0.88, alpha: 1.0))

        Draw.line(ctx,
                  from: CGPoint(x: textX, y: rect.minY + 55),
                  to: CGPoint(x: rect.maxX - 12, y: rect.minY + 55),
                  color: pal.accent.copy(alpha: 0.52) ?? pal.accent,
                  width: 1.0)

        // Usage snippet box
        let usageLines = wrapText(item.usage, maxWidth: textW - 10.0, font: .systemFont(ofSize: 11.2, weight: .semibold), maxLines: 2)
        let usageBoxH = CGFloat(max(1, usageLines.count)) * 15.0 + 6.0
        let usageBox = CGRect(x: textX, y: rect.minY + 60, width: textW, height: usageBoxH)
        ctx.setFillColor(pal.accent.copy(alpha: 0.11) ?? pal.accent)
        ctx.fill(usageBox)
        Draw.line(ctx,
                  from: CGPoint(x: usageBox.minX, y: usageBox.minY + 1),
                  to: CGPoint(x: usageBox.minX, y: usageBox.maxY - 1),
                  color: pal.accent,
                  width: 2.2)
        for (idx, line) in usageLines.enumerated() {
            Draw.text(ctx, line,
                      x: Int(textX + 6), y: Int(usageBox.minY + 3 + CGFloat(idx) * 15.0),
                      font: .systemFont(ofSize: 11.2, weight: .semibold),
                      color: CGColor(red: 0.98, green: 0.90, blue: 0.70, alpha: 0.98))
        }

        // Lore snippet above the mini formula strip
        let loreStartY = usageBox.maxY + 4.0
        let formulaStripTop = rect.maxY - 36.0
        let availLoreH = max(15.0, formulaStripTop - loreStartY - 2.0)
        let maxLoreLines = max(1, Int(availLoreH / 14.0))
        let loreLines = wrapText(item.description, maxWidth: textW, font: .systemFont(ofSize: 10.5, weight: .regular), maxLines: min(2, maxLoreLines))
        for (idx, line) in loreLines.enumerated() {
            Draw.text(ctx, line,
                      x: Int(textX), y: Int(loreStartY + CGFloat(idx) * 14.0),
                      font: .systemFont(ofSize: 10.5, weight: .regular),
                      color: CGColor(red: 0.74, green: 0.78, blue: 0.85, alpha: 0.90))
        }

        // Bottom Mini Visual Formula Strip (`[Icon ×1] + [Icon ×2] + [Icon ×1] ➔ 加工合成`)
        let stripRect = CGRect(x: textX, y: rect.maxY - 34.0, width: textW, height: 24.0)
        let stripPath = CGPath(roundedRect: stripRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(CGColor(red: 0.05, green: 0.07, blue: 0.11, alpha: 0.94))
        ctx.addPath(stripPath)
        ctx.fillPath()
        ctx.setStrokeColor(pal.accent.copy(alpha: 0.48) ?? pal.accent)
        ctx.setLineWidth(0.9)
        ctx.addPath(stripPath)
        ctx.strokePath()

        if !item.directIngredients.isEmpty {
            var cx = stripRect.minX + 5.0
            for (iIdx, ref) in item.directIngredients.prefix(3).enumerated() {
                if let ingNode = ArknightsMaterialAsset.node(for: ref.itemId) {
                    if iIdx > 0 {
                        Draw.text(ctx, "+",
                                  x: Int(cx), y: Int(stripRect.minY + 5),
                                  font: .monospacedSystemFont(ofSize: 10.0, weight: .bold),
                                  color: CGColor(red: 0.68, green: 0.76, blue: 0.86, alpha: 0.85))
                        cx += 9.0
                    }
                    drawCGImage(ctx, ingNode.iconImage,
                                in: CGRect(x: cx, y: stripRect.minY + 2, width: 20, height: 20))
                    cx += 21.0
                    let cntStr = "×\(ref.count)"
                    Draw.text(ctx, cntStr,
                              x: Int(cx), y: Int(stripRect.minY + 5),
                              font: .monospacedDigitSystemFont(ofSize: 10.5, weight: .bold),
                              color: CGColor(red: 0.96, green: 0.92, blue: 0.78, alpha: 0.96))
                    cx += 18.0
                }
            }
            let synthTag = "➔ 加工合成"
            let synthFont = NSFont.systemFont(ofSize: 10.0, weight: .bold)
            let synthW = (synthTag as NSString).size(withAttributes: [.font: synthFont]).width
            Draw.text(ctx, synthTag,
                      x: Int(stripRect.maxX - 6.0 - synthW), y: Int(stripRect.minY + 5),
                      font: synthFont,
                      color: pal.accent)
        } else {
            Draw.centeredText(ctx, "作战关卡掉落  ·  加工站高阶精炼核心蓝材",
                              cx: Int(stripRect.midX), y: Int(stripRect.minY + 5),
                              font: .systemFont(ofSize: 10.0, weight: .semibold),
                              color: CGColor(red: 0.56, green: 0.82, blue: 0.96, alpha: 0.92))
        }

        ctx.restoreGState()

        ctx.setStrokeColor(pal.accent.copy(alpha: item.tier == 5 ? 0.88 : 0.68) ?? pal.accent)
        ctx.setLineWidth(item.tier == 5 ? 1.8 : 1.4)
        ctx.addPath(cardPath)
        ctx.strokePath()
    }

    // MARK: - Tier Color Palettes & Geometry Helpers

    private struct TierPalette {
        let accent: CGColor
        let glowCore: CGColor
        let glowOuter: CGColor
        let cardTintTop: CGColor
        let badgeText: String
    }

    private func tierPalette(for tier: Int, category: String) -> TierPalette {
        switch tier {
        case 5:
            let badge = category == "T5 精二双芯片" ? "TIER-5 精二双芯片" : "TIER-5 终极合成金材"
            return TierPalette(
                accent: CGColor(red: 0.99, green: 0.78, blue: 0.26, alpha: 1.0),
                glowCore: CGColor(red: 1.00, green: 0.82, blue: 0.32, alpha: 0.46),
                glowOuter: CGColor(red: 0.95, green: 0.56, blue: 0.12, alpha: 0.0),
                cardTintTop: CGColor(red: 0.24, green: 0.17, blue: 0.08, alpha: 0.90),
                badgeText: badge
            )
        case 4:
            return TierPalette(
                accent: CGColor(red: 0.84, green: 0.54, blue: 0.98, alpha: 1.0),
                glowCore: CGColor(red: 0.82, green: 0.46, blue: 0.98, alpha: 0.38),
                glowOuter: CGColor(red: 0.54, green: 0.22, blue: 0.82, alpha: 0.0),
                cardTintTop: CGColor(red: 0.18, green: 0.11, blue: 0.24, alpha: 0.90),
                badgeText: "TIER-4 高阶精炼紫材"
            )
        case 3:
            return TierPalette(
                accent: CGColor(red: 0.34, green: 0.80, blue: 0.98, alpha: 1.0),
                glowCore: CGColor(red: 0.28, green: 0.74, blue: 0.96, alpha: 0.34),
                glowOuter: CGColor(red: 0.14, green: 0.46, blue: 0.76, alpha: 0.0),
                cardTintTop: CGColor(red: 0.09, green: 0.16, blue: 0.24, alpha: 0.90),
                badgeText: "TIER-3 核心合成蓝材"
            )
        default:
            return TierPalette(
                accent: CGColor(red: 0.52, green: 0.88, blue: 0.56, alpha: 1.0),
                glowCore: CGColor(red: 0.44, green: 0.84, blue: 0.50, alpha: 0.30),
                glowOuter: CGColor(red: 0.20, green: 0.56, blue: 0.28, alpha: 0.0),
                cardTintTop: CGColor(red: 0.09, green: 0.18, blue: 0.12, alpha: 0.90),
                badgeText: "TIER-2 基础工业原材"
            )
        }
    }

    private func strokeRegularPolygon(_ ctx: CGContext, sides: Int, radius: CGFloat) {
        guard sides >= 3 else {
            return
        }
        for i in 0..<sides {
            let angle = CGFloat(i) * (2.0 * .pi / CGFloat(sides)) - .pi * 0.5
            let pt = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            if i == 0 {
                ctx.move(to: pt)
            } else {
                ctx.addLine(to: pt)
            }
        }
        ctx.closePath()
        ctx.strokePath()
    }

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
