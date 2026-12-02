// BootIntroRenderer.swift — Theme-adaptive startup intro & scene transition renderer (1920x480)
//
// Provides two distinct high-precision startup animations (3.4s):
//   1. Rhodes Island PRTS Neural Link Boot (for Arknights Gallery & System Monitor)
//      - Concentric diamond reticle lock-on, 60-segment tactical scan arc, phosphor telemetry matrix,
//        "RHODES ISLAND // PRTS NEURAL LINK" sweep, and optical aperture reveal.
//   2. Cyber Arcade Self-Test Boot (for AI Arcade Hall)
//      - CRT power-on horizontal scan beam expanding vertically, arcade POST self-test checklist
//        ("VRAM OK / SOUND OK / AI AGENT BUS READY"), glowing neon "FUNTR ARCADE // INSERT COIN"
//        marquee with speed-lines, and scanline shutter reveal.
//
// Also renders a crisp 0.45s horizontal optical/cyber wipe transition when switching scenes.

import AppKit
import CoreGraphics
import Foundation

final class BootIntroRenderer: @unchecked Sendable {

    private func drawLabel(
        _ ctx: CGContext,
        _ text: String,
        at pt: CGPoint,
        size: CGFloat,
        weight: NSFont.Weight,
        color: CGColor,
        centered: Bool = false,
        mono: Bool = false
    ) {
        let font = mono
            ? NSFont.monospacedSystemFont(ofSize: size, weight: weight)
            : NSFont.systemFont(ofSize: size, weight: weight)
        if centered {
            Draw.centeredText(ctx, text, cx: Int(pt.x), y: Int(pt.y), font: font, color: color)
        } else {
            Draw.text(ctx, text, x: Int(pt.x), y: Int(pt.y), font: font, color: color)
        }
    }

    enum Style: Sendable {
        case prtsRhodes
        case cyberArcade
    }

    static let introDuration: TimeInterval = 3.4
    static let transitionDuration: TimeInterval = 0.48

    private var introStartTime: TimeInterval?
    private var introStyle: Style = .prtsRhodes
    private var introTargetTitle: String = ""
    private var introGroupTitle: String = ""

    private var transitionStartTime: TimeInterval?
    private var transitionStyle: Style = .prtsRhodes
    private var transitionTargetTitle: String = ""

    /// Trigger a full startup animation (called on app launch or manual replay).
    func triggerBoot(style: Style, groupTitle: String, targetTitle: String, at time: TimeInterval) {
        introStartTime = time
        introStyle = style
        introGroupTitle = groupTitle
        introTargetTitle = targetTitle
    }

    /// Trigger a short crisp wipe transition between scenes.
    func triggerSceneTransition(style: Style, targetTitle: String, at time: TimeInterval) {
        transitionStartTime = time
        transitionStyle = style
        transitionTargetTitle = targetTitle
    }

    func isIntroActive(at time: TimeInterval) -> Bool {
        guard let start = introStartTime else { return false }
        return (time - start) < Self.introDuration
    }

    /// Draws the boot animation overlay on top of the live scene (fading cleanly into it during the final 0.7s).
    /// Returns `true` if the boot animation is still active and drew over the canvas.
    @discardableResult
    func drawBootOverlay(_ ctx: CGContext, at time: TimeInterval, reducedMotion: Bool) -> Bool {
        guard let start = introStartTime else { return false }
        let elapsed = time - start
        if elapsed < 0 || elapsed >= Self.introDuration || reducedMotion {
            if elapsed >= Self.introDuration || reducedMotion {
                introStartTime = nil
            }
            return false
        }

        let progress = elapsed / Self.introDuration
        switch introStyle {
        case .prtsRhodes:
            drawPRTSBoot(ctx, progress: progress, elapsed: elapsed)
        case .cyberArcade:
            drawArcadeBoot(ctx, progress: progress, elapsed: elapsed)
        }
        return true
    }

