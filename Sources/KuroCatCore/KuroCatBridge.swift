// KuroCatBridge.swift — Public Swift 6-safe facade exposing KuroCatCore to FunTR
//
// KuroCatCore is derived from chanke17/KuroCat (MIT License; see Sources/KuroCatCore/LICENSE).
// Compiled in Swift 5 language mode as a separate SwiftPM target so its upstream
// core physics, input engine, and 2.5D CoreGraphics renderer stay unmodified.
//
// @author liuyuxiang

import AppKit
import Carbon
import CoreGraphics
import Foundation

public struct KuroCatSnapshot: Sendable {
    public let totalKeystrokesToday: Int
    public let kpm: Int
    public let activeKeyCount: Int
    public let isSleeping: Bool
    public let isHunting: Bool
    public let isSecureInput: Bool
    public let inputStatusText: String
    public let needsPermission: Bool
    public let coatName: String
    public let eyeName: String
    public let keyboardName: String
}

public final class KuroCatBridge: @unchecked Sendable {
    public static let shared = KuroCatBridge()

    private let lock = NSLock()
    private let physics = CatPhysics()
    private var started = false
    private var lastStepTime: CFTimeInterval = 0

    private init() {
        UserDefaults.standard.set("zh", forKey: "KuroCat.Language")
    }

    /// Starts global keyboard/mouse capture on the main run loop (idempotent).
    public func startIfNeeded() {
        lock.lock()
        if started {
            lock.unlock()
            return
        }
        started = true
        lock.unlock()

        let startWork = {
            InputEngine.shared.start()
        }
        if Thread.isMainThread {
            startWork()
        } else {
            DispatchQueue.main.async(execute: startWork)
        }
    }

    public func stop() {
        lock.lock()
        if !started {
            lock.unlock()
            return
        }
        started = false
        lock.unlock()

        let stopWork = {
            InputEngine.shared.stop()
        }
        if Thread.isMainThread {
            stopWork()
        } else {
            DispatchQueue.main.async(execute: stopWork)
        }
    }

    public func requestPermissionPrompt() {
        let work = {
            InputEngine.shared.requestPermissionsAndOpenSettings()
        }
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    // MARK: - Settings Accessors (persisted in KuroCat UserDefaults keys)

    public static var coatOptions: [String] {
        CatCoatTheme.allCases.map(\.rawValue)
    }

    public static var eyeOptions: [String] {
        EyeColorTheme.allCases.map(\.rawValue)
    }

    public static var keyboardOptions: [String] {
        KeyboardTheme.allCases.map(\.rawValue)
    }

    public var coatThemeRaw: String {
        get { CatSettings.shared.coatTheme.rawValue }
        set {
            if let v = CatCoatTheme(rawValue: newValue) {
                CatSettings.shared.coatTheme = v
                CatSettings.shared.customSkin = ""
                if v == .siamese && CatSettings.shared.eyeTheme == .neonChartreuse {
                    CatSettings.shared.eyeTheme = .siameseBlue
                }
            }
        }
    }

    public var eyeThemeRaw: String {
        get { CatSettings.shared.eyeTheme.rawValue }
        set {
            if let v = EyeColorTheme(rawValue: newValue) {
                CatSettings.shared.eyeTheme = v
            }
        }
    }

    public var keyboardThemeRaw: String {
        get { CatSettings.shared.keyboardTheme.rawValue }
        set {
            if let v = KeyboardTheme(rawValue: newValue) {
                CatSettings.shared.keyboardTheme = v
                CatSettings.shared.customKeyboard = ""
            }
        }
    }

    public var showsKeyboardMarquee: Bool {
        get { CatSettings.shared.keyboardMarquee }
        set { CatSettings.shared.keyboardMarquee = newValue }
    }

    public var autoHeadphonesOnMusic: Bool {
        get { CatSettings.shared.autoHeadphonesOnMusic }
        set { CatSettings.shared.autoHeadphonesOnMusic = newValue }
    }

    /// Steps physics and draws the 360×320 KuroCat canvas into `ctx` inside `targetRect` (aspect-fit).
    public func stepAndDraw(
        in ctx: CGContext,
        targetRect: CGRect,
        demo: Bool,
        reducedMotion: Bool,
        isMusicPlaying: Bool = false
    ) -> KuroCatSnapshot {
        startIfNeeded()

        lock.lock()
        defer { lock.unlock() }

        physics.isMusicPlaying = isMusicPlaying

        let now = CACurrentMediaTime()
        let dt: CGFloat
        if lastStepTime == 0 {
            dt = 1.0 / 30.0
        } else {
            dt = CGFloat(max(1.0 / 120.0, min(0.08, now - lastStepTime)))
        }
        lastStepTime = now

        let screenBounds = NSScreen.main?.frame ?? CGRect(x: 0, y: 0, width: 1920, height: 1080)
        // Virtual window anchored at bottom-center of the main screen so head/eyes track the real cursor naturally.
        let virtualWin = CGRect(
            x: screenBounds.midX - 180,
            y: screenBounds.minY + 40,
            width: 360,
            height: 320
        )

        if demo {
            let phase = Int(now * 5.0)
            let demoKeys: [PhysicalKey] = [.a, .s, .d, .f, .j, .k, .l, .space]
            let pressed: Set<PhysicalKey> = [demoKeys[phase % demoKeys.count]]
            let lookX = CGFloat(sin(now * 1.4)) * 420.0
            let lookY = CGFloat(cos(now * 0.9)) * 220.0
            let scripted = ScriptedFrameInput(
                now: now,
                activeKeys: pressed,
                orderedKeys: Array(pressed),
                mouseScreenPos: CGPoint(x: virtualWin.midX + lookX, y: virtualWin.midY + lookY),
                mouseVelocity: .zero,
                leftMouseDown: false,
                rightMouseDown: false,
                otherMouseDown: false,
                lastMouseMoveTime: now,
                lastMouseClickTime: now - 5.0,
                lastKeyActivityTime: now
            )
            physics.step(dt: reducedMotion ? 0.001 : dt, windowFrameInScreen: virtualWin, scripted: scripted)
        } else {
            physics.step(dt: reducedMotion ? 0.001 : dt, windowFrameInScreen: virtualWin)
        }

        let logical = CatPhysics.canvasSize
        let scale = min(targetRect.width / logical.width, targetRect.height / logical.height)
        let drawW = logical.width * scale
        let drawH = logical.height * scale
        let ox = targetRect.midX - drawW * 0.5
        let oy = targetRect.midY - drawH * 0.5

        ctx.saveGState()
        ctx.translateBy(x: ox, y: oy)
        ctx.scaleBy(x: scale, y: scale)
        CatRenderer.draw(in: ctx, physics: physics, showPermissionPill: false, isPreview: false)
        ctx.restoreGState()

        let input = InputEngine.shared
        let secure = IsSecureEventInputEnabled()
        return KuroCatSnapshot(
            totalKeystrokesToday: input.totalKeystrokesToday,
            kpm: input.currentKPM,
            activeKeyCount: demo ? 1 : input.activeKeys.count,
            isSleeping: physics.sleepiness > 0.5,
            isHunting: physics.huntIntensity.value > 0.45,
            isSecureInput: secure,
            inputStatusText: input.status.localizedDescription,
            needsPermission: input.status.needsAttention,
            coatName: CatSettings.shared.coatTheme.rawValue,
            eyeName: CatSettings.shared.eyeTheme.rawValue,
            keyboardName: CatSettings.shared.keyboardTheme.rawValue
        )
    }
}
