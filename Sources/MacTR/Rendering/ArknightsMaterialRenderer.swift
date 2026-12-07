// ArknightsMaterialRenderer.swift — 1920 × 480 Rhodes Island Industrial Synthesis Chamber Pipeline (罗德岛极简工业加工反应舱)
//
// Combines the restrained Hypergryph industrial graphic design (matte obsidian, 1px CAD lines, hard 45° chamfers,
// zero plastic neon cards) with a genuine animated Workshop Synthesis Pipeline that feels alive:
//   · Stage 01 (Left `x: 56..490`): Raw Extraction Feeder Slots — crisp 1px corner-bracketed raw materials
//     with live energy pulses travelling out along orthogonal conduits
//   · Stage 02 (Center `x: 560..1010`): Intermediate Refining Chamber — chamfered matte-slate reaction vessel
//     with animated vertical scan pulse, direct component slots, and animated conduit stream feeding the core
//   · Stage 03 (Right `x: 1090..1864`): Master Synthesis Reactor Core — rotating dual-ring precision gyroscope
//     housing the oversized bare T5/T4 material specimen, live synthesis telemetry (`LMD / MOOD / PROGRESS`),
//     crisp title, usage & lore
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class ArknightsMaterialRenderer {
    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case synthesisBlueprint = "工业加工反应舱流水线 (原料供给 ➔ 精炼腔 ➔ 合成核心)"
        case curioGrid          = "高阶材料陈列矩阵 (双排无框角标矩阵)"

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
            guard enabledSet.contains(item.id) else { return false }
            switch filter {
            case .all:   return true
            case .tier5: return item.tier == 5
            case .tier4: return item.tier == 4
            case .tier3: return item.tier == 3
            }
        }
        let activeMaterials = baseMaterials.isEmpty ? ArknightsMaterialAsset.materials : baseMaterials
        guard !activeMaterials.isEmpty else { return }

        if Self.layoutMode == .synthesisBlueprint {
            drawSynthesisChamberPipeline(ctx, materials: activeMaterials, dt: dt, time: time, reducedMotion: reducedMotion)
        } else {
            drawSpecimenMatrix(ctx, materials: activeMaterials, dt: dt, time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - 1. Mode 1: Industrial Synthesis Chamber Pipeline (Stage 01 Raw -> Stage 02 Refining -> Stage 03 Master Core)

    private func drawSynthesisChamberPipeline(_ ctx: CGContext, materials: [ArknightsMaterialAsset.MaterialNode],
                                              dt: Double, time: Double, reducedMotion: Bool) {
        let craftable = materials.filter { !$0.directIngredients.isEmpty }
        let items = craftable.isEmpty ? materials : craftable

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        let prevIdx = Int(floor(cycleCursor))
        if items.count > 1 && speed > 0.1 {
            let nextCursor = cycleCursor + dt * (speed / 210.0)
            if Int(floor(nextCursor)) != prevIdx {
                completedUnitCount += 1
            }
            cycleCursor = nextCursor.truncatingRemainder(dividingBy: Double(items.count))
        }

        let baseIdx = Int(floor(cycleCursor)) % items.count
        let phase = cycleCursor - floor(cycleCursor)
        let product = items[baseIdx]
        let accent = tierAccent(product.tier)

        drawDraftingBackdrop(ctx, product: product, index: baseIdx + 1, total: items.count, accent: accent)

        // Resolve direct ingredients & base raw materials
        let directNodes: [AggregatedIngredient] = product.directIngredients.compactMap { ref in
            guard let node = ArknightsMaterialAsset.node(for: ref.itemId) else { return nil }
            return AggregatedIngredient(node: node, totalCount: ref.count)
        }

        var rawList: [AggregatedIngredient] = []
        var rawIdxMap: [String: Int] = [:]
        for dItem in directNodes {
            if !dItem.node.directIngredients.isEmpty && product.tier >= 5 && product.category != "T5 精二双芯片" {
                for subRef in dItem.node.directIngredients {
                    if let subNode = ArknightsMaterialAsset.node(for: subRef.itemId) {
                        let c = subRef.count * dItem.totalCount
                        if let ei = rawIdxMap[subNode.id] {
                            rawList[ei] = AggregatedIngredient(node: subNode, totalCount: rawList[ei].totalCount + c)
                        } else {
                            rawIdxMap[subNode.id] = rawList.count
                            rawList.append(AggregatedIngredient(node: subNode, totalCount: c))
                        }
                    }
                }
            }
        }

        let hasTwoStages = !rawList.isEmpty

        // --- STAGE 01: Raw Material Feeder Bay (`x: 56 .. 488`) ---
        let stage1Rect = CGRect(x: 56, y: 70, width: hasTwoStages ? 430 : 480, height: 376)
        drawChamberFrame(ctx, rect: stage1Rect, tag: hasTwoStages ? "01 // RAW EXTRACTION" : "01 // DIRECT FEEDER",
                         subtag: hasTwoStages ? "底层原料供给" : "直接合成原料",
                         accent: CGColor(red: 0.36, green: 0.78, blue: 0.96, alpha: 0.85))

        let stage1Items = hasTwoStages ? Array(rawList.prefix(6)) : directNodes
        drawFeederGrid(ctx, items: stage1Items, inside: stage1Rect, accent: accent)

        // --- STAGE 02: Intermediate Refining Chamber (when 3-stage T5) OR Animated Synthesis Conduit ---
        let reactorLeftX: CGFloat
        if hasTwoStages {
            // Animated energy conduit from Stage 01 -> Stage 02
            drawAnimatedConduit(ctx, fromX: stage1Rect.maxX, toX: 546, y: 258,
                                accent: CGColor(red: 0.48, green: 0.76, blue: 0.96, alpha: 0.92),
                                time: time, reducedMotion: reducedMotion)

            let stage2Rect = CGRect(x: 546, y: 70, width: 420, height: 376)
            drawChamberFrame(ctx, rect: stage2Rect, tag: "02 // REFINING CHAMBER",
                             subtag: "中阶精炼反应腔",
                             accent: CGColor(red: 0.74, green: 0.58, blue: 0.94, alpha: 0.88))

            // Subtle animated vertical scanline inside the refining chamber
            if !reducedMotion {
                let scanY = stage2Rect.minY + 42 + CGFloat((time * 52.0).truncatingRemainder(dividingBy: Double(stage2Rect.height - 60)))
                Draw.line(ctx, from: CGPoint(x: stage2Rect.minX + 8, y: scanY),
                          to: CGPoint(x: stage2Rect.maxX - 8, y: scanY),
                          color: CGColor(red: 0.74, green: 0.58, blue: 0.94, alpha: 0.22), width: 1.5)
            }

            drawDirectRefiningColumn(ctx, items: directNodes, inside: stage2Rect, accent: accent)

            // Animated energy conduit from Stage 02 -> Stage 03 Master Reactor
            drawAnimatedConduit(ctx, fromX: stage2Rect.maxX, toX: 1036, y: 258,
                                accent: accent, time: time + 0.45, reducedMotion: reducedMotion)
            reactorLeftX = 1036
        } else {
            // 2-stage formula: wider animated conduit straight into the Master Reactor
            drawAnimatedConduit(ctx, fromX: stage1Rect.maxX, toX: 676, y: 258,
                                accent: accent, time: time, reducedMotion: reducedMotion)
            reactorLeftX = 676
        }

        // --- STAGE 03: Master Synthesis Reactor Core (`x: reactorLeftX .. 1864`) ---
        let stage3Rect = CGRect(x: reactorLeftX, y: 70, width: 1864.0 - reactorLeftX, height: 376)
        drawChamberFrame(ctx, rect: stage3Rect, tag: hasTwoStages ? "03 // MASTER SYNTHESIS CORE" : "02 // MASTER SYNTHESIS CORE",
                         subtag: "罗德岛加工站终极合成舱",
                         accent: accent, highlighted: true)

        drawMasterReactorCore(ctx, product: product, inside: stage3Rect,
                              accent: accent, phase: phase, time: time, reducedMotion: reducedMotion)
    }

    private func drawChamberFrame(_ ctx: CGContext, rect: CGRect, tag: String, subtag: String,
                                  accent: CGColor, highlighted: Bool = false) {
        // Hard 45° chamfered industrial vessel polygon (zero rounded corners!)
        let cut: CGFloat = 14.0
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cut))
        path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cut))
        path.closeSubpath()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.setFillColor(highlighted
                         ? CGColor(red: 0.055, green: 0.060, blue: 0.070, alpha: 0.90)
                         : CGColor(red: 0.042, green: 0.046, blue: 0.054, alpha: 0.82))
        ctx.fillPath()

        ctx.addPath(path)
        ctx.setStrokeColor(highlighted ? (accent.copy(alpha: 0.42) ?? accent) : CGColor(red: 1, green: 1, blue: 1, alpha: 0.11))
        ctx.setLineWidth(highlighted ? 1.2 : 1.0)
        ctx.strokePath()
        ctx.restoreGState()

        // Top chamber header strip
        Draw.line(ctx, from: CGPoint(x: rect.minX + 1, y: rect.minY + 34),
                  to: CGPoint(x: rect.maxX - 1, y: rect.minY + 34),
                  color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.08), width: 1.0)

        // Small solid accent indicator square
        ctx.setFillColor(accent)
        ctx.fill(CGRect(x: rect.minX + 16, y: rect.minY + 13, width: 6, height: 6))

        Draw.text(ctx, tag, x: Int(rect.minX + 28), y: Int(rect.minY + 10),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .bold), color: accent)

        let subFont = NSFont.systemFont(ofSize: 10.5, weight: .medium)
        let sw = (subtag as NSString).size(withAttributes: [.font: subFont]).width
        Draw.text(ctx, subtag, x: Int(rect.maxX - sw - 14), y: Int(rect.minY + 10),
                  font: subFont, color: CGColor(red: 0.64, green: 0.68, blue: 0.74, alpha: 0.72))
    }

    private func drawFeederGrid(_ ctx: CGContext, items: [AggregatedIngredient], inside rect: CGRect, accent: CGColor) {
        let count = max(1, items.count)
        let cols = count <= 3 ? 1 : 2
        let rows = (count + cols - 1) / cols
        let padX: CGFloat = 18.0
        let padTop: CGFloat = 50.0
        let gapX: CGFloat = 14.0
        let gapY: CGFloat = 14.0
        let cellW = (rect.width - padX * 2 - CGFloat(cols - 1) * gapX) / CGFloat(cols)
        let cellH = min(94.0, (rect.height - padTop - 22.0 - CGFloat(rows - 1) * gapY) / CGFloat(rows))
        let totalGridH = CGFloat(rows) * cellH + CGFloat(rows - 1) * gapY
        let startY = rect.minY + 36.0 + (rect.height - 36.0 - totalGridH) * 0.5

        for (i, item) in items.enumerated() {
            let col = i % cols
            let row = i / cols
            let cx = rect.minX + padX + CGFloat(col) * (cellW + gapX)
            let cy = startY + CGFloat(row) * (cellH + gapY)
            let cellRect = CGRect(x: cx, y: cy, width: cellW, height: cellH)
            let tCol = tierAccent(item.node.tier)

            drawCornerBrackets(ctx, rect: cellRect, arm: 6, color: tCol.copy(alpha: 0.45) ?? tCol, width: 1.0)

            let iconSize: CGFloat = cols == 1 ? 66.0 : 54.0
            drawCGImage(ctx, item.node.iconImage, in: CGRect(
                x: cellRect.minX + 10, y: cellRect.midY - iconSize * 0.5, width: iconSize, height: iconSize
            ))

            let tx = Int(cellRect.minX + iconSize + 18)
            let nameW = cellW - iconSize - 64
            let nf = NSFont.systemFont(ofSize: cols == 1 ? 16.5 : 13.5, weight: .semibold)
            Draw.text(ctx, ArknightsMusicRenderer.truncate(item.node.name, maxWidth: nameW, font: nf),
                      x: tx, y: Int(cellRect.midY - 18), font: nf,
                      color: CGColor(red: 0.92, green: 0.94, blue: 0.97, alpha: 0.94))
            Draw.text(ctx, "T\(item.node.tier) // \(item.node.id)",
                      x: tx, y: Int(cellRect.midY + 6),
                      font: .monospacedSystemFont(ofSize: 10.0, weight: .medium),
                      color: tCol.copy(alpha: 0.80) ?? tCol)

            let qStr = "×\(item.totalCount)"
            let qf = NSFont.monospacedDigitSystemFont(ofSize: cols == 1 ? 24.0 : 18.0, weight: .bold)
            let qw = (qStr as NSString).size(withAttributes: [.font: qf]).width
            Draw.text(ctx, qStr, x: Int(cellRect.maxX - qw - 12), y: Int(cellRect.midY - (cols == 1 ? 14 : 11)),
                      font: qf, color: CGColor(red: 0.94, green: 0.96, blue: 0.98, alpha: 0.96))
        }
    }

    private func drawDirectRefiningColumn(_ ctx: CGContext, items: [AggregatedIngredient], inside rect: CGRect, accent: CGColor) {
        let count = max(1, items.count)
        let padX: CGFloat = 20.0
        let gapY: CGFloat = 16.0
        let cellW = rect.width - padX * 2
        let cellH = min(92.0, (rect.height - 64.0 - CGFloat(count - 1) * gapY) / CGFloat(count))
        let totalH = CGFloat(count) * cellH + CGFloat(count - 1) * gapY
        let startY = rect.minY + 36.0 + (rect.height - 36.0 - totalH) * 0.5

        for (i, item) in items.enumerated() {
            let cy = startY + CGFloat(i) * (cellH + gapY)
            let cellRect = CGRect(x: rect.minX + padX, y: cy, width: cellW, height: cellH)
            let tCol = tierAccent(item.node.tier)

            // Subtle dark recessed slot
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.025))
            ctx.fill(cellRect)
            drawCornerBrackets(ctx, rect: cellRect, arm: 8, color: tCol.copy(alpha: 0.65) ?? tCol, width: 1.1)

            drawCGImage(ctx, item.node.iconImage, in: CGRect(x: cellRect.minX + 12, y: cellRect.midY - 34, width: 68, height: 68))

            let nf = NSFont.systemFont(ofSize: 17.5, weight: .bold)
            Draw.text(ctx, ArknightsMusicRenderer.truncate(item.node.name, maxWidth: cellW - 156, font: nf),
                      x: Int(cellRect.minX + 92), y: Int(cellRect.midY - 20), font: nf,
                      color: CGColor(red: 0.95, green: 0.96, blue: 0.98, alpha: 0.96))
            Draw.text(ctx, "REFINED T\(item.node.tier)  ·  \(item.node.id)",
                      x: Int(cellRect.minX + 92), y: Int(cellRect.midY + 6),
                      font: .monospacedSystemFont(ofSize: 10.5, weight: .medium),
                      color: tCol.copy(alpha: 0.85) ?? tCol)

            let qStr = "×\(item.totalCount)"
            let qf = NSFont.monospacedDigitSystemFont(ofSize: 24.0, weight: .heavy)
            let qw = (qStr as NSString).size(withAttributes: [.font: qf]).width
            Draw.text(ctx, qStr, x: Int(cellRect.maxX - qw - 14), y: Int(cellRect.midY - 14),
                      font: qf, color: accent)
        }
    }

    private func drawAnimatedConduit(_ ctx: CGContext, fromX: CGFloat, toX: CGFloat, y: CGFloat,
                                     accent: CGColor, time: Double, reducedMotion: Bool) {
        // Dual parallel 1px industrial pipe rails
        let pipeCol = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.14)
        Draw.line(ctx, from: CGPoint(x: fromX, y: y - 7), to: CGPoint(x: toX, y: y - 7), color: pipeCol, width: 1.0)
        Draw.line(ctx, from: CGPoint(x: fromX, y: y + 7), to: CGPoint(x: toX, y: y + 7), color: pipeCol, width: 1.0)
        Draw.line(ctx, from: CGPoint(x: fromX, y: y), to: CGPoint(x: toX, y: y),
                  color: accent.copy(alpha: 0.30) ?? accent, width: 1.2)

        // Crisp chevron arrow in the middle
        let midX = (fromX + toX) * 0.5
        ctx.saveGState()
        ctx.setStrokeColor(accent.copy(alpha: 0.78) ?? accent)
        ctx.setLineWidth(1.5)
        ctx.move(to: CGPoint(x: midX - 5, y: y - 5))
        ctx.addLine(to: CGPoint(x: midX + 3, y: y))
        ctx.addLine(to: CGPoint(x: midX - 5, y: y + 5))
        ctx.strokePath()
        ctx.restoreGState()

        // Animated luminous synthesis energy packet travelling left -> right along the conduit
        if !reducedMotion {
            let span = max(10.0, toX - fromX)
            let frac = CGFloat((time * 0.85).truncatingRemainder(dividingBy: 1.0))
            let px = fromX + frac * span
            let pulseW: CGFloat = min(26.0, span * 0.35)
            ctx.setFillColor(accent)
            ctx.fill(CGRect(x: max(fromX, px - pulseW * 0.5), y: y - 1.5, width: pulseW, height: 3.0))
        }
    }

    private func drawMasterReactorCore(_ ctx: CGContext, product: ArknightsMaterialAsset.MaterialNode,
                                       inside rect: CGRect, accent: CGColor, phase: Double,
                                       time: Double, reducedMotion: Bool) {
        // Left half of Stage 03: Rotating Precision Gyroscope Chamber housing the bare oversized material
        let coreCX = rect.minX + 168.0
        let coreCY = rect.minY + 206.0

        // Soft core illumination
        let cs = CGColorSpaceCreateDeviceRGB()
        if let glow = CGGradient(
            colorsSpace: cs,
            colors: [accent.copy(alpha: 0.24) ?? accent, accent.copy(alpha: 0.0) ?? accent] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawRadialGradient(glow, startCenter: CGPoint(x: coreCX, y: coreCY), startRadius: 10,
                                   endCenter: CGPoint(x: coreCX, y: coreCY), endRadius: 138, options: [])
        }

        // Precision crosshair ticks
        let tickCol = CGColor(red: 1, green: 1, blue: 1, alpha: 0.12)
        Draw.line(ctx, from: CGPoint(x: coreCX - 134, y: coreCY), to: CGPoint(x: coreCX - 114, y: coreCY), color: tickCol, width: 1.0)
        Draw.line(ctx, from: CGPoint(x: coreCX + 114, y: coreCY), to: CGPoint(x: coreCX + 134, y: coreCY), color: tickCol, width: 1.0)
        Draw.line(ctx, from: CGPoint(x: coreCX, y: coreCY - 134), to: CGPoint(x: coreCX, y: coreCY - 114), color: tickCol, width: 1.0)
        Draw.line(ctx, from: CGPoint(x: coreCX, y: coreCY + 114), to: CGPoint(x: coreCX, y: coreCY + 134), color: tickCol, width: 1.0)

        // Outer rotating dashed synthesis ring
        ctx.saveGState()
        ctx.translateBy(x: coreCX, y: coreCY)
        if !reducedMotion { ctx.rotate(by: CGFloat(time * 0.22)) }
        ctx.setStrokeColor(accent.copy(alpha: 0.45) ?? accent)
        ctx.setLineWidth(1.2)
        ctx.setLineDash(phase: 0, lengths: [10, 6, 3, 6])
        ctx.addEllipse(in: CGRect(x: -116, y: -116, width: 232, height: 232))
        ctx.strokePath()
        ctx.restoreGState()

        // Inner counter-rotating arc ring
        ctx.saveGState()
        ctx.translateBy(x: coreCX, y: coreCY)
        if !reducedMotion { ctx.rotate(by: CGFloat(-time * 0.35)) }
        ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22))
        ctx.setLineWidth(1.5)
        ctx.addArc(center: .zero, radius: 98, startAngle: 0.2, endAngle: 1.4, clockwise: false)
        ctx.strokePath()
        ctx.addArc(center: .zero, radius: 98, startAngle: .pi + 0.2, endAngle: .pi + 1.4, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()

        // Oversized levitating master product icon
        let bobY: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 1.6)) * 4.0
        let iconSide: CGFloat = 176.0
        drawCGImage(ctx, product.iconImage, in: CGRect(
            x: coreCX - iconSide * 0.5, y: coreCY - iconSide * 0.5 + bobY,
            width: iconSide, height: iconSide
        ))

        // Right half of Stage 03: Crisp Industrial Spec Sheet
        let tx = Int(rect.minX + 336.0)
        let textW = max(240.0, rect.maxX - CGFloat(tx) - 26.0)

        Draw.text(ctx, "TIER \(product.tier)  //  \(product.category)",
                  x: tx, y: Int(rect.minY + 56),
                  font: .monospacedSystemFont(ofSize: 11.5, weight: .bold), color: accent)

        let nameFont = NSFont.systemFont(ofSize: 34.0, weight: .heavy)
        Draw.text(ctx, ArknightsMusicRenderer.truncate(product.name, maxWidth: textW, font: nameFont),
                  x: tx, y: Int(rect.minY + 80), font: nameFont,
                  color: CGColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 0.98))

        Draw.line(ctx, from: CGPoint(x: CGFloat(tx), y: rect.minY + 130),
                  to: CGPoint(x: CGFloat(tx) + 110, y: rect.minY + 130),
                  color: accent, width: 1.5)

        // Workshop synthesis telemetry line
        let costLine = "SYNTHESIS COST:  LMD \(product.workshopCostGold)   ·   MOOD -\(product.moodCost)   ·   ID-\(product.id)"
        Draw.text(ctx, ArknightsMusicRenderer.truncate(costLine, maxWidth: textW, font: .monospacedSystemFont(ofSize: 11.0, weight: .medium)),
                  x: tx, y: Int(rect.minY + 144),
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .medium),
                  color: CGColor(red: 0.72, green: 0.76, blue: 0.82, alpha: 0.86))

        let usageFont = NSFont.systemFont(ofSize: 14.0, weight: .medium)
        let usageLines = wrapText(product.usage, maxWidth: textW, font: usageFont, maxLines: 3)
        for (i, line) in usageLines.enumerated() {
            Draw.text(ctx, line, x: tx, y: Int(rect.minY + 174) + i * 22, font: usageFont,
                      color: CGColor(red: 0.88, green: 0.90, blue: 0.94, alpha: 0.92))
        }

        // Subtle divider + lore quote
        let loreY = Int(rect.minY + 258)
        Draw.line(ctx, from: CGPoint(x: CGFloat(tx), y: CGFloat(loreY - 10)),
                  to: CGPoint(x: CGFloat(tx) + textW, y: CGFloat(loreY - 10)),
                  color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.08), width: 1.0)
        let loreFont = serifFont(size: 13.0, weight: .regular)
        let loreLines = wrapText(product.description, maxWidth: textW, font: loreFont, maxLines: 3)
        for (i, line) in loreLines.enumerated() {
            Draw.text(ctx, line, x: tx, y: loreY + i * 22, font: loreFont,
                      color: CGColor(red: 0.60, green: 0.64, blue: 0.70, alpha: 0.80))
        }

        // Bottom synthesis cycle progress bar
        let barY = rect.maxY - 22.0
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.08))
        ctx.fill(CGRect(x: CGFloat(tx), y: barY, width: textW, height: 3))
        ctx.setFillColor(accent)
        ctx.fill(CGRect(x: CGFloat(tx), y: barY, width: textW * CGFloat(phase), height: 3))
    }

    // MARK: - 2. Mode 2: Showroom Specimen Matrix (Zero Filled Cards)

    private func drawSpecimenMatrix(_ ctx: CGContext, materials: [ArknightsMaterialAsset.MaterialNode],
                                    dt: Double, time: Double, reducedMotion: Bool) {
        let cellW: CGFloat = 248.0
        let cellH: CGFloat = 184.0
        let gapX: CGFloat = 18.0
        let gapY: CGFloat = 18.0
        let pitchX = Double(cellW + gapX)
        let totalCols = max(1, (materials.count + 1) / 2)
        let totalCycle = pitchX * Double(totalCols)

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if totalCols > 7 && speed > 0.1 {
            scrollOffsetPx = (scrollOffsetPx + dt * speed).truncatingRemainder(dividingBy: totalCycle)
        } else {
            scrollOffsetPx = 0.0
        }

        let firstCol = Int(floor(scrollOffsetPx / pitchX))
        let subOffset = scrollOffsetPx - Double(firstCol) * pitchX
        let headItem = materials[(firstCol * 2) % materials.count]
        drawDraftingBackdrop(ctx, product: headItem, index: (firstCol * 2) % materials.count + 1,
                             total: materials.count, accent: tierAccent(headItem.tier))

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 52, y: 58, width: 1816, height: 398))

        for slot in 0..<9 {
            let colIdx = (firstCol + slot) % totalCols
            let drawX = CGFloat(56.0 + Double(slot) * pitchX - subOffset)
            if drawX > 1880 || drawX + cellW < 20 { continue }

            for row in 0..<2 {
                let idx = (colIdx * 2 + row) % materials.count
                let item = materials[idx]
                let tierCol = tierAccent(item.tier)
                let drawY = 64.0 + CGFloat(row) * (cellH + gapY)
                let rect = CGRect(x: drawX, y: drawY, width: cellW, height: cellH)

                drawCornerBrackets(ctx, rect: rect, arm: 7, color: tierCol.copy(alpha: 0.36) ?? tierCol, width: 0.9)
                Draw.text(ctx, String(format: "%02d", idx + 1), x: Int(rect.minX + 10), y: Int(rect.minY + 8),
                          font: .monospacedDigitSystemFont(ofSize: 11.0, weight: .regular),
                          color: CGColor(red: 0.62, green: 0.65, blue: 0.70, alpha: 0.50))

                drawCGImage(ctx, item.iconImage, in: CGRect(x: rect.midX - 52, y: rect.minY + 24, width: 104, height: 104))

                let nf = NSFont.systemFont(ofSize: 14.5, weight: .semibold)
                Draw.centeredText(ctx, ArknightsMusicRenderer.truncate(item.name, maxWidth: cellW - 20, font: nf),
                                  cx: Int(rect.midX), y: Int(rect.maxY - 40), font: nf,
                                  color: CGColor(red: 0.92, green: 0.94, blue: 0.96, alpha: 0.94))
                Draw.centeredText(ctx, "T\(item.tier) · \(item.id)",
                                  cx: Int(rect.midX), y: Int(rect.maxY - 20),
                                  font: .monospacedSystemFont(ofSize: 10.0, weight: .medium),
                                  color: tierCol.copy(alpha: 0.80) ?? tierCol)
            }
        }
        ctx.restoreGState()
    }

    // MARK: - Backdrop & Helpers

    private func drawDraftingBackdrop(_ ctx: CGContext, product: ArknightsMaterialAsset.MaterialNode,
                                      index: Int, total: Int, accent: CGColor) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        ctx.setFillColor(CGColor(red: 0.028, green: 0.032, blue: 0.038, alpha: 1.0))
        ctx.fill(fullRect)

        // Subtle 1px drafting grid (64px pitch)
        ctx.saveGState()
        ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.032))
        ctx.setLineWidth(1.0)
        for gx in stride(from: 64.0, to: 1920.0, by: 64.0) {
            ctx.move(to: CGPoint(x: gx, y: 0)); ctx.addLine(to: CGPoint(x: gx, y: 480))
        }
        for gy in stride(from: 64.0, to: 480.0, by: 64.0) {
            ctx.move(to: CGPoint(x: 0, y: gy)); ctx.addLine(to: CGPoint(x: 1920, y: gy))
        }
        ctx.strokePath()
        ctx.restoreGState()

        // Crisp top architectural header rule
        Draw.line(ctx, from: CGPoint(x: 56, y: 40), to: CGPoint(x: 1864, y: 40),
                  color: CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.10), width: 1.0)
        ctx.setFillColor(accent)
        ctx.fill(CGRect(x: 56, y: 39, width: 42, height: 2))

        Draw.text(ctx, "RHODES ISLAND WORKSHOP  //  工业合成加工反应舱",
                  x: 56, y: 16,
                  font: .monospacedSystemFont(ofSize: 11.5, weight: .medium),
                  color: CGColor(red: 0.72, green: 0.75, blue: 0.80, alpha: 0.78))

        let serialStr = String(format: "FORMULA  %02d / %02d", index, total)
        let sf = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        let sw = (serialStr as NSString).size(withAttributes: [.font: sf]).width
        Draw.text(ctx, serialStr, x: Int(1864.0 - sw), y: 16, font: sf, color: accent)
    }

    private func tierAccent(_ tier: Int) -> CGColor {
        switch tier {
        case 5:  return CGColor(red: 0.90, green: 0.72, blue: 0.34, alpha: 0.95)
        case 4:  return CGColor(red: 0.74, green: 0.58, blue: 0.94, alpha: 0.95)
        default: return CGColor(red: 0.32, green: 0.78, blue: 0.96, alpha: 0.95)
        }
    }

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