    /// Draws the brief scene-switch transition banner/sweep when auto-rotating or manually switching scenes.
    func drawSceneTransitionOverlay(_ ctx: CGContext, at time: TimeInterval, reducedMotion: Bool) {
        guard let start = transitionStartTime else { return }
        let elapsed = time - start
        if elapsed < 0 || elapsed >= Self.transitionDuration || reducedMotion {
            if elapsed >= Self.transitionDuration || reducedMotion {
                transitionStartTime = nil
            }
            return
        }

        let p = CGFloat(elapsed / Self.transitionDuration)
        let w = CGFloat(Layout.width)
        let h = CGFloat(Layout.height)

        // Smooth bell curve alpha for the flash & scan beam
        let beamAlpha = sin(p * .pi)
        let beamX = -140 + (w + 280) * easeInOutCubic(p)

        ctx.saveGState()
        defer { ctx.restoreGState() }

        let accent: (CGFloat, CGFloat, CGFloat) = transitionStyle == .prtsRhodes
            ? (0.18, 0.84, 0.96)   // PRTS Cyan
            : (1.00, 0.24, 0.68)   // Arcade Neon Magenta
        let secondary: (CGFloat, CGFloat, CGFloat) = transitionStyle == .prtsRhodes
            ? (0.98, 0.78, 0.22)   // Rhodes Gold
            : (0.20, 0.95, 0.88)   // Cyber Cyan

        // Diagonal optical light-sweep
        let sweepRect = CGRect(x: beamX - 110, y: 0, width: 220, height: h)
        let cs = CGColorSpaceCreateDeviceRGB()
        let colors: [CGColor] = [
            CGColor(red: accent.0, green: accent.1, blue: accent.2, alpha: 0.0),
            CGColor(red: accent.0, green: accent.1, blue: accent.2, alpha: 0.48 * beamAlpha),
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.85 * beamAlpha),
            CGColor(red: secondary.0, green: secondary.1, blue: secondary.2, alpha: 0.36 * beamAlpha),
            CGColor(red: secondary.0, green: secondary.1, blue: secondary.2, alpha: 0.0),
        ]
        if let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: [0, 0.36, 0.5, 0.66, 1]) {
            ctx.saveGState()
            ctx.clip(to: sweepRect)
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: sweepRect.minX, y: 0),
                end: CGPoint(x: sweepRect.maxX, y: 0),
                options: []
            )
            ctx.restoreGState()
        }

        // Crisp center pill announcing the new scene
        let pillW: CGFloat = 420
        let pillH: CGFloat = 54
        let pillRect = CGRect(x: (w - pillW) / 2, y: (h - pillH) / 2, width: pillW, height: pillH)
        let pillAlpha = min(1.0, beamAlpha * 1.45)

        ctx.setAlpha(pillAlpha)
        let pillPath = CGPath(roundedRect: pillRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
        ctx.addPath(pillPath)
        ctx.setFillColor(red: 0.04, green: 0.06, blue: 0.10, alpha: 0.90)
        ctx.fillPath()

        ctx.addPath(pillPath)
        ctx.setStrokeColor(red: accent.0, green: accent.1, blue: accent.2, alpha: 0.92)
        ctx.setLineWidth(2.0)
        ctx.strokePath()

        let tag = transitionStyle == .prtsRhodes ? "PRTS // SCENE SHIFT" : "ARCADE // STAGE LOAD"
        drawLabel(
            ctx,
            tag,
            at: CGPoint(x: pillRect.midX, y: pillRect.minY + 8),
            size: 11,
            weight: .bold,
            color: CGColor(red: secondary.0, green: secondary.1, blue: secondary.2, alpha: 0.95),
            centered: true,
            mono: true
        )
        drawLabel(
            ctx,
            transitionTargetTitle,
            at: CGPoint(x: pillRect.midX, y: pillRect.minY + 24),
            size: 20,
            weight: .heavy,
            color: CGColor(red: 0.97, green: 0.98, blue: 1.0, alpha: 1.0),
            centered: true
        )
    }

    // MARK: - 1. Rhodes Island PRTS Neural Link Boot (3.4s)

    private func drawPRTSBoot(_ ctx: CGContext, progress: Double, elapsed: Double) {
        let w = CGFloat(Layout.width)
        let h = CGFloat(Layout.height)
        let cx = w / 2
        let cy = h / 2

        // Phase timings:
        // 0.00 -> 0.18 : Horizon optical line expands across 1920px
        // 0.18 -> 0.78 : PRTS tactical neural grid, diamond reticle, telemetry boot log, progress bar
        // 0.78 -> 1.00 : Horizontal iris shutter split reveals live scene beneath
        let revealP = CGFloat(max(0.0, min(1.0, (progress - 0.78) / 0.22)))
        let easedReveal = easeInOutCubic(revealP)
        let overlayAlpha = 1.0 - easedReveal

        ctx.saveGState()
        defer { ctx.restoreGState() }

        // Split-shutter top & bottom opaque matte curtains during reveal
        let curtainH = (h / 2) * (1.0 - easedReveal)
        if curtainH > 0.5 {
            // Deep PRTS obsidian canvas
            ctx.setFillColor(red: 0.035, green: 0.045, blue: 0.065, alpha: 0.985)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: curtainH + 1))
            ctx.fill(CGRect(x: 0, y: h - curtainH - 1, width: w, height: curtainH + 2))

            // Bright cyan seam lines along the parting shutters
            ctx.setFillColor(red: 0.18, green: 0.86, blue: 0.98, alpha: 0.85 * overlayAlpha)
            ctx.fill(CGRect(x: 0, y: curtainH - 1.5, width: w, height: 2.0))
            ctx.fill(CGRect(x: 0, y: h - curtainH - 0.5, width: w, height: 2.0))
        }

        if overlayAlpha <= 0.01 { return }
        ctx.setAlpha(overlayAlpha)

        // Subtle tactical blueprint grid
        ctx.setStrokeColor(red: 0.18, green: 0.78, blue: 0.95, alpha: 0.07)
        ctx.setLineWidth(1.0)
        for gx in stride(from: CGFloat(0), through: w, by: 60) {
            ctx.move(to: CGPoint(x: gx, y: 0))
            ctx.addLine(to: CGPoint(x: gx, y: h))
        }
        for gy in stride(from: CGFloat(0), through: h, by: 60) {
            ctx.move(to: CGPoint(x: 0, y: gy))
            ctx.addLine(to: CGPoint(x: w, y: gy))
        }
        ctx.strokePath()

        // Phase 1: Expanding center optical beam
        let beamP = CGFloat(min(1.0, progress / 0.22))
        let beamHalfW = (w * 0.48) * easeOutExpo(beamP)
        ctx.setStrokeColor(red: 0.22, green: 0.88, blue: 1.0, alpha: 0.55)
        ctx.setLineWidth(1.5)
        ctx.move(to: CGPoint(x: cx - beamHalfW, y: cy))
        ctx.addLine(to: CGPoint(x: cx + beamHalfW, y: cy))
        ctx.strokePath()

        // Left & right tactical bracket frames
        let bracketAlpha = CGFloat(max(0.0, min(1.0, (progress - 0.10) / 0.18)))
        if bracketAlpha > 0 {
            ctx.saveGState()
            ctx.setStrokeColor(red: 0.96, green: 0.78, blue: 0.20, alpha: 0.72 * bracketAlpha)
            ctx.setLineWidth(2.5)
            let padX: CGFloat = 68
            let padY: CGFloat = 46
            let corner: CGFloat = 34
            // Top-Left
            ctx.move(to: CGPoint(x: padX, y: padY + corner))
            ctx.addLine(to: CGPoint(x: padX, y: padY))
            ctx.addLine(to: CGPoint(x: padX + corner, y: padY))
            // Top-Right
            ctx.move(to: CGPoint(x: w - padX - corner, y: padY))
            ctx.addLine(to: CGPoint(x: w - padX, y: padY))
            ctx.addLine(to: CGPoint(x: w - padX, y: padY + corner))
            // Bottom-Left
            ctx.move(to: CGPoint(x: padX, y: h - padY - corner))
            ctx.addLine(to: CGPoint(x: padX, y: h - padY))
            ctx.addLine(to: CGPoint(x: padX + corner, y: h - padY))
            // Bottom-Right
            ctx.move(to: CGPoint(x: w - padX - corner, y: h - padY))
            ctx.addLine(to: CGPoint(x: w - padX, y: h - padY))
            ctx.addLine(to: CGPoint(x: w - padX, y: h - padY - corner))
            ctx.strokePath()
            ctx.restoreGState()
        }

        // Center PRTS Rotating Tactical Reticle & Rhodes Diamond Emblem
        let emblemP = CGFloat(max(0.0, min(1.0, (progress - 0.08) / 0.28)))
        let emblemScale = 0.65 + 0.35 * easeOutBack(emblemP)
        let emblemX: CGFloat = 410
        let emblemY: CGFloat = cy

        ctx.saveGState()
        ctx.translateBy(x: emblemX, y: emblemY)
        ctx.scaleBy(x: emblemScale, y: emblemScale)

        // Outer dashed telemetry ring
        ctx.saveGState()
        ctx.rotate(by: CGFloat(elapsed * 0.65))
        ctx.setStrokeColor(red: 0.20, green: 0.86, blue: 0.98, alpha: 0.42)
        ctx.setLineWidth(2.0)
        ctx.setLineDash(phase: 0, lengths: [16, 10])
        ctx.addArc(center: .zero, radius: 132, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()

        // Inner counter-rotating gold arc
        ctx.saveGState()
        ctx.rotate(by: CGFloat(-elapsed * 1.15))
        ctx.setStrokeColor(red: 0.98, green: 0.78, blue: 0.20, alpha: 0.80)
        ctx.setLineWidth(3.0)
        ctx.addArc(center: .zero, radius: 106, startAngle: 0, endAngle: .pi * 1.35, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()

        // Rhodes Island iconic layered diamond emblem
        let diamondR: CGFloat = 74
        let dPath = CGMutablePath()
        dPath.move(to: CGPoint(x: 0, y: -diamondR))
        dPath.addLine(to: CGPoint(x: diamondR, y: 0))
        dPath.addLine(to: CGPoint(x: 0, y: diamondR))
        dPath.addLine(to: CGPoint(x: -diamondR, y: 0))
        dPath.closeSubpath()

        ctx.addPath(dPath)
        ctx.setFillColor(red: 0.08, green: 0.16, blue: 0.24, alpha: 0.85)
        ctx.fillPath()
        ctx.addPath(dPath)
        ctx.setStrokeColor(red: 0.25, green: 0.90, blue: 1.0, alpha: 0.95)
        ctx.setLineWidth(2.5)
        ctx.strokePath()

        // Inner small diamond
        let innerR: CGFloat = 34
        let iPath = CGMutablePath()
        iPath.move(to: CGPoint(x: 0, y: -innerR))
        iPath.addLine(to: CGPoint(x: innerR, y: 0))
        iPath.addLine(to: CGPoint(x: 0, y: innerR))
        iPath.addLine(to: CGPoint(x: -innerR, y: 0))
        iPath.closeSubpath()
        ctx.addPath(iPath)
        ctx.setFillColor(red: 0.98, green: 0.78, blue: 0.22, alpha: 0.92)
        ctx.fillPath()

        ctx.restoreGState()

        // Right-of-center PRTS Title & Telemetry Block
        let textX: CGFloat = 620
        let titleAlpha = CGFloat(max(0.0, min(1.0, (progress - 0.14) / 0.20)))
        if titleAlpha > 0 {
            ctx.saveGState()
            ctx.setAlpha(overlayAlpha * titleAlpha)

            drawLabel(
                ctx,
                "PRTS NEURAL LINK // RHODES ISLAND TERMINAL v2.0",
                at: CGPoint(x: textX, y: 112),
                size: 16,
                weight: .bold,
                color: CGColor(red: 0.22, green: 0.88, blue: 1.0, alpha: 0.92),
                mono: true
            )

            drawLabel(
                ctx,
                "FUNTR DISPLAY ENGINE",
                at: CGPoint(x: textX, y: 142),
                size: 56,
                weight: .black,
                color: CGColor(red: 0.96, green: 0.98, blue: 1.0, alpha: 1.0)
            )

            // Subtitle badge: Group + Target Scene
            let subText = "COLLECTION: \(introGroupTitle)   ▸   STAGE: \(introTargetTitle)"
            drawLabel(
                ctx,
                subText,
                at: CGPoint(x: textX, y: 214),
                size: 20,
                weight: .semibold,
                color: CGColor(red: 0.98, green: 0.80, blue: 0.24, alpha: 0.96)
            )

            // Segmented diagnostic progress bar
            let barX = textX
            let barY: CGFloat = 266
            let barW: CGFloat = 860
            let barH: CGFloat = 14
            let loadFrac = CGFloat(min(1.0, max(0.0, (progress - 0.12) / 0.62)))

            ctx.setFillColor(red: 0.10, green: 0.16, blue: 0.24, alpha: 0.9)
            ctx.fill(CGRect(x: barX, y: barY, width: barW, height: barH))

            let fillW = barW * easeOutCubic(loadFrac)
            ctx.setFillColor(red: 0.20, green: 0.88, blue: 1.0, alpha: 0.95)
            ctx.fill(CGRect(x: barX, y: barY, width: fillW, height: barH))

            // Percentage readout
            let pct = Int(round(loadFrac * 100))
            drawLabel(
                ctx,
                String(format: "SYNC %03d%%", pct),
                at: CGPoint(x: barX + barW + 18, y: barY - 3),
                size: 16,
                weight: .bold,
                color: CGColor(red: 0.94, green: 0.98, blue: 1.0, alpha: 0.95),
                mono: true
            )

            // Live PRTS diagnostic checklist appearing sequentially
            let logs: [(Double, String)] = [
                (0.18, "[OK] LY-BULK USB-C DISPLAY LINK 1920x480 @ 15FPS ESTABLISHED"),
                (0.32, "[OK] PRTS NATIVE ASSET CACHE & COLOR CALIBRATION MATRIX LOADED"),
                (0.46, "[OK] NEURAL AUTHENTICATION VERIFIED — WELCOME BACK, DOCTOR"),
                (0.60, "[READY] ENGAGING DISPLAY PIPELINE -> \(introTargetTitle)")
            ]
            for (idx, item) in logs.enumerated() where progress >= item.0 {
                let y = 304 + CGFloat(idx) * 26
                let isLast = idx == logs.count - 1
                let col = isLast
                    ? CGColor(red: 0.98, green: 0.80, blue: 0.24, alpha: 0.95)
                    : CGColor(red: 0.62, green: 0.82, blue: 0.90, alpha: 0.86)
                drawLabel(ctx, item.1, at: CGPoint(x: textX, y: y), size: 14, weight: .medium, color: col, mono: true)
            }

            ctx.restoreGState()
        }
    }

    // MARK: - 2. Cyber Arcade Self-Test Boot (3.4s)

    private func drawArcadeBoot(_ ctx: CGContext, progress: Double, elapsed: Double) {
        let w = CGFloat(Layout.width)
        let h = CGFloat(Layout.height)
        let cx = w / 2
        let cy = h / 2

        let revealP = CGFloat(max(0.0, min(1.0, (progress - 0.78) / 0.22)))
        let easedReveal = easeInOutCubic(revealP)
        let overlayAlpha = 1.0 - easedReveal

        ctx.saveGState()
        defer { ctx.restoreGState() }

        // Background fades out smoothly at the end with neon flash
        ctx.setFillColor(red: 0.05, green: 0.02, blue: 0.09, alpha: 0.98 * overlayAlpha)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))

        if overlayAlpha <= 0.01 { return }
        ctx.setAlpha(overlayAlpha)

        // CRT horizontal warm-up line (0.0 -> 0.16)
        if progress < 0.16 {
            let p = CGFloat(progress / 0.16)
            let lineW = w * easeOutExpo(p)
            let lineH = 4 + 34 * p
            ctx.setFillColor(red: 0.20, green: 0.96, blue: 0.92, alpha: 0.95)
            ctx.fill(CGRect(x: cx - lineW / 2, y: cy - lineH / 2, width: lineW, height: lineH))
            ctx.setFillColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.95)
            ctx.fill(CGRect(x: cx - lineW / 2, y: cy - 2, width: lineW, height: 4))
            return
        }

        // Retro perspective neon grid at bottom
        ctx.saveGState()
        ctx.setStrokeColor(red: 0.98, green: 0.18, blue: 0.65, alpha: 0.22)
        ctx.setLineWidth(1.2)
        let horizonY: CGFloat = 335
        for i in 0...5 {
            let frac = CGFloat(i) / 5.0
            let gy = horizonY + frac * frac * (h - horizonY)
            ctx.move(to: CGPoint(x: 0, y: gy))
            ctx.addLine(to: CGPoint(x: w, y: gy))
        }
        for i in -12...12 {
            let topX = cx + CGFloat(i) * 72
            let botX = cx + CGFloat(i) * 210
            ctx.move(to: CGPoint(x: topX, y: horizonY))
            ctx.addLine(to: CGPoint(x: botX, y: h))
        }
        ctx.strokePath()
        ctx.restoreGState()

        // Diagonal arcade racing stripes on left & right edges
        ctx.saveGState()
        for side in [-1.0, 1.0] {
            let baseX = side < 0 ? CGFloat(90) : (w - 90)
            for idx in 0..<3 {
                let offset = CGFloat(idx) * 28 * CGFloat(side)
                let col: CGColor = idx == 0
                    ? CGColor(red: 1.0, green: 0.22, blue: 0.64, alpha: 0.85)
                    : (idx == 1
                        ? CGColor(red: 0.16, green: 0.95, blue: 0.92, alpha: 0.85)
                        : CGColor(red: 1.0, green: 0.84, blue: 0.18, alpha: 0.85))
                ctx.setFillColor(col)
                let p = CGMutablePath()
                p.move(to: CGPoint(x: baseX + offset, y: 40))
                p.addLine(to: CGPoint(x: baseX + offset + 14, y: 40))
                p.addLine(to: CGPoint(x: baseX + offset - 36, y: 440))
                p.addLine(to: CGPoint(x: baseX + offset - 50, y: 440))
                p.closeSubpath()
                ctx.addPath(p)
                ctx.fillPath()
            }
        }
        ctx.restoreGState()

        // Main Neon Marquee Logo
        let popP = CGFloat(min(1.0, max(0.0, (progress - 0.16) / 0.24)))
        let popScale = 0.72 + 0.28 * easeOutBack(popP)

        ctx.saveGState()
        ctx.translateBy(x: cx, y: 150)
        ctx.scaleBy(x: popScale, y: popScale)

        // Glowing neon shadow text
        drawLabel(
            ctx,
            "FUNTR // AI ARCADE HALL",
            at: CGPoint(x: 4, y: -36),
            size: 64,
            weight: .black,
            color: CGColor(red: 1.0, green: 0.18, blue: 0.62, alpha: 0.62),
            centered: true
        )
        drawLabel(
            ctx,
            "FUNTR // AI ARCADE HALL",
            at: CGPoint(x: -3, y: -40),
            size: 64,
            weight: .black,
            color: CGColor(red: 0.16, green: 0.96, blue: 0.94, alpha: 0.62),
            centered: true
        )
        drawLabel(
            ctx,
            "FUNTR // AI ARCADE HALL",
            at: CGPoint(x: 0, y: -38),
            size: 64,
            weight: .black,
            color: CGColor(red: 1.0, green: 0.98, blue: 0.96, alpha: 1.0),
            centered: true
        )
        ctx.restoreGState()

        // Arcade POST Self-Test Badges
        let checks: [(Double, String, Bool)] = [
            (0.24, "ROM CHECK ... PASS", true),
            (0.36, "CLAUDE / CODEX AGENT BUS ... ONLINE", true),
            (0.48, "10 ARCADE CABINETS ... READY", true),
            (0.60, "LOADING CABINET -> \(introTargetTitle)", false)
        ]

        let panelW: CGFloat = 880
        let panelRect = CGRect(x: cx - panelW / 2, y: 222, width: panelW, height: 146)
        let panelPath = CGPath(roundedRect: panelRect, cornerWidth: 12, cornerHeight: 12, transform: nil)
        ctx.addPath(panelPath)
        ctx.setFillColor(red: 0.08, green: 0.05, blue: 0.15, alpha: 0.88)
        ctx.fillPath()
        ctx.addPath(panelPath)
        ctx.setStrokeColor(red: 0.20, green: 0.96, blue: 0.92, alpha: 0.78)
        ctx.setLineWidth(2.0)
        ctx.strokePath()

        for (idx, item) in checks.enumerated() where progress >= item.0 {
            let y = panelRect.minY + 18 + CGFloat(idx) * 29
            let col = item.2
                ? CGColor(red: 0.34, green: 1.0, blue: 0.62, alpha: 0.96)
                : CGColor(red: 1.0, green: 0.84, blue: 0.20, alpha: 1.0)
            drawLabel(
                ctx,
                item.1,
                at: CGPoint(x: panelRect.minX + 32, y: y),
                size: 17,
                weight: .bold,
                color: col,
                mono: true
            )
        }

        // Blinking INSERT COIN / PRESS START footer
        let blink = Int(elapsed * 5.0) % 2 == 0
        if blink && progress >= 0.40 {
            drawLabel(
                ctx,
                "★  CREDIT 99  •  AI TOOL CALLS DRIVE THE STAGE  •  START!  ★",
                at: CGPoint(x: cx, y: 396),
                size: 20,
                weight: .heavy,
                color: CGColor(red: 1.0, green: 0.86, blue: 0.22, alpha: 0.98),
                centered: true,
                mono: true
            )
        }

        // Subtle CRT scanlines
        ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 0.16)
        for sy in stride(from: CGFloat(0), to: h, by: 4) {
            ctx.fill(CGRect(x: 0, y: sy, width: w, height: 1.5))
        }
    }

    // MARK: - Easing Helpers

    private func easeOutExpo(_ t: CGFloat) -> CGFloat {
        t >= 1 ? 1 : 1 - pow(2, -10 * t)
    }

    private func easeOutCubic(_ t: CGFloat) -> CGFloat {
        1 - pow(1 - t, 3)
    }

    private func easeInOutCubic(_ t: CGFloat) -> CGFloat {
        t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }

    private func easeOutBack(_ t: CGFloat) -> CGFloat {
        let c1: CGFloat = 1.70158
        let c3 = c1 + 1
        return 1 + c3 * pow(t - 1, 3) + c1 * pow(t - 1, 2)
    }
}
