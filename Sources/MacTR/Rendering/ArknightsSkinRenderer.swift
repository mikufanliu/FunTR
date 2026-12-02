// ArknightsSkinRenderer.swift — Frameless Full-Height 1920 × 480 Arknights Dynamic Illustration Spotlight (无边框满屏动态大立绘展台)
//
// No card borders, no bottom white text bar, no bottom-right chibi inset:
//   · Center stage (`x = 960`) renders the FULL-HEIGHT (`480px`) frameless Dynamic Illustration (`fullStageFrames` from PRTS `spine38/dyn/`)
//     playing real skeletal animation frames across the entire height of the screen!
//   · Side strips are small, dimmed frameless vertical portraits receding into the wings
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class ArknightsSkinRenderer {
    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case wideSplash    = "无边框满屏动态大图聚光展台 (中间大图真动态)"
        case boutiqueStrip = "时装商店竖幅长卷 (7连立绘)"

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
                return 36.0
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

        drawBoutiqueBackground(ctx)

        if Self.layoutMode == .wideSplash {
            drawFramelessCenterSpotlight(ctx, skins: activeSkins, dt: dt, time: time, reducedMotion: reducedMotion)
        } else {
            drawBoutiqueStripCarousel(ctx, skins: activeSkins, dt: dt, time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - Mode 1: Frameless Full-Height Dynamic Illustration Spotlight (No borders, no bottom text, no chibi inset!)

    private func drawFramelessCenterSpotlight(_ ctx: CGContext, skins: [ArknightsSkinAsset.SkinItem],
                                              dt: Double, time: Double, reducedMotion: Bool) {
        guard !skins.isEmpty else {
            return
        }
        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if skins.count > 1 && speed > 0.1 {
            let itemsPerSec = speed / 180.0
            scrollProgress = (scrollProgress + dt * itemsPerSec).truncatingRemainder(dividingBy: Double(skins.count))
        }

        let baseIdx = Int(floor(scrollProgress))
        let frac = scrollProgress - Double(baseIdx)

        struct SlotItem {
            let skin: ArknightsSkinAsset.SkinItem
            let itemIdx: Int
            let rel: Double
            let focus: CGFloat
            let cx: CGFloat
        }

        func coverflowCenterX(for rel: Double) -> CGFloat {
            let sign: Double = rel >= 0 ? 1.0 : -1.0
            let a = abs(rel)
            let offsetPx: Double
            if a <= 1.0 {
                let ease = sin(a * .pi * 0.5)
                offsetPx = ease * 460.0
            } else {
                offsetPx = 460.0 + (a - 1.0) * 128.0
            }
            return 960.0 + CGFloat(sign * offsetPx)
        }

        var renderList: [SlotItem] = []
        for slotOffset in -5...5 {
            let rel = Double(slotOffset) - frac
            let dist = abs(rel)
            let t = max(0.0, min(1.0, 1.0 - dist / 0.72))
            let focus = CGFloat(t * t * (3.0 - 2.0 * t))
            let cx = coverflowCenterX(for: rel)
            if cx < -150 || cx > 2070 {
                continue
            }
            let wrappedIdx = ((baseIdx + slotOffset) % skins.count + skins.count) % skins.count
            renderList.append(SlotItem(skin: skins[wrappedIdx], itemIdx: wrappedIdx, rel: rel, focus: focus, cx: cx))
        }

        // Draw back-to-front so the full-height center dynamic illustration floats cleanly on top
        renderList.sort { abs($0.rel) > abs($1.rel) }

        for item in renderList {
            drawFramelessSlot(ctx, skin: item.skin, cx: item.cx, focus: item.focus, rel: item.rel,
                              index: item.itemIdx, time: time, reducedMotion: reducedMotion)
        }
    }

    private func drawFramelessSlot(_ ctx: CGContext, skin: ArknightsSkinAsset.SkinItem,
                                   cx: CGFloat, focus: CGFloat, rel: Double,
                                   index: Int, time: Double, reducedMotion: Bool) {
        let dist = abs(rel)

        // 1. Small Dimmed Side Strips (`focus < 0.85`): narrow 1:2 portrait strips receding into the dark wings
        if focus < 0.88 {
            let sideScale = CGFloat(max(0.62, 1.0 - max(0.0, dist - 1.0) * 0.12))
            let w: CGFloat = 112.0 * sideScale
            let h: CGFloat = 224.0 * sideScale
            let sideRect = CGRect(x: cx - w * 0.5, y: 240.0 - h * 0.5, width: w, height: h)

            ctx.saveGState()
            let sideAlpha = CGFloat(max(0.18, min(0.75, (1.0 - Double(focus)) * (0.72 - max(0.0, dist - 1.0) * 0.12))))
            ctx.setAlpha(sideAlpha)
            let clipPath = CGPath(roundedRect: sideRect, cornerWidth: 6, cornerHeight: 6, transform: nil)
            ctx.addPath(clipPath)
            ctx.clip()
            drawCGImage(ctx, skin.portraitImage, in: sideRect)
            ctx.restoreGState()
        }

        // 2. Center Full-Height (`480px`) Frameless Dynamic Big Illustration (`focus > 0.05`)
        if focus > 0.05 {
            ctx.saveGState()
            ctx.setAlpha(min(1.0, focus * 1.15))

            let animFrames = skin.fullStageFrames
            if !animFrames.isEmpty {
                // Real Full-Stage Spine Animated Dynamic Illustration (`560 × 460` transparent frame, scaled proportionally to full 480px height!)
                let frameIdx = reducedMotion ? 0 : Int(floor(time * ArknightsSkinAsset.fullStageFps)) % animFrames.count
                let frameImg = animFrames[frameIdx]
                let aspect = CGFloat(frameImg.width) / CGFloat(max(1, frameImg.height))
                let targetH: CGFloat = 320.0 + focus * 158.0
                let targetW: CGFloat = targetH * aspect
                let drawRect = CGRect(x: cx - targetW * 0.5, y: 240.0 - targetH * 0.5, width: targetW, height: targetH)
                drawCGImage(ctx, frameImg, in: drawRect)
            } else {
                // Fallback for skins without PRTS spine38/dyn: full-height 1:1 proportional splash art
                let spImg = skin.splashImage
                let aspect = CGFloat(spImg.width) / CGFloat(max(1, spImg.height))
                let targetH: CGFloat = 320.0 + focus * 156.0
                let targetW: CGFloat = targetH * aspect
                let drawRect = CGRect(x: cx - targetW * 0.5, y: 240.0 - targetH * 0.5, width: targetW, height: targetH)
                let clipPath = CGPath(roundedRect: drawRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
                ctx.addPath(clipPath)
                ctx.clip()
                drawCGImage(ctx, spImg, in: drawRect)
            }

            ctx.restoreGState()
        }
    }

    // MARK: - Mode 2: 7-Card Vertical Boutique Strip (`252 × 444`)

    private func drawBoutiqueStripCarousel(_ ctx: CGContext, skins: [ArknightsSkinAsset.SkinItem],
                                           dt: Double, time: Double, reducedMotion: Bool) {
        let cardW: CGFloat = 240.0
        let cardH: CGFloat = 460.0
        let gapX: CGFloat = 16.0
        let pitch = Double(cardW + gapX)
        let totalCycle = pitch * Double(skins.count)

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        if skins.count > 7 && speed > 0.1 {
            scrollProgress = (scrollProgress + dt * speed).truncatingRemainder(dividingBy: totalCycle)
        }

        let firstSlot = Int(floor(scrollProgress / pitch))
        let subOffset = scrollProgress - Double(firstSlot) * pitch

        for slot in 0..<9 {
            let itemIdx = ((firstSlot + slot) % skins.count + skins.count) % skins.count
            let drawX = CGFloat(16.0 + Double(slot) * pitch - subOffset)
            if drawX > 1935 || drawX + cardW < -20 {
                continue
            }
            let skin = skins[itemIdx]
            let rect = CGRect(x: drawX, y: 10, width: cardW, height: cardH)
            ctx.saveGState()
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 8, cornerHeight: 8, transform: nil))
            ctx.clip()
            drawCGImage(ctx, skin.portraitImage, in: rect)
            ctx.restoreGState()
        }
    }

    // MARK: - Helpers

    private func drawBoutiqueBackground(_ ctx: CGContext) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        let topCol = CGColor(red: 0.055, green: 0.058, blue: 0.070, alpha: 1.0)
        let botCol = CGColor(red: 0.028, green: 0.030, blue: 0.038, alpha: 1.0)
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

        // Soft center spotlight glow behind the 480px full-height dynamic illustration
        let spotCenter = CGPoint(x: 960, y: 240)
        let c0 = CGColor(red: 0.18, green: 0.22, blue: 0.32, alpha: 0.38)
        let c1 = CGColor(red: 0.03, green: 0.04, blue: 0.05, alpha: 0.0)
        if let rGrad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [c0, c1] as CFArray,
                                  locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(rGrad,
                                   startCenter: spotCenter, startRadius: 20,
                                   endCenter: spotCenter, endRadius: 480,
                                   options: [])
        }
    }

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }
}
