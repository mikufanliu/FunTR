// MacTRApp.swift — macOS menu bar app
//
// Uses NSStatusItem directly (not SwiftUI MenuBarExtra) for reliable
// menu bar icon that never disappears regardless of USB state.
//
// CLI mode: --cli flag for headless operation.

import AppKit
import KuroCatCore
import os
import SwiftUI

private let mactrLogger = Logger(subsystem: "com.mikufanliu.FunTR", category: "main")

func log(_ message: String) {
    mactrLogger.info("\(message, privacy: .public)")
}

/// For things the user needs to be able to find after the fact — a rejected config,
/// a failed device open. `.info` is memory-only and gets evicted from the buffer, so
/// `log show` can miss it minutes later; `.error` is persisted to disk.
func logProblem(_ message: String) {
    mactrLogger.error("\(message, privacy: .public)")
}

// MARK: - App Entry Point

@main
struct MacTREntry {
    /// Settings keys that predate the FunTR rename.
    private static let persistedKeys = ["themeName", "screensaverEnabled", "screensaverRoomMode"]

    /// Carry settings across the MacTR → FunTR rename, once.
    ///
    /// UserDefaults keys live under the bundle identifier, or — for a bare binary with
    /// no bundle, which is how this is usually launched — under the process name. Both
    /// changed in the rebrand, so without this a rename silently resets the user's
    /// theme, screensaver and wallpaper choice. Legacy domains in preference order:
    /// the old bare-binary name first, then the old .app's identifier.
    private static func migrateLegacyDefaults() {
        let defaults = UserDefaults.standard
        let flag = "migratedFromMacTRDomains"
        guard !defaults.bool(forKey: flag) else { return }
        defer { defaults.set(true, forKey: flag) }

        // Already has its own settings → nothing to carry, don't clobber them.
        guard !persistedKeys.contains(where: { defaults.object(forKey: $0) != nil }) else { return }

        for domain in ["MacTR", "com.m1ngli.MacTRAI"] {
            guard let old = defaults.persistentDomain(forName: domain) else { continue }
            let found = persistedKeys.filter { old[$0] != nil }
            guard !found.isEmpty else { continue }
            for key in found { defaults.set(old[key], forKey: key) }
            log("[Defaults] Migrated \(found.count) setting(s) from \(domain)")
            return
        }
    }

    static func main() {
        migrateLegacyDefaults()

        if CommandLine.arguments.contains("--agent-view"), DisplaySet.commandSelection(CommandLine.arguments) == nil {
            let valid = DisplaySet.allCases.map(\.commandName).joined(separator: "|")
            print("[ERROR] --agent-view \(valid)")
            return
        }

        // Optional theme override for headless modes (--theme miku|rhodes|classic).
        if let ti = CommandLine.arguments.firstIndex(of: "--theme"), ti + 1 < CommandLine.arguments.count {
            let arg = CommandLine.arguments[ti + 1]
            for kind in ThemeKind.allCases where "\(kind)" == arg || kind.rawValue == arg {
                Theme.set(kind)
                UserDefaults.standard.set(kind.rawValue, forKey: "themeName")
            }
        }

        // CLI mode
        if CommandLine.arguments.contains("--cli") {
            runCLI()
            return
        }

        // Push a "Dynamic Island" message onto a running instance's LCD, then exit.
        // Usage: MacTR --pin '{"title":"完成","body":"...","icon":"✅","secs":12}'
        //        MacTR --pin-clear
        if CommandLine.arguments.contains("--pin-clear") {
            _ = PinService.write(json: #"{"clear":true}"#)
            print("[Pin] cleared")
            return
        }
        if let i = CommandLine.arguments.firstIndex(of: "--pin") {
            let json = i + 1 < CommandLine.arguments.count ? CommandLine.arguments[i + 1] : ""
            guard !json.isEmpty else { print("[Pin] usage: --pin '<json>'"); return }
            let ok = PinService.write(json: json)
            print(ok ? "[Pin] queued → \(PinService.pinPath)" : "[Pin][ERROR] write failed")
            return
        }

        // Benchmark mode: measure achievable frame rate on the real LCD.
        if CommandLine.arguments.contains("--benchmark") {
            runBenchmark()
            return
        }

        // Demo mode: drive the LCD with polished fake data (for photos / showcase).
        if CommandLine.arguments.contains("--demo") {
            runDemo()
            return
        }

        // GIF mode: render an animated demo GIF (for the README). No LCD needed.
        if CommandLine.arguments.contains("--gif") {
            runGif()
            return
        }

        // Dump the layout editor's previews as PNGs (headless check of widget imagery).
        if CommandLine.arguments.contains("--dump-previews") {
            runDumpPreviews()
            return
        }

        // Snapshot mode: render one frame and save as PNG
        // Usage: --snapshot path.png [--cores N]
        if CommandLine.arguments.contains("--snapshot") {
            let renderer = MonitorRenderer()
            let simCores = parseFlag(CommandLine.arguments, flag: "--cores")

            // Prime metrics collection (required for real data render)
            renderer.startMetrics()
            let initSet = DisplaySet.initial()
            if initSet == .arknightsMusic || initSet == .kuroCat {
                if let snapTrack = NowPlayingService.shared.fetchOnceSynchronously(timeout: 2.5) {
                    LyricsService.shared.prefetchSynchronously(for: snapTrack, timeout: 3.0)
                }
            } else if initSet == .arknightsSkins && ArknightsSkinRenderer.sourceMode == .officialDynamic {
                ArknightsDynamicSkinService.shared.ensureCatalogSynchronously(timeout: 5.0)
                if let firstSkin = ArknightsDynamicSkinService.shared.catalog.first {
                    ArknightsDynamicSkinService.shared.prefetchStillSynchronously(for: firstSkin, timeout: 3.0)
                }
            }
            guard renderer.waitForFirstFrame() != nil else {
                renderer.stopMetrics()
                logProblem("[Snapshot] Metrics did not produce a frame within 10s")
                return
            }
            for _ in 0..<30 { _ = renderer.render(); Thread.sleep(forTimeInterval: 0.1) }

            let image: CGImage?
            if CommandLine.arguments.contains("--boot-intro") {
                let targetSet = DisplaySet.initial()
                image = renderer.renderBootIntroSnapshot(for: targetSet, progress: 0.62)
            } else if let cores = simCores {
                log("[Snapshot] Simulating \(cores) cores")
                image = renderer.renderSimulated(coreCount: cores)
            } else {
                image = renderer.render()
            }

            if let image {
                let url = URL(fileURLWithPath: CommandLine.arguments.last == "--snapshot"
                    ? "snapshot.png" : CommandLine.arguments[CommandLine.arguments.firstIndex(of: "--snapshot")! + 1])
                if let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) {
                    CGImageDestinationAddImage(dest, image, nil)
                    CGImageDestinationFinalize(dest)
                    log("[Snapshot] Saved to \(url.path)")
                }
            }
            return
        }

        // Preview mode: live render in a window — no LCD hardware needed
        if CommandLine.arguments.contains("--preview") {
            let app = NSApplication.shared
            app.setActivationPolicy(.regular)
            let delegate = PreviewController()
            app.delegate = delegate
            app.run()
            return
        }

        // GUI mode — NSApplication with StatusBar
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)  // No dock icon
        let delegate = StatusBarController()
        app.delegate = delegate
        app.run()
    }
}

