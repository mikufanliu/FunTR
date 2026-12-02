// ArknightsSkinRenderer.swift — 1920 × 480 Arknights Dynamic Skin Widescreen Showcase Gallery (全画幅动态皮肤陈列馆)
//
// Upgrades the Fashion Showcase from narrow 1:2 strips to grand widescreen Full-Splash Dynamic Skin showcases:
//   · Mode 1 (`wideSplash`): 3 widescreen Full-Splash Showcase Cards (`612 × 444`) visible across 1920 × 480
//     - Shows the entire 2560 × 2560 full-scene dynamic illustration (`splashImage`) with smooth Ken Burns camera breathing & floating light motes
//     - Official Live2D (`DYN · 动态立绘`) & Special Dynamic (`SP-DYN · 特殊动态`) holographic prism badges
//     - Authentic PRTS profession badge + Fashion Brand header (`TEST COLLECTION`, `EPOQUE`, `AMBIENCE SYNESTHESIA`, `ITERATION PROVIDENCE`, `0011`, `CORAL COAST`)
//     - Overlapping boutique portrait card (`portraitImage`) + editorial bottom bar with outfit title, operator name, illustrator credit & voice line
//   · Mode 2 (`boutiqueStrip`): 7 vertical store portrait windows (`252 × 444`) across 1920 × 480
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class ArknightsSkinRenderer {
    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case wideSplash    = "动态皮肤宽幅画报展柜 (全场景大立绘+运镜特效)"
        case boutiqueStrip = "时装商店竖幅橱窗长卷 (7连紧凑立绘卡)"

        var id: String { rawValue }
    }

    private var scrollOffsetPx: Double = 0.0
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

        drawBoutiqueBackground(ctx, time: time)

        if Self.layoutMode == .wideSplash {
            drawWideSplashCarousel(ctx, skins: activeSkins, dt: dt, time: time, reducedMotion: reducedMotion)
        } else {
            drawBoutiqueStripCarousel(ctx, skins: activeSkins, dt: dt, time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - Mode 1: Widescreen Full-Splash Dynamic Skin Showcase (`612 × 444` per card, 3 visible across 1920 × 480)

    private func drawWideSplashCarousel(_ ctx: CGContext, skins: [ArknightsSkinAsset.SkinItem],
                                        dt: Double, time: Double, reducedMotion: Bool) {
        let cardW: CGFloat = 612.0
        let cardH: CGFloat = 444.0
        let gapX: CGFloat = 22.0
        let pitch = Double(cardW + gapX)
        let totalCycle = pitch * Double(skins.count)

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if skins.count > 3 && speed > 0.1 {
            scrollOffsetPx = (scrollOffsetPx + dt * speed).truncatingRemainder(dividingBy: totalCycle)
        } else if skins.count <= 3 {
            scrollOffsetPx = 0.0
        }

        let firstSlot = Int(floor(scrollOffsetPx / pitch))
        let subOffset = scrollOffsetPx - Double(firstSlot) * pitch
        let leftMargin: Double = 20.0
        let cardY: CGFloat = 18.0

        for slot in 0..<5 {
            let itemIdx = (firstSlot + slot) % skins.count
            let drawX = CGFloat(leftMargin + Double(slot) * pitch - subOffset)
            if drawX > 1935 || drawX + cardW < -20 {
                continue
            }
            let skin = skins[itemIdx]
            let cardRect = CGRect(x: drawX, y: cardY, width: cardW, height: cardH)
            drawWideSplashCard(ctx, skin: skin, rect: cardRect, index: itemIdx, time: time, reducedMotion: reducedMotion)
        }
    }

    private func drawWideSplashCard(_ ctx: CGContext, skin: ArknightsSkinAsset.SkinItem,
                                    rect: CGRect, index: Int, time: Double, reducedMotion: Bool) {
        let cornerRadius: CGFloat = 12.0
        let cardPath = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        let brandAccent = brandColor(for: skin.brandCapital, groupName: skin.groupName)
        let isSpecialDyn = (skin.dynType == "SP-DYN")

        // Deep stage shadow
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 6), blur: 14,
                      color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.52))
        ctx.setFillColor(CGColor(red: 0.09, green: 0.10, blue: 0.12, alpha: 1.0))
        ctx.addPath(cardPath)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(cardPath)
        ctx.clip()

        // 1. Upper Full-Splash Dynamic Stage (`height = 354`)
        let stageH: CGFloat = 354.0
        let stageRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: stageH)

        // Preserve exact 1:1 pixel aspect ratio of `splashImage` (720 × 500) using aspect-fill
        // so the illustration is NEVER squashed or stretched!
        let imgImg = skin.splashImage
        let imgAspect = CGFloat(imgImg.width) / CGFloat(max(1, imgImg.height))
        let stageAspect = stageRect.width / stageRect.height

        let baseW: CGFloat
        let baseH: CGFloat
        if stageAspect > imgAspect {
            // Stage is wider than image: match width (or slightly narrower with dark backdrop) and let height follow 1:1 aspect
            baseW = stageRect.height * imgAspect * 1.04
            baseH = stageRect.height * 1.04
        } else {
            baseW = stageRect.width * 1.04
            baseH = (stageRect.width / imgAspect) * 1.04
        }

        // Fill dark stage backdrop first, then draw wide atmospheric backdrop + 1:1 aspect-locked foreground splash
        ctx.setFillColor(CGColor(red: 0.06, green: 0.07, blue: 0.09, alpha: 1.0))
        ctx.fill(stageRect)

        // Subtle Ken Burns living camera motion with locked 1:1 aspect ratio
        let phase = time * 1.15 + Double(index) * 1.3
        let zoom: CGFloat = reducedMotion ? 1.0 : CGFloat(1.0 + 0.025 * sin(phase))
        let panX: CGFloat = reducedMotion ? 0.0 : CGFloat(cos(phase * 0.8) * 6.0)
        let panY: CGFloat = reducedMotion ? 0.0 : CGFloat(sin(phase * 1.1) * 4.0)

        // Ambient side-fill (aspect-fill across 612w, dimmed) so there are no harsh black bars on the left/right
        let bgFillW = stageRect.width * 1.06
        let bgFillH = bgFillW / imgAspect
        let bgFillRect = CGRect(
            x: stageRect.midX - bgFillW * 0.5,
            y: stageRect.midY - bgFillH * 0.5,
            width: bgFillW,
            height: bgFillH
        )
        drawCGImage(ctx, imgImg, in: bgFillRect)
        ctx.setFillColor(CGColor(red: 0.05, green: 0.06, blue: 0.08, alpha: 0.72))
        ctx.fill(stageRect)

        // Crisp 1:1 proportional full-scene illustration in the center
        let drawW = baseW * zoom
        let drawH = baseH * zoom
        let splashDrawRect = CGRect(
            x: stageRect.midX - drawW * 0.5 + panX - 18.0,
            y: stageRect.midY - drawH * 0.5 + panY,
            width: drawW,
            height: drawH
        )
        drawCGImage(ctx, imgImg, in: splashDrawRect)

        // Subtle ambient floating L2D light motes across the stage
        if !reducedMotion {
            for mIdx in 0..<7 {
                let seed = Double(index * 13 + mIdx * 29)
                let mx = stageRect.minX + CGFloat(( seed * 47.0 + time * (18.0 + Double(mIdx * 3)) ).truncatingRemainder(dividingBy: Double(stageRect.width - 40))) + 20
                let my = stageRect.maxY - CGFloat(( seed * 31.0 + time * (14.0 + Double(mIdx * 2)) ).truncatingRemainder(dividingBy: Double(stageRect.height - 50))) - 20
                let alpha = CGFloat(0.28 + 0.25 * sin(time * 2.6 + seed))
                let r: CGFloat = (mIdx % 2 == 0) ? 2.6 : 1.8
                ctx.setFillColor(brandAccent.copy(alpha: alpha) ?? brandAccent)
                ctx.fillEllipse(in: CGRect(x: mx - r, y: my - r, width: r * 2, height: r * 2))
            }
        }

        // Top translucent gradient vignette so header badges pop cleanly
        let vigTop = CGColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 0.78)
        let vigClear = CGColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 0.0)
        if let vg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [vigTop, vigClear] as CFArray,
                               locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(vg,
                                   start: CGPoint(x: stageRect.midX, y: stageRect.minY),
                                   end: CGPoint(x: stageRect.midX, y: stageRect.minY + 62),
                                   options: [])
        }

        // Top-Left Authentic PRTS Profession Icon + Brand Series Pill
        let profBox = CGRect(x: rect.minX + 14, y: rect.minY + 12, width: 38, height: 38)
        let profPath = CGPath(roundedRect: profBox, cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.setFillColor(CGColor(red: 0.10, green: 0.11, blue: 0.14, alpha: 0.90))
        ctx.addPath(profPath)
        ctx.fillPath()
        ctx.setStrokeColor(brandAccent.copy(alpha: 0.85) ?? brandAccent)
        ctx.setLineWidth(1.2)
        ctx.addPath(profPath)
        ctx.strokePath()
        drawCGImage(ctx, skin.professionImage, in: profBox.insetBy(dx: 4, dy: 4))

        // Brand English + Chinese Tag next to Profession Icon
        let brandPill = CGRect(x: profBox.maxX + 8, y: rect.minY + 15, width: 225, height: 32)
        let brandPillPath = CGPath(roundedRect: brandPill, cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.setFillColor(CGColor(red: 0.10, green: 0.11, blue: 0.14, alpha: 0.82))
        ctx.addPath(brandPillPath)
        ctx.fillPath()
        ctx.setFillColor(brandAccent)
        ctx.fill(CGRect(x: brandPill.minX, y: brandPill.minY + 6, width: 3.5, height: 20))

        let bCap = truncateText(skin.brandCapital, maxWidth: 130, font: .monospacedSystemFont(ofSize: 11.0, weight: .bold))
        Draw.text(ctx, bCap,
                  x: Int(brandPill.minX + 10), y: Int(brandPill.minY + 4),
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .bold),
                  color: brandAccent)
        let bName = truncateText(skin.groupName, maxWidth: 205, font: .systemFont(ofSize: 10.5, weight: .semibold))
        Draw.text(ctx, bName,
                  x: Int(brandPill.minX + 10), y: Int(brandPill.minY + 17),
                  font: .systemFont(ofSize: 10.5, weight: .semibold),
                  color: CGColor(red: 0.86, green: 0.88, blue: 0.92, alpha: 0.95))

        // Top-Right Official Live2D / SP-DYN Holographic Badge
        let dynW: CGFloat = isSpecialDyn ? 136.0 : 118.0
        let dynRect = CGRect(x: rect.maxX - dynW - 14, y: rect.minY + 14, width: dynW, height: 30)
        let dynPath = CGPath(roundedRect: dynRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
        let dynBg = isSpecialDyn
            ? CGColor(red: 0.24, green: 0.14, blue: 0.32, alpha: 0.90)
            : CGColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 0.88)
        let dynBorder = isSpecialDyn
            ? CGColor(red: 0.98, green: 0.78, blue: 0.35, alpha: 0.95)
            : brandAccent
        ctx.setFillColor(dynBg)
        ctx.addPath(dynPath)
        ctx.fillPath()
        ctx.setStrokeColor(dynBorder)
        ctx.setLineWidth(1.4)
        ctx.addPath(dynPath)
        ctx.strokePath()

        // Diamond prism indicator inside Live2D badge
        let dCx = dynRect.minX + 16
        let dCy = dynRect.midY
        let diamond = CGMutablePath()
        diamond.move(to: CGPoint(x: dCx, y: dCy - 6))
        diamond.addLine(to: CGPoint(x: dCx + 6, y: dCy))
        diamond.addLine(to: CGPoint(x: dCx, y: dCy + 6))
        diamond.addLine(to: CGPoint(x: dCx - 6, y: dCy))
        diamond.closeSubpath()
        ctx.setFillColor(dynBorder)
        ctx.addPath(diamond)
        ctx.fillPath()

        let dynLabel = isSpecialDyn ? "SP-DYN · 特殊动态" : "LIVE2D · 动态立绘"
        Draw.text(ctx, dynLabel,
                  x: Int(dynRect.minX + 27), y: Int(dynRect.minY + 7),
                  font: .systemFont(ofSize: 11.5, weight: .bold),
                  color: isSpecialDyn ? CGColor(red: 1.0, green: 0.90, blue: 0.62, alpha: 1.0) : CGColor(red: 0.95, green: 0.97, blue: 1.0, alpha: 1.0))

        // 2. Bottom Pure White Editorial Info Bar (`y: rect.minY + 354 .. rect.maxY`, height = 90)
        let infoRect = CGRect(x: rect.minX, y: rect.minY + stageH, width: rect.width, height: rect.height - stageH)
        ctx.setFillColor(CGColor(red: 0.968, green: 0.972, blue: 0.980, alpha: 1.0))
        ctx.fill(infoRect)

        // Brand color accent rule
        ctx.setFillColor(brandAccent)
        ctx.fill(CGRect(x: rect.minX, y: infoRect.minY, width: rect.width, height: 3.5))

        // Left side of Info Bar: Outfit Title, Operator Name, Illustrator, and Voice Quote
        let textMaxW = rect.width - 134.0
        let titleStr = truncateText("「\(skin.skinName)」", maxWidth: textMaxW, font: .systemFont(ofSize: 20.5, weight: .bold))
        Draw.text(ctx, titleStr,
                  x: Int(rect.minX + 14), y: Int(infoRect.minY + 10),
                  font: .systemFont(ofSize: 20.5, weight: .bold),
                  color: CGColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 1.0))

        // Operator Name badge on same row as title or right next to it
        let titleW = (titleStr as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 20.5, weight: .bold)]).width
        let opX = rect.minX + 24 + titleW
        ctx.setFillColor(brandAccent)
        ctx.fill(CGRect(x: opX, y: infoRect.minY + 16, width: 10, height: 10))
        Draw.text(ctx, skin.operatorName,
                  x: Int(opX + 15), y: Int(infoRect.minY + 12),
                  font: .systemFont(ofSize: 16.5, weight: .bold),
                  color: CGColor(red: 0.28, green: 0.30, blue: 0.35, alpha: 1.0))

        // Illustrator tag
        let drawerStr = "ILLUST // \(skin.drawerName)"
        Draw.text(ctx, drawerStr,
                  x: Int(rect.minX + 16), y: Int(infoRect.minY + 39),
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .semibold),
                  color: CGColor(red: 0.48, green: 0.51, blue: 0.57, alpha: 1.0))

        // Voice / Lore line at bottom
        let quoteRaw = skin.dialog.isEmpty ? skin.groupName : skin.dialog
        let quoteStr = truncateText(quoteRaw, maxWidth: textMaxW, font: .systemFont(ofSize: 12.0, weight: .medium))
        Draw.text(ctx, quoteStr,
                  x: Int(rect.minX + 16), y: Int(infoRect.minY + 61),
                  font: .systemFont(ofSize: 12.0, weight: .medium),
                  color: CGColor(red: 0.36, green: 0.38, blue: 0.43, alpha: 0.95))

        // 3. Overlapping Store Portrait Inset Card (`portraitImage`, bottom-right, spanning stage & info bar)
        let insetW: CGFloat = 94.0
        let insetH: CGFloat = 188.0
        let insetRect = CGRect(x: rect.maxX - insetW - 14, y: rect.maxY - insetH - 10, width: insetW, height: insetH)
        let insetPath = CGPath(roundedRect: insetRect, cornerWidth: 8, cornerHeight: 8, transform: nil)

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 4), blur: 8,
                      color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.38))
        ctx.setFillColor(CGColor(red: 0.16, green: 0.17, blue: 0.20, alpha: 1.0))
        ctx.addPath(insetPath)
        ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(insetPath)
        ctx.clip()
        drawCGImage(ctx, skin.portraitImage, in: insetRect)
        ctx.restoreGState()

        ctx.setStrokeColor(CGColor(red: 0.94, green: 0.95, blue: 0.97, alpha: 0.95))
        ctx.setLineWidth(2.0)
        ctx.addPath(insetPath)
        ctx.strokePath()

        ctx.restoreGState()

        // Outer card frame
        ctx.setStrokeColor(isSpecialDyn ? CGColor(red: 0.88, green: 0.72, blue: 0.34, alpha: 0.85) : CGColor(red: 0.36, green: 0.38, blue: 0.44, alpha: 0.90))
        ctx.setLineWidth(1.5)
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
            scrollOffsetPx = (scrollOffsetPx + dt * speed).truncatingRemainder(dividingBy: totalCycle)
        } else if skins.count <= 7 {
            scrollOffsetPx = 0.0
        }

        let firstSlot = Int(floor(scrollOffsetPx / pitch))
        let subOffset = scrollOffsetPx - Double(firstSlot) * pitch
        let leftMargin: Double = 18.0
        let cardY: CGFloat = 18.0

        for slot in 0..<9 {
            let itemIdx = (firstSlot + slot) % skins.count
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

    private func drawBoutiqueBackground(_ ctx: CGContext, time: Double) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        let topCol = CGColor(red: 0.095, green: 0.100, blue: 0.115, alpha: 1.0)
        let botCol = CGColor(red: 0.058, green: 0.062, blue: 0.074, alpha: 1.0)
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
