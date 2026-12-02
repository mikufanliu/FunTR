// AppState.swift — App-wide state management
//
// USB I/O runs entirely on a background queue. Only UI state updates
// dispatch to @MainActor. This prevents USB timeouts from blocking
// the main thread (which causes macOS rainbow spinner + keyboard freeze).

import AppKit
import Foundation
import Observation

// MARK: - Display Set

extension Notification.Name {
    static let deviceStateChanged = Notification.Name("deviceStateChanged")
}

enum DisplayGroup: String, CaseIterable, Identifiable, Sendable {
    case system = "系统监控"
    case arcade = "AI 游戏厅"
    case arknights = "明日方舟展馆"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .system: "🖥️"
        case .arcade: "🕹️"
        case .arknights: "◆"
        }
    }

    var bootStyle: BootIntroRenderer.Style {
        switch self {
        case .arcade: .cyberArcade
        case .system, .arknights: .prtsRhodes
        }
    }

    var scenes: [DisplaySet] {
        DisplaySet.allCases.filter { $0.group == self }
    }
}

enum AutoRotateMode: String, CaseIterable, Identifiable, Sendable {
    case off = "关闭自动轮播"
    case timer = "按固定时间间隔切换"
    case smartEvent = "智能节奏（AI 按喷发次数 / 方舟按播完切换）"

    var id: String { rawValue }
}

enum DisplaySet: String, CaseIterable, Identifiable, Sendable {
    case systemMonitor = "System Monitor"
    case wastelandReels = "废土滚筒"
    case comicSlots = "美漫老虎机"
    case arcadeRoulette = "街机水果机"
    case fighterArena = "AI格斗擂台"
    case cyberBartender = "赛博调酒馆"
    case coinPusher = "黄金推币机"
    case oceanFishing = "深海捕鱼机"
    case clawCrane = "街机抓娃娃机"
    case rhythmTaiko = "音游太鼓机"
    case gachaCapsule = "赛博扭蛋机"
    case arknightsModules = "方舟模组画廊"
    case arknightsMedals = "方舟蚀刻章墙"
    case arknightsRelics = "方舟肉鸽藏品柜"
    case arknightsSkins = "方舟时装橱窗"
    case arknightsMaterials = "方舟材料蓝图"
    case arknightsMusic = "塞壬黑胶唱机"
    case arknightsEnemies = "方舟红门领袖"
    case arknightsFurnitures = "方舟基建家具"

    var id: String { rawValue }
    var isAgent: Bool { self != .systemMonitor }

    var group: DisplayGroup {
        switch self {
        case .systemMonitor:
            return .system
        case .wastelandReels, .comicSlots, .arcadeRoulette, .fighterArena,
             .cyberBartender, .coinPusher, .oceanFishing, .clawCrane,
             .rhythmTaiko, .gachaCapsule:
            return .arcade
        case .arknightsModules, .arknightsMedals, .arknightsRelics, .arknightsSkins,
             .arknightsMaterials, .arknightsMusic, .arknightsEnemies, .arknightsFurnitures:
            return .arknights
        }
    }
    var commandName: String {
        switch self {
        case .systemMonitor: "system"
        case .wastelandReels: "reels"
        case .comicSlots: "slots"
        case .arcadeRoulette: "roulette"
        case .fighterArena: "fighter"
        case .cyberBartender: "bartender"
        case .coinPusher: "pusher"
        case .oceanFishing: "fishing"
        case .clawCrane: "claw"
        case .rhythmTaiko: "rhythm"
        case .gachaCapsule: "gacha"
        case .arknightsModules: "modules"
        case .arknightsMedals: "medals"
        case .arknightsRelics: "relics"
        case .arknightsSkins: "skins"
        case .arknightsMaterials: "materials"
        case .arknightsMusic: "music"
        case .arknightsEnemies: "enemies"
        case .arknightsFurnitures: "furnitures"
        }
    }

    static func commandSelection(_ arguments: [String]) -> Self? {
        if let i = arguments.firstIndex(of: "--agent-view") {
            guard i+1 < arguments.count else { return nil }
            return allCases.first { $0.commandName == arguments[i+1] }
        }
        if arguments.contains("--agent-stage") { return .wastelandReels }
        if arguments.contains("--agent-demo") { return .wastelandReels }
        return nil
    }

