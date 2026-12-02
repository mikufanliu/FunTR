/**
 * ArknightsMusicRenderer.swift — 1920 × 480 Monster Siren Records (塞壬唱片-MSR) Visual Turntable & Album Wall Showcase
 *
 * Pure visual turntable & album sleeve gallery showcase on the 1920 × 480 LCD (纯视觉黑胶唱机与专辑封面墙，不播放任何音频):
 *   · Mode 1 (.turntableStage): Left Audiophile Rhodes Island × Monster Siren (`MSR // AUDIO ARCHIVE DECK`) Vinyl Turntable
 *     (390px platter spinning at 33⅓ RPM with circular cropped official album art label, S-shaped metallic tonearm,
 *     tilted current sleeve card, real tracklist, and 24-band color-matched live spectrum analyzer)
 *     + Right Two-Row Horizontal Scrolling Gallery of 48 Official MSR Square Album Sleeves (`196 × 212` cards with peeking vinyl discs).
 *   · Mode 2 (.albumWall): Full-screen 1920 × 480 two-row vinyl sleeve & half-slid-out grooved disc showcase wall.
 *
 * @author liuyuxiang
 */

import AppKit
import CoreGraphics
import Foundation

final class ArknightsMusicRenderer {
    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case turntableStage = "塞壬黑胶唱机展台 + 专辑封面画廊 (左唱机旋转 + 右封面墙)"
        case albumWall      = "塞壬唱片全屏封面墙 (双排48张官方EP封面长卷)"

