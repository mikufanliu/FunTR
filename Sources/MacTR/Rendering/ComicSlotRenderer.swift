// ComicSlotRenderer.swift — High-Detail American Comic / Cel-Shaded Cyberpunk Slot Machine
//
// Dedicated 1920 × 480 full-screen slot machine scene combining:
//   1. Hand-painted Borderlands / Hi-Fi Rush style cel-shaded heavy arcade cabinet assets (`ComicSlotAsset`)
//   2. Strictly 1:1 physical vertical film-strip reel scrolling (bottom of upper card -> metal splice bar -> top of lower card, zero overlap)
//   3. All 9 AI Crew Pass heroines (excluding Jensen) + multi-tier Combo paytable + live tri-agent plasma reactor

import AppKit
import CoreGraphics
import Foundation

final class ComicSlotRenderer {
    private var backdrop: CGImage?

    private let bgDeep     = CGColor(red: 0.045, green: 0.035, blue: 0.095, alpha: 1)
    private let bgMid      = CGColor(red: 0.105, green: 0.065, blue: 0.195, alpha: 1)
    private let inkBlack   = CGColor(red: 0.035, green: 0.030, blue: 0.055, alpha: 1)
    private let panelDark  = CGColor(red: 0.080, green: 0.070, blue: 0.135, alpha: 1)
    private let comicWhite = CGColor(red: 0.990, green: 0.980, blue: 0.940, alpha: 1)
    private let popYellow  = CGColor(red: 1.000, green: 0.850, blue: 0.120, alpha: 1)
    private let popPink    = CGColor(red: 1.000, green: 0.160, blue: 0.540, alpha: 1)
    private let popCyan    = CGColor(red: 0.060, green: 0.920, blue: 0.980, alpha: 1)
    private let popOrange  = CGColor(red: 1.000, green: 0.460, blue: 0.120, alpha: 1)
    private let popPurple  = CGColor(red: 0.620, green: 0.280, blue: 0.980, alpha: 1)
    private let brassGold  = CGColor(red: 0.880, green: 0.660, blue: 0.220, alpha: 1)
    private let brassDark  = CGColor(red: 0.440, green: 0.290, blue: 0.085, alpha: 1)
    private let brassRim   = CGColor(red: 0.980, green: 0.840, blue: 0.420, alpha: 1)
    private let gunmetalHi = CGColor(red: 0.165, green: 0.145, blue: 0.235, alpha: 0.95)
    private let gunmetalLo = CGColor(red: 0.065, green: 0.055, blue: 0.105, alpha: 0.97)

    private func agentColor(_ kind: AgentKind) -> CGColor {
        switch kind {
        case .gemini: popPink
        case .codex:  popCyan
        case .claude: popOrange
        }
    }

    func draw(_ ctx: CGContext, entries agents: [AgentEntry], scene: AgentStageScene,
              demo: Bool, reducedMotion: Bool) {
        let state = scene.state
        let motion = scene.motion
        let t = state.animationTime
        let release = state.phase == .erupting
        let working = agents.contains { $0.isWorking }
        let pressure = release ? max(0, 1 - state.phaseTime / AgentStageState.eruptionDuration)
            : state.phase == .cooling ? 0 : Double(state.energy) / Double(AgentStageState.threshold)

        drawBackdrop(ctx)

        let shakeAmp: Double = reducedMotion ? 0 : (release ? 2.2 : (state.phase == .critical ? 1.2 : (working ? 0.45 : 0)))
        let sx = sin(t * 67) * shakeAmp
        let sy = cos(t * 53) * shakeAmp * 0.8

        ctx.saveGState()
        ctx.translateBy(x: sx, y: sy)

        drawLeftReactorCabinet(ctx, state: state, agents: agents, time: t, pressure: pressure, release: release, reducedMotion: reducedMotion)
        drawCenterArcadeSlotCabinet(ctx, state: state, motion: motion, time: t, pressure: pressure, release: release, reducedMotion: reducedMotion)
        drawRightTurbineAndLeverCabinet(ctx, state: state, motion: motion, time: t, working: working, pressure: pressure, release: release, reducedMotion: reducedMotion)

        ctx.restoreGState()

        if demo {
            comicBadge(ctx, CGRect(x: 1718, y: 446, width: 184, height: 24),
                       text: "DEMO · 模拟抽卡演出", fillCol: inkBlack, borderCol: popYellow, textCol: popYellow, size: 11)
        }
    }

    // MARK: - Cached Comic Speed-Line & Halftone Stage Backdrop

