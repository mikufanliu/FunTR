/**
 * ArknightsEnemyRenderer.swift — 1920 × 480 Rhodes Island Red-Gate Boss Intelligence Dossier Renderer (罗德岛敌方领袖红门威胁档案)
 *
 * Authentic Arknights "Red Enemy Gate (敌方红门)" & PRTS Threat Dossier UI:
 *   - Dark crimson & obsidian Rhodes Island Intelligence Terminal backdrop (`PRTS // HOSTILE LEADER THREAT DOSSIER`)
 *     with red-gate warning chevrons, hexagonal tactical grid, and official UI theme backdrop (`rogue_4` / `rhodes_night`) blended underneath.
 *   - Mode 1 (`.bossSpotlight`):
 *     Left Red-Gate Boss Command Dossier (`x: 20 .. 720, y: 14 .. 466`) auto-advancing every ~5.5s with glowing Red Enemy Gate Frame,
 *     animated crimson hazard scanline, `164×164` Boss Portrait, `[indexCode]` badge, Boss Name, Attack Type pill,
 *     Authentic 4-Stat Diamond Radar Hex & Grade Matrix (`生命` / `攻击` / `防御` / `法抗`), Boss Mechanics (`abilityText`) and Lore (`description`).
 *     Right Scrolling Boss Dossier Grid (`x: 740 .. 1904, y: 14 .. 466`) with two-row horizontal scrolling gallery of Boss Dossier Cards (`368×216` each).
 *   - Mode 2 (`.dossierWall`):
 *     Full-width `1920×480` two-row scrolling Boss Dossier Wall (`5 columns × 2 rows` visible at once).
 *
 * @author liuyuxiang
 */

import AppKit
import CoreGraphics
import Foundation

final class ArknightsEnemyRenderer {
    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case bossSpotlight = "红门领袖威胁聚焦台 + 敌方档案矩阵 (左主BOSS全息六维 ➔ 右双排档案)"
        case dossierWall   = "罗德岛敌方领袖红门档案墙 (双排48位BOSS六维图鉴)"