    static func restored(_ value: String?) -> Self {
        if let value, ["Agent Engine · 机械工作台", "旧压力核心", "机械大转盘"].contains(value) {
            return .wastelandReels
        }
        return value.flatMap(Self.init(rawValue:)) ?? .systemMonitor
    }

    static func initial(arguments: [String] = CommandLine.arguments,
                        stored: String? = UserDefaults.standard.string(forKey: "displaySet")) -> Self {
        commandSelection(arguments) ?? restored(stored)
    }
}

enum LCDColorProfile: String, CaseIterable, Identifiable, Sendable {
    case macMatch = "拟真校准 (对齐Mac)"
    case rawSRGB  = "原色直出 (无滤镜)"
    case warmRich = "暖色浓郁 (压冷光)"
    case coolClear = "清透冷调 (去发黄)"
    case deepBlack = "深邃暗场 (压泛白)"

    var id: String { rawValue }
}

// MARK: - AppState

@Observable
@MainActor
final class AppState {

    // Connection (UI-facing)
    var isConnected = false
    var deviceInfo: DeviceInfo?
    var statusMessage = "Disconnected"

    // Display
    var currentSet: DisplaySet = .initial() {
        didSet { UserDefaults.standard.set(currentSet.rawValue, forKey: "displaySet") }
    }
    var brightness: Int = 5
    var refreshInterval: Double = 0.5
    var rotateDisplay: Bool = false
    var lcdColorProfile: LCDColorProfile = {
        let raw = UserDefaults.standard.string(forKey: "lcdColorProfile") ?? LCDColorProfile.macMatch.rawValue
        return LCDColorProfile(rawValue: raw) ?? .macMatch
    }() {
        didSet {
            UserDefaults.standard.set(lcdColorProfile.rawValue, forKey: "lcdColorProfile")
            JPEGEncoder.colorProfile = lcdColorProfile
        }
    }

    // Boot intro & scene auto-rotation settings (all persisted to UserDefaults)
    var bootIntroEnabled: Bool = UserDefaults.standard.object(forKey: "bootIntroEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(bootIntroEnabled, forKey: "bootIntroEnabled") }
    }
    var autoRotateMode: AutoRotateMode = {
        let raw = UserDefaults.standard.string(forKey: "autoRotateMode") ?? AutoRotateMode.off.rawValue
        return AutoRotateMode(rawValue: raw) ?? .off
    }() {
        didSet {
            UserDefaults.standard.set(autoRotateMode.rawValue, forKey: "autoRotateMode")
            applyRotationSettings()
        }
    }
    var autoRotateIntervalSec: Double = {
        let val = UserDefaults.standard.double(forKey: "autoRotateIntervalSec")
        return val > 0 ? val : 180.0
    }() {
        didSet {
            UserDefaults.standard.set(autoRotateIntervalSec, forKey: "autoRotateIntervalSec")
            applyRotationSettings()
        }
    }
    var arcadeEruptionsPerSwitch: Int = {
        let val = UserDefaults.standard.integer(forKey: "arcadeEruptionsPerSwitch")
        return val > 0 ? val : 2
    }() {
        didSet {
            UserDefaults.standard.set(arcadeEruptionsPerSwitch, forKey: "arcadeEruptionsPerSwitch")
            applyRotationSettings()
        }
    }
    var arknightsUnitsPerSwitch: Int = {
        let val = UserDefaults.standard.integer(forKey: "arknightsUnitsPerSwitch")
        return val > 0 ? val : 1
    }() {
        didSet {
            UserDefaults.standard.set(arknightsUnitsPerSwitch, forKey: "arknightsUnitsPerSwitch")
            applyRotationSettings()
        }
    }
    var enabledArcadeScenes: Set<String> = {
        if let arr = UserDefaults.standard.stringArray(forKey: "enabledArcadeScenes"), !arr.isEmpty {
            return Set(arr)
        }
        return Set(DisplayGroup.arcade.scenes.map(\.commandName))
    }() {
        didSet {
            UserDefaults.standard.set(Array(enabledArcadeScenes).sorted(), forKey: "enabledArcadeScenes")
            applyRotationSettings()
        }
    }
    var enabledArknightsScenes: Set<String> = {
        if let arr = UserDefaults.standard.stringArray(forKey: "enabledArknightsScenes"), !arr.isEmpty {
            return Set(arr)
        }
        return Set(DisplayGroup.arknights.scenes.map(\.commandName))
    }() {
        didSet {
            UserDefaults.standard.set(Array(enabledArknightsScenes).sorted(), forKey: "enabledArknightsScenes")
            applyRotationSettings()
        }
    }

