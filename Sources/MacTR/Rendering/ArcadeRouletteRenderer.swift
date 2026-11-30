// ArcadeRouletteRenderer.swift — Classic "Little Mary / AI Logo Grand Roulette" (街机AI大满贯跑马灯)
//
// Authentic Little Mary / Arcade Roulette experience tailored for AI Agents:
//   · Left Cabinet  : Hand-painted Golden/Neon Scoreboard (`ComicSlotAsset.rouletteLeft`) with live
//                     4-digit 7-Segment LEDs for CREDIT (00..20) & BONUS WIN (0000..9999) + Coin Slot Pulse
//   · Center Stage  : 19-Tile Perimeter AI Company Logo Ring (OpenAI, Claude, Gemini, DeepSeek, Qwen, Kimi,
//                     GLM, Grok, Doubao + GRAND BAR 500× / 777× / 皇冠 300×) wrapping around 3 Central Heroine Reels!
//   · Authentic Arcade Special Effects:
//       - 火车跑马灯 (5-tile Comet Train chasing clockwise around the 19 AI Logo tiles)
//       - 双龙对冲送灯 / 小三元 / 大三元 / 大四喜 / 满堂红 (Multi-light locks when reels stop!)
//   · Right Cabinet : Hand-painted `AI GRAND BAR` Multiplier Console (`ComicSlotAsset.rouletteRight`)
//                     with live rolling Jackpot Score, active ×2 / ×5 / ×10 / ×25 Neon Multiplier Tabs,
//                     and 4 glowing Arcade Push-Buttons!

import AppKit
import CoreGraphics
import Foundation

final class ArcadeRouletteRenderer {
    private var backdrop: CGImage?

    private let bgDeep     = CGColor(red: 0.040, green: 0.030, blue: 0.085, alpha: 1)
    private let bgMid      = CGColor(red: 0.095, green: 0.055, blue: 0.175, alpha: 1)
    private let inkBlack   = CGColor(red: 0.035, green: 0.030, blue: 0.055, alpha: 1)
    private let panelDark  = CGColor(red: 0.065, green: 0.055, blue: 0.115, alpha: 1)
    private let comicWhite = CGColor(red: 0.990, green: 0.980, blue: 0.940, alpha: 1)
    private let popYellow  = CGColor(red: 1.000, green: 0.850, blue: 0.120, alpha: 1)
    private let popPink    = CGColor(red: 1.000, green: 0.160, blue: 0.540, alpha: 1)
    private let popCyan    = CGColor(red: 0.060, green: 0.920, blue: 0.980, alpha: 1)
    private let popOrange  = CGColor(red: 1.000, green: 0.460, blue: 0.120, alpha: 1)
    private let popPurple  = CGColor(red: 0.680, green: 0.280, blue: 1.000, alpha: 1)
    private let brassGold  = CGColor(red: 0.880, green: 0.660, blue: 0.220, alpha: 1)
    private let brassDark  = CGColor(red: 0.440, green: 0.290, blue: 0.085, alpha: 1)
    private let brassRim   = CGColor(red: 0.980, green: 0.840, blue: 0.420, alpha: 1)
    private let gunmetalHi = CGColor(red: 0.155, green: 0.135, blue: 0.225, alpha: 0.96)
    private let gunmetalLo = CGColor(red: 0.055, green: 0.045, blue: 0.095, alpha: 0.98)

    private enum TileKind {
        case aiBrand(cardIndex: Int, brandName: String, odds: Int)
        case grandBar // Top center crown (keep painted GRAND FRUIT ROULETTE header visible)
        case jackpot777(title: String, odds: Int)
        case crownBonus(title: String, odds: Int)
    }

    private struct PerimeterTile {
        let localRect: CGRect
        let kind: TileKind
    }

