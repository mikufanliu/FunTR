// SettingsView.swift — Settings window (SwiftUI)
//
// Tabs: General | Display | Device | About

import AppKit
import KuroCatCore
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
    @State private var skinSourceMode: ArknightsSkinRenderer.SourceMode = ArknightsSkinRenderer.sourceMode
    @State private var skinDisplayStyle: ArknightsSkinRenderer.DisplayStyle = ArknightsSkinRenderer.displayStyle
    @State private var skinActionPolicy: ArknightsSkinRenderer.ActionPolicy = ArknightsSkinRenderer.actionPolicy
    @State private var skinOfficialSwitchSec: Double = ArknightsSkinRenderer.officialSwitchIntervalSec
    @State private var skinCinemaFocusY: Double = ArknightsSkinRenderer.cinemaVerticalFocus
    @State private var skinShowHUD: Bool = ArknightsSkinRenderer.showMetadataHUD
    @State private var skinPinnedOfficialCID: String = ArknightsSkinRenderer.pinnedOfficialCID
    @State private var enabledOfficialCIDs: Set<String> = ArknightsSkinRenderer.enabledOfficialCIDs
    @State private var officialCatalog: [ArknightsOfficialSkin] = ArknightsDynamicSkinService.shared.catalog
    @State private var officialSearchText: String = ""
    @State private var skinLayoutMode: ArknightsSkinRenderer.LayoutMode = ArknightsSkinRenderer.layoutMode
    @State private var skinUIThemeId: String = ArknightsSkinRenderer.uiThemeId
    @State private var skinBgIntervalSec: Double = ArknightsSkinRenderer.backgroundSwitchIntervalSec
    @State private var enabledSkinUIThemes: Set<String> = ArknightsSkinRenderer.enabledUIThemeIDs
    @State private var enabledSkins: Set<String> = ArknightsSkinRenderer.enabledSkinIDs
    @State private var skinScrollSpeed: Double = ArknightsSkinRenderer.scrollSpeedPtsPerSec
    @State private var skinCenterScale: Double = ArknightsSkinRenderer.centerScaleMultiplier
    @State private var materialLayoutMode: ArknightsMaterialRenderer.LayoutMode = ArknightsMaterialRenderer.layoutMode
    @State private var materialTierFilter: ArknightsMaterialRenderer.TierFilter = ArknightsMaterialRenderer.tierFilter
    @State private var materialScrollSpeed: Double = ArknightsMaterialRenderer.scrollSpeedPtsPerSec
    @State private var musicLayoutMode: ArknightsMusicRenderer.LayoutMode = ArknightsMusicRenderer.layoutMode
    @State private var musicScrollSpeed: Double = ArknightsMusicRenderer.scrollSpeedPtsPerSec
    @State private var musicFollowNowPlaying: Bool = ArknightsMusicRenderer.followSystemNowPlaying
    @State private var enabledAlbums: Set<String> = ArknightsMusicRenderer.enabledAlbumIDs
    @State private var enemyLayoutMode: ArknightsEnemyRenderer.LayoutMode = ArknightsEnemyRenderer.layoutMode
    @State private var enemyScrollSpeed: Double = ArknightsEnemyRenderer.scrollSpeedPtsPerSec
    @State private var enabledEnemies: Set<String> = ArknightsEnemyRenderer.enabledEnemyIDs
    @State private var furnitureLayoutMode: ArknightsFurnitureRenderer.LayoutMode = ArknightsFurnitureRenderer.layoutMode
    @State private var furnitureScrollSpeed: Double = ArknightsFurnitureRenderer.scrollSpeedPtsPerSec
    @State private var enabledFurnitures: Set<String> = ArknightsFurnitureRenderer.enabledThemeIDs
    @State private var kuroCatDeskTheme: KuroCatDeskTheme = KuroCatDeskTheme.current
    @State private var kuroCatCoat: String = KuroCatBridge.shared.coatThemeRaw
    @State private var kuroCatEye: String = KuroCatBridge.shared.eyeThemeRaw
    @State private var kuroCatKeyboard: String = KuroCatBridge.shared.keyboardThemeRaw
    @State private var kuroCatMarquee: Bool = KuroCatBridge.shared.showsKeyboardMarquee
    @State private var kuroCatAutoHeadphones: Bool = KuroCatBridge.shared.autoHeadphonesOnMusic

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
        .frame(width: 580, height: 520)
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
            Section("主题分组与显示场景") {
                Picker("主题分组", selection: Binding(
                    get: { state.currentSet.group },
                    set: { newGroup in
                        if state.currentSet.group != newGroup, let first = newGroup.scenes.first {
                            state.currentSet = first
                            state.applySettings()
                        }
                    }
                )) {
                    ForEach(DisplayGroup.allCases) { group in
                        Text("\(group.icon) \(group.rawValue)").tag(group)
                    }
                }
                .pickerStyle(.segmented)

                Picker("当前场景", selection: $state.currentSet) {
                    ForEach(state.currentSet.group.scenes) { set in
                        Text(set.rawValue).tag(set)
                    }
                }
                .onChange(of: state.currentSet) {
                    state.applySettings()
                }
            }

            Section("自动轮播与启动动画") {
                Toggle("开机/启动时播放主题自适应启动动画", isOn: $state.bootIntroEnabled)
                HStack {
                    Button("⚡ 立即预览启动动画") {
                        state.replayBootIntro()
                    }
                    if state.currentSet.group.scenes.count > 1 {
                        Button("⏭️ 切换组内下一场景") {
                            state.advanceToNextSceneInGroup()
                        }
                    }
                }

                if state.currentSet.group.scenes.count > 1 {
                    Picker("组内自动轮播", selection: $state.autoRotateMode) {
                        ForEach(AutoRotateMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }

                    if state.autoRotateMode == .timer {
                        Picker("定时切换间隔", selection: $state.autoRotateIntervalSec) {
                            Text("30 秒").tag(30.0)
                            Text("1 分钟").tag(60.0)
                            Text("3 分钟 (推荐)").tag(180.0)
                            Text("5 分钟").tag(300.0)
                            Text("10 分钟").tag(600.0)
                        }
                    } else if state.autoRotateMode == .smartEvent {
                        if state.currentSet.group == .arcade {
                            Stepper("AI 游戏厅：每喷发 \(state.arcadeEruptionsPerSwitch) 次自动换下一台街机",
                                    value: $state.arcadeEruptionsPerSwitch, in: 1...10)
                            Text("等待当前喷发完全结束、回到充能态后再切机台，不会打断正在播出的特效。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if state.currentSet.group == .arknights {
                            Stepper("方舟展馆：播完 \(state.arknightsUnitsPerSwitch) 个展示单元后自动切换下一馆",
                                    value: $state.arknightsUnitsPerSwitch, in: 1...8)
                            Text("时装/唱机/材料/家具/领袖按单个聚焦播完计数；模组/蚀刻章/藏品墙按滚完一整屏计数。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    // Pool selector for the active group
                    if state.autoRotateMode != .off {
                        let group = state.currentSet.group
                        DisclosureGroup("参与轮播的场景池 (\(group == .arcade ? state.enabledArcadeScenes.count : state.enabledArknightsScenes.count)/\(group.scenes.count))") {
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                                ForEach(group.scenes) { scene in
                                    Toggle(isOn: Binding(
                                        get: {
                                            group == .arcade
                                                ? state.enabledArcadeScenes.contains(scene.commandName)
                                                : state.enabledArknightsScenes.contains(scene.commandName)
                                        },
                                        set: { isOn in
                                            if group == .arcade {
                                                if isOn { state.enabledArcadeScenes.insert(scene.commandName) }
                                                else if state.enabledArcadeScenes.count > 1 { state.enabledArcadeScenes.remove(scene.commandName) }
                                            } else {
                                                if isOn { state.enabledArknightsScenes.insert(scene.commandName) }
                                                else if state.enabledArknightsScenes.count > 1 { state.enabledArknightsScenes.remove(scene.commandName) }
                                            }
                                        }
                                    )) {
                                        Text(scene.rawValue).font(.caption)
                                    }
                                    .toggleStyle(.checkbox)
                                }
                            }
                            .padding(.top, 4)
                        }
                    }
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
                Section("方舟动态皮肤展台设置 (官网动态集录 / 离线精灵表)") {
                    Picker("素材来源", selection: $skinSourceMode) {
                        ForEach(ArknightsSkinRenderer.SourceMode.allCases) { m in
                            Text(m.rawValue).tag(m)
                        }
                    }
                    .onChange(of: skinSourceMode) { _, newVal in
                        ArknightsSkinRenderer.sourceMode = newVal
                        if newVal == .officialDynamic {
                            ArknightsDynamicSkinService.shared.ensureCatalogLoaded()
                        }
                    }

                    if skinSourceMode == .officialDynamic {
                        Picker("画幅模式", selection: $skinDisplayStyle) {
                            ForEach(ArknightsSkinRenderer.DisplayStyle.allCases) { st in
                                Text(st.rawValue).tag(st)
                            }
                        }
                        .onChange(of: skinDisplayStyle) { _, newVal in
                            ArknightsSkinRenderer.displayStyle = newVal
                        }

                        Picker("动作策略", selection: $skinActionPolicy) {
                            ForEach(ArknightsSkinRenderer.ActionPolicy.allCases) { ap in
                                Text(ap.rawValue).tag(ap)
                            }
                        }
                        .onChange(of: skinActionPolicy) { _, newVal in
                            ArknightsSkinRenderer.actionPolicy = newVal
                        }

                        Picker("切皮间隔", selection: $skinOfficialSwitchSec) {
                            Text("每 15 秒轮换").tag(15.0)
                            Text("每 25 秒轮换 (默认)").tag(25.0)
                            Text("每 45 秒轮换").tag(45.0)
                            Text("每 90 秒轮换").tag(90.0)
                            Text("每 3 分钟轮换").tag(180.0)
                            Text("停在当前皮肤不自动切换").tag(-1.0)
                        }
                        .onChange(of: skinOfficialSwitchSec) { _, newVal in
                            ArknightsSkinRenderer.officialSwitchIntervalSec = newVal
                        }

                        if skinDisplayStyle == .cinemaWide {
                            HStack {
                                Text("纵向裁切焦点")
                                Slider(value: $skinCinemaFocusY, in: 0.0...1.0, step: 0.02)
                                    .onChange(of: skinCinemaFocusY) { _, newVal in
                                        ArknightsSkinRenderer.cinemaVerticalFocus = newVal
                                    }
                                Text("\(Int(skinCinemaFocusY * 100))%")
                                    .monospacedDigit()
                                    .frame(width: 48, alignment: .trailing)
                            }
                        }

                        Toggle("显示 PRTS 干员与动作铭牌", isOn: $skinShowHUD)
                            .onChange(of: skinShowHUD) { _, newVal in
                                ArknightsSkinRenderer.showMetadataHUD = newVal
                            }

                        HStack {
                            Text("官网集录：已同步 \(officialCatalog.count) 套")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("刷新官网目录") {
                                ArknightsDynamicSkinService.shared.ensureCatalogLoaded(forceRefresh: true)
                            }
                            .controlSize(.small)
                        }

                        Picker("固定展示", selection: $skinPinnedOfficialCID) {
                            Text("按勾选池自动轮播").tag("auto")
                            ForEach(officialCatalog) { skin in
                                Text("[\(skin.badgeLabel)] \(skin.displayTitle)").tag(skin.cid)
                            }
                        }
                        .onChange(of: skinPinnedOfficialCID) { _, newVal in
                            ArknightsSkinRenderer.pinnedOfficialCID = newVal
                        }

                        HStack {
                            Button("全部 (\(officialCatalog.count))") {
                                enabledOfficialCIDs = []
                                ArknightsSkinRenderer.enabledOfficialCIDs = []
                            }
                            Button("只看动态时装") {
                                enabledOfficialCIDs = Set(officialCatalog.filter(\.isCostume).map(\.cid))
                                ArknightsSkinRenderer.enabledOfficialCIDs = enabledOfficialCIDs
                            }
                            Button("只看限定动态") {
                                enabledOfficialCIDs = Set(officialCatalog.filter { !$0.isCostume }.map(\.cid))
                                ArknightsSkinRenderer.enabledOfficialCIDs = enabledOfficialCIDs
                            }
                        }

                        TextField("搜索干员或皮肤名…", text: $officialSearchText)
                            .textFieldStyle(.roundedBorder)

                        let filteredOfficial = officialSearchText.trimmingCharacters(in: .whitespaces).isEmpty
                            ? officialCatalog
                            : officialCatalog.filter {
                                $0.displayTitle.localizedCaseInsensitiveContains(officialSearchText) ||
                                $0.codename.localizedCaseInsensitiveContains(officialSearchText) ||
                                $0.name.localizedCaseInsensitiveContains(officialSearchText)
                            }

                        ScrollView {
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                                ForEach(filteredOfficial) { skin in
                                    let isAllEnabled = enabledOfficialCIDs.isEmpty
                                    Toggle(isOn: Binding(
                                        get: { isAllEnabled || enabledOfficialCIDs.contains(skin.cid) },
                                        set: { isOn in
                                            var next = isAllEnabled ? Set(officialCatalog.map(\.cid)) : enabledOfficialCIDs
                                            if isOn {
                                                next.insert(skin.cid)
                                            } else if next.count > 1 {
                                                next.remove(skin.cid)
                                            }
                                            enabledOfficialCIDs = next
                                            ArknightsSkinRenderer.enabledOfficialCIDs = next
                                        }
                                    )) {
                                        Text("[\(skin.isCostume ? "L2D" : "限定")] \(skin.displayTitle)")
                                            .font(.caption)
                                            .lineLimit(1)
                                    }
                                    .toggleStyle(.checkbox)
                                }
                            }
                        }
                        .frame(height: 160)
                    } else {
                        Picker("背景显示方式", selection: $skinUIThemeId) {
                            Text("按背景池自动轮换 (\(enabledSkinUIThemes.count)/\(ArknightsSkinAsset.uiThemes.count)套)").tag("auto")
                            ForEach(ArknightsSkinAsset.uiThemes) { theme in
                                Text("固定：\(theme.name)").tag(theme.id)
                            }
                        }
                        .onChange(of: skinUIThemeId) { _, newVal in
                            ArknightsSkinRenderer.uiThemeId = newVal
                        }

                        if skinUIThemeId == "auto" {
                            Picker("背景切换频率", selection: $skinBgIntervalSec) {
                                Text("随皮肤同步切换 (默认)").tag(0.0)
                                Text("每 15 秒切换背景").tag(15.0)
                                Text("每 30 秒切换背景").tag(30.0)
                                Text("每 1 分钟切换背景").tag(60.0)
                                Text("每 3 分钟切换背景").tag(180.0)
                                Text("锁定不切换").tag(-1.0)
                            }
                            .onChange(of: skinBgIntervalSec) { _, newVal in
                                ArknightsSkinRenderer.backgroundSwitchIntervalSec = newVal
                            }

                            DisclosureGroup("背景池选择 (\(enabledSkinUIThemes.count)/\(ArknightsSkinAsset.uiThemes.count))") {
                                HStack {
                                    Button("全选背景") {
                                        enabledSkinUIThemes = Set(ArknightsSkinAsset.uiThemes.map(\.id))
                                        ArknightsSkinRenderer.enabledUIThemeIDs = enabledSkinUIThemes
                                    }
                                    Button("只留前 4 套") {
                                        enabledSkinUIThemes = Set(ArknightsSkinAsset.uiThemes.prefix(4).map(\.id))
                                        ArknightsSkinRenderer.enabledUIThemeIDs = enabledSkinUIThemes
                                    }
                                }
                                .padding(.vertical, 2)
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                                    ForEach(ArknightsSkinAsset.uiThemes) { theme in
                                        Toggle(isOn: Binding(
                                            get: { enabledSkinUIThemes.contains(theme.id) },
                                            set: { isOn in
                                                if isOn {
                                                    enabledSkinUIThemes.insert(theme.id)
                                                } else if enabledSkinUIThemes.count > 1 {
                                                    enabledSkinUIThemes.remove(theme.id)
                                                }
                                                ArknightsSkinRenderer.enabledUIThemeIDs = enabledSkinUIThemes
                                            }
                                        )) {
                                            Text(theme.name)
                                                .font(.caption)
                                                .lineLimit(1)
                                        }
                                        .toggleStyle(.checkbox)
                                    }
                                }
                            }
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
                            Button("全选 \(ArknightsSkinAsset.skins.count) 套") {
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
                .onAppear {
                    ArknightsDynamicSkinService.shared.ensureCatalogLoaded()
                    officialCatalog = ArknightsDynamicSkinService.shared.catalog
                }
                .onReceive(NotificationCenter.default.publisher(for: ArknightsDynamicSkinService.catalogDidUpdateNotification)) { _ in
                    officialCatalog = ArknightsDynamicSkinService.shared.catalog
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

            if state.currentSet == .kuroCat {
                Section("打字小黑猫 (KuroCat) 伴侣设置") {
                    Picker("书桌主题", selection: $kuroCatDeskTheme) {
                        ForEach(KuroCatDeskTheme.allCases) { theme in
                            Text(theme.rawValue).tag(theme)
                        }
                    }
                    .onChange(of: kuroCatDeskTheme) { _, newVal in
                        KuroCatDeskTheme.current = newVal
                    }

                    Picker("猫咪毛色", selection: $kuroCatCoat) {
                        ForEach(KuroCatBridge.coatOptions, id: \.self) { opt in
                            Text(opt).tag(opt)
                        }
                    }
                    .onChange(of: kuroCatCoat) { _, newVal in
                        KuroCatBridge.shared.coatThemeRaw = newVal
                        kuroCatEye = KuroCatBridge.shared.eyeThemeRaw
                    }

                    Picker("瞳孔颜色", selection: $kuroCatEye) {
                        ForEach(KuroCatBridge.eyeOptions, id: \.self) { opt in
                            Text(opt).tag(opt)
                        }
                    }
                    .onChange(of: kuroCatEye) { _, newVal in
                        KuroCatBridge.shared.eyeThemeRaw = newVal
                    }

                    Picker("机械键盘主题", selection: $kuroCatKeyboard) {
                        ForEach(KuroCatBridge.keyboardOptions, id: \.self) { opt in
                            Text(opt).tag(opt)
                        }
                    }
                    .onChange(of: kuroCatKeyboard) { _, newVal in
                        KuroCatBridge.shared.keyboardThemeRaw = newVal
                    }

                    Toggle("开启键盘 RGB 跑马灯", isOn: $kuroCatMarquee)
                        .onChange(of: kuroCatMarquee) { _, newVal in
                            KuroCatBridge.shared.showsKeyboardMarquee = newVal
                        }

                    Toggle("播放音乐时小猫自动戴耳机摇摆", isOn: $kuroCatAutoHeadphones)
                        .onChange(of: kuroCatAutoHeadphones) { _, newVal in
                            KuroCatBridge.shared.autoHeadphonesOnMusic = newVal
                        }

                    Button("请求全局键盘「输入监控」权限…") {
                        KuroCatBridge.shared.requestPermissionPrompt()
                    }
                }
            }

            if state.currentSet == .arknightsMusic {
                Section("塞壬唱片 MSR 黑胶音响台设置 (支持实时同步 QQ 音乐 / 系统正在播放)") {
                    Toggle("优先显示系统正在播放（QQ 音乐 / Apple Music 等）", isOn: $musicFollowNowPlaying)
                        .onChange(of: musicFollowNowPlaying) { _, newVal in
                            ArknightsMusicRenderer.followSystemNowPlaying = newVal
                        }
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
                    DisclosureGroup("唱片池选择 (\(enabledAlbums.count)/\(ArknightsMusicAsset.albums.count))") {
                        HStack {
                            Button("全选专辑") {
                                enabledAlbums = Set(ArknightsMusicAsset.albums.map(\.id))
                                ArknightsMusicRenderer.enabledAlbumIDs = enabledAlbums
                            }
                            Button("只留前 12 张") {
                                enabledAlbums = Set(ArknightsMusicAsset.albums.prefix(12).map(\.id))
                                ArknightsMusicRenderer.enabledAlbumIDs = enabledAlbums
                            }
                        }
                        .padding(.vertical, 2)
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                                ForEach(ArknightsMusicAsset.albums) { album in
                                    Toggle(isOn: Binding(
                                        get: { enabledAlbums.contains(album.id) },
                                        set: { isOn in
                                            if isOn { enabledAlbums.insert(album.id) }
                                            else if enabledAlbums.count > 1 { enabledAlbums.remove(album.id) }
                                            ArknightsMusicRenderer.enabledAlbumIDs = enabledAlbums
                                        }
                                    )) {
                                        Text(album.title).font(.caption).lineLimit(1)
                                    }
                                    .toggleStyle(.checkbox)
                                }
                            }
                        }
                        .frame(height: 140)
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
                    DisclosureGroup("红门领袖池 (\(enabledEnemies.count)/\(ArknightsEnemyAsset.bosses.count))") {
                        HStack {
                            Button("全选领袖") {
                                enabledEnemies = Set(ArknightsEnemyAsset.bosses.map(\.id))
                                ArknightsEnemyRenderer.enabledEnemyIDs = enabledEnemies
                            }
                            Button("只留前 12 位") {
                                enabledEnemies = Set(ArknightsEnemyAsset.bosses.prefix(12).map(\.id))
                                ArknightsEnemyRenderer.enabledEnemyIDs = enabledEnemies
                            }
                        }
                        .padding(.vertical, 2)
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                                ForEach(ArknightsEnemyAsset.bosses) { boss in
                                    Toggle(isOn: Binding(
                                        get: { enabledEnemies.contains(boss.id) },
                                        set: { isOn in
                                            if isOn { enabledEnemies.insert(boss.id) }
                                            else if enabledEnemies.count > 1 { enabledEnemies.remove(boss.id) }
                                            ArknightsEnemyRenderer.enabledEnemyIDs = enabledEnemies
                                        }
                                    )) {
                                        Text("[\(boss.indexCode)] \(boss.name)").font(.caption).lineLimit(1)
                                    }
                                    .toggleStyle(.checkbox)
                                }
                            }
                        }
                        .frame(height: 140)
                    }
                }
            }

            if state.currentSet == .arknightsFurnitures {
                Section("罗德岛基建家具样板间设置 (44套官方全景宿舍主题 + 263件高清单品)") {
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
                    DisclosureGroup("宿舍主题池 (\(enabledFurnitures.count)/\(ArknightsFurnitureAsset.themes.count))") {
                        HStack {
                            Button("全选主题") {
                                enabledFurnitures = Set(ArknightsFurnitureAsset.themes.map(\.id))
                                ArknightsFurnitureRenderer.enabledThemeIDs = enabledFurnitures
                            }
                            Button("只留前 12 套") {
                                enabledFurnitures = Set(ArknightsFurnitureAsset.themes.prefix(12).map(\.id))
                                ArknightsFurnitureRenderer.enabledThemeIDs = enabledFurnitures
                            }
                        }
                        .padding(.vertical, 2)
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 6) {
                                ForEach(ArknightsFurnitureAsset.themes) { theme in
                                    Toggle(isOn: Binding(
                                        get: { enabledFurnitures.contains(theme.id) },
                                        set: { isOn in
                                            if isOn { enabledFurnitures.insert(theme.id) }
                                            else if enabledFurnitures.count > 1 { enabledFurnitures.remove(theme.id) }
                                            ArknightsFurnitureRenderer.enabledThemeIDs = enabledFurnitures
                                        }
                                    )) {
                                        Text(theme.name).font(.caption).lineLimit(1)
                                    }
                                    .toggleStyle(.checkbox)
                                }
                            }
                        }
                        .frame(height: 140)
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