    // Show the ambient room screensaver while the screen is locked (persisted).
    var screensaverEnabled: Bool = UserDefaults.standard.object(forKey: "screensaverEnabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(screensaverEnabled, forKey: "screensaverEnabled") }
    }
    // Screensaver room: 0 = auto-rotate, else 1-based room index (persisted).
    var screensaverRoomMode: Int = UserDefaults.standard.integer(forKey: "screensaverRoomMode") {
        didSet {
            UserDefaults.standard.set(screensaverRoomMode, forKey: "screensaverRoomMode")
            engine?.setSaverRoomMode(screensaverRoomMode)
        }
    }

    // Visual theme (persisted). Applied globally via Theme.current, which the
    // renderer's drawing primitives read — switching reskins the whole dashboard.
    var themeName: String = UserDefaults.standard.string(forKey: "themeName") ?? ThemeKind.classic.rawValue {
        didSet {
            UserDefaults.standard.set(themeName, forKey: "themeName")
            applyTheme()
        }
    }

    /// Map the persisted name to a ThemeKind and set it globally.
    func applyTheme() {
        let kind = ThemeKind.allCases.first { $0.rawValue == themeName } ?? .classic
        Theme.set(kind)
    }

    // Metrics (for menu bar display)
    var frameCount = 0
    var lastFrameSize = 0

    // MARK: - Internal

    private var engine: DisplayEngine?

    // MARK: - Lifecycle

    func start() {
        UserDefaults.standard.set(currentSet.rawValue, forKey: "displaySet")
        JPEGEncoder.colorProfile = lcdColorProfile
        applyTheme()
        let eng = DisplayEngine { [weak self] status in
            Task { @MainActor in
                guard let self else { return }
                let prev = self.isConnected
                self.isConnected = status.connected
                self.deviceInfo = status.deviceInfo ?? self.deviceInfo
                self.statusMessage = status.message
                self.frameCount = status.frameCount
                self.lastFrameSize = status.lastFrameSize

                // Log state changes + post notification for UI refresh
                if status.connected != prev {
                    log("[*] LCD \(status.connected ? "connected" : "disconnected")")
                    NotificationCenter.default.post(name: .deviceStateChanged, object: nil)
                }
            }
        }
        engine = eng
        eng.onAutoRotatedScene = { [weak self] newSet in
            Task { @MainActor in
                guard let self, self.currentSet != newSet else { return }
                self.currentSet = newSet
                NotificationCenter.default.post(name: .deviceStateChanged, object: nil)
            }
        }
        eng.updateRotationConfig(
            mode: autoRotateMode,
            intervalSec: autoRotateIntervalSec,
            arcadeEruptions: arcadeEruptionsPerSwitch,
            arknightsUnits: arknightsUnitsPerSwitch,
            arcadePool: enabledArcadeScenes,
            arknightsPool: enabledArknightsScenes
        )
        eng.start(set: currentSet, brightness: brightness, interval: refreshInterval, rotate: rotateDisplay, playBootIntro: bootIntroEnabled)
        eng.setSaverRoomMode(screensaverRoomMode)
    }

    func applyRotationSettings() {
        engine?.updateRotationConfig(
            mode: autoRotateMode,
            intervalSec: autoRotateIntervalSec,
            arcadeEruptions: arcadeEruptionsPerSwitch,
            arknightsUnits: arknightsUnitsPerSwitch,
            arcadePool: enabledArcadeScenes,
            arknightsPool: enabledArknightsScenes
        )
    }

    func replayBootIntro() {
        engine?.triggerBootIntro(for: currentSet)
    }