// MARK: - Preview Window (debug without LCD hardware)

@MainActor
final class PreviewController: NSObject, NSApplicationDelegate, NSWindowDelegate {

    private var window: NSWindow!
    private var imageView: NSImageView!
    private let renderer = MonitorRenderer()
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        log("[Preview] Starting preview window (no LCD)")

        // Half-scale window keeps the 1920x480 frame readable on a laptop screen
        let contentSize = NSSize(width: Layout.width / 2, height: Layout.height / 2)
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: contentSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: false)
        window.title = "FunTR Preview — \(Layout.width)x\(Layout.height)"
        window.contentAspectRatio = NSSize(width: Layout.width, height: Layout.height)
        window.delegate = self

        imageView = NSImageView(frame: NSRect(origin: .zero, size: contentSize))
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.autoresizingMask = [.width, .height]
        window.contentView?.addSubview(imageView)

        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        renderer.startMetrics()
        if CommandLine.arguments.contains("--test-flash") {
            renderer.enableTestFlash(seconds: 10)
        }
        // 10fps so the breathing/blink animations look smooth on-screen (metrics
        // themselves are cached and only recomputed every ~2s in the background)
        let stage = DisplaySet.initial().isAgent
        timer = Timer.scheduledTimer(withTimeInterval: stage ? 1.0 / 30.0 : 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    private func refresh() {
        guard let image = renderer.render() else { return }
        imageView.image = NSImage(cgImage: image,
                                  size: NSSize(width: Layout.width, height: Layout.height))
    }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        renderer.stopMetrics()
        NSApp.terminate(nil)
    }
}

// MARK: - Status Bar Controller

@MainActor
final class StatusBarController: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {

    private var statusItem: NSStatusItem!
    private let appState = AppState()
    private var menu: NSMenu!

    // On-Mac preview — shown automatically while the LCD is disconnected
    private var previewWindow: NSWindow?
    private var previewImageView: NSImageView?
    private var previewTimer: Timer?

    // Menu items that need updating
    private var statusMenuItem: NSMenuItem!
    private var versionMenuItem: NSMenuItem!
    private var reconnectItem: NSMenuItem!
    private var saverPreviewItem: NSMenuItem!
    private var screensaverPreviewing = false
    private var updateTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        log("[*] FunTR starting...")

        // Create status bar item — this NEVER gets removed
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        updateIcon()

        // Build menu
        buildMenu()
        menu.delegate = self
        statusItem.menu = menu

        // Watch for device state changes — close menu so it refreshes
        // Update icon immediately on device state change
        NotificationCenter.default.addObserver(
            forName: .deviceStateChanged, object: nil, queue: .main
        ) { [weak self] _ in
            // `queue: .main` already guarantees this body runs on the main thread,
            // but the observer closure's type is nonisolated, so the compiler has no
            // way to see that. Assert it rather than hopping through
            // `Task { @MainActor }` — the point of this observer is to repaint the
            // icon the instant the device state flips, and a hop would let a frame
            // render against the stale state first.
            MainActor.assumeIsolated {
                self?.updateIcon()
                self?.updateMenuItems()
                self?.updatePreviewForConnection()
            }
        }

        // Start engine
        appState.start()