        var id: String {
            return rawValue
        }
    }

    private var scrollOffsetPx: Double = 0.0
    private var lastRenderTime: Double = 0.0

    static var layoutMode: LayoutMode {
        get {
            let raw = UserDefaults.standard.string(forKey: "arknightsMusicLayoutMode") ?? LayoutMode.turntableStage.rawValue
            return LayoutMode(rawValue: raw) ?? .turntableStage
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "arknightsMusicLayoutMode")
        }
    }

    static var scrollSpeedPtsPerSec: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsMusicScrollSpeed") == nil {
                return 30.0
            }
            return UserDefaults.standard.double(forKey: "arknightsMusicScrollSpeed")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsMusicScrollSpeed")
        }
    }

    static var enabledAlbumIDs: Set<String> {
        get {
            guard let arr = UserDefaults.standard.stringArray(forKey: "arknightsEnabledAlbums"),
                  !arr.isEmpty else {
                return Set(ArknightsMusicAsset.albums.map(\.id))
            }
            return Set(arr)
        }
        set {
            UserDefaults.standard.set(Array(newValue).sorted(), forKey: "arknightsEnabledAlbums")
        }
    }

    /**
     * Render a single 1920 × 480 frame of the Monster Siren Records visual showcase.
     */
    func draw(_ ctx: CGContext, time: Double, reducedMotion: Bool) {
        let dt: Double
        if lastRenderTime == 0 || time < lastRenderTime {
            dt = 0.0
        } else {
            dt = min(0.25, time - lastRenderTime)
        }
        lastRenderTime = time

        let enabledSet = Self.enabledAlbumIDs
        let filtered = ArknightsMusicAsset.albums.filter { enabledSet.contains($0.id) }
        let activeAlbums = filtered.isEmpty ? ArknightsMusicAsset.albums : filtered

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if speed > 0.1 {
            scrollOffsetPx += dt * speed
        }

        if Self.layoutMode == .turntableStage {
            drawTurntableStageAndGallery(ctx, albums: activeAlbums, time: time, reducedMotion: reducedMotion)
        } else {
            drawFullAlbumWall(ctx, albums: activeAlbums, time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - Mode 1: Left Audiophile MSR Vinyl Turntable Deck + Right Two-Row Album Sleeve Gallery

    private func drawTurntableStageAndGallery(_ ctx: CGContext,
                                              albums: [ArknightsMusicAsset.AlbumItem],
                                              time: Double,
                                              reducedMotion: Bool) {
        guard !albums.isEmpty else {
            return
        }

        let cardW: CGFloat = 196.0
        let cardH: CGFloat = 212.0
        let gapX: CGFloat = 16.0
        let colPitch = Double(cardW + gapX)

        // At default scroll speed (30 pt/s), each column pitch (212 px) takes ~7.0s, or use a 6.0s spotlight cadence
        // synchronized with the column entering the left spotlight of the gallery!
        let exactCol = scrollOffsetPx / colPitch
        let colIdx = max(0, Int(floor(exactCol)))
        let colFrac = exactCol - Double(colIdx)

        // Alternate top/bottom row spotlight every half-column or step cleanly per column so every album gets featured:
        // Each column has 2 albums (top row = col * 2, bottom row = col * 2 + 1).
        // Let's step through `albums` every `colPitch * 0.85` (~6.0 seconds at 30pt/s) and highlight the matching card in the gallery!
        let spotlightPitch = colPitch * 0.85
        let exactSpot = scrollOffsetPx / spotlightPitch
        let spotStep = max(0, Int(floor(exactSpot)))
        let spotRawPhase = exactSpot - Double(spotStep)

        // Smooth cross-fade during the final 18% of each ~6 second turntable cycle
        let dwellPortion: Double = 0.82
        let transitionFrac: Double
        if spotRawPhase < dwellPortion {
            transitionFrac = 0.0
        } else {
            let u = (spotRawPhase - dwellPortion) / (1.0 - dwellPortion)
            transitionFrac = u * u * (3.0 - 2.0 * u)
        }

        // Synchronize the active turntable album with the leftmost visible column of the right gallery
        let activeIdx = (colIdx * 2 + (spotStep % 2)) % albums.count
        let nextIdx = (activeIdx + 1) % albums.count
        let currentAlbum = albums[activeIdx]
        let nextAlbum = albums[nextIdx]

        let blendedAccentRGB = (
            currentAlbum.accentColorRGB.0 * (1.0 - transitionFrac) + nextAlbum.accentColorRGB.0 * transitionFrac,
            currentAlbum.accentColorRGB.1 * (1.0 - transitionFrac) + nextAlbum.accentColorRGB.1 * transitionFrac,
            currentAlbum.accentColorRGB.2 * (1.0 - transitionFrac) + nextAlbum.accentColorRGB.2 * transitionFrac
        )

        // 1. Ambient Backdrop with Official Arknights UI Theme Texture + Color-Matched Acoustic Spotlight + MSR Grid
        drawAmbientMSRBackdrop(ctx,
                               activeIndex: activeIdx,
                               transitionFrac: transitionFrac,
                               accentRGB: blendedAccentRGB,
                               time: time)

        // 2. Left Audiophile Vinyl Turntable Deck (`x: 24 .. 784, y: 16 .. 464`)
        drawLeftTurntableDeck(ctx,
                              currentAlbum: currentAlbum,
                              nextAlbum: nextAlbum,
                              activeNumber: activeIdx + 1,
                              totalCount: albums.count,
                              transitionFrac: transitionFrac,
                              accentRGB: blendedAccentRGB,
                              time: time,
                              reducedMotion: reducedMotion)

        // 3. Right Two-Row Scrolling Album Cover Wall (`x: 804 .. 1904, y: 16 .. 464`)
        let galleryRect = CGRect(x: 804, y: 16, width: 1100, height: 448)
        drawRightAlbumGallery(ctx,
                              in: galleryRect,
                              albums: albums,
                              cardW: cardW,
                              cardH: cardH,
                              gapX: gapX,
                              colIdx: colIdx,
                              colFrac: colFrac,
                              activeAlbumId: currentAlbum.id,
                              accentRGB: blendedAccentRGB,
                              time: time,
                              reducedMotion: reducedMotion)
    }

    // MARK: - Ambient Backdrop (Official Arknights UI Theme + Dynamic Album Palette Spotlight + Acoustic Grid)

    private func drawAmbientMSRBackdrop(_ ctx: CGContext,
                                        activeIndex: Int,
                                        transitionFrac: Double,
                                        accentRGB: (Double, Double, Double),
                                        time: Double) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)

        // Base dark obsidian fill
        ctx.setFillColor(CGColor(red: 0.042, green: 0.045, blue: 0.055, alpha: 1.0))
        ctx.fill(fullRect)

        // Layer official Arknights UI theme texture at subtle opacity for authentic Rhodes Island / Terra atmosphere
        let themes = ArknightsSkinAsset.uiThemes
        if !themes.isEmpty {
            let idxA = activeIndex % themes.count
            let idxB = (activeIndex + 1) % themes.count
            ctx.saveGState()
            ctx.setAlpha(0.28)
            drawCGImage(ctx, themes[idxA].image, in: fullRect)
            if transitionFrac > 0.01 && idxA != idxB {
                ctx.setAlpha(CGFloat(0.28 * transitionFrac))
                drawCGImage(ctx, themes[idxB].image, in: fullRect)
            }
            ctx.restoreGState()
        }

        // Darkened acoustic studio vignette gradient
        let topDark = CGColor(red: 0.035, green: 0.038, blue: 0.048, alpha: 0.84)
        let botDark = CGColor(red: 0.022, green: 0.024, blue: 0.032, alpha: 0.92)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [topDark, botDark] as CFArray,
                                 locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: 0, y: 0),
                                   end: CGPoint(x: 0, y: 480),
                                   options: [])
        }

        // Dynamic radial spotlight behind the turntable platter & active album card in the album's vibrant palette
        let space = CGColorSpaceCreateDeviceRGB()
        let glowCore = CGColor(red: CGFloat(accentRGB.0),
                               green: CGFloat(accentRGB.1),
                               blue: CGFloat(accentRGB.2),
                               alpha: 0.28)
        let glowMid = CGColor(red: CGFloat(accentRGB.0 * 0.7),
                              green: CGFloat(accentRGB.1 * 0.7),
                              blue: CGFloat(accentRGB.2 * 0.7),
                              alpha: 0.09)
        let glowClear = CGColor(red: CGFloat(accentRGB.0),
                                green: CGFloat(accentRGB.1),
                                blue: CGFloat(accentRGB.2),
                                alpha: 0.0)
        if let radGrad = CGGradient(colorsSpace: space,
                                    colors: [glowCore, glowMid, glowClear] as CFArray,
                                    locations: [0.0, 0.48, 1.0]) {
            ctx.drawRadialGradient(radGrad,
                                   startCenter: CGPoint(x: 245, y: 245),
                                   startRadius: 10,
                                   endCenter: CGPoint(x: 340, y: 245),
                                   endRadius: 480,
                                   options: [])
        }

        // Subtle golden & cyan Monster Siren acoustic grid lines
        ctx.saveGState()
        let gridGold = CGColor(red: 0.86, green: 0.68, blue: 0.28, alpha: 0.065)
        ctx.setStrokeColor(gridGold)
        ctx.setLineWidth(1.0)
        var gx: CGFloat = 24.0
        while gx < 1920.0 {
            ctx.move(to: CGPoint(x: gx, y: 0))
            ctx.addLine(to: CGPoint(x: gx, y: 480))
            gx += 64.0
        }
        var gy: CGFloat = 32.0
        while gy < 480.0 {
            ctx.move(to: CGPoint(x: 0, y: gy))
            ctx.addLine(to: CGPoint(x: 1920, y: gy))
            gy += 64.0
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: - Left Audiophile Vinyl Turntable Deck (`x: 24 .. 784, y: 16 .. 464`)

    private func drawLeftTurntableDeck(_ ctx: CGContext,
                                       currentAlbum: ArknightsMusicAsset.AlbumItem,
                                       nextAlbum: ArknightsMusicAsset.AlbumItem,
                                       activeNumber: Int,
                                       totalCount: Int,
                                       transitionFrac: Double,
                                       accentRGB: (Double, Double, Double),
                                       time: Double,
                                       reducedMotion: Bool) {
        let deckRect = CGRect(x: 24, y: 16, width: 760, height: 448)
        let deckPath = CGPath(roundedRect: deckRect, cornerWidth: 14, cornerHeight: 14, transform: nil)

        // Brushed dark gunmetal chassis fill
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 8), blur: 18,
                      color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.75))
        ctx.setFillColor(CGColor(red: 0.068, green: 0.072, blue: 0.086, alpha: 0.94))
        ctx.addPath(deckPath)
        ctx.fillPath()
        ctx.restoreGState()

        // Inner subtle metallic bevel & accent top bar
        let accentColor = CGColor(red: CGFloat(accentRGB.0),
                                  green: CGFloat(accentRGB.1),
                                  blue: CGFloat(accentRGB.2),
                                  alpha: 0.90)
        let goldColor = CGColor(red: 0.92, green: 0.74, blue: 0.34, alpha: 0.95)

        ctx.setStrokeColor(CGColor(red: 0.25, green: 0.27, blue: 0.32, alpha: 0.85))
        ctx.setLineWidth(1.5)
        ctx.addPath(deckPath)
        ctx.strokePath()

        // Left vertical accent stripe on the deck
        ctx.setFillColor(accentColor)
        ctx.fill(CGRect(x: deckRect.minX + 1, y: deckRect.minY + 18, width: 4, height: deckRect.height - 36))

        // Top-left & top-right chassis micro-headers
        Draw.text(ctx, "MSR // AUDIO ARCHIVE DECK · 33⅓ RPM",
                  x: Int(deckRect.minX + 18), y: Int(deckRect.minY + 10),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .bold),
                  color: CGColor(red: 0.62, green: 0.65, blue: 0.72, alpha: 0.88))

        let counterText = String(format: "ARCHIVE #%02d / %02d  [VISUAL ONLY]", activeNumber, totalCount)
        Draw.text(ctx, counterText,
                  x: Int(deckRect.maxX - 228), y: Int(deckRect.minY + 10),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .semibold),
                  color: accentColor)

        // Corner CNC hex screws on the turntable plinth
        let screwOffsets: [(CGFloat, CGFloat)] = [
            (deckRect.minX + 14, deckRect.maxY - 14),
            (deckRect.minX + 422, deckRect.minY + 26),
            (deckRect.minX + 422, deckRect.maxY - 14)
        ]
        for (sx, sy) in screwOffsets {
            ctx.setFillColor(CGColor(red: 0.18, green: 0.20, blue: 0.24, alpha: 1.0))
            ctx.fillEllipse(in: CGRect(x: sx - 4, y: sy - 4, width: 8, height: 8))
            ctx.setStrokeColor(CGColor(red: 0.38, green: 0.40, blue: 0.46, alpha: 0.8))
            ctx.setLineWidth(1.0)
            ctx.strokeEllipse(in: CGRect(x: sx - 4, y: sy - 4, width: 8, height: 8))
        }

        // 1. Audiophile Vinyl Platter (`diameter = 386 px`, center at `cx = 228, cy = 246`)
        let platterCX: CGFloat = 228.0
        let platterCY: CGFloat = 246.0
        let platterRadius: CGFloat = 192.0
        drawSpinningVinylPlatter(ctx,
                                 cx: platterCX,
                                 cy: platterCY,
                                 outerRadius: platterRadius,
                                 currentAlbum: currentAlbum,
                                 nextAlbum: nextAlbum,
                                 transitionFrac: transitionFrac,
                                 accentRGB: accentRGB,
                                 time: time,
                                 reducedMotion: reducedMotion)

        // 2. Precision Metallic S-Shaped Tonearm & Cartridge (`pivot at x = 404, y = 92`)
        drawMetallicTonearm(ctx,
                            pivotX: 404.0,
                            pivotY: 92.0,
                            platterCX: platterCX,
                            platterCY: platterCY,
                            accentColor: accentColor,
                            goldColor: goldColor,
                            time: time,
                            reducedMotion: reducedMotion)

        // Analog pitch slider & RPM strobe indicator on the bottom-left corner of the plinth
        drawPlinthControls(ctx, cx: 52.0, cy: 422.0, accentColor: accentColor, goldColor: goldColor, time: time)

        // Vertical divider line between Platter Bay and Now-Showing Album Info Bay
        Draw.line(ctx,
                  from: CGPoint(x: 438, y: deckRect.minY + 34),
                  to: CGPoint(x: 438, y: deckRect.maxY - 18),
                  color: CGColor(red: 0.22, green: 0.24, blue: 0.29, alpha: 0.75),
                  width: 1.0)

        // 3. Right Half of Turntable Deck (`x: 450 .. 772`): Current Album Sleeve Card + Title + Tracklist + 24-Band Spectrum
        drawActiveAlbumInfoBay(ctx,
                               currentAlbum: currentAlbum,
                               nextAlbum: nextAlbum,
                               transitionFrac: transitionFrac,
                               accentRGB: accentRGB,
                               accentColor: accentColor,
                               goldColor: goldColor,
                               time: time,
                               reducedMotion: reducedMotion)
    }

    private func drawSpinningVinylPlatter(_ ctx: CGContext,
                                          cx: CGFloat,
                                          cy: CGFloat,
                                          outerRadius: CGFloat,
                                          currentAlbum: ArknightsMusicAsset.AlbumItem,
                                          nextAlbum: ArknightsMusicAsset.AlbumItem,
                                          transitionFrac: Double,
                                          accentRGB: (Double, Double, Double),
                                          time: Double,
                                          reducedMotion: Bool) {
        let spinAngle = reducedMotion ? 0.0 : CGFloat(time * 1.6)

        // Platter recessed well shadow & outer ambient glow ring
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 6), blur: 16,
                      color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.85))
        ctx.setFillColor(CGColor(red: 0.035, green: 0.038, blue: 0.045, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: cx - outerRadius - 5, y: cy - outerRadius - 5,
                                   width: (outerRadius + 5) * 2, height: (outerRadius + 5) * 2))
        ctx.restoreGState()

        // Outer brushed gunmetal strobe ring
        ctx.setStrokeColor(CGColor(red: 0.34, green: 0.37, blue: 0.43, alpha: 0.92))
        ctx.setLineWidth(4.5)
        ctx.strokeEllipse(in: CGRect(x: cx - outerRadius, y: cy - outerRadius,
                                     width: outerRadius * 2, height: outerRadius * 2))

        // Strobe pitch dots spinning along the outer rim
        let strobeCount = 72
        let strobeR = outerRadius - 0.5
        for i in 0..<strobeCount {
            let theta = Double(i) * (2.0 * .pi / Double(strobeCount)) + Double(spinAngle) * 0.5
            let dx = cx + CGFloat(cos(theta)) * strobeR
            let dy = cy + CGFloat(sin(theta)) * strobeR
            let isBright = (i % 6 == 0)
            ctx.setFillColor(isBright
                ? CGColor(red: CGFloat(accentRGB.0), green: CGFloat(accentRGB.1), blue: CGFloat(accentRGB.2), alpha: 0.88)
                : CGColor(red: 0.72, green: 0.75, blue: 0.82, alpha: 0.45))
            ctx.fillEllipse(in: CGRect(x: dx - 1.3, y: dy - 1.3, width: 2.6, height: 2.6))
        }

        // Main black vinyl disc body (`vinylRadius = 183 px`)
        let vinylRadius = outerRadius - 7.0
        ctx.setFillColor(CGColor(red: 0.055, green: 0.058, blue: 0.066, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: cx - vinylRadius, y: cy - vinylRadius,
                                   width: vinylRadius * 2, height: vinylRadius * 2))

        // Anisotropic conical vinyl sheen highlights (two opposing diagonal light cones across the micro-grooves)
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: cx - vinylRadius, y: cy - vinylRadius,
                                  width: vinylRadius * 2, height: vinylRadius * 2))
        ctx.clip()

        let sheenAngleBase = -0.62 + (reducedMotion ? 0.0 : sin(time * 0.9) * 0.04)
        for cone in 0..<2 {
            let baseA = sheenAngleBase + Double(cone) * .pi
            for band in -4...4 {
                let spread = Double(band) * 0.038
                let a1 = baseA + spread - 0.025
                let a2 = baseA + spread + 0.025
                let p = CGMutablePath()
                p.move(to: CGPoint(x: cx, y: cy))
                p.addArc(center: CGPoint(x: cx, y: cy), radius: vinylRadius,
                         startAngle: CGFloat(a1), endAngle: CGFloat(a2), clockwise: false)
                p.closeSubpath()
                let intensity = max(0.0, 1.0 - abs(Double(band)) / 4.5)
                ctx.setFillColor(CGColor(red: CGFloat(0.65 + accentRGB.0 * 0.35),
                                         green: CGFloat(0.68 + accentRGB.1 * 0.32),
                                         blue: CGFloat(0.75 + accentRGB.2 * 0.25),
                                         alpha: CGFloat(0.042 * intensity)))
                ctx.addPath(p)
                ctx.fillPath()
            }
        }
        ctx.restoreGState()

        // Concentric vinyl micro-grooves & track separation bands
        let grooveRadii: [CGFloat] = [176, 168, 160, 151, 143, 134, 125, 116, 108, 100, 92, 84]
        for (gIdx, r) in grooveRadii.enumerated() {
            let isTrackGap = (gIdx % 3 == 1)
            ctx.setStrokeColor(isTrackGap
                ? CGColor(red: 0.22, green: 0.24, blue: 0.29, alpha: 0.52)
                : CGColor(red: 0.14, green: 0.16, blue: 0.20, alpha: 0.38))
            ctx.setLineWidth(isTrackGap ? 1.2 : 0.75)
            ctx.strokeEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        }

        // Rotating specular groove arc markers so the 33⅓ RPM rotation is visually unmistakable
        ctx.saveGState()
        for arcIdx in 0..<4 {
            let arcR = CGFloat(98 + arcIdx * 22)
            let startA = spinAngle + CGFloat(Double(arcIdx) * 1.57)
            let endA = startA + 0.68
            ctx.setStrokeColor(CGColor(red: CGFloat(accentRGB.0),
                                       green: CGFloat(accentRGB.1),
                                       blue: CGFloat(accentRGB.2),
                                       alpha: 0.28))
            ctx.setLineWidth(1.6)
            ctx.addArc(center: CGPoint(x: cx, y: cy), radius: arcR,
                       startAngle: startA, endAngle: endA, clockwise: false)
            ctx.strokePath()
        }
        ctx.restoreGState()

        // Outer glowing accent ring around the center vinyl label
        let labelRadius: CGFloat = 72.0
        ctx.setStrokeColor(CGColor(red: CGFloat(accentRGB.0),
                                   green: CGFloat(accentRGB.1),
                                   blue: CGFloat(accentRGB.2),
                                   alpha: 0.85))
        ctx.setLineWidth(2.6)
        ctx.strokeEllipse(in: CGRect(x: cx - labelRadius - 3, y: cy - labelRadius - 3,
                                     width: (labelRadius + 3) * 2, height: (labelRadius + 3) * 2))

        // Circular Cropped Official Album Art Label spinning at 33⅓ RPM (`time * 1.6` rad/s)!
        ctx.saveGState()
        ctx.translateBy(x: cx, y: cy)
        ctx.rotate(by: spinAngle)
        let localLabelRect = CGRect(x: -labelRadius, y: -labelRadius, width: labelRadius * 2, height: labelRadius * 2)
        ctx.addEllipse(in: localLabelRect)
        ctx.clip()

        drawCGImage(ctx, currentAlbum.coverImage, in: localLabelRect)
        if transitionFrac > 0.01 && currentAlbum.id != nextAlbum.id {
            ctx.saveGState()
            ctx.setAlpha(CGFloat(transitionFrac))
            drawCGImage(ctx, nextAlbum.coverImage, in: localLabelRect)
            ctx.restoreGState()
        }

        // Subtle Monster Siren gold rim & micro-ticks inside the spinning label
        ctx.setStrokeColor(CGColor(red: 0.95, green: 0.78, blue: 0.35, alpha: 0.72))
        ctx.setLineWidth(1.5)
        ctx.strokeEllipse(in: localLabelRect.insetBy(dx: 4, dy: 4))
        ctx.restoreGState()

        // Center metallic spindle adapter & spindle hole
        ctx.setFillColor(CGColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 0.95))
        ctx.fillEllipse(in: CGRect(x: cx - 13, y: cy - 13, width: 26, height: 26))
        ctx.setStrokeColor(CGColor(red: 0.88, green: 0.72, blue: 0.34, alpha: 0.90))
        ctx.setLineWidth(1.5)
        ctx.strokeEllipse(in: CGRect(x: cx - 13, y: cy - 13, width: 26, height: 26))
        ctx.setFillColor(CGColor(red: 0.78, green: 0.82, blue: 0.88, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: cx - 4.5, y: cy - 4.5, width: 9, height: 9))
    }

    private func drawMetallicTonearm(_ ctx: CGContext,
                                     pivotX: CGFloat,
                                     pivotY: CGFloat,
                                     platterCX: CGFloat,
                                     platterCY: CGFloat,
                                     accentColor: CGColor,
                                     goldColor: CGColor,
                                     time: Double,
                                     reducedMotion: Bool) {
        // Subtle micro-vibration as the stylus tracks the spinning vinyl groove
        let vibX: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(time * 9.5) * 0.65 + cos(time * 3.2) * 0.45)
        let vibY: CGFloat = reducedMotion ? 0.0 : CGFloat(cos(time * 8.1) * 0.55)

        // Gimbal tonearm base assembly
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 4), blur: 10,
                      color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.75))
        ctx.setFillColor(CGColor(red: 0.13, green: 0.14, blue: 0.17, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: pivotX - 28, y: pivotY - 28, width: 56, height: 56))
        ctx.restoreGState()

        ctx.setStrokeColor(CGColor(red: 0.38, green: 0.41, blue: 0.48, alpha: 0.95))
        ctx.setLineWidth(2.0)
        ctx.strokeEllipse(in: CGRect(x: pivotX - 28, y: pivotY - 28, width: 56, height: 56))

        ctx.setStrokeColor(goldColor)
        ctx.setLineWidth(1.4)
        ctx.strokeEllipse(in: CGRect(x: pivotX - 18, y: pivotY - 18, width: 36, height: 36))

        // Counterweight at the top-right of the pivot
        ctx.saveGState()
        ctx.translateBy(x: pivotX + 8, y: pivotY - 22)
        ctx.rotate(by: -0.25)
        let cwRect = CGRect(x: -12, y: -16, width: 24, height: 22)
        ctx.setFillColor(CGColor(red: 0.26, green: 0.28, blue: 0.33, alpha: 1.0))
        ctx.fill(cwRect)
        ctx.setStrokeColor(goldColor)
        ctx.setLineWidth(1.2)
        ctx.stroke(cwRect)
        ctx.restoreGState()

        // S-shaped precision metallic tonearm tube reaching down to the vinyl groove (`stylus at ~ (352, 312)`)
        let stylusX: CGFloat = 352.0 + vibX
        let stylusY: CGFloat = 310.0 + vibY

        let armPath = CGMutablePath()
        armPath.move(to: CGPoint(x: pivotX, y: pivotY))
        armPath.addCurve(to: CGPoint(x: stylusX + 12, y: stylusY - 22),
                         control1: CGPoint(x: pivotX - 22, y: pivotY + 78),
                         control2: CGPoint(x: pivotX + 14, y: pivotY + 146))

        // Shadow under the S-arm
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: -4, height: 6), blur: 8,
                      color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.72))
        ctx.setStrokeColor(CGColor(red: 0.76, green: 0.80, blue: 0.86, alpha: 0.96))
        ctx.setLineWidth(5.5)
        ctx.setLineCap(.round)
        ctx.addPath(armPath)
        ctx.strokePath()
        ctx.restoreGState()

        // Inner specular highlight along the S-arm
        ctx.setStrokeColor(CGColor(red: 0.96, green: 0.98, blue: 1.0, alpha: 0.85))
        ctx.setLineWidth(2.0)
        ctx.setLineCap(.round)
        ctx.addPath(armPath)
        ctx.strokePath()

        // Pivot center cap
        ctx.setFillColor(CGColor(red: 0.22, green: 0.24, blue: 0.28, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: pivotX - 9, y: pivotY - 9, width: 18, height: 18))
        ctx.setFillColor(accentColor)
        ctx.fillEllipse(in: CGRect(x: pivotX - 3.5, y: pivotY - 3.5, width: 7, height: 7))

        // Angled audiophile headshell & glowing stylus tip resting on the vinyl groove
        ctx.saveGState()
        ctx.translateBy(x: stylusX, y: stylusY)
        ctx.rotate(by: 0.52)
        let shellRect = CGRect(x: -9, y: -26, width: 18, height: 30)
        let shellPath = CGPath(roundedRect: shellRect, cornerWidth: 3, cornerHeight: 3, transform: nil)
        ctx.setFillColor(CGColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 1.0))
        ctx.addPath(shellPath)
        ctx.fillPath()
        ctx.setStrokeColor(goldColor)
        ctx.setLineWidth(1.5)
        ctx.addPath(shellPath)
        ctx.strokePath()

        // Finger lift bar
        Draw.line(ctx,
                  from: CGPoint(x: 9, y: -10),
                  to: CGPoint(x: 18, y: -15),
                  color: CGColor(red: 0.82, green: 0.85, blue: 0.90, alpha: 0.95),
                  width: 2.0)

        // Glowing stylus needle contact point
        ctx.setFillColor(accentColor)
        ctx.fillEllipse(in: CGRect(x: -3.5, y: 2, width: 7, height: 7))
        ctx.restoreGState()
    }

    private func drawPlinthControls(_ ctx: CGContext,
                                    cx: CGFloat,
                                    cy: CGFloat,
                                    accentColor: CGColor,
                                    goldColor: CGColor,
                                    time: Double) {
        // Illuminated Power / Strobe lamp at bottom-left of platter
        let pulse = CGFloat(0.75 + 0.25 * sin(time * 3.4))
        ctx.setFillColor(accentColor.copy(alpha: 0.28 * pulse) ?? accentColor)
        ctx.fillEllipse(in: CGRect(x: cx - 12, y: cy - 12, width: 24, height: 24))
        ctx.setFillColor(accentColor)
        ctx.fillEllipse(in: CGRect(x: cx - 5, y: cy - 5, width: 10, height: 10))
        ctx.setStrokeColor(goldColor)
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: CGRect(x: cx - 8, y: cy - 8, width: 16, height: 16))

        Draw.text(ctx, "33.3",
                  x: Int(cx + 14), y: Int(cy - 6),
                  font: .monospacedSystemFont(ofSize: 9.5, weight: .bold),
                  color: goldColor)
    }

    // MARK: - Active Album Sleeve Card + Tracklist + 24-Band Live Spectrum Analyzer (`x: 450 .. 772`)

    private func drawActiveAlbumInfoBay(_ ctx: CGContext,
                                        currentAlbum: ArknightsMusicAsset.AlbumItem,
                                        nextAlbum: ArknightsMusicAsset.AlbumItem,
                                        transitionFrac: Double,
                                        accentRGB: (Double, Double, Double),
                                        accentColor: CGColor,
                                        goldColor: CGColor,
                                        time: Double,
                                        reducedMotion: Bool) {
        let bayX: CGFloat = 452.0

        // 1. Top Area (`y: 36 .. 198`): Framed/Tilted Crisp Square Album Sleeve Card + MSR Gold Badge
        let sleeveSize: CGFloat = 148.0
        let sleeveCX: CGFloat = bayX + 78.0
        let sleeveCY: CGFloat = 114.0

        ctx.saveGState()
        ctx.translateBy(x: sleeveCX, y: sleeveCY)
        let tiltAngle: CGFloat = reducedMotion ? -0.035 : CGFloat(-0.04 + sin(time * 1.2) * 0.015)
        ctx.rotate(by: tiltAngle)

        let localSleeve = CGRect(x: -sleeveSize * 0.5, y: -sleeveSize * 0.5, width: sleeveSize, height: sleeveSize)
        let sleevePath = CGPath(roundedRect: localSleeve, cornerWidth: 8, cornerHeight: 8, transform: nil)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 6), blur: 14,
                      color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.82))
        ctx.setFillColor(CGColor(red: 0.10, green: 0.11, blue: 0.13, alpha: 1.0))
        ctx.addPath(sleevePath)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(sleevePath)
        ctx.clip()
        drawCGImage(ctx, currentAlbum.coverImage, in: localSleeve)
        if transitionFrac > 0.01 && currentAlbum.id != nextAlbum.id {
            ctx.setAlpha(CGFloat(transitionFrac))
            drawCGImage(ctx, nextAlbum.coverImage, in: localSleeve)
        }
        ctx.restoreGState()

        ctx.setStrokeColor(accentColor)
        ctx.setLineWidth(2.0)
        ctx.addPath(sleevePath)
        ctx.strokePath()
        ctx.restoreGState()

        // Right of the sleeve (`x: 614 .. 772, y: 42 .. 184`): MONSTER SIREN RECORDS Gold Badge & Catalog Metadata
        let metaX: CGFloat = 614.0
        let badgeRect = CGRect(x: metaX, y: 42, width: 152, height: 22)
        let badgePath = CGPath(roundedRect: badgeRect, cornerWidth: 4, cornerHeight: 4, transform: nil)
        ctx.setFillColor(CGColor(red: 0.92, green: 0.74, blue: 0.32, alpha: 0.18))
        ctx.addPath(badgePath)
        ctx.fillPath()
        ctx.setStrokeColor(goldColor)
        ctx.setLineWidth(1.2)
        ctx.addPath(badgePath)
        ctx.strokePath()

        Draw.text(ctx, "MONSTER SIREN",
                  x: Int(metaX + 10), y: 46,
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .heavy),
                  color: goldColor)

        let displayAlbum = transitionFrac > 0.5 ? nextAlbum : currentAlbum
        Draw.text(ctx, "CID // \(displayAlbum.id)",
                  x: Int(metaX), y: 74,
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .bold),
                  color: accentColor)

        Draw.text(ctx, "TERRA ACOUSTICS",
                  x: Int(metaX), y: 94,
                  font: .monospacedSystemFont(ofSize: 9.5, weight: .semibold),
                  color: CGColor(red: 0.58, green: 0.62, blue: 0.68, alpha: 0.88))

        // Mini waveform ornament in metadata column
        for wIdx in 0..<14 {
            let wx = metaX + CGFloat(wIdx) * 10.5
            let wh = CGFloat(6.0 + 10.0 * abs(sin(time * 3.8 + Double(wIdx) * 0.55)))
            ctx.setFillColor(accentColor.copy(alpha: 0.65) ?? accentColor)
            ctx.fill(CGRect(x: wx, y: 128 - wh * 0.5, width: 6.5, height: wh))
        }

        Draw.text(ctx, "HI-RES VISUAL LP",
                  x: Int(metaX), y: 148,
                  font: .monospacedSystemFont(ofSize: 9.5, weight: .bold),
                  color: CGColor(red: 0.78, green: 0.82, blue: 0.88, alpha: 0.85))

        // 2. Album Title (`22pt heavy`) & Subtitle (`y: 202 .. 258`)
        let titleStr = truncateText(displayAlbum.title, maxChars: 15)
        Draw.text(ctx, titleStr,
                  x: Int(bayX), y: 200,
                  font: .systemFont(ofSize: 22.0, weight: .heavy),
                  color: CGColor(red: 0.97, green: 0.98, blue: 1.0, alpha: 1.0))

        let subStr = truncateText(displayAlbum.subtitle, maxChars: 24)
        Draw.text(ctx, subStr,
                  x: Int(bayX), y: 230,
                  font: .systemFont(ofSize: 12.0, weight: .semibold),
                  color: goldColor)

        // 3. Featured Real Tracklist (`y: 256 .. 354`, up to 4 tracks)
        let tracks = displayAlbum.featuredTracks
        let maxTracks = min(4, tracks.count)
        let activeTrackHighlight = Int(floor(time * 0.5)) % max(1, maxTracks)
        for tIdx in 0..<maxTracks {
            let ty = 256 + tIdx * 24
            let isPlayingRow = (tIdx == activeTrackHighlight)
            if isPlayingRow {
                let rowBg = CGRect(x: bayX - 4, y: CGFloat(ty - 2), width: 320, height: 21)
                let rowPath = CGPath(roundedRect: rowBg, cornerWidth: 4, cornerHeight: 4, transform: nil)
                ctx.setFillColor(CGColor(red: CGFloat(accentRGB.0),
                                         green: CGFloat(accentRGB.1),
                                         blue: CGFloat(accentRGB.2),
                                         alpha: 0.16))
                ctx.addPath(rowPath)
                ctx.fillPath()
            }
            let prefix = String(format: "♪ %02d.", tIdx + 1)
            Draw.text(ctx, prefix,
                      x: Int(bayX), y: ty,
                      font: .monospacedSystemFont(ofSize: 11.5, weight: .bold),
                      color: isPlayingRow ? accentColor : CGColor(red: 0.52, green: 0.56, blue: 0.64, alpha: 0.88))

            let trackName = truncateText(tracks[tIdx], maxChars: 22)
            Draw.text(ctx, trackName,
                      x: Int(bayX + 44), y: ty,
                      font: .systemFont(ofSize: 12.0, weight: isPlayingRow ? .bold : .medium),
                      color: isPlayingRow
                          ? CGColor(red: 0.98, green: 0.99, blue: 1.0, alpha: 0.98)
                          : CGColor(red: 0.78, green: 0.81, blue: 0.86, alpha: 0.88))
        }

        // 4. 24-Band Live Animated Visual Spectrum Analyzer (`y: 364 .. 448`)
        let specX: CGFloat = bayX
        let specBottomY: CGFloat = 446.0
        let specMaxH: CGFloat = 74.0
        let bandCount = 24
        let bandPitch: CGFloat = 316.0 / CGFloat(bandCount)
        let barW: CGFloat = bandPitch - 3.0

        // Baseline axis rule
        Draw.line(ctx,
                  from: CGPoint(x: specX, y: specBottomY),
                  to: CGPoint(x: specX + 316, y: specBottomY),
                  color: CGColor(red: 0.28, green: 0.30, blue: 0.36, alpha: 0.85),
                  width: 1.0)

        for bIdx in 0..<bandCount {
            let normPos = Double(bIdx) / Double(bandCount - 1)
            let bellEnv = sin(normPos * .pi) * 0.65 + 0.35
            let wave1 = abs(sin(time * 4.8 + Double(bIdx) * 0.42))
            let wave2 = abs(cos(time * 7.3 - Double(bIdx) * 0.67))
            let wave3 = abs(sin(time * 2.9 + Double(bIdx * bIdx) * 0.08))
            let rawLevel = reducedMotion ? 0.45 : (wave1 * 0.48 + wave2 * 0.32 + wave3 * 0.20) * bellEnv
            let clamped = max(0.10, min(1.0, rawLevel))
            let barH = CGFloat(clamped) * specMaxH
            let bx = specX + CGFloat(bIdx) * bandPitch
            let by = specBottomY - barH

            let barRect = CGRect(x: bx, y: by, width: barW, height: barH)
            let barPath = CGPath(roundedRect: barRect, cornerWidth: 2, cornerHeight: 2, transform: nil)
            ctx.setFillColor(CGColor(red: CGFloat(accentRGB.0),
                                     green: CGFloat(accentRGB.1),
                                     blue: CGFloat(accentRGB.2),
                                     alpha: CGFloat(0.45 + 0.50 * clamped)))
            ctx.addPath(barPath)
            ctx.fillPath()

            // Floating gold peak cap above each equalizer bar
            let peakBounce = reducedMotion ? 0.0 : CGFloat(abs(sin(time * 3.6 + Double(bIdx) * 0.5)) * 6.0)
            let capY = max(specBottomY - specMaxH - 6.0, by - 4.5 - peakBounce)
            ctx.setFillColor(goldColor)
            ctx.fill(CGRect(x: bx, y: capY, width: barW, height: 2.5))
        }
    }

    // MARK: - Right Two-Row Scrolling Album Cover Wall (`x: 804 .. 1904, y: 16 .. 464`)

    private func drawRightAlbumGallery(_ ctx: CGContext,
                                       in rect: CGRect,
                                       albums: [ArknightsMusicAsset.AlbumItem],
                                       cardW: CGFloat,
                                       cardH: CGFloat,
                                       gapX: CGFloat,
                                       colIdx: Int,
                                       colFrac: Double,
                                       activeAlbumId: String,
                                       accentRGB: (Double, Double, Double),
                                       time: Double,
                                       reducedMotion: Bool) {
        let framePath = CGPath(roundedRect: rect, cornerWidth: 14, cornerHeight: 14, transform: nil)
        ctx.setFillColor(CGColor(red: 0.052, green: 0.056, blue: 0.068, alpha: 0.78))
        ctx.addPath(framePath)
        ctx.fillPath()

        ctx.setStrokeColor(CGColor(red: 0.24, green: 0.26, blue: 0.31, alpha: 0.85))
        ctx.setLineWidth(1.5)
        ctx.addPath(framePath)
        ctx.strokePath()

        ctx.saveGState()
        ctx.addPath(framePath.copy(strokingWithWidth: 0, lineCap: .butt, lineJoin: .miter, miterLimit: 1))
        ctx.addPath(framePath)
        ctx.clip()

        let colPitch = cardW + gapX
        let rowY0: CGFloat = rect.minY + 8.0
        let rowY1: CGFloat = rect.minY + 8.0 + cardH + 10.0

        // Render 7 columns across the 1100px gallery width for seamless infinite scrolling
        for cOffset in 0...6 {
            let virtualCol = colIdx + cOffset
            let drawX = rect.minX + 12.0 + CGFloat(Double(cOffset) - colFrac) * colPitch
            if drawX > rect.maxX + 20 || drawX + cardW < rect.minX - 240 {
                continue
            }

            let topAlbum = albums[(virtualCol * 2) % albums.count]
            let botAlbum = albums[(virtualCol * 2 + 1) % albums.count]

            drawCompactAlbumSleeveCard(ctx,
                                       album: topAlbum,
                                       rect: CGRect(x: drawX, y: rowY0, width: cardW, height: cardH),
                                       isSpotlighted: topAlbum.id == activeAlbumId,
                                       time: time,
                                       reducedMotion: reducedMotion)

            drawCompactAlbumSleeveCard(ctx,
                                       album: botAlbum,
                                       rect: CGRect(x: drawX, y: rowY1, width: cardW, height: cardH),
                                       isSpotlighted: botAlbum.id == activeAlbumId,
                                       time: time,
                                       reducedMotion: reducedMotion)
        }

        ctx.restoreGState()
    }

    private func drawCompactAlbumSleeveCard(_ ctx: CGContext,
                                            album: ArknightsMusicAsset.AlbumItem,
                                            rect: CGRect,
                                            isSpotlighted: Bool,
                                            time: Double,
                                            reducedMotion: Bool) {
        let cardPath = CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil)
        let accent = album.accentCGColor

        // Card backing
        ctx.saveGState()
        ctx.setFillColor(isSpotlighted
            ? CGColor(red: 0.11, green: 0.12, blue: 0.15, alpha: 0.96)
            : CGColor(red: 0.075, green: 0.080, blue: 0.096, alpha: 0.92))
        ctx.addPath(cardPath)
        ctx.fillPath()
        ctx.restoreGState()

        // Square cover area on the left (`142 × 142`) with a grooved vinyl disc peeking out on the right (`x: rect.minX + 108 .. rect.minX + 188`)
        let coverSize: CGFloat = 144.0
        let coverRect = CGRect(x: rect.minX + 10, y: rect.minY + 10, width: coverSize, height: coverSize)

        // Peeking vinyl record from the right edge of the sleeve
        let discCX = coverRect.maxX - 18.0 + (isSpotlighted ? 8.0 : 0.0)
        let discCY = coverRect.midY
        let discR: CGFloat = 64.0
        drawPeekingVinylDisc(ctx,
                             cx: discCX,
                             cy: discCY,
                             radius: discR,
                             album: album,
                             spinSpeed: isSpotlighted && !reducedMotion ? 1.6 : 0.35,
                             time: time)

        // Square album cover sleeve on top of the peeking vinyl
        let sleevePath = CGPath(roundedRect: coverRect, cornerWidth: 7, cornerHeight: 7, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 4, height: 3), blur: 8,
                      color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.72))
        ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.10, alpha: 1.0))
        ctx.addPath(sleevePath)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(sleevePath)
        ctx.clip()
        drawCGImage(ctx, album.coverImage, in: coverRect)
        ctx.restoreGState()

        ctx.setStrokeColor(isSpotlighted ? accent : CGColor(red: 0.32, green: 0.34, blue: 0.40, alpha: 0.85))
        ctx.setLineWidth(isSpotlighted ? 2.0 : 1.0)
        ctx.addPath(sleevePath)
        ctx.strokePath()

        // Album Title & Track Title at bottom of the 196 × 212 card (`y: rect.minY + 160 .. rect.maxY - 6`)
        let titleStr = truncateText(album.title, maxChars: 12)
        Draw.text(ctx, titleStr,
                  x: Int(rect.minX + 10), y: Int(rect.minY + 160),
                  font: .systemFont(ofSize: 13.5, weight: .bold),
                  color: CGColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 0.98))

        let firstTrack = album.featuredTracks.first ?? album.title
        let trackStr = "♪ " + truncateText(firstTrack, maxChars: 14)
        Draw.text(ctx, trackStr,
                  x: Int(rect.minX + 10), y: Int(rect.minY + 182),
                  font: .systemFont(ofSize: 11.0, weight: .medium),
                  color: accent)

        // Outer card border (bright glowing accent border when spotlighted on the turntable!)
        ctx.setStrokeColor(isSpotlighted
            ? accent
            : CGColor(red: 0.22, green: 0.24, blue: 0.29, alpha: 0.75))
        ctx.setLineWidth(isSpotlighted ? 2.2 : 1.0)
        ctx.addPath(cardPath)
        ctx.strokePath()

        if isSpotlighted {
            let tagRect = CGRect(x: rect.maxX - 52, y: rect.minY + 8, width: 44, height: 16)
            let tagPath = CGPath(roundedRect: tagRect, cornerWidth: 4, cornerHeight: 4, transform: nil)
            ctx.setFillColor(accent)
            ctx.addPath(tagPath)
            ctx.fillPath()
            Draw.text(ctx, "ON DECK",
                      x: Int(tagRect.minX + 4), y: Int(tagRect.minY + 2),
                      font: .monospacedSystemFont(ofSize: 8.5, weight: .heavy),
                      color: CGColor(red: 0.04, green: 0.05, blue: 0.06, alpha: 1.0))
        }
    }

    // MARK: - Mode 2: Full-Screen 1920 × 480 Vinyl Sleeve & Half-Slid-Out Disc Showcase Wall

    private func drawFullAlbumWall(_ ctx: CGContext,
                                   albums: [ArknightsMusicAsset.AlbumItem],
                                   time: Double,
                                   reducedMotion: Bool) {
        guard !albums.isEmpty else {
            return
        }

        let cardW: CGFloat = 304.0
        let cardH: CGFloat = 214.0
        let gapX: CGFloat = 18.0
        let colPitch = Double(cardW + gapX)

        let exactCol = scrollOffsetPx / colPitch
        let colIdx = max(0, Int(floor(exactCol)))
        let colFrac = exactCol - Double(colIdx)

        let activeAlbum = albums[(colIdx * 2) % albums.count]
        drawAmbientMSRBackdrop(ctx,
                               activeIndex: colIdx,
                               transitionFrac: 0.0,
                               accentRGB: activeAlbum.accentColorRGB,
                               time: time)

        let rowY0: CGFloat = 18.0
        let rowY1: CGFloat = 248.0

        for cOffset in -1...6 {
            let virtualCol = max(0, colIdx + cOffset)
            let drawX = 20.0 + CGFloat(Double(cOffset) - colFrac) * CGFloat(colPitch)
            if drawX > 1940 || drawX + cardW < -40 {
                continue
            }

            let topAlbum = albums[(virtualCol * 2) % albums.count]
            let botAlbum = albums[(virtualCol * 2 + 1) % albums.count]

            drawWideShowcaseWallCard(ctx,
                                     album: topAlbum,
                                     rect: CGRect(x: drawX, y: rowY0, width: cardW, height: cardH),
                                     time: time,
                                     reducedMotion: reducedMotion)

            drawWideShowcaseWallCard(ctx,
                                     album: botAlbum,
                                     rect: CGRect(x: drawX, y: rowY1, width: cardW, height: cardH),
                                     time: time,
                                     reducedMotion: reducedMotion)
        }
    }

    private func drawWideShowcaseWallCard(_ ctx: CGContext,
                                          album: ArknightsMusicAsset.AlbumItem,
                                          rect: CGRect,
                                          time: Double,
                                          reducedMotion: Bool) {
        let cardPath = CGPath(roundedRect: rect, cornerWidth: 12, cornerHeight: 12, transform: nil)
        let accent = album.accentCGColor
        let goldColor = CGColor(red: 0.92, green: 0.74, blue: 0.34, alpha: 0.92)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 6), blur: 12,
                      color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.70))
        ctx.setFillColor(CGColor(red: 0.072, green: 0.076, blue: 0.092, alpha: 0.94))
        ctx.addPath(cardPath)
        ctx.fillPath()
        ctx.restoreGState()

        // Top accent bar inside the card
        ctx.setFillColor(accent)
        ctx.fill(CGRect(x: rect.minX + 14, y: rect.minY + 1, width: rect.width - 28, height: 3))

        // Square Album Sleeve (`152 × 152`) + Half-Slid-Out Grooved Vinyl Record (`cx = rect.minX + 162`)
        let coverSize: CGFloat = 152.0
        let coverRect = CGRect(x: rect.minX + 12, y: rect.minY + 14, width: coverSize, height: coverSize)

        let discCX = coverRect.maxX + 12.0
        let discCY = coverRect.midY
        let discR: CGFloat = 70.0
        drawPeekingVinylDisc(ctx,
                             cx: discCX,
                             cy: discCY,
                             radius: discR,
                             album: album,
                             spinSpeed: reducedMotion ? 0.0 : 0.85,
                             time: time)

        // Square album cover over the left half of the vinyl
        let sleevePath = CGPath(roundedRect: coverRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 5, height: 3), blur: 10,
                      color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.78))
        ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.10, alpha: 1.0))
        ctx.addPath(sleevePath)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(sleevePath)
        ctx.clip()
        drawCGImage(ctx, album.coverImage, in: coverRect)
        ctx.restoreGState()

        ctx.setStrokeColor(accent)
        ctx.setLineWidth(1.6)
        ctx.addPath(sleevePath)
        ctx.strokePath()

        // Right-side vertical MSR catalog label & tracklist (`x: rect.minX + 174 .. rect.maxX - 8`)
        Draw.text(ctx, "MSR // \(album.id)",
                  x: Int(rect.maxX - 78), y: Int(rect.minY + 12),
                  font: .monospacedSystemFont(ofSize: 9.5, weight: .bold),
                  color: goldColor)

        // Bottom metadata bar (`y: rect.minY + 170 .. rect.maxY - 8`)
        let titleStr = truncateText(album.title, maxChars: 18)
        Draw.text(ctx, titleStr,
                  x: Int(rect.minX + 12), y: Int(rect.minY + 170),
                  font: .systemFont(ofSize: 14.0, weight: .heavy),
                  color: CGColor(red: 0.97, green: 0.98, blue: 1.0, alpha: 1.0))

        let trackLine = album.featuredTracks.prefix(2).joined(separator: "  ·  ")
        Draw.text(ctx, "♪ " + truncateText(trackLine, maxChars: 26),
                  x: Int(rect.minX + 12), y: Int(rect.minY + 191),
                  font: .systemFont(ofSize: 11.0, weight: .semibold),
                  color: accent)

        ctx.setStrokeColor(CGColor(red: 0.25, green: 0.27, blue: 0.33, alpha: 0.85))
        ctx.setLineWidth(1.2)
        ctx.addPath(cardPath)
        ctx.strokePath()
    }

    // MARK: - Shared Helper: Half-Slid-Out Grooved Vinyl Record with Center Art Label

    private func drawPeekingVinylDisc(_ ctx: CGContext,
                                      cx: CGFloat,
                                      cy: CGFloat,
                                      radius: CGFloat,
                                      album: ArknightsMusicAsset.AlbumItem,
                                      spinSpeed: Double,
                                      time: Double) {
        let discRect = CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 2, height: 3), blur: 7,
                      color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.72))
        ctx.setFillColor(CGColor(red: 0.05, green: 0.055, blue: 0.065, alpha: 1.0))
        ctx.fillEllipse(in: discRect)
        ctx.restoreGState()

        ctx.setStrokeColor(CGColor(red: 0.28, green: 0.30, blue: 0.36, alpha: 0.90))
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: discRect)

        // Concentric vinyl grooves
        for g in 1...4 {
            let gr = radius - CGFloat(g * 9)
            if gr <= 24 {
                break
            }
            ctx.setStrokeColor(CGColor(red: 0.18, green: 0.20, blue: 0.25, alpha: 0.48))
            ctx.setLineWidth(0.8)
            ctx.strokeEllipse(in: CGRect(x: cx - gr, y: cy - gr, width: gr * 2, height: gr * 2))
        }

        // Center circular album art label
        let labelR = radius * 0.42
        ctx.saveGState()
        ctx.translateBy(x: cx, y: cy)
        if spinSpeed > 0.01 {
            ctx.rotate(by: CGFloat(time * spinSpeed))
        }
        let labelRect = CGRect(x: -labelR, y: -labelR, width: labelR * 2, height: labelR * 2)
        ctx.addEllipse(in: labelRect)
        ctx.clip()
        drawCGImage(ctx, album.coverImage, in: labelRect)
        ctx.restoreGState()

        ctx.setStrokeColor(album.accentCGColor)
        ctx.setLineWidth(1.4)
        ctx.strokeEllipse(in: CGRect(x: cx - labelR, y: cy - labelR, width: labelR * 2, height: labelR * 2))

        // Center spindle hole
        ctx.setFillColor(CGColor(red: 0.06, green: 0.06, blue: 0.08, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: cx - 3.5, y: cy - 3.5, width: 7, height: 7))
    }

    private func truncateText(_ text: String, maxChars: Int) -> String {
        if text.count <= maxChars {
            return text
        }
        return String(text.prefix(maxChars - 1)) + "…"
    }

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }
}
