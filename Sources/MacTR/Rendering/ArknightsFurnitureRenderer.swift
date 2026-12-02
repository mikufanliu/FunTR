// ArknightsFurnitureRenderer.swift — 1920 × 480 Arknights RIIC Dormitory & Furniture Showroom Renderer (罗德岛基建宿舍样板间展台)
//
// Features two authentic Rhodes Island RIIC Base Dormitory showcase modes:
//   · Mode 1 (.panoramicShowroom): Dwell-and-Glide spotlight (~5.0s pause per dormitory theme, then smooth glide to next),
//     featuring a 1180 × 436 wide panoramic dormitory room showcase on the left (`x: 28 .. 1220, y: 20 .. 460`) with glowing
//     Orange/Gold Ambiance Score Badge (`★ 氛围值 5000`), `RIIC DORMITORY` status bar, and warm interior lighting vignette;
//     paired with the Right RIIC Theme Specification & Furniture Manifest Panel (`x: 1244 .. 1896, y: 20 .. 460`) displaying
//     Theme Name (`24pt heavy`), Event/Series tag, Total Ambiance Score (`5000 MAX`), Piece Count (`全套 N 件家具`),
//     Official Theme Lore (`description`), Signature Furniture Pieces List (`核心陈设清单`), and Next Theme Preview Thumbnail.
//   · Mode 2 (.dormitoryGrid): Two-row horizontal scrolling gallery (`colW = 616, cardH = 216`, 3 wide panoramic rooms per row
//     × 2 rows = 6 full dormitory rooms visible at once), each with a floating glass footer bar showing Theme Name, `★ 5000 氛围`,
//     and official theme description.
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

/**
 * Renderer for the Arknights RIIC Base Dormitory & Furniture Theme Showroom on the 1920 × 480 display.
 *
 * @author liuyuxiang
 */
final class ArknightsFurnitureRenderer {
    /**
     * Display layout modes for the RIIC Dormitory & Furniture Showroom.
     */
    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case panoramicShowroom = "罗德岛基建样板间全景展台 (中央超大宿舍实景 + 氛围值/家具清单)"
        case dormitoryGrid     = "基建宿舍主题双排长卷 (双排全景房间画廊)"

