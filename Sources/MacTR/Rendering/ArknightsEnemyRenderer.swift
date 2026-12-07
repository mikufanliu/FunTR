// ArknightsEnemyRenderer.swift — 1920 × 480 Official Arknights Editorial Boss Archive (敌方领袖官方工业风档案)
//
// Modeled on Hypergryph's restrained editorial minimalism (zero cluttered red rounded cards):
//   · Deep charcoal/obsidian matte backdrop with ultra-faint giant watermark index code & thin 1px hairlines
//   · Single Hero Focal Layout (`.bossSpotlight`):
//       - Left hero stage (`x: 56 .. 486`): bare oversized 310×310 boss portrait inside crisp 1px L-brackets,
//         minimal red index stamp (`BS-01`) and subtle crimson spotlight
//       - Center editorial dossier (`x: 540 .. 1430`): oversized crisp typography, restrained 4-attribute
//         segmented tactical bars (`HP / ATK / DEF / RES`), clean ability & dossier text with generous breathing room
//       - Right slim archive rail (`x: 1480 .. 1872`): clean vertical index strip showing surrounding bosses
//         (small bare portrait + code + name, zero rounded borders)
//   · Gallery Wall (`.dossierWall`): clean 2-row × 6-column corner-bracketed specimen grid matching Showroom style
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class ArknightsEnemyRenderer {
    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case bossSpotlight = "单主角领袖档案 (大图特写 + 极简指标 + 右侧索引轨)"
        case dossierWall   = "敌方领袖陈列矩阵 (双排无框角标矩阵)"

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
        let filtered = ArknightsEnemyAsset.bosses.filter { enabledSet.contains($0.id) }
        let activeBosses = filtered.isEmpty ? ArknightsEnemyAsset.bosses : filtered
        guard !activeBosses.isEmpty else { return }

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        let cycleSec: Double = speed > 0.1 ? max(2.8, 195.0 / speed) : 999999.0
        let spotlightIdx: Int
        let cyclePhase: Double
        if speed > 0.1 {
            let totalPhase = max(0.0, time) / cycleSec
            spotlightIdx = Int(floor(totalPhase)) % activeBosses.count
            cyclePhase = totalPhase - floor(totalPhase)
            if lastSpotlightIdx >= 0 && spotlightIdx != lastSpotlightIdx {
                completedUnitCount += 1
            }
            lastSpotlightIdx = spotlightIdx
        } else {
            spotlightIdx = 0
            cyclePhase = 0.0
        }

        let activeBoss = activeBosses[spotlightIdx]
        drawEditorialBackdrop(ctx, boss: activeBoss, index: spotlightIdx, total: activeBosses.count)

        switch Self.layoutMode {
        case .bossSpotlight:
            drawHeroBossDossier(ctx, boss: activeBoss, allBosses: activeBosses,
                                activeIdx: spotlightIdx, cyclePhase: cyclePhase,
                                time: time, reducedMotion: reducedMotion)
        case .dossierWall:
            drawBossShowroomGrid(ctx, bosses: activeBosses, focusIdx: spotlightIdx, dt: dt, speed: speed)
        }
    }

    // MARK: - 1. Matte Obsidian Editorial Backdrop

    private func drawEditorialBackdrop(_ ctx: CGContext, boss: ArknightsEnemyAsset.EnemyBossItem, index: Int, total: Int) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        ctx.setFillColor(CGColor(red: 0.032, green: 0.034, blue: 0.038, alpha: 1.0))
        ctx.fill(fullRect)

        // Ultra-subtle ghosted official backdrop (8% opacity)
        ctx.saveGState()
        ctx.setAlpha(0.08)
        drawCGImage(ctx, ArknightsEnemyAsset.rhodesNightBackdropImage, in: fullRect)
        ctx.restoreGState()

        // Giant ultra-low-contrast architectural watermark behind center stage
        let wmText = boss.indexCode.isEmpty ? "LEADER" : boss.indexCode.uppercased()
        Draw.text(ctx, wmText, x: 510, y: 120,
                  font: .systemFont(ofSize: 220, weight: .black),
                  color: CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.028))

        // Crisp top architectural hairline (`y = 40`) with restrained crimson accent dash
        Draw.line(ctx, from: CGPoint(x: 56, y: 40), to: CGPoint(x: 1864, y: 40),
                  color: CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.10), width: 1.0)
        ctx.setFillColor(CGColor(red: 0.86, green: 0.20, blue: 0.22, alpha: 0.92))
        ctx.fill(CGRect(x: 56, y: 39, width: 42, height: 2))

        Draw.text(ctx, "HOSTILE LEADER ARCHIVE  //  敌方领袖档案",
                  x: 56, y: 16,
                  font: .monospacedSystemFont(ofSize: 11.5, weight: .medium),
                  color: CGColor(red: 0.72, green: 0.74, blue: 0.78, alpha: 0.76))

        let counterStr = String(format: "%02d / %02d", index + 1, total)
        Draw.text(ctx, counterStr, x: 1806, y: 16,
                  font: .monospacedDigitSystemFont(ofSize: 12.0, weight: .semibold),
                  color: CGColor(red: 0.86, green: 0.24, blue: 0.26, alpha: 0.88))
    }

    // MARK: - 2. Mode 1: Single Hero Editorial Dossier

    private func drawHeroBossDossier(_ ctx: CGContext, boss: ArknightsEnemyAsset.EnemyBossItem,
                                     allBosses: [ArknightsEnemyAsset.EnemyBossItem],
                                     activeIdx: Int, cyclePhase: Double,
                                     time: Double, reducedMotion: Bool) {
        let crimson = CGColor(red: 0.88, green: 0.22, blue: 0.24, alpha: 0.96)
        let ivory = CGColor(red: 0.95, green: 0.96, blue: 0.98, alpha: 0.98)
        let muted = CGColor(red: 0.64, green: 0.67, blue: 0.72, alpha: 0.84)

        // A. Left Hero Portrait Stage (`x: 56 .. 456, y: 68 .. 446`)
        let stageRect = CGRect(x: 56, y: 68, width: 396, height: 378)
        drawCornerBrackets(ctx, rect: stageRect, arm: 14,
                           color: CGColor(red: 0.88, green: 0.22, blue: 0.24, alpha: 0.56), width: 1.2)

        // Soft crimson-charcoal vignette spotlight inside portrait stage
        let cs = CGColorSpaceCreateDeviceRGB()
        if let spot = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(red: 0.80, green: 0.16, blue: 0.20, alpha: 0.16),
                CGColor(red: 0.03, green: 0.03, blue: 0.04, alpha: 0.0)
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawRadialGradient(spot,
                                   startCenter: CGPoint(x: stageRect.midX, y: stageRect.midY),
                                   startRadius: 16,
                                   endCenter: CGPoint(x: stageRect.midX, y: stageRect.midY),
                                   endRadius: 195, options: [])
        }

        // Top-left crisp index code inside stage
        Draw.text(ctx, boss.indexCode, x: Int(stageRect.minX + 14), y: Int(stageRect.minY + 10),
                  font: .monospacedSystemFont(ofSize: 13.0, weight: .bold), color: crimson)

        // Bare oversized boss artwork
        let bobY: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 1.3)) * 3.0
        let artSide: CGFloat = 310.0
        let artRect = CGRect(
            x: stageRect.midX - artSide * 0.5,
            y: stageRect.midY - artSide * 0.5 + 4 + bobY,
            width: artSide,
            height: artSide
        )
        drawCGImage(ctx, boss.iconImage, in: artRect)

        // Subtle progress hairline along bottom edge of stage
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.08))
        ctx.fill(CGRect(x: stageRect.minX, y: stageRect.maxY - 2, width: stageRect.width, height: 2))
        ctx.setFillColor(crimson)
        ctx.fill(CGRect(x: stageRect.minX, y: stageRect.maxY - 2, width: stageRect.width * CGFloat(cyclePhase), height: 2))

        // B. Center Editorial Dossier (`x: 504 .. 1420`)
        let cx: CGFloat = 504.0
        let contentW: CGFloat = 910.0

        // Attack type + designation eyebrow
        let eyebrow = [boss.attackType, boss.designation].filter { !$0.isEmpty }.joined(separator: "   //   ")
        Draw.text(ctx, eyebrow.uppercased(), x: Int(cx), y: 72,
                  font: .monospacedSystemFont(ofSize: 12.0, weight: .semibold),
                  color: crimson)

        // Oversized clean serif/sans boss name
        let nameFont = NSFont.systemFont(ofSize: 44.0, weight: .heavy)
        Draw.text(ctx, ArknightsMusicRenderer.truncate(boss.name, maxWidth: contentW, font: nameFont),
                  x: Int(cx), y: 98, font: nameFont, color: ivory)

        // Thin horizontal rule
        Draw.line(ctx, from: CGPoint(x: cx, y: 162), to: CGPoint(x: cx + contentW, y: 162),
                  color: CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.12), width: 1.0)

        // 4-Attribute Minimalist Segmented Tactical Matrix (horizontal strip, zero rounded boxes)
        let statItems: [(String, String, String)] = [
            ("ENDURE", "生命", boss.stats.endure),
            ("ATTACK", "攻击", boss.stats.attack),
            ("DEFENCE", "防御", boss.stats.defence),
            ("RESIST", "法抗", boss.stats.resistance)
        ]
        let colStep: CGFloat = 226.0
        for (idx, item) in statItems.enumerated() {
            let sx = cx + CGFloat(idx) * colStep
            Draw.text(ctx, "\(item.0) · \(item.1)", x: Int(sx), y: 180,
                      font: .monospacedSystemFont(ofSize: 10.5, weight: .medium), color: muted)
            let isHigh = item.2.hasPrefix("S")
            Draw.text(ctx, item.2, x: Int(sx), y: 198,
                      font: .systemFont(ofSize: 28.0, weight: .black),
                      color: isHigh ? crimson : ivory)

            // 6 crisp rectangular tick segments beside the grade
            let segCount = gradeToSegments(item.2)
            let barX = sx + 56.0
            let barY: CGFloat = 214.0
            for s in 0..<6 {
                let filled = s < segCount
                ctx.setFillColor(filled
                                 ? (isHigh ? crimson : CGColor(red: 0.84, green: 0.86, blue: 0.90, alpha: 0.88))
                                 : CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.10))
                ctx.fill(CGRect(x: barX + CGFloat(s) * 18.0, y: barY, width: 13.0, height: 6.0))
            }
        }

        Draw.line(ctx, from: CGPoint(x: cx, y: 248), to: CGPoint(x: cx + contentW, y: 248),
                  color: CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.08), width: 1.0)

        // Tactical Mechanics (clean, generous line height)
        Draw.text(ctx, "TACTICAL MECHANICS  /  作战机制", x: Int(cx), y: 264,
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .semibold),
                  color: CGColor(red: 0.86, green: 0.24, blue: 0.26, alpha: 0.85))
        let abilFont = NSFont.systemFont(ofSize: 14.5, weight: .medium)
        let abilLines = wrapText(boss.abilityText, maxWidth: contentW, font: abilFont, maxLines: 3)
        for (i, line) in abilLines.enumerated() {
            Draw.text(ctx, line, x: Int(cx), y: 288 + i * 24, font: abilFont,
                      color: CGColor(red: 0.90, green: 0.92, blue: 0.95, alpha: 0.94))
        }

        // Lore / Dossier footer
        let loreY = 374
        Draw.line(ctx, from: CGPoint(x: cx, y: CGFloat(loreY - 10)), to: CGPoint(x: cx + 180, y: CGFloat(loreY - 10)),
                  color: CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.12), width: 1.0)
        let loreFont = serifFont(size: 13.5, weight: .regular)
        let loreLines = wrapText(boss.description, maxWidth: contentW, font: loreFont, maxLines: 2)
        for (i, line) in loreLines.enumerated() {
            Draw.text(ctx, line, x: Int(cx), y: loreY + i * 24, font: loreFont,
                      color: CGColor(red: 0.62, green: 0.65, blue: 0.70, alpha: 0.80))
        }

        // C. Right Slim Vertical Archive Rail (`x: 1468 .. 1864`)
        Draw.line(ctx, from: CGPoint(x: 1450, y: 68), to: CGPoint(x: 1450, y: 446),
                  color: CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.08), width: 1.0)

        let rowH: CGFloat = 62.0
        let visibleRows = 6
        let startIdx = activeIdx
        for r in 0..<visibleRows {
            let bIdx = (startIdx + r) % allBosses.count
            let item = allBosses[bIdx]
            let isCur = (r == 0)
            let ry = 68.0 + CGFloat(r) * rowH

            if isCur {
                ctx.setFillColor(CGColor(red: 0.88, green: 0.22, blue: 0.24, alpha: 0.10))
                ctx.fill(CGRect(x: 1468, y: ry, width: 396, height: 54))
                ctx.setFillColor(crimson)
                ctx.fill(CGRect(x: 1468, y: ry, width: 3, height: 54))
            }

            let thumbRect = CGRect(x: 1480, y: ry + 5, width: 44, height: 44)
            ctx.saveGState()
            ctx.setAlpha(isCur ? 1.0 : 0.62)
            drawCGImage(ctx, item.iconImage, in: thumbRect)
            ctx.restoreGState()

            Draw.text(ctx, item.indexCode, x: 1538, y: Int(ry + 8),
                      font: .monospacedSystemFont(ofSize: 10.5, weight: .semibold),
                      color: isCur ? crimson : CGColor(red: 0.56, green: 0.58, blue: 0.62, alpha: 0.65))

            let itemFont = NSFont.systemFont(ofSize: 15.0, weight: isCur ? .bold : .medium)
            Draw.text(ctx, ArknightsMusicRenderer.truncate(item.name, maxWidth: 300, font: itemFont),
                      x: 1538, y: Int(ry + 25), font: itemFont,
                      color: isCur ? ivory : CGColor(red: 0.72, green: 0.74, blue: 0.78, alpha: 0.68))

            Draw.line(ctx, from: CGPoint(x: 1468, y: ry + 56), to: CGPoint(x: 1864, y: ry + 56),
                      color: CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.05), width: 1.0)
        }
    }

    // MARK: - 3. Mode 2: Showroom Specimen Grid (Zero Rounded Boxes)

    private func drawBossShowroomGrid(_ ctx: CGContext, bosses: [ArknightsEnemyAsset.EnemyBossItem],
                                      focusIdx: Int, dt: Double, speed: Double) {
        let cellW: CGFloat = 290.0
        let cellH: CGFloat = 186.0
        let gapX: CGFloat = 18.0
        let gapY: CGFloat = 18.0
        let pitchX = Double(cellW + gapX)
        let totalCols = max(1, (bosses.count + 1) / 2)
        let totalCycle = pitchX * Double(totalCols)

        if totalCols > 6 && speed > 0.1 {
            scrollOffsetPx = (scrollOffsetPx + dt * speed).truncatingRemainder(dividingBy: totalCycle)
        } else {
            scrollOffsetPx = 0.0
        }

        let firstCol = Int(floor(scrollOffsetPx / pitchX))
        let subOffset = scrollOffsetPx - Double(firstCol) * pitchX

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 52, y: 58, width: 1816, height: 398))

        let dimBracket = CGColor(red: 0.80, green: 0.82, blue: 0.86, alpha: 0.18)
        let activeBracket = CGColor(red: 0.88, green: 0.22, blue: 0.24, alpha: 0.85)

        for slot in 0..<8 {
            let colIdx = (firstCol + slot) % totalCols
            let drawX = CGFloat(56.0 + Double(slot) * pitchX - subOffset)
            if drawX > 1880 || drawX + cellW < 30 { continue }

            for row in 0..<2 {
                let idx = (colIdx * 2 + row) % bosses.count
                let boss = bosses[idx]
                let isFocus = (idx == focusIdx)
                let drawY = 62.0 + CGFloat(row) * (cellH + gapY)
                let rect = CGRect(x: drawX, y: drawY, width: cellW, height: cellH)

                if isFocus {
                    ctx.setFillColor(CGColor(red: 0.88, green: 0.22, blue: 0.24, alpha: 0.07))
                    ctx.fill(rect)
                }
                drawCornerBrackets(ctx, rect: rect, arm: isFocus ? 10 : 7,
                                   color: isFocus ? activeBracket : dimBracket,
                                   width: isFocus ? 1.3 : 0.9)

                Draw.text(ctx, boss.indexCode, x: Int(rect.minX + 10), y: Int(rect.minY + 8),
                          font: .monospacedSystemFont(ofSize: 11.0, weight: .semibold),
                          color: isFocus ? activeBracket : CGColor(red: 0.62, green: 0.64, blue: 0.68, alpha: 0.55))

                let iconRect = CGRect(x: rect.minX + 12, y: rect.minY + 34, width: 126, height: 126)
                drawCGImage(ctx, boss.iconImage, in: iconRect)

                let tx = Int(rect.minX + 148)
                let nameFont = NSFont.systemFont(ofSize: 16.5, weight: .bold)
                Draw.text(ctx, ArknightsMusicRenderer.truncate(boss.name, maxWidth: 132, font: nameFont),
                          x: tx, y: Int(rect.minY + 38), font: nameFont,
                          color: CGColor(red: 0.94, green: 0.95, blue: 0.97, alpha: 0.96))
                Draw.text(ctx, "HP \(boss.stats.endure)  ATK \(boss.stats.attack)",
                          x: tx, y: Int(rect.minY + 70),
                          font: .monospacedSystemFont(ofSize: 11.5, weight: .semibold),
                          color: CGColor(red: 0.86, green: 0.28, blue: 0.30, alpha: 0.90))
                Draw.text(ctx, "DEF \(boss.stats.defence)  RES \(boss.stats.resistance)",
                          x: tx, y: Int(rect.minY + 90),
                          font: .monospacedSystemFont(ofSize: 11.5, weight: .medium),
                          color: CGColor(red: 0.70, green: 0.73, blue: 0.78, alpha: 0.78))
            }
        }
        ctx.restoreGState()
    }

    // MARK: - Helpers

    private func gradeToSegments(_ grade: String) -> Int {
        switch grade.uppercased() {
        case "SS", "S+": return 6
        case "S":        return 5
        case "A+", "A":  return 4
        case "B+", "B":  return 3
        case "C+", "C":  return 2
        default:         return 1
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
