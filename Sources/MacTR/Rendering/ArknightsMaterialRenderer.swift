// ArknightsMaterialRenderer.swift — 1920 × 480 Official Arknights Industrial Engineering Schematic (罗德岛极简工业材料图纸)
//
// Redesigned around Hypergryph's restrained industrial graphic design (zero glowing rounded boxes):
//   · Matte obsidian drafting board with ultra-fine 1px architectural coordinate lines & crosshair ticks
//   · Mode 1 (`.synthesisBlueprint`):
//       - Left Specimen Stage (`x: 56 .. 580`): oversized bare 240×240 material icon inside crisp 1px L-brackets,
//         subtle tier color accent bar, oversized title, monospace ID & concise usage/description
//       - Right Orthogonal Synthesis Schematic (`x: 630 .. 1864`): clean 1px right-angle CAD tree
//         (`DIRECT SYNTHESIS` → `BASE RAW MATERIALS`) with bare icons + crisp `×N` counts, zero colored pills
//   · Mode 2 (`.curioGrid`): Showroom-style 2-row × 7-column pure 1px L-bracketed material specimen matrix
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class ArknightsMaterialRenderer {
    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case synthesisBlueprint = "极简工业合成图纸 (左侧大图特写 + 右侧1px正交树)"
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
            drawIndustrialSchematic(ctx, materials: activeMaterials, dt: dt, time: time, reducedMotion: reducedMotion)
        } else {
            drawSpecimenMatrix(ctx, materials: activeMaterials, dt: dt, time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - 1. Mode 1: Minimalist Industrial Engineering Schematic

    private func drawIndustrialSchematic(_ ctx: CGContext, materials: [ArknightsMaterialAsset.MaterialNode],
                                         dt: Double, time: Double, reducedMotion: Bool) {
        let craftable = materials.filter { !$0.directIngredients.isEmpty }
        let items = craftable.isEmpty ? materials : craftable

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        let prevIdx = Int(floor(cycleCursor))
        if items.count > 1 && speed > 0.1 {
            let nextCursor = cycleCursor + dt * (speed / 200.0)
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

        // Left Specimen Stage (`x: 56 .. 640`)
        let boxRect = CGRect(x: 56, y: 74, width: 256, height: 256)
        drawCornerBrackets(ctx, rect: boxRect, arm: 14, color: accent.copy(alpha: 0.72) ?? accent, width: 1.2)

        // Subtle engineering crosshair behind specimen
        let crossCol = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.07)
        Draw.line(ctx, from: CGPoint(x: boxRect.minX + 18, y: boxRect.midY), to: CGPoint(x: boxRect.maxX - 18, y: boxRect.midY), color: crossCol, width: 1.0)
        Draw.line(ctx, from: CGPoint(x: boxRect.midX, y: boxRect.minY + 18), to: CGPoint(x: boxRect.midX, y: boxRect.maxY - 18), color: crossCol, width: 1.0)

        // Subtle radial sheen behind bare icon
        let cs = CGColorSpaceCreateDeviceRGB()
        if let glow = CGGradient(
            colorsSpace: cs,
            colors: [accent.copy(alpha: 0.18) ?? accent, accent.copy(alpha: 0.0) ?? accent] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawRadialGradient(glow,
                                   startCenter: CGPoint(x: boxRect.midX, y: boxRect.midY),
                                   startRadius: 12,
                                   endCenter: CGPoint(x: boxRect.midX, y: boxRect.midY),
                                   endRadius: 125, options: [])
        }

        // Top-left ID inside stage
        Draw.text(ctx, "T\(product.tier) // \(product.id)",
                  x: Int(boxRect.minX + 10), y: Int(boxRect.minY + 8),
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .semibold),
                  color: accent)

        // Bare oversized material icon
        let bobY: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 1.4)) * 3.0
        let iconSide: CGFloat = 196.0
        drawCGImage(ctx, product.iconImage, in: CGRect(
            x: boxRect.midX - iconSide * 0.5,
            y: boxRect.midY - iconSide * 0.5 + bobY,
            width: iconSide, height: iconSide
        ))

        // Progress hairline along bottom of specimen box
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.08))
        ctx.fill(CGRect(x: boxRect.minX, y: boxRect.maxY - 2, width: boxRect.width, height: 2))
        ctx.setFillColor(accent)
        ctx.fill(CGRect(x: boxRect.minX, y: boxRect.maxY - 2, width: boxRect.width * CGFloat(phase), height: 2))

        // Typography beside specimen (`x: 342 .. 740`)
        let tx = 342
        let textW: CGFloat = 390.0
        Draw.text(ctx, product.category.uppercased(), x: tx, y: 78,
                  font: .monospacedSystemFont(ofSize: 11.5, weight: .semibold), color: accent)

        let nameFont = NSFont.systemFont(ofSize: 34.0, weight: .heavy)
        Draw.text(ctx, ArknightsMusicRenderer.truncate(product.name, maxWidth: textW, font: nameFont),
                  x: tx, y: 104, font: nameFont,
                  color: CGColor(red: 0.96, green: 0.97, blue: 0.98, alpha: 0.98))

        Draw.line(ctx, from: CGPoint(x: CGFloat(tx), y: 156), to: CGPoint(x: CGFloat(tx) + 96, y: 156),
                  color: accent, width: 1.5)

        // Workshop cost telemetry (minimal monospace line)
        let costLine = "LMD \(product.workshopCostGold)   ·   MOOD -\(product.moodCost)"
        Draw.text(ctx, costLine, x: tx, y: 170,
                  font: .monospacedSystemFont(ofSize: 12.0, weight: .medium),
                  color: CGColor(red: 0.72, green: 0.75, blue: 0.80, alpha: 0.84))

        // Clean usage lines
        let usageFont = NSFont.systemFont(ofSize: 13.5, weight: .medium)
        let usageLines = wrapText(product.usage, maxWidth: textW, font: usageFont, maxLines: 4)
        for (i, line) in usageLines.enumerated() {
            Draw.text(ctx, line, x: tx, y: 204 + i * 22, font: usageFont,
                      color: CGColor(red: 0.86, green: 0.88, blue: 0.92, alpha: 0.90))
        }

        // Bottom lore across left section (`x: 56 .. 730`)
        Draw.line(ctx, from: CGPoint(x: 56, y: 356), to: CGPoint(x: 730, y: 356),
                  color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.08), width: 1.0)
        let loreFont = serifFont(size: 13.0, weight: .regular)
        let loreLines = wrapText(product.description, maxWidth: 674.0, font: loreFont, maxLines: 3)
        for (i, line) in loreLines.enumerated() {
            Draw.text(ctx, line, x: 56, y: 372 + i * 23, font: loreFont,
                      color: CGColor(red: 0.60, green: 0.63, blue: 0.68, alpha: 0.78))
        }

        // Vertical architectural divider (`x = 768`)
        Draw.line(ctx, from: CGPoint(x: 768, y: 66), to: CGPoint(x: 768, y: 448),
                  color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.09), width: 1.0)

        // Right Side: Orthogonal Synthesis Schematic (`x: 806 .. 1864`)
        drawOrthogonalSynthesisTree(ctx, product: product, accent: accent)
    }

    private func drawOrthogonalSynthesisTree(_ ctx: CGContext, product: ArknightsMaterialAsset.MaterialNode, accent: CGColor) {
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

        // Column headers
        Draw.text(ctx, "STAGE 01 // DIRECT COMPONENTS (直接配方)", x: 806, y: 74,
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .semibold),
                  color: CGColor(red: 0.68, green: 0.72, blue: 0.78, alpha: 0.76))

        if hasTwoStages {
            Draw.text(ctx, "STAGE 02 // BASE RAW MATERIALS (底层原料总计)", x: 1356, y: 74,
                      font: .monospacedSystemFont(ofSize: 11.0, weight: .semibold),
                      color: CGColor(red: 0.68, green: 0.72, blue: 0.78, alpha: 0.76))
        }

        // Draw Direct Ingredients column (`x: 806 .. 1270`)
        let col1X: CGFloat = 806.0
        let col1W: CGFloat = hasTwoStages ? 450.0 : 960.0
        let directCount = max(1, directNodes.count)
        let rowSpacing = min(116.0, 332.0 / CGFloat(directCount))
        let startY = 264.0 - CGFloat(directCount - 1) * rowSpacing * 0.5

        let wireCol = CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.16)
        let busX: CGFloat = col1X + col1W + 38.0

        var rowCentersY: [CGFloat] = []
        for (i, item) in directNodes.enumerated() {
            let cy = startY + CGFloat(i) * rowSpacing
            rowCentersY.append(cy)
            let tierCol = tierAccent(item.node.tier)
            let cellRect = CGRect(x: col1X, y: cy - 42, width: col1W, height: 84)

            // Pure 1px corner brackets, zero filled card
            drawCornerBrackets(ctx, rect: cellRect, arm: 8, color: tierCol.copy(alpha: 0.52) ?? tierCol, width: 1.0)

            // Bare icon
            drawCGImage(ctx, item.node.iconImage, in: CGRect(x: cellRect.minX + 12, y: cellRect.midY - 34, width: 68, height: 68))

            // Name + tier tag
            let nameFont = NSFont.systemFont(ofSize: 18.0, weight: .bold)
            Draw.text(ctx, ArknightsMusicRenderer.truncate(item.node.name, maxWidth: col1W - 170, font: nameFont),
                      x: Int(cellRect.minX + 94), y: Int(cellRect.minY + 18), font: nameFont,
                      color: CGColor(red: 0.94, green: 0.96, blue: 0.98, alpha: 0.96))
            Draw.text(ctx, "TIER \(item.node.tier)  //  ID-\(item.node.id)",
                      x: Int(cellRect.minX + 94), y: Int(cellRect.minY + 46),
                      font: .monospacedSystemFont(ofSize: 10.5, weight: .medium),
                      color: tierCol.copy(alpha: 0.85) ?? tierCol)

            // Crisp monospace quantity at right
            let qtyStr = "×\(item.totalCount)"
            let qtyFont = NSFont.monospacedDigitSystemFont(ofSize: 26.0, weight: .heavy)
            let qw = (qtyStr as NSString).size(withAttributes: [.font: qtyFont]).width
            Draw.text(ctx, qtyStr, x: Int(cellRect.maxX - qw - 18), y: Int(cellRect.midY - 16),
                      font: qtyFont, color: accent)

            // Orthogonal CAD leader line to bus
            if hasTwoStages {
                Draw.line(ctx, from: CGPoint(x: cellRect.maxX, y: cy), to: CGPoint(x: busX, y: cy), color: wireCol, width: 1.0)
            }
        }

        // Draw Orthogonal Bus + Stage 02 Raw Materials Grid (`x: 1356 .. 1864`)
        if hasTwoStages {
            if let minY = rowCentersY.min(), let maxY = rowCentersY.max() {
                Draw.line(ctx, from: CGPoint(x: busX, y: minY), to: CGPoint(x: busX, y: maxY), color: wireCol, width: 1.0)
                let midBusY = (minY + maxY) * 0.5
                Draw.line(ctx, from: CGPoint(x: busX, y: midBusY), to: CGPoint(x: 1350, y: midBusY), color: accent.copy(alpha: 0.55) ?? accent, width: 1.2)
            }

            let rawCols = 2
            let rCellW: CGFloat = 244.0
            let rCellH: CGFloat = 82.0
            let rGapX: CGFloat = 18.0
            let rGapY: CGFloat = 14.0
            let maxShow = min(8, rawList.count)
            let rowsUsed = (maxShow + 1) / 2
            let gridH = CGFloat(rowsUsed) * rCellH + CGFloat(max(0, rowsUsed - 1)) * rGapY
            let gridTopY = 264.0 - gridH * 0.5

            for i in 0..<maxShow {
                let item = rawList[i]
                let col = i % rawCols
                let row = i / rawCols
                let rx = 1356.0 + CGFloat(col) * (rCellW + rGapX)
                let ry = gridTopY + CGFloat(row) * (rCellH + rGapY)
                let rect = CGRect(x: rx, y: ry, width: rCellW, height: rCellH)
                let tierCol = tierAccent(item.node.tier)

                drawCornerBrackets(ctx, rect: rect, arm: 6, color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.18), width: 0.9)
                drawCGImage(ctx, item.node.iconImage, in: CGRect(x: rect.minX + 10, y: rect.midY - 27, width: 54, height: 54))

                let nf = NSFont.systemFont(ofSize: 14.0, weight: .semibold)
                Draw.text(ctx, ArknightsMusicRenderer.truncate(item.node.name, maxWidth: 118, font: nf),
                          x: Int(rect.minX + 74), y: Int(rect.minY + 18), font: nf,
                          color: CGColor(red: 0.90, green: 0.92, blue: 0.95, alpha: 0.92))
                Draw.text(ctx, "T\(item.node.tier)", x: Int(rect.minX + 74), y: Int(rect.minY + 42),
                          font: .monospacedSystemFont(ofSize: 10.5, weight: .medium), color: tierCol)

                let qStr = "×\(item.totalCount)"
                let qf = NSFont.monospacedDigitSystemFont(ofSize: 20.0, weight: .bold)
                let qw = (qStr as NSString).size(withAttributes: [.font: qf]).width
                Draw.text(ctx, qStr, x: Int(rect.maxX - qw - 12), y: Int(rect.midY - 12),
                          font: qf, color: CGColor(red: 0.92, green: 0.94, blue: 0.96, alpha: 0.94))
            }
        }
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
        ctx.setFillColor(CGColor(red: 0.030, green: 0.034, blue: 0.040, alpha: 1.0))
        ctx.fill(fullRect)

        // Subtle 1px drafting grid (64px pitch, very faint)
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

        // Giant low-contrast watermark tier mark
        Draw.text(ctx, "T\(product.tier)", x: 1620, y: 240,
                  font: .systemFont(ofSize: 220, weight: .black),
                  color: CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.025))

        // Crisp top architectural header rule
        Draw.line(ctx, from: CGPoint(x: 56, y: 40), to: CGPoint(x: 1864, y: 40),
                  color: CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.10), width: 1.0)
        ctx.setFillColor(accent)
        ctx.fill(CGRect(x: 56, y: 39, width: 42, height: 2))

        Draw.text(ctx, "ENGINEERING WORKSHOP  //  罗德岛材料合成图纸",
                  x: 56, y: 16,
                  font: .monospacedSystemFont(ofSize: 11.5, weight: .medium),
                  color: CGColor(red: 0.72, green: 0.75, blue: 0.80, alpha: 0.78))

        let serialStr = String(format: "%02d / %02d", index, total)
        Draw.text(ctx, serialStr, x: 1806, y: 16,
                  font: .monospacedDigitSystemFont(ofSize: 12.0, weight: .semibold),
                  color: accent)
    }

    private func tierAccent(_ tier: Int) -> CGColor {
        switch tier {
        case 5:  return CGColor(red: 0.90, green: 0.72, blue: 0.34, alpha: 0.95)
        case 4:  return CGColor(red: 0.72, green: 0.58, blue: 0.92, alpha: 0.95)
        default: return CGColor(red: 0.30, green: 0.76, blue: 0.96, alpha: 0.95)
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