    func advanceToNextSceneInGroup() {
        let group = currentSet.group
        let pool = group == .arcade ? enabledArcadeScenes : enabledArknightsScenes
        let candidates = group.scenes.filter { pool.isEmpty || pool.contains($0.commandName) }
        let list = candidates.isEmpty ? group.scenes : candidates
        guard list.count > 1 else { return }
        if let idx = list.firstIndex(of: currentSet) {
            currentSet = list[(idx + 1) % list.count]
        } else {
            currentSet = list[0]
        }
        applySettings()
    }

    func stop() {
        engine?.stop()
        engine = nil
        isConnected = false
        statusMessage = "Stopped"
    }

    func connect() {
        engine?.reconnect()
    }

    func disconnect() {
        engine?.stop()
        isConnected = false
        statusMessage = "Disconnected"
        frameCount = 0
    }

    /// Called when user changes display set, brightness, or interval
    func applySettings() {
        engine?.updateSettings(set: currentSet, brightness: brightness, interval: refreshInterval, rotate: rotateDisplay)
    }

    /// Latest rendered frame for the on-Mac preview window
    func currentFrame() -> CGImage? {
        engine?.currentFrame()
    }

    /// Screen lock/unlock → toggle the ambient screensaver on the LCD.
    func setScreensaver(_ on: Bool) {
        engine?.setScreensaver(on)
    }
}

// MARK: - Engine Status

struct EngineStatus: Sendable {
    let connected: Bool
    let deviceInfo: DeviceInfo?
    let message: String
    let frameCount: Int
    let lastFrameSize: Int
}

// MARK: - Display Engine (runs entirely off main thread)

final class DisplayEngine: @unchecked Sendable {

    private let statusCallback: @Sendable (EngineStatus) -> Void
    private let usbQueue = DispatchQueue(label: "com.thermalvision.usb")
    private var device: USBDevice?
    private var hotplug: USBHotplug?
    private let settingsLock = NSLock()
    private var _running = false
    private var running: Bool {
        get { settingsLock.lock(); defer { settingsLock.unlock() }; return _running }
        set { settingsLock.lock(); _running = newValue; settingsLock.unlock() }
    }
    private var frameCount = 0
    private var lastFrameSize = 0

    // Settings (atomically accessed)
    private var currentSet: DisplaySet = .systemMonitor
    private var brightness: Int = 5
    private var interval: Double = 0.5
    private var rotateDisplay: Bool = false

    // Auto-rotation state (protected by settingsLock)
    private var rotateMode: AutoRotateMode = .off
    private var rotateIntervalSec: Double = 180.0
    private var rotateArcadeEruptions: Int = 2
    private var rotateArknightsUnits: Int = 1
    private var rotateArcadePool: Set<String> = []
    private var rotateArknightsPool: Set<String> = []
    private var lastSceneSwitchTime: TimeInterval = Date.timeIntervalSinceReferenceDate
    private var baseEruptionCount: Int = 0
    private var baseArknightsUnitCount: Int = 0

    var onAutoRotatedScene: (@Sendable (DisplaySet) -> Void)?

    // Renderers
    private let monitorRenderer = MonitorRenderer()

    init(statusCallback: @escaping @Sendable (EngineStatus) -> Void) {
        self.statusCallback = statusCallback
    }

    func updateRotationConfig(
        mode: AutoRotateMode,
        intervalSec: Double,
        arcadeEruptions: Int,
        arknightsUnits: Int,
        arcadePool: Set<String>,
        arknightsPool: Set<String>
    ) {
        settingsLock.lock()
        self.rotateMode = mode
        self.rotateIntervalSec = max(10.0, intervalSec)
        self.rotateArcadeEruptions = max(1, arcadeEruptions)
        self.rotateArknightsUnits = max(1, arknightsUnits)
        self.rotateArcadePool = arcadePool
        self.rotateArknightsPool = arknightsPool
        self.lastSceneSwitchTime = Date.timeIntervalSinceReferenceDate
        let activeSet = self.currentSet
        settingsLock.unlock()
        resetSmartBaselines(for: activeSet)
    }

    func triggerBootIntro(for set: DisplaySet) {
        monitorRenderer.triggerBootIntro(for: set)
    }

