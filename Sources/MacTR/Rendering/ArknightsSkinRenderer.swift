// ArknightsSkinRenderer.swift — Official Hypergryph Arknights Dynamic Compile Theater (明日方舟官网「干员动态集录」1920×1080 影院展台)
//
// Streams the official 1920×1080 MP4 / HLS live animations from
// https://ak.hypergryph.com/archive/dynamicCompile via AVPlayer (VideoToolbox hardware decode),
// composited onto the 1920×480 ultra-wide LCD with:
//   - Cinema Wide (全屏影院): aspect-fill across 1920×480 with configurable vertical crop focus + gentle slow Ken-Burns drift
//   - Split Gallery (宽幅画廊): full 16:9 uncut 853×480 official video centered/offset over blurred ambient wings + minimalist PRTS metadata placard
//   - Built-in Offline Fallback: keeps the legacy offline Spine showcase selectable (or automatic when offline)
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class ArknightsSkinRenderer {
    enum SourceMode: String, CaseIterable, Identifiable, Sendable {
        case officialDynamic = "官网动态集录 (101套 1080p 真视频)"
        case offlineLegacy   = "内置离线动图 (19套 Spine 精灵表)"

        var id: String { rawValue }
    }

    enum DisplayStyle: String, CaseIterable, Identifiable, Sendable {
        case cinemaWide    = "全屏宽银幕 (1920×480 沉浸裁切)"
        case splitGallery  = "完整 16:9 画廊 (左右虚化延展 + 干员铭牌)"

        var id: String { rawValue }
    }

    enum ActionPolicy: String, CaseIterable, Identifiable, Sendable {
        case standardOnly = "标准动作循环"
        case cycleActions = "依次轮播全部动作 (标准/动作一/动作二)"

        var id: String { rawValue }
    }

    enum LayoutMode: String, CaseIterable, Identifiable, Sendable {
        case wideSplash    = "中心驻留动态大图展台 (停留欣赏+两侧极简预览)"
        case boutiqueStrip = "时装商店竖幅长卷 (7连立绘)"

        var id: String { rawValue }
    }

    private var cycleCursor: Double = 0.0
    private var lastRenderTime: Double = 0.0
    private var bgCycleCursor: Double = 0.0
    private(set) var completedUnitCount: Int = 0

    // Official dynamic playback state
    private var officialElapsed: Double = 0.0
    private var officialSkinIndex: Int = 0
    private var officialActionIndex: Int = 0
    private var previousFrame: CGImage?
    private var transitionAlpha: Double = 1.0

    // MARK: - Persistent Settings (Official Dynamic Mode)

    static var sourceMode: SourceMode {
        get {
            let raw = UserDefaults.standard.string(forKey: "arknightsSkinSourceMode") ?? SourceMode.officialDynamic.rawValue
            return SourceMode(rawValue: raw) ?? .officialDynamic
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "arknightsSkinSourceMode")
        }
    }

    static var displayStyle: DisplayStyle {
        get {
            let raw = UserDefaults.standard.string(forKey: "arknightsOfficialDisplayStyle") ?? DisplayStyle.splitGallery.rawValue
            return DisplayStyle(rawValue: raw) ?? .splitGallery
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "arknightsOfficialDisplayStyle")
        }
    }

    static var actionPolicy: ActionPolicy {
        get {
            let raw = UserDefaults.standard.string(forKey: "arknightsOfficialActionPolicy") ?? ActionPolicy.standardOnly.rawValue
            return ActionPolicy(rawValue: raw) ?? .standardOnly
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "arknightsOfficialActionPolicy")
        }
    }

    /// Seconds to stay on each official dynamic skin (`-1` = pinned, never auto-switch).
    static var officialSwitchIntervalSec: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsOfficialSwitchSec") == nil {
                return 25.0
            }
            return UserDefaults.standard.double(forKey: "arknightsOfficialSwitchSec")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsOfficialSwitchSec")
        }
    }

    /// Vertical crop focus for Cinema Wide mode: `0.0` = top (head), `0.5` = center, `1.0` = bottom.
    static var cinemaVerticalFocus: Double {
        get {
            if UserDefaults.standard.object(forKey: "arknightsOfficialCinemaFocusY") == nil {
                return 0.28
            }
            return UserDefaults.standard.double(forKey: "arknightsOfficialCinemaFocusY")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsOfficialCinemaFocusY")
        }
    }

    /// Empty set means "all official skins enabled".
    static var enabledOfficialCIDs: Set<String> {
        get {
            guard let arr = UserDefaults.standard.stringArray(forKey: "arknightsEnabledOfficialCIDs"),
                  !arr.isEmpty else {
                return []
            }
            return Set(arr)
        }
        set {
            UserDefaults.standard.set(Array(newValue).sorted(), forKey: "arknightsEnabledOfficialCIDs")
        }
    }

    /// Optional pinned CID (`"auto"` = rotate through enabled pool).
    static var pinnedOfficialCID: String {
        get {
            UserDefaults.standard.string(forKey: "arknightsPinnedOfficialCID") ?? "auto"
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsPinnedOfficialCID")
        }
    }

    static var showMetadataHUD: Bool {
        get {
            if UserDefaults.standard.object(forKey: "arknightsOfficialShowHUD") == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: "arknightsOfficialShowHUD")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "arknightsOfficialShowHUD")
        }
    }

    // MARK: - Persistent Settings (Legacy Offline Mode)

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

    // MARK: - Main Draw Entry

    func draw(_ ctx: CGContext, time: Double, reducedMotion: Bool) {
        let dt: Double
        if lastRenderTime == 0 || time < lastRenderTime {
            dt = 0.0
        } else {
            dt = min(0.25, time - lastRenderTime)
        }
        lastRenderTime = time

        if Self.sourceMode == .officialDynamic {
            let service = ArknightsDynamicSkinService.shared
            service.ensureCatalogLoaded()
            let allOfficial = service.catalog
            if !allOfficial.isEmpty {
                drawOfficialDynamicTheater(ctx, catalog: allOfficial, dt: dt, time: time, reducedMotion: reducedMotion)
                return
            }
            // While initial catalog is still fetching for the first second, show sleek loading slate or fallback
            if service.isLoadingCatalog {
                drawLoadingSlate(ctx, time: time)
                return
            }
        } else {
            ArknightsDynamicSkinService.shared.stopPlayback()
        }

        // Legacy offline Spine sprite-sheet showcase
        drawLegacyOfflineShowcase(ctx, dt: dt, time: time, reducedMotion: reducedMotion)
    }

    // MARK: - Official Dynamic Compile 1080p Theater

    private func drawOfficialDynamicTheater(_ ctx: CGContext, catalog: [ArknightsOfficialSkin],
                                            dt: Double, time: Double, reducedMotion: Bool) {
        let service = ArknightsDynamicSkinService.shared
        let enabledCIDs = Self.enabledOfficialCIDs
        let pool: [ArknightsOfficialSkin]
        if enabledCIDs.isEmpty {
            pool = catalog
        } else {
            let filtered = catalog.filter { enabledCIDs.contains($0.cid) }
            pool = filtered.isEmpty ? catalog : filtered
        }
        guard !pool.isEmpty else { return }

        let pinned = Self.pinnedOfficialCID
        let activeSkin: ArknightsOfficialSkin
        if pinned != "auto", let matched = catalog.first(where: { $0.cid == pinned }) {
            activeSkin = matched
        } else {
            let interval = Self.officialSwitchIntervalSec
            if interval > 1.0 && pool.count > 1 && !reducedMotion {
                officialElapsed += dt
                if officialElapsed >= interval {
                    officialElapsed = 0
                    if let prev = service.latestVideoFrame(for: pool[officialSkinIndex % pool.count], time: time, reducedMotion: true)
                        ?? service.stillImage(for: pool[officialSkinIndex % pool.count]) {
                        previousFrame = prev
                        transitionAlpha = 0.0
                    }
                    officialSkinIndex = (officialSkinIndex + 1) % pool.count
                    officialActionIndex = 0
                    completedUnitCount += 1
                }
            }
            activeSkin = pool[officialSkinIndex % pool.count]
        }

        // Determine action index
        let actionIdx: Int
        if Self.actionPolicy == .cycleActions && activeSkin.actions.count > 1 && !reducedMotion {
            let perActionDur = max(8.0, Self.officialSwitchIntervalSec / Double(activeSkin.actions.count))
            actionIdx = Int(officialElapsed / perActionDur) % activeSkin.actions.count
        } else {
            actionIdx = activeSkin.actions.firstIndex(where: { $0.name.contains("标准") }) ?? 0
        }

        service.preparePlayback(for: activeSkin, actionIndex: actionIdx)

        // Prefetch next skin's still image for seamless transitions
        if pool.count > 1 {
            let nextSkin = pool[(officialSkinIndex + 1) % pool.count]
            service.prefetchStill(for: nextSkin)
        }

        let liveFrame = service.latestVideoFrame(for: activeSkin, time: time, reducedMotion: reducedMotion)
        let fallbackStill = service.stillImage(for: activeSkin)
        let frame = liveFrame ?? fallbackStill
        let isLiveVideo = (liveFrame != nil)

        if transitionAlpha < 1.0 {
            transitionAlpha = min(1.0, transitionAlpha + dt * 1.8)
        }

        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        ctx.setFillColor(CGColor(red: 0.04, green: 0.05, blue: 0.07, alpha: 1.0))
        ctx.fill(fullRect)

        // Draw previous frame underneath during cross-fade
        if transitionAlpha < 0.99, let prev = previousFrame {
            drawOfficialFrame(ctx, image: prev, style: Self.displayStyle, time: time, reducedMotion: reducedMotion, alpha: 1.0)
        }

        if let frame {
            drawOfficialFrame(ctx, image: frame, style: Self.displayStyle, time: time, reducedMotion: reducedMotion, alpha: CGFloat(transitionAlpha))
        } else {
            drawLoadingSlate(ctx, time: time, subtitle: activeSkin.displayTitle)
        }

        if Self.showMetadataHUD {
            let actionName = actionIdx < activeSkin.actions.count ? activeSkin.actions[actionIdx].name : "标准动作"
            drawOfficialPlacard(ctx, skin: activeSkin, actionName: actionName,
                                isLiveVideo: isLiveVideo,
                                poolIndex: (officialSkinIndex % pool.count) + 1,
                                poolCount: pool.count,
                                style: Self.displayStyle)
        }
    }

    private func drawOfficialFrame(_ ctx: CGContext, image: CGImage, style: DisplayStyle,
                                   time: Double, reducedMotion: Bool, alpha: CGFloat) {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        let imgW = CGFloat(image.width)
        let imgH = CGFloat(image.height)
        guard imgW > 1, imgH > 1 else { return }

        ctx.saveGState()
        ctx.setAlpha(alpha)

        switch style {
        case .cinemaWide:
            // Aspect-fill across 1920×480 with configurable vertical crop focus + gentle slow breathing pan
            let scale = 1920.0 / imgW
            let drawW: CGFloat = 1920.0
            let drawH: CGFloat = imgH * scale // 1080 for 1920x1080
            let maxOffset = max(0, drawH - 480.0)
            let drift: Double = reducedMotion ? 0.0 : sin(time * 0.22) * 0.04
            let focusY = max(0.0, min(1.0, Self.cinemaVerticalFocus + drift))
            let topY = -maxOffset * CGFloat(focusY)
            drawCGImage(ctx, image, in: CGRect(x: 0, y: topY, width: drawW, height: drawH))

            // Subtle left/bottom cinematic vignette for HUD legibility
            let cs = CGColorSpaceCreateDeviceRGB()
            if let grad = CGGradient(
                colorsSpace: cs,
                colors: [
                    CGColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 0.72),
                    CGColor(red: 0.02, green: 0.03, blue: 0.05, alpha: 0.0)
                ] as CFArray,
                locations: [0.0, 1.0]
            ) {
                ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 240), end: CGPoint(x: 520, y: 240), options: [])
            }

        case .splitGallery:
            // 1) Ambient atmospheric backdrop: zoomed + darkened aspect-fill so the 1920x480 wings match the skin's color palette
            let bgScale = 1920.0 / imgW
            let bgH = imgH * bgScale
            let bgTop = -(bgH - 480.0) * 0.32
            ctx.saveGState()
            drawCGImage(ctx, image, in: CGRect(x: 0, y: bgTop, width: 1920, height: bgH))
            ctx.setFillColor(CGColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 0.87))
            ctx.fill(fullRect)
            ctx.restoreGState()

            // Subtle PRTS tactical grid lines on the left/right wings
            ctx.saveGState()
            ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.045))
            ctx.setLineWidth(1.0)
            for gx in stride(from: 60.0, to: 1920.0, by: 60.0) {
                ctx.move(to: CGPoint(x: gx, y: 0))
                ctx.addLine(to: CGPoint(x: gx, y: 480))
            }
            for gy in stride(from: 60.0, to: 480.0, by: 60.0) {
                ctx.move(to: CGPoint(x: 0, y: gy))
                ctx.addLine(to: CGPoint(x: 1920, y: gy))
            }
            ctx.strokePath()
            ctx.restoreGState()

            // 2) Uncut full 16:9 official 1080p video stage (854×480), slightly right-of-center so the left wing hosts the PRTS placard cleanly
            let stageH: CGFloat = 480.0
            let stageW: CGFloat = min(1160.0, stageH * (imgW / imgH))
            let stageX: CGFloat = Self.showMetadataHUD ? 630.0 : (1920.0 - stageW) * 0.5
            let stageRect = CGRect(x: stageX, y: 0, width: stageW, height: stageH)

            // Soft feathered wing blend behind the stage edges
            let cs = CGColorSpaceCreateDeviceRGB()
            if let shadowGrad = CGGradient(
                colorsSpace: cs,
                colors: [
                    CGColor(red: 0, green: 0, blue: 0, alpha: 0.0),
                    CGColor(red: 0, green: 0, blue: 0, alpha: 0.65)
                ] as CFArray,
                locations: [0.0, 1.0]
            ) {
                ctx.drawLinearGradient(shadowGrad,
                                       start: CGPoint(x: stageRect.minX - 64, y: 240),
                                       end: CGPoint(x: stageRect.minX, y: 240), options: [])
                ctx.drawLinearGradient(shadowGrad,
                                       start: CGPoint(x: stageRect.maxX + 64, y: 240),
                                       end: CGPoint(x: stageRect.maxX, y: 240), options: [])
            }

            drawCGImage(ctx, image, in: stageRect)

            // Crisp Rhodes Island accent edge lines flanking the 16:9 stage
            ctx.setFillColor(CGColor(red: 0.14, green: 0.78, blue: 0.96, alpha: 0.55))
            ctx.fill(CGRect(x: stageRect.minX - 2, y: 0, width: 2, height: 480))
            ctx.fill(CGRect(x: stageRect.maxX, y: 0, width: 2, height: 480))
        }

        ctx.restoreGState()
    }

    private func drawOfficialPlacard(_ ctx: CGContext, skin: ArknightsOfficialSkin, actionName: String,
                                     isLiveVideo: Bool, poolIndex: Int, poolCount: Int,
                                     style: DisplayStyle) {
        ctx.saveGState()

        let baseX: CGFloat = (style == .splitGallery) ? 68.0 : 48.0
        let maxW: CGFloat = (style == .splitGallery) ? 510.0 : 460.0
        let baseY: CGFloat = (style == .splitGallery) ? 132.0 : 302.0

        // Accent vertical bar
        let accent = skin.isCostume
            ? CGColor(red: 0.96, green: 0.76, blue: 0.28, alpha: 0.95)
            : CGColor(red: 0.18, green: 0.80, blue: 0.98, alpha: 0.95)
        ctx.setFillColor(accent)
        ctx.fill(CGRect(x: baseX, y: baseY, width: 4, height: (style == .splitGallery) ? 172 : 126))

        let tx = Int(baseX + 18)

        // Top tag pill: L2D 时装 / 限定动态 + LIVE VIDEO indicator
        let statusTag = isLiveVideo ? "LIVE 1080P" : "LOADING"
        let topTag = "PRTS // \(skin.badgeLabel) · \(statusTag)"
        Draw.text(ctx, topTag, x: tx, y: Int(baseY + 2),
                  font: .monospacedSystemFont(ofSize: 13.0, weight: .bold),
                  color: accent)

        // Operator + Skin title
        let titleFont = NSFont.systemFont(ofSize: style == .splitGallery ? 38.0 : 32.0, weight: .heavy)
        let primaryTitle = skin.charName.isEmpty ? skin.displayTitle : skin.charName
        let titleShadow = CGColor(red: 0, green: 0, blue: 0, alpha: 0.85)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 6, color: titleShadow)
        Draw.text(ctx, ArknightsMusicRenderer.truncate(primaryTitle, maxWidth: maxW, font: titleFont),
                  x: tx, y: Int(baseY + 26), font: titleFont,
                  color: CGColor(red: 0.97, green: 0.98, blue: 1.0, alpha: 0.98))
        ctx.restoreGState()

        // Subtitle: suitName / codename
        var subParts: [String] = []
        if !skin.suitName.isEmpty { subParts.append(skin.suitName) }
        if !skin.codename.isEmpty { subParts.append(skin.codename.uppercased()) }
        let subLine = subParts.isEmpty ? skin.name : subParts.joined(separator: "  /  ")
        let subFont = NSFont.systemFont(ofSize: 18.0, weight: .semibold)
        Draw.text(ctx, ArknightsMusicRenderer.truncate(subLine, maxWidth: maxW, font: subFont),
                  x: tx, y: Int(baseY + (style == .splitGallery ? 80 : 70)), font: subFont,
                  color: CGColor(red: 0.82, green: 0.86, blue: 0.92, alpha: 0.90))

        // Action + Pool counter footer
        let footText = "动作：\(actionName)   ·   #\(poolIndex)/\(poolCount)"
        Draw.text(ctx, footText,
                  x: tx, y: Int(baseY + (style == .splitGallery ? 120 : 102)),
                  font: .monospacedSystemFont(ofSize: 13.5, weight: .medium),
                  color: CGColor(red: 0.68, green: 0.74, blue: 0.82, alpha: 0.85))

        // In splitGallery, also show a subtle progress hairline for the switch timer on the left wing
        if style == .splitGallery && Self.officialSwitchIntervalSec > 1.0 && Self.pinnedOfficialCID == "auto" {
            let barW: CGFloat = 260.0
            let barY = baseY + 152.0
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.14))
            ctx.fill(CGRect(x: CGFloat(tx), y: barY, width: barW, height: 3))
            let prog = CGFloat(min(1.0, max(0.0, officialElapsed / Self.officialSwitchIntervalSec)))
            ctx.setFillColor(accent)
            ctx.fill(CGRect(x: CGFloat(tx), y: barY, width: barW * prog, height: 3))
        }

        // Right-wing subtle archive stamp in splitGallery
        if style == .splitGallery {
            let rx = 1528
            Draw.text(ctx, "ARKNIGHTS // DYNAMIC COMPILE", x: rx, y: 194,
                      font: .monospacedSystemFont(ofSize: 12.0, weight: .bold),
                      color: CGColor(red: 0.65, green: 0.72, blue: 0.80, alpha: 0.65))
            Draw.text(ctx, "官方干员动态集录", x: rx, y: 218,
                      font: .systemFont(ofSize: 22.0, weight: .bold),
                      color: CGColor(red: 0.90, green: 0.94, blue: 0.98, alpha: 0.82))
            if !skin.displayTime.isEmpty {
                let dateStr = String(skin.displayTime.prefix(10))
                Draw.text(ctx, "ARCHIVE DATE  \(dateStr)", x: rx, y: 256,
                          font: .monospacedSystemFont(ofSize: 12.5, weight: .medium),
                          color: CGColor(red: 0.60, green: 0.68, blue: 0.76, alpha: 0.65))
            }
        }

        ctx.restoreGState()
    }

    private func drawLoadingSlate(_ ctx: CGContext, time: Double, subtitle: String = "正在同步明日方舟官网「干员动态集录」…") {
        let fullRect = CGRect(x: 0, y: 0, width: 1920, height: 480)
        ctx.setFillColor(CGColor(red: 0.05, green: 0.06, blue: 0.08, alpha: 1.0))
        ctx.fill(fullRect)
        let pulse = CGFloat(0.55 + 0.45 * sin(time * 3.0))
        Draw.centeredText(ctx, "PRTS // ARKNIGHTS DYNAMIC COMPILE", cx: 960, y: 196,
                          font: .monospacedSystemFont(ofSize: 18, weight: .bold),
                          color: CGColor(red: 0.18, green: 0.80, blue: 0.98, alpha: pulse))
        Draw.centeredText(ctx, subtitle, cx: 960, y: 232,
                          font: .systemFont(ofSize: 22, weight: .semibold),
                          color: CGColor(red: 0.88, green: 0.91, blue: 0.95, alpha: 0.88))
    }

    // MARK: - Legacy Offline Spine Showcase (19 built-in skins + 12 official UI theme backdrops)

    private func drawLegacyOfflineShowcase(_ ctx: CGContext, dt: Double, time: Double, reducedMotion: Bool) {
        let enabledSet = Self.enabledSkinIDs
        let filtered = ArknightsSkinAsset.skins.filter { enabledSet.contains($0.id) }
        let activeSkins = filtered.isEmpty ? ArknightsSkinAsset.skins : filtered

        let speed = reducedMotion ? 0.0 : Self.scrollSpeedPtsPerSec
        let prevIdx = Int(floor(cycleCursor))
        if activeSkins.count > 1 && speed > 0.1 {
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

        let dwellRatio: Double = 0.78
        let easedFrac: Double
        if rawPhase < dwellRatio {
            easedFrac = 0.0
        } else {
            let t = (rawPhase - dwellRatio) / (1.0 - dwellRatio)
            easedFrac = t * t * (3.0 - 2.0 * t)
        }

        drawOfficialUIThemeBackdrop(ctx, activeIndex: baseIdx, transitionFrac: easedFrac, dt: dt, reducedMotion: reducedMotion)

        if Self.layoutMode == .wideSplash {
            drawDwellCenterSpotlight(ctx, skins: activeSkins, baseIdx: baseIdx, frac: easedFrac, time: time, reducedMotion: reducedMotion)
        } else {
            drawBoutiqueStripCarousel(ctx, skins: activeSkins, dt: dt, time: time, reducedMotion: reducedMotion)
        }
    }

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
            drawCGImage(ctx, themes[0].image, in: fullRect)
        } else if bgInterval > 0.5 {
            if !reducedMotion {
                bgCycleCursor = (bgCycleCursor + dt / bgInterval).truncatingRemainder(dividingBy: Double(themes.count))
            }
            let bgIdxA = Int(floor(bgCycleCursor)) % themes.count
            let bgIdxB = (bgIdxA + 1) % themes.count
            let bgRaw = bgCycleCursor - floor(bgCycleCursor)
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