    private func drawBackdrop(_ ctx: CGContext) {
        if backdrop == nil, let bg = CGContext(data: nil, width: 1920, height: 480, bitsPerComponent: 8,
                                               bytesPerRow: 7680, space: CGColorSpaceCreateDeviceRGB(),
                                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            bg.translateBy(x: 0, y: 480); bg.scaleBy(x: 1, y: -1)
            gradient(bg, CGRect(x: 0, y: 0, width: 1920, height: 480), colors: [bgMid, bgDeep])

            let center = CGPoint(x: 960, y: 240)
            for i in 0..<72 {
                let a = Double(i) * .pi * 2 / 72
                let r1 = (i % 3 == 0) ? 320.0 : 460.0
                let r2 = 1120.0
                let p1 = CGPoint(x: center.x + cos(a) * r1, y: center.y + sin(a) * r1)
                let p2 = CGPoint(x: center.x + cos(a + 0.012) * r2, y: center.y + sin(a + 0.012) * r2)
                let p3 = CGPoint(x: center.x + cos(a - 0.012) * r2, y: center.y + sin(a - 0.012) * r2)
                let wedge = CGMutablePath()
                wedge.addLines(between: [p1, p2, p3])
                wedge.closeSubpath()
                bg.setFillColor((i % 2 == 0 ? popCyan : popPink).copy(alpha: 0.05)!)
                bg.addPath(wedge); bg.fillPath()
            }

            for gx in stride(from: 14, to: 1910, by: 20) {
                for gy in stride(from: 14, to: 470, by: 20) {
                    let dx = abs(Double(gx) - 960) / 960
                    let dy = abs(Double(gy) - 240) / 240
                    let edgeDist = max(dx, dy)
                    guard edgeDist > 0.60 else { continue }
                    let r = CGFloat((edgeDist - 0.60) * 7.0)
                    let col = (gx + gy) % 40 == 0 ? popPink : popCyan
                    circle(bg, CGPoint(x: CGFloat(gx), y: CGFloat(gy)), r, col.copy(alpha: 0.15)!)
                }
            }

            stroke(bg, CGRect(x: 4, y: 4, width: 1912, height: 472), radius: 10, color: inkBlack, width: 6)
            stroke(bg, CGRect(x: 6, y: 6, width: 1908, height: 468), radius: 9, color: brassGold.copy(alpha: 0.65)!, width: 2)
            backdrop = bg.makeImage()
        }
        if let backdrop {
            ctx.saveGState(); ctx.translateBy(x: 0, y: 480); ctx.scaleBy(x: 1, y: -1)
            ctx.draw(backdrop, in: CGRect(x: 0, y: 0, width: 1920, height: 480)); ctx.restoreGState()
        }
    }

    // MARK: - Left Cabinet: Hand-Painted Cel-Shaded Plasma Reactor + Live Tri-Agent Fluid + Paytable (x: 12..388)