    private func resetSmartBaselines(for set: DisplaySet) {
        let eruptions = monitorRenderer.stageSnapshot().state.eruptions
        let units = monitorRenderer.arknightsCompletedUnits(for: set)
        settingsLock.lock()
        baseEruptionCount = eruptions
        baseArknightsUnitCount = units
        lastSceneSwitchTime = Date.timeIntervalSinceReferenceDate
        settingsLock.unlock()
    }

    func start(set: DisplaySet, brightness: Int, interval: Double, rotate: Bool, playBootIntro: Bool = true) {
        settingsLock.lock()
        self.currentSet = set
        self.brightness = brightness
        self.interval = interval
        self.rotateDisplay = rotate
        self.lastSceneSwitchTime = Date.timeIntervalSinceReferenceDate
        settingsLock.unlock()
        monitorRenderer.setDisplaySet(set)
        if playBootIntro {
            monitorRenderer.triggerBootIntro(for: set)
        }
        resetSmartBaselines(for: set)

        usbQueue.async { [weak self] in
            guard let self else { return }
            // Prime and collect on the metrics queue while USB connects.
            self.monitorRenderer.startMetrics()
            self.setupHotplug()
            self.connectAndRun()
        }
    }

    func stop() {
        running = false
        monitorRenderer.stopMetrics()
        usbQueue.async { [weak self] in
            self?.hotplug?.stop()
            self?.hotplug = nil
            self?.device?.close()
            self?.device = nil
        }
    }

    func reconnect() {
        usbQueue.async { [weak self] in
            self?.connectAndRun()
        }
    }

    /// Latest rendered frame for the on-Mac preview window (used while the LCD
    /// is disconnected). Thread-safe: render() serializes internally.
    func currentFrame() -> CGImage? {
        monitorRenderer.render()
    }

    func setScreensaver(_ on: Bool) {
        monitorRenderer.setScreensaver(on)
    }

    func setSaverRoomMode(_ m: Int) {
        monitorRenderer.setSaverRoomMode(m)
    }

    func updateSettings(set: DisplaySet, brightness: Int, interval: Double, rotate: Bool) {
        log("[Engine] Settings updated: set=\(set.rawValue), brightness=\(brightness), interval=\(interval), rotate=\(rotate)")
        settingsLock.lock()
        let prevSet = self.currentSet
        self.currentSet = set
        self.brightness = brightness
        self.interval = interval
        self.rotateDisplay = rotate
        settingsLock.unlock()
        monitorRenderer.setDisplaySet(set)
        if prevSet != set {
            monitorRenderer.triggerSceneTransition(for: set)
            resetSmartBaselines(for: set)
        }
    }

    private func evaluateAutoRotationIfNeeded() {
        settingsLock.lock()
        let mode = rotateMode
        let set = currentSet
        let intervalSec = rotateIntervalSec
        let targetEruptions = rotateArcadeEruptions
        let targetUnits = rotateArknightsUnits
        let arcadePool = rotateArcadePool
        let arknightsPool = rotateArknightsPool
        let lastSwitch = lastSceneSwitchTime
        let baseErupt = baseEruptionCount
        let baseUnits = baseArknightsUnitCount
        settingsLock.unlock()

        guard mode != .off else { return }
        let group = set.group
        guard group == .arcade || group == .arknights else { return }

        let pool = group == .arcade ? arcadePool : arknightsPool
        let candidates = group.scenes.filter { pool.isEmpty || pool.contains($0.commandName) }
        let list = candidates.isEmpty ? group.scenes : candidates
        guard list.count > 1 else { return }

        let now = Date.timeIntervalSinceReferenceDate
        var shouldAdvance = false

        switch mode {
        case .off:
            return
        case .timer:
            if now - lastSwitch >= intervalSec {
                shouldAdvance = true
            }
        case .smartEvent:
            if group == .arcade {
                let stage = monitorRenderer.stageSnapshot().state
                // Switch only after N eruptions have happened AND we are back to calm charging (not mid-eruption)
                if (stage.eruptions - baseErupt) >= targetEruptions && stage.phase == .charging && (now - lastSwitch) >= 4.0 {
                    shouldAdvance = true
                }
            } else if group == .arknights {
                let units = monitorRenderer.arknightsCompletedUnits(for: set)
                if (units - baseUnits) >= targetUnits && (now - lastSwitch) >= 4.0 {
                    shouldAdvance = true
                }
            }
        }

        if shouldAdvance {
            let nextSet: DisplaySet
            if let idx = list.firstIndex(of: set) {
                nextSet = list[(idx + 1) % list.count]
            } else {
                nextSet = list[0]
            }
            settingsLock.lock()
            self.currentSet = nextSet
            self.lastSceneSwitchTime = now
            settingsLock.unlock()
            monitorRenderer.setDisplaySet(nextSet)
            monitorRenderer.triggerSceneTransition(for: nextSet)
            resetSmartBaselines(for: nextSet)
            log("[AutoRotate] \(group.rawValue): \(set.commandName) -> \(nextSet.commandName) (mode=\(mode.rawValue))")
            onAutoRotatedScene?(nextSet)
        }
    }

