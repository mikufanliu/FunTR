// ArknightsSkinRenderer.swift — 1920 × 480 Arknights Fashion Store Coverflow Spotlight Carousel (时装回廊·Coverflow聚光展台)
//
// Implements a smooth Coverflow / Center-Spotlight Carousel across the 1920 × 480 display:
//   · Side cards are compact, darkened vertical portrait strips (`180 × 360` 1:2 ratio) receding into the wings
//   · As an outfit slides toward the screen center (`cx = 960`), its card smoothly expands in width (`168 px -> 760 px`)
//     and height (`320 px -> 450 px`), cross-fading from the narrow portrait strip into the 1:1 un-stretched
//     Full-Scene 2560 × 2560 Splash Art (`splashImage`) with a spotlight halo, brand banner, profession icon,
//     overlapping portrait card, and full outfit title / operator / illustrator / voice quote!
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class ArknightsSkinRenderer {
    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case wideSplash    = "中心聚光放大画廊 (两侧窄条·滑到中间展开全幅大立绘)"
        case boutiqueStrip = "时装商店竖幅橱窗长卷 (7连等宽立绘卡)"

        var id: String { rawValue }
    }

    private var scrollProgress: Double = 0.0
    private var lastRenderTime: Double = 0.0

    static var layoutMode: LayoutMode {
        get {
            let raw = UserDefaults.standard.string(forKey: "arknightsSkinLayoutMode") ?? LayoutMode.wideSplash.rawValue
            return LayoutMode(rawValue: raw) ?? .wideSplash
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "arknightsSkinLayoutMode")
        }
    }

    static var scrollSpeedPtsPerSec: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsSkinScrollSpeed") == nil {
                return 42.0
            }
            return UserDefaults.standard.double(forKey: "arknightsSkinScrollSpeed")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsSkinScrollSpeed")
        }
    }

    static var enabledSkinIDs: Set<String> {
        get {
            guard let arr = UserDefaults.standard.stringArray(forKey: "arknightsEnabledSkins"),
                  !arr.isEmpty else {
                return Set(ArknightsSkinAsset.skins.map(\.id))
            }
            return Set(arr)
        }
        set {
            UserDefaults.standard.set(Array(newValue).sorted(), forKey: "arknightsEnabledSkins")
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

        let enabledSet = Self.enabledSkinIDs
        let filtered = ArknightsSkinAsset.skins.filter { enabledSet.contains($0.id) }
        let activeSkins = filtered.isEmpty ? ArknightsSkinAsset.skins : filtered

        drawBoutiqueBackground(ctx, skins: activeSkins, time: time)

        if Self.layoutMode == .wideSplash {
            drawCenterSpotlightCarousel(ctx, skins: activeSkins, dt: dt, time: time, reducedMotion: reducedMotion)
        } else {
            drawBoutiqueStripCarousel(ctx, skins: activeSkins, dt: dt, time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - Mode 1: Coverflow Center-Spotlight Carousel (Small Side Strips -> Huge Center Full-Splash Showcase)

    private func drawCenterSpotlightCarousel(_ ctx: CGContext, skins: [ArknightsSkinAsset.SkinItem],
                                             dt: Double, time: Double, reducedMotion: Bool) {
        guard !skins.isEmpty else {
            return
        }
        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        // Advance item index smoothly (at default speed 42, 1 item every ~3.2 seconds)
        if skins.count > 1 && speed > 0.1 {
            let itemsPerSec = speed / 135.0
            scrollProgress = (scrollProgress + dt * itemsPerSec).truncatingRemainder(dividingBy: Double(skins.count))
        }

        let baseIdx = Int(floor(scrollProgress))
        let frac = scrollProgress - Double(baseIdx)

        // Compute non-linear Coverflow positions and sizes for slots relative to center (`relSlot` in -4...5)
        // When `rel = Double(slotOffset) - frac` is near `0.0`, the card is at the exact center (`x = 960`)
        // and expands from narrow side strip (`156 × 316`) to grand center stage (`780 × 452`)!
        struct SlotItem {
            let skin: ArknightsSkinAsset.SkinItem
            let itemIdx: Int
            let rel: Double
            let focus: CGFloat
            let rect: CGRect
        }

        var rawItems: [(slotOffset: Int, rel: Double, focus: CGFloat, w: CGFloat, h: CGFloat)] = []
        for slotOffset in -4...4 {
            let rel = Double(slotOffset) - frac
            let dist = abs(rel)
            // Smooth bell curve `focus` in [0, 1]: 1.0 at center (`dist == 0`), 0.0 for side cards (`dist >= 0.78`)
            let t = max(0.0, min(1.0, 1.0 - dist / 0.78))
            let focus = CGFloat(t * t * (3.0 - 2.0 * t))

            // Side cards are compact narrow strips (`136 × 286`), center card expands to `780 × 452`
            let sideScale = CGFloat(max(0.76, 1.0 - max(0.0, dist - 1.0) * 0.10))
            let w = (136.0 * sideScale) + focus * (780.0 - 136.0 * sideScale)
            let h = (286.0 * sideScale) + focus * (452.0 - 286.0 * sideScale)
            rawItems.append((slotOffset, rel, focus, w, h))
        }

        // Accumulate X positions outward from the exact center (`rel == 0` -> `cx = 960`) so neighboring cards never overlap awkwardly
        // Interpolate center X smoothly using non-linear Coverflow spacing:
        func coverflowCenterX(for rel: Double) -> CGFloat {
            let sign: Double = rel >= 0 ? 1.0 : -1.0
            let a = abs(rel)
            let offsetPx: Double
            if a <= 1.0 {
                // Smoothly transition across the wide center stage (`490 px` from center to first neighbor)
                let ease = sin(a * .pi * 0.5)
                offsetPx = ease * 490.0
            } else {
                // Side strips are tightly packed (`148 px` pitch in the wings)
                offsetPx = 490.0 + (a - 1.0) * 148.0
            }
            return 960.0 + CGFloat(sign * offsetPx)
        }

        var renderList: [SlotItem] = []
        for entry in rawItems {
            let cx = coverflowCenterX(for: entry.rel)
            let cy: CGFloat = 240.0
            let rect = CGRect(x: cx - entry.w * 0.5, y: cy - entry.h * 0.5, width: entry.w, height: entry.h)
            if rect.maxX < -20 || rect.minX > 1940 {
                continue
            }
            let wrappedIdx = ((baseIdx + entry.slotOffset) % skins.count + skins.count) % skins.count
            renderList.append(SlotItem(skin: skins[wrappedIdx], itemIdx: wrappedIdx, rel: entry.rel, focus: entry.focus, rect: rect))
        }

        // Sort back-to-front (furthest side cards drawn first, magnified center card drawn on top)
        renderList.sort { abs($0.rel) > abs($1.rel) }

        for item in renderList {
            drawSpotlightCard(ctx, skin: item.skin, rect: item.rect, focus: item.focus, rel: item.rel,
                              index: item.itemIdx, time: time, reducedMotion: reducedMotion)
        }
    }

    private func drawSpotlightCard(_ ctx: CGContext, skin: ArknightsSkinAsset.SkinItem,
                                   rect: CGRect, focus: CGFloat, rel: Double,
                                   index: Int, time: Double, reducedMotion: Bool) {
        let cornerRadius: CGFloat = 8.0 + focus * 6.0
        let cardPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        let brandAccent = brandColor(for: skin.brandCapital, groupName: skin.groupName)
        let isSpecialDyn = (skin.dynType == "SP-DYN")

        // Shadow & outer glow when focused in center
        ctx.saveGState()
        if focus > 0.25 {
            ctx.setShadow(offset: CGSize(width: 0, height: 8), blur: 22,
                          color: brandAccent.copy(alpha: 0.38 * focus) ?? brandAccent)
        } else {
            ctx.setShadow(offset: CGSize(width: 0, height: 4), blur: 8,
                          color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.45))
        }
        ctx.setFillColor(CGColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0))
        ctx.addPath(cardPath)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        let infoBarH: CGFloat = 46.0 + focus * 42.0
        let stageH = rect.height - infoBarH
        let stageRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: stageH)

        // 1. Draw Small Side-Mode Portrait (`portraitImage`, 1:2 aspect) when `focus < 0.85`
        if focus < 0.92 {
            let pTop = CGColor(red: 0.16, green: 0.17, blue: 0.20, alpha: 1.0)
            let pBot = CGColor(red: 0.09, green: 0.10, blue: 0.12, alpha: 1.0)
            if let pg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                   colors: [pTop, pBot] as CFArray,
                                   locations: [0.0, 1.0]) {
                ctx.drawLinearGradient(pg,
                                       start: CGPoint(x: stageRect.midX, y: stageRect.minY),
                                       end: CGPoint(x: stageRect.midX, y: stageRect.maxY),
                                       options: [])
            }

            // Keep 1:2 portrait strictly proportional (`w = h * 0.5`)
            let portH = stageRect.height * 1.05
            let portW = portH * 0.5
            let portRect = CGRect(x: stageRect.midX - portW * 0.5, y: stageRect.minY - 4, width: portW, height: portH)
            drawCGImage(ctx, skin.portraitImage, in: portRect)
        }

        // 2. Cross-fade into Full-Scene 1:1 Proportional Splash Art (`splashImage`) as card enters center (`focus > 0.08`)
        if focus > 0.08 {
            ctx.saveGState()
            ctx.setAlpha(min(1.0, focus * 1.15))

            ctx.setFillColor(CGColor(red: 0.05, green: 0.06, blue: 0.08, alpha: 1.0))
            ctx.fill(stageRect)

            let spImg = skin.splashImage
            let spAspect = CGFloat(spImg.width) / CGFloat(max(1, spImg.height))

            // Soft dimmed atmospheric fill behind left/right edges
            let bgW = stageRect.width * 1.04
            let bgH = bgW / spAspect
            drawCGImage(ctx, spImg, in: CGRect(x: stageRect.midX - bgW * 0.5, y: stageRect.midY - bgH * 0.5, width: bgW, height: bgH))
            ctx.setFillColor(CGColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 0.74))
            ctx.fill(stageRect)

            // Strictly proportional Full-Scene Splash Art in the center stage (never squashed!)
            let fitH = stageRect.height * 1.02
            let fitW = fitH * spAspect
            let splashRect = CGRect(
                x: stageRect.midX - fitW * 0.5 - 24.0 * focus,
                y: stageRect.midY - fitH * 0.5,
                width: fitW,
                height: fitH
            )
            drawCGImage(ctx, spImg, in: splashRect)

            // Top vignette for badges
            let vigTop = CGColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 0.76)
            let vigClear = CGColor(red: 0.03, green: 0.04, blue: 0.06, alpha: 0.0)
            if let vg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                   colors: [vigTop, vigClear] as CFArray,
                                   locations: [0.0, 1.0]) {
                ctx.drawLinearGradient(vg,
                                       start: CGPoint(x: stageRect.midX, y: stageRect.minY),
                                       end: CGPoint(x: stageRect.midX, y: stageRect.minY + 58),
                                       options: [])
            }
            ctx.restoreGState()
        }

        // Top Brand Color Ribbon
        ctx.setFillColor(brandAccent)
        ctx.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 3.0 + focus * 1.5))

        // Top-Left Authentic PRTS Profession Badge
        let profSize: CGFloat = 26.0 + focus * 14.0
        let profBox = CGRect(x: rect.minX + 8 + focus * 6, y: rect.minY + 8 + focus * 6, width: profSize, height: profSize)
        let profPath = CGPath(roundedRect: profBox, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.setFillColor(CGColor(red: 0.10, green: 0.11, blue: 0.14, alpha: 0.90))
        ctx.addPath(profPath)
        ctx.fillPath()
        ctx.setStrokeColor(brandAccent.copy(alpha: 0.85) ?? brandAccent)
        ctx.setLineWidth(1.0)
        ctx.addPath(profPath)
        ctx.strokePath()
        drawCGImage(ctx, skin.professionImage, in: profBox.insetBy(dx: 3, dy: 3))

        // Expanded Center Details (Brand Pill, SP-DYN/L2D Badge, Overlapping Portrait Inset)
        if focus > 0.45 {
            let detailAlpha = min(1.0, (focus - 0.45) / 0.45)
            ctx.saveGState()
            ctx.setAlpha(detailAlpha)

            let brandPill = CGRect(x: profBox.maxX + 8, y: profBox.minY + 3, width: 235, height: 34)
            let brandPillPath = CGPath(roundedRect: brandPill, cornerWidth: 6, cornerHeight: 6, transform: nil)
            ctx.setFillColor(CGColor(red: 0.10, green: 0.11, blue: 0.14, alpha: 0.84))
            ctx.addPath(brandPillPath)
            ctx.fillPath()
            ctx.setFillColor(brandAccent)
            ctx.fill(CGRect(x: brandPill.minX, y: brandPill.minY + 6, width: 3.5, height: 22))

            let bCap = truncateText(skin.brandCapital, maxWidth: 210, font: .monospacedSystemFont(ofSize: 11.0, weight: .bold))
            Draw.text(ctx, bCap, x: Int(brandPill.minX + 10), y: Int(brandPill.minY + 4),
                      font: .monospacedSystemFont(ofSize: 11.0, weight: .bold), color: brandAccent)
            let bName = truncateText(skin.groupName, maxWidth: 210, font: .systemFont(ofSize: 11.0, weight: .semibold))
            Draw.text(ctx, bName, x: Int(brandPill.minX + 10), y: Int(brandPill.minY + 18),
                      font: .systemFont(ofSize: 11.0, weight: .semibold),
                      color: CGColor(red: 0.88, green: 0.90, blue: 0.94, alpha: 0.95))

            // Top-Right SP-DYN / LIVE2D Badge
            let dynW: CGFloat = isSpecialDyn ? 138.0 : 120.0
            let dynRect = CGRect(x: rect.maxX - dynW - 14, y: profBox.minY + 4, width: dynW, height: 30)
            let dynPath = CGPath(roundedRect: dynRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
            let dynBorder = isSpecialDyn ? CGColor(red: 0.98, green: 0.78, blue: 0.35, alpha: 0.95) : brandAccent
            ctx.setFillColor(CGColor(red: 0.11, green: 0.12, blue: 0.16, alpha: 0.88))
            ctx.addPath(dynPath)
            ctx.fillPath()
            ctx.setStrokeColor(dynBorder)
            ctx.setLineWidth(1.4)
            ctx.addPath(dynPath)
            ctx.strokePath()

            let dynLabel = isSpecialDyn ? "♦ SP-DYN · 特殊动态" : "♦ LIVE2D · 动态立绘"
            Draw.centeredText(ctx, dynLabel, cx: Int(dynRect.midX), y: Int(dynRect.minY + 7),
                              font: .systemFont(ofSize: 11.5, weight: .bold),
                              color: isSpecialDyn ? CGColor(red: 1.0, green: 0.90, blue: 0.62, alpha: 1.0) : CGColor(red: 0.95, green: 0.97, blue: 1.0, alpha: 1.0))

            ctx.restoreGState()
        }

        // 3. Bottom Editorial Info Bar
        let infoRect = CGRect(x: rect.minX, y: rect.minY + stageH, width: rect.width, height: infoBarH)
        ctx.setFillColor(CGColor(red: 0.968, green: 0.972, blue: 0.980, alpha: 1.0))
        ctx.fill(infoRect)
        ctx.setFillColor(brandAccent)
        ctx.fill(CGRect(x: rect.minX, y: infoRect.minY, width: rect.width, height: 3.0))

        if focus > 0.45 {
            // Full Center Info Layout: Large Skin Title + Operator Name + Illustrator + Outfit Voice Line + Right Portrait Card
            let textMaxW = rect.width - 138.0
            let titleStr = truncateText("「\(skin.skinName)」", maxWidth: textMaxW, font: .systemFont(ofSize: 21.0, weight: .bold))
            Draw.text(ctx, titleStr, x: Int(rect.minX + 16), y: Int(infoRect.minY + 10),
                      font: .systemFont(ofSize: 21.0, weight: .bold),
                      color: CGColor(red: 0.13, green: 0.14, blue: 0.17, alpha: 1.0))

            let titleW = (titleStr as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 21.0, weight: .bold)]).width
            let opX = rect.minX + 26 + titleW
            ctx.setFillColor(brandAccent)
            ctx.fill(CGRect(x: opX, y: infoRect.minY + 16, width: 10, height: 10))
            Draw.text(ctx, skin.operatorName, x: Int(opX + 15), y: Int(infoRect.minY + 12),
                      font: .systemFont(ofSize: 17.0, weight: .bold),
                      color: CGColor(red: 0.26, green: 0.28, blue: 0.33, alpha: 1.0))

            Draw.text(ctx, "ILLUST // \(skin.drawerName)",
                      x: Int(rect.minX + 18), y: Int(infoRect.minY + 39),
                      font: .monospacedSystemFont(ofSize: 11.0, weight: .semibold),
                      color: CGColor(red: 0.48, green: 0.51, blue: 0.57, alpha: 1.0))

            let quoteRaw = skin.dialog.isEmpty ? skin.groupName : skin.dialog
            let quoteStr = truncateText(quoteRaw, maxWidth: textMaxW, font: .systemFont(ofSize: 12.5, weight: .medium))
            Draw.text(ctx, quoteStr, x: Int(rect.minX + 18), y: Int(infoRect.minY + 60),
                      font: .systemFont(ofSize: 12.5, weight: .medium),
                      color: CGColor(red: 0.34, green: 0.36, blue: 0.41, alpha: 0.96))

            // Overlapping Live Animated Spine Chibi Stage OR 1:2 Store Portrait Card on bottom-right of Center Stage
            let frames = skin.spineFrames
            if !frames.isEmpty {
                let stageBox = CGRect(x: rect.maxX - 154, y: rect.maxY - 186, width: 142, height: 174)
                let stageBoxPath = CGPath(roundedRect: stageBox, cornerWidth: 10, cornerHeight: 10, transform: nil)
                ctx.saveGState()
                ctx.setShadow(offset: CGSize(width: 0, height: 5), blur: 10,
                              color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.45))
                ctx.setFillColor(CGColor(red: 0.11, green: 0.12, blue: 0.15, alpha: 0.94))
                ctx.addPath(stageBoxPath)
                ctx.fillPath()
                ctx.restoreGState()

                // Glowing floor ring under animated Spine chibi
                ctx.setFillColor(brandAccent.copy(alpha: 0.28) ?? brandAccent)
                ctx.fillEllipse(in: CGRect(x: stageBox.midX - 46, y: stageBox.maxY - 26, width: 92, height: 16))

                let fIdx = reducedMotion ? 0 : Int(floor(time * ArknightsSkinAsset.spineFps)) % frames.count
                let spriteRect = CGRect(x: stageBox.midX - 72, y: stageBox.minY - 6, width: 144, height: 173)
                drawCGImage(ctx, frames[fIdx], in: spriteRect)

                ctx.setStrokeColor(brandAccent.copy(alpha: 0.90) ?? brandAccent)
                ctx.setLineWidth(1.8)
                ctx.addPath(stageBoxPath)
                ctx.strokePath()
            } else {
                let insetW: CGFloat = 98.0
                let insetH: CGFloat = 196.0
                let insetRect = CGRect(x: rect.maxX - insetW - 16, y: rect.maxY - insetH - 10, width: insetW, height: insetH)
                let insetPath = CGPath(roundedRect: insetRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
                ctx.saveGState()
                ctx.setShadow(offset: CGSize(width: 0, height: 4), blur: 8,
                              color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.40))
                ctx.setFillColor(CGColor(red: 0.15, green: 0.16, blue: 0.19, alpha: 1.0))
                ctx.addPath(insetPath)
                ctx.fillPath()
                ctx.restoreGState()

                ctx.saveGState()
                ctx.addPath(insetPath)
                ctx.clip()
                drawCGImage(ctx, skin.portraitImage, in: insetRect)
                ctx.restoreGState()

                ctx.setStrokeColor(CGColor(red: 0.95, green: 0.96, blue: 0.98, alpha: 0.96))
                ctx.setLineWidth(2.0)
                ctx.addPath(insetPath)
                ctx.strokePath()
            }
        } else {
            // Compact Side Strip Label: Skin Name + Operator Name
            let sTitle = truncateText(skin.skinName, maxWidth: rect.width - 14, font: .systemFont(ofSize: 12.5, weight: .bold))
            Draw.centeredText(ctx, sTitle, cx: Int(rect.midX), y: Int(infoRect.minY + 7),
                              font: .systemFont(ofSize: 12.5, weight: .bold),
                              color: CGColor(red: 0.15, green: 0.16, blue: 0.20, alpha: 1.0))
            let opTitle = truncateText(skin.operatorName, maxWidth: rect.width - 14, font: .systemFont(ofSize: 11.0, weight: .semibold))
            Draw.centeredText(ctx, opTitle, cx: Int(rect.midX), y: Int(infoRect.minY + 25),
                              font: .systemFont(ofSize: 11.0, weight: .semibold),
                              color: CGColor(red: 0.42, green: 0.45, blue: 0.50, alpha: 1.0))
        }

        // Darken side cards slightly so the magnified center card commands full spotlight attention!
        let sideDim = CGFloat(max(0.0, min(0.52, (1.0 - Double(focus)) * 0.38 + max(0.0, abs(rel) - 1.0) * 0.08)))
        if sideDim > 0.01 {
            ctx.setFillColor(CGColor(red: 0.03, green: 0.04, blue: 0.06, alpha: sideDim))
            ctx.fill(rect)
        }

        ctx.restoreGState()

        // Outer border (bright brand/gold on center spotlight card, muted gunmetal on side cards)
        let borderCol = focus > 0.5
            ? (isSpecialDyn ? CGColor(red: 0.96, green: 0.78, blue: 0.36, alpha: 0.95) : brandAccent)
            : CGColor(red: 0.28, green: 0.30, blue: 0.35, alpha: 0.75)
        ctx.setStrokeColor(borderCol)
        ctx.setLineWidth(1.2 + focus * 1.2)
        ctx.addPath(cardPath)
        ctx.strokePath()
    }

    // MARK: - Mode 2: 7-Card Vertical Boutique Strip (`252 × 444`)

    private func drawBoutiqueStripCarousel(_ ctx: CGContext, skins: [ArknightsSkinAsset.SkinItem],
                                           dt: Double, time: Double, reducedMotion: Bool) {
        let cardW: CGFloat = 252.0
        let cardH: CGFloat = 444.0
        let gapX: CGFloat = 18.0
        let pitch = Double(cardW + gapX)
        let totalCycle = pitch * Double(skins.count)

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if skins.count > 7 && speed > 0.1 {
            scrollProgress = (scrollProgress + dt * speed).truncatingRemainder(dividingBy: totalCycle)
        }

        let firstSlot = Int(floor(scrollProgress / pitch))
        let subOffset = scrollProgress - Double(firstSlot) * pitch
        let leftMargin: Double = 18.0
        let cardY: CGFloat = 18.0

        for slot in 0..<9 {
            let itemIdx = ((firstSlot + slot) % skins.count + skins.count) % skins.count
            let drawX = CGFloat(leftMargin + Double(slot) * pitch - subOffset)
            if drawX > 1935 || drawX + cardW < -20 {
                continue
            }
            let skin = skins[itemIdx]
            let cardRect = CGRect(x: drawX, y: cardY, width: cardW, height: cardH)
            drawFashionStripCard(ctx, skin: skin, rect: cardRect)
        }
    }

    private func drawFashionStripCard(_ ctx: CGContext, skin: ArknightsSkinAsset.SkinItem, rect: CGRect) {
        let cornerRadius: CGFloat = 10.0
        let cardPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        let brandAccent = brandColor(for: skin.brandCapital, groupName: skin.groupName)

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        let headerRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 36)
        ctx.setFillColor(CGColor(red: 0.13, green: 0.14, blue: 0.16, alpha: 1.0))
        ctx.fill(headerRect)
        ctx.setFillColor(brandAccent)
        ctx.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 4))

        let brandCapStr = truncateText(skin.brandCapital, maxWidth: 145, font: .monospacedSystemFont(ofSize: 10.5, weight: .bold))
        Draw.text(ctx, brandCapStr, x: Int(rect.minX + 12), y: Int(rect.minY + 12),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .bold), color: brandAccent)

        let portWindow = CGRect(x: rect.minX, y: rect.minY + 36, width: rect.width, height: 320)
        let spImg = skin.splashImage
        let spAspect = CGFloat(spImg.width) / CGFloat(max(1, spImg.height))
        let spDrawH: CGFloat = 320.0
        let spDrawW: CGFloat = spDrawH * spAspect
        drawCGImage(ctx, spImg, in: CGRect(x: portWindow.midX - spDrawW * 0.5, y: portWindow.minY, width: spDrawW, height: spDrawH))
        ctx.setFillColor(CGColor(red: 0.06, green: 0.07, blue: 0.09, alpha: 0.55))
        ctx.fill(portWindow)

        let imgW: CGFloat = 176.0
        let imgH: CGFloat = 352.0
        let imgRect = CGRect(x: rect.midX - imgW * 0.5, y: portWindow.minY - 8, width: imgW, height: imgH)
        drawCGImage(ctx, skin.portraitImage, in: imgRect)

        let profBox = CGRect(x: rect.minX + 10, y: portWindow.minY + 10, width: 34, height: 34)
        ctx.setFillColor(CGColor(red: 0.10, green: 0.11, blue: 0.13, alpha: 0.88))
        ctx.fill(profBox)
        drawCGImage(ctx, skin.professionImage, in: profBox.insetBy(dx: 3, dy: 3))

        let infoRect = CGRect(x: rect.minX, y: rect.minY + 356, width: rect.width, height: rect.height - 356)
        ctx.setFillColor(CGColor(red: 0.965, green: 0.969, blue: 0.978, alpha: 1.0))
        ctx.fill(infoRect)
        ctx.setFillColor(brandAccent)
        ctx.fill(CGRect(x: rect.minX, y: infoRect.minY, width: rect.width, height: 3.5))

        let skinTitle = truncateText("「\(skin.skinName)」", maxWidth: rect.width - 20, font: .systemFont(ofSize: 17.5, weight: .bold))
        Draw.text(ctx, skinTitle, x: Int(rect.minX + 10), y: Int(infoRect.minY + 10),
                  font: .systemFont(ofSize: 17.5, weight: .bold), color: CGColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 1.0))
        Draw.text(ctx, skin.operatorName, x: Int(rect.minX + 14), y: Int(infoRect.minY + 38),
                  font: .systemFont(ofSize: 14.5, weight: .bold), color: CGColor(red: 0.25, green: 0.27, blue: 0.31, alpha: 1.0))

        ctx.restoreGState()
        ctx.setStrokeColor(CGColor(red: 0.34, green: 0.36, blue: 0.40, alpha: 0.90))
        ctx.setLineWidth(1.3)
        ctx.addPath(cardPath)
        ctx.strokePath()
    }

    // MARK: - Helpers

    private func drawBoutiqueBackground(_ ctx: CGContext, skins: [ArknightsSkinAsset.SkinItem], time: Double) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        let topCol = CGColor(red: 0.082, green: 0.086, blue: 0.102, alpha: 1.0)
        let botCol = CGColor(red: 0.045, green: 0.048, blue: 0.058, alpha: 1.0)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [topCol, botCol] as CFArray,
                                 locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: 0, y: 0),
                                   end: CGPoint(x: 0, y: 480),
                                   options: [])
        } else {
            ctx.setFillColor(topCol)
            ctx.fill(fullRect)
        }

        // Subtle center spotlight beam behind the active center showcase card
        let spotCenter = CGPoint(x: 960, y: 240)
        let c0 = CGColor(red: 0.22, green: 0.26, blue: 0.36, alpha: 0.32)
        let c1 = CGColor(red: 0.05, green: 0.06, blue: 0.08, alpha: 0.0)
        if let rGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [c0, c1] as CFArray,
                                  locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(rGrad,
                                   startCenter: spotCenter, startRadius: 40,
                                   endCenter: spotCenter, endRadius: 560,
                                   options: [])
        }
    }

    private func brandColor(for brandCapital: String, groupName: String) -> CGColor {
        let upper = brandCapital.uppercased()
        if upper.contains("CORAL") || groupName.contains("珊瑚") {
            return CGColor(red: 0.16, green: 0.68, blue: 0.88, alpha: 1.0)
        } else if upper.contains("WITCH") || groupName.contains("巫异") {
            return CGColor(red: 0.72, green: 0.32, blue: 0.86, alpha: 1.0)
        } else if upper.contains("0011") || groupName.contains("0011") {
            return CGColor(red: 0.88, green: 0.28, blue: 0.24, alpha: 1.0)
        } else if upper.contains("AMBIENCE") || groupName.contains("音律") {
            return CGColor(red: 0.92, green: 0.68, blue: 0.22, alpha: 1.0)
        } else if upper.contains("TEST") || groupName.contains("忒斯特") {
            return CGColor(red: 0.28, green: 0.76, blue: 0.58, alpha: 1.0)
        } else if upper.contains("ITERATION") || groupName.contains("命途") {
            return CGColor(red: 0.88, green: 0.36, blue: 0.48, alpha: 1.0)
        } else if upper.contains("BLOODLINE") || groupName.contains("斗争") {
            return CGColor(red: 0.92, green: 0.46, blue: 0.18, alpha: 1.0)
        } else {
            return CGColor(red: 0.26, green: 0.52, blue: 0.92, alpha: 1.0)
        }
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

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }
}