    // 19 perimeter tiles clockwise around `ComicSlotAsset.rouletteFrame` (in 1120 × 460 local coordinates):
    // Every fruit tile is replaced by a custom cel-shaded AI Company Logo emblem + multiplier!
    private static let perimeterTiles: [PerimeterTile] = [
        // Top-Left 3 tiles (0..2)
        PerimeterTile(localRect: CGRect(x:  34, y:  14, width: 112, height: 76), kind: .aiBrand(cardIndex: 0, brandName: "GEMINI",   odds: 50)),
        PerimeterTile(localRect: CGRect(x: 154, y:  14, width: 112, height: 76), kind: .aiBrand(cardIndex: 1, brandName: "CLAUDE",   odds: 50)),
        PerimeterTile(localRect: CGRect(x: 274, y:  14, width: 112, height: 76), kind: .aiBrand(cardIndex: 2, brandName: "OPENAI",   odds: 50)),
        // Top-Center Grand Header (3)
        PerimeterTile(localRect: CGRect(x: 394, y:  10, width: 332, height: 94), kind: .grandBar),
        // Top-Right 3 tiles (4..6)
        PerimeterTile(localRect: CGRect(x: 734, y:  14, width: 112, height: 76), kind: .aiBrand(cardIndex: 3, brandName: "DEEPSEEK", odds: 40)),
        PerimeterTile(localRect: CGRect(x: 854, y:  14, width: 112, height: 76), kind: .aiBrand(cardIndex: 4, brandName: "QWEN",     odds: 40)),
        PerimeterTile(localRect: CGRect(x: 974, y:  14, width: 112, height: 76), kind: .jackpot777(title: "大满贯", odds: 777)),
        // Right Column 3 tiles top-to-bottom (7..9)
        PerimeterTile(localRect: CGRect(x: 970, y:  94, width: 116, height: 88), kind: .aiBrand(cardIndex: 5, brandName: "KIMI",     odds: 30)),
        PerimeterTile(localRect: CGRect(x: 970, y: 183, width: 116, height: 88), kind: .aiBrand(cardIndex: 6, brandName: "ZHIPU",    odds: 30)),
        PerimeterTile(localRect: CGRect(x: 970, y: 272, width: 116, height: 88), kind: .aiBrand(cardIndex: 7, brandName: "GROK",     odds: 35)),
        // Bottom Row 7 tiles right-to-left (10..16)
        PerimeterTile(localRect: CGRect(x: 944, y: 368, width: 142, height: 78), kind: .aiBrand(cardIndex: 8, brandName: "DOUBAO",   odds: 30)),
        PerimeterTile(localRect: CGRect(x: 794, y: 368, width: 140, height: 78), kind: .aiBrand(cardIndex: 0, brandName: "GEMINI",   odds: 25)),
        PerimeterTile(localRect: CGRect(x: 646, y: 368, width: 138, height: 78), kind: .aiBrand(cardIndex: 1, brandName: "CLAUDE",   odds: 25)),
        PerimeterTile(localRect: CGRect(x: 484, y: 366, width: 152, height: 80), kind: .crownBonus(title: "送灯皇冠", odds: 300)),
        PerimeterTile(localRect: CGRect(x: 336, y: 368, width: 138, height: 78), kind: .aiBrand(cardIndex: 2, brandName: "OPENAI",   odds: 25)),
        PerimeterTile(localRect: CGRect(x: 186, y: 368, width: 140, height: 78), kind: .aiBrand(cardIndex: 3, brandName: "DEEPSEEK", odds: 20)),
        PerimeterTile(localRect: CGRect(x:  34, y: 368, width: 142, height: 78), kind: .jackpot777(title: "满堂红", odds: 777)),
        // Left Column 3 tiles bottom-to-top (17..19)
        PerimeterTile(localRect: CGRect(x:  34, y: 272, width: 116, height: 88), kind: .aiBrand(cardIndex: 4, brandName: "QWEN",     odds: 20)),
        PerimeterTile(localRect: CGRect(x:  34, y: 183, width: 116, height: 88), kind: .aiBrand(cardIndex: 6, brandName: "ZHIPU",    odds: 20)),
        PerimeterTile(localRect: CGRect(x:  34, y:  94, width: 116, height: 88), kind: .aiBrand(cardIndex: 8, brandName: "DOUBAO",   odds: 20))
    ]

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

        let shakeAmp: Double = reducedMotion ? 0 : (release ? 2.0 : (state.phase == .critical ? 1.0 : (working ? 0.35 : 0)))
        let sx = sin(t * 67) * shakeAmp
        let sy = cos(t * 53) * shakeAmp * 0.8

        ctx.saveGState()
        ctx.translateBy(x: sx, y: sy)

        drawLeftScoreboardTower(ctx, state: state, motion: motion, time: t, working: working, release: release)
        drawCenterAILogoRoulette(ctx, state: state, motion: motion, time: t, working: working, pressure: pressure, release: release)
        drawRightGrandBarConsole(ctx, state: state, motion: motion, time: t, working: working, pressure: pressure, release: release)

        ctx.restoreGState()