    // MARK: - Private (all on usbQueue)

    private func connectAndRun() {
        guard !running else { return }

        // Ensure metrics collection is running (may have been stopped on disconnect/sleep)
        monitorRenderer.startMetrics()

        // Close existing connection
        device?.close()
        device = nil
        frameCount = 0

        postStatus(connected: false, message: "Connecting...")

        let dev = USBDevice()
        do {
            try dev.open()
        } catch USBError.deviceNotFound {
            postStatus(connected: false, message: "Device not found")
            return
        } catch USBError.deviceBusy {
            postStatus(connected: false, message: "Device busy (Chrome?)")
            return
        } catch {
            postStatus(connected: false, message: "Error: \(error)")
            return
        }

        do {
            let info = try LYProtocol.handshake(device: dev)
            device = dev
            postStatus(connected: true, deviceInfo: info,
                       message: "Connected (\(info.width)x\(info.height))")
            runFrameLoop(device: dev, info: info)
        } catch {
            dev.close()
            postStatus(connected: false, message: "Handshake failed — retrying...")
            usbQueue.asyncAfter(deadline: .now() + 4.0) { [weak self] in
                guard let self, !self.running else { return }
                self.connectAndRun()
            }
        }
    }

    private func runFrameLoop(device: USBDevice, info: DeviceInfo) {
        running = true
        // Metrics already collecting in background via startMetrics()

        var nextDeadline = DispatchTime.now()
        var sampleStart = DispatchTime.now()
        var sampleFrames = 0
        var lastSentSet: DisplaySet?

        while running {
            evaluateAutoRotationIfNeeded()
            settingsLock.lock()
            let currentSet = self.currentSet
            let brightness = self.brightness
            let interval = self.interval
            let rotateDisplay = self.rotateDisplay
            settingsLock.unlock()
            // Adaptive frame rate. The dashboard now always has a moving sprite (the
            // operator chibi breathing/walking), so it's never truly static:
            //   · 15fps while something is actively animating (agent working / hot CPU)
            //   · 12fps otherwise on the monitor — keeps the idle chibi smooth
            //   · the low `interval` only applies to non-animated sets
            let high = (currentSet == .systemMonitor) && monitorRenderer.wantsHighFrameRate()
            let frameInterval: Double
            if high || currentSet.isAgent {
                frameInterval = 1.0 / 15.0
            } else if currentSet == .systemMonitor {
                frameInterval = 1.0 / 12.0
            } else {
                frameInterval = interval
            }
            nextDeadline = nextDeadline + .milliseconds(Int(frameInterval * 1000))

            // autoreleasepool forces CG raster data / CGImage release each frame
            // Without this, Core Graphics caches hundreds of 3.6MB images → GB leak
            autoreleasepool {
                let set = currentSet
                // Wallpapers are already exposed; the brightness boost is for the dark
                // dashboard only. Boosting a photo blows the whites out, so the saver
                // sends at level 1 (no multiply).
                let bright = monitorRenderer.isScreensaverActive() || set.isAgent ? 1 : brightness
                let rotate = rotateDisplay

                let jpeg: Data?

                switch set {
                case .systemMonitor, .wastelandReels, .comicSlots, .arcadeRoulette,
                     .fighterArena, .cyberBartender, .coinPusher, .oceanFishing,
                     .clawCrane, .rhythmTaiko, .gachaCapsule, .arknightsModules,
                     .arknightsMedals, .arknightsRelics, .arknightsSkins,
                     .arknightsMaterials, .arknightsMusic, .arknightsEnemies, .arknightsFurnitures:
                    if let image = monitorRenderer.render(displaySet: set) {
                        jpeg = JPEGEncoder.encode(image, brightness: bright, rotate: rotate)
                    } else {
                        jpeg = nil
                    }
                }

                if let jpeg {
                    do {
                        try LYProtocol.sendFrame(device: device, jpegData: jpeg)
                        frameCount += 1
                        sampleFrames += 1
                        if lastSentSet != set {
                            log("[Scene] sent mode=\(set.commandName) total=\(frameCount) bytes=\(jpeg.count)")
                            lastSentSet = set
                        }
                        if sampleFrames == 150 {
                            let seconds = Double(DispatchTime.now().uptimeNanoseconds - sampleStart.uptimeNanoseconds) / 1_000_000_000
                            let stage = monitorRenderer.stageSnapshot().state
                            log("[Frames] sent=150 elapsed=\(String(format: "%.2f", seconds))s fps=\(String(format: "%.2f", 150 / seconds)) mode=\(set.commandName) energy=\(stage.energy) queued=\(stage.queued) eruptions=\(stage.eruptions) total=\(frameCount)")
                            sampleStart = DispatchTime.now(); sampleFrames = 0
                        }
                        lastFrameSize = jpeg.count
                        if frameCount == 1 {
                            log("[OK] Active! ~\(jpeg.count / 1024)KB/frame")
                        }
                        postStatus(connected: true, deviceInfo: nil,
                                   message: "Active")
                    } catch {
                        log("[ERROR] Frame send failed: \(error)")
                        running = false
                        self.device?.close()
                        self.device = nil
                        postStatus(connected: false, message: "Disconnected (send error)")

                        log("[Engine] Will retry connection in 5s...")
                        Thread.sleep(forTimeInterval: 5)
                        connectAndRun()
                        return
                    }
                }
            }  // autoreleasepool

            // Sleep only the remaining time until next deadline
            // If work took longer than interval, send next frame immediately
            let now = DispatchTime.now()
            if nextDeadline > now {
                Thread.sleep(forTimeInterval: Double(nextDeadline.uptimeNanoseconds - now.uptimeNanoseconds) / 1_000_000_000)
            } else {
                // Work exceeded interval — reset deadline to avoid cascading catch-up
                nextDeadline = now
            }
        }
    }

