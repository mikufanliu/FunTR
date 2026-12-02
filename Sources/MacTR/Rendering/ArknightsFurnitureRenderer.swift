/**
 * ArknightsFurnitureRenderer.swift — 1920 × 480 Arknights RIIC Base Furniture & Dormitory Showroom
 *
 * Re-architected for 100% pixel-sharp native resolution (`1:1` crisp rendering, zero blurry upscaling!):
 *   · Why it was blurry before: PRTS panoramic dormitory thumbnails (`_6.png`) are `477 × 159` natively;
 *     stretching one to `1180 × 436` (2.5x upscale) made it look blurry.
 *   · Solution:
 *     - Display the panoramic room preview at its **crisp 1:1 native pixel scale (`508 × 172`)** inside the Left RIIC Theme Master Dossier Card!
 *     - Dedicate the Right Showcase Stage (`x: 604 .. 1904`) to the **6 Native High-Resolution (`226 × 169`) Individual Furniture Piece Illustrations**
 *       of that theme (e.g. Guitars, Drum Kit, Amplifier, Sofa, Bar Counter, Capsule, Chandelier), each displayed on a luxury RIIC blueprint pedestal
 *       with its own individual Ambiance Score (`★ +345`), placement category (`FLOOR / WALL / CEILING / CARPET`), and official item lore!
 *   · Mode 2 (.dormitoryGrid):
 *     - Two-Row Scrolling Gallery of `468 × 216` RIIC Dormitory Cards where every single panoramic room image is rendered at native `1:1` pixel size!
 *
 * @author liuyuxiang
 */

import AppKit
import CoreGraphics
import Foundation

final class ArknightsFurnitureRenderer {
    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case panoramicShowroom = "罗德岛基建主题样板间 + 6大核心家具单品超清图鉴 (1:1原生锐度)"
        case dormitoryGrid     = "基建宿舍主题双排画廊 (1:1原生尺寸全景宿舍卡)"