        var id: String {
            return rawValue
        }
    }

    private var cycleCursor: Double = 0.0
    private var gridScrollPx: Double = 0.0
    private var lastRenderTime: Double = 0.0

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
        let filtered = ArknightsFurnitureAsset.themes.filter { item in
            return enabledSet.contains(item.id)
        }
        let activeThemes = filtered.isEmpty ? ArknightsFurnitureAsset.themes : filtered
        guard !activeThemes.isEmpty else {
            return
        }

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if activeThemes.count > 1 && speed > 0.1 {
            // At default speed 30.0, each cycle is 6.2s (~5.0s stationary dwell + 1.2s smooth glide)
            let cyclesPerSec = speed / 186.0
            cycleCursor = (cycleCursor + dt * cyclesPerSec).truncatingRemainder(dividingBy: Double(activeThemes.count))
        }

        if Self.layoutMode == .panoramicShowroom {
            drawPanoramicShowroomMode(ctx, themes: activeThemes, time: time, reducedMotion: reducedMotion)
        } else {
            drawDormitoryGridMode(ctx, themes: activeThemes, dt: dt, speed: speed, time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - Mode 1: 1920 × 480 RIIC Dormitory Panoramic Showroom

    private func drawPanoramicShowroomMode(_ ctx: CGContext, themes: [ArknightsFurnitureAsset.FurnitureThemeItem],
                                           time: Double, reducedMotion: Bool) {
        let count = themes.count
        let baseIdx = ((Int(floor(cycleCursor)) % count) + count) % count
        let nextIdx = (baseIdx + 1) % count
        let rawPhase = cycleCursor - floor(cycleCursor)

        // Dwell-and-Glide easing: pauses ~5.0s (first 80% of cycle), then glides smoothly during final 20%
        let dwellRatio: Double = 0.80
        let easedFrac: Double
        if rawPhase < dwellRatio {
            easedFrac = 0.0
        } else {
            let t = (rawPhase - dwellRatio) / (1.0 - dwellRatio)
            easedFrac = t * t * (3.0 - 2.0 * t)
        }

        let currentTheme = themes[baseIdx]
        let nextTheme = themes[nextIdx]

        // 1. Background: Subtle darkened panoramic room ambiance + RIIC architectural blueprint lines
        drawRIICBlueprintBackdrop(ctx, currentTheme: currentTheme, nextTheme: nextTheme, transitionFrac: easedFrac, index: baseIdx, time: time)

        // 2. Center-Left Panoramic Dormitory Room Showcase (`x: 28 .. 1220, y: 20 .. 460`)
        let showcaseOuterRect = CGRect(x: 28, y: 20, width: 1192, height: 440)
        drawPanoramicDormitoryShowcase(ctx,
                                       currentTheme: currentTheme,
                                       nextTheme: nextTheme,
                                       transitionFrac: easedFrac,
                                       themeIndex: baseIdx,
                                       totalCount: count,
                                       outerRect: showcaseOuterRect,
                                       time: time,
                                       reducedMotion: reducedMotion)

        // 3. Right RIIC Theme Specification & Furniture Manifest Panel (`x: 1244 .. 1896, y: 20 .. 460`)
        let manifestRect = CGRect(x: 1244, y: 20, width: 652, height: 440)
        let activeDisplayTheme = easedFrac > 0.55 ? nextTheme : currentTheme
        let previewNextTheme = easedFrac > 0.55 ? themes[(nextIdx + 1) % count] : nextTheme
        let displayIdx = easedFrac > 0.55 ? nextIdx : baseIdx
        drawRIICManifestPanel(ctx,
                              theme: activeDisplayTheme,
                              nextTheme: previewNextTheme,
                              themeIndex: displayIdx,
                              totalCount: count,
                              transitionFrac: easedFrac,
                              rect: manifestRect,
                              time: time,
                              reducedMotion: reducedMotion)
    }

    // MARK: - RIIC Base Architectural Blueprint Backdrop

    private func drawRIICBlueprintBackdrop(_ ctx: CGContext,
                                           currentTheme: ArknightsFurnitureAsset.FurnitureThemeItem,
                                           nextTheme: ArknightsFurnitureAsset.FurnitureThemeItem,
                                           transitionFrac: Double,
                                           index: Int,
                                           time: Double) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)

        // Base room wallpaper / panoramic ambiance layer
        if RoomAsset.count > 0 {
            let roomImg = RoomAsset.images[index % RoomAsset.count]
            drawCGImage(ctx, roomImg, in: fullRect)
            ctx.saveGState()
            ctx.setAlpha(0.76)
            drawCGImage(ctx, currentTheme.bannerImage, in: fullRect)
            ctx.restoreGState()
        } else {
            drawCGImage(ctx, currentTheme.bannerImage, in: fullRect)
        }

        if transitionFrac > 0.01 && currentTheme.id != nextTheme.id {
            ctx.saveGState()
            ctx.setAlpha(CGFloat(transitionFrac * 0.76))
            drawCGImage(ctx, nextTheme.bannerImage, in: fullRect)
            ctx.restoreGState()
        }

        // Dark obsidian-slate RIIC architectural wash so foreground panels pop with high contrast
        let topWash = CGColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 0.86)
        let midWash = CGColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 0.80)
        let botWash = CGColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 0.90)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [topWash, midWash, botWash] as CFArray,
                                 locations: [0.0, 0.5, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: 0, y: 0),
                                   end: CGPoint(x: 0, y: 480),
                                   options: [])
        }

        // Architectural blueprint grid lines
        let gridStroke = CGColor(red: 0.96, green: 0.68, blue: 0.22, alpha: 0.055)
        ctx.setStrokeColor(gridStroke)
        ctx.setLineWidth(1.0)
        var gx: CGFloat = 0.0
        while gx <= 1920.0 {
            ctx.move(to: CGPoint(x: gx, y: 0))
            ctx.addLine(to: CGPoint(x: gx, y: 480))
            gx += 48.0
        }
        var gy: CGFloat = 0.0
        while gy <= 480.0 {
            ctx.move(to: CGPoint(x: 0, y: gy))
            ctx.addLine(to: CGPoint(x: 1920, y: gy))
            gy += 48.0
        }
        ctx.strokePath()

        // Diagonal RIIC hazard / blueprint measurement lines in margins
        let blueprintGold = CGColor(red: 0.98, green: 0.72, blue: 0.24, alpha: 0.16)
        Draw.line(ctx, from: CGPoint(x: 14, y: 8), to: CGPoint(x: 1906, y: 8), color: blueprintGold, width: 1.0)
        Draw.line(ctx, from: CGPoint(x: 14, y: 472), to: CGPoint(x: 1906, y: 472), color: blueprintGold, width: 1.0)

        // Subtle watermark header in top architectural margin
        Draw.text(ctx, "RIIC // DORMITORY AMBIANCE ARCHIVE · RHODES ISLAND BASE INFRASTRUCTURE",
                  x: 32, y: 4,
                  font: .monospacedSystemFont(ofSize: 9.5, weight: .bold),
                  color: CGColor(red: 0.96, green: 0.74, blue: 0.34, alpha: 0.42))
    }

    // MARK: - Center-Left Panoramic Dormitory Room Showcase (`x: 28 .. 1220, y: 20 .. 460`)

    private func drawPanoramicDormitoryShowcase(_ ctx: CGContext,
                                                currentTheme: ArknightsFurnitureAsset.FurnitureThemeItem,
                                                nextTheme: ArknightsFurnitureAsset.FurnitureThemeItem,
                                                transitionFrac: Double,
                                                themeIndex: Int,
                                                totalCount: Int,
                                                outerRect: CGRect,
                                                time: Double,
                                                reducedMotion: Bool) {
        let cornerRadius: CGFloat = 12.0
        let outerPath = CGPath(roundedRect: outerRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

        let goldAccent = CGColor(red: 0.99, green: 0.74, blue: 0.22, alpha: 1.0)
        let orangeGlow = CGColor(red: 0.98, green: 0.54, blue: 0.12, alpha: 0.85)

        // Outer dark metallic housing fill
        ctx.saveGState()
        ctx.addPath(outerPath)
        ctx.clip()
        ctx.setFillColor(CGColor(red: 0.05, green: 0.06, blue: 0.08, alpha: 0.96))
        ctx.fill(outerRect)

        // Inner wide panoramic dormitory room render (`1180 × 436`)
        let roomRect = CGRect(x: outerRect.minX + 6.0, y: outerRect.minY + 2.0, width: 1180.0, height: 436.0)
        let roomPath = CGPath(roundedRect: roomRect, cornerWidth: 9.0, cornerHeight: 9.0, transform: nil)
        ctx.saveGState()
        ctx.addPath(roomPath)
        ctx.clip()

        // Smooth horizontal Dwell-and-Glide slide inside the 1180×436 viewport
        if transitionFrac <= 0.001 || currentTheme.id == nextTheme.id {
            // Subtle breathing camera pan when dwelling
            let panX: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 0.45) * 6.0)
            let expandedRect = roomRect.insetBy(dx: -8.0, dy: -3.0).offsetBy(dx: panX, dy: 0.0)
            drawCGImage(ctx, currentTheme.bannerImage, in: expandedRect)
        } else {
            let slideOffset = CGFloat(transitionFrac) * roomRect.width
            let currRect = roomRect.offsetBy(dx: -slideOffset, dy: 0.0)
            let nxtRect = roomRect.offsetBy(dx: roomRect.width - slideOffset, dy: 0.0)
            drawCGImage(ctx, currentTheme.bannerImage, in: currRect)
            drawCGImage(ctx, nextTheme.bannerImage, in: nxtRect)

            // Glowing vertical laser scan seam between sliding rooms
            let seamX = roomRect.maxX - slideOffset
            Draw.line(ctx,
                      from: CGPoint(x: seamX, y: roomRect.minY),
                      to: CGPoint(x: seamX, y: roomRect.maxY),
                      color: goldAccent,
                      width: 2.5)
        }

        // Subtle warm interior lighting vignette at top and bottom of the room render
        let topVig = CGColor(red: 0.04, green: 0.04, blue: 0.06, alpha: 0.62)
        let clearMid = CGColor(red: 0.98, green: 0.76, blue: 0.36, alpha: 0.03)
        let botVig = CGColor(red: 0.03, green: 0.03, blue: 0.05, alpha: 0.74)
        if let vigGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                    colors: [topVig, clearMid, clearMid, botVig] as CFArray,
                                    locations: [0.0, 0.16, 0.78, 1.0]) {
            ctx.drawLinearGradient(vigGrad,
                                   start: CGPoint(x: roomRect.midX, y: roomRect.minY),
                                   end: CGPoint(x: roomRect.midX, y: roomRect.maxY),
                                   options: [])
        }

        // Warm interior ceiling spotlight glow in the upper center
        let warmCore = CGColor(red: 1.00, green: 0.84, blue: 0.44, alpha: 0.14)
        let warmEdge = CGColor(red: 1.00, green: 0.72, blue: 0.24, alpha: 0.0)
        if let spotGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: [warmCore, warmEdge] as CFArray,
                                     locations: [0.0, 1.0]) {
            let lightCenter = CGPoint(x: roomRect.midX, y: roomRect.minY + 40.0)
            ctx.drawRadialGradient(spotGrad,
                                   startCenter: lightCenter, startRadius: 10.0,
                                   endCenter: lightCenter, endRadius: 360.0,
                                   options: [])
        }

        let displayedTheme = transitionFrac > 0.55 ? nextTheme : currentTheme
        let displayedIdx = transitionFrac > 0.55 ? ((themeIndex + 1) % totalCount) : themeIndex

        // Top-Left `RIIC DORMITORY` architectural status bar overlay
        let statusBarRect = CGRect(x: roomRect.minX + 14.0, y: roomRect.minY + 12.0, width: 356.0, height: 32.0)
        let statusBarPath = CGPath(roundedRect: statusBarRect, cornerWidth: 6.0, cornerHeight: 6.0, transform: nil)
        ctx.setFillColor(CGColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 0.86))
        ctx.addPath(statusBarPath)
        ctx.fillPath()
        ctx.setStrokeColor(goldAccent.copy(alpha: 0.65) ?? goldAccent)
        ctx.setLineWidth(1.1)
        ctx.addPath(statusBarPath)
        ctx.strokePath()

        // Glowing amber status indicator dot
        let pulseAlpha: CGFloat = reducedMotion ? 0.95 : CGFloat(0.65 + 0.35 * (sin(time * 3.2) * 0.5 + 0.5))
        ctx.setFillColor(CGColor(red: 1.00, green: 0.72, blue: 0.18, alpha: pulseAlpha))
        ctx.fillEllipse(in: CGRect(x: statusBarRect.minX + 11.0, y: statusBarRect.midY - 4.5, width: 9.0, height: 9.0))

        Draw.text(ctx, "RIIC DORMITORY // 0\(displayedIdx % 4 + 1) 号基建宿舍实景",
                  x: Int(statusBarRect.minX + 26.0), y: Int(statusBarRect.minY + 8.0),
                  font: .monospacedDigitSystemFont(ofSize: 12.0, weight: .bold),
                  color: CGColor(red: 0.96, green: 0.95, blue: 0.90, alpha: 0.98))

        // Top-Right Glowing Orange/Gold Ambiance Score Badge (`★ 氛围值 5000`)
        let badgeW: CGFloat = 178.0
        let badgeH: CGFloat = 36.0
        let badgeRect = CGRect(x: roomRect.maxX - badgeW - 14.0, y: roomRect.minY + 12.0, width: badgeW, height: badgeH)
        let badgePath = CGPath(roundedRect: badgeRect, cornerWidth: 8.0, cornerHeight: 8.0, transform: nil)

        // Outer amber halo behind the Ambiance Score Badge
        let haloRect = badgeRect.insetBy(dx: -4.0, dy: -4.0)
        let haloPath = CGPath(roundedRect: haloRect, cornerWidth: 10.0, cornerHeight: 10.0, transform: nil)
        ctx.setFillColor(CGColor(red: 1.00, green: 0.62, blue: 0.12, alpha: 0.24))
        ctx.addPath(haloPath)
        ctx.fillPath()

        let badgeTop = CGColor(red: 0.98, green: 0.62, blue: 0.12, alpha: 0.96)
        let badgeBot = CGColor(red: 0.82, green: 0.38, blue: 0.06, alpha: 0.96)
        ctx.saveGState()
        ctx.addPath(badgePath)
        ctx.clip()
        if let bGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [badgeTop, badgeBot] as CFArray,
                                  locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(bGrad,
                                   start: CGPoint(x: badgeRect.minX, y: badgeRect.minY),
                                   end: CGPoint(x: badgeRect.maxX, y: badgeRect.maxY),
                                   options: [])
        }
        ctx.restoreGState()

        ctx.setStrokeColor(CGColor(red: 1.00, green: 0.90, blue: 0.58, alpha: 0.95))
        ctx.setLineWidth(1.5)
        ctx.addPath(badgePath)
        ctx.strokePath()

        Draw.centeredText(ctx, "★ 氛围值 \(displayedTheme.comfort)",
                          cx: Int(badgeRect.midX), y: Int(badgeRect.minY + 8.0),
                          font: .monospacedDigitSystemFont(ofSize: 15.0, weight: .heavy),
                          color: CGColor(red: 1.00, green: 0.98, blue: 0.92, alpha: 1.0))

        // Bottom-Left Floating Architectural Caption Strip inside the Panoramic Viewport
        let footerRect = CGRect(x: roomRect.minX + 14.0, y: roomRect.maxY - 46.0, width: roomRect.width - 28.0, height: 34.0)
        let footerPath = CGPath(roundedRect: footerRect, cornerWidth: 7.0, cornerHeight: 7.0, transform: nil)
        ctx.setFillColor(CGColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 0.82))
        ctx.addPath(footerPath)
        ctx.fillPath()
        ctx.setStrokeColor(goldAccent.copy(alpha: 0.45) ?? goldAccent)
        ctx.setLineWidth(1.0)
        ctx.addPath(footerPath)
        ctx.strokePath()

        Draw.text(ctx, "THEME // \(displayedTheme.name)",
                  x: Int(footerRect.minX + 14.0), y: Int(footerRect.minY + 8.0),
                  font: .systemFont(ofSize: 14.0, weight: .heavy),
                  color: goldAccent)

        let subInfo = truncateText("\(displayedTheme.subName)  ·  全套 \(displayedTheme.pieceCount) 件陈设家具",
                                   maxWidth: 680.0,
                                   font: .systemFont(ofSize: 12.0, weight: .semibold))
        Draw.text(ctx, subInfo,
                  x: Int(footerRect.minX + 270.0), y: Int(footerRect.minY + 9.0),
                  font: .systemFont(ofSize: 12.0, weight: .semibold),
                  color: CGColor(red: 0.88, green: 0.90, blue: 0.94, alpha: 0.94))

        let idxCounter = String(format: "%02d / %02d", displayedIdx + 1, totalCount)
        Draw.text(ctx, idxCounter,
                  x: Int(footerRect.maxX - 68.0), y: Int(footerRect.minY + 9.0),
                  font: .monospacedDigitSystemFont(ofSize: 12.0, weight: .bold),
                  color: CGColor(red: 0.98, green: 0.82, blue: 0.44, alpha: 0.95))

        ctx.restoreGState()
        ctx.restoreGState()

        // Ornate Rhodes Island RIIC architectural double frame + corner brackets around `outerRect`
        ctx.setStrokeColor(goldAccent.copy(alpha: 0.78) ?? goldAccent)
        ctx.setLineWidth(1.8)
        ctx.addPath(outerPath)
        ctx.strokePath()

        drawCornerBrackets(ctx, rect: outerRect.insetBy(dx: 3.0, dy: 3.0), length: 18.0, color: orangeGlow, lineWidth: 2.4)
    }

    // MARK: - Right RIIC Theme Specification & Furniture Manifest Panel (`x: 1244 .. 1896, y: 20 .. 460`)

    private func drawRIICManifestPanel(_ ctx: CGContext,
                                       theme: ArknightsFurnitureAsset.FurnitureThemeItem,
                                       nextTheme: ArknightsFurnitureAsset.FurnitureThemeItem,
                                       themeIndex: Int,
                                       totalCount: Int,
                                       transitionFrac: Double,
                                       rect: CGRect,
                                       time: Double,
                                       reducedMotion: Bool) {
        let cornerRadius: CGFloat = 12.0
        let panelPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

        let goldAccent = CGColor(red: 0.99, green: 0.75, blue: 0.24, alpha: 1.0)
        let amberSoft = CGColor(red: 0.96, green: 0.84, blue: 0.56, alpha: 0.95)
        let cyanTag = CGColor(red: 0.38, green: 0.82, blue: 0.96, alpha: 1.0)

        ctx.saveGState()
        ctx.addPath(panelPath)
        ctx.clip()

        // 1. Rich dark tactical glass surface
        let bgTop = CGColor(red: 0.08, green: 0.09, blue: 0.13, alpha: 0.95)
        let bgBot = CGColor(red: 0.05, green: 0.06, blue: 0.08, alpha: 0.97)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [bgTop, bgBot] as CFArray,
                                 locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: rect.minX, y: rect.minY),
                                   end: CGPoint(x: rect.maxX, y: rect.maxY),
                                   options: [])
        }

        // Top gold RIIC header strip
        let headerStrip = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 4.0)
        ctx.setFillColor(goldAccent)
        ctx.fill(headerStrip)

        let padX = rect.minX + 22.0
        let contentW = rect.width - 44.0

        // 2. Top Series / Event Tag Pill + Archive Code
        let seriesPillW = min(contentW - 110.0, CGFloat(theme.subName.count) * 9.5 + 24.0)
        let seriesPill = CGRect(x: padX, y: rect.minY + 16.0, width: max(180.0, seriesPillW), height: 22.0)
        let seriesPath = CGPath(roundedRect: seriesPill, cornerWidth: 5.0, cornerHeight: 5.0, transform: nil)
        ctx.setFillColor(CGColor(red: 0.98, green: 0.68, blue: 0.16, alpha: 0.16))
        ctx.addPath(seriesPath)
        ctx.fillPath()
        ctx.setStrokeColor(goldAccent.copy(alpha: 0.65) ?? goldAccent)
        ctx.setLineWidth(1.0)
        ctx.addPath(seriesPath)
        ctx.strokePath()

        let subLabel = truncateText(theme.subName, maxWidth: seriesPill.width - 16.0, font: .systemFont(ofSize: 11.0, weight: .bold))
        Draw.text(ctx, subLabel,
                  x: Int(seriesPill.minX + 8.0), y: Int(seriesPill.minY + 4.0),
                  font: .systemFont(ofSize: 11.0, weight: .bold),
                  color: goldAccent)

        Draw.text(ctx, "RIIC-SET-\(String(format: "%02d", themeIndex + 1))",
                  x: Int(rect.maxX - 104.0), y: Int(rect.minY + 20.0),
                  font: .monospacedDigitSystemFont(ofSize: 11.0, weight: .bold),
                  color: CGColor(red: 0.64, green: 0.68, blue: 0.76, alpha: 0.85))

        // 3. Theme Name (`24pt heavy`)
        let titleStr = truncateText(theme.name, maxWidth: contentW, font: .systemFont(ofSize: 24.0, weight: .heavy))
        Draw.text(ctx, titleStr,
                  x: Int(padX), y: Int(rect.minY + 46.0),
                  font: .systemFont(ofSize: 24.0, weight: .heavy),
                  color: CGColor(red: 0.99, green: 0.97, blue: 0.92, alpha: 1.0))

        // 4. Total Ambiance Score (`5000 MAX`) & Piece Count (`全套 N 件家具`) Badges
        let statY = rect.minY + 84.0
        let ambBox = CGRect(x: padX, y: statY, width: 204.0, height: 34.0)
        let ambPath = CGPath(roundedRect: ambBox, cornerWidth: 6.0, cornerHeight: 6.0, transform: nil)
        ctx.setFillColor(CGColor(red: 0.24, green: 0.16, blue: 0.06, alpha: 0.92))
        ctx.addPath(ambPath)
        ctx.fillPath()
        ctx.setStrokeColor(goldAccent.copy(alpha: 0.85) ?? goldAccent)
        ctx.setLineWidth(1.2)
        ctx.addPath(ambPath)
        ctx.strokePath()

        Draw.text(ctx, "★ 氛围值 \(theme.comfort) MAX",
                  x: Int(ambBox.minX + 12.0), y: Int(ambBox.minY + 8.0),
                  font: .monospacedDigitSystemFont(ofSize: 13.5, weight: .heavy),
                  color: goldAccent)

        let pieceBox = CGRect(x: ambBox.maxX + 12.0, y: statY, width: 172.0, height: 34.0)
        let piecePath = CGPath(roundedRect: pieceBox, cornerWidth: 6.0, cornerHeight: 6.0, transform: nil)
        ctx.setFillColor(CGColor(red: 0.08, green: 0.15, blue: 0.22, alpha: 0.90))
        ctx.addPath(piecePath)
        ctx.fillPath()
        ctx.setStrokeColor(cyanTag.copy(alpha: 0.70) ?? cyanTag)
        ctx.setLineWidth(1.1)
        ctx.addPath(piecePath)
        ctx.strokePath()

        Draw.text(ctx, "全套 \(theme.pieceCount) 件家具",
                  x: Int(pieceBox.minX + 14.0), y: Int(pieceBox.minY + 8.0),
                  font: .systemFont(ofSize: 13.0, weight: .bold),
                  color: cyanTag)

        let recoveryBox = CGRect(x: pieceBox.maxX + 12.0, y: statY, width: contentW - 400.0, height: 34.0)
        let recoveryPath = CGPath(roundedRect: recoveryBox, cornerWidth: 6.0, cornerHeight: 6.0, transform: nil)
        ctx.setFillColor(CGColor(red: 0.11, green: 0.13, blue: 0.18, alpha: 0.90))
        ctx.addPath(recoveryPath)
        ctx.fillPath()
        ctx.setStrokeColor(CGColor(red: 0.45, green: 0.50, blue: 0.60, alpha: 0.55))
        ctx.setLineWidth(1.0)
        ctx.addPath(recoveryPath)
        ctx.strokePath()

        Draw.centeredText(ctx, "心情恢复 +2.0/h",
                          cx: Int(recoveryBox.midX), y: Int(recoveryBox.minY + 9.0),
                          font: .monospacedDigitSystemFont(ofSize: 12.0, weight: .semibold),
                          color: CGColor(red: 0.84, green: 0.88, blue: 0.94, alpha: 0.92))

        // 5. Official Theme Lore (`description`) in an architectural quote box
        let loreBoxY = rect.minY + 128.0
        let loreBoxH: CGFloat = 76.0
        let loreBoxRect = CGRect(x: padX, y: loreBoxY, width: contentW, height: loreBoxH)
        let loreBoxPath = CGPath(roundedRect: loreBoxRect, cornerWidth: 6.0, cornerHeight: 6.0, transform: nil)
        ctx.setFillColor(CGColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 0.85))
        ctx.addPath(loreBoxPath)
        ctx.fillPath()
        Draw.line(ctx,
                  from: CGPoint(x: loreBoxRect.minX, y: loreBoxRect.minY + 4.0),
                  to: CGPoint(x: loreBoxRect.minX, y: loreBoxRect.maxY - 4.0),
                  color: goldAccent,
                  width: 3.0)

        let loreLines = wrapText(theme.description, maxWidth: contentW - 24.0, font: .systemFont(ofSize: 12.5, weight: .medium), maxLines: 3)
        for (idx, line) in loreLines.enumerated() {
            Draw.text(ctx, line,
                      x: Int(loreBoxRect.minX + 12.0), y: Int(loreBoxRect.minY + 9.0 + CGFloat(idx) * 20.0),
                      font: .systemFont(ofSize: 12.5, weight: .medium),
                      color: CGColor(red: 0.88, green: 0.90, blue: 0.94, alpha: 0.95))
        }

        // 6. Signature Furniture Pieces List (`核心陈设清单`) in sleek tactical tags
        let manifestHeaderY = loreBoxRect.maxY + 12.0
        Draw.text(ctx, "核心陈设清单 // SIGNATURE FURNITURE MANIFEST",
                  x: Int(padX), y: Int(manifestHeaderY),
                  font: .systemFont(ofSize: 11.5, weight: .bold),
                  color: amberSoft)

        Draw.line(ctx,
                  from: CGPoint(x: padX + 278.0, y: manifestHeaderY + 7.0),
                  to: CGPoint(x: rect.maxX - 22.0, y: manifestHeaderY + 7.0),
                  color: goldAccent.copy(alpha: 0.35) ?? goldAccent,
                  width: 1.0)

        let tagsStartY = manifestHeaderY + 22.0
        drawFurniturePieceTags(ctx, pieces: theme.highlightPieces, startX: padX, startY: tagsStartY, maxWidth: contentW, accent: goldAccent)

        // 7. Bottom Next Dormitory Theme Preview Strip (`x: padX, y: rect.maxY - 102 .. rect.maxY - 14`)
        let nextCardY = rect.maxY - 102.0
        let nextCardRect = CGRect(x: padX, y: nextCardY, width: contentW, height: 88.0)
        let nextCardPath = CGPath(roundedRect: nextCardRect, cornerWidth: 8.0, cornerHeight: 8.0, transform: nil)
        ctx.setFillColor(CGColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 0.92))
        ctx.addPath(nextCardPath)
        ctx.fillPath()
        ctx.setStrokeColor(goldAccent.copy(alpha: 0.42) ?? goldAccent)
        ctx.setLineWidth(1.1)
        ctx.addPath(nextCardPath)
        ctx.strokePath()

        // Thumbnail of the next dormitory theme (`220 × 74`)
        let thumbRect = CGRect(x: nextCardRect.minX + 7.0, y: nextCardRect.minY + 7.0, width: 220.0, height: 74.0)
        let thumbPath = CGPath(roundedRect: thumbRect, cornerWidth: 5.0, cornerHeight: 5.0, transform: nil)
        ctx.saveGState()
        ctx.addPath(thumbPath)
        ctx.clip()
        drawCGImage(ctx, nextTheme.bannerImage, in: thumbRect)
        ctx.restoreGState()
        ctx.setStrokeColor(goldAccent.copy(alpha: 0.55) ?? goldAccent)
        ctx.setLineWidth(1.0)
        ctx.addPath(thumbPath)
        ctx.strokePath()

        let nextTextX = thumbRect.maxX + 14.0
        let nextTextW = nextCardRect.maxX - nextTextX - 12.0

        Draw.text(ctx, "NEXT DORMITORY // 下一间样板宿舍预览",
                  x: Int(nextTextX), y: Int(nextCardRect.minY + 10.0),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .bold),
                  color: cyanTag)

        let nextTitle = truncateText(nextTheme.name, maxWidth: nextTextW, font: .systemFont(ofSize: 16.5, weight: .heavy))
        Draw.text(ctx, nextTitle,
                  x: Int(nextTextX), y: Int(nextCardRect.minY + 28.0),
                  font: .systemFont(ofSize: 16.5, weight: .heavy),
                  color: CGColor(red: 0.97, green: 0.95, blue: 0.90, alpha: 0.98))

        let nextMeta = truncateText("★ \(nextTheme.comfort) 氛围  ·  \(nextTheme.pieceCount) 件家具  ·  \(nextTheme.subName)",
                                    maxWidth: nextTextW,
                                    font: .systemFont(ofSize: 11.5, weight: .medium))
        Draw.text(ctx, nextMeta,
                  x: Int(nextTextX), y: Int(nextCardRect.minY + 54.0),
                  font: .systemFont(ofSize: 11.5, weight: .medium),
                  color: amberSoft)

        // Dwell cycle progress bar along the bottom of the Next Preview card
        let rawPhase = cycleCursor - floor(cycleCursor)
        Draw.bar(ctx,
                 x: Int(nextTextX),
                 y: Int(nextCardRect.maxY - 11.0),
                 w: Int(nextTextW),
                 h: 4,
                 percent: rawPhase * 100.0,
                 color: goldAccent,
                 bg: CGColor(red: 0.16, green: 0.18, blue: 0.24, alpha: 0.9))

        ctx.restoreGState()

        // Outer metallic border around the Manifest Panel
        ctx.setStrokeColor(goldAccent.copy(alpha: 0.72) ?? goldAccent)
        ctx.setLineWidth(1.6)
        ctx.addPath(panelPath)
        ctx.strokePath()
    }

    private func drawFurniturePieceTags(_ ctx: CGContext,
                                        pieces: [String],
                                        startX: CGFloat,
                                        startY: CGFloat,
                                        maxWidth: CGFloat,
                                        accent: CGColor) {
        let tagFont = NSFont.systemFont(ofSize: 12.0, weight: .semibold)
        let tagH: CGFloat = 26.0
        let gapX: CGFloat = 8.0
        let gapY: CGFloat = 8.0

        var curX = startX
        var curY = startY
        var row = 0

        for (idx, piece) in pieces.enumerated() {
            let label = "◆ \(piece)"
            let textW = (label as NSString).size(withAttributes: [.font: tagFont]).width
            let pillW = min(maxWidth, textW + 20.0)

            if curX + pillW > startX + maxWidth && curX > startX {
                row += 1
                if row >= 2 {
                    break
                }
                curX = startX
                curY += tagH + gapY
            }

            let pillRect = CGRect(x: curX, y: curY, width: pillW, height: tagH)
            let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 6.0, cornerHeight: 6.0, transform: nil)
            let isPrimary = idx == 0
            ctx.setFillColor(isPrimary
                             ? CGColor(red: 0.24, green: 0.18, blue: 0.08, alpha: 0.92)
                             : CGColor(red: 0.12, green: 0.14, blue: 0.19, alpha: 0.92))
            ctx.addPath(pillPath)
            ctx.fillPath()

            ctx.setStrokeColor(isPrimary
                               ? (accent.copy(alpha: 0.85) ?? accent)
                               : CGColor(red: 0.42, green: 0.48, blue: 0.58, alpha: 0.65))
            ctx.setLineWidth(1.1)
            ctx.addPath(pillPath)
            ctx.strokePath()

            Draw.text(ctx, label,
                      x: Int(pillRect.minX + 10.0), y: Int(pillRect.minY + 5.0),
                      font: tagFont,
                      color: isPrimary
                          ? accent
                          : CGColor(red: 0.92, green: 0.94, blue: 0.98, alpha: 0.96))

            curX += pillW + gapX
        }
    }

    // MARK: - Mode 2: Two-Row Panoramic Dormitory Gallery (`colW = 616, cardH = 216`)

    private func drawDormitoryGridMode(_ ctx: CGContext,
                                       themes: [ArknightsFurnitureAsset.FurnitureThemeItem],
                                       dt: Double,
                                       speed: Double,
                                       time: Double,
                                       reducedMotion: Bool) {
        var paddedThemes = themes
        if paddedThemes.count % 2 != 0, let first = paddedThemes.first {
            paddedThemes.append(first)
        }

        let colW: CGFloat = 616.0
        let cardH: CGFloat = 216.0
        let gapX: CGFloat = 14.0
        let pitch = Double(colW + gapX)
        let totalCols = max(1, paddedThemes.count / 2)
        let totalCycle = pitch * Double(totalCols)

        if totalCols > 3 && speed > 0.1 {
            gridScrollPx = (gridScrollPx + dt * speed).truncatingRemainder(dividingBy: totalCycle)
        } else if totalCols <= 3 {
            gridScrollPx = 0.0
        }

        let firstCol = Int(floor(gridScrollPx / pitch))
        let subOffset = gridScrollPx - Double(firstCol) * pitch
        let leftMargin: Double = 22.0

        // Backdrop using the first visible theme
        let leadTheme = paddedThemes[(firstCol * 2) % paddedThemes.count]
        drawRIICBlueprintBackdrop(ctx, currentTheme: leadTheme, nextTheme: leadTheme, transitionFrac: 0.0, index: firstCol, time: time)

        // Center divider rail between top and bottom dormitory rows at y = 240
        let railGold = CGColor(red: 0.96, green: 0.72, blue: 0.24, alpha: 0.42)
        Draw.line(ctx, from: CGPoint(x: 16, y: 240), to: CGPoint(x: 1904, y: 240), color: railGold, width: 1.5)

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 12, y: 10, width: 1896, height: 460))

        for slot in 0..<5 {
            let colIdx = (firstCol + slot) % totalCols
            let drawX = CGFloat(leftMargin + Double(slot) * pitch - subOffset)
            if drawX > 1930.0 || drawX + colW < -20.0 {
                continue
            }

            let topTheme = paddedThemes[(colIdx * 2) % paddedThemes.count]
            let botTheme = paddedThemes[(colIdx * 2 + 1) % paddedThemes.count]

            let topRect = CGRect(x: drawX, y: 14.0, width: colW, height: cardH)
            let botRect = CGRect(x: drawX, y: 250.0, width: colW, height: cardH)

            drawDormitoryGridCard(ctx, theme: topTheme, rect: topRect, index: colIdx * 2, time: time, reducedMotion: reducedMotion)
            drawDormitoryGridCard(ctx, theme: botTheme, rect: botRect, index: colIdx * 2 + 1, time: time, reducedMotion: reducedMotion)
        }

        ctx.restoreGState()
    }

    private func drawDormitoryGridCard(_ ctx: CGContext,
                                       theme: ArknightsFurnitureAsset.FurnitureThemeItem,
                                       rect: CGRect,
                                       index: Int,
                                       time: Double,
                                       reducedMotion: Bool) {
        let cornerRadius: CGFloat = 10.0
        let cardPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        let goldAccent = CGColor(red: 0.99, green: 0.75, blue: 0.24, alpha: 1.0)

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        // 1. Wide panoramic dormitory room render filling the card (`616 × 216`)
        drawCGImage(ctx, theme.bannerImage, in: rect)

        // 2. Top-Right Ambiance Score Badge (`★ 5000 氛围`)
        let badgeW: CGFloat = 118.0
        let badgeH: CGFloat = 24.0
        let badgeRect = CGRect(x: rect.maxX - badgeW - 10.0, y: rect.minY + 10.0, width: badgeW, height: badgeH)
        let badgePath = CGPath(roundedRect: badgeRect, cornerWidth: 6.0, cornerHeight: 6.0, transform: nil)
        ctx.setFillColor(CGColor(red: 0.14, green: 0.09, blue: 0.04, alpha: 0.90))
        ctx.addPath(badgePath)
        ctx.fillPath()
        ctx.setStrokeColor(goldAccent.copy(alpha: 0.90) ?? goldAccent)
        ctx.setLineWidth(1.2)
        ctx.addPath(badgePath)
        ctx.strokePath()

        Draw.centeredText(ctx, "★ \(theme.comfort) 氛围",
                          cx: Int(badgeRect.midX), y: Int(badgeRect.minY + 4.0),
                          font: .monospacedDigitSystemFont(ofSize: 12.0, weight: .heavy),
                          color: goldAccent)

        // 3. Top-Left Piece Count Pill
        let piecePill = CGRect(x: rect.minX + 10.0, y: rect.minY + 10.0, width: 92.0, height: 22.0)
        let piecePath = CGPath(roundedRect: piecePill, cornerWidth: 5.0, cornerHeight: 5.0, transform: nil)
        ctx.setFillColor(CGColor(red: 0.05, green: 0.07, blue: 0.10, alpha: 0.84))
        ctx.addPath(piecePath)
        ctx.fillPath()
        ctx.setStrokeColor(CGColor(red: 0.45, green: 0.80, blue: 0.96, alpha: 0.65))
        ctx.setLineWidth(1.0)
        ctx.addPath(piecePath)
        ctx.strokePath()

        Draw.centeredText(ctx, "全套 \(theme.pieceCount) 件",
                          cx: Int(piecePill.midX), y: Int(piecePill.minY + 4.0),
                          font: .systemFont(ofSize: 11.0, weight: .bold),
                          color: CGColor(red: 0.62, green: 0.88, blue: 0.98, alpha: 0.96))

        // 4. Floating Glass Footer Bar at bottom of card (`height: 60`)
        let footerH: CGFloat = 60.0
        let footerRect = CGRect(x: rect.minX, y: rect.maxY - footerH, width: rect.width, height: footerH)
        let footTop = CGColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 0.76)
        let footBot = CGColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 0.94)
        if let fGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [footTop, footBot] as CFArray,
                                  locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(fGrad,
                                   start: CGPoint(x: footerRect.midX, y: footerRect.minY),
                                   end: CGPoint(x: footerRect.midX, y: footerRect.maxY),
                                   options: [])
        }

        Draw.line(ctx,
                  from: CGPoint(x: footerRect.minX, y: footerRect.minY),
                  to: CGPoint(x: footerRect.maxX, y: footerRect.minY),
                  color: goldAccent.copy(alpha: 0.55) ?? goldAccent,
                  width: 1.1)

        // Theme Name + Highlights on row 1 of footer
        let titleStr = truncateText(theme.name, maxWidth: 250.0, font: .systemFont(ofSize: 16.0, weight: .heavy))
        Draw.text(ctx, titleStr,
                  x: Int(footerRect.minX + 12.0), y: Int(footerRect.minY + 6.0),
                  font: .systemFont(ofSize: 16.0, weight: .heavy),
                  color: CGColor(red: 0.99, green: 0.96, blue: 0.90, alpha: 1.0))

        let piecesPreview = theme.highlightPieces.prefix(3).joined(separator: " · ")
        let rightStr = truncateText(piecesPreview, maxWidth: 320.0, font: .systemFont(ofSize: 11.5, weight: .semibold))
        let rightW = (rightStr as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 11.5, weight: .semibold)]).width
        Draw.text(ctx, rightStr,
                  x: Int(footerRect.maxX - rightW - 12.0), y: Int(footerRect.minY + 9.0),
                  font: .systemFont(ofSize: 11.5, weight: .semibold),
                  color: CGColor(red: 0.96, green: 0.82, blue: 0.48, alpha: 0.92))

        // Theme Description on row 2 of footer
        let descStr = truncateText(theme.description, maxWidth: footerRect.width - 24.0, font: .systemFont(ofSize: 11.5, weight: .regular))
        Draw.text(ctx, descStr,
                  x: Int(footerRect.minX + 12.0), y: Int(footerRect.minY + 33.0),
                  font: .systemFont(ofSize: 11.5, weight: .regular),
                  color: CGColor(red: 0.80, green: 0.83, blue: 0.88, alpha: 0.92))

        ctx.restoreGState()

        // Outer metallic border
        ctx.setStrokeColor(goldAccent.copy(alpha: 0.72) ?? goldAccent)
        ctx.setLineWidth(1.5)
        ctx.addPath(cardPath)
        ctx.strokePath()
    }

    // MARK: - Helpers

    private func drawCornerBrackets(_ ctx: CGContext, rect: CGRect, length: CGFloat, color: CGColor, lineWidth: CGFloat) {
        ctx.setStrokeColor(color)
        ctx.setLineWidth(lineWidth)
        ctx.setLineCap(.square)

        let corners: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (rect.minX, rect.minY, 1.0, 1.0),
            (rect.maxX, rect.minY, -1.0, 1.0),
            (rect.minX, rect.maxY, 1.0, -1.0),
            (rect.maxX, rect.maxY, -1.0, -1.0)
        ]

        for (cx, cy, dx, dy) in corners {
            ctx.move(to: CGPoint(x: cx, y: cy))
            ctx.addLine(to: CGPoint(x: cx + length * dx, y: cy))
            ctx.move(to: CGPoint(x: cx, y: cy))
            ctx.addLine(to: CGPoint(x: cx, y: cy + length * dy))
        }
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
        ctx.scaleBy(x: 1.0, y: -1.0)
        ctx.draw(image, in: CGRect(x: 0.0, y: 0.0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }
}
