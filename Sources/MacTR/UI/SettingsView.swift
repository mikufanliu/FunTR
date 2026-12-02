// SettingsView.swift — Settings window (SwiftUI)
//
// Tabs: General | Display | Device | About

import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var state: AppState
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    // The wallpaper list is read straight off disk rather than from the renderer: it is
    // file-backed, and the render loop rescans on its own tick. Layout arrangement lives
    // in its own drag-and-drop window (LayoutEditorView), not here.
    @State private var wallpapers = WallpaperSource()
    @State private var wallpaperNames: [String] = []
    @State private var enabledModules: Set<String> = ArknightsModuleRenderer.enabledModuleIDs
    @State private var moduleScrollSpeed: Double = ArknightsModuleRenderer.scrollSpeedPtsPerSec
    @State private var medalBoardMode: ArknightsMedalRenderer.BoardMode = ArknightsMedalRenderer.boardMode
    @State private var enabledMedals: Set<String> = ArknightsMedalRenderer.enabledMedalIDs
    @State private var medalScrollSpeed: Double = ArknightsMedalRenderer.scrollSpeedPtsPerSec
    @State private var relicTopicFilter: ArknightsRelicRenderer.TopicFilter = ArknightsRelicRenderer.topicFilter
    @State private var enabledRelics: Set<String> = ArknightsRelicRenderer.enabledRelicIDs
    @State private var relicScrollSpeed: Double = ArknightsRelicRenderer.scrollSpeedPtsPerSec
    @State private var skinLayoutMode: ArknightsSkinRenderer.LayoutMode = ArknightsSkinRenderer.layoutMode
    @State private var skinUIThemeId: String = ArknightsSkinRenderer.uiThemeId
    @State private var enabledSkins: Set<String> = ArknightsSkinRenderer.enabledSkinIDs
    @State private var skinScrollSpeed: Double = ArknightsSkinRenderer.scrollSpeedPtsPerSec
    @State private var skinCenterScale: Double = ArknightsSkinRenderer.centerScaleMultiplier
    @State private var materialLayoutMode: ArknightsMaterialRenderer.LayoutMode = ArknightsMaterialRenderer.layoutMode
    @State private var materialTierFilter: ArknightsMaterialRenderer.TierFilter = ArknightsMaterialRenderer.tierFilter
    @State private var materialScrollSpeed: Double = ArknightsMaterialRenderer.scrollSpeedPtsPerSec
    @State private var musicLayoutMode: ArknightsMusicRenderer.LayoutMode = ArknightsMusicRenderer.layoutMode
    @State private var musicScrollSpeed: Double = ArknightsMusicRenderer.scrollSpeedPtsPerSec
    @State private var enemyLayoutMode: ArknightsEnemyRenderer.LayoutMode = ArknightsEnemyRenderer.layoutMode
    @State private var enemyScrollSpeed: Double = ArknightsEnemyRenderer.scrollSpeedPtsPerSec
    @State private var furnitureLayoutMode: ArknightsFurnitureRenderer.LayoutMode = ArknightsFurnitureRenderer.layoutMode
    @State private var furnitureScrollSpeed: Double = ArknightsFurnitureRenderer.scrollSpeedPtsPerSec

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                generalSettings
            }

            Tab("Display", systemImage: "display") {
                displaySettings
            }

            Tab("Device", systemImage: "cable.connector") {
                deviceSettings
            }

            Tab("About", systemImage: "info.circle") {
                aboutView
            }
        }
        .frame(width: 520, height: 400)
        .onAppear { reloadWallpapers() }
    }

    private func reloadWallpapers() {
        wallpapers.refresh()
        wallpaperNames = (0..<wallpapers.count).map { wallpapers.name(at: $0) }
    }

    // MARK: - General Tab

    private var generalSettings: some View {
        Form {
            Section("Startup") {
                Toggle("Launch at Login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, newValue in
                        setLaunchAtLogin(newValue)
                    }
                Text("Requires .app bundle to work (not available in debug builds)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Refresh") {
                Picker("Interval", selection: $state.refreshInterval) {
                    Text("0.5s (default)").tag(0.5)
                    Text("1.0s").tag(1.0)
                    Text("2.0s").tag(2.0)
                }
                .onChange(of: state.refreshInterval) {
                    state.applySettings()
                }
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    // MARK: - Display Tab

    private var displaySettings: some View {
        Form {
            Section("Display Set") {
                Picker("显示场景", selection: $state.currentSet) {
                    ForEach(DisplaySet.allCases) { set in
                        Text(set.rawValue).tag(set)
                    }
                }
                .onChange(of: state.currentSet) {
                    state.applySettings()
                }
            }

            if state.currentSet == .arknightsModules {
                Section("方舟模组画廊设置 (独立副屏展示)") {
                    HStack {
                        Text("滑动速度")
                        Slider(value: $moduleScrollSpeed, in: 0...120, step: 6)
                            .onChange(of: moduleScrollSpeed) { _, newVal in
                                ArknightsModuleRenderer.scrollSpeedPtsPerSec = newVal
                            }
                        Text(moduleScrollSpeed == 0 ? "静止" : "\(Int(moduleScrollSpeed)) px/s")
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                    HStack {
                        Button("全选 \(ArknightsModuleAsset.modules.count) 个六星模组") {
                            enabledModules = Set(ArknightsModuleAsset.modules.map(\.id))
                            ArknightsModuleRenderer.enabledModuleIDs = enabledModules
                        }
                        Button("只看前 8 个") {
                            enabledModules = Set(ArknightsModuleAsset.modules.prefix(8).map(\.id))
                            ArknightsModuleRenderer.enabledModuleIDs = enabledModules
                        }
                    }
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                            ForEach(ArknightsModuleAsset.modules) { item in
                                Toggle(isOn: Binding(
                                    get: { enabledModules.contains(item.id) },
                                    set: { isOn in
                                        if isOn {
                                            enabledModules.insert(item.id)
                                        } else if enabledModules.count > 1 {
                                            enabledModules.remove(item.id)
                                        }
                                        ArknightsModuleRenderer.enabledModuleIDs = enabledModules
                                    }
                                )) {
                                    Text("\(item.operatorName) · \(item.moduleName)")
                                        .font(.caption)
                                        .lineLimit(1)
                                }
                                .toggleStyle(.checkbox)
                            }
                        }
                    }
                    .frame(height: 150)
                }
            }


            if state.currentSet == .arknightsMedals {
                Section("方舟蚀刻章陈列墙设置 (自定义满屏摆放)") {
                    Picker("展板布局", selection: $medalBoardMode) {
                        ForEach(ArknightsMedalRenderer.BoardMode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .onChange(of: medalBoardMode) { _, newVal in
                        ArknightsMedalRenderer.boardMode = newVal
                    }
                    HStack {
                        Text("立绘放大倍率")
                        Slider(value: $skinCenterScale, in: 1.0...1.85, step: 0.05)
                            .onChange(of: skinCenterScale) { _, newVal in
                                ArknightsSkinRenderer.centerScaleMultiplier = newVal
                            }
                        Text(String(format: "%.2fx", skinCenterScale))
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                    HStack {
                        Text("滚动速度")
                        Slider(value: $medalScrollSpeed, in: 0...120, step: 6)
                            .onChange(of: medalScrollSpeed) { _, newVal in
                                ArknightsMedalRenderer.scrollSpeedPtsPerSec = newVal
                            }
                        Text(medalScrollSpeed == 0 ? "静止" : "\(Int(medalScrollSpeed)) px/s")
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                    HStack {
                        Button("全选 \(ArknightsMedalAsset.medals.count) 枚蚀刻章") {
                            enabledMedals = Set(ArknightsMedalAsset.medals.map(\.id))
                            ArknightsMedalRenderer.enabledMedalIDs = enabledMedals
                        }
                        Button("只看核心大章与镀层章") {
                            enabledMedals = Set(ArknightsMedalAsset.medals.filter { $0.tier == .large || $0.isTrimmed }.map(\.id))
                            ArknightsMedalRenderer.enabledMedalIDs = enabledMedals
                        }
                    }
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                            ForEach(ArknightsMedalAsset.medals) { medal in
                                Toggle(isOn: Binding(
                                    get: { enabledMedals.contains(medal.id) },
                                    set: { isOn in
                                        if isOn {
                                            enabledMedals.insert(medal.id)
                                        } else if enabledMedals.count > 1 {
                                            enabledMedals.remove(medal.id)
                                        }
                                        ArknightsMedalRenderer.enabledMedalIDs = enabledMedals
                                    }
                                )) {
                                    Text(medal.name)
                                        .font(.caption)
                                        .lineLimit(1)
                                }
                                .toggleStyle(.checkbox)
                            }
                        }
                    }
                    .frame(height: 150)
                }
            }


            if state.currentSet == .arknightsRelics {
                Section("方舟肉鸽藏品陈列柜设置 (130件秘宝长卷)") {
                    Picker("肉鸽主题筛选", selection: $relicTopicFilter) {
                        ForEach(ArknightsRelicRenderer.TopicFilter.allCases) { tf in
                            Text(tf.rawValue).tag(tf)
                        }
                    }
                    .onChange(of: relicTopicFilter) { _, newVal in
                        ArknightsRelicRenderer.topicFilter = newVal
                    }
                    HStack {
                        Text("立绘放大倍率")
                        Slider(value: $skinCenterScale, in: 1.0...1.85, step: 0.05)
                            .onChange(of: skinCenterScale) { _, newVal in
                                ArknightsSkinRenderer.centerScaleMultiplier = newVal
                            }
                        Text(String(format: "%.2fx", skinCenterScale))
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                    HStack {
                        Text("滚动速度")
                        Slider(value: $relicScrollSpeed, in: 0...120, step: 6)
                            .onChange(of: relicScrollSpeed) { _, newVal in
                                ArknightsRelicRenderer.scrollSpeedPtsPerSec = newVal
                            }
                        Text(relicScrollSpeed == 0 ? "静止" : "\(Int(relicScrollSpeed)) px/s")
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                    HStack {
                        Button("全选 \(ArknightsRelicAsset.relics.count) 件肉鸽藏品") {
                            enabledRelics = Set(ArknightsRelicAsset.relics.map(\.id))
                            ArknightsRelicRenderer.enabledRelicIDs = enabledRelics
                        }
                        Button("只看 SSR 稀世秘宝") {
                            enabledRelics = Set(ArknightsRelicAsset.relics.filter { $0.rarity == "SUPER_RARE" }.map(\.id))
                            ArknightsRelicRenderer.enabledRelicIDs = enabledRelics
                        }
                    }
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                            ForEach(ArknightsRelicAsset.relics) { relic in
                                Toggle(isOn: Binding(
                                    get: { enabledRelics.contains(relic.id) },
                                    set: { isOn in
                                        if isOn {
                                            enabledRelics.insert(relic.id)
                                        } else if enabledRelics.count > 1 {
                                            enabledRelics.remove(relic.id)
                                        }
                                        ArknightsRelicRenderer.enabledRelicIDs = enabledRelics
                                    }
                                )) {
                                    Text("\(relic.name) (\(relic.topicName.prefix(2)))")
                                        .font(.caption)
                                        .lineLimit(1)
                                }
                                .toggleStyle(.checkbox)
                            }
                        }
                    }
                    .frame(height: 150)
                }
            }


            if state.currentSet == .arknightsSkins {
                Section("方舟动态皮肤陈列馆设置 (12套官方界面主题背景 + 全屏动态立绘)") {
                    Picker("主界面背景主题", selection: $skinUIThemeId) {
                        Text("随皮肤自动轮换 (12套官方背景)").tag("auto")
                        ForEach(ArknightsSkinAsset.uiThemes) { theme in
                            Text(theme.name).tag(theme.id)
                        }
                    }
                    .onChange(of: skinUIThemeId) { _, newVal in
                        ArknightsSkinRenderer.uiThemeId = newVal
                    }
                    Picker("橱窗版式", selection: $skinLayoutMode) {
                        ForEach(ArknightsSkinRenderer.LayoutMode.allCases) { lm in
                            Text(lm.rawValue).tag(lm)
                        }
                    }
                    .onChange(of: skinLayoutMode) { _, newVal in
                        ArknightsSkinRenderer.layoutMode = newVal
                    }
                    HStack {
                        Text("立绘放大倍率")
                        Slider(value: $skinCenterScale, in: 1.0...1.85, step: 0.05)
                            .onChange(of: skinCenterScale) { _, newVal in
                                ArknightsSkinRenderer.centerScaleMultiplier = newVal
                            }
                        Text(String(format: "%.2fx", skinCenterScale))
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                    HStack {
                        Text("滚动速度")
                        Slider(value: $skinScrollSpeed, in: 0...120, step: 6)
                            .onChange(of: skinScrollSpeed) { _, newVal in
                                ArknightsSkinRenderer.scrollSpeedPtsPerSec = newVal
                            }
                        Text(skinScrollSpeed == 0 ? "静止" : "\(Int(skinScrollSpeed)) px/s")
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                    HStack {
                        Button("全选 \(ArknightsSkinAsset.skins.count) 套真动态立绘") {
                            enabledSkins = Set(ArknightsSkinAsset.skins.map(\.id))
                            ArknightsSkinRenderer.enabledSkinIDs = enabledSkins
                        }
                        Button("只看动态时装 (L2D)") {
                            enabledSkins = Set(ArknightsSkinAsset.skins.filter { $0.dynType == "L2D" }.map(\.id))
                            ArknightsSkinRenderer.enabledSkinIDs = enabledSkins
                        }
                        Button("只看限定精二动态") {
                            enabledSkins = Set(ArknightsSkinAsset.skins.filter { $0.dynType == "E2-DYN" }.map(\.id))
                            ArknightsSkinRenderer.enabledSkinIDs = enabledSkins
                        }
                    }
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                            ForEach(ArknightsSkinAsset.skins) { skin in
                                Toggle(isOn: Binding(
                                    get: { enabledSkins.contains(skin.id) },
                                    set: { isOn in
                                        if isOn {
                                            enabledSkins.insert(skin.id)
                                        } else if enabledSkins.count > 1 {
                                            enabledSkins.remove(skin.id)
                                        }
                                        ArknightsSkinRenderer.enabledSkinIDs = enabledSkins
                                    }
                                )) {
                                    Text("[\(skin.dynType)] \(skin.operatorName) · \(skin.skinName)")
                                        .font(.caption)
                                        .lineLimit(1)
                                }
                                .toggleStyle(.checkbox)
                            }
                        }
                    }
                    .frame(height: 150)
                }
            }

            if state.currentSet == .arknightsMaterials {
                Section("方舟高阶材料与加工站合成蓝图设置 (48种蓝/紫/金材料 + 3阶合成链)") {
                    Picker("展示模式", selection: $materialLayoutMode) {
                        ForEach(ArknightsMaterialRenderer.LayoutMode.allCases) { lm in
                            Text(lm.rawValue).tag(lm)
                        }
                    }
                    .onChange(of: materialLayoutMode) { _, newVal in
                        ArknightsMaterialRenderer.layoutMode = newVal
                    }
                    Picker("稀有度筛选", selection: $materialTierFilter) {
                        ForEach(ArknightsMaterialRenderer.TierFilter.allCases) { tf in
                            Text(tf.rawValue).tag(tf)
                        }
                    }
                    .onChange(of: materialTierFilter) { _, newVal in
                        ArknightsMaterialRenderer.tierFilter = newVal
                    }
                    HStack {
                        Text("切换/滚动速度")
                        Slider(value: $materialScrollSpeed, in: 0...120, step: 6)
                            .onChange(of: materialScrollSpeed) { _, newVal in
                                ArknightsMaterialRenderer.scrollSpeedPtsPerSec = newVal
                            }
                        Text(materialScrollSpeed == 0 ? "静止" : "\(Int(materialScrollSpeed)) px/s")
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                }
            }

            if state.currentSet == .arknightsMusic {
                Section("塞壬唱片 MSR 黑胶音响台设置 (48张官方专辑封面 + 纯视觉黑胶唱机)") {
                    Picker("音响台版式", selection: $musicLayoutMode) {
                        ForEach(ArknightsMusicRenderer.LayoutMode.allCases) { lm in
                            Text(lm.rawValue).tag(lm)
                        }
                    }
                    .onChange(of: musicLayoutMode) { _, newVal in
                        ArknightsMusicRenderer.layoutMode = newVal
                    }
                    HStack {
                        Text("滚动速度")
                        Slider(value: $musicScrollSpeed, in: 0...120, step: 6)
                            .onChange(of: musicScrollSpeed) { _, newVal in
                                ArknightsMusicRenderer.scrollSpeedPtsPerSec = newVal
                            }
                        Text(musicScrollSpeed == 0 ? "静止" : "\(Int(musicScrollSpeed)) px/s")
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                }
            }

            if state.currentSet == .arknightsEnemies {
                Section("罗德岛敌方领袖红门档案设置 (48位传奇BOSS六维评级与机制图鉴)") {
                    Picker("档案版式", selection: $enemyLayoutMode) {
                        ForEach(ArknightsEnemyRenderer.LayoutMode.allCases) { lm in
                            Text(lm.rawValue).tag(lm)
                        }
                    }
                    .onChange(of: enemyLayoutMode) { _, newVal in
                        ArknightsEnemyRenderer.layoutMode = newVal
                    }
                    HStack {
                        Text("滚动速度")
                        Slider(value: $enemyScrollSpeed, in: 0...120, step: 6)
                            .onChange(of: enemyScrollSpeed) { _, newVal in
                                ArknightsEnemyRenderer.scrollSpeedPtsPerSec = newVal
                            }
                        Text(enemyScrollSpeed == 0 ? "静止" : "\(Int(enemyScrollSpeed)) px/s")
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                }
            }

            if state.currentSet == .arknightsFurnitures {
                Section("罗德岛基建家具样板间设置 (44套官方全景宿舍主题 + 5000氛围值清单)") {
                    Picker("样板间版式", selection: $furnitureLayoutMode) {
                        ForEach(ArknightsFurnitureRenderer.LayoutMode.allCases) { lm in
                            Text(lm.rawValue).tag(lm)
                        }
                    }
                    .onChange(of: furnitureLayoutMode) { _, newVal in
                        ArknightsFurnitureRenderer.layoutMode = newVal
                    }
                    HStack {
                        Text("切换/滚动速度")
                        Slider(value: $furnitureScrollSpeed, in: 0...120, step: 6)
                            .onChange(of: furnitureScrollSpeed) { _, newVal in
                                ArknightsFurnitureRenderer.scrollSpeedPtsPerSec = newVal
                            }
                        Text(furnitureScrollSpeed == 0 ? "静止" : "\(Int(furnitureScrollSpeed)) px/s")
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                }
            }

            Section("Theme") {
                Picker("主题", selection: $state.themeName) {
                    ForEach(ThemeKind.allCases, id: \.self) { kind in
                        Text(kind.rawValue).tag(kind.rawValue)
                    }
                }
                Picker("副屏色彩校准", selection: $state.lcdColorProfile) {
                    ForEach(LCDColorProfile.allCases) { profile in
                        Text(profile.rawValue).tag(profile)
                    }
                }
                Text("针对利民副屏与 Mac 广色域屏幕的色差提供 5 档硬件色彩校准，切换后立即在副屏生效")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Brightness") {
                HStack {
                    Slider(value: brightnessBinding, in: 1...10, step: 1) {
                        Text("Level")
                    }
                    Text("\(state.brightness)")
                        .monospacedDigit()
                        .frame(width: 24)
                }
                .onChange(of: state.brightness) {
                    state.applySettings()
                }
                Text("1 = original, 10 = maximum")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Rotation") {
                Toggle("Rotate 180°", isOn: $state.rotateDisplay)
                    .onChange(of: state.rotateDisplay) {
                        state.applySettings()
                    }
                Text("Enable if display appears upside down")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Screensaver") {
                Toggle("锁屏时显示屏保", isOn: $state.screensaverEnabled)
                Picker("壁纸", selection: $state.screensaverRoomMode) {
                    Text("自动轮换").tag(0)
                    ForEach(Array(wallpaperNames.enumerated()), id: \.offset) { i, name in
                        Text(name).tag(i + 1)
                    }
                }
                .disabled(!state.screensaverEnabled)
                HStack {
                    Button("打开壁纸目录") {
                        let dir = WallpaperSource.ensureDirectory()
                        NSWorkspace.shared.open(URL(fileURLWithPath: dir))
                    }
                    Button("重新扫描") { reloadWallpapers() }
                }
                Text("屏幕锁定后,LCD 切换为壁纸 + 时钟的待机画面。把自己的图片放进壁纸目录即可加入轮换(jpg / png / heic)。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    // MARK: - Device Tab

    private var deviceSettings: some View {
        Form {
            Section("Connection") {
                LabeledContent("Status") {
                    HStack {
                        Circle()
                            .fill(state.isConnected ? .green : .red)
                            .frame(width: 8, height: 8)
                        Text(state.isConnected ? "Connected" : "Disconnected")
                    }
                }

                if let info = state.deviceInfo {
                    LabeledContent("Resolution", value: "\(info.width) × \(info.height)")
                    LabeledContent("PM / SUB / FBL", value: "\(info.pm) / \(info.sub) / \(info.fbl)")
                    LabeledContent("PID", value: String(format: "0x%04X", info.pid))
                }

                if !state.isConnected {
                    Button("Reconnect") {
                        state.connect()
                    }
                }
            }

            Section("Statistics") {
                LabeledContent("Frames Sent", value: "\(state.frameCount)")
                LabeledContent("Last Frame", value: "\(state.lastFrameSize / 1024) KB")
            }
        }
        .formStyle(.grouped)
        .padding()
    }

    // MARK: - About Tab

    private var aboutView: some View {
        VStack(spacing: 12) {
            Image(systemName: "display")
                .font(.system(size: 48))
                .foregroundStyle(.blue)

            Text("FunTR")
                .font(.title)
                .fontWeight(.semibold)

            Text("macOS driver for Thermalright Trofeo Vision 9.16 LCD")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Divider().frame(width: 200)

            VStack(spacing: 4) {
                Text("Built with Swift 6.3 + libusb")
                Text("Protocol: LY Bulk (thermalright-trcc-linux)")
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            Spacer()
        }
        .padding()
    }

    // MARK: - Helpers

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            log("[Settings] Launch at login: \(error.localizedDescription)")
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private var brightnessBinding: Binding<Double> {
        Binding(
            get: { Double(state.brightness) },
            set: { state.brightness = Int($0) }
        )
    }
}
