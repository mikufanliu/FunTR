// ArknightsSkinRenderer.swift — Official Arknights UI Theme Background + Oversized Center Dwell Dynamic Illustration (官方主题背景 + 超大驻留动态立绘展台)
//
// Addresses all four visual refinements:
//   1. Official PRTS Arknights UI Theme Backgrounds (`彼端·莱茵生命`, `秘海·伊比利亚`, `商业·卡西米尔`, `庆典·周年大厅`, `显扬·拉特兰`, `山岳·炎国`, `青穰·天师府`, `意塑·萨卡兹熔炉`, `深蓝·水月之树`, `阴云·猩红古堡`, `泉湾·火山夜色`, `夜幕·罗德岛`) instead of plain black!
//   2. Long Center Dwell Pause: Each dynamic skin pauses in the center spotlight for ~5.5 seconds (82% of the cycle is stationary dwell, 18% is a smooth ease-in-out slide to the next skin) so you can fully appreciate the animation!
//   3. Fewer Side Cards: Only 1–2 subtle preview strips on each far edge (`±680 px` from center), leaving a wide, uncluttered central stage (`1160 px` wide)
//   4. Larger Center Dynamic Illustration: Scaled up to `540 px` tall (`1.12x` full screen height) so the operator and dynamic effects command the screen!
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class ArknightsSkinRenderer {
    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case wideSplash    = "中心驻留动态大图展台 (停留欣赏+两侧极简预览)"
        case boutiqueStrip = "时装商店竖幅长卷 (7连立绘)"

        var id: String { rawValue }
    }

    private var cycleCursor: Double = 0.0
    private var lastRenderTime: Double = 0.0
    private var bgCycleCursor: Double = 0.0
    private(set) var completedUnitCount: Int = 0

    /// Background switch frequency in seconds:
    ///   `0`  = follow active skin transition (default)
    ///   `-1` = locked (never auto-switch, stay on first enabled theme or `uiThemeId`)
    ///   `>0` = independent timer in seconds (e.g. 15s / 30s / 60s / 180s)
    static var backgroundSwitchIntervalSec: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsSkinBgIntervalSec") == nil {
                return 0.0
            }
            return UserDefaults.standard.double(forKey: "arknightsSkinBgIntervalSec")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsSkinBgIntervalSec")
        }
    }

    static var enabledUIThemeIDs: Set<String> {
        get {
            guard let arr = UserDefaults.standard.stringArray(forKey: "arknightsEnabledSkinUIThemes"),
                  !arr.isEmpty else {
                return Set(ArknightsSkinAsset.uiThemes.map(\.id))
            }
            return Set(arr)
        }
        set {
            UserDefaults.standard.set(Array(newValue).sorted(), forKey: "arknightsEnabledSkinUIThemes")
        }
    }

    static var uiThemeId: String {
        get {
            UserDefaults.standard.string(forKey: "arknightsSkinUIThemeId") ?? "auto"
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsSkinUIThemeId")
        }
    }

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
                return 30.0
            }
            return UserDefaults.standard.double(forKey: "arknightsSkinScrollSpeed")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsSkinScrollSpeed")
        }
    }

    static var centerScaleMultiplier: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsSkinCenterScale") == nil {
                return 1.38
            }
            return UserDefaults.standard.double(forKey: "arknightsSkinCenterScale")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsSkinCenterScale")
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

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        let prevIdx = Int(floor(cycleCursor))
        if activeSkins.count > 1 && speed > 0.1 {
            // At default speed 30, each skin gets a full ~6.0 second showcase cycle (nearly 5 seconds of stationary center dwell!)
            let cyclesPerSec = speed / 180.0
            let nextCursor = cycleCursor + dt * cyclesPerSec
            if Int(floor(nextCursor)) != prevIdx {
                completedUnitCount += 1
            }
            cycleCursor = nextCursor.truncatingRemainder(dividingBy: Double(activeSkins.count))
        } else if activeSkins.count == 1 && speed > 0.1 {
            let nextCursor = cycleCursor + dt * (speed / 180.0)
            if Int(floor(nextCursor)) != prevIdx {
                completedUnitCount += 1
            }
            cycleCursor = nextCursor.truncatingRemainder(dividingBy: 1.0)
        }

        let baseIdx = Int(floor(cycleCursor)) % max(1, activeSkins.count)
        let rawPhase = cycleCursor - floor(cycleCursor)

        // Dwell-and-Glide easing:
        // For the first 78% of each cycle (`rawPhase` in `0.0 .. 0.78`), `easedFrac == 0.0` so the center skin stays completely still in the spotlight!
        // During the final 22% (`0.78 .. 1.0`), it glides smoothly (`smoothstep`) to the next skin.
        let dwellRatio: Double = 0.78
        let easedFrac: Double
        if rawPhase < dwellRatio {
            easedFrac = 0.0
        } else {
            let t = (rawPhase - dwellRatio) / (1.0 - dwellRatio)
            easedFrac = t * t * (3.0 - 2.0 * t)
        }

        // 1. Official Arknights Home UI Theme Background (`1920 × 480`) with independent pool & frequency
        drawOfficialUIThemeBackdrop(ctx, activeIndex: baseIdx, transitionFrac: easedFrac, dt: dt, reducedMotion: reducedMotion)

        if Self.layoutMode == .wideSplash {
            drawDwellCenterSpotlight(ctx, skins: activeSkins, baseIdx: baseIdx, frac: easedFrac, time: time, reducedMotion: reducedMotion)
        } else {
            drawBoutiqueStripCarousel(ctx, skins: activeSkins, dt: dt, time: time, reducedMotion: reducedMotion)
        }
    }

    // MARK: - 1. Official PRTS Home Screen UI Theme Backdrop (`彼端 / 秘海 / 商业 / 庆典 / 显扬 / 山岳 / 青穰 / 意塑`)

    private func drawOfficialUIThemeBackdrop(_ ctx: CGContext, activeIndex: Int, transitionFrac: Double, dt: Double, reducedMotion: Bool) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        let allThemes = ArknightsSkinAsset.uiThemes
        guard !allThemes.isEmpty else {
            ctx.setFillColor(CGColor(red: 0.05, green: 0.06, blue: 0.08, alpha: 1.0))
            ctx.fill(fullRect)
            return
        }

        let enabledThemeSet = Self.enabledUIThemeIDs
        let pooledThemes = allThemes.filter { enabledThemeSet.contains($0.id) }
        let themes = pooledThemes.isEmpty ? allThemes : pooledThemes

        let chosenId = Self.uiThemeId
        let bgInterval = Self.backgroundSwitchIntervalSec

        if chosenId != "auto", let matched = allThemes.first(where: { $0.id == chosenId }) {
            drawCGImage(ctx, matched.image, in: fullRect)
        } else if bgInterval < 0 || themes.count == 1 {
            // Locked to first enabled theme in the pool
            drawCGImage(ctx, themes[0].image, in: fullRect)
        } else if bgInterval > 0.5 {
            // Independent timed background rotation within the selected background pool
            if !reducedMotion {
                bgCycleCursor = (bgCycleCursor + dt / bgInterval).truncatingRemainder(dividingBy: Double(themes.count))
            }
            let bgIdxA = Int(floor(bgCycleCursor)) % themes.count
            let bgIdxB = (bgIdxA + 1) % themes.count
            let bgRaw = bgCycleCursor - floor(bgCycleCursor)
            // Cross-fade during final 1.2s of the interval
            let fadeFrac = min(0.35, 1.2 / bgInterval)
            let bgFade: Double
            if bgRaw > 1.0 - fadeFrac {
                let u = (bgRaw - (1.0 - fadeFrac)) / fadeFrac
                bgFade = u * u * (3.0 - 2.0 * u)
            } else {
                bgFade = 0.0
            }
            drawCGImage(ctx, themes[bgIdxA].image, in: fullRect)
            if bgFade > 0.01 && bgIdxA != bgIdxB {
                ctx.saveGState()
                ctx.setAlpha(CGFloat(bgFade))
                drawCGImage(ctx, themes[bgIdxB].image, in: fullRect)
                ctx.restoreGState()
            }
        } else {
            // Follow skin transition (0.0): pair each skin with a theme from the enabled background pool
            let idxA = activeIndex % themes.count
            let idxB = (activeIndex + 1) % themes.count
            drawCGImage(ctx, themes[idxA].image, in: fullRect)
            if transitionFrac > 0.01 && idxA != idxB {
                ctx.saveGState()
                ctx.setAlpha(CGFloat(transitionFrac))
                drawCGImage(ctx, themes[idxB].image, in: fullRect)
                ctx.restoreGState()
            }
        }

        // Subtle atmospheric vignette on the left/right wings so the center dynamic illustration pops with maximum contrast
        let edgeDark = CGColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 0.58)
        let centerClear = CGColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 0.14)
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                 colors: [edgeDark, centerClear, edgeDark] as CFArray,
                                 locations: [0.0, 0.5, 1.0]) {
            ctx.drawLinearGradient(grad,
                                   start: CGPoint(x: 0, y: 240),
                                   end: CGPoint(x: 1920, y: 240),
                                   options: [])
        }
    }

    // MARK: - 2. Oversized Center Dynamic Illustration with Only 2 Far-Wing Preview Strips

    private func drawDwellCenterSpotlight(_ ctx: CGContext, skins: [ArknightsSkinAsset.SkinItem],
                                          baseIdx: Int, frac: Double, time: Double, reducedMotion: Bool) {
        guard !skins.isEmpty else {
            return
        }

        struct SlotItem {
            let skin: ArknightsSkinAsset.SkinItem
            let itemIdx: Int
            let rel: Double
            let focus: CGFloat
            let cx: CGFloat
        }

        // Only show `slotOffset` in `-1...1` (1 subtle preview strip tucked at the far left/right edge `±760 px`),
        // giving the oversized center dynamic illustration a massive `1520 px` wide open stage!
        func wingCenterX(for rel: Double) -> CGFloat {
            let sign: Double = rel >= 0 ? 1.0 : -1.0
            let a = abs(rel)
            let offsetPx: Double
            if a <= 1.0 {
                let ease = sin(a * .pi * 0.5)
                offsetPx = ease * 760.0
            } else {
                offsetPx = 760.0 + (a - 1.0) * 180.0
            }
            return 960.0 + CGFloat(sign * offsetPx)
        }

        var renderList: [SlotItem] = []
        for slotOffset in -1...1 {
            let rel = Double(slotOffset) - frac
            let dist = abs(rel)
            let t = max(0.0, min(1.0, 1.0 - dist / 0.75))
            let focus = CGFloat(t * t * (3.0 - 2.0 * t))
            let cx = wingCenterX(for: rel)
            if cx < -120 || cx > 2040 {
                continue
            }
            let wrappedIdx = ((baseIdx + slotOffset) % skins.count + skins.count) % skins.count
            renderList.append(SlotItem(skin: skins[wrappedIdx], itemIdx: wrappedIdx, rel: rel, focus: focus, cx: cx))
        }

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

        // 1. Far-Wing Small Preview Strips (`focus < 0.85`): at most 2 per side, tucked near the screen edges
        if focus < 0.85 {
            let sideScale = CGFloat(max(0.72, 1.0 - max(0.0, dist - 1.0) * 0.18))
            let w: CGFloat = 118.0 * sideScale
            let h: CGFloat = 236.0 * sideScale
            let sideRect = CGRect(x: cx - w * 0.5, y: 240.0 - h * 0.5, width: w, height: h)

            ctx.saveGState()
            let sideAlpha = CGFloat(max(0.22, min(0.72, (1.0 - Double(focus)) * (0.68 - max(0.0, dist - 1.0) * 0.22))))
            ctx.setAlpha(sideAlpha)
            let clipPath = CGPath(roundedRect: sideRect, cornerWidth: 7, cornerHeight: 7, transform: nil)
            ctx.addPath(clipPath)
            ctx.clip()
            drawCGImage(ctx, skin.portraitImage, in: sideRect)
            ctx.restoreGState()
        }

        // 2. Oversized Center Full-Stage Dynamic Illustration (`focus > 0.05`)
        // Every single item in `ArknightsSkinAsset.skins` now has a 14-frame 1x-speed Spine animation (`fullStageFrames`),
        // played back with smooth Ping-Pong looping + sub-frame cross-blending so motion is silky and never jumps or fast-forwards!
        if focus > 0.05 {
            ctx.saveGState()
            ctx.setAlpha(min(1.0, focus * 1.15))

            let animFrames = skin.fullStageFrames
            if !animFrames.isEmpty {
                let n = animFrames.count
                let pingPongLen = max(1, 2 * n - 2)
                let exactFrame = reducedMotion ? 0.0 : (time * ArknightsSkinAsset.fullStageFps).truncatingRemainder(dividingBy: Double(pingPongLen))
                let stepA = Int(floor(exactFrame)) % pingPongLen
                let stepB = (stepA + 1) % pingPongLen
                let blend = CGFloat(exactFrame - floor(exactFrame))

                let idxA = stepA < n ? stepA : (pingPongLen - stepA)
                let idxB = stepB < n ? stepB : (pingPongLen - stepB)

                let frameImgA = animFrames[idxA]
                let aspect = CGFloat(frameImgA.width) / CGFloat(max(1, frameImgA.height))
                let zoomMult = CGFloat(Self.centerScaleMultiplier)
                let baseStageH: CGFloat = 340.0 + focus * 185.0
                let targetH: CGFloat = baseStageH * (1.0 + focus * (zoomMult - 1.0))
                let targetW: CGFloat = targetH * aspect

                // Use per-skin `headAnchorRatio` so tall standing figures (like Phantom & Dusk whose heads are near the top of the frame)
                // shift down when zoomed in, ensuring their head & hat are NEVER clipped off the top of the 480px screen!
                let anchorRatio = CGFloat(skin.headAnchorRatio)
                let desiredScreenHeadY: CGFloat = 138.0
                let unzoomedTopY: CGFloat = 240.0 - targetH * 0.5
                let headSafeTopY: CGFloat = desiredScreenHeadY - targetH * anchorRatio
                let finalTopY: CGFloat = max(unzoomedTopY, headSafeTopY)

                let drawRect = CGRect(x: cx - targetW * 0.5, y: finalTopY, width: targetW, height: targetH)
                drawCGImage(ctx, frameImgA, in: drawRect)

                if !reducedMotion && idxA != idxB && blend > 0.02 {
                    ctx.saveGState()
                    ctx.setAlpha(min(1.0, focus * 1.15) * blend)
                    drawCGImage(ctx, animFrames[idxB], in: drawRect)
                    ctx.restoreGState()
                }
            }

            ctx.restoreGState()
        }
    }

    // MARK: - Mode 2: 7-Card Vertical Boutique Strip

    private func drawBoutiqueStripCarousel(_ ctx: CGContext, skins: [ArknightsSkinAsset.SkinItem],
                                           dt: Double, time: Double, reducedMotion: Bool) {
        let cardW: CGFloat = 240.0
        let cardH: CGFloat = 456.0
        let gapX: CGFloat = 16.0
        let pitch = Double(cardW + gapX)
        let totalPx = cycleCursor * pitch

        let firstSlot = Int(floor(totalPx / pitch))
        let subOffset = totalPx - Double(firstSlot) * pitch

        for slot in 0..<9 {
            let itemIdx = ((firstSlot + slot) % skins.count + skins.count) % skins.count
            let drawX = CGFloat(16.0 + Double(slot) * pitch - subOffset)
            if drawX > 1935 || drawX + cardW < -20 {
                continue
            }
            let skin = skins[itemIdx]
            let rect = CGRect(x: drawX, y: 12, width: cardW, height: cardH)
            ctx.saveGState()
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 8, cornerHeight: 8, transform: nil))
            ctx.clip()
            drawCGImage(ctx, skin.portraitImage, in: rect)
            ctx.restoreGState()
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