    private func drawLeftReactorCabinet(_ ctx: CGContext, state: AgentStageState, agents: [AgentEntry],
                                        time: Double, pressure: Double, release: Bool, reducedMotion: Bool) {
        let cabRect = CGRect(x: 12, y: 10, width: 376, height: 460)

        // 1. Live Tri-Color Agent Fluid rendered behind the semi-transparent glass chamber of `leftReactor`
        // In `leftReactor` (376 × 460), the glass plasma cylinder sits at local x = 52..168, y = 78..382
        let tubeRect = CGRect(x: cabRect.minX + 52, y: cabRect.minY + 78, width: 116, height: 304)
        fill(ctx, tubeRect, radius: 12, color: inkBlack)

        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: tubeRect, cornerWidth: 10, cornerHeight: 10, transform: nil))
        ctx.clip()
        let innerH = Double(tubeRect.height)
        let totalH = max(0.08, state.fill) * innerH
        let topY = Double(tubeRect.maxY) - totalH + (reducedMotion ? 0 : sin(time * 7) * 2.5)
        let sources = state.energySources
        if !sources.isEmpty {
            let gCount = Double(sources.filter { $0 == .gemini }.count)
            let xCount = Double(sources.filter { $0 == .codex }.count)
            let cCount = Double(sources.filter { $0 == .claude }.count)
            let sum = max(1, gCount + xCount + cCount)
            var curY = Double(tubeRect.maxY)
            for (cnt, col) in [(cCount, popOrange), (xCount, popCyan), (gCount, popPink)] where cnt > 0 {
                let h = totalH * (cnt / sum)
                let nextY = max(topY, curY - h)
                fill(ctx, CGRect(x: Double(tubeRect.minX), y: nextY, width: Double(tubeRect.width), height: curY - nextY + 2),
                     radius: 0, color: col.copy(alpha: 0.92)!)
                line(ctx, tubeRect.minX, CGFloat(nextY), tubeRect.maxX, CGFloat(nextY), comicWhite, 2.4)
                curY = nextY
            }
        } else {
            let col = release ? popYellow : popCyan
            fill(ctx, CGRect(x: Double(tubeRect.minX), y: topY, width: Double(tubeRect.width), height: Double(tubeRect.maxY) - topY),
                 radius: 0, color: col.copy(alpha: 0.75)!)
        }
        if !reducedMotion {
            for b in 0..<12 {
                let u = (time * (0.85 + Double(b % 3) * 0.28) + Double(b) * 0.13).truncatingRemainder(dividingBy: 1.0)
                let by = Double(tubeRect.maxY) - u * totalH
                let bx = Double(tubeRect.minX + 14) + Double((b * 17) % 86) + sin(time * 6 + Double(b)) * 4
                circle(ctx, CGPoint(x: bx, y: by), 3.6, comicWhite.copy(alpha: 0.90)!)
            }
        }
        ctx.restoreGState()

        // 2. Composite the hand-painted cel-shaded `leftReactor` cabinet asset over the live fluid!
        drawCGImage(ctx, ComicSlotAsset.leftReactor, in: cabRect)

        // 3. Dynamic Analog Gauge Needles & Glowing Tubes on the Right Half of the Left Cabinet
        // Top purple gauge in asset is around local (253, 94), bottom-mid gauge is around local (208, 282)
        let g1 = CGPoint(x: cabRect.minX + 253, y: cabRect.minY + 94)
        let a1 = 2.2 + pressure * 4.2 + (reducedMotion ? 0 : sin(time * 14) * 0.08)
        line(ctx, g1.x, g1.y, g1.x + cos(a1) * 18, g1.y + sin(a1) * 18, popYellow, 2.6)
        circle(ctx, g1, 3.5, comicWhite)

        let g2 = CGPoint(x: cabRect.minX + 208, y: cabRect.minY + 282)
        let a2 = 2.4 + (release ? 1.0 : pressure) * 4.0
        line(ctx, g2.x, g2.y, g2.x + cos(a2) * 15, g2.y + sin(a2) * 15, popPink, 2.4)
        circle(ctx, g2, 3.0, inkBlack)

        // 4. Crisp Comic HUD Overlays on the Reactor Cabinet: Top Energy Readout + Bottom Combo Paytable
        let val = release || state.phase == .cooling ? 20 : state.energy
        let lastTool = state.lastToolCategory.label
        comicBadge(ctx, CGRect(x: cabRect.minX + 18, y: cabRect.minY + 14, width: 340, height: 34),
                   text: release ? "🔥 算力沸腾 · 20/20 极限摇奖!" : String(format: "🧪 算力反应釜 · [%@] 注入 %02d/20", lastTool, val),
                   fillCol: release ? popYellow : inkBlack.copy(alpha: 0.92)!,
                   borderCol: release ? inkBlack : popCyan,
                   textCol: release ? inkBlack : popYellow, size: 13.0)

        // 20-step mini energy progress bar right below header
        let barBg = CGRect(x: cabRect.minX + 22, y: cabRect.minY + 52, width: 332, height: 14)
        fill(ctx, barBg, radius: 4, color: inkBlack.copy(alpha: 0.90)!)
        stroke(ctx, barBg, radius: 4, color: inkBlack, width: 2.5)
        for k in 0..<20 {
            let lit = k < val
            let src = k < sources.count ? sources[k] : state.lastPulseKind
            let seg = CGRect(x: barBg.minX + 3 + CGFloat(k) * 16.3, y: barBg.minY + 2.5, width: 14.2, height: 9)
            fill(ctx, seg, radius: 2, color: lit ? (release ? popYellow : agentColor(src)) : panelDark)
        }

        // Agent Color Legend Pills (GEMINI / CODEX / CLAUDE)
        for (idx, item) in [("GEMINI", popPink), ("CODEX", popCyan), ("CLAUDE", popOrange)].enumerated() {
            let lx = cabRect.minX + 20 + CGFloat(idx * 114)
            comicBadge(ctx, CGRect(x: lx, y: cabRect.minY + 356, width: 108, height: 22),
                       text: item.0, fillCol: item.1, borderCol: inkBlack, textCol: inkBlack, size: 10.5)
        }

        // Bottom Combo Paytable Plaque
        let payRect = CGRect(x: cabRect.minX + 16, y: cabRect.minY + 384, width: 344, height: 66)
        comicBadge(ctx, payRect, text: "", fillCol: inkBlack.copy(alpha: 0.92)!, borderCol: popYellow, textCol: comicWhite, size: 10)
        Draw.text(ctx, "777× 三连大满贯   500× AI御三家(GM+CL+GPT)", x: Int(payRect.minX + 10), y: Int(payRect.minY + 7),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .bold), color: popYellow)
        Draw.text(ctx, "300× 国产之光     200× 双子同心(任意成对)", x: Int(payRect.minX + 10), y: Int(payRect.minY + 26),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .bold), color: popCyan)
        Draw.text(ctx, "100× 满员协同     9 位 AI 同事全员入驻滚轴!", x: Int(payRect.minX + 10), y: Int(payRect.minY + 45),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .bold), color: comicWhite)
    }

    // MARK: - Center Stage: High-Detail Cel-Shaded Slot Machine Frame + True Vertical Film-Strip Reels (x: 400..1520)

    private func drawCenterArcadeSlotCabinet(_ ctx: CGContext, state: AgentStageState, motion: AgentStageMotion,
                                             time: Double, pressure: Double, release: Bool, reducedMotion: Bool) {
        let stageRect = CGRect(x: 400, y: 10, width: 1120, height: 460)
        let combo = state.activeCombo
        let superWin = combo.isSuper && (release || state.phase == .cooling)

        // Exact transparent window rects in `ComicSlotAsset.centerFrame` (1120 × 460):
        //   Window 0: local x = 120..372 (w = 252), y = 82..406 (h = 324)
        //   Window 1: local x = 422..696 (w = 274), y = 82..406 (h = 324)
        //   Window 2: local x = 738..1005 (w = 267), y = 82..406 (h = 324)
        let winLocalRects: [CGRect] = [
            CGRect(x: 118, y: 80, width: 256, height: 328),
            CGRect(x: 420, y: 80, width: 278, height: 328),
            CGRect(x: 736, y: 80, width: 271, height: 328)
        ]

        let labels = AgentToolCategory.allCases.map(\.label)
        let faceCount = CrewPassAsset.cards.count // All 9 heroines!

        // 1. Draw the 3 Reel Film-Strips FIRST (inside the 3 window openings), THEN composite the ornate
        //    hand-painted `ComicSlotAsset.centerFrame` on top so the gold/neon/riveted bezels naturally frame the reels!
        for i in 0..<3 {
            let wLocal = winLocalRects[i]
            let reelRect = wLocal.offsetBy(dx: stageRect.minX, dy: stageRect.minY)
            let cx = reelRect.midX
            let cy = reelRect.midY
            let rw = reelRect.width
            let rh = reelRect.height
            let locked = motion.stopped[i] && (release || state.phase == .cooling)

            ctx.saveGState()
            ctx.clip(to: reelRect)

            // Deep metallic drum backing
            fill(ctx, reelRect, radius: 0, color: CGColor(red: 0.08, green: 0.07, blue: 0.14, alpha: 1))

            // Continuous Vertical Film-Strip Geometry:
            //   · Card size: 236 × 268 px (100% constant scale = 1.0, ZERO perspective shrinking or overlap!)
            //   · Mechanical splice bar gap between cards: 20 px
            //   · Pitch = 268 + 20 = 288 px
            //   When rolling, the bottom edge of card N (y + 134) is immediately followed by the 20px metal splice
            //   connector and then the top edge of card N+1 (y + 154). Cards NEVER overlap or stack!
            let cardW: CGFloat = min(244, rw - 14)
            let cardH: CGFloat = 268.0
            let gapH: CGFloat = 20.0
            let pitch: CGFloat = cardH + gapH // 288.0 px

            let angle = motion.reelAngles[i]
            let phase = (angle / (.pi * 2)) * Double(faceCount)

            for j in 0..<faceCount {
                let slotIdx = AgentStageMotion.slotPosition(reel: i, cardIndex: j)
                var rel = (phase + Double(slotIdx)).truncatingRemainder(dividingBy: Double(faceCount))
                if rel < 0 { rel += Double(faceCount) }
                if rel > Double(faceCount) / 2 { rel -= Double(faceCount) }

                let offsetY = CGFloat(rel) * pitch
                guard abs(offsetY) < (rh / 2 + pitch * 0.75) else { continue }

                let y = cy + offsetY
                let card = CrewPassAsset.card(at: j)
                let label = labels[(j + i) % labels.count]
                let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
                let isFront = abs(offsetY) < pitch * 0.35

                ctx.saveGState()
                ctx.translateBy(x: cx, y: y)

                // Draw continuous film-strip backing tape & sprocket holes along left/right edges
                let stripRect = CGRect(x: -rw / 2, y: -pitch / 2, width: rw, height: pitch + 1)
                fill(ctx, stripRect, radius: 0, color: CGColor(red: 0.12, green: 0.11, blue: 0.20, alpha: 1))
                for sy in stride(from: -pitch / 2 + 12, to: pitch / 2, by: 24) {
                    fill(ctx, CGRect(x: -rw / 2 + 3, y: sy, width: 4, height: 10), radius: 1, color: inkBlack)
                    fill(ctx, CGRect(x: rw / 2 - 7, y: sy, width: 4, height: 10), radius: 1, color: inkBlack)
                }

                // Draw the 9-Heroine Card at 1:1 flat scale (zero overlap!)
                let cardRect = CGRect(x: -cardW / 2, y: -cardH / 2, width: cardW, height: cardH)
                let cardPath = CGPath(roundedRect: cardRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
                ctx.saveGState()
                ctx.addPath(cardPath)
                ctx.clip()
                ctx.translateBy(x: cardRect.minX, y: cardRect.maxY)
                ctx.scaleBy(x: 1, y: -1)
                ctx.draw(card.image, in: CGRect(x: 0, y: 0, width: cardRect.width, height: cardRect.height))
                ctx.restoreGState()

                // Bold Comic Ink Outline + Brand Highlight Frame
                stroke(ctx, cardRect, radius: 10, color: inkBlack, width: 4.5)
                stroke(ctx, cardRect.insetBy(dx: 2, dy: 2), radius: 8,
                       color: isFront ? (locked ? popYellow : popCyan) : brandCol, width: isFront ? 3.0 : 2.0)

                // Top-left Number & Code Tag ("1·GM", "9·DB", etc.)
                let codeBox = CGRect(x: -cardW / 2 + 8, y: -cardH / 2 + 8, width: 54, height: 24)
                comicBadge(ctx, codeBox, text: "\(j + 1)·\(card.code)",
                           fillCol: isFront ? popYellow : brandCol,
                           borderCol: inkBlack, textCol: inkBlack, size: 11.5)

                // Bottom Character Name + Tool Action Ribbon
                let capBox = CGRect(x: -cardW / 2 + 8, y: cardH / 2 - 36, width: cardW - 16, height: 28)
                comicBadge(ctx, capBox, text: "\(card.name) · \(label)",
                           fillCol: inkBlack.copy(alpha: 0.92)!,
                           borderCol: isFront ? (locked ? popYellow : popPink) : brandCol,
                           textCol: isFront ? popYellow : comicWhite, size: 13.5)

                // Mechanical Film-Strip Splice Divider Bar in the 20px gap between bottom of this card & top of next card!
                let jointY = cardH / 2 + gapH / 2
                let barRect = CGRect(x: -cardW / 2 + 4, y: jointY - 5, width: cardW - 8, height: 10)
                fill(ctx, barRect, radius: 3, color: inkBlack)
                stroke(ctx, barRect, radius: 3, color: brassGold.copy(alpha: 0.85)!, width: 1.5)
                line(ctx, barRect.minX + 12, jointY, barRect.maxX - 12, jointY, popCyan.copy(alpha: 0.65)!, 1.5)
                circle(ctx, CGPoint(x: barRect.minX + 7, y: jointY), 2.2, brassGold)
                circle(ctx, CGPoint(x: barRect.maxX - 7, y: jointY), 2.2, brassGold)

                ctx.restoreGState()
            }

            // Realistic Curved Arcade Glass Shadow & Specular Sheen over the entire reel window
            gradient(ctx, CGRect(x: reelRect.minX, y: reelRect.minY, width: rw, height: 34),
                     colors: [inkBlack.copy(alpha: 0.72)!, inkBlack.copy(alpha: 0)!])
            gradient(ctx, CGRect(x: reelRect.minX, y: reelRect.maxY - 34, width: rw, height: 34),
                     colors: [inkBlack.copy(alpha: 0)!, inkBlack.copy(alpha: 0.72)!])
            // Top and bottom recessed slot shadow inside the window (no lines over the character face!)
            gradient(ctx, CGRect(x: reelRect.minX, y: reelRect.minY, width: rw, height: 32),
                     colors: [inkBlack.copy(alpha: 0.78)!, inkBlack.copy(alpha: 0)!])
            gradient(ctx, CGRect(x: reelRect.minX, y: reelRect.maxY - 32, width: rw, height: 32),
                     colors: [inkBlack.copy(alpha: 0)!, inkBlack.copy(alpha: 0.78)!])

            ctx.restoreGState()
        }

        // 2. Composite the Ornate Hand-Painted Cel-Shaded Slot Machine Frame ON TOP of the 3 reels!
        drawCGImage(ctx, ComicSlotAsset.centerFrame, in: stageRect)

        // 3. Chasing Marquee Lightbulbs & Combo Banner on the Cabinet Crown
        for b in 0..<18 {
            let bx = stageRect.minX + 110 + CGFloat(b * 53)
            let on = Int(time * 10 + Double(b)) % 2 == 0
            let col = on ? popYellow : popPink
            circle(ctx, CGPoint(x: bx, y: stageRect.minY + 14), 3.5, col)
        }

        let showCombo = release || state.phase == .cooling || motion.stopped.allSatisfy { $0 }
        let bannerRect = CGRect(x: stageRect.minX + 270, y: stageRect.minY + 42, width: 580, height: 34)
        comicBadge(ctx, bannerRect,
                   text: showCombo ? "★ \(combo.badge)  —  \(combo.multiplier) ★" : "★ 赛博工牌摇奖机 · 九大实验室全员集结 ★",
                   fillCol: inkBlack.copy(alpha: 0.92)!,
                   borderCol: superWin ? popYellow : popCyan,
                   textCol: showCombo ? popYellow : comicWhite, size: 15.0)

        // Center Payline Neon Indicator Arrows on the Frame Pillars
        for i in 0..<3 {
            let wLocal = winLocalRects[i]
            let reelRect = wLocal.offsetBy(dx: stageRect.minX, dy: stageRect.minY)
            let cy = reelRect.midY
            let locked = motion.stopped[i] && (release || state.phase == .cooling)
            for side: CGFloat in [0, 1] {
                let px = side == 0 ? reelRect.minX - 2 : reelRect.maxX + 2
                let dir: CGFloat = side == 0 ? 1 : -1
                let tri = CGMutablePath()
                tri.addLines(between: [
                    CGPoint(x: px, y: cy - 11),
                    CGPoint(x: px + dir * 15, y: cy),
                    CGPoint(x: px, y: cy + 11)
                ])
                tri.closeSubpath()
                ctx.setFillColor(locked ? popYellow : popPink)
                ctx.addPath(tri); ctx.fillPath()
                ctx.setStrokeColor(inkBlack); ctx.setLineWidth(2.5)
                ctx.addPath(tri); ctx.strokePath()
            }
        }
    }

    // MARK: - Right Cabinet: Hand-Painted Pink/Gold Turbine & Pull-Lever Unit + Dynamic Action Overlays (x: 1532..1908)

    private func drawRightTurbineAndLeverCabinet(_ ctx: CGContext, state: AgentStageState, motion: AgentStageMotion,
                                                 time: Double, working: Bool, pressure: Double,
                                                 release: Bool, reducedMotion: Bool) {
        let cabRect = CGRect(x: 1532, y: 10, width: 376, height: 460)

        // 1. Draw the hand-painted cel-shaded `rightCabinet` asset
        drawCGImage(ctx, ComicSlotAsset.rightCabinet, in: cabRect)

        // 2. Dynamic Spinning Turbine Rotor Overlay right inside the painted turbine housing!
        // In `rightCabinet` (376 × 460), the circular pink jet turbine is centered at local (162, 126), radius ~ 54
        let turbC = CGPoint(x: cabRect.minX + 162, y: cabRect.minY + 126)
        ctx.saveGState()
        for b in 0..<12 {
            let a = motion.turbineAngle + Double(b) * .pi * 2 / 12
            let p1 = CGPoint(x: turbC.x + cos(a) * 16, y: turbC.y + sin(a) * 16)
            let p2 = CGPoint(x: turbC.x + cos(a + 0.32) * 48, y: turbC.y + sin(a + 0.32) * 48)
            let col = b % 3 == 0 ? popYellow : (b % 3 == 1 ? popCyan : popPink)
            line(ctx, p1.x, p1.y, p2.x, p2.y, col.copy(alpha: release ? 0.95 : 0.78)!, 3.5)
        }
        circle(ctx, turbC, 12, release ? popYellow : popPink)
        ring(ctx, turbC, 12, inkBlack, 3)
        ctx.restoreGState()

        // Top RPM Badge
        comicBadge(ctx, CGRect(x: cabRect.minX + 34, y: cabRect.minY + 14, width: 308, height: 32),
                   text: release ? "🔥 涡轮狂飙 · 9980 RPM 满转!" : String(format: "⚙ 喷气涡轮 · %04d RPM [%@]", motion.turbineRPM, state.lastToolCategory.label),
                   fillCol: inkBlack.copy(alpha: 0.92)!,
                   borderCol: release ? popYellow : popCyan,
                   textCol: release ? popYellow : popCyan, size: 13.0)

        // 3. Dynamic Pull-Lever Action Indicator on the Right Slot Track (local x = 286, y = 140..310)
        let pullFrac: Double
        if release {
            pullFrac = max(0, 1 - state.phaseTime / 1.6)
        } else if state.phase == .critical && state.energy == 20 {
            pullFrac = min(1, state.phaseTime * 2.2)
        } else {
            pullFrac = pressure * 0.25
        }
        if pullFrac > 0.08 {
            let pivot = CGPoint(x: cabRect.minX + 284, y: cabRect.minY + 258)
            let knobY = cabRect.minY + CGFloat(142 + pullFrac * 145)
            let knobX = cabRect.minX + CGFloat(296 + sin(pullFrac * .pi) * 14)
            line(ctx, pivot.x, pivot.y, knobX, knobY, inkBlack, 14)
            line(ctx, pivot.x, pivot.y, knobX, knobY, comicWhite, 8)
            circle(ctx, CGPoint(x: knobX + 3, y: knobY + 3), 22, inkBlack)
            circle(ctx, CGPoint(x: knobX, y: knobY), 22, release ? popYellow : popPink)
            ring(ctx, CGPoint(x: knobX, y: knobY), 22, inkBlack, 3.5)
            circle(ctx, CGPoint(x: knobX - 6, y: knobY - 6), 6, comicWhite)
        }

        // 4. Comic Starburst Callout centered over the lower-left speaker burst (local center: 158, 326)
        let burstCenter = CGPoint(x: cabRect.minX + 158, y: cabRect.minY + 324)
        let calloutTop: String
        let calloutSub: String
        if release || state.phase == .cooling {
            calloutTop = state.activeCombo.multiplier
            calloutSub = state.activeCombo.badge
        } else if state.phase == .critical {
            calloutTop = "FULL 20!"
            calloutSub = "拉杆到底 · 即将爆奖"
        } else if working {
            calloutTop = "[\(state.lastToolCategory.label)]"
            calloutSub = "算力脉冲 · 猛烈摇奖"
        } else {
            calloutTop = "CHILL~"
            calloutSub = "9位搭子待命摸鱼中"
        }
        comicBadge(ctx, CGRect(x: burstCenter.x - 92, y: burstCenter.y - 30, width: 184, height: 34),
                   text: calloutTop,
                   fillCol: release ? popYellow : inkBlack.copy(alpha: 0.92)!,
                   borderCol: release ? inkBlack : popYellow,
                   textCol: release ? inkBlack : popYellow, size: 19)
        comicBadge(ctx, CGRect(x: burstCenter.x - 104, y: burstCenter.y + 8, width: 208, height: 26),
                   text: calloutSub,
                   fillCol: inkBlack.copy(alpha: 0.92)!,
                   borderCol: popPink,
                   textCol: comicWhite, size: 12)

        // 5. Bottom Status Plaque
        comicBadge(ctx, CGRect(x: cabRect.minX + 24, y: cabRect.minY + 414, width: 328, height: 34),
                   text: "状态: \(state.phase.rawValue)  ·  累计开奖: \(state.eruptions) 回",
                   fillCol: inkBlack.copy(alpha: 0.94)!, borderCol: popCyan, textCol: comicWhite, size: 13)
    }

    // MARK: - Helpers

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }

    private func comicBadge(_ ctx: CGContext, _ rect: CGRect, text value: String,
                            fillCol: CGColor, borderCol: CGColor, textCol: CGColor, size: CGFloat) {
        // Chamfered cel-shaded industrial brass/gunmetal plaque that blends naturally into the painted machine art
        let cut: CGFloat = min(8.0, rect.height * 0.26)
        let outerPath = chamferPath(rect, cut: cut)
        let shadowPath = chamferPath(rect.offsetBy(dx: 3, dy: 3), cut: cut)

        // Heavy comic ink drop-shadow
        ctx.setFillColor(inkBlack)
        ctx.addPath(shadowPath)
        ctx.fillPath()

        // Outer weathered brass bevel + bold ink outline
        ctx.saveGState()
        ctx.addPath(outerPath)
        ctx.clip()
        gradient(ctx, rect, colors: [brassRim, brassGold, brassDark])
        ctx.restoreGState()
        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(3.2)
        ctx.addPath(outerPath)
        ctx.strokePath()

        // Recessed inner dark gunmetal plate with neon tube rim
        let innerRect = rect.insetBy(dx: 3.5, dy: 3.5)
        let innerPath = chamferPath(innerRect, cut: max(3.0, cut - 2.0))
        ctx.saveGState()
        ctx.addPath(innerPath)
        ctx.clip()
        if fillCol == popYellow || fillCol == popPink || fillCol == popCyan || fillCol == popOrange {
            gradient(ctx, innerRect, colors: [fillCol, fillCol.copy(alpha: 0.78)!])
        } else {
            gradient(ctx, innerRect, colors: [gunmetalHi, gunmetalLo])
        }
        // Subtle recessed inner top shadow line
        line(ctx, innerRect.minX + 4, innerRect.minY + 1.5, innerRect.maxX - 4, innerRect.minY + 1.5, inkBlack.copy(alpha: 0.65)!, 2.0)
        ctx.restoreGState()

        ctx.setStrokeColor(borderCol.copy(alpha: 0.88)!)
        ctx.setLineWidth(1.6)
        ctx.addPath(innerPath)
        ctx.strokePath()

        // Corner brass rivets (when plaque is wide enough)
        if rect.width >= 96 && rect.height >= 22 {
            let rx0 = rect.minX + cut + 3
            let rx1 = rect.maxX - cut - 3
            let ry0 = rect.minY + 5.5
            let ry1 = rect.maxY - 5.5
            for pt in [CGPoint(x: rx0, y: ry0), CGPoint(x: rx1, y: ry0), CGPoint(x: rx0, y: ry1), CGPoint(x: rx1, y: ry1)] {
                circle(ctx, pt, 2.1, inkBlack)
                circle(ctx, pt, 1.4, brassRim)
            }
        }

        if !value.isEmpty {
            let ty = Int(rect.midY - size * 0.62)
            let cx = Int(rect.midX)
            // Crisp comic text ink shadow for readability over metallic plates
            if textCol != inkBlack {
                Draw.centeredText(ctx, value, cx: cx + 1, y: ty + 1,
                                  font: .monospacedSystemFont(ofSize: size, weight: .bold), color: inkBlack)
            }
            Draw.centeredText(ctx, value, cx: cx, y: ty,
                              font: .monospacedSystemFont(ofSize: size, weight: .bold), color: textCol)
        }
    }

    private func chamferPath(_ rect: CGRect, cut: CGFloat) -> CGPath {
        let c = min(cut, min(rect.width, rect.height) * 0.4)
        let p = CGMutablePath()
        p.move(to: CGPoint(x: rect.minX + c, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - c, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + c))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - c))
        p.addLine(to: CGPoint(x: rect.maxX - c, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + c, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - c))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + c))
        p.closeSubpath()
        return p
    }

    private func gradient(_ ctx: CGContext, _ rect: CGRect, colors: [CGColor]) {
        guard rect.height > 0, let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil) else { return }
        ctx.saveGState(); ctx.clip(to: rect)
        ctx.drawLinearGradient(g, start: CGPoint(x: rect.minX, y: rect.minY), end: CGPoint(x: rect.minX, y: rect.maxY),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    private func fill(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, color: CGColor) {
        ctx.setFillColor(color)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.fillPath()
    }

    private func stroke(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, color: CGColor, width: CGFloat) {
        ctx.setStrokeColor(color); ctx.setLineWidth(width)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.strokePath()
    }

    private func circle(_ ctx: CGContext, _ p: CGPoint, _ radius: CGFloat, _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.fillEllipse(in: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
    }

    private func ring(_ ctx: CGContext, _ p: CGPoint, _ radius: CGFloat, _ color: CGColor, _ width: CGFloat) {
        ctx.setStrokeColor(color); ctx.setLineWidth(width)
        ctx.strokeEllipse(in: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
    }

    private func line(_ ctx: CGContext, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ color: CGColor, _ width: CGFloat) {
        Draw.line(ctx, from: CGPoint(x: x1, y: y1), to: CGPoint(x: x2, y: y2), color: color, width: width)
    }
}