        var id: String { rawValue }
    }

    private var scrollOffsetPx: Double = 0.0
    private var lastRenderTime: Double = 0.0
    private var lastSpotlightIdx: Int = -1
    private(set) var completedUnitCount: Int = 0

    static var layoutMode: LayoutMode {
        get {
            let raw = UserDefaults.standard.string(forKey: "arknightsEnemyLayoutMode") ?? LayoutMode.bossSpotlight.rawValue
            return LayoutMode(rawValue: raw) ?? .bossSpotlight
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "arknightsEnemyLayoutMode")
        }
    }

    static var scrollSpeedPtsPerSec: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsEnemyScrollSpeed") == nil {
                return 32.0
            }
            return UserDefaults.standard.double(forKey: "arknightsEnemyScrollSpeed")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsEnemyScrollSpeed")
        }
    }

    static var enabledEnemyIDs: Set<String> {
        get {
            guard let arr = UserDefaults.standard.stringArray(forKey: "arknightsEnabledEnemies"),
                  !arr.isEmpty else {
                return Set(ArknightsEnemyAsset.bosses.map(\.id))
            }
            return Set(arr)
        }
        set {
            UserDefaults.standard.set(Array(newValue).sorted(), forKey: "arknightsEnabledEnemies")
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

        let enabledSet = Self.enabledEnemyIDs
        let filtered = ArknightsEnemyAsset.bosses.filter { boss in
            return enabledSet.contains(boss.id)
        }
        var activeBosses = filtered.isEmpty ? ArknightsEnemyAsset.bosses : filtered
        if activeBosses.count % 2 != 0, let first = activeBosses.first {
            activeBosses.append(first)
        }

        let colW: CGFloat = 368.0
        let cardH: CGFloat = 216.0
        let gapX: CGFloat = 14.0
        let pitch = Double(colW + gapX)
        let totalCols = max(1, activeBosses.count / 2)
        let totalCycle = pitch * Double(totalCols)

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if totalCols > 3 && speed > 0.1 {
            scrollOffsetPx = (scrollOffsetPx + dt * speed).truncatingRemainder(dividingBy: totalCycle)
        } else if totalCols <= 3 {
            scrollOffsetPx = 0.0
        }

        let firstCol = Int(floor(scrollOffsetPx / pitch))
        let subOffset = scrollOffsetPx - Double(firstCol) * pitch

        let spotlightCycleSec: Double = 5.5
        let spotlightIdx: Int
        let spotlightPhase: Double
        if activeBosses.isEmpty {
            spotlightIdx = 0
            spotlightPhase = 0.0
        } else {
            let totalPhase = max(0.0, time) / spotlightCycleSec
            spotlightIdx = Int(floor(totalPhase)) % activeBosses.count
            spotlightPhase = totalPhase - floor(totalPhase)
            if lastSpotlightIdx >= 0 && spotlightIdx != lastSpotlightIdx {
                completedUnitCount += 1
            }
            lastSpotlightIdx = spotlightIdx
        }

        drawRedGateTerminalBackdrop(ctx, spotlightIndex: spotlightIdx, time: time, reducedMotion: reducedMotion)

        switch Self.layoutMode {
        case .bossSpotlight:
            let spotlightBoss = activeBosses[spotlightIdx]
            let leftRect = CGRect(x: 20, y: 14, width: 700, height: 452)
            drawSpotlightBossCommandDossier(
                ctx,
                boss: spotlightBoss,
                rect: leftRect,
                bossIndex: spotlightIdx,
                totalBosses: activeBosses.count,
                cyclePhase: spotlightPhase,
                time: time,
                reducedMotion: reducedMotion
            )

            let rightClipRect = CGRect(x: 740, y: 12, width: 1164, height: 456)
            ctx.saveGState()
            ctx.clip(to: rightClipRect)
            let rightStartX: Double = 740.0
            for slot in 0..<5 {
                let colIdx = (firstCol + slot) % totalCols
                let drawX = CGFloat(rightStartX + Double(slot) * pitch - subOffset)
                if drawX > 1916 || drawX + colW < 720 {
                    continue
                }
                let topBoss = activeBosses[(colIdx * 2) % activeBosses.count]
                let botBoss = activeBosses[(colIdx * 2 + 1) % activeBosses.count]
                let topRect = CGRect(x: drawX, y: 14, width: colW, height: cardH)
                let botRect = CGRect(x: drawX, y: 250, width: colW, height: cardH)
                drawBossDossierCard(
                    ctx,
                    boss: topBoss,
                    rect: topRect,
                    index: colIdx * 2,
                    isSpotlighted: topBoss.id == spotlightBoss.id,
                    time: time,
                    reducedMotion: reducedMotion
                )
                drawBossDossierCard(
                    ctx,
                    boss: botBoss,
                    rect: botRect,
                    index: colIdx * 2 + 1,
                    isSpotlighted: botBoss.id == spotlightBoss.id,
                    time: time,
                    reducedMotion: reducedMotion
                )
            }
            ctx.restoreGState()

        case .dossierWall:
            ctx.saveGState()
            ctx.clip(to: CGRect(x: 12, y: 10, width: 1896, height: 460))
            let leftMargin: Double = 16.0
            for slot in 0..<7 {
                let colIdx = (firstCol + slot) % totalCols
                let drawX = CGFloat(leftMargin + Double(slot) * pitch - subOffset)
                if drawX > 1930 || drawX + colW < -20 {
                    continue
                }
                let topBoss = activeBosses[(colIdx * 2) % activeBosses.count]
                let botBoss = activeBosses[(colIdx * 2 + 1) % activeBosses.count]
                let topRect = CGRect(x: drawX, y: 14, width: colW, height: cardH)
                let botRect = CGRect(x: drawX, y: 250, width: colW, height: cardH)
                drawBossDossierCard(
                    ctx,
                    boss: topBoss,
                    rect: topRect,
                    index: colIdx * 2,
                    isSpotlighted: false,
                    time: time,
                    reducedMotion: reducedMotion
                )
                drawBossDossierCard(
                    ctx,
                    boss: botBoss,
                    rect: botRect,
                    index: colIdx * 2 + 1,
                    isSpotlighted: false,
                    time: time,
                    reducedMotion: reducedMotion
                )
            }
            ctx.restoreGState()
        }
    }

    // MARK: - 1. Dark Crimson & Obsidian Rhodes Island Red-Gate Terminal Backdrop

    private func drawRedGateTerminalBackdrop(_ ctx: CGContext, spotlightIndex: Int, time: Double, reducedMotion: Bool) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        let useRogue4 = (spotlightIndex % 2 == 0)
        let bgImg = useRogue4 ? ArknightsEnemyAsset.rogue4BackdropImage : ArknightsEnemyAsset.rhodesNightBackdropImage
        drawCGImage(ctx, bgImg, in: fullRect)

        // Deep crimson-obsidian tactical terminal wash over the official UI backdrop
        let topWash = CGColor(red: 0.08, green: 0.02, blue: 0.03, alpha: 0.78)
        let midWash = CGColor(red: 0.04, green: 0.02, blue: 0.03, alpha: 0.68)
        let botWash = CGColor(red: 0.09, green: 0.02, blue: 0.04, alpha: 0.84)
        if let grad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [topWash, midWash, botWash] as CFArray,
            locations: [0.0, 0.5, 1.0]
        ) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: 0, y: 480),
                options: []
            )
        }

        // Subtle hexagonal / diamond tactical grid lines across the backdrop
        ctx.saveGState()
        ctx.setStrokeColor(CGColor(red: 0.88, green: 0.16, blue: 0.20, alpha: 0.08))
        ctx.setLineWidth(1.0)
        var gx: CGFloat = 0.0
        while gx <= 1920.0 {
            ctx.move(to: CGPoint(x: gx, y: 0))
            ctx.addLine(to: CGPoint(x: gx, y: 480))
            gx += 64.0
        }
        var gy: CGFloat = 0.0
        while gy <= 480.0 {
            ctx.move(to: CGPoint(x: 0, y: gy))
            ctx.addLine(to: CGPoint(x: 1920, y: gy))
            gy += 64.0
        }
        ctx.strokePath()
        ctx.restoreGState()

        // Red-Gate warning chevrons along top & bottom edges
        let chevronShift = reducedMotion ? 0.0 : CGFloat((time * 24.0).truncatingRemainder(dividingBy: 36.0))
        ctx.saveGState()
        ctx.setFillColor(CGColor(red: 0.92, green: 0.14, blue: 0.18, alpha: 0.15))
        var cx: CGFloat = -36.0 + chevronShift
        while cx < 1940.0 {
            let pTop = CGMutablePath()
            pTop.move(to: CGPoint(x: cx, y: 0))
            pTop.addLine(to: CGPoint(x: cx + 18, y: 0))
            pTop.addLine(to: CGPoint(x: cx + 10, y: 6))
            pTop.addLine(to: CGPoint(x: cx - 8, y: 6))
            pTop.closeSubpath()
            ctx.addPath(pTop)

            let pBot = CGMutablePath()
            pBot.move(to: CGPoint(x: cx, y: 480))
            pBot.addLine(to: CGPoint(x: cx + 18, y: 480))
            pBot.addLine(to: CGPoint(x: cx + 26, y: 474))
            pBot.addLine(to: CGPoint(x: cx + 8, y: 474))
            pBot.closeSubpath()
            ctx.addPath(pBot)
            cx += 36.0
        }
        ctx.fillPath()
        ctx.restoreGState()

        // Horizontal Red-Gate middle divider rail at y = 240 (for right gallery / full wall)
        let railStartX: CGFloat = (Self.layoutMode == .bossSpotlight) ? 740.0 : 14.0
        Draw.line(
            ctx,
            from: CGPoint(x: railStartX, y: 240.0),
            to: CGPoint(x: 1906.0, y: 240.0),
            color: CGColor(red: 0.90, green: 0.18, blue: 0.22, alpha: 0.45),
            width: 1.5
        )
        Draw.line(
            ctx,
            from: CGPoint(x: railStartX, y: 242.0),
            to: CGPoint(x: 1906.0, y: 242.0),
            color: CGColor(red: 0.06, green: 0.02, blue: 0.03, alpha: 0.88),
            width: 1.5
        )

        // Outer crimson-steel intelligence terminal frame
        ctx.setStrokeColor(CGColor(red: 0.88, green: 0.18, blue: 0.22, alpha: 0.62))
        ctx.setLineWidth(1.5)
        ctx.stroke(CGRect(x: 6, y: 6, width: 1908, height: 468))
    }

    // MARK: - 2. Mode 1 Left Panel: Red-Gate Boss Command Dossier (`x: 20 .. 720, y: 14 .. 466`)

    private func drawSpotlightBossCommandDossier(
        _ ctx: CGContext,
        boss: ArknightsEnemyAsset.EnemyBossItem,
        rect: CGRect,
        bossIndex: Int,
        totalBosses: Int,
        cyclePhase: Double,
        time: Double,
        reducedMotion: Bool
    ) {
        let cornerRadius: CGFloat = 12.0
        let panelPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        let crimsonPrimary = CGColor(red: 0.96, green: 0.18, blue: 0.22, alpha: 1.0)
        let crimsonGlow = CGColor(red: 1.00, green: 0.26, blue: 0.28, alpha: 0.45)

        ctx.saveGState()
        ctx.addPath(panelPath)
        ctx.clip()

        // 1. Dark Obsidian-Crimson Command Panel Fill
        let panelTop = CGColor(red: 0.16, green: 0.04, blue: 0.06, alpha: 0.94)
        let panelBot = CGColor(red: 0.06, green: 0.02, blue: 0.04, alpha: 0.96)
        if let grad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [panelTop, panelBot] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: rect.minX, y: rect.minY),
                end: CGPoint(x: rect.maxX, y: rect.maxY),
                options: []
            )
        }

        // 2. Top Red-Gate Header Banner (`PRTS // HOSTILE LEADER THREAT DOSSIER` + `BOSS // RED GATE WARNING`)
        let headerRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 34)
        ctx.setFillColor(CGColor(red: 0.26, green: 0.04, blue: 0.07, alpha: 0.95))
        ctx.fill(headerRect)
        Draw.line(
            ctx,
            from: CGPoint(x: headerRect.minX, y: headerRect.maxY),
            to: CGPoint(x: headerRect.maxX, y: headerRect.maxY),
            color: crimsonPrimary,
            width: 1.6
        )

        // Glowing red-gate diamond emblem in header
        let gateCx = headerRect.minX + 20.0
        let gateCy = headerRect.midY
        drawRedGateEmblem(ctx, center: CGPoint(x: gateCx, y: gateCy), radius: 9.0, time: time, reducedMotion: reducedMotion)

        Draw.text(
            ctx,
            "PRTS // HOSTILE LEADER THREAT DOSSIER",
            x: Int(headerRect.minX + 36),
            y: Int(headerRect.minY + 10),
            font: .monospacedSystemFont(ofSize: 11.0, weight: .bold),
            color: CGColor(red: 1.00, green: 0.78, blue: 0.78, alpha: 0.96)
        )

        let warningBadge = "BOSS // RED GATE WARNING  [\( String(format: "%02d", bossIndex + 1) )/\( String(format: "%02d", totalBosses) )]"
        drawRightAlignedText(
            ctx,
            warningBadge,
            rx: Int(headerRect.maxX - 14),
            y: Int(headerRect.minY + 10),
            font: .monospacedDigitSystemFont(ofSize: 10.5, weight: .bold),
            color: CGColor(red: 1.00, green: 0.42, blue: 0.42, alpha: 1.0)
        )

        // Auto-advance progress bar along bottom of header
        let progW = headerRect.width * CGFloat(max(0.0, min(1.0, cyclePhase)))
        ctx.setFillColor(CGColor(red: 1.00, green: 0.36, blue: 0.28, alpha: 0.85))
        ctx.fill(CGRect(x: headerRect.minX, y: headerRect.maxY - 2.5, width: progW, height: 2.5))

        // 3. Left Red-Gate Portrait Frame (`164×164` Boss Portrait at `x: rect.minX + 16, y: rect.minY + 48`)
        let gateFrameRect = CGRect(x: rect.minX + 16, y: rect.minY + 48, width: 176, height: 176)
        drawRedGatePortraitBox(
            ctx,
            boss: boss,
            frameRect: gateFrameRect,
            portraitSize: 164.0,
            time: time,
            reducedMotion: reducedMotion,
            showScanline: true
        )

        // 4. Top-Center Identity & Designation Header (`x: rect.minX + 204 .. rect.maxX - 16`)
        let infoX = rect.minX + 204.0
        let infoW = rect.maxX - infoX - 16.0

        // Index Code Badge (`[PT]`, `[FNF]`, etc.)
        let idxBadgeText = "[\(boss.indexCode)]"
        let idxFont = NSFont.monospacedSystemFont(ofSize: 13.0, weight: .black)
        let idxTextW = (idxBadgeText as NSString).size(withAttributes: [.font: idxFont]).width
        let idxPillRect = CGRect(x: infoX, y: rect.minY + 48, width: max(48.0, idxTextW + 16.0), height: 24.0)
        let idxPillPath = CGPath(roundedRect: idxPillRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(crimsonPrimary)
        ctx.addPath(idxPillPath)
        ctx.fillPath()
        Draw.centeredText(
            ctx,
            idxBadgeText,
            cx: Int(idxPillRect.midX),
            y: Int(idxPillRect.minY + 4),
            font: idxFont,
            color: CGColor(red: 1.0, green: 0.98, blue: 0.96, alpha: 1.0)
        )

        // Attack Type Pill next to Index Code Badge
        let atkFont = NSFont.systemFont(ofSize: 11.5, weight: .bold)
        let atkTextW = (boss.attackType as NSString).size(withAttributes: [.font: atkFont]).width
        let atkPillRect = CGRect(x: idxPillRect.maxX + 8.0, y: rect.minY + 48, width: atkTextW + 18.0, height: 24.0)
        let atkPillPath = CGPath(roundedRect: atkPillRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        let atkCol = attackTypeColor(boss.attackType)
        ctx.setFillColor(atkCol.copy(alpha: 0.18) ?? atkCol)
        ctx.addPath(atkPillPath)
        ctx.fillPath()
        ctx.setStrokeColor(atkCol.copy(alpha: 0.85) ?? atkCol)
        ctx.setLineWidth(1.2)
        ctx.addPath(atkPillPath)
        ctx.strokePath()
        Draw.centeredText(
            ctx,
            boss.attackType,
            cx: Int(atkPillRect.midX),
            y: Int(atkPillRect.minY + 4),
            font: atkFont,
            color: atkCol
        )

        // Designation Tag on right side of top row
        let desigStr = truncateText(boss.designation, maxWidth: rect.maxX - atkPillRect.maxX - 24.0, font: .systemFont(ofSize: 11.5, weight: .semibold))
        drawRightAlignedText(
            ctx,
            desigStr,
            rx: Int(rect.maxX - 16),
            y: Int(rect.minY + 53),
            font: .systemFont(ofSize: 11.5, weight: .semibold),
            color: CGColor(red: 0.96, green: 0.68, blue: 0.68, alpha: 0.92)
        )

        // Boss Name (`24pt heavy` warm ivory with crimson glow)
        let bossNameFont = NSFont.systemFont(ofSize: 24.0, weight: .heavy)
        let nameStr = truncateText(boss.name, maxWidth: infoW, font: bossNameFont)
        Draw.text(
            ctx,
            nameStr,
            x: Int(infoX),
            y: Int(rect.minY + 78),
            font: bossNameFont,
            color: CGColor(red: 1.00, green: 0.96, blue: 0.92, alpha: 1.0)
        )

        // 5. Authentic 4-Stat Diamond Radar Hex & Grade Matrix (`y: rect.minY + 114 .. 224`)
        let matrixRect = CGRect(x: infoX, y: rect.minY + 112, width: infoW, height: 112)
        drawFourStatRadarAndGradeMatrix(ctx, stats: boss.stats, rect: matrixRect, time: time, reducedMotion: reducedMotion)

        // 6. Full Boss Mechanics (`abilityText`) Tactical Box (`y: rect.minY + 236 .. 354`)
        let mechRect = CGRect(x: rect.minX + 16, y: rect.minY + 236, width: rect.width - 32, height: 118)
        let mechPath = CGPath(roundedRect: mechRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        ctx.setFillColor(CGColor(red: 0.14, green: 0.04, blue: 0.06, alpha: 0.88))
        ctx.addPath(mechPath)
        ctx.fillPath()
        ctx.setStrokeColor(crimsonPrimary.copy(alpha: 0.52) ?? crimsonPrimary)
        ctx.setLineWidth(1.1)
        ctx.addPath(mechPath)
        ctx.strokePath()

        // Left crimson accent bar on mechanics box
        ctx.setFillColor(crimsonPrimary)
        ctx.fill(CGRect(x: mechRect.minX, y: mechRect.minY + 4, width: 3.5, height: mechRect.height - 8))

        Draw.text(
            ctx,
            "◆ 敌方领袖作战机制 // HOSTILE COMBAT MECHANICS",
            x: Int(mechRect.minX + 12),
            y: Int(mechRect.minY + 7),
            font: .systemFont(ofSize: 11.0, weight: .bold),
            color: CGColor(red: 1.00, green: 0.46, blue: 0.44, alpha: 1.0)
        )

        let abilityFont = NSFont.systemFont(ofSize: 12.0, weight: .semibold)
        let abilityLines = wrapText(boss.abilityText, maxWidth: mechRect.width - 24.0, font: abilityFont, maxLines: 5)
        for (idx, line) in abilityLines.enumerated() {
            Draw.text(
                ctx,
                line,
                x: Int(mechRect.minX + 12),
                y: Int(mechRect.minY + 27 + CGFloat(idx) * 17.5),
                font: abilityFont,
                color: CGColor(red: 0.98, green: 0.90, blue: 0.78, alpha: 0.96)
            )
        }

        // 7. Official Lore (`description`) Intelligence Box (`y: rect.minY + 362 .. rect.maxY - 10`)
        let loreRect = CGRect(x: rect.minX + 16, y: rect.minY + 362, width: rect.width - 32, height: rect.maxY - (rect.minY + 362) - 10)
        let lorePath = CGPath(roundedRect: loreRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        ctx.setFillColor(CGColor(red: 0.08, green: 0.03, blue: 0.05, alpha: 0.85))
        ctx.addPath(lorePath)
        ctx.fillPath()
        ctx.setStrokeColor(CGColor(red: 0.65, green: 0.24, blue: 0.28, alpha: 0.42))
        ctx.setLineWidth(1.0)
        ctx.addPath(lorePath)
        ctx.strokePath()

        Draw.text(
            ctx,
            "◇ 罗德岛情报档案 // PRTS INTELLIGENCE RECORD",
            x: Int(loreRect.minX + 12),
            y: Int(loreRect.minY + 6),
            font: .systemFont(ofSize: 10.5, weight: .bold),
            color: CGColor(red: 0.88, green: 0.58, blue: 0.62, alpha: 0.92)
        )

        let loreFont = NSFont.systemFont(ofSize: 11.5, weight: .regular)
        let loreLines = wrapText(boss.description, maxWidth: loreRect.width - 24.0, font: loreFont, maxLines: 3)
        for (idx, line) in loreLines.enumerated() {
            Draw.text(
                ctx,
                line,
                x: Int(loreRect.minX + 12),
                y: Int(loreRect.minY + 24 + CGFloat(idx) * 16.0),
                font: loreFont,
                color: CGColor(red: 0.80, green: 0.78, blue: 0.82, alpha: 0.92)
            )
        }

        ctx.restoreGState()

        // Outer Red-Gate Command Border + Corner Brackets
        ctx.setStrokeColor(crimsonPrimary.copy(alpha: 0.90) ?? crimsonPrimary)
        ctx.setLineWidth(2.0)
        ctx.addPath(panelPath)
        ctx.strokePath()

        ctx.setStrokeColor(crimsonGlow)
        ctx.setLineWidth(3.5)
        ctx.addPath(panelPath)
        ctx.strokePath()
    }

    // MARK: - 3. Authentic 4-Stat Diamond Radar Hex & Grade Matrix (`生命` / `攻击` / `防御` / `法抗`)

    private func drawFourStatRadarAndGradeMatrix(
        _ ctx: CGContext,
        stats: (endure: String, attack: String, defence: String, resistance: String),
        rect: CGRect,
        time: Double,
        reducedMotion: Bool
    ) {
        let boxPath = CGPath(roundedRect: rect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        ctx.setFillColor(CGColor(red: 0.09, green: 0.02, blue: 0.04, alpha: 0.90))
        ctx.addPath(boxPath)
        ctx.fillPath()
        ctx.setStrokeColor(CGColor(red: 0.88, green: 0.22, blue: 0.26, alpha: 0.45))
        ctx.setLineWidth(1.0)
        ctx.addPath(boxPath)
        ctx.strokePath()

        // Left: 4-Axis Tactical Diamond / Radar Web (`width: 114, height: 112`)
        let radarCx = rect.minX + 58.0
        let radarCy = rect.midY + 2.0
        let maxR: CGFloat = 40.0

        // Draw 3 concentric diamond webs
        for ring in 1...3 {
            let r = maxR * CGFloat(ring) / 3.0
            let web = CGMutablePath()
            web.move(to: CGPoint(x: radarCx, y: radarCy - r))
            web.addLine(to: CGPoint(x: radarCx + r, y: radarCy))
            web.addLine(to: CGPoint(x: radarCx, y: radarCy + r))
            web.addLine(to: CGPoint(x: radarCx - r, y: radarCy))
            web.closeSubpath()
            ctx.setStrokeColor(CGColor(red: 0.90, green: 0.26, blue: 0.30, alpha: ring == 3 ? 0.52 : 0.24))
            ctx.setLineWidth(1.0)
            ctx.addPath(web)
            ctx.strokePath()
        }

        // Crosshair axes
        Draw.line(
            ctx,
            from: CGPoint(x: radarCx, y: radarCy - maxR),
            to: CGPoint(x: radarCx, y: radarCy + maxR),
            color: CGColor(red: 0.90, green: 0.26, blue: 0.30, alpha: 0.30),
            width: 0.9
        )
        Draw.line(
            ctx,
            from: CGPoint(x: radarCx - maxR, y: radarCy),
            to: CGPoint(x: radarCx + maxR, y: radarCy),
            color: CGColor(red: 0.90, green: 0.26, blue: 0.30, alpha: 0.30),
            width: 0.9
        )

        // Stat polygon vertices (Top = 生命, Right = 攻击, Bottom = 防御, Left = 法抗)
        let sEndure = gradeNormalizedScore(stats.endure)
        let sAttack = gradeNormalizedScore(stats.attack)
        let sDefence = gradeNormalizedScore(stats.defence)
        let sResist = gradeNormalizedScore(stats.resistance)

        let pulse: CGFloat = reducedMotion ? 1.0 : CGFloat(0.97 + 0.03 * sin(time * 3.2))
        let ptTop = CGPoint(x: radarCx, y: radarCy - maxR * sEndure * pulse)
        let ptRight = CGPoint(x: radarCx + maxR * sAttack * pulse, y: radarCy)
        let ptBot = CGPoint(x: radarCx, y: radarCy + maxR * sDefence * pulse)
        let ptLeft = CGPoint(x: radarCx - maxR * sResist * pulse, y: radarCy)

        let poly = CGMutablePath()
        poly.move(to: ptTop)
        poly.addLine(to: ptRight)
        poly.addLine(to: ptBot)
        poly.addLine(to: ptLeft)
        poly.closeSubpath()

        ctx.setFillColor(CGColor(red: 0.98, green: 0.22, blue: 0.24, alpha: 0.36))
        ctx.addPath(poly)
        ctx.fillPath()
        ctx.setStrokeColor(CGColor(red: 1.00, green: 0.56, blue: 0.32, alpha: 0.95))
        ctx.setLineWidth(1.8)
        ctx.addPath(poly)
        ctx.strokePath()

        for pt in [ptTop, ptRight, ptBot, ptLeft] {
            ctx.setFillColor(CGColor(red: 1.0, green: 0.86, blue: 0.46, alpha: 1.0))
            ctx.fillEllipse(in: CGRect(x: pt.x - 2.8, y: pt.y - 2.8, width: 5.6, height: 5.6))
        }

        // Micro axis labels around diamond
        let microFont = NSFont.systemFont(ofSize: 8.5, weight: .bold)
        let microCol = CGColor(red: 0.94, green: 0.72, blue: 0.74, alpha: 0.88)
        Draw.centeredText(ctx, "生", cx: Int(radarCx), y: Int(radarCy - maxR - 12), font: microFont, color: microCol)
        Draw.centeredText(ctx, "防", cx: Int(radarCx), y: Int(radarCy + maxR + 1), font: microFont, color: microCol)
        Draw.text(ctx, "攻", x: Int(radarCx + maxR + 3), y: Int(radarCy - 5), font: microFont, color: microCol)
        drawRightAlignedText(ctx, "抗", rx: Int(radarCx - maxR - 3), y: Int(radarCy - 5), font: microFont, color: microCol)

        // Right: 2×2 Glowing Stat Grade Bars (`生命` / `攻击` / `防御` / `法抗`)
        let gridX = rect.minX + 120.0
        let gridW = rect.width - 128.0
        let cellW = (gridW - 10.0) * 0.5
        let cellH: CGFloat = 44.0

        let items: [(label: String, sub: String, grade: String, col: Int, row: Int)] = [
            ("耐久", "HP",  stats.endure,     0, 0),
            ("攻击力", "ATK", stats.attack,   1, 0),
            ("防御力", "DEF", stats.defence,  0, 1),
            ("法术抗性", "RES", stats.resistance, 1, 1)
        ]

        for item in items {
            let cx = gridX + CGFloat(item.col) * (cellW + 10.0)
            let cy = rect.minY + 9.0 + CGFloat(item.row) * (cellH + 6.0)
            let cellRect = CGRect(x: cx, y: cy, width: cellW, height: cellH)
            drawSingleStatGradeBar(ctx, label: item.label, sub: item.sub, grade: item.grade, rect: cellRect)
        }
    }

    private func drawSingleStatGradeBar(_ ctx: CGContext, label: String, sub: String, grade: String, rect: CGRect) {
        let cellPath = CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil)
        let gCol = gradeColor(grade)
        let ratio = gradeNormalizedScore(grade)

        ctx.setFillColor(CGColor(red: 0.14, green: 0.05, blue: 0.07, alpha: 0.92))
        ctx.addPath(cellPath)
        ctx.fillPath()
        ctx.setStrokeColor(gCol.copy(alpha: 0.55) ?? gCol)
        ctx.setLineWidth(1.0)
        ctx.addPath(cellPath)
        ctx.strokePath()

        Draw.text(
            ctx,
            label,
            x: Int(rect.minX + 8),
            y: Int(rect.minY + 5),
            font: .systemFont(ofSize: 11.5, weight: .bold),
            color: CGColor(red: 0.94, green: 0.88, blue: 0.88, alpha: 0.95)
        )
        Draw.text(
            ctx,
            sub,
            x: Int(rect.minX + 58),
            y: Int(rect.minY + 7),
            font: .monospacedSystemFont(ofSize: 9.0, weight: .semibold),
            color: CGColor(red: 0.72, green: 0.58, blue: 0.62, alpha: 0.80)
        )

        // Official Letter Grade (`SS`, `S+`, `S`, `A+`, `A`, `B+`, `B`)
        drawRightAlignedText(
            ctx,
            grade,
            rx: Int(rect.maxX - 8),
            y: Int(rect.minY + 3),
            font: .monospacedSystemFont(ofSize: 16.0, weight: .black),
            color: gCol
        )

        // Segmented glowing grade progress bar at bottom of cell
        let barRect = CGRect(x: rect.minX + 8, y: rect.maxY - 11, width: rect.width - 16, height: 5.5)
        let barBgPath = CGPath(roundedRect: barRect, cornerWidth: 2.5, cornerHeight: 2.5, transform: nil)
        ctx.setFillColor(CGColor(red: 0.05, green: 0.02, blue: 0.03, alpha: 0.95))
        ctx.addPath(barBgPath)
        ctx.fillPath()

        let fillRect = CGRect(x: barRect.minX, y: barRect.minY, width: barRect.width * ratio, height: barRect.height)
        let fillPath = CGPath(roundedRect: fillRect, cornerWidth: 2.5, cornerHeight: 2.5, transform: nil)
        ctx.setFillColor(gCol)
        ctx.addPath(fillPath)
        ctx.fillPath()
    }

    // MARK: - 4. Single Boss Dossier Card (`368 × 216`) for Right Grid & Full Wall

    private func drawBossDossierCard(
        _ ctx: CGContext,
        boss: ArknightsEnemyAsset.EnemyBossItem,
        rect: CGRect,
        index: Int,
        isSpotlighted: Bool,
        time: Double,
        reducedMotion: Bool
    ) {
        let cornerRadius: CGFloat = 10.0
        let cardPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

        let topGrade = highestGrade(boss.stats)
        let accentCol = isSpotlighted
            ? CGColor(red: 1.00, green: 0.78, blue: 0.32, alpha: 1.0)
            : gradeColor(topGrade)

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        // 1. Dark Crimson-Obsidian Dossier Card Fill
        let cTop = isSpotlighted
            ? CGColor(red: 0.26, green: 0.07, blue: 0.09, alpha: 0.94)
            : CGColor(red: 0.16, green: 0.04, blue: 0.07, alpha: 0.90)
        let cBot = CGColor(red: 0.06, green: 0.02, blue: 0.04, alpha: 0.94)
        if let grad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [cTop, cBot] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: rect.minX, y: rect.minY),
                end: CGPoint(x: rect.maxX, y: rect.maxY),
                options: []
            )
        }

        // Subtle diagonal tactical light sweep across card
        let sweepPhase = reducedMotion ? 0.5 : (sin(time * 1.2 + Double(index) * 0.65) * 0.5 + 0.5)
        let sweepX = rect.minX + 36.0 + CGFloat(sweepPhase) * (rect.width - 72.0)
        Draw.line(
            ctx,
            from: CGPoint(x: sweepX - 30, y: rect.minY),
            to: CGPoint(x: sweepX + 30, y: rect.maxY),
            color: accentCol.copy(alpha: 0.06) ?? accentCol,
            width: 32.0
        )

        // 2. Left Red-Gate Boss Portrait Alcove (`124×124` portrait + attack type badge below)
        let portraitBoxRect = CGRect(x: rect.minX + 10, y: rect.minY + 12, width: 132, height: 132)
        drawRedGatePortraitBox(
            ctx,
            boss: boss,
            frameRect: portraitBoxRect,
            portraitSize: 124.0,
            time: time,
            reducedMotion: reducedMotion,
            showScanline: isSpotlighted
        )

        // Attack Type Pill under the 124×124 portrait (`y: rect.minY + 152`)
        let atkCol = attackTypeColor(boss.attackType)
        let atkPillRect = CGRect(x: portraitBoxRect.minX, y: portraitBoxRect.maxY + 8, width: portraitBoxRect.width, height: 22)
        let atkPillPath = CGPath(roundedRect: atkPillRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(CGColor(red: 0.11, green: 0.04, blue: 0.06, alpha: 0.95))
        ctx.addPath(atkPillPath)
        ctx.fillPath()
        ctx.setStrokeColor(atkCol.copy(alpha: 0.80) ?? atkCol)
        ctx.setLineWidth(1.0)
        ctx.addPath(atkPillPath)
        ctx.strokePath()
        Draw.centeredText(
            ctx,
            boss.attackType,
            cx: Int(atkPillRect.midX),
            y: Int(atkPillRect.minY + 3),
            font: .systemFont(ofSize: 10.5, weight: .bold),
            color: atkCol
        )

        // Red-Gate Threat Level Footer under attack pill (`y: rect.minY + 180`)
        let threatTag = isSpotlighted ? "▶ 当前聚焦领袖" : "RED GATE // BOSS"
        Draw.centeredText(
            ctx,
            threatTag,
            cx: Int(portraitBoxRect.midX),
            y: Int(atkPillRect.maxY + 6),
            font: .monospacedSystemFont(ofSize: 9.5, weight: .bold),
            color: isSpotlighted
                ? CGColor(red: 1.00, green: 0.84, blue: 0.42, alpha: 1.0)
                : CGColor(red: 0.92, green: 0.36, blue: 0.38, alpha: 0.86)
        )

        // 3. Right Dossier Metadata Column (`x: rect.minX + 152 .. rect.maxX - 10`)
        let textX = rect.minX + 152.0
        let textW = rect.maxX - textX - 10.0

        // Top row: `[indexCode]` crimson tag + Designation
        let codeStr = "[\(boss.indexCode)]"
        let codeFont = NSFont.monospacedSystemFont(ofSize: 11.0, weight: .black)
        let codeW = max(38.0, (codeStr as NSString).size(withAttributes: [.font: codeFont]).width + 10.0)
        let codeRect = CGRect(x: textX, y: rect.minY + 12, width: codeW, height: 19)
        let codePath = CGPath(roundedRect: codeRect, cornerWidth: 4, cornerHeight: 4, transform: nil)
        ctx.setFillColor(CGColor(red: 0.92, green: 0.16, blue: 0.20, alpha: 0.95))
        ctx.addPath(codePath)
        ctx.fillPath()
        Draw.centeredText(
            ctx,
            codeStr,
            cx: Int(codeRect.midX),
            y: Int(codeRect.minY + 2),
            font: codeFont,
            color: CGColor(red: 1.0, green: 0.97, blue: 0.95, alpha: 1.0)
        )

        let desigShort = truncateText(
            boss.designation,
            maxWidth: textW - codeW - 6.0,
            font: .systemFont(ofSize: 10.5, weight: .semibold)
        )
        Draw.text(
            ctx,
            desigShort,
            x: Int(codeRect.maxX + 6.0),
            y: Int(rect.minY + 14),
            font: .systemFont(ofSize: 10.5, weight: .semibold),
            color: CGColor(red: 0.94, green: 0.66, blue: 0.68, alpha: 0.92)
        )

        // Boss Name (`17.5 pt heavy`)
        let titleFont = NSFont.systemFont(ofSize: 17.5, weight: .heavy)
        let titleStr = truncateText(boss.name, maxWidth: textW, font: titleFont)
        Draw.text(
            ctx,
            titleStr,
            x: Int(textX),
            y: Int(rect.minY + 35),
            font: titleFont,
            color: CGColor(red: 0.99, green: 0.95, blue: 0.90, alpha: 1.0)
        )

        // 4 Compact Official Stat Grade Badges (`生 S+` `攻 S+` `防 S` `抗 A+`) at `y: rect.minY + 61`
        let badgeY = rect.minY + 61.0
        let badgeGap: CGFloat = 4.5
        let badgeW = (textW - badgeGap * 3.0) / 4.0
        let badgeH: CGFloat = 22.0
        let compactStats: [(String, String)] = [
            ("生", boss.stats.endure),
            ("攻", boss.stats.attack),
            ("防", boss.stats.defence),
            ("抗", boss.stats.resistance)
        ]

        for (bIdx, pair) in compactStats.enumerated() {
            let bx = textX + CGFloat(bIdx) * (badgeW + badgeGap)
            let bRect = CGRect(x: bx, y: badgeY, width: badgeW, height: badgeH)
            let bPath = CGPath(roundedRect: bRect, cornerWidth: 4.5, cornerHeight: 4.5, transform: nil)
            let bCol = gradeColor(pair.1)
            ctx.setFillColor(bCol.copy(alpha: 0.15) ?? bCol)
            ctx.addPath(bPath)
            ctx.fillPath()
            ctx.setStrokeColor(bCol.copy(alpha: 0.78) ?? bCol)
            ctx.setLineWidth(1.0)
            ctx.addPath(bPath)
            ctx.strokePath()

            Draw.text(
                ctx,
                pair.0,
                x: Int(bRect.minX + 5),
                y: Int(bRect.minY + 4),
                font: .systemFont(ofSize: 10.0, weight: .bold),
                color: CGColor(red: 0.90, green: 0.84, blue: 0.86, alpha: 0.92)
            )
            drawRightAlignedText(
                ctx,
                pair.1,
                rx: Int(bRect.maxX - 4),
                y: Int(bRect.minY + 3),
                font: .monospacedSystemFont(ofSize: 11.5, weight: .black),
                color: bCol
            )
        }

        // Boss Ability Trait Box (`y: rect.minY + 89 .. 155`)
        let traitFont = NSFont.systemFont(ofSize: 11.2, weight: .semibold)
        let traitLines = wrapText(boss.abilityText, maxWidth: textW - 10.0, font: traitFont, maxLines: 3)
        let traitBoxH = CGFloat(traitLines.count) * 15.2 + 8.0
        let traitBoxRect = CGRect(x: textX, y: rect.minY + 89.0, width: textW, height: traitBoxH)
        let traitBoxPath = CGPath(roundedRect: traitBoxRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(CGColor(red: 0.94, green: 0.22, blue: 0.24, alpha: 0.11))
        ctx.addPath(traitBoxPath)
        ctx.fillPath()
        Draw.line(
            ctx,
            from: CGPoint(x: traitBoxRect.minX, y: traitBoxRect.minY + 2),
            to: CGPoint(x: traitBoxRect.minX, y: traitBoxRect.maxY - 2),
            color: CGColor(red: 0.96, green: 0.26, blue: 0.28, alpha: 0.95),
            width: 2.4
        )

        for (lIdx, line) in traitLines.enumerated() {
            Draw.text(
                ctx,
                line,
                x: Int(textX + 6.5),
                y: Int(traitBoxRect.minY + 4.0 + CGFloat(lIdx) * 15.2),
                font: traitFont,
                color: CGColor(red: 0.98, green: 0.88, blue: 0.74, alpha: 0.96)
            )
        }

        // Lore snippet below ability box
        let loreY = traitBoxRect.maxY + 5.0
        let availLoreH = rect.maxY - 8.0 - loreY
        if availLoreH >= 13.0 {
            let maxLoreLines = min(2, max(1, Int(availLoreH / 14.0)))
            let loreFont = NSFont.systemFont(ofSize: 10.5, weight: .regular)
            let loreLines = wrapText(boss.description, maxWidth: textW, font: loreFont, maxLines: maxLoreLines)
            for (lIdx, line) in loreLines.enumerated() {
                Draw.text(
                    ctx,
                    line,
                    x: Int(textX),
                    y: Int(loreY + CGFloat(lIdx) * 14.0),
                    font: loreFont,
                    color: CGColor(red: 0.74, green: 0.72, blue: 0.78, alpha: 0.88)
                )
            }
        }

        ctx.restoreGState()

        // Outer Red-Gate Metallic Border
        ctx.setStrokeColor(accentCol.copy(alpha: isSpotlighted ? 0.95 : 0.72) ?? accentCol)
        ctx.setLineWidth(isSpotlighted ? 2.0 : 1.4)
        ctx.addPath(cardPath)
        ctx.strokePath()
    }

    // MARK: - 5. Red Enemy Gate Portrait Box & Hazard Scanline Helper

    private func drawRedGatePortraitBox(
        _ ctx: CGContext,
        boss: ArknightsEnemyAsset.EnemyBossItem,
        frameRect: CGRect,
        portraitSize: CGFloat,
        time: Double,
        reducedMotion: Bool,
        showScanline: Bool
    ) {
        let framePath = CGPath(roundedRect: frameRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        let crimsonFrame = CGColor(red: 0.94, green: 0.16, blue: 0.20, alpha: 1.0)

        ctx.saveGState()
        ctx.addPath(framePath)
        ctx.clip()

        // Deep crimson-black gate chamber background
        ctx.setFillColor(CGColor(red: 0.07, green: 0.02, blue: 0.03, alpha: 0.96))
        ctx.fill(frameRect)

        // Glowing Red Enemy Gate inner diamond aura behind portrait
        let center = CGPoint(x: frameRect.midX, y: frameRect.midY)
        let coreCol = CGColor(red: 0.96, green: 0.14, blue: 0.18, alpha: 0.42)
        let edgeCol = CGColor(red: 0.50, green: 0.04, blue: 0.06, alpha: 0.0)
        if let radGrad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [coreCol, edgeCol] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawRadialGradient(
                radGrad,
                startCenter: center,
                startRadius: 6.0,
                endCenter: center,
                endRadius: frameRect.width * 0.54,
                options: []
            )
        }

        // Boss square portrait (`164×164` or `124×124`)
        let pRect = CGRect(
            x: frameRect.midX - portraitSize * 0.5,
            y: frameRect.midY - portraitSize * 0.5,
            width: portraitSize,
            height: portraitSize
        )
        drawCGImage(ctx, boss.iconImage, in: pRect)

        // Animated crimson hazard scanline inside Red Gate
        if showScanline {
            let scanPhase = reducedMotion ? 0.35 : ((time * 0.55).truncatingRemainder(dividingBy: 1.0))
            let scanY = frameRect.minY + CGFloat(scanPhase) * frameRect.height
            Draw.line(
                ctx,
                from: CGPoint(x: frameRect.minX, y: scanY),
                to: CGPoint(x: frameRect.maxX, y: scanY),
                color: CGColor(red: 1.00, green: 0.32, blue: 0.32, alpha: 0.65),
                width: 1.8
            )
        }

        ctx.restoreGState()

        // Outer Red-Gate Frame + Tactical Corner Reticles
        ctx.setStrokeColor(crimsonFrame.copy(alpha: 0.85) ?? crimsonFrame)
        ctx.setLineWidth(1.5)
        ctx.addPath(framePath)
        ctx.strokePath()

        let cLen: CGFloat = 10.0
        let cCol = CGColor(red: 1.00, green: 0.52, blue: 0.36, alpha: 0.95)
        // Top-left reticle
        Draw.line(ctx, from: CGPoint(x: frameRect.minX, y: frameRect.minY + cLen), to: CGPoint(x: frameRect.minX, y: frameRect.minY), color: cCol, width: 2.2)
        Draw.line(ctx, from: CGPoint(x: frameRect.minX, y: frameRect.minY), to: CGPoint(x: frameRect.minX + cLen, y: frameRect.minY), color: cCol, width: 2.2)
        // Top-right reticle
        Draw.line(ctx, from: CGPoint(x: frameRect.maxX - cLen, y: frameRect.minY), to: CGPoint(x: frameRect.maxX, y: frameRect.minY), color: cCol, width: 2.2)
        Draw.line(ctx, from: CGPoint(x: frameRect.maxX, y: frameRect.minY), to: CGPoint(x: frameRect.maxX, y: frameRect.minY + cLen), color: cCol, width: 2.2)
        // Bottom-left reticle
        Draw.line(ctx, from: CGPoint(x: frameRect.minX, y: frameRect.maxY - cLen), to: CGPoint(x: frameRect.minX, y: frameRect.maxY), color: cCol, width: 2.2)
        Draw.line(ctx, from: CGPoint(x: frameRect.minX, y: frameRect.maxY), to: CGPoint(x: frameRect.minX + cLen, y: frameRect.maxY), color: cCol, width: 2.2)
        // Bottom-right reticle
        Draw.line(ctx, from: CGPoint(x: frameRect.maxX - cLen, y: frameRect.maxY), to: CGPoint(x: frameRect.maxX, y: frameRect.maxY), color: cCol, width: 2.2)
        Draw.line(ctx, from: CGPoint(x: frameRect.maxX, y: frameRect.maxY - cLen), to: CGPoint(x: frameRect.maxX, y: frameRect.maxY), color: cCol, width: 2.2)
    }

    private func drawRedGateEmblem(_ ctx: CGContext, center: CGPoint, radius: CGFloat, time: Double, reducedMotion: Bool) {
        let pulse = reducedMotion ? 1.0 : CGFloat(0.90 + 0.10 * sin(time * 4.0))
        let r = radius * pulse
        let outer = CGMutablePath()
        outer.move(to: CGPoint(x: center.x, y: center.y - r))
        outer.addLine(to: CGPoint(x: center.x + r, y: center.y))
        outer.addLine(to: CGPoint(x: center.x, y: center.y + r))
        outer.addLine(to: CGPoint(x: center.x - r, y: center.y))
        outer.closeSubpath()

        ctx.setFillColor(CGColor(red: 0.98, green: 0.16, blue: 0.20, alpha: 0.95))
        ctx.addPath(outer)
        ctx.fillPath()
        ctx.setStrokeColor(CGColor(red: 1.00, green: 0.72, blue: 0.48, alpha: 1.0))
        ctx.setLineWidth(1.2)
        ctx.addPath(outer)
        ctx.strokePath()
    }

    // MARK: - 6. Official Grade Palette & Scoring Helpers

    private func gradeColor(_ grade: String) -> CGColor {
        switch grade {
        case "SS", "S+":
            // Fiery crimson-gold
            return CGColor(red: 1.00, green: 0.68, blue: 0.24, alpha: 1.0)
        case "S":
            // Scarlet red-gate glow
            return CGColor(red: 0.98, green: 0.28, blue: 0.30, alpha: 1.0)
        case "A+", "A":
            // Tactical amber
            return CGColor(red: 0.96, green: 0.56, blue: 0.26, alpha: 1.0)
        default:
            // Steel cyan
            return CGColor(red: 0.46, green: 0.78, blue: 0.94, alpha: 1.0)
        }
    }

    private func gradeNormalizedScore(_ grade: String) -> CGFloat {
        switch grade {
        case "SS":
            return 1.00
        case "S+":
            return 0.92
        case "S":
            return 0.84
        case "A+":
            return 0.74
        case "A":
            return 0.65
        case "B+":
            return 0.54
        case "B":
            return 0.45
        default:
            return 0.35
        }
    }

    private func highestGrade(_ stats: (endure: String, attack: String, defence: String, resistance: String)) -> String {
        let all = [stats.endure, stats.attack, stats.defence, stats.resistance]
        let order = ["SS", "S+", "S", "A+", "A", "B+", "B", "C"]
        for g in order {
            if all.contains(g) {
                return g
            }
        }
        return "S"
    }

    private func attackTypeColor(_ attackType: String) -> CGColor {
        if attackType.contains("法术") && attackType.contains("物理") {
            return CGColor(red: 0.96, green: 0.54, blue: 0.88, alpha: 1.0)
        } else if attackType.contains("法术") {
            return CGColor(red: 0.48, green: 0.78, blue: 1.00, alpha: 1.0)
        } else if attackType.contains("治疗") || attackType.contains("不攻击") {
            return CGColor(red: 0.56, green: 0.88, blue: 0.66, alpha: 1.0)
        } else {
            return CGColor(red: 1.00, green: 0.48, blue: 0.38, alpha: 1.0)
        }
    }

    // MARK: - 7. Text Wrapping & Image Helpers

    private func drawRightAlignedText(_ ctx: CGContext, _ text: String, rx: Int, y: Int, font: NSFont, color: CGColor) {
        let w = (text as NSString).size(withAttributes: [.font: font]).width
        Draw.text(ctx, text, x: rx - Int(ceil(w)), y: y, font: font, color: color)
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