        // Screen lock/unlock → ambient screensaver on the LCD (if enabled in settings).
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) {
            [weak self] _ in
            // Same nonisolated-closure story as the .deviceStateChanged observer
            // above: `queue: .main` runs this on the main thread, but the closure
            // type doesn't say so. Assert rather than hop — the screensaver should
            // take over the moment the screen locks.
            MainActor.assumeIsolated {
                guard let self, self.appState.screensaverEnabled else { return }
                self.appState.setScreensaver(true)
            }
        }
        dnc.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.appState.setScreensaver(false) }
        }

        // No LCD after the initial connect attempt → fall back to on-Mac preview.
        // Delayed so a present device can connect first without a window flash.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.updatePreviewForConnection()
        }

        // Timer to refresh menu + icon
        updateTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.updateIcon()
                self?.updateMenuItems()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        updateTimer?.invalidate()
        NowPlayingService.shared.stop()
        KuroCatBridge.shared.stop()
        appState.stop()
    }

    // MARK: - NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        updateIcon()
        updateMenuItems()
    }

    // MARK: - Icon

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        button.image = makeIcon(disconnected: !appState.isConnected)
    }

    /// Draw menu bar icon manually. Connected = white display. Disconnected = display + red badge.
    private func makeIcon(disconnected: Bool) -> NSImage {
        let w: CGFloat = disconnected ? 22 : 18
        let h: CGFloat = 16

        let image = NSImage(size: NSSize(width: w, height: h), flipped: false) { rect in
            let menuBarColor: NSColor = .labelColor  // adapts to dark/light mode

            // Draw monitor shape
            let screenRect = NSRect(x: 0, y: 4, width: 18, height: 11)
            let screenPath = NSBezierPath(roundedRect: screenRect, xRadius: 2, yRadius: 2)
            menuBarColor.setStroke()
            screenPath.lineWidth = 1.5
            screenPath.stroke()

            // Stand
            let standTop = NSPoint(x: 9, y: 4)
            let standBot = NSPoint(x: 9, y: 1.5)
            let stand = NSBezierPath()
            stand.move(to: standTop)
            stand.line(to: standBot)
            stand.lineWidth = 1.5
            menuBarColor.setStroke()
            stand.stroke()

            // Base
            let basePath = NSBezierPath()
            basePath.move(to: NSPoint(x: 5, y: 1.5))
            basePath.line(to: NSPoint(x: 13, y: 1.5))
            basePath.lineWidth = 1.5
            basePath.stroke()

            // Red badge (only when disconnected)
            if disconnected {
                let badgeD: CGFloat = 9
                let badgeRect = NSRect(
                    x: rect.width - badgeD + 0.5,
                    y: rect.height - badgeD + 0.5,
                    width: badgeD, height: badgeD)

                // Red circle
                NSColor.red.setFill()
                NSBezierPath(ovalIn: badgeRect).fill()

                // White "!"
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 7, weight: .black),
                    .foregroundColor: NSColor.white,
                ]
                let mark = "!" as NSString
                let markSize = mark.size(withAttributes: attrs)
                mark.draw(at: NSPoint(
                    x: badgeRect.midX - markSize.width / 2,
                    y: badgeRect.midY - markSize.height / 2),
                    withAttributes: attrs)
            }

            return true
        }

        // Template only when connected (so it adapts to dark/light mode)
        // Non-template when disconnected (to keep red badge color)
        image.isTemplate = !disconnected
        return image
    }

    // MARK: - Menu

    private func buildMenu() {
        menu = NSMenu()

        // App title + version
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.3.0"
        versionMenuItem = NSMenuItem(title: "FunTR v\(version)", action: nil, keyEquivalent: "")
        versionMenuItem.isEnabled = false
        menu.addItem(versionMenuItem)

        // Status
        statusMenuItem = NSMenuItem(title: "Disconnected", action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)

        menu.addItem(.separator())

        // Display Groups — clean grouped menu
        let sysItem = NSMenuItem(title: "🖥️ 系统监控 (System Monitor)", action: #selector(selectDisplaySet(_:)), keyEquivalent: "")
        sysItem.target = self
        sysItem.representedObject = DisplaySet.systemMonitor.rawValue
        menu.addItem(sysItem)

        // KuroCat Submenu (direct activate + desk theme + cat coat + keyboard)
        let kuroCatMenu = NSMenu()
        let kuroActivate = NSMenuItem(title: "切换到打字小黑猫", action: #selector(selectDisplaySet(_:)), keyEquivalent: "")
        kuroActivate.target = self
        kuroActivate.representedObject = DisplaySet.kuroCat.rawValue
        kuroCatMenu.addItem(kuroActivate)

        kuroCatMenu.addItem(.separator())
        let deskHeader = NSMenuItem(title: "书桌主题", action: nil, keyEquivalent: "")
        deskHeader.isEnabled = false
        kuroCatMenu.addItem(deskHeader)
        for desk in KuroCatDeskTheme.allCases {
            let dItem = NSMenuItem(title: desk.rawValue, action: #selector(selectKuroCatDeskTheme(_:)), keyEquivalent: "")
            dItem.target = self
            dItem.representedObject = "kuroDesk:\(desk.rawValue)"
            kuroCatMenu.addItem(dItem)
        }

        kuroCatMenu.addItem(.separator())
        let coatHeader = NSMenuItem(title: "猫咪品种", action: nil, keyEquivalent: "")
        coatHeader.isEnabled = false
        kuroCatMenu.addItem(coatHeader)
        for coat in KuroCatBridge.coatOptions {
            let cItem = NSMenuItem(title: coat, action: #selector(selectKuroCatCoat(_:)), keyEquivalent: "")
            cItem.target = self
            cItem.representedObject = "kuroCoat:\(coat)"
            kuroCatMenu.addItem(cItem)
        }

        kuroCatMenu.addItem(.separator())
        let kbdSub = NSMenu()
        for kbd in KuroCatBridge.keyboardOptions {
            let kItem = NSMenuItem(title: kbd, action: #selector(selectKuroCatKeyboard(_:)), keyEquivalent: "")
            kItem.target = self
            kItem.representedObject = "kuroKbd:\(kbd)"
            kbdSub.addItem(kItem)
        }
        let kbdRoot = NSMenuItem(title: "键盘主题", action: nil, keyEquivalent: "")
        kbdRoot.submenu = kbdSub
        kuroCatMenu.addItem(kbdRoot)

        let kuroCatRoot = NSMenuItem(title: "🐈‍⬛ 打字小黑猫 (KuroCat)", action: #selector(selectDisplaySet(_:)), keyEquivalent: "")
        kuroCatRoot.target = self
        kuroCatRoot.representedObject = DisplaySet.kuroCat.rawValue
        kuroCatRoot.submenu = kuroCatMenu
        menu.addItem(kuroCatRoot)

        // Arcade Hall Submenu
        let arcadeMenu = NSMenu()
        for set in DisplayGroup.arcade.scenes {
            let item = NSMenuItem(title: set.rawValue, action: #selector(selectDisplaySet(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = set.rawValue
            arcadeMenu.addItem(item)
        }
        let arcadeRoot = NSMenuItem(title: "🕹️ AI 游戏厅 (\(DisplayGroup.arcade.scenes.count) 场景)", action: nil, keyEquivalent: "")
        arcadeRoot.submenu = arcadeMenu
        arcadeRoot.representedObject = "group:\(DisplayGroup.arcade.rawValue)"
        menu.addItem(arcadeRoot)

        // Arknights Gallery Submenu
        let arknightsMenu = NSMenu()
        for set in DisplayGroup.arknights.scenes {
            let item = NSMenuItem(title: set.rawValue, action: #selector(selectDisplaySet(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = set.rawValue
            arknightsMenu.addItem(item)
        }
        let arknightsRoot = NSMenuItem(title: "◆ 明日方舟展馆 (\(DisplayGroup.arknights.scenes.count) 场景)", action: nil, keyEquivalent: "")
        arknightsRoot.submenu = arknightsMenu
        arknightsRoot.representedObject = "group:\(DisplayGroup.arknights.rawValue)"
        menu.addItem(arknightsRoot)

        // Auto-Rotation Submenu
        let rotateMenu = NSMenu()
        for mode in AutoRotateMode.allCases {
            let mItem = NSMenuItem(title: mode.rawValue, action: #selector(selectAutoRotateMode(_:)), keyEquivalent: "")
            mItem.target = self
            mItem.representedObject = "rotateMode:\(mode.rawValue)"
            rotateMenu.addItem(mItem)
        }
        rotateMenu.addItem(.separator())
        let nextSceneItem = NSMenuItem(title: "⏭️ 立即切换下一个场景", action: #selector(nextSceneInGroup), keyEquivalent: "n")
        nextSceneItem.target = self
        rotateMenu.addItem(nextSceneItem)
        let replayBootItem = NSMenuItem(title: "⚡ 重播主题启动动画", action: #selector(replayBootIntro), keyEquivalent: "b")
        replayBootItem.target = self
        rotateMenu.addItem(replayBootItem)

        let rotateRoot = NSMenuItem(title: "🔁 场景轮播与启动动画", action: nil, keyEquivalent: "")
        rotateRoot.submenu = rotateMenu
        rotateRoot.representedObject = "rotateRoot"
        menu.addItem(rotateRoot)

        menu.addItem(.separator())

        // LCD Color Calibration Submenu — instant switching on the real LCD
        let colorMenu = NSMenu()
        for profile in LCDColorProfile.allCases {
            let pItem = NSMenuItem(title: profile.rawValue, action: #selector(selectColorProfile(_:)), keyEquivalent: "")
            pItem.target = self
            pItem.representedObject = profile.rawValue
            colorMenu.addItem(pItem)
        }
        let colorRoot = NSMenuItem(title: "副屏色彩校准", action: nil, keyEquivalent: "")
        colorRoot.submenu = colorMenu
        menu.addItem(colorRoot)

        menu.addItem(.separator())

        // Reconnect
        reconnectItem = NSMenuItem(title: "Reconnect", action: #selector(reconnect), keyEquivalent: "r")
        reconnectItem.target = self
        menu.addItem(reconnectItem)

        // Settings
        let settingsItem = NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        // Visual layout editor — arranging a screen is a spatial job, so it gets its
        // own window with a preview of the real canvas rather than a form of steppers.
        let layoutItem = NSMenuItem(title: "布局编辑器...", action: #selector(openLayoutEditor),
                                    keyEquivalent: "l")
        layoutItem.target = self
        menu.addItem(layoutItem)

        // Preview window (manual reopen after closing it)
        let previewItem = NSMenuItem(title: "Preview Window", action: #selector(showPreviewManually), keyEquivalent: "p")
        previewItem.target = self
        menu.addItem(previewItem)

        // Manual screensaver preview (the saver otherwise triggers on screen lock)
        saverPreviewItem = NSMenuItem(title: "屏保预览", action: #selector(toggleScreensaverPreview), keyEquivalent: "")
        saverPreviewItem.target = self
        menu.addItem(saverPreviewItem)

        menu.addItem(.separator())

        // About
        let aboutItem = NSMenuItem(title: "About FunTR", action: #selector(showAbout), keyEquivalent: "")
        aboutItem.target = self
        menu.addItem(aboutItem)

        menu.addItem(.separator())

        // Quit
        let quitItem = NSMenuItem(title: "Quit FunTR", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        updateMenuItems()
    }

    private func updateMenuItems() {
        // Status
        let dot = appState.isConnected ? "🟢" : "🔴"
        statusMenuItem.title = "\(dot) \(appState.statusMessage)"

        // Reconnect visibility
        reconnectItem.isHidden = appState.isConnected
        let activeGroup = appState.currentSet.group
        for item in menu.items {
            if let tag = item.representedObject as? String {
                if tag == DisplaySet.systemMonitor.rawValue {
                    item.state = appState.currentSet == .systemMonitor ? .on : .off
                } else if tag == DisplaySet.kuroCat.rawValue {
                    item.state = appState.currentSet == .kuroCat ? .on : .off
                    item.title = appState.currentSet == .kuroCat
                        ? "🐈‍⬛ 打字小黑猫 · \(KuroCatDeskTheme.current.rawValue)"
                        : "🐈‍⬛ 打字小黑猫 (KuroCat)"
                } else if tag == "group:\(DisplayGroup.arcade.rawValue)" {
                    item.state = activeGroup == .arcade ? .on : .off
                    item.title = activeGroup == .arcade
                        ? "🕹️ AI 游戏厅 · \(appState.currentSet.rawValue)"
                        : "🕹️ AI 游戏厅 (\(DisplayGroup.arcade.scenes.count) 场景)"
                } else if tag == "group:\(DisplayGroup.arknights.rawValue)" {
                    item.state = activeGroup == .arknights ? .on : .off
                    item.title = activeGroup == .arknights
                        ? "◆ 明日方舟展馆 · \(appState.currentSet.rawValue)"
                        : "◆ 明日方舟展馆 (\(DisplayGroup.arknights.scenes.count) 场景)"
                } else if tag == "rotateRoot" {
                    item.title = appState.autoRotateMode == .off
                        ? "🔁 场景轮播与启动动画"
                        : "🔁 轮播中 · \(appState.autoRotateMode == .timer ? "\(Int(appState.autoRotateIntervalSec))s" : "智能节奏")"
                }
            }
            if let sub = item.submenu {
                for pItem in sub.items {
                    guard let pTag = pItem.representedObject as? String else { continue }
                    if pTag.hasPrefix("rotateMode:") {
                        let raw = String(pTag.dropFirst("rotateMode:".count))
                        pItem.state = raw == appState.autoRotateMode.rawValue ? .on : .off
                    } else if pTag.hasPrefix("kuroDesk:") {
                        let raw = String(pTag.dropFirst("kuroDesk:".count))
                        pItem.state = raw == KuroCatDeskTheme.current.rawValue ? .on : .off
                    } else if pTag.hasPrefix("kuroCoat:") {
                        let raw = String(pTag.dropFirst("kuroCoat:".count))
                        pItem.state = raw == KuroCatBridge.shared.coatThemeRaw ? .on : .off
                    } else if DisplaySet(rawValue: pTag) != nil {
                        pItem.state = pTag == appState.currentSet.rawValue ? .on : .off
                    } else if LCDColorProfile(rawValue: pTag) != nil {
                        pItem.state = pTag == appState.lcdColorProfile.rawValue ? .on : .off
                    }
                    if let nested = pItem.submenu {
                        for nItem in nested.items {
                            guard let nTag = nItem.representedObject as? String else { continue }
                            if nTag.hasPrefix("kuroKbd:") {
                                let raw = String(nTag.dropFirst("kuroKbd:".count))
                                nItem.state = raw == KuroCatBridge.shared.keyboardThemeRaw ? .on : .off
                            }
                        }
                    }
                }
            }
        }
    }

    @objc private func selectAutoRotateMode(_ sender: NSMenuItem) {
        guard let tag = sender.representedObject as? String,
              tag.hasPrefix("rotateMode:"),
              let mode = AutoRotateMode(rawValue: String(tag.dropFirst("rotateMode:".count))) else { return }
        appState.autoRotateMode = mode
        updateMenuItems()
    }

    @objc private func nextSceneInGroup() {
        appState.advanceToNextSceneInGroup()
        updateMenuItems()
    }

    @objc private func replayBootIntro() {
        appState.replayBootIntro()
    }

    @objc private func selectDisplaySet(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, let set = DisplaySet(rawValue: name) else { return }
        appState.currentSet = set
        appState.applySettings()
        updateMenuItems()
    }

    @objc private func selectKuroCatDeskTheme(_ sender: NSMenuItem) {
        guard let tag = sender.representedObject as? String,
              tag.hasPrefix("kuroDesk:"),
              let theme = KuroCatDeskTheme(rawValue: String(tag.dropFirst("kuroDesk:".count))) else { return }
        KuroCatDeskTheme.current = theme
        if appState.currentSet != .kuroCat {
            appState.currentSet = .kuroCat
            appState.applySettings()
        }
        updateMenuItems()
    }

    @objc private func selectKuroCatCoat(_ sender: NSMenuItem) {
        guard let tag = sender.representedObject as? String,
              tag.hasPrefix("kuroCoat:") else { return }
        KuroCatBridge.shared.coatThemeRaw = String(tag.dropFirst("kuroCoat:".count))
        if appState.currentSet != .kuroCat {
            appState.currentSet = .kuroCat
            appState.applySettings()
        }
        updateMenuItems()
    }

    @objc private func selectKuroCatKeyboard(_ sender: NSMenuItem) {
        guard let tag = sender.representedObject as? String,
              tag.hasPrefix("kuroKbd:") else { return }
        KuroCatBridge.shared.keyboardThemeRaw = String(tag.dropFirst("kuroKbd:".count))
        if appState.currentSet != .kuroCat {
            appState.currentSet = .kuroCat
            appState.applySettings()
        }
        updateMenuItems()
    }

    @objc private func selectColorProfile(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String, let profile = LCDColorProfile(rawValue: name) else { return }
        appState.lcdColorProfile = profile
        updateMenuItems()
    }

    // MARK: - Preview Window (auto-fallback when LCD is disconnected)

    private func updatePreviewForConnection() {
        if appState.isConnected {
            hidePreview()
        } else {
            showPreview()
        }
    }

    private func showPreview() {
        if previewWindow == nil {
            let contentSize = NSSize(width: Layout.width / 2, height: Layout.height / 2)
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: contentSize),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered, defer: false)
            window.title = "MacTR — LCD 未连接，本机预览中"
            window.contentAspectRatio = NSSize(width: Layout.width, height: Layout.height)
            window.isReleasedWhenClosed = false
            window.delegate = self

            let imageView = NSImageView(frame: NSRect(origin: .zero, size: contentSize))
            imageView.imageScaling = .scaleProportionallyUpOrDown
            imageView.autoresizingMask = [.width, .height]
            window.contentView?.addSubview(imageView)
            window.center()

            previewWindow = window
            previewImageView = imageView
        }
        previewWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        if previewTimer == nil {
            // 10fps for smooth breathing/blink (metrics are cached, recomputed ~2s)
            previewTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refreshPreview() }
            }
            refreshPreview()
        }
    }

    private func hidePreview() {
        previewTimer?.invalidate()
        previewTimer = nil
        previewWindow?.orderOut(nil)
    }

    private func refreshPreview() {
        guard let image = appState.currentFrame() else { return }
        previewImageView?.image = NSImage(
            cgImage: image, size: NSSize(width: Layout.width, height: Layout.height))
    }

    @objc private func showPreviewManually() {
        showPreview()
    }

    @objc private func toggleScreensaverPreview() {
        screensaverPreviewing.toggle()
        saverPreviewItem.state = screensaverPreviewing ? .on : .off
        appState.setScreensaver(screensaverPreviewing)
    }

    // User closed the preview window — stop rendering to it; reopen via the
    // menu (⌘P) or automatically on the next connect/disconnect transition
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window == previewWindow else { return }
        previewTimer?.invalidate()
        previewTimer = nil
    }

    // MARK: - Actions

    @objc private func reconnect() {
        appState.connect()
    }

    @objc private func openSettings() {
        // Open settings window
        let settingsView = SettingsView(state: appState)
        let hostingController = NSHostingController(rootView: settingsView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = "FunTR Settings"
        window.styleMask = [.titled, .closable]
        window.setContentSize(NSSize(width: 450, height: 350))
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Held so the window is not deallocated the moment this method returns.
    private var layoutEditorWindow: NSWindow?

    @objc private func openLayoutEditor() {
        if let existing = layoutEditorWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let controller = NSHostingController(rootView: LayoutEditorView())
        let window = NSWindow(contentViewController: controller)
        window.title = "FunTR 布局"
        window.styleMask = [.titled, .closable]
        window.center()
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        layoutEditorWindow = window
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func showAbout() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"

        let alert = NSAlert()
        alert.messageText = "FunTR"
        alert.informativeText = """
            Version \(version) (Build \(build))

            AI agent cockpit + system monitor
            for the Thermalright Trofeo Vision
            9.16 LCD display.

            Built with Swift + libusb
            github.com/mikufanliu/FunTR

            Based on beret21/MacTR
            """
        alert.alertStyle = .informational
        alert.addButton(withTitle: "OK")

        if let icon = NSImage(named: "AppIcon") {
            alert.icon = icon
        }

        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc private func quit() {
        appState.stop()
        NSApp.terminate(nil)
    }
}

// MARK: - CLI Mode

// MARK: - Benchmark Mode

/// Measure achievable frame rate on the connected LCD. Breaks timing into render,
/// JPEG encode, and USB send so we know which stage bounds the fps.
private func runBenchmark() {
    let args = CommandLine.arguments
    let frames = parseFlag(args, flag: "--benchmark") ?? 120
    let brightness = parseFlag(args, flag: "-b")
        ?? (DisplaySet.initial().isAgent ? 1 : 5)
    let rotate = args.contains("--rotate")

    print("[Bench] Frame-rate benchmark — \(frames) frames")
    let device = USBDevice()
    do { try device.open() } catch {
        print("[Bench][ERROR] open failed: \(error) — is MacTR still running and holding the device?")
        return
    }
    defer { device.close() }

    do { _ = try LYProtocol.handshake(device: device) }
    catch { print("[Bench][ERROR] handshake failed: \(error)"); return }

    let renderer = MonitorRenderer()
    renderer.startMetrics()
    // Collection primes asynchronously; cold log scans can exceed one second.
    guard renderer.waitForFirstFrame() != nil else {
        renderer.stopMetrics()
        print("[Bench][ERROR] Metrics did not produce a frame within 10s")
        return
    }

    func now() -> Double { Double(DispatchTime.now().uptimeNanoseconds) / 1_000_000 }  // ms

    // Warm up: first render + JPEG/rotation contexts allocate; discard 5 frames
    for _ in 0..<5 {
        if let img = renderer.render(),
           let j = JPEGEncoder.encode(img, brightness: brightness, rotate: rotate) {
            try? LYProtocol.sendFrame(device: device, jpegData: j)
        }
    }

    var renderMs = [Double](), encodeMs = [Double](), sendMs = [Double]()
    var jpegBytes = [Int]()
    var sent = 0
    let t0 = now()

    for _ in 0..<frames {
        let r0 = now()
        guard let image = renderer.render() else { continue }
        let r1 = now()
        guard let jpeg = JPEGEncoder.encode(image, brightness: brightness, rotate: rotate) else { continue }
        let r2 = now()
        do { try LYProtocol.sendFrame(device: device, jpegData: jpeg) }
        catch { print("[Bench][ERROR] send failed at frame \(sent): \(error)"); break }
        let r3 = now()

        renderMs.append(r1 - r0)
        encodeMs.append(r2 - r1)
        sendMs.append(r3 - r2)
        jpegBytes.append(jpeg.count)
        sent += 1
    }

    let elapsed = (now() - t0) / 1000  // seconds
    renderer.stopMetrics()

    guard sent > 0 else { print("[Bench] No frames sent"); return }
    func avg(_ a: [Double]) -> Double { a.reduce(0, +) / Double(a.count) }
    func pctl(_ a: [Double], _ p: Double) -> Double {
        let s = a.sorted(); return s[min(s.count - 1, Int(Double(s.count) * p))]
    }
    let perFrame = avg(renderMs) + avg(encodeMs) + avg(sendMs)
    let avgKB = jpegBytes.reduce(0, +) / jpegBytes.count / 1024

    print("========== Benchmark Result ==========")
    print(String(format: "Sent %d frames in %.2fs → %.1f fps (back-to-back, no delay)", sent, elapsed, Double(sent) / elapsed))
    print(String(format: "Per-frame avg: %.1f ms  → theoretical max %.1f fps", perFrame, 1000 / perFrame))
    print(String(format: "  render  : avg %.1f ms  p95 %.1f ms", avg(renderMs), pctl(renderMs, 0.95)))
    print(String(format: "  encode  : avg %.1f ms  p95 %.1f ms", avg(encodeMs), pctl(encodeMs, 0.95)))
    print(String(format: "  USB send: avg %.1f ms  p95 %.1f ms  (%d KB/frame avg)", avg(sendMs), pctl(sendMs, 0.95), avgKB))
    print("======================================")
}

// MARK: - GIF Mode (animated demo for the README)

/// Render an animated GIF of the demo dashboard. No LCD required — pure rendering.
/// Usage: --gif out.gif [--frames N] [--fps F] [--scale S]
private func runGif() {
    let args = CommandLine.arguments
    guard let gi = args.firstIndex(of: "--gif"), gi + 1 < args.count else {
        print("[GIF] usage: --gif out.gif [--frames N] [--fps F] [--scale S]"); return
    }
    let path = args[gi + 1]
    let frames = max(1, parseFlag(args, flag: "--frames") ?? 40)
    let fps = max(1, parseFlag(args, flag: "--fps") ?? 12)
    let scale = max(1, parseFlag(args, flag: "--scale") ?? 2)
    let outW = Layout.width / scale, outH = Layout.height / scale
    let delay = 1.0 / Double(fps)

    let renderer = MonitorRenderer()
    renderer.demoMode = true

    let url = URL(fileURLWithPath: path) as CFURL
    guard let dest = CGImageDestinationCreateWithURL(url, "com.compuserve.gif" as CFString,
                                                     frames, nil) else {
        print("[GIF][ERROR] cannot create \(path)"); return
    }
    CGImageDestinationSetProperties(dest, [
        kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
    ] as CFDictionary)
    let frameProps = [
        kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]
    ] as CFDictionary

    print("[GIF] rendering \(frames) frames at \(outW)x\(outH), \(fps)fps → \(path)")
    var stageRenderMS: [Double] = []
    var stageFrames: [[String: Any]] = []
    for frame in 0..<frames {
        if args.contains("--agent-demo") { renderer.stageDemoTime = Double(frame) / Double(fps) }
        autoreleasepool {
            let renderStart = DispatchTime.now().uptimeNanoseconds
            let img = renderer.render()
            if args.contains("--agent-demo") {
                let scene = renderer.stageSnapshot()
                stageFrames.append(["frame": frame, "seconds": Double(frame)/Double(fps),
                                    "phase": scene.state.phase.rawValue, "energy": scene.state.energy,
                                    "cycle": scene.state.cycle, "eruptions": scene.state.eruptions,
                                    "targets": scene.state.stopTargets.map(\.label), "angles": scene.motion.reelAngles,
                                    "brakes": scene.motion.stopped, "latch": scene.motion.latch])
            }
            if args.contains("--agent-demo"), frame < 1000 {
                stageRenderMS.append(Double(DispatchTime.now().uptimeNanoseconds - renderStart) / 1_000_000)
            }
            if let img, let small = downscaleImage(img, outW, outH) {
                CGImageDestinationAddImage(dest, small, frameProps)
                if args.contains("--agent-demo"), [3*fps, 7*fps, Int(Double(fps)*9.7), 12*fps, 16*fps, 24*fps, 32*fps, 40*fps].contains(frame),
                   let i = args.firstIndex(of: "--keyframes"), i + 1 < args.count {
                    let keyURL = URL(fileURLWithPath: args[i + 1]).appendingPathComponent("frame-\(frame / fps)s.png")
                    if let key = CGImageDestinationCreateWithURL(keyURL as CFURL, "public.png" as CFString, 1, nil) {
                        CGImageDestinationAddImage(key, img, nil); CGImageDestinationFinalize(key)
                    }
                }
            }
        }
        if !args.contains("--agent-demo") { Thread.sleep(forTimeInterval: delay) }
    }
    if CGImageDestinationFinalize(dest) {
        print("[GIF] wrote \(path)")
        if !stageFrames.isEmpty, let data = try? JSONSerialization.data(withJSONObject: stageFrames, options: [.prettyPrinted]) {
            try? data.write(to: URL(fileURLWithPath: path+".json"))
        }
        if !stageRenderMS.isEmpty {
            let sorted = stageRenderMS.sorted()
            let average = stageRenderMS.reduce(0, +) / Double(stageRenderMS.count)
            let p95 = sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))]
            print(String(format: "[Render] samples=%d avg=%.3fms p95=%.3fms first=%.3fms (render only, excludes GIF/PNG encoding)",
                         stageRenderMS.count, average, p95, stageRenderMS[0]))
        }
    } else {
        print("[GIF][ERROR] finalize failed")
    }
}

private func downscaleImage(_ image: CGImage, _ w: Int, _ h: Int) -> CGImage? {
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                              bytesPerRow: w * 4, space: cs,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    return ctx.makeImage()
}

// MARK: - Demo Mode (showcase fake data on the LCD)

/// Drive the LCD with polished demo data at 15fps — for photos and the README.
/// Stop the running MacTR first (it holds the device); Ctrl+C to end the demo.
private func runDemo() {
    let brightness = parseFlag(CommandLine.arguments, flag: "-b")
        ?? (DisplaySet.initial().isAgent ? 1 : 5)
    let rotate = CommandLine.arguments.contains("--rotate")

    log("[Demo] Showcase mode — fake data")
    let device = USBDevice()
    do { try device.open() } catch {
        print("[Demo][ERROR] open failed: \(error) — stop the running MacTR first")
        return
    }
    defer { device.close() }
    do { _ = try LYProtocol.handshake(device: device) }
    catch { print("[Demo][ERROR] handshake failed: \(error)"); return }

    let renderer = MonitorRenderer()
    renderer.demoMode = true                 // fake data; no real metrics needed
    print("[Demo] Sending demo frames at 15fps (Ctrl+C to stop)...")
    signal(SIGINT, SIG_DFL)
    while true {
        autoreleasepool {
            if let image = renderer.render(),
               let jpeg = JPEGEncoder.encode(image, brightness: brightness, rotate: rotate) {
                try? LYProtocol.sendFrame(device: device, jpegData: jpeg)
            }
        }
        Thread.sleep(forTimeInterval: 1.0 / 15.0)
    }
}

private func runCLI() {
    let args = CommandLine.arguments
    let isTest = args.contains("--test")
    let brightness = parseFlag(args, flag: "-b")
        ?? (DisplaySet.initial().isAgent ? 1 : 5)
    let rotate = args.contains("--rotate")

    log("[*] MacTR CLI — \(isTest ? "USB Test" : "System Monitor")")
    log("[*] Brightness: level \(brightness) (\(Brightness.factor(for: brightness))x), Rotate: \(rotate)")
    log("[*] Searching for Thermalright LCD...")

    let device = USBDevice()

    do {
        try device.open()
    } catch {
        log("[ERROR] \(error)")
        return
    }

    defer { device.close() }

    let info: DeviceInfo
    do {
        info = try LYProtocol.handshake(device: device)
    } catch {
        log("[ERROR] Handshake failed: \(error)")
        return
    }

    if isTest {
        guard let jpeg = makeTestJPEG(width: info.width, height: info.height) else {
            log("[ERROR] Failed to create test image")
            return
        }
        log("[*] JPEG size: \(jpeg.count) bytes")
        cliFrameLoop(device: device, staticJPEG: jpeg)
    } else {
        let renderer = MonitorRenderer()
        renderer.startMetrics()
        Thread.sleep(forTimeInterval: 0.3)

        log("[*] Sending frames (press Ctrl+C to stop)...")
        signal(SIGINT, SIG_DFL)

        var count = 0
        while true {
            guard let image = renderer.render(),
                  let jpeg = JPEGEncoder.encode(image, brightness: brightness, rotate: rotate)
            else {
                Thread.sleep(forTimeInterval: 1)
                continue
            }

            do {
                try LYProtocol.sendFrame(device: device, jpegData: jpeg)
                count += 1
                if count == 1 {
                    log("[OK] Monitor active! ~\(jpeg.count / 1024)KB/frame (Ctrl+C to stop)")
                }
            } catch {
                log("[ERROR] Frame send failed: \(error)")
                break
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
    }
}

private func cliFrameLoop(device: USBDevice, staticJPEG: Data) {
    log("[*] Sending frames (press Ctrl+C to stop)...")
    signal(SIGINT, SIG_DFL)
    var count = 0
    while true {
        do {
            try LYProtocol.sendFrame(device: device, jpegData: staticJPEG)
            count += 1
            if count == 1 { log("[OK] Display active! Looping...") }
        } catch {
            log("[ERROR] Frame send failed: \(error)")
            break
        }
        Thread.sleep(forTimeInterval: 0.5)
    }
}

private func parseFlag(_ args: [String], flag: String) -> Int? {
    guard let idx = args.firstIndex(of: flag), idx + 1 < args.count else { return nil }
    return Int(args[idx + 1])
}

// MARK: - Test Image

func makeTestJPEG(width: Int, height: Int) -> Data? {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil, width: width, height: height,
        bitsPerComponent: 8, bytesPerRow: width * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    let colors = [
        CGColor(red: 0.04, green: 0.05, blue: 0.08, alpha: 1),
        CGColor(red: 0.06, green: 0.07, blue: 0.11, alpha: 1),
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 1]) {
        ctx.drawLinearGradient(gradient,
                               start: CGPoint(x: 0, y: CGFloat(height)),
                               end: CGPoint(x: 0, y: 0), options: [])
    }

    let text = "MacTR — Swift USB Test" as NSString
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 48, weight: .medium),
        .foregroundColor: NSColor.white,
    ]
    let textSize = text.size(withAttributes: attrs)
    let x = (CGFloat(width) - textSize.width) / 2

    ctx.saveGState()
    ctx.translateBy(x: 0, y: CGFloat(height))
    ctx.scaleBy(x: 1, y: -1)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)
    text.draw(at: NSPoint(x: x, y: CGFloat(height) / 2 - textSize.height / 2), withAttributes: attrs)

    let sub = "macOS 26 \u{2022} Swift 6.3 \u{2022} libusb" as NSString
    let subAttrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 24),
        .foregroundColor: NSColor(white: 0.6, alpha: 1),
    ]
    let subSize = sub.size(withAttributes: subAttrs)
    sub.draw(at: NSPoint(x: (CGFloat(width) - subSize.width) / 2,
                         y: CGFloat(height) / 2 + textSize.height / 2 + 10),
             withAttributes: subAttrs)
    NSGraphicsContext.restoreGraphicsState()
    ctx.restoreGState()

    guard let image = ctx.makeImage() else { return nil }
    return JPEGEncoder.encode(image)
}