    private func setupHotplug() {
        let hp = USBHotplug()

        hp.onConnect = { [weak self] in
            guard let self else { return }
            self.usbQueue.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self, !self.running else { return }
                log("[Hotplug] Attempting reconnect...")
                self.monitorRenderer.startMetrics()
                self.connectAndRun()
            }
        }

        hp.onDisconnect = { [weak self] in
            guard let self else { return }
            log("[Hotplug] Device removed")
            self.running = false
            // Metrics keep collecting — the on-Mac preview window takes over
            // rendering while the LCD is away
            self.usbQueue.async { [weak self] in
                self?.device?.close()
                self?.device = nil
                self?.postStatus(connected: false, message: "Disconnected (unplugged)")
            }
        }

        hp.start()
        hotplug = hp

        // Watch for macOS wake from sleep — USB needs reconnect after sleep
        // MUST register on main thread for NSWorkspace notifications to fire
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let center = NSWorkspace.shared.notificationCenter

            center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                log("[Wake] macOS woke from sleep — reconnecting in 3s...")
                self.usbQueue.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                    guard let self else { return }
                    self.running = false
                    self.device?.close()
                    self.device = nil
                    log("[Wake] Attempting reconnect...")
                    self.connectAndRun()
                }
            }

            center.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                if !self.running {
                    log("[Wake] Screens woke — reconnecting in 2s...")
                    self.usbQueue.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                        guard let self, !self.running else { return }
                        self.connectAndRun()
                    }
                }
            }
        }
    }

    private func postStatus(
        connected: Bool, deviceInfo: DeviceInfo? = nil, message: String
    ) {
        let status = EngineStatus(
            connected: connected,
            deviceInfo: deviceInfo,
            message: message,
            frameCount: frameCount,
            lastFrameSize: lastFrameSize)
        statusCallback(status)
    }
}