        if demo {
            chamferPlaque(ctx, CGRect(x: 1718, y: 446, width: 184, height: 24),
                          text: "DEMO · AI大满贯演出", fillCol: inkBlack, borderCol: popYellow, textCol: popYellow, size: 11)
        }
    }

    // MARK: - Backdrop

    private func drawBackdrop(_ ctx: CGContext) {
        if backdrop == nil, let bg = CGContext(data: nil, width: 1920, height: 480, bitsPerComponent: 8,
                                               bytesPerRow: 7680, space: CGColorSpaceCreateDeviceRGB(),
                                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            bg.translateBy(x: 0, y: 480); bg.scaleBy(x: 1, y: -1)
            gradient(bg, CGRect(x: 0, y: 0, width: 1920, height: 480), colors: [bgMid, bgDeep])
            let center = CGPoint(x: 960, y: 240)
            for i in 0..<64 {
                let a = Double(i) * .pi * 2 / 64
                let p1 = CGPoint(x: center.x + cos(a) * 360, y: center.y + sin(a) * 360)
                let p2 = CGPoint(x: center.x + cos(a + 0.014) * 1120, y: center.y + sin(a + 0.014) * 1120)
                let p3 = CGPoint(x: center.x + cos(a - 0.014) * 1120, y: center.y + sin(a - 0.014) * 1120)
                let wedge = CGMutablePath()
                wedge.addLines(between: [p1, p2, p3]); wedge.closeSubpath()
                bg.setFillColor((i % 2 == 0 ? brassGold : popPink).copy(alpha: 0.045)!)
                bg.addPath(wedge); bg.fillPath()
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

    // MARK: - Left Cabinet: Dedicated Arcade CREDIT / BONUS WIN LED Scoreboard Tower (`rouletteLeft`)

    private func drawLeftScoreboardTower(_ ctx: CGContext, state: AgentStageState, motion: AgentStageMotion,
                                         time: Double, working: Bool, release: Bool) {
        let cabRect = CGRect(x: 12, y: 10, width: 376, height: 460)
        drawCGImage(ctx, ComicSlotAsset.rouletteLeft, in: cabRect)

        // 1. Top Digital Window (local x: 66..310, y: 86..160): Live CREDIT Readout
        let creditWin = CGRect(x: cabRect.minX + 66, y: cabRect.minY + 86, width: 244, height: 74)
        fill(ctx, creditWin, radius: 8, color: CGColor(red: 0.05, green: 0.02, blue: 0.08, alpha: 0.98))

        let credits = (release || state.phase == .cooling) ? 20 : state.energy
        let creditStr = String(format: "%02d/20", credits)
        Draw.centeredText(ctx, creditStr, cx: Int(creditWin.midX + 2), y: Int(creditWin.minY + 6),
                          font: .monospacedSystemFont(ofSize: 38, weight: .bold), color: inkBlack)
        Draw.centeredText(ctx, creditStr, cx: Int(creditWin.midX), y: Int(creditWin.minY + 4),
                          font: .monospacedSystemFont(ofSize: 38, weight: .bold),
                          color: release ? popYellow : popPink)

        // 20-step mini neon credit bar at bottom of the CREDIT window
        for k in 0..<20 {
            let lit = k < credits
            let src = k < state.energySources.count ? state.energySources[k] : state.lastPulseKind
            let col: CGColor = switch src {
            case .gemini: popPink
            case .codex:  popCyan
            case .claude: popOrange
            }
            let seg = CGRect(x: creditWin.minX + 12 + CGFloat(k) * 11.1, y: creditWin.maxY - 14, width: 9.2, height: 8)
            fill(ctx, seg, radius: 2, color: lit ? (release ? popYellow : col) : panelDark)
        }

        // 2. Middle Digital Window (local x: 66..310, y: 230..306): Live Rolling BONUS WIN Score!
        let winBox = CGRect(x: cabRect.minX + 66, y: cabRect.minY + 230, width: 244, height: 76)
        fill(ctx, winBox, radius: 8, color: CGColor(red: 0.02, green: 0.06, blue: 0.11, alpha: 0.98))

        let comboScore = comboPoints(for: state.activeCombo)
        let displayWin: Int
        if release {
            // Rapidly count up to the jackpot score during eruption!
            let progress = min(1.0, state.phaseTime / 1.8)
            displayWin = Int(Double(comboScore) * progress)
        } else if state.phase == .cooling {
            displayWin = comboScore
        } else {
            displayWin = state.eruptions * 500 + credits * 25
        }
        let winStr = String(format: "%05d", min(99999, displayWin))
        Draw.centeredText(ctx, winStr, cx: Int(winBox.midX + 2), y: Int(winBox.minY + 5),
                          font: .monospacedSystemFont(ofSize: 38, weight: .bold), color: inkBlack)
        Draw.centeredText(ctx, winStr, cx: Int(winBox.midX), y: Int(winBox.minY + 3),
                          font: .monospacedSystemFont(ofSize: 38, weight: .bold),
                          color: (release || state.phase == .cooling) ? popYellow : popCyan)

        let modeTag = arcadeSpecialModeName(state: state, release: release)
        Draw.centeredText(ctx, modeTag, cx: Int(winBox.midX), y: Int(winBox.maxY - 19),
                          font: .monospacedSystemFont(ofSize: 11.5, weight: .bold),
                          color: release ? popPink : comicWhite)

        // 3. Bottom-Left Coin Slot Animation (local center: 112, 392) & Bottom-Right Mechanical Rotor Hub (local center: 234, 392)
        drawCoinSlotInsertionAnimation(ctx, cabRect: cabRect, state: state, time: time, working: working, release: release)
        drawSpeakerMechanicalRotor(ctx, cabRect: cabRect, state: state, motion: motion, time: time, working: working, release: release)
    }

    /// Animates a gleaming 3D-beveled arcade token labeled with the live Agent Tool Call (`RUN` / `EDIT` / `READ` / `SEARCH`)
    /// flying into the bottom-left coin slot (`x: cabRect.minX + 112, y: cabRect.minY + 382`) whenever a tool fires!
    private func drawCoinSlotInsertionAnimation(_ ctx: CGContext, cabRect: CGRect, state: AgentStageState,
                                                time: Double, working: Bool, release: Bool) {
        let slotX = cabRect.minX + 112
        let slotTopY = cabRect.minY + 362
        let slotBotY = cabRect.minY + 414

        // Find the most recent tool pulse age (0.0 .. 0.85s), or cycle smoothly when working/erupting
        let latestPulseAge = state.pulseAt.values.map { time - $0 }.filter { $0 >= 0 && $0 < 0.85 }.min()
        let animProgress: Double? = if let age = latestPulseAge {
            age / 0.85
        } else if release {
            (time * 2.6).truncatingRemainder(dividingBy: 1.0)
        } else if working {
            (time * 1.15).truncatingRemainder(dividingBy: 1.0)
        } else {
            nil
        }

        let toolLabel = state.lastToolCategory.label
        let tokenCol: CGColor = switch state.lastPulseKind {
        case .gemini: popPink
        case .codex:  popCyan
        case .claude: popOrange
        }

        // Crisp tool-action ticker right below the coin slot ("投入指令: RUN · +1 COIN")
        let badgeRect = CGRect(x: cabRect.minX + 64, y: cabRect.minY + 422, width: 96, height: 22)
        chamferPlaque(ctx, badgeRect, text: "投币:\(toolLabel)",
                      fillCol: animProgress != nil ? tokenCol : inkBlack,
                      borderCol: animProgress != nil ? comicWhite : brassGold,
                      textCol: animProgress != nil ? inkBlack : popYellow, size: 10)

        guard let u = animProgress else { return }

        // Phase 0.0..0.55: Coin arcs in from left-top toward the vertical brass slot;
        // Phase 0.55..1.0: Coin slides edge-on INTO the vertical slot (clipped so it disappears inside the slot!)
        ctx.saveGState()
        // Clip the right half of the slot when u > 0.50 so the coin physically enters the slot opening!
        if u > 0.48 {
            ctx.clip(to: CGRect(x: cabRect.minX + 20, y: cabRect.minY + 310, width: 94, height: 115))
        }

        let coinX = slotX - CGFloat((1.0 - min(1.0, u * 1.35)) * 46.0)
        let coinY = (slotTopY + slotBotY) / 2 - CGFloat(sin(u * .pi) * 24.0)
        // Perspective foreshortening as the coin turns edge-on to slip into the vertical slot
        let xFlip = max(0.24, CGFloat(cos(min(1.0, u * 1.15) * .pi * 0.42)))
        let radius: CGFloat = 20.0

        ctx.translateBy(x: coinX, y: coinY)
        ctx.scaleBy(x: xFlip, y: 1.0)

        // 3D Gold + Neon Arcade Token
        circle(ctx, CGPoint(x: 3, y: 3), radius + 1, inkBlack)
        circle(ctx, .zero, radius, popYellow)
        circle(ctx, .zero, radius - 3.5, tokenCol)
        ring(ctx, .zero, radius, inkBlack, 3.0)
        ring(ctx, .zero, radius - 3.5, comicWhite, 1.6)
        Draw.centeredText(ctx, toolLabel, cx: 0, y: -7,
                          font: .monospacedSystemFont(ofSize: 10.5, weight: .bold), color: inkBlack)
        ctx.restoreGState()

        // Insertion spark flash right on the vertical slot mouth when coin enters (u in 0.45..0.85)
        if u > 0.42 && u < 0.88 {
            let sparkAlpha = CGFloat(1.0 - abs(u - 0.65) / 0.25)
            line(ctx, slotX, slotTopY - 4, slotX, slotBotY + 4, comicWhite.copy(alpha: sparkAlpha)!, 4.0)
            for s in 0..<6 {
                let a = Double(s) * .pi / 3 + time * 12
                let r1: CGFloat = 6
                let r2: CGFloat = 18 * sparkAlpha
                let sy = (slotTopY + slotBotY) / 2
                line(ctx, slotX + cos(a) * r1, sy + sin(a) * r1,
                     slotX + cos(a) * r2, sy + sin(a) * r2,
                     (s % 2 == 0 ? popYellow : tokenCol).copy(alpha: sparkAlpha)!, 2.4)
            }
        }
    }

    /// Replaces the old static "AI" text in the bottom-right circular grille with a precision 6-blade
    /// cel-shaded mechanical turbine rotor + audio/pulse equalizer rings (zero ugly flashing text!).
    private func drawSpeakerMechanicalRotor(_ ctx: CGContext, cabRect: CGRect, state: AgentStageState,
                                            motion: AgentStageMotion, time: Double, working: Bool, release: Bool) {
        let c = CGPoint(x: cabRect.minX + 234, y: cabRect.minY + 392)
        circle(ctx, c, 32, inkBlack)
        circle(ctx, c, 29, panelDark)

        // Rotating 8-blade brass/neon impeller inside the speaker hub
        for b in 0..<8 {
            let a = motion.turbineAngle * 0.8 + Double(b) * .pi / 4
            let p1 = CGPoint(x: c.x + cos(a) * 7, y: c.y + sin(a) * 7)
            let p2 = CGPoint(x: c.x + cos(a + 0.35) * 25, y: c.y + sin(a + 0.35) * 25)
            let col = b % 2 == 0 ? (release ? popYellow : popPink) : popCyan
            line(ctx, p1.x, p1.y, p2.x, p2.y, col, 3.2)
        }
        ring(ctx, c, 28, brassGold, 2.2)
        ring(ctx, c, 18, (release ? popYellow : popCyan).copy(alpha: 0.65)!, 1.5)
        // Center brass cap & rivet
        circle(ctx, c, 8, brassGold)
        ring(ctx, c, 8, inkBlack, 2.5)
        circle(ctx, c, 3, release ? comicWhite : popPink)
    }

    // MARK: - Center Stage: 19 AI Company Logo Perimeter Tiles + 3 Heroine Reels + Arcade Train/Bonus Lights

    private func drawCenterAILogoRoulette(_ ctx: CGContext, state: AgentStageState, motion: AgentStageMotion,
                                          time: Double, working: Bool, pressure: Double, release: Bool) {
        let stageRect = CGRect(x: 400, y: 10, width: 1120, height: 460)
        let combo = state.activeCombo

        let winLocalRects: [CGRect] = [
            CGRect(x: 232, y: 114, width: 181, height: 248),
            CGRect(x: 466, y: 114, width: 181, height: 248),
            CGRect(x: 701, y: 114, width: 181, height: 248)
        ]

        let labels = AgentToolCategory.allCases.map(\.label)
        let faceCount = CrewPassAsset.cards.count

        // 1. BOTTOM LAYER: 3 Central Vertical Film-Strip Reels (strictly 1:1 flat strip, zero overlap)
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
            fill(ctx, reelRect, radius: 0, color: CGColor(red: 0.08, green: 0.07, blue: 0.14, alpha: 1))

            let cardW: CGFloat = 166.0
            let cardH: CGFloat = 202.0
            let gapH: CGFloat = 16.0
            let pitch: CGFloat = cardH + gapH // 218.0 px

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

                let cardRect = CGRect(x: -cardW / 2, y: -cardH / 2, width: cardW, height: cardH)
                ctx.saveGState()
                ctx.addPath(CGPath(roundedRect: cardRect, cornerWidth: 8, cornerHeight: 8, transform: nil))
                ctx.clip()
                ctx.translateBy(x: cardRect.minX, y: cardRect.maxY)
                ctx.scaleBy(x: 1, y: -1)
                ctx.draw(card.image, in: CGRect(x: 0, y: 0, width: cardRect.width, height: cardRect.height))
                ctx.restoreGState()

                stroke(ctx, cardRect, radius: 8, color: inkBlack, width: 3.8)
                stroke(ctx, cardRect.insetBy(dx: 1.8, dy: 1.8), radius: 6.5,
                       color: isFront ? (locked ? popYellow : popCyan) : brandCol, width: isFront ? 2.6 : 1.6)

                chamferPlaque(ctx, CGRect(x: -cardW / 2 + 5, y: -cardH / 2 + 5, width: 48, height: 20),
                              text: "\(j + 1)·\(card.code)",
                              fillCol: isFront ? popYellow : brandCol, borderCol: inkBlack, textCol: inkBlack, size: 10)

                chamferPlaque(ctx, CGRect(x: -cardW / 2 + 5, y: cardH / 2 - 27, width: cardW - 10, height: 22),
                              text: "\(card.name)·\(label)",
                              fillCol: inkBlack, borderCol: isFront ? popYellow : brandCol,
                              textCol: isFront ? popYellow : comicWhite, size: 11)

                let jointY = cardH / 2 + gapH / 2
                let barRect = CGRect(x: -cardW / 2 + 6, y: jointY - 3.5, width: cardW - 12, height: 7)
                fill(ctx, barRect, radius: 2, color: inkBlack)
                stroke(ctx, barRect, radius: 2, color: brassGold, width: 1.2)
                ctx.restoreGState()
            }

            gradient(ctx, CGRect(x: reelRect.minX, y: reelRect.minY, width: rw, height: 26),
                     colors: [inkBlack.copy(alpha: 0.78)!, inkBlack.copy(alpha: 0)!])
            gradient(ctx, CGRect(x: reelRect.minX, y: reelRect.maxY - 26, width: rw, height: 26),
                     colors: [inkBlack.copy(alpha: 0)!, inkBlack.copy(alpha: 0.78)!])
            ctx.restoreGState()
        }

        // 2. MIDDLE LAYER: Hand-Painted Cel-Shaded Grand Roulette Frame (`ComicSlotAsset.rouletteFrame`)
        drawCGImage(ctx, ComicSlotAsset.rouletteFrame, in: stageRect)

        // 3. TOP LAYER: Replace all painted fruit icons with Cel-Shaded AI Company Logo Tiles + Chasing Train Lights!
        let tileCount = Self.perimeterTiles.count
        let step = Int((motion.wheelAngle * 5.0 + time * (release ? 15.0 : 6.2)).rounded(.down))
        let head = ((step % tileCount) + tileCount) % tileCount

        // Classic Little Mary Train ("开火车"): 4-tile comet during charging, 6-tile super train + multi-target lock during eruption!
        let trainLen = (release || state.phase == .critical) ? 5 : 3
        var trainRanks: [Int: Int] = [:]
        for d in 0..<trainLen {
            let idx = (head - d + tileCount * 4) % tileCount
            trainRanks[idx] = d
        }
        if release {
            // Opposite chasing dragon ("双龙对冲送灯")
            let opp = (head + tileCount / 2) % tileCount
            trainRanks[opp] = 0
            trainRanks[(opp - 1 + tileCount) % tileCount] = 1
        }

        for (idx, tile) in Self.perimeterTiles.enumerated() {
            let rect = tile.localRect.offsetBy(dx: stageRect.minX, dy: stageRect.minY)
            let rank = trainRanks[idx]

            // Check if this perimeter tile matches a locked heroine reel during eruption/cooling!
            let isLockedWinner: Bool = switch tile.kind {
            case .aiBrand(let cIdx, _, _):
                (release || state.phase == .cooling) && zip(motion.stopped, state.stopCardIndices).contains { $0.0 && $0.1 == cIdx }
            case .jackpot777, .crownBonus, .grandBar:
                (release || state.phase == .cooling) && combo.isSuper
            }

            let isHead = (rank == 0) || isLockedWinner
            let isLit = (rank != nil) || isLockedWinner

            drawAILogoTile(ctx, rect: rect, kind: tile.kind, isLit: isLit, isHead: isHead, isWinner: isLockedWinner, time: time)
        }

        // Top Center Title Replacement over the painted "Fruit" word so the marquee reads "GRAND CYBER ROULETTE"!
        let titleBadge = CGRect(x: stageRect.minX + 412, y: stageRect.minY + 34, width: 296, height: 26)
        chamferPlaque(ctx, titleBadge,
                      text: release ? "★ JACKPOT FEVER · 全场爆灯 ★" : "★ CYBER PASS · 九宫星环大满贯 ★",
                      fillCol: release ? popYellow : popPink,
                      borderCol: inkBlack,
                      textCol: inkBlack, size: 12.0)

        // BAR Combo Plaque right above the center reel
        let showCombo = release || state.phase == .cooling || motion.stopped.allSatisfy { $0 }
        let barPlaque = CGRect(x: stageRect.minX + 404, y: stageRect.minY + 84, width: 312, height: 28)
        chamferPlaque(ctx, barPlaque,
                      text: showCombo ? "★ \(combo.badge) · \(combo.multiplier) ★" : "★ \(arcadeSpecialModeName(state: state, release: release)) ★",
                      fillCol: showCombo ? popYellow : inkBlack,
                      borderCol: showCombo ? inkBlack : popCyan,
                      textCol: showCombo ? inkBlack : popYellow, size: 12.0)
    }

    // Draws a cel-shaded AI Company Logo tile over each fruit slot on the perimeter ring
    private func drawAILogoTile(_ ctx: CGContext, rect: CGRect, kind: TileKind,
                                isLit: Bool, isHead: Bool, isWinner: Bool, time: Double) {
        if case .grandBar = kind {
            // Keep the ornate painted GRAND ROULETTE crown art visible, only add spotlight frame when lit
            if isLit {
                stroke(ctx, rect, radius: 10, color: isHead ? comicWhite : popYellow, width: isHead ? 4.0 : 2.5)
            }
            return
        }

        // Cover the painted fruit interior cleanly while keeping the outer neon/brass track
        let inner = rect.insetBy(dx: 3, dy: 2.5)
        let cut: CGFloat = 6.0
        let innerPath = chamferPath(inner, cut: cut)
        fill(ctx, rect.insetBy(dx: 1, dy: 1), radius: 6, color: brassDark)

        ctx.saveGState()
        ctx.addPath(innerPath)
        ctx.clip()

        switch kind {
        case .aiBrand(let cardIndex, let brandName, let odds):
            let card = CrewPassAsset.card(at: cardIndex)
            let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
            let bgTopCol = isHead ? popYellow : (isLit ? brandCol : gunmetalHi)
            let bgBotCol = isHead ? popOrange : (isLit ? panelDark : gunmetalLo)
            gradient(ctx, inner, colors: [bgTopCol, bgBotCol])

            // Draw the distinctive AI Company Vector Logo in the left/upper-center of the tile!
            let logoCenter = CGPoint(x: inner.minX + 28, y: inner.midY - 3)
            let iconCol = isHead ? inkBlack : (isLit ? comicWhite : brandCol)
            drawAICompanyVectorLogo(ctx, key: card.key, center: logoCenter, radius: 17.5, color: iconCol, bgCol: isHead ? popYellow : inkBlack)

            // Right side: Brand Code + Chinese Heroine Name + Odds Multiplier
            let textX = Int(inner.minX + 68)
            Draw.centeredText(ctx, brandName, cx: textX, y: Int(inner.minY + 5),
                              font: .monospacedSystemFont(ofSize: 9.5, weight: .bold),
                              color: isHead ? inkBlack : (isLit ? popYellow : comicWhite))
            Draw.centeredText(ctx, card.name, cx: textX, y: Int(inner.minY + 21),
                              font: .monospacedSystemFont(ofSize: 11, weight: .bold),
                              color: isHead ? inkBlack : comicWhite)
            Draw.centeredText(ctx, "×\(odds)", cx: textX, y: Int(inner.minY + 39),
                              font: .monospacedSystemFont(ofSize: 13.5, weight: .bold),
                              color: isHead ? inkBlack : (isLit ? popCyan : popYellow))

        case .jackpot777(let title, let odds):
            gradient(ctx, inner, colors: isHead ? [comicWhite, popYellow] : [popPink, panelDark])
            Draw.centeredText(ctx, "777", cx: Int(inner.midX), y: Int(inner.minY + 4),
                              font: .monospacedSystemFont(ofSize: 20, weight: .bold),
                              color: isHead ? inkBlack : popYellow)
            Draw.centeredText(ctx, "\(title)·\(odds)×", cx: Int(inner.midX), y: Int(inner.minY + 34),
                              font: .monospacedSystemFont(ofSize: 11.5, weight: .bold),
                              color: isHead ? inkBlack : comicWhite)

        case .crownBonus(let title, let odds):
            gradient(ctx, inner, colors: isHead ? [comicWhite, popYellow] : [brassGold, brassDark])
            Draw.centeredText(ctx, "👑 \(title)", cx: Int(inner.midX), y: Int(inner.minY + 6),
                              font: .monospacedSystemFont(ofSize: 13, weight: .bold),
                              color: inkBlack)
            Draw.centeredText(ctx, "BONUS \(odds)×", cx: Int(inner.midX), y: Int(inner.minY + 32),
                              font: .monospacedSystemFont(ofSize: 13, weight: .bold),
                              color: isHead ? popPink : comicWhite)

        case .grandBar:
            break
        }
        ctx.restoreGState()

        // Crisp inner comic ink outline + neon spotlight glow when hit by the chasing train!
        ctx.setStrokeColor(isHead ? comicWhite : (isLit ? popCyan : inkBlack))
        ctx.setLineWidth(isHead ? 3.5 : 2.2)
        ctx.addPath(innerPath)
        ctx.strokePath()

        if isLit {
            stroke(ctx, rect.insetBy(dx: 1, dy: 1), radius: 8, color: isHead ? popYellow : popCyan, width: isHead ? 3.5 : 2.0)
            // 4 corner LED bulbs flash on lit tiles
            for pt in [CGPoint(x: rect.minX + 6, y: rect.minY + 6), CGPoint(x: rect.maxX - 6, y: rect.minY + 6),
                       CGPoint(x: rect.minX + 6, y: rect.maxY - 6), CGPoint(x: rect.maxX - 6, y: rect.maxY - 6)] {
                circle(ctx, pt, isHead ? 4.2 : 3.0, isHead ? comicWhite : popYellow)
                ring(ctx, pt, isHead ? 4.2 : 3.0, inkBlack, 1.4)
            }
        }
    }

    // Custom vector emblems for the 9 AI companies (Gemini 4-point star, Claude starburst, OpenAI hex knot, DeepSeek whale fin, Qwen fan/hex, Kimi crescent moon, GLM book/ear, Grok X-slash, Doubao dango badge)
    private func drawAICompanyVectorLogo(_ ctx: CGContext, key: String, center c: CGPoint,
                                         radius r: CGFloat, color: CGColor, bgCol: CGColor) {
        circle(ctx, c, r + 2, inkBlack)
        circle(ctx, c, r, bgCol)
        ring(ctx, c, r, color, 2.0)

        ctx.saveGState()
        switch key {
        case "gemini":
            // Google Gemini 4-point curved sparkle star + twin dot
            let p = CGMutablePath()
            for i in 0..<8 {
                let a = Double(i) * .pi / 4
                let rad = (i % 2 == 0) ? r * 0.78 : r * 0.24
                let pt = CGPoint(x: c.x + cos(a) * rad, y: c.y + sin(a) * rad)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
            ctx.setFillColor(color); ctx.addPath(p); ctx.fillPath()
        case "claude":
            // Anthropic Claude warm 10-ray sunburst spark
            for i in 0..<10 {
                let a = Double(i) * .pi / 5
                line(ctx, c.x + cos(a) * 3, c.y + sin(a) * 3,
                     c.x + cos(a) * (r * 0.74), c.y + sin(a) * (r * 0.74), color, 2.4)
            }
            circle(ctx, c, 3.5, color)
        case "gpt":
            // OpenAI 6-petal hexagonal vortex
            for i in 0..<6 {
                let a = Double(i) * .pi / 3
                let p1 = CGPoint(x: c.x + cos(a) * (r * 0.32), y: c.y + sin(a) * (r * 0.32))
                let p2 = CGPoint(x: c.x + cos(a + 0.65) * (r * 0.74), y: c.y + sin(a + 0.65) * (r * 0.74))
                line(ctx, p1.x, p1.y, p2.x, p2.y, color, 2.5)
            }
            ring(ctx, c, r * 0.34, color, 1.8)
        case "deepseek":
            // DeepSeek Whale Tail / Ocean Wave crest
            let p = CGMutablePath()
            p.move(to: CGPoint(x: c.x - r * 0.6, y: c.y + r * 0.3))
            p.addLine(to: CGPoint(x: c.x, y: c.y - r * 0.2))
            p.addLine(to: CGPoint(x: c.x + r * 0.6, y: c.y + r * 0.3))
            p.addLine(to: CGPoint(x: c.x, y: c.y - r * 0.65))
            p.closeSubpath()
            ctx.setFillColor(color); ctx.addPath(p); ctx.fillPath()
            circle(ctx, CGPoint(x: c.x, y: c.y + r * 0.42), 2.5, color)
        case "qwen":
            // Tongyi Qwen interconnected diamond/hexagon lattice
            let p = CGMutablePath()
            for i in 0..<6 {
                let a = Double(i) * .pi / 3 - .pi / 6
                let pt = CGPoint(x: c.x + cos(a) * (r * 0.68), y: c.y + sin(a) * (r * 0.68))
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
            ctx.setStrokeColor(color); ctx.setLineWidth(2.4); ctx.addPath(p); ctx.strokePath()
            Draw.centeredText(ctx, "Q", cx: Int(c.x), y: Int(c.y - 7),
                              font: .monospacedSystemFont(ofSize: 12, weight: .bold), color: color)
        case "kimi":
            // Moonshot Kimi crescent moon + star
            circle(ctx, c, r * 0.62, color)
            circle(ctx, CGPoint(x: c.x + r * 0.25, y: c.y - r * 0.18), r * 0.50, bgCol)
            circle(ctx, CGPoint(x: c.x + r * 0.38, y: c.y - r * 0.32), 2.3, popYellow)
        case "glm":
            // Zhipu GLM bold geometric "Z" emblem
            line(ctx, c.x - r * 0.48, c.y - r * 0.45, c.x + r * 0.48, c.y - r * 0.45, color, 2.8)
            line(ctx, c.x + r * 0.48, c.y - r * 0.45, c.x - r * 0.48, c.y + r * 0.45, color, 2.8)
            line(ctx, c.x - r * 0.48, c.y + r * 0.45, c.x + r * 0.48, c.y + r * 0.45, color, 2.8)
        case "grok":
            // xAI Grok bold slash + orbital ring
            ring(ctx, c, r * 0.56, color, 2.0)
            line(ctx, c.x - r * 0.58, c.y + r * 0.58, c.x + r * 0.58, c.y - r * 0.58, color, 3.0)
        default:
            // ByteDance Doubao warm twin-berry / scarf emblem
            circle(ctx, CGPoint(x: c.x - 4.5, y: c.y + 1), 5.5, color)
            circle(ctx, CGPoint(x: c.x + 4.5, y: c.y - 2), 5.5, popPink)
        }
        ctx.restoreGState()
    }

    // MARK: - Right Cabinet: Dedicated `AI GRAND BAR` Multiplier Console (`rouletteRight`)

    private func drawRightGrandBarConsole(_ ctx: CGContext, state: AgentStageState, motion: AgentStageMotion,
                                          time: Double, working: Bool, pressure: Double, release: Bool) {
        let cabRect = CGRect(x: 1532, y: 10, width: 376, height: 460)
        drawCGImage(ctx, ComicSlotAsset.rouletteRight, in: cabRect)

        // 1. Live Jackpot Counter inside the painted pink neon rectangle (local x: 82..294, y: 120..164)
        let jpRect = CGRect(x: cabRect.minX + 82, y: cabRect.minY + 120, width: 212, height: 44)
        fill(ctx, jpRect, radius: 6, color: CGColor(red: 0.06, green: 0.03, blue: 0.10, alpha: 0.96))
        stroke(ctx, jpRect, radius: 6, color: release ? popYellow : popPink, width: 2.2)

        let jpText: String
        if release || state.phase == .cooling {
            jpText = "\(state.activeCombo.badge) \(state.activeCombo.multiplier)"
        } else {
            let pool = 1_000_000 + state.eruptions * 77_700 + state.energy * 3_500 + Int(time * 120) % 1000
            let formatter = NumberFormatter()
            formatter.numberStyle = .decimal
            jpText = formatter.string(from: NSNumber(value: pool)) ?? "\(pool)"
        }
        Draw.centeredText(ctx, jpText, cx: Int(jpRect.midX + 1), y: Int(jpRect.minY + 9),
                          font: .monospacedSystemFont(ofSize: 21, weight: .bold), color: inkBlack)
        Draw.centeredText(ctx, jpText, cx: Int(jpRect.midX), y: Int(jpRect.minY + 8),
                          font: .monospacedSystemFont(ofSize: 21, weight: .bold),
                          color: release ? popYellow : comicWhite)

        // 2. Highlight active Multiplier Box among the 4 painted boxes [×2, ×5, ×10, ×25] (local y: 170..208)
        let multBoxes: [(CGRect, String, CGColor)] = [
            (CGRect(x: cabRect.minX + 74,  y: cabRect.minY + 170, width: 52, height: 38), "×2",  popPink),
            (CGRect(x: cabRect.minX + 130, y: cabRect.minY + 170, width: 52, height: 38), "×5",  popOrange),
            (CGRect(x: cabRect.minX + 186, y: cabRect.minY + 170, width: 52, height: 38), "×10", popCyan),
            (CGRect(x: cabRect.minX + 242, y: cabRect.minY + 170, width: 56, height: 38), "×25", popPurple)
        ]
        let activeMultIdx: Int = if release || state.phase == .cooling {
            switch state.activeCombo {
            case .jackpot:   3
            case .trinity:   3
            case .cnAlliance: 2
            case .twinStars: 1
            case .fullHouse: 0
            }
        } else {
            min(3, state.energy / 5)
        }
        for (idx, item) in multBoxes.enumerated() where idx == activeMultIdx {
            stroke(ctx, item.0.insetBy(dx: -2, dy: -2), radius: 6, color: comicWhite, width: 3.0)
            stroke(ctx, item.0, radius: 5, color: popYellow, width: 2.2)
        }

        // 3. Center Star Crown Emblem: Overlay live Arcade Special Mode Plaque right below the crown (local y: 304)
        let starPlaque = CGRect(x: cabRect.minX + 68, y: cabRect.minY + 302, width: 240, height: 30)
        chamferPlaque(ctx, starPlaque,
                      text: arcadeSpecialModeName(state: state, release: release),
                      fillCol: release ? popYellow : inkBlack,
                      borderCol: release ? inkBlack : popPink,
                      textCol: release ? inkBlack : popYellow, size: 13)

        // 4. Bottom 4 Arcade Push-Buttons (local centers at y = 378, x = 96, 156, 216, 276):
        //    Bind to the 4 real Agent Tool Categories (READ / EDIT / RUN / SEARCH) and flash whichever tool just fired!
        let btnCats: [(AgentToolCategory, String)] = [
            (.read,   "READ"),
            (.edit,   "EDIT"),
            (.run,    "RUN!"),
            (.search, "FIND")
        ]
        let btnX: [CGFloat] = [96, 156, 216, 276]
        let recentPulse = state.pulseAt.values.contains { time - $0 < 0.65 }
        let activeCat = state.lastToolCategory
        for b in 0..<4 {
            let bc = CGPoint(x: cabRect.minX + btnX[b], y: cabRect.minY + 378)
            let isPressed = release ? (Int(time * 12) % 4 == b) : ((recentPulse || working) && btnCats[b].0 == activeCat)
            if isPressed {
                ring(ctx, bc, 24, comicWhite, 3.2)
                ring(ctx, bc, 20, popYellow, 2.2)
            }
            Draw.centeredText(ctx, btnCats[b].1, cx: Int(bc.x), y: Int(bc.y - 6),
                              font: .monospacedSystemFont(ofSize: 10.5, weight: .bold),
                              color: isPressed ? inkBlack : comicWhite)
        }
    }

    private func comboPoints(for combo: SlotComboKind) -> Int {
        switch combo {
        case .jackpot:    77700
        case .trinity:    50000
        case .cnAlliance: 30000
        case .twinStars:  20000
        case .fullHouse:  10000
        }
    }

    private func arcadeSpecialModeName(state: AgentStageState, release: Bool) -> String {
        if release || state.phase == .cooling {
            return switch state.activeCombo {
            case .jackpot(let name): "🔥 天胡满堂红 · \(name) 777×"
            case .trinity:           "👑 硅谷御三家 · 500×"
            case .cnAlliance:        "⚡ 东方星火同盟 · 300×"
            case .twinStars(let n):  "✨ 双星共振送灯 · \(n) 200×"
            case .fullHouse:         "🚂 满编发车连击 · 100×"
            }
        } else if state.phase == .critical {
            return "🚨 算力满载 · 即将开闸送灯!"
        } else {
            let tool = state.lastToolCategory.label
            return "🪙 刚投币[\(tool)] · 累计 \(state.eruptions) 次满贯"
        }
    }

    // MARK: - Primitives

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }

    private func chamferPlaque(_ ctx: CGContext, _ rect: CGRect, text value: String,
                               fillCol: CGColor, borderCol: CGColor, textCol: CGColor, size: CGFloat) {
        let cut: CGFloat = min(8.0, rect.height * 0.26)
        let outerPath = chamferPath(rect, cut: cut)
        let shadowPath = chamferPath(rect.offsetBy(dx: 3, dy: 3), cut: cut)

        ctx.setFillColor(inkBlack); ctx.addPath(shadowPath); ctx.fillPath()

        ctx.saveGState(); ctx.addPath(outerPath); ctx.clip()
        gradient(ctx, rect, colors: [brassRim, brassGold, brassDark])
        ctx.restoreGState()
        ctx.setStrokeColor(inkBlack); ctx.setLineWidth(3.0); ctx.addPath(outerPath); ctx.strokePath()

        let innerRect = rect.insetBy(dx: 3.2, dy: 3.2)
        let innerPath = chamferPath(innerRect, cut: max(2.5, cut - 2.0))
        ctx.saveGState(); ctx.addPath(innerPath); ctx.clip()
        if fillCol == popYellow || fillCol == popPink || fillCol == popCyan || fillCol == popOrange {
            gradient(ctx, innerRect, colors: [fillCol, fillCol.copy(alpha: 0.78)!])
        } else {
            gradient(ctx, innerRect, colors: [gunmetalHi, gunmetalLo])
        }
        ctx.restoreGState()
        ctx.setStrokeColor(borderCol.copy(alpha: 0.88)!); ctx.setLineWidth(1.5); ctx.addPath(innerPath); ctx.strokePath()

        if !value.isEmpty {
            let ty = Int(rect.midY - size * 0.62)
            let cx = Int(rect.midX)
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