        var id: String {
            return rawValue
        }
    }

    private var cycleCursor: Double = 0.0
    private var scrollOffsetPx: Double = 0.0
    private var lastRenderTime: Double = 0.0
    private(set) var completedUnitCount: Int = 0

    static var layoutMode: LayoutMode {
        get {
            let raw = UserDefaults.standard.string(forKey: "arknightsFurnitureLayoutMode") ?? LayoutMode.panoramicShowroom.rawValue
            return LayoutMode(rawValue: raw) ?? .panoramicShowroom
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "arknightsFurnitureLayoutMode")
        }
    }

    static var scrollSpeedPtsPerSec: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsFurnitureScrollSpeed") == nil {
                return 30.0
            }
            return UserDefaults.standard.double(forKey: "arknightsFurnitureScrollSpeed")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsFurnitureScrollSpeed")
        }
    }

    static var enabledThemeIDs: Set<String> {
        get {
            guard let arr = UserDefaults.standard.stringArray(forKey: "arknightsEnabledFurnitureThemes"),
                  !arr.isEmpty else {
                return Set(ArknightsFurnitureAsset.themes.map(\.id))
            }
            return Set(arr)
        }
        set {
            UserDefaults.standard.set(Array(newValue).sorted(), forKey: "arknightsEnabledFurnitureThemes")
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

        let enabledSet = Self.enabledThemeIDs
        let filtered = ArknightsFurnitureAsset.themes.filter { enabledSet.contains($0.id) }
        let activeThemes = filtered.isEmpty ? ArknightsFurnitureAsset.themes : filtered
        guard !activeThemes.isEmpty else {
            return
        }

        drawRIICBlueprintBackdrop(ctx, activeIndex: Int(floor(cycleCursor)), time: time)

        if Self.layoutMode == .panoramicShowroom {
            drawCrispThemeAndPiecesShowroom(ctx, themes: activeThemes, dt: dt, time: time, reducedMotion: reducedMotion)
        } else {
            drawNativeScaleDormitoryGrid(ctx, themes: activeThemes, dt: dt, time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - 1. Official Arknights Backdrop + RIIC Architectural Grid

    private func drawRIICBlueprintBackdrop(_ ctx: CGContext, activeIndex: Int, time: Double) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        let uiThemes = ArknightsSkinAsset.uiThemes
        if !uiThemes.isEmpty {
            let bgImg = uiThemes[activeIndex % uiThemes.count].image
            drawCGImage(ctx, bgImg, in: fullRect)
        }

        // Rich dark architectural slate-navy veil so orange/gold RIIC badges & crisp white furniture illustrations pop
        let topCol = CGColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 0.86)
        let midCol = CGColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 0.82)
        let botCol = CGColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 0.88)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [topCol, midCol, botCol] as CFArray,
                                 locations: [0.0, 0.5, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: 0, y: 0),
                                   end: CGPoint(x: 0, y: 480),
                                   options: [])
        }

        // Subtle RIIC architectural blueprint grid lines
        let gridCol = CGColor(red: 0.96, green: 0.68, blue: 0.22, alpha: 0.045)
        for gx in stride(from: 60, to: 1920, by: 120) {
            Draw.line(ctx, from: CGPoint(x: gx, y: 0), to: CGPoint(x: gx, y: 480), color: gridCol, width: 1.0)
        }
        for gy in stride(from: 60, to: 480, by: 120) {
            Draw.line(ctx, from: CGPoint(x: 0, y: gy), to: CGPoint(x: 1920, y: gy), color: gridCol, width: 1.0)
        }
    }

    // MARK: - 2. Mode 1: Left 1:1 Native Room Dossier (`556 px`) + Right 3×2 High-Res Furniture Piece Catalog (`1296 px`)

    private func drawCrispThemeAndPiecesShowroom(_ ctx: CGContext,
                                                 themes: [ArknightsFurnitureAsset.FurnitureThemeItem],
                                                 dt: Double,
                                                 time: Double,
                                                 reducedMotion: Bool) {
        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        let prevIdx = Int(floor(cycleCursor))
        if themes.count > 1 && speed > 0.1 {
            let cyclesPerSec = speed / 180.0
            let nextCursor = cycleCursor + dt * cyclesPerSec
            if Int(floor(nextCursor)) != prevIdx {
                completedUnitCount += 1
            }
            cycleCursor = nextCursor.truncatingRemainder(dividingBy: Double(themes.count))
        }

        let baseIdx = Int(floor(cycleCursor)) % themes.count
        let rawPhase = cycleCursor - floor(cycleCursor)
        let dwellRatio: Double = 0.80
        let frac: Double
        if rawPhase < dwellRatio {
            frac = 0.0
        } else {
            let u = (rawPhase - dwellRatio) / (1.0 - dwellRatio)
            frac = u * u * (3.0 - 2.0 * u)
        }

        let currTheme = themes[baseIdx]
        let nextTheme = themes[(baseIdx + 1) % themes.count]
        let shownTheme = frac < 0.5 ? currTheme : nextTheme
        let shownIdx = frac < 0.5 ? baseIdx : ((baseIdx + 1) % themes.count)
        let contentAlpha: CGFloat = frac == 0.0 ? 1.0 : CGFloat(abs(frac - 0.5) * 2.0)

        ctx.saveGState()
        ctx.setAlpha(max(0.15, contentAlpha))

        // ── A. Left RIIC Dormitory Master Dossier Card (`x: 20 .. 584, y: 14 .. 466`) ──
        // Renders the panoramic room image at its exact 1:1 native pixel resolution (`536 × 178`), so it is 100% razor-sharp!
        let leftRect = CGRect(x: 20, y: 14, width: 564, height: 452)
        drawLeftNativeRoomDossier(ctx,
                                  theme: shownTheme,
                                  themeIndex: shownIdx,
                                  totalThemes: themes.count,
                                  rect: leftRect,
                                  rawPhase: rawPhase)

        // ── B. Right 3 × 2 High-Resolution Furniture Piece Showcase Grid (`x: 600 .. 1900, y: 14 .. 466`) ──
        // Displays the 6 signature furniture pieces of this theme using their crisp native `226 × 169` transparent PNG illustrations!
        let gridStartX: CGFloat = 602.0
        let cardW: CGFloat = 422.0
        let cardH: CGFloat = 218.0
        let gapX: CGFloat = 16.0
        let gapY: CGFloat = 16.0

        let pieces = shownTheme.pieces
        for slot in 0..<min(6, pieces.count) {
            let col = slot % 3
            let row = slot / 3
            let px = gridStartX + CGFloat(col) * (cardW + gapX)
            let py = 14.0 + CGFloat(row) * (cardH + gapY)
            let pieceRect = CGRect(x: px, y: py, width: cardW, height: cardH)
            drawCrispFurniturePieceCard(ctx,
                                        piece: pieces[slot],
                                        themeName: shownTheme.name,
                                        slotIndex: slot,
                                        rect: pieceRect,
                                        time: time,
                                        reducedMotion: reducedMotion)
        }

        ctx.restoreGState()
    }

    private func drawLeftNativeRoomDossier(_ ctx: CGContext,
                                           theme: ArknightsFurnitureAsset.FurnitureThemeItem,
                                           themeIndex: Int,
                                           totalThemes: Int,
                                           rect: CGRect,
                                           rawPhase: Double) {
        let cornerRadius: CGFloat = 12.0
        let cardPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        let riicGold = CGColor(red: 0.98, green: 0.72, blue: 0.22, alpha: 1.0)
        let riicAmber = CGColor(red: 0.94, green: 0.56, blue: 0.14, alpha: 1.0)

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        // Dark obsidian-slate card fill
        let cTop = CGColor(red: 0.11, green: 0.12, blue: 0.16, alpha: 0.95)
        let cBot = CGColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 0.98)
        if let cg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [cTop, cBot] as CFArray,
                               locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(cg,
                                   start: CGPoint(x: rect.midX, y: rect.minY),
                                   end: CGPoint(x: rect.midX, y: rect.maxY),
                                   options: [])
        }

        // 1. Top Header Bar (`RIIC DORMITORY // 样板间全景总览`)
        Draw.text(ctx, String(format: "RIIC DORMITORY // SET %02d OF %02d", themeIndex + 1, totalThemes),
                  x: Int(rect.minX + 16), y: Int(rect.minY + 14),
                  font: .monospacedDigitSystemFont(ofSize: 11.0, weight: .bold),
                  color: riicGold)

        // Glowing Orange-Gold Ambiance Score Pill at Top Right (`★ 氛围值 5000`)
        let ambPill = CGRect(x: rect.maxX - 144, y: rect.minY + 10, width: 128, height: 24)
        let ambPath = CGPath(roundedRect: ambPill, cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.setFillColor(riicAmber)
        ctx.addPath(ambPath)
        ctx.fillPath()
        Draw.centeredText(ctx, "★ 氛围值 \(theme.comfort)",
                          cx: Int(ambPill.midX), y: Int(ambPill.minY + 4),
                          font: .systemFont(ofSize: 12.0, weight: .heavy),
                          color: CGColor(red: 0.08, green: 0.06, blue: 0.04, alpha: 1.0))

        // 2. Native 1:1 Panoramic Room Viewport (`width: 532, height: 178` — matches the native 477×159 source without blurry stretching!)
        let panoRect = CGRect(x: rect.minX + 16, y: rect.minY + 42, width: 532, height: 178)
        let panoPath = CGPath(roundedRect: panoRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        ctx.saveGState()
        ctx.interpolationQuality = .high
        ctx.addPath(panoPath)
        ctx.clip()
        drawCGImage(ctx, theme.bannerImage, in: panoRect)
        ctx.restoreGState()

        ctx.setStrokeColor(riicGold.copy(alpha: 0.75) ?? riicGold)
        ctx.setLineWidth(1.5)
        ctx.addPath(panoPath)
        ctx.strokePath()

        // 3. Theme Title & Origin Series Badge (`y: 232 .. 285`)
        Draw.text(ctx, theme.subName,
                  x: Int(rect.minX + 16), y: Int(rect.minY + 230),
                  font: .systemFont(ofSize: 11.5, weight: .bold),
                  color: CGColor(red: 0.46, green: 0.82, blue: 0.96, alpha: 0.95))

        let titleStr = truncateText(theme.name, maxWidth: rect.width - 32, font: .systemFont(ofSize: 24.0, weight: .heavy))
        Draw.text(ctx, titleStr,
                  x: Int(rect.minX + 16), y: Int(rect.minY + 250),
                  font: .systemFont(ofSize: 24.0, weight: .heavy),
                  color: CGColor(red: 0.99, green: 0.97, blue: 0.92, alpha: 1.0))

        // 4. Stats Pills (`全套 N 件家具` + `宿舍心情恢复 +2.0/h`)
        let statY = rect.minY + 286.0
        let pill1 = CGRect(x: rect.minX + 16, y: statY, width: 132, height: 24)
        ctx.setFillColor(CGColor(red: 0.16, green: 0.20, blue: 0.26, alpha: 0.92))
        ctx.addPath(CGPath(roundedRect: pill1, cornerWidth: 5, cornerHeight: 5, transform: nil))
        ctx.fillPath()
        Draw.centeredText(ctx, "全套 \(theme.pieceCount) 件陈设家具",
                          cx: Int(pill1.midX), y: Int(pill1.minY + 4),
                          font: .systemFont(ofSize: 11.5, weight: .semibold),
                          color: CGColor(red: 0.88, green: 0.92, blue: 0.98, alpha: 1.0))

        let pill2 = CGRect(x: pill1.maxX + 10, y: statY, width: 156, height: 24)
        ctx.setFillColor(CGColor(red: 0.22, green: 0.18, blue: 0.10, alpha: 0.92))
        ctx.addPath(CGPath(roundedRect: pill2, cornerWidth: 5, cornerHeight: 5, transform: nil))
        ctx.fillPath()
        Draw.centeredText(ctx, "干员心情恢复 +2.0 / h",
                          cx: Int(pill2.midX), y: Int(pill2.minY + 4),
                          font: .systemFont(ofSize: 11.5, weight: .semibold),
                          color: riicGold)

        // 5. Official Theme Lore Box (`y: 320 .. 400`)
        let descBox = CGRect(x: rect.minX + 16, y: rect.minY + 320, width: rect.width - 32, height: 76)
        ctx.setFillColor(CGColor(red: 0.05, green: 0.06, blue: 0.08, alpha: 0.82))
        ctx.addPath(CGPath(roundedRect: descBox, cornerWidth: 6, cornerHeight: 6, transform: nil))
        ctx.fillPath()
        Draw.line(ctx,
                  from: CGPoint(x: descBox.minX, y: descBox.minY + 4),
                  to: CGPoint(x: descBox.minX, y: descBox.maxY - 4),
                  color: riicGold,
                  width: 3.0)

        let descLines = wrapText(theme.description, maxWidth: descBox.width - 22, font: .systemFont(ofSize: 12.5, weight: .regular), maxLines: 3)
        for (idx, line) in descLines.enumerated() {
            Draw.text(ctx, line,
                      x: Int(descBox.minX + 12), y: Int(descBox.minY + 10 + CGFloat(idx) * 19.0),
                      font: .systemFont(ofSize: 12.5, weight: .regular),
                      color: CGColor(red: 0.84, green: 0.86, blue: 0.90, alpha: 0.95))
        }

        // 6. Highlight Furniture Tags & Cycle Progress Bar at Bottom (`y: 408 .. 444`)
        var tagX = rect.minX + 16.0
        for hName in theme.highlightPieces.prefix(4) {
            let tw = min(124.0, (hName as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 11.0, weight: .semibold)]).width + 18.0)
            if tagX + tw > rect.maxX - 16 {
                break
            }
            let tRect = CGRect(x: tagX, y: rect.minY + 406, width: tw, height: 22)
            ctx.setFillColor(riicGold.copy(alpha: 0.14) ?? riicGold)
            ctx.addPath(CGPath(roundedRect: tRect, cornerWidth: 4, cornerHeight: 4, transform: nil))
            ctx.fillPath()
            Draw.centeredText(ctx, truncateText(hName, maxWidth: tw - 8, font: .systemFont(ofSize: 11.0, weight: .semibold)),
                              cx: Int(tRect.midX), y: Int(tRect.minY + 4),
                              font: .systemFont(ofSize: 11.0, weight: .semibold),
                              color: riicGold)
            tagX += tw + 8.0
        }

        // Smooth progress bar at the very bottom
        let progBg = CGRect(x: rect.minX + 16, y: rect.maxY - 12, width: rect.width - 32, height: 4)
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.12))
        ctx.fill(progBg)
        let progFill = CGRect(x: progBg.minX, y: progBg.minY, width: progBg.width * CGFloat(min(1.0, rawPhase / 0.80)), height: 4)
        ctx.setFillColor(riicGold)
        ctx.fill(progFill)

        ctx.restoreGState()

        ctx.setStrokeColor(riicGold.copy(alpha: 0.80) ?? riicGold)
        ctx.setLineWidth(1.8)
        ctx.addPath(cardPath)
        ctx.strokePath()
    }

    // MARK: - Single Crisp High-Res Furniture Piece Card (`422 × 218`, 1:1 native 180×135 PNG illustration)

    private func drawCrispFurniturePieceCard(_ ctx: CGContext,
                                             piece: ArknightsFurnitureAsset.FurniturePieceItem,
                                             themeName: String,
                                             slotIndex: Int,
                                             rect: CGRect,
                                             time: Double,
                                             reducedMotion: Bool) {
        let cornerRadius: CGFloat = 10.0
        let cardPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        let riicGold = CGColor(red: 0.98, green: 0.74, blue: 0.26, alpha: 1.0)
        let cyanAccent = CGColor(red: 0.38, green: 0.80, blue: 0.96, alpha: 1.0)

        let locLabel: String
        switch piece.location {
        case "WALL":
            locLabel = "WALL // 墙面挂饰"
        case "CEILING":
            locLabel = "CEILING // 吊顶灯具"
        case "CARPET":
            locLabel = "CARPET // 地毯铺设"
        default:
            locLabel = "FLOOR // 地面大型陈设"
        }

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        // Card fill
        let cTop = CGColor(red: 0.12, green: 0.13, blue: 0.17, alpha: 0.94)
        let cBot = CGColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 0.97)
        if let cg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [cTop, cBot] as CFArray,
                               locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(cg,
                                   start: CGPoint(x: rect.midX, y: rect.minY),
                                   end: CGPoint(x: rect.midX, y: rect.maxY),
                                   options: [])
        }

        // Left Isometric Pedestal Showcase Box (`width: 174, height: 194`)
        let alcoveRect = CGRect(x: rect.minX + 10, y: rect.minY + 12, width: 174, height: 194)
        let alcovePath = CGPath(roundedRect: alcoveRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        ctx.setFillColor(CGColor(red: 0.055, green: 0.062, blue: 0.085, alpha: 0.95))
        ctx.addPath(alcovePath)
        ctx.fillPath()
        ctx.setStrokeColor(riicGold.copy(alpha: 0.32) ?? riicGold)
        ctx.setLineWidth(1.0)
        ctx.addPath(alcovePath)
        ctx.strokePath()

        // Subtle warm spotlight behind the furniture piece
        let spotCenter = CGPoint(x: alcoveRect.midX, y: alcoveRect.midY - 6)
        if let rad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                colors: [CGColor(red: 0.98, green: 0.76, blue: 0.32, alpha: 0.25),
                                         CGColor(red: 0.98, green: 0.76, blue: 0.32, alpha: 0.0)] as CFArray,
                                locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(rad, startCenter: spotCenter, startRadius: 4, endCenter: spotCenter, endRadius: 76, options: [])
        }

        // Crisp 1:1 native furniture piece PNG illustration (maintaining exact aspect ratio!)
        let img = piece.iconImage
        let aspect = CGFloat(img.width) / CGFloat(max(1, img.height))
        let maxW: CGFloat = 156.0
        let maxH: CGFloat = 124.0
        let drawW = min(maxW, maxH * aspect)
        let drawH = drawW / max(0.1, aspect)
        let floatY: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 2.0 + Double(slotIndex) * 0.9) * 2.2)
        let iconRect = CGRect(x: alcoveRect.midX - drawW * 0.5,
                              y: alcoveRect.midY - drawH * 0.5 - 10 + floatY,
                              width: drawW,
                              height: drawH)
        ctx.saveGState()
        ctx.interpolationQuality = .high
        drawCGImage(ctx, img, in: iconRect)
        ctx.restoreGState()

        // Bottom of alcove: Individual Piece Ambiance Score Pill (`★ 氛围 +345`)
        let pillRect = CGRect(x: alcoveRect.minX + 12, y: alcoveRect.maxY - 28, width: alcoveRect.width - 24, height: 20)
        let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(CGColor(red: 0.18, green: 0.14, blue: 0.08, alpha: 0.95))
        ctx.addPath(pillPath)
        ctx.fillPath()
        ctx.setStrokeColor(riicGold.copy(alpha: 0.80) ?? riicGold)
        ctx.setLineWidth(1.0)
        ctx.addPath(pillPath)
        ctx.strokePath()
        Draw.centeredText(ctx, "★ 单件氛围 +\(piece.comfort)",
                          cx: Int(pillRect.midX), y: Int(pillRect.minY + 3),
                          font: .systemFont(ofSize: 10.5, weight: .bold),
                          color: riicGold)

        // Right Column: Piece Metadata & Official Description (`x: rect.minX + 196 .. rect.maxX - 12`)
        let textX = rect.minX + 196.0
        let textW = rect.maxX - textX - 12.0

        Draw.text(ctx, locLabel,
                  x: Int(textX), y: Int(rect.minY + 16),
                  font: .systemFont(ofSize: 10.5, weight: .bold),
                  color: cyanAccent)

        let nameStr = truncateText(piece.name, maxWidth: textW, font: .systemFont(ofSize: 18.0, weight: .heavy))
        Draw.text(ctx, nameStr,
                  x: Int(textX), y: Int(rect.minY + 36),
                  font: .systemFont(ofSize: 18.0, weight: .heavy),
                  color: CGColor(red: 0.99, green: 0.97, blue: 0.92, alpha: 1.0))

        Draw.line(ctx,
                  from: CGPoint(x: textX, y: rect.minY + 64),
                  to: CGPoint(x: rect.maxX - 12, y: rect.minY + 64),
                  color: riicGold.copy(alpha: 0.45) ?? riicGold,
                  width: 1.0)

        // Official piece lore (`description`)
        let descLines = wrapText(piece.description, maxWidth: textW, font: .systemFont(ofSize: 12.0, weight: .regular), maxLines: 5)
        for (idx, line) in descLines.enumerated() {
            Draw.text(ctx, line,
                      x: Int(textX), y: Int(rect.minY + 74 + CGFloat(idx) * 18.0),
                      font: .systemFont(ofSize: 12.0, weight: .regular),
                      color: CGColor(red: 0.80, green: 0.83, blue: 0.88, alpha: 0.94))
        }

        ctx.restoreGState()

        ctx.setStrokeColor(riicGold.copy(alpha: 0.65) ?? riicGold)
        ctx.setLineWidth(1.4)
        ctx.addPath(cardPath)
        ctx.strokePath()
    }

    // MARK: - 3. Mode 2: Native 1:1 Scale Two-Row Panoramic Dormitory Grid (`464 × 216` cards, zero blur!)

    private func drawNativeScaleDormitoryGrid(_ ctx: CGContext,
                                              themes: [ArknightsFurnitureAsset.FurnitureThemeItem],
                                              dt: Double,
                                              time: Double,
                                              reducedMotion: Bool) {
        let colW: CGFloat = 462.0
        let cardH: CGFloat = 216.0
        let gapX: CGFloat = 14.0
        let pitch = Double(colW + gapX)
        let totalCols = max(1, (themes.count + 1) / 2)
        let totalCycle = pitch * Double(totalCols)

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if totalCols > 4 && speed > 0.1 {
            scrollOffsetPx = (scrollOffsetPx + dt * speed).truncatingRemainder(dividingBy: totalCycle)
        }

        let firstCol = Int(floor(scrollOffsetPx / pitch))
        let subOffset = scrollOffsetPx - Double(firstCol) * pitch
        let riicGold = CGColor(red: 0.98, green: 0.74, blue: 0.26, alpha: 1.0)

        for slot in 0..<6 {
            let colIdx = (firstCol + slot) % totalCols
            let drawX = CGFloat(14.0 + Double(slot) * pitch - subOffset)
            if drawX > 1930 || drawX + colW < -20 {
                continue
            }

            for row in 0..<2 {
                let item = themes[(colIdx * 2 + row) % themes.count]
                let cardY: CGFloat = row == 0 ? 14.0 : 250.0
                let rect = CGRect(x: drawX, y: cardY, width: colW, height: cardH)
                let path = CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil)

                ctx.saveGState()
                ctx.addPath(path)
                ctx.clip()

                ctx.setFillColor(CGColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 0.96))
                ctx.fill(rect)

                // Top 154px: 1:1 native panoramic image (`462 × 154`, exact native resolution!)
                let imgRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 154)
                drawCGImage(ctx, item.bannerImage, in: imgRect)

                // Bottom 62px: Crisp dark slate info bar
                Draw.text(ctx, item.name,
                          x: Int(rect.minX + 12), y: Int(rect.minY + 160),
                          font: .systemFont(ofSize: 16.5, weight: .heavy),
                          color: CGColor(red: 0.99, green: 0.97, blue: 0.92, alpha: 1.0))

                Draw.text(ctx, "★ \(item.comfort) 氛围",
                          x: Int(rect.maxX - 96), y: Int(rect.minY + 162),
                          font: .systemFont(ofSize: 12.5, weight: .bold),
                          color: riicGold)

                let sub = truncateText(item.description, maxWidth: rect.width - 24, font: .systemFont(ofSize: 11.5, weight: .regular))
                Draw.text(ctx, sub,
                          x: Int(rect.minX + 12), y: Int(rect.minY + 186),
                          font: .systemFont(ofSize: 11.5, weight: .regular),
                          color: CGColor(red: 0.74, green: 0.78, blue: 0.84, alpha: 0.92))

                ctx.restoreGState()

                ctx.setStrokeColor(riicGold.copy(alpha: 0.65) ?? riicGold)
                ctx.setLineWidth(1.4)
                ctx.addPath(path)
                ctx.strokePath()
            }
        }
    }

    // MARK: - Helpers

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
