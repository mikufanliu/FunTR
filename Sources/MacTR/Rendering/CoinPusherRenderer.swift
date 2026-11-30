// CoinPusherRenderer.swift — Theme 4: Golden Cyber Coin Pusher & Pachinko Fever (黄金推币机与弹珠狂热)
//
// Dedicated 1920 × 480 full-screen arcade Coin Pusher & Fever Roulette scene combining:
//   1. Layered cel-shaded cabinet art (`CoinPusherAsset.cabinetFrame` + `foregroundLip`)
//   2. Twin Left Semi-Transparent Plasma Chutes (`x: 240..640`) with live tri-agent plasma fluid
//      and tumbling neon coins triggered by working agents & tool pulses (`state.pulseAt`)
//   3. Center Backstage 9-Segment `FEVER` Roulette Wheel (`center ~ (964, 198)`) spinning through
//      all 9 AI Crew Pass heroines and locking onto the winning combo during `erupting`
//   4. Reciprocating Golden Mechanical Pusher Shelf & 3D-Beveled 9-Heroine AI Medallion Bed (`x: 520..1400, y: 275..472`)
//   5. Right `JACKPOT 777 FEVER` Plasma Cannon (`x: 1380..1890`) with energy charge rings (`state.energy / 20`),
//      full-screen Jackpot Coin Fountain during `erupting`, and crisp 5-digit `Total Win` LED counter!
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class CoinPusherRenderer {
    private var backdrop: CGImage?

    private enum SpecialItemKind: Int {
        case none = 0
        case goldTower = 1      // 👑 黄金币塔 (8-layer stacked tower pushed across the bed!)
        case mysteryOrb = 2     // 🔮 幸运扭蛋球 (triggers Backstage Fever Spin when pushed off the cliff!)
        case diamondGem = 3     // 💎 璀璨钻石 (+2500 bonus when pushed off the cliff!)
    }

    private struct BedToken {
        var id: Int
        var xFrac: CGFloat    // -0.82 .. +0.82 across perspective bed width
        var yDepth: CGFloat   // 0.0 (top shelf ~258) .. 1.00 (front cliff lip ~430)
        var vy: CGFloat       // downward velocity when falling off the front cliff (> 1.0)
        var vx: CGFloat       // slight horizontal spread when falling
        let cardIndex: Int
        let kind: AgentKind
        var isGoldChip: Bool
        var specialKind: SpecialItemKind = .none
        var highlightUntil: Double
    }

    /// Physical in-flight coin launched from the Left Plasma Chutes OR Right Jackpot Cannon
    /// that arcs through the air and physically lands on the Coin Bed at `(targetXFrac, targetYDepth)`!
    private struct AirborneShot {
        let id: Int
        let startPt: CGPoint
        let targetXFrac: CGFloat
        let targetYDepth: CGFloat
        let arcHeight: CGFloat
        let cardIndex: Int
        let kind: AgentKind
        let isGoldChip: Bool
        let specialKind: SpecialItemKind
        let fromCannon: Bool
        let spawnTime: Double
        let duration: Double
    }

    /// Floating score popup (`+500`, `🔮 LUCKY SPIN +3000!`, `👑 币塔崩塌 +5000!`) rising from the front drop tray!
    private struct TrayDropPopup {
        let id: Int
        let x: CGFloat
        let y: CGFloat
        let text: String
        let color: CGColor
        let spawnTime: Double
        let duration: Double
    }

    private var bedTokens: [BedToken] = []
    private var fallingTokens: [BedToken] = []
    private var airborneShots: [AirborneShot] = []
    private var trayPopups: [TrayDropPopup] = []
    private var nextTokenID: Int = 1
    private var lastObservedCalls: Int = -1
    private var lastSimTime: Double?
    private var lastPusherPhase: CGFloat = 0
    private var droppedTotalCount: Int = 0
    private var bonusTrayScore: Int = 0
    private var eruptSpawnIndex: Int = 0
    private var lastWorkingSpawnTime: Double = 0
    private var lastDropPopupTime: Double = -10
    private var lastDropProject: String = "FunTR"
    private var lastDropTool: String = "RUN"
    private var lastDropKind: AgentKind = .gemini
    private var luckyGateXFrac: CGFloat = 0.0
    private var luckyGateHitUntil: Double = -10
    private var luckySpinUntil: Double = -10

    private let bgDeep     = CGColor(red: 0.040, green: 0.025, blue: 0.085, alpha: 1)
    private let bgMid      = CGColor(red: 0.105, green: 0.055, blue: 0.195, alpha: 1)
    private let inkBlack   = CGColor(red: 0.035, green: 0.028, blue: 0.055, alpha: 1)
    private let panelDark  = CGColor(red: 0.070, green: 0.055, blue: 0.125, alpha: 1)
    private let comicWhite = CGColor(red: 0.992, green: 0.982, blue: 0.945, alpha: 1)
    private let popYellow  = CGColor(red: 1.000, green: 0.855, blue: 0.120, alpha: 1)
    private let popPink    = CGColor(red: 1.000, green: 0.160, blue: 0.560, alpha: 1)
    private let popCyan    = CGColor(red: 0.060, green: 0.925, blue: 0.985, alpha: 1)
    private let popOrange  = CGColor(red: 1.000, green: 0.460, blue: 0.120, alpha: 1)
    private let popPurple  = CGColor(red: 0.680, green: 0.260, blue: 1.000, alpha: 1)
    private let brassGold  = CGColor(red: 0.890, green: 0.670, blue: 0.220, alpha: 1)
    private let brassDark  = CGColor(red: 0.440, green: 0.285, blue: 0.080, alpha: 1)
    private let brassRim   = CGColor(red: 0.985, green: 0.855, blue: 0.440, alpha: 1)
    private let gunmetalHi = CGColor(red: 0.165, green: 0.140, blue: 0.235, alpha: 0.96)
    private let gunmetalLo = CGColor(red: 0.055, green: 0.045, blue: 0.098, alpha: 0.98)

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

        let shakeAmp: Double = reducedMotion ? 0 : (release ? 2.2 : (state.phase == .critical ? 1.1 : (working ? 0.40 : 0)))
        let sx = sin(t * 67) * shakeAmp
        let sy = cos(t * 53) * shakeAmp * 0.8

        ctx.saveGState()
        ctx.translateBy(x: sx, y: sy)

        // =========================================================================================
        // LAYER 1 (UNDER-GLASS CAVITIES): Drawn BEFORE `CoinPusherAsset.cabinetFrame` so they
        // shine through the semi-transparent glass plasma chutes, backstage wheel window & LED screen!
        // =========================================================================================
        drawUnderGlassPlasmaChutes(ctx, state: state, agents: agents, time: t, working: working,
                                   pressure: pressure, release: release, reducedMotion: reducedMotion)
        drawBackstageFeverWheel(ctx, state: state, motion: motion, time: t,
                                working: working, release: release, reducedMotion: reducedMotion)
        drawUnderGlassTotalWinCounter(ctx, state: state, time: t, release: release)

        // =========================================================================================
        // LAYER 2 (MIDDLE CABINET ART): Hand-painted 1920 × 480 Arcade Coin Pusher Cabinet Frame
        // =========================================================================================
        drawCGImage(ctx, CoinPusherAsset.cabinetFrame, in: CGRect(x: 0, y: 0, width: 1920, height: 480))

        // =========================================================================================
        // LAYER 3 (ACTIVE MECHANICAL STAGE): Physics-Driven Reciprocating Pusher Bar, Accumulating
        // 3D Medallion + Coin Tower + Mystery Orb Heap, Airborne Chute/Cannon Shots, & Cliff Cascade!
        // =========================================================================================
        updateTokenPhysics(state: state, agents: agents, time: t, working: working,
                           release: release, reducedMotion: reducedMotion)
        drawReciprocatingPusherAndCoinBed(ctx, state: state, motion: motion, time: t,
                                          working: working, pressure: pressure,
                                          release: release, reducedMotion: reducedMotion)

        // Composite the foreground lower brass rail & front coin heap lip (`y: 432..480`) over the bed,
        // then draw the Moving Lucky Spin Gate, coins actively cascading OVER the front cliff edge,
        // and Airborne Chute/Cannon Coins arcing onto the bed!
        drawCGImage(ctx, CoinPusherAsset.foregroundLip, in: CGRect(x: 0, y: 340, width: 1920, height: 140))
        drawMovingLuckySpinGate(ctx, time: t, release: release)
        drawCliffFallingTokens(ctx, state: state, time: t, release: release)
        drawAirborneChuteAndCannonShots(ctx, state: state, time: t, release: release)

        drawRightJackpotCannonAndScoreboard(ctx, state: state, motion: motion, time: t,
                                            working: working, pressure: pressure,
                                            release: release, reducedMotion: reducedMotion)

        if !reducedMotion && (release || state.phase == .cooling) {
            drawFullScreenJackpotCoinFountain(ctx, state: state, time: t, release: release)
        }

        // =========================================================================================
        // LAYER 4 (RIVETED BRASS PLAQUE HUD): Chamfered metallic plaques riveted onto the cabinet
        // =========================================================================================
        drawCabinetHUDPlaques(ctx, state: state, motion: motion, agents: agents,
                              time: t, working: working, release: release)

        ctx.restoreGState()

        if demo {
            chamferPlaque(ctx, CGRect(x: 1716, y: 446, width: 188, height: 24),
                          text: "DEMO · 黄金推币狂热", fillCol: inkBlack, borderCol: popYellow, textCol: popYellow, size: 11)
        }
    }

    // MARK: - Cached Backdrop

    private func drawBackdrop(_ ctx: CGContext) {
        if backdrop == nil, let bg = CGContext(data: nil, width: 1920, height: 480, bitsPerComponent: 8,
                                               bytesPerRow: 7680, space: CGColorSpaceCreateDeviceRGB(),
                                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            bg.translateBy(x: 0, y: 480); bg.scaleBy(x: 1, y: -1)
            gradient(bg, CGRect(x: 0, y: 0, width: 1920, height: 480), colors: [bgMid, bgDeep])
            let center = CGPoint(x: 964, y: 200)
            for i in 0..<64 {
                let a = Double(i) * .pi * 2 / 64
                let p1 = CGPoint(x: center.x + cos(a) * 180, y: center.y + sin(a) * 180)
                let p2 = CGPoint(x: center.x + cos(a + 0.015) * 1120, y: center.y + sin(a + 0.015) * 1120)
                let p3 = CGPoint(x: center.x + cos(a - 0.015) * 1120, y: center.y + sin(a - 0.015) * 1120)
                let wedge = CGMutablePath()
                wedge.addLines(between: [p1, p2, p3])
                wedge.closeSubpath()
                bg.setFillColor((i % 2 == 0 ? popPink : popCyan).copy(alpha: 0.06)!)
                bg.addPath(wedge); bg.fillPath()
            }
            backdrop = bg.makeImage()
        }
        if let backdrop {
            ctx.saveGState(); ctx.translateBy(x: 0, y: 480); ctx.scaleBy(x: 1, y: -1)
            ctx.draw(backdrop, in: CGRect(x: 0, y: 0, width: 1920, height: 480)); ctx.restoreGState()
        }
    }

    // MARK: - 1. Twin Left Plasma Coin-Drop Chutes (`x: 240..640`) Under-Glass Fluid & Live Falling Coins

    private func drawUnderGlassPlasmaChutes(_ ctx: CGContext, state: AgentStageState, agents: [AgentEntry],
                                            time: Double, working: Bool, pressure: Double,
                                            release: Bool, reducedMotion: Bool) {
        // Two tilted glass chutes in `CoinPusherAsset.cabinetFrame`:
        //   Chute 0 (Left Magenta/Gemini-Claude): top (362, 104) -> bottom (488, 292), half-width = 39
        //   Chute 1 (Right Cyan/Codex):           top (496, 104) -> bottom (602, 284), half-width = 33
        let chutes: [(top: CGPoint, bot: CGPoint, hw: CGFloat, baseCol: CGColor, hiCol: CGColor)] = [
            (CGPoint(x: 362, y: 102), CGPoint(x: 488, y: 292), 40, popPink, popOrange),
            (CGPoint(x: 496, y: 102), CGPoint(x: 602, y: 284), 34, popCyan, popPurple)
        ]

        let fillFrac = max(0.18, release ? 1.0 : state.fill)

        for (cIdx, chute) in chutes.enumerated() {
            ctx.saveGState()
            let path = CGMutablePath()
            path.move(to: CGPoint(x: chute.top.x - chute.hw, y: chute.top.y))
            path.addLine(to: CGPoint(x: chute.top.x + chute.hw, y: chute.top.y))
            path.addLine(to: CGPoint(x: chute.bot.x + chute.hw + 4, y: chute.bot.y))
            path.addLine(to: CGPoint(x: chute.bot.x - chute.hw - 4, y: chute.bot.y))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.clip()

            // Dark backing inside glass tube
            let bbox = CGRect(x: min(chute.top.x, chute.bot.x) - chute.hw - 10,
                              y: chute.top.y - 6,
                              width: abs(chute.bot.x - chute.top.x) + chute.hw * 2 + 20,
                              height: chute.bot.y - chute.top.y + 12)
            fill(ctx, bbox, radius: 0, color: inkBlack)

            // Live rising plasma energy level inside the chute
            let fluidTopY = chute.bot.y - (chute.bot.y - chute.top.y) * CGFloat(fillFrac)
            let fluidRect = CGRect(x: bbox.minX, y: fluidTopY, width: bbox.width, height: chute.bot.y - fluidTopY + 8)
            gradient(ctx, fluidRect, colors: [
                (release ? popYellow : chute.hiCol).copy(alpha: 0.90)!,
                chute.baseCol.copy(alpha: 0.95)!
            ])
            line(ctx, bbox.minX, fluidTopY, bbox.maxX, fluidTopY, comicWhite, 2.5)

            // Crackling central plasma lightning spine & falling coins inside the glass tube!
            // Strictly driven by real AI activity (`working` / `recentPulse` / `release`) — completely calm when all agents are idle!
            if !reducedMotion {
                let activeChuteKind: AgentKind = (cIdx == 0) ? .claude : .codex
                let chuteActive = release
                    || agents.contains(where: { $0.isWorking && (($0.kind == .codex) == (cIdx == 1)) })
                    || state.pulseAt.values.contains(where: { time - $0 < 1.1 })
                if chuteActive {
                    let segs = 10
                    var prev = chute.top
                    for s in 1...segs {
                        let u = CGFloat(s) / CGFloat(segs)
                        let jitter = (s == segs) ? 0 : CGFloat(sin(time * 24 + Double(s * 3 + cIdx * 7))) * (release ? 11.0 : 6.0)
                        let cur = CGPoint(
                            x: chute.top.x + (chute.bot.x - chute.top.x) * u + jitter,
                            y: chute.top.y + (chute.bot.y - chute.top.y) * u
                        )
                        line(ctx, prev.x, prev.y, cur.x, cur.y, release ? popYellow : chute.baseCol, 4.5)
                        line(ctx, prev.x, prev.y, cur.x, cur.y, comicWhite, 1.8)
                        prev = cur
                    }

                    // Stream of tokens tumbling down the active chute while AI is outputting or calling tools!
                    let streamCount = release ? 3 : 2
                    for k in 0..<streamCount {
                        let phase = (time * (release ? 2.5 : 1.65) + Double(k) / Double(streamCount) + Double(cIdx) * 0.31)
                            .truncatingRemainder(dividingBy: 1.0)
                        let u = CGFloat(phase)
                        let cx = chute.top.x + (chute.bot.x - chute.top.x) * u + CGFloat(sin(Double(u) * .pi * 3)) * 6.0
                        let cy = chute.top.y + (chute.bot.y - chute.top.y) * u
                        let cCol = release ? popYellow : agentColor(activeChuteKind)
                        line(ctx, cx - 10, cy - 16, cx, cy, cCol.copy(alpha: 0.80)!, 3.2)
                        circle(ctx, CGPoint(x: cx - 5, y: cy - 9), 2.8, comicWhite)
                        Self.drawUnifiedArcadeToken(
                            ctx,
                            center: CGPoint(x: cx, y: cy),
                            rx: 15.5,
                            ry: 13.0,
                            thickness: 3.5,
                            cardIndex: (state.totalObservedCalls + k * 2 + cIdx * 3) % 9,
                            rimColor: cCol,
                            highlight: true
                        )
                    }
                }
            }
            ctx.restoreGState()
        }
    }

    // Chute exit coin drops & pulse bursts (`state.pulseAt` or `working`) splashing onto the upper pusher shelf (`x: 390..860, y: 255..310`)
    private func drawChuteExitTumblingCoins(_ ctx: CGContext, state: AgentStageState, agents: [AgentEntry],
                                            time: Double, working: Bool, release: Bool, reducedMotion: Bool) {
        guard !reducedMotion else { return }

        let chuteStarts = [CGPoint(x: 472, y: 266), CGPoint(x: 590, y: 260)]
        let bedTargets  = [CGPoint(x: 745, y: 274), CGPoint(x: 865, y: 272)]

        // 1. Explicit tool pulse coins (`state.pulseAt`) shooting out of the twin chute mouths onto the upper shelf!
        for (idx, (id, at)) in state.pulseAt.enumerated() {
            let age = time - at
            guard age >= 0 && age < 0.85 else { continue }
            let p = CGFloat(age / 0.85)
            let kind = agents.first(where: { $0.id == id })?.kind ?? state.lastPulseKind
            let cIdx = (kind == .codex) ? 1 : 0
            let p0 = chuteStarts[cIdx]
            let p1 = bedTargets[cIdx]
            let cx = p0.x + (p1.x - p0.x) * p
            let cy = p0.y + (p1.y - p0.y) * p - sin(p * .pi) * 38.0
            let col = agentColor(kind)
            let cardIdx = (state.totalObservedCalls + idx) % 9

            for s in 1...3 {
                let trailP = max(0, p - CGFloat(s) * 0.08)
                let tx = p0.x + (p1.x - p0.x) * trailP
                let ty = p0.y + (p1.y - p0.y) * trailP - sin(trailP * .pi) * 38.0
                circle(ctx, CGPoint(x: tx, y: ty), CGFloat(9 - s * 2), col.copy(alpha: 0.78)!)
            }
            drawHeroineMedallionCoin(ctx, center: CGPoint(x: cx, y: cy), rx: 24, ry: 16, thickness: 5.5,
                                     cardIndex: cardIdx, rimColor: col, highlight: true)
        }

        // 2. While any AI agent is actively outputting (`working`), continuously arc tokens from that agent's chute onto the upper shelf!
        let workingAgents = agents.filter(\.isWorking)
        for (wIdx, agent) in workingAgents.prefix(2).enumerated() {
            let cIdx = (agent.kind == .codex) ? 1 : 0
            let u = CGFloat((time * 1.45 + Double(wIdx) * 0.48).truncatingRemainder(dividingBy: 1.0))
            let p0 = chuteStarts[cIdx]
            let p1 = bedTargets[cIdx]
            let cx = p0.x + (p1.x - p0.x) * u
            let cy = p0.y + (p1.y - p0.y) * u - sin(u * .pi) * 30.0
            let col = agentColor(agent.kind)
            let cardIdx = (Int(time * 2) + wIdx * 3 + state.totalObservedCalls) % 9
            line(ctx, p0.x, p0.y, cx, cy, col.copy(alpha: 0.55)!, 2.8)
            drawHeroineMedallionCoin(ctx, center: CGPoint(x: cx, y: cy), rx: 22, ry: 15, thickness: 5.0,
                                     cardIndex: cardIdx, rimColor: col, highlight: true)
        }
    }

    // MARK: - 2. Center Backstage 9-Segment `FEVER` Roulette Wheel (`center ~ (964, 198)`)

    private func drawBackstageFeverWheel(_ ctx: CGContext, state: AgentStageState, motion: AgentStageMotion,
                                         time: Double, working: Bool, release: Bool, reducedMotion: Bool) {
        // The backstage wheel window sits at (964, 198) with semi-axes rx = 128, ry = 66 (clipped at y: 132..234)
        let center = CGPoint(x: 964, y: 198)
        let rx: CGFloat = 126.0
        let ry: CGFloat = 64.0
        let segCount = 9
        let segAngle = (.pi * 2.0) / Double(segCount)

        ctx.saveGState()
        ctx.clip(to: CGRect(x: 810, y: 128, width: 310, height: 108))

        // Deep neon cavity backing
        fill(ctx, CGRect(x: 810, y: 128, width: 310, height: 108), radius: 0, color: inkBlack)

        // Wheel rotation angle: spins when AI is working/pulsing (`motion.wheelAngle`) OR when a Mystery Orb / Lucky Gate triggered a bonus spin (`time < luckySpinUntil`)!
        let targetCardIdx = state.stopCardIndices[0]
        let baseAngle: Double
        if release || state.phase == .cooling {
            // Lock winning segment `targetCardIdx` right at the top pointer (-pi / 2)
            baseAngle = -.pi / 2.0 - (Double(targetCardIdx) + 0.5) * segAngle
        } else if time < luckySpinUntil {
            baseAngle = time * 11.5
        } else {
            baseAngle = motion.wheelAngle * 3.2
        }

        // Draw 9 perspective-squashed wedges (1 for each AI Crew Pass heroine!)
        for i in 0..<segCount {
            let a0 = baseAngle + Double(i) * segAngle
            let a1 = a0 + segAngle
            let aMid = (a0 + a1) * 0.5
            let card = CrewPassAsset.card(at: i)
            let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
            let isWinner = (release || state.phase == .cooling) && (i == targetCardIdx)

            let wedge = CGMutablePath()
            wedge.move(to: center)
            let steps = 8
            for s in 0...steps {
                let a = a0 + (a1 - a0) * Double(s) / Double(steps)
                wedge.addLine(to: CGPoint(x: center.x + CGFloat(cos(a)) * rx,
                                          y: center.y + CGFloat(sin(a)) * ry))
            }
            wedge.closeSubpath()

            ctx.setFillColor(isWinner ? popYellow : brandCol.copy(alpha: 0.88)!)
            ctx.addPath(wedge); ctx.fillPath()
            ctx.setStrokeColor(inkBlack); ctx.setLineWidth(2.2)
            ctx.addPath(wedge); ctx.strokePath()

            // Heroine Code & Mini Portrait Badge at 68% radius of the wedge
            let lx = center.x + CGFloat(cos(aMid)) * (rx * 0.68)
            let ly = center.y + CGFloat(sin(aMid)) * (ry * 0.68)

            // Mini circular heroine portrait inside the roulette wedge
            let pR: CGFloat = isWinner ? 13.0 : 10.5
            let pRect = CGRect(x: lx - pR, y: ly - pR, width: pR * 2, height: pR * 2)
            ctx.saveGState()
            ctx.addPath(CGPath(ellipseIn: pRect, transform: nil))
            ctx.clip()
            drawCGImage(ctx, card.image, in: pRect)
            ctx.restoreGState()
            ring(ctx, CGPoint(x: lx, y: ly), pR, isWinner ? comicWhite : inkBlack, isWinner ? 2.5 : 1.6)

            // Code tag next to portrait
            let tx = center.x + CGFloat(cos(aMid)) * (rx * 0.40)
            let ty = center.y + CGFloat(sin(aMid)) * (ry * 0.40)
            Draw.centeredText(ctx, card.code, cx: Int(tx), y: Int(ty - 5),
                              font: .monospacedSystemFont(ofSize: isWinner ? 10.5 : 9.0, weight: .bold),
                              color: isWinner ? inkBlack : comicWhite)
        }

        // Chasing 24-LED Neon Ring around the outer wheel perimeter
        for led in 0..<24 {
            let a = Double(led) * (.pi * 2.0 / 24.0)
            let lx = center.x + CGFloat(cos(a)) * (rx - 5)
            let ly = center.y + CGFloat(sin(a)) * (ry - 3)
            let lit = (Int(time * (release ? 18 : 8)) + led) % 3 == 0
            circle(ctx, CGPoint(x: lx, y: ly), lit ? 3.2 : 2.0, lit ? (release ? popYellow : comicWhite) : inkBlack)
        }

        // Center Hub ("FEVER" / Winning Multiplier)
        let hubRx: CGFloat = 44.0
        let hubRy: CGFloat = 21.0
        let hubRect = CGRect(x: center.x - hubRx, y: center.y - hubRy, width: hubRx * 2, height: hubRy * 2)
        ctx.setFillColor(release ? popYellow : inkBlack)
        ctx.fillEllipse(in: hubRect)
        ctx.setStrokeColor(release ? inkBlack : popPink)
        ctx.setLineWidth(2.8)
        ctx.strokeEllipse(in: hubRect)

        let hubText = (release || state.phase == .cooling) ? state.activeCombo.multiplier : "FEVER"
        Draw.centeredText(ctx, hubText, cx: Int(center.x), y: Int(center.y - 7),
                          font: .monospacedSystemFont(ofSize: 12.5, weight: .bold),
                          color: release ? inkBlack : popYellow)

        // Top Golden Pointer Arrow at (964, 138) pointing down at the winning segment
        let ptr = CGMutablePath()
        ptr.addLines(between: [
            CGPoint(x: center.x - 10, y: 133),
            CGPoint(x: center.x + 10, y: 133),
            CGPoint(x: center.x,      y: 149)
        ])
        ptr.closeSubpath()
        ctx.setFillColor(popYellow); ctx.addPath(ptr); ctx.fillPath()
        ctx.setStrokeColor(inkBlack); ctx.setLineWidth(2.2); ctx.addPath(ptr); ctx.strokePath()

        ctx.restoreGState()
    }

    // MARK: - 3. Real AI-Driven Coin Pusher Physics, Special Items & Airborne Cannon/Chute Landing (`x: 520..1400, y: 260..476`)

    private func seedInitialBed(at time: Double) {
        bedTokens.removeAll()
        fallingTokens.removeAll()
        airborneShots.removeAll()
        trayPopups.removeAll()
        nextTokenID = 1

        // Seed a rich multi-layer initial heap of tokens + 2 Golden Coin Towers (`黄金币塔`) + 2 Mystery Orbs (`幸运扭蛋球`) + 2 Diamond Gems (`璀璨蓝钻`)
        // distributed from the upper shelf (`yDepth: 0.08..0.22`) down to the front cliff (`yDepth: 0.30..0.90`)
        let rows: [(yDepth: CGFloat, count: Int)] = [
            (0.11, 5), // Riding on top of the reciprocating upper shelf
            (0.21, 6), // Near the front lip of the upper shelf
            (0.36, 6), // Upper-mid lower bed
            (0.54, 7), // Mid lower bed
            (0.72, 7), // Lower-front showcase bed
            (0.88, 5)  // Teetering right near the front cliff lip (`yDepth = 0.94`)
        ]
        for (rIdx, row) in rows.enumerated() {
            for k in 0..<row.count {
                let frac = -0.76 + CGFloat(k) * (1.52 / CGFloat(max(1, row.count - 1)))
                let jitterX = CGFloat(((rIdx * 7 + k * 13) % 11) - 5) * 0.014
                let jitterY = CGFloat(((rIdx * 5 + k * 9) % 7) - 3) * 0.012
                let id = nextTokenID; nextTokenID += 1
                let cardIdx = (rIdx * 3 + k * 2) % 9
                let kind: AgentKind = (id % 3 == 0) ? .gemini : ((id % 3 == 1) ? .codex : .claude)
                if k < row.count - 1 {
                    let goldID = nextTokenID; nextTokenID += 1
                    bedTokens.append(BedToken(
                        id: goldID,
                        xFrac: max(-0.80, min(0.80, frac + 0.09 + jitterX * 0.5)),
                        yDepth: max(0.05, min(0.91, row.yDepth - 0.03 + jitterY)),
                        vy: 0, vx: 0,
                        cardIndex: (cardIdx + 4) % 9,
                        kind: kind,
                        isGoldChip: true,
                        specialKind: .none,
                        highlightUntil: 0
                    ))
                }
                // Place iconic Arcade Special Prizes right in the coin heap!
                var special: SpecialItemKind = .none
                if rIdx == 3 && (k == 2 || k == 4) {
                    special = .goldTower
                } else if rIdx == 2 && (k == 1 || k == 4) {
                    special = .mysteryOrb
                } else if rIdx == 4 && (k == 1 || k == 5) {
                    special = .diamondGem
                }
                bedTokens.append(BedToken(
                    id: id,
                    xFrac: max(-0.78, min(0.78, frac + jitterX)),
                    yDepth: max(0.06, min(0.92, row.yDepth + jitterY)),
                    vy: 0, vx: 0,
                    cardIndex: cardIdx,
                    kind: kind,
                    isGoldChip: false,
                    specialKind: special,
                    highlightUntil: 0
                ))
            }
        }
    }

    /// Launches a physical airborne coin/prize from the Left Plasma Chutes OR Right Jackpot Cannon (`(1825, 198)`),
    /// which arcs across the stage and physically lands on the Coin Bed when `duration` elapses!
    private func launchAirborneCoin(kind: AgentKind, cardIndex: Int, time: Double,
                                    fromCannon: Bool, special: SpecialItemKind = .none, isGoldChip: Bool = false) {
        let id = nextTokenID; nextTokenID += 1
        let startPt: CGPoint
        let targetXFrac: CGFloat
        let targetYDepth: CGFloat
        let arcH: CGFloat
        let dur: Double

        if fromCannon {
            // Blasted out of the Right Jackpot 777 Cannon Muzzle `(1825, 198)` right onto the upper/mid coin bed!
            startPt = CGPoint(x: 1825, y: 198)
            let spread = CGFloat(((id * 43) % 140) - 70) / 100.0 // -0.70 .. +0.70
            targetXFrac = max(-0.76, min(0.76, spread))
            targetYDepth = 0.08 + CGFloat((id * 29) % 42) * 0.01 // 0.08 .. 0.50 on the upper shelf & mid bed!
            arcH = 75.0 + CGFloat((id * 17) % 65)
            dur = 0.48
        } else {
            // Shot out of Left Chute 0 (`Gemini`/`Claude` at `478, 268`) or Chute 1 (`Codex` at `592, 262`) onto the upper shelf!
            startPt = (kind == .codex) ? CGPoint(x: 592, y: 262) : CGPoint(x: 478, y: 268)
            let laneSpread = CGFloat((id * 37) % 100) / 100.0
            let baseX: CGFloat = switch kind {
            case .gemini: -0.68 + laneSpread * 1.15
            case .claude: -0.58 + laneSpread * 1.20
            case .codex:  -0.42 + laneSpread * 1.16
            }
            targetXFrac = max(-0.76, min(0.76, baseX))
            targetYDepth = 0.06 + CGFloat((id * 19) % 12) * 0.011
            arcH = 36.0 + CGFloat((id * 13) % 18)
            dur = 0.42
        }

        airborneShots.append(AirborneShot(
            id: id,
            startPt: startPt,
            targetXFrac: targetXFrac,
            targetYDepth: targetYDepth,
            arcHeight: arcH,
            cardIndex: cardIndex % 9,
            kind: kind,
            isGoldChip: isGoldChip,
            specialKind: special,
            fromCannon: fromCannon,
            spawnTime: time,
            duration: dur
        ))
    }

    private func spawnTokenDirectlyOnShelf(kind: AgentKind, cardIndex: Int, at time: Double, highlight: Bool) {
        let id = nextTokenID; nextTokenID += 1
        let laneSpread = CGFloat(((id * 37) % 100)) / 100.0
        let xFrac = max(-0.76, min(0.76, -0.68 + laneSpread * 1.36))
        let yDepth = 0.06 + CGFloat((id * 19) % 10) * 0.011
        bedTokens.append(BedToken(
            id: id,
            xFrac: xFrac,
            yDepth: yDepth,
            vy: 0, vx: 0,
            cardIndex: cardIndex % 9,
            kind: kind,
            isGoldChip: (id % 4 == 0),
            specialKind: .none,
            highlightUntil: highlight ? time + 2.2 : 0
        ))
    }

    private func updateTokenPhysics(state: AgentStageState, agents: [AgentEntry], time: Double,
                                    working: Bool, release: Bool, reducedMotion: Bool) {
        if bedTokens.isEmpty || lastObservedCalls < 0 {
            seedInitialBed(at: time)
            lastObservedCalls = state.totalObservedCalls
            lastSimTime = time
        }

        let dt = min(0.10, max(0.0, time - (lastSimTime ?? time)))
        lastSimTime = time

        // Oscillate the front Moving Lucky Spin Gate (`[🎰 SPIN GATE]`) across `xFrac = -0.58 .. +0.58`!
        luckyGateXFrac = CGFloat(sin(time * 1.25)) * 0.56

        // 1. Spawn new physical airborne coins from real AI Tool Calls (`state.totalObservedCalls`)
        //    AND continuous token stream while any AI Agent is actively thinking/outputting (`working`)!
        if state.totalObservedCalls < lastObservedCalls {
            lastObservedCalls = state.totalObservedCalls
        }
        let activeEntry = agents.first(where: \.isWorking) ?? agents.first
        let newCalls = min(6, state.totalObservedCalls - lastObservedCalls)
        if newCalls > 0 {
            for k in 0..<newCalls {
                let seq = lastObservedCalls + k + 1
                let cardIdx = AgentStageState.pickCardIndex(
                    toolID: "live-\(seq)",
                    category: state.lastToolCategory,
                    kind: state.lastPulseKind,
                    seq: seq
                )
                // Every 6th tool call drops a special prize (`黄金币塔` / `幸运扭蛋球` / `璀璨钻石`)!
                let special: SpecialItemKind = switch seq % 12 {
                case 0: .goldTower
                case 4: .mysteryOrb
                case 8: .diamondGem
                default: .none
                }
                launchAirborneCoin(kind: state.lastPulseKind, cardIndex: cardIdx, time: time + Double(k) * 0.06,
                                   fromCannon: false, special: special, isGoldChip: false)
                launchAirborneCoin(kind: state.lastPulseKind, cardIndex: (cardIdx + 3) % 9, time: time + Double(k) * 0.06 + 0.03,
                                   fromCannon: false, special: .none, isGoldChip: true)
            }
            lastObservedCalls = state.totalObservedCalls
            lastDropPopupTime = time
            lastDropProject = activeEntry?.project ?? state.lastPulseKind.rawValue
            lastDropTool = state.lastToolCategory.label
            lastDropKind = state.lastPulseKind
        } else if working && (time - lastWorkingSpawnTime >= 1.15) {
            // While an AI Agent is actively generating output / running a command,
            // launch a physical coin out of its chute every 1.15s onto the upper shelf!
            lastWorkingSpawnTime = time
            let wKind = activeEntry?.kind ?? state.lastPulseKind
            let cIdx = (nextTokenID + state.energy) % 9
            let special: SpecialItemKind = (nextTokenID % 9 == 0) ? .mysteryOrb : ((nextTokenID % 13 == 0) ? .goldTower : .none)
            launchAirborneCoin(kind: wKind, cardIndex: cIdx, time: time,
                               fromCannon: false, special: special, isGoldChip: false)
            lastDropPopupTime = time
            lastDropProject = activeEntry?.project ?? wKind.rawValue
            lastDropTool = activeEntry?.toolSignal?.name.uppercased() ?? "OUTPUT"
            lastDropKind = wKind
        }

        // 2. During `erupting` (20/20 FEVER), the Right Jackpot 777 Cannon (`(1825, 198)`) blasts a rapid-fire
        //    barrage of coins & coin towers that arc across the screen and ACTUALLY LAND on the Coin Bed!
        if release {
            let targetEruptSpawns = Int(state.phaseTime * 9.0)
            if targetEruptSpawns > eruptSpawnIndex {
                for s in eruptSpawnIndex..<targetEruptSpawns {
                    let cIdx = state.stopCardIndices[s % 3]
                    let sp: SpecialItemKind = (s % 7 == 0) ? .goldTower : ((s % 5 == 0) ? .diamondGem : .none)
                    launchAirborneCoin(kind: state.lastPulseKind, cardIndex: cIdx, time: time,
                                       fromCannon: true, special: sp, isGoldChip: (s % 3 == 1))
                }
                eruptSpawnIndex = targetEruptSpawns
            }
        } else {
            eruptSpawnIndex = 0
        }

        // 3. Advance Airborne Chute & Cannon Coins: when they reach `u >= 1.0`, they physically insert into `bedTokens`
        //    at `(shot.targetXFrac, shot.targetYDepth)` and impart a forward landing impulse to nearby coins!
        var stillAirborne: [AirborneShot] = []
        for shot in airborneShots {
            if time - shot.spawnTime >= shot.duration {
                let landedID = nextTokenID; nextTokenID += 1
                bedTokens.append(BedToken(
                    id: landedID,
                    xFrac: shot.targetXFrac,
                    yDepth: shot.targetYDepth,
                    vy: 0, vx: 0,
                    cardIndex: shot.cardIndex,
                    kind: shot.kind,
                    isGoldChip: shot.isGoldChip,
                    specialKind: shot.specialKind,
                    highlightUntil: time + 2.0
                ))
                // Landing shockwave: coins near the landing spot get nudged forward!
                for i in bedTokens.indices {
                    if abs(bedTokens[i].xFrac - shot.targetXFrac) < 0.16 && abs(bedTokens[i].yDepth - shot.targetYDepth) < 0.12 {
                        bedTokens[i].yDepth += shot.fromCannon ? 0.032 : 0.018
                    }
                }
            } else {
                stillAirborne.append(shot)
            }
        }
        airborneShots = stillAirborne
        trayPopups.removeAll { time - $0.spawnTime > $0.duration }

        guard !reducedMotion, dt > 0.0001 else { return }

        // 4. Reciprocating Pusher Bar Kinematics:
        //    Active whenever AI is working, pulsing, erupting, or while airborne coins are landing!
        let recentPulse = state.pulseAt.values.contains { time - $0 < 1.3 } || !airborneShots.isEmpty || (time < luckySpinUntil)
        let pusherActive = working || recentPulse || release || state.phase == .critical
        let freq = release ? 6.0 : 3.6
        let pusherPhase: CGFloat
        let deltaPush: CGFloat
        if pusherActive {
            let rawSin = sin(time * freq)
            pusherPhase = CGFloat((rawSin + 1.0) * 0.5)
            deltaPush = max(0.0, pusherPhase - lastPusherPhase)
            lastPusherPhase = pusherPhase
        } else {
            pusherPhase = lastPusherPhase + (0.15 - lastPusherPhase) * min(1.0, CGFloat(dt * 4.0))
            deltaPush = 0.0
            lastPusherPhase = pusherPhase
        }
        let pusherFrontDepth: CGFloat = 0.20 + pusherPhase * (release ? 0.16 : 0.12)

        // 5. Push & Cascade Physics across the Coin Bed
        let crowdFactor = CGFloat(max(0, bedTokens.count - 34)) * 0.0065
        let waveDrive = deltaPush * (release ? 1.45 : (0.66 + crowdFactor))

        for i in bedTokens.indices {
            if bedTokens[i].yDepth < 0.24 {
                bedTokens[i].yDepth += deltaPush * 0.58 + CGFloat(dt) * (working || release ? 0.042 : 0.008)
            } else if bedTokens[i].yDepth < pusherFrontDepth + 0.06 {
                bedTokens[i].yDepth = max(bedTokens[i].yDepth, pusherFrontDepth + 0.03) + waveDrive * 0.88
            } else {
                let transmission: CGFloat = bedTokens[i].yDepth < 0.68 ? 0.70 : 0.58
                bedTokens[i].yDepth += waveDrive * transmission
            }
        }

        // Pairwise longitudinal pressure relaxation: back coins physically shove front coins toward the cliff edge!
        let count = bedTokens.count
        if count > 1 {
            for i in 0..<count {
                for j in (i + 1)..<count {
                    let dx = bedTokens[j].xFrac - bedTokens[i].xFrac
                    guard abs(dx) < 0.125 else { continue }
                    let dy = bedTokens[j].yDepth - bedTokens[i].yDepth
                    let minSep: CGFloat = 0.058
                    if abs(dy) < minSep {
                        let overlap = (minSep - abs(dy)) * 0.40
                        if bedTokens[i].yDepth < bedTokens[j].yDepth {
                            bedTokens[j].yDepth += overlap * 0.84
                            bedTokens[i].yDepth = max(0.06, bedTokens[i].yDepth - overlap * 0.16)
                        } else {
                            bedTokens[i].yDepth += overlap * 0.84
                            bedTokens[j].yDepth = max(0.06, bedTokens[j].yDepth - overlap * 0.16)
                        }
                        let nudge: CGFloat = (dx >= 0 ? 0.003 : -0.003)
                        bedTokens[j].xFrac = max(-0.80, min(0.80, bedTokens[j].xFrac + nudge))
                        bedTokens[i].xFrac = max(-0.80, min(0.80, bedTokens[i].xFrac - nudge))
                    }
                }
            }
        }

        // 6. Front Cliff Edge (`yDepth >= 0.90`, aligned with the painted brass cliff so coins NEVER clip through the bottom rail!):
        //    Coins crossing `0.90` tip over the brass cliff (`yDepth -> 1.00`), check if they land in the Moving Lucky Spin Gate (`abs(xFrac - luckyGateXFrac) < 0.18`),
        //    and trigger special Coin Tower / Mystery Orb / Diamond bonuses!
        var remainingBed: [BedToken] = []
        remainingBed.reserveCapacity(bedTokens.count)
        for var tok in bedTokens {
            if tok.yDepth >= 0.90 {
                tok.yDepth = 1.00
                tok.vy = 0.78 + (release ? 0.45 : 0.18)
                tok.vx = tok.xFrac * 0.16
                fallingTokens.append(tok)
                droppedTotalCount += 1
                handleTokenDroppedOffCliff(tok, at: time)
            } else {
                remainingBed.append(tok)
            }
        }
        bedTokens = remainingBed

        if bedTokens.count < 32 {
            let need = 34 - bedTokens.count
            for _ in 0..<need {
                spawnTokenDirectlyOnShelf(kind: state.lastPulseKind, cardIndex: nextTokenID % 9, at: time, highlight: false)
            }
        } else if bedTokens.count > 72 {
            bedTokens.sort { $0.yDepth < $1.yDepth }
            while bedTokens.count > 72 {
                var front = bedTokens.removeLast()
                front.yDepth = 1.00
                front.vy = 0.88
                front.vx = front.xFrac * 0.18
                fallingTokens.append(front)
                droppedTotalCount += 1
                handleTokenDroppedOffCliff(front, at: time)
            }
        }

        // 7. Advance falling cliff coins under gravity (`yDepth` from `1.00` -> `1.38` into the bottom collection tray)
        var activeFalling: [BedToken] = []
        for var f in fallingTokens {
            f.vy += CGFloat(dt) * 4.2
            f.yDepth += f.vy * CGFloat(dt)
            f.xFrac += f.vx * CGFloat(dt)
            if f.yDepth < 1.38 {
                activeFalling.append(f)
            }
        }
        fallingTokens = activeFalling
    }

    private func addTrayPopup(x: CGFloat, y: CGFloat, text: String, color: CGColor, time: Double, duration: Double, replaceLowPriority: Bool) {
        if replaceLowPriority {
            trayPopups.removeAll { abs($0.x - x) < 150 || $0.text == "+500" }
        } else {
            guard !trayPopups.contains(where: { abs($0.x - x) < 135 }) && trayPopups.count < 2 else { return }
        }
        if trayPopups.count >= 3 {
            trayPopups.removeFirst()
        }
        trayPopups.append(TrayDropPopup(
            id: nextTokenID, x: x, y: y,
            text: text, color: color,
            spawnTime: time, duration: duration
        ))
        nextTokenID += 1
    }

    private func handleTokenDroppedOffCliff(_ tok: BedToken, at time: Double) {
        let dropX = 964.0 + tok.xFrac * 515.0
        let hitLuckyGate = abs(tok.xFrac - luckyGateXFrac) < 0.19

        switch tok.specialKind {
        case .goldTower:
            // Golden Coin Tower collapses over the cliff -> +500 GOLD & showers 5 extra falling gold coins!
            bonusTrayScore += 500
            addTrayPopup(x: dropX, y: 422, text: "👑 黄金币塔崩塌 +500!", color: popYellow,
                         time: time, duration: 1.15, replaceLowPriority: true)
            for k in -2...2 {
                var extra = tok
                extra.id = nextTokenID; nextTokenID += 1
                extra.specialKind = .none
                extra.isGoldChip = (k % 2 != 0)
                extra.xFrac = max(-0.80, min(0.80, tok.xFrac + CGFloat(k) * 0.055))
                extra.yDepth = 1.00 + CGFloat(abs(k)) * 0.03
                extra.vy = 0.85 + CGFloat(abs(k)) * 0.15
                fallingTokens.append(extra)
            }

        case .mysteryOrb:
            // Mystery Orb pushed off the cliff -> Triggers Backstage Lucky Wheel Spin & Cannon Salvo!
            bonusTrayScore += 300
            luckySpinUntil = time + 2.8
            luckyGateHitUntil = time + 1.4
            addTrayPopup(x: dropX, y: 422, text: "🔮 扭蛋落袋 · 炮台连射 +300!", color: popCyan,
                         time: time, duration: 1.20, replaceLowPriority: true)
            for s in 0..<3 {
                launchAirborneCoin(kind: tok.kind, cardIndex: (tok.cardIndex + s * 2) % 9,
                                   time: time + Double(s) * 0.08, fromCannon: true,
                                   special: s == 1 ? .diamondGem : .none, isGoldChip: false)
            }

        case .diamondGem:
            bonusTrayScore += 250
            addTrayPopup(x: dropX, y: 424, text: "💎 璀璨蓝钻落袋 +250!", color: popCyan,
                         time: time, duration: 1.05, replaceLowPriority: true)

        case .none:
            if hitLuckyGate {
                bonusTrayScore += 150
                luckyGateHitUntil = time + 0.95
                luckySpinUntil = max(luckySpinUntil, time + 1.6)
                addTrayPopup(x: dropX, y: 424, text: "🎰 命中LUCKY兜 +150!", color: popYellow,
                             time: time, duration: 0.90, replaceLowPriority: false)
            } else if !tok.isGoldChip {
                addTrayPopup(x: dropX, y: 426, text: "+50", color: popYellow,
                             time: time, duration: 0.65, replaceLowPriority: false)
            }
        }
    }

    private func screenPoint(forXFrac xFrac: CGFloat, yDepth d: CGFloat, pushOffset: CGFloat = 0) -> CGPoint {
        let clamped = max(0.0, min(1.40, d))
        let cy: CGFloat
        if clamped < 0.24 {
            cy = 254.0 + clamped * 120.0 + pushOffset * 0.65
        } else if clamped < 1.00 {
            // Maps `0.24 .. 0.90` onto `y = 283 .. 392` so tokens on the bed (even with ry=24, thickness=9, shadow=3)
            // have `bottomY <= 428`, staying 100% ABOVE the front brass rail (`y = 434..442`) with ZERO clipping!
            cy = 283.0 + (clamped - 0.24) / 0.66 * 109.0
        } else {
            // Once tipping over the cliff (`d >= 1.00`), drops from `y = 430` (in front of the brass rail lip) down to `y = 490`!
            cy = 430.0 + (clamped - 1.00) * 165.0
        }
        let effD = min(1.00, clamped)
        let halfW: CGFloat = 266.0 + effD * 252.0
        let cx: CGFloat = 964.0 + xFrac * halfW
        return CGPoint(x: cx, y: cy)
    }

    private func screenGeometry(for tok: BedToken, pushOffset: CGFloat) -> (center: CGPoint, rx: CGFloat, ry: CGFloat, thickness: CGFloat) {
        let d = max(0.0, min(1.40, tok.yDepth))
        let center = screenPoint(forXFrac: tok.xFrac, yDepth: d, pushOffset: pushOffset)
        let clampedD = min(1.02, d)

        let baseScale: CGFloat = tok.isGoldChip ? 0.66 : 1.0
        let rx: CGFloat = (27.0 + clampedD * 26.0) * baseScale
        // When falling over the cliff (`d >= 0.98`), coins tilt as they tumble into the front tray!
        let tiltFactor: CGFloat = d >= 0.98 ? max(0.38, 0.88 - (d - 0.98) * 1.1) : 1.0
        let ry: CGFloat = (13.0 + clampedD * 14.0) * baseScale * tiltFactor
        let thickness: CGFloat = (5.0 + clampedD * 5.5) * (tok.isGoldChip ? 0.78 : 1.0)
        return (center, rx, ry, thickness)
    }

    private func drawReciprocatingPusherAndCoinBed(_ ctx: CGContext, state: AgentStageState, motion: AgentStageMotion,
                                                   time: Double, working: Bool, pressure: Double,
                                                   release: Bool, reducedMotion: Bool) {
        let pushOffset = lastPusherPhase * (release ? 24.0 : 16.0)

        // -----------------------------------------------------------------------------------------
        // A. Heavy Golden Mechanical Pusher Shelf Bar (`x: 685..1245, y: 256..298 + pushOffset`)
        // -----------------------------------------------------------------------------------------
        let shelfTopY: CGFloat = 252 + pushOffset * 0.75
        let shelfFrontY: CGFloat = 278 + pushOffset
        let shelfThickness: CGFloat = 18.0

        let topDeck = CGMutablePath()
        topDeck.addLines(between: [
            CGPoint(x: 725,  y: shelfTopY),
            CGPoint(x: 1205, y: shelfTopY),
            CGPoint(x: 1246, y: shelfFrontY),
            CGPoint(x: 684,  y: shelfFrontY)
        ])
        topDeck.closeSubpath()
        ctx.saveGState()
        ctx.addPath(topDeck); ctx.clip()
        gradient(ctx, CGRect(x: 684, y: shelfTopY, width: 562, height: shelfFrontY - shelfTopY),
                 colors: [brassDark, brassGold, brassRim])
        ctx.restoreGState()
        ctx.setStrokeColor(inkBlack); ctx.setLineWidth(3.2); ctx.addPath(topDeck); ctx.strokePath()

        let frontFace = CGRect(x: 684, y: shelfFrontY, width: 562, height: shelfThickness)
        fill(ctx, frontFace, radius: 3, color: inkBlack)
        gradient(ctx, frontFace.insetBy(dx: 2, dy: 2), colors: [brassGold, brassDark])
        stroke(ctx, frontFace, radius: 3, color: inkBlack, width: 3.2)

        let cellCount = 9
        let cellW: CGFloat = 48.0
        let cellGap: CGFloat = (frontFace.width - 28.0 - CGFloat(cellCount) * cellW) / CGFloat(cellCount - 1)
        let recentPulse = state.pulseAt.values.contains { time - $0 < 1.2 }
        for c in 0..<cellCount {
            let cx = frontFace.minX + 14.0 + CGFloat(c) * (cellW + cellGap)
            let cellRect = CGRect(x: cx, y: frontFace.minY + 3.5, width: cellW, height: shelfThickness - 7.0)
            let card = CrewPassAsset.card(at: c)
            let bCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
            let active = (release || state.phase == .cooling)
                ? state.stopCardIndices.contains(c)
                : ((working || recentPulse) && ((Int(time * 8) + c) % 3 == 0))
            fill(ctx, cellRect, radius: 2.5, color: active ? (release ? popYellow : bCol) : panelDark)
            stroke(ctx, cellRect, radius: 2.5, color: inkBlack, width: 1.6)
        }

        // -----------------------------------------------------------------------------------------
        // B. Painter's-Order Rendering of the Physical Coin Heap (`bedTokens` sorted back-to-front)
        // -----------------------------------------------------------------------------------------
        let sortedBed = bedTokens.sorted { a, b in
            if abs(a.yDepth - b.yDepth) > 0.012 {
                return a.yDepth < b.yDepth
            }
            if a.isGoldChip != b.isGoldChip {
                return a.isGoldChip && !b.isGoldChip // Draw gold chips underneath heroine medallions at same depth
            }
            return a.id < b.id
        }

        for tok in sortedBed {
            let geom = screenGeometry(for: tok, pushOffset: pushOffset)
            let isStopWin = (release || state.phase == .cooling) && state.stopCardIndices.contains(tok.cardIndex)
            let isHighlighted = isStopWin || (time < tok.highlightUntil)
            let rimCol = agentColor(tok.kind)

            switch tok.specialKind {
            case .goldTower:
                drawGoldenCoinTower(ctx, baseCenter: geom.center, rx: geom.rx * 0.88, ry: geom.ry * 0.88,
                                    cardIndex: tok.cardIndex, highlight: isHighlighted || release)
            case .mysteryOrb:
                drawMysteryPrizeCapsule(ctx, center: geom.center, radius: geom.rx * 0.68,
                                        kind: tok.kind, time: time)
            case .diamondGem:
                drawHeroineMedallionCoin(ctx, center: geom.center, rx: geom.rx, ry: geom.ry,
                                         thickness: geom.thickness, cardIndex: tok.cardIndex,
                                         rimColor: rimCol, highlight: isHighlighted)
                drawSparklingDiamondGem(ctx, center: CGPoint(x: geom.center.x, y: geom.center.y - 8),
                                        size: geom.rx * 0.62, color: popCyan)
            case .none:
                if tok.isGoldChip {
                    drawBeveledGoldChip(ctx, center: geom.center, rx: geom.rx, ry: geom.ry,
                                        thickness: geom.thickness, rimCol: isHighlighted ? popYellow : brassRim)
                } else {
                    drawHeroineMedallionCoin(ctx, center: geom.center, rx: geom.rx, ry: geom.ry,
                                             thickness: geom.thickness, cardIndex: tok.cardIndex,
                                             rimColor: rimCol, highlight: isHighlighted)
                }
            }
        }
    }

    /// Renders the Moving Arcade Lucky Spin Catcher Basket (`[🎰 LUCKY SPIN +1500]`) gliding along the front drop cliff (`y = 446`)!
    private func drawMovingLuckySpinGate(_ ctx: CGContext, time: Double, release: Bool) {
        let gateX = 964.0 + luckyGateXFrac * 525.0
        let isHit = (time < luckyGateHitUntil) || release
        let gateW: CGFloat = 178.0
        let gateH: CGFloat = 24.0
        let gateRect = CGRect(x: gateX - gateW * 0.5, y: 448, width: gateW, height: gateH)

        // Glowing laser guide rail & upward catcher fins
        line(ctx, gateRect.minX - 6, 434, gateRect.minX + 4, 468, isHit ? popYellow : popCyan, 3.5)
        line(ctx, gateRect.maxX + 6, 434, gateRect.maxX - 4, 468, isHit ? popYellow : popCyan, 3.5)
        circle(ctx, CGPoint(x: gateRect.minX - 4, y: 436), 4.5, isHit ? comicWhite : popYellow)
        circle(ctx, CGPoint(x: gateRect.maxX + 4, y: 436), 4.5, isHit ? comicWhite : popYellow)

        chamferPlaque(
            ctx,
            gateRect,
            text: isHit ? "🎰 LUCKY HIT! +1500!" : "🎰 LUCKY SPIN 奖励兜",
            fillCol: isHit ? popYellow : inkBlack,
            borderCol: isHit ? inkBlack : popCyan,
            textCol: isHit ? inkBlack : popYellow,
            size: 10.5
        )
    }

    /// Renders physical in-flight coins & prizes launched from the Left Chutes or Right Jackpot 777 Cannon
    /// as they arc through the air toward their landing coordinates on the Coin Bed!
    private func drawAirborneChuteAndCannonShots(_ ctx: CGContext, state: AgentStageState, time: Double, release: Bool) {
        for shot in airborneShots {
            let age = time - shot.spawnTime
            guard age >= 0 && age <= shot.duration else { continue }
            let u = CGFloat(age / shot.duration)
            let p0 = shot.startPt
            let p1 = screenPoint(forXFrac: shot.targetXFrac, yDepth: shot.targetYDepth, pushOffset: 0)

            let cx = p0.x + (p1.x - p0.x) * u
            let cy = p0.y + (p1.y - p0.y) * u - sin(u * .pi) * shot.arcHeight
            let col = shot.fromCannon ? popYellow : agentColor(shot.kind)

            // Comet trail behind the airborne coin
            let prevU = max(0, u - 0.14)
            let tx = p0.x + (p1.x - p0.x) * prevU
            let ty = p0.y + (p1.y - p0.y) * prevU - sin(prevU * .pi) * shot.arcHeight
            line(ctx, tx, ty, cx, cy, col.copy(alpha: 0.78)!, shot.fromCannon ? 4.2 : 3.2)
            circle(ctx, CGPoint(x: (tx + cx) * 0.5, y: (ty + cy) * 0.5), 3.0, comicWhite)

            // Subtle landing target ring on the coin bed when the coin is about to touch down (`u > 0.65`)
            if u > 0.65 {
                let ringAlpha = (u - 0.65) / 0.35 * 0.65
                ring(ctx, p1, 22.0 * (1.15 - u * 0.5), col.copy(alpha: ringAlpha)!, 2.0)
            }

            switch shot.specialKind {
            case .goldTower:
                drawGoldenCoinTower(ctx, baseCenter: CGPoint(x: cx, y: cy), rx: 24, ry: 12,
                                    cardIndex: shot.cardIndex, highlight: true)
            case .mysteryOrb:
                drawMysteryPrizeCapsule(ctx, center: CGPoint(x: cx, y: cy), radius: 18,
                                        kind: shot.kind, time: time)
            case .diamondGem:
                drawSparklingDiamondGem(ctx, center: CGPoint(x: cx, y: cy), size: 20, color: popCyan)
            case .none:
                if shot.isGoldChip {
                    drawBeveledGoldChip(ctx, center: CGPoint(x: cx, y: cy), rx: 20, ry: 12, thickness: 4.5, rimCol: popYellow)
                } else {
                    drawHeroineMedallionCoin(ctx, center: CGPoint(x: cx, y: cy), rx: 24, ry: 15, thickness: 5.0,
                                             cardIndex: shot.cardIndex, rimColor: col, highlight: true)
                }
            }
        }
    }

    // Drawn AFTER `CoinPusherAsset.foregroundLip` so coins tipping over the front edge visibly cascade OVER the brass cliff without clipping!
    private func drawCliffFallingTokens(_ ctx: CGContext, state: AgentStageState, time: Double, release: Bool) {
        if !fallingTokens.isEmpty {
            let sortedFalling = fallingTokens.sorted { $0.yDepth < $1.yDepth }
            for tok in sortedFalling {
                let geom = screenGeometry(for: tok, pushOffset: 0)
                let rimCol = release ? popYellow : agentColor(tok.kind)
                line(ctx, geom.center.x, geom.center.y - geom.ry - 14,
                     geom.center.x, geom.center.y - geom.ry,
                     popYellow.copy(alpha: 0.85)!, 3.2)
                circle(ctx, CGPoint(x: geom.center.x, y: geom.center.y - geom.ry - 6), 3.0, comicWhite)

                if tok.isGoldChip {
                    drawBeveledGoldChip(ctx, center: geom.center, rx: geom.rx, ry: geom.ry,
                                        thickness: geom.thickness, rimCol: popYellow)
                } else {
                    drawHeroineMedallionCoin(ctx, center: geom.center, rx: geom.rx, ry: geom.ry,
                                             thickness: geom.thickness, cardIndex: tok.cardIndex,
                                             rimColor: rimCol, highlight: true)
                }
            }
        }

        // Draw rising score popups (`+500`, `👑 黄金币塔崩塌 +5000!`, `🔮 扭蛋落袋 +3000!`) right above the front collection tray!
        for pop in trayPopups {
            let age = time - pop.spawnTime
            guard age >= 0 && age <= pop.duration else { continue }
            let u = CGFloat(age / pop.duration)
            let py = pop.y - u * 34.0
            let pw: CGFloat = pop.text.count > 6 ? 196.0 : 66.0
            let ph: CGFloat = 21.0
            let rect = CGRect(x: max(540, min(1380 - pw, pop.x - pw * 0.5)), y: py - ph * 0.5, width: pw, height: ph)
            chamferPlaque(ctx, rect, text: pop.text,
                          fillCol: pop.color, borderCol: inkBlack, textCol: inkBlack, size: 10.2)
        }
    }

    /// Renders a tall, iconic 6-Layer Stacked Golden Coin Tower (`黄金币塔`) crowned with a Heroine Medallion & Diamond!
    private func drawGoldenCoinTower(_ ctx: CGContext, baseCenter c: CGPoint, rx: CGFloat, ry: CGFloat,
                                     cardIndex: Int, highlight: Bool) {
        let layers = 6
        let stepY: CGFloat = 4.6
        for k in 0..<layers {
            let ly = c.y - CGFloat(k) * stepY
            let sway = CGFloat(sin(Double(k) * 0.9)) * 1.2
            let centerPt = CGPoint(x: c.x + sway, y: ly)
            if k == layers - 1 {
                drawHeroineMedallionCoin(ctx, center: centerPt, rx: rx * 1.04, ry: ry * 1.04,
                                         thickness: 4.8, cardIndex: cardIndex, rimColor: popYellow, highlight: highlight)
                drawSparklingDiamondGem(ctx, center: CGPoint(x: centerPt.x, y: centerPt.y - ry * 0.75),
                                        size: rx * 0.52, color: popYellow)
            } else {
                drawBeveledGoldChip(ctx, center: centerPt, rx: rx, ry: ry, thickness: 4.5,
                                    rimCol: (k % 2 == 0) ? popYellow : brassRim)
            }
        }
    }

    /// Renders a glowing Arcade Mystery Gacha Capsule Orb (`幸运扭蛋球`) sitting on the coin bed!
    private func drawMysteryPrizeCapsule(_ ctx: CGContext, center c: CGPoint, radius r: CGFloat,
                                         kind: AgentKind, time: Double) {
        let col = agentColor(kind)
        // Drop shadow
        ctx.setFillColor(inkBlack.copy(alpha: 0.75)!)
        ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r * 0.55 + 4, width: r * 2, height: r * 1.1))

        // Lower golden hemisphere + upper neon glass dome
        circle(ctx, c, r, inkBlack)
        circle(ctx, c, r - 2.2, col)
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: c.x - (r - 2.2), y: c.y - (r - 2.2), width: (r - 2.2) * 2, height: (r - 2.2) * 2))
        ctx.clip()
        fill(ctx, CGRect(x: c.x - r, y: c.y, width: r * 2, height: r), radius: 0, color: popYellow)
        line(ctx, c.x - r, c.y, c.x + r, c.y, inkBlack, 2.6)
        circle(ctx, CGPoint(x: c.x, y: c.y), 4.5, comicWhite)
        ring(ctx, CGPoint(x: c.x, y: c.y), 4.5, inkBlack, 1.8)
        ctx.restoreGState()

        // Specular highlight & star badge
        circle(ctx, CGPoint(x: c.x - r * 0.34, y: c.y - r * 0.36), r * 0.24, comicWhite.copy(alpha: 0.88)!)
        ring(ctx, c, r - 1.0, (Int(time * 8) % 2 == 0) ? popYellow : comicWhite, 2.0)
    }

    // Draws a thick, cel-shaded 3D-beveled AI Heroine Medallion / Arcade Token with:
    //   - Extruded metallic cylinder edge + 3D reeding notches
    //   - Recessed dark enamel ring + 8 golden rivet studs
    //   - Clipped heroine portrait bust OR crisp AI Company Vector Emblem + Metallic Specular Glint
    //   - ZERO floating/jittering white integer text!
    static func drawUnifiedArcadeToken(_ ctx: CGContext, center c: CGPoint, rx: CGFloat, ry: CGFloat,
                                       thickness h: CGFloat, cardIndex: Int, rimColor: CGColor, highlight: Bool) {
        let inkBlack   = CGColor(red: 0.035, green: 0.028, blue: 0.055, alpha: 1)
        let comicWhite = CGColor(red: 0.992, green: 0.982, blue: 0.945, alpha: 1)
        let popYellow  = CGColor(red: 1.000, green: 0.855, blue: 0.120, alpha: 1)
        let brassGold  = CGColor(red: 0.890, green: 0.670, blue: 0.220, alpha: 1)
        let brassDark  = CGColor(red: 0.440, green: 0.285, blue: 0.080, alpha: 1)
        let brassRim   = CGColor(red: 0.985, green: 0.855, blue: 0.440, alpha: 1)

        let card = CrewPassAsset.card(at: cardIndex)
        let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
        let activeRim = highlight ? popYellow : rimColor

        // 1. Heavy comic drop shadow
        let shadowRect = CGRect(x: c.x - rx - 2, y: c.y - ry + h + 2.5, width: (rx + 2) * 2, height: ry * 2)
        ctx.setFillColor(inkBlack.copy(alpha: 0.78)!)
        ctx.fillEllipse(in: shadowRect)

        // 2. 3D Extruded Cylinder Side Wall (from y = c.y to c.y + h)
        let botRect = CGRect(x: c.x - rx, y: c.y - ry + h, width: rx * 2, height: ry * 2)
        let wallRect = CGRect(x: c.x - rx, y: c.y, width: rx * 2, height: ry + h)
        ctx.saveGState()
        let wallClip = CGMutablePath()
        wallClip.addRect(CGRect(x: c.x - rx, y: c.y, width: rx * 2, height: h))
        wallClip.addEllipse(in: botRect)
        ctx.addPath(wallClip)
        ctx.clip()
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [brassRim, brassGold, brassDark] as CFArray, locations: nil) {
            ctx.drawLinearGradient(g, start: CGPoint(x: wallRect.minX, y: wallRect.minY),
                                   end: CGPoint(x: wallRect.maxX, y: wallRect.minY),
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        // Vertical 3D coin reeding/notches along the cylinder thickness
        let notchStep = max(5.0, rx / 5.2)
        var nx = c.x - rx + notchStep * 0.55
        while nx < c.x + rx - 2.5 {
            Draw.line(ctx, from: CGPoint(x: nx, y: c.y), to: CGPoint(x: nx, y: c.y + ry + h),
                      color: inkBlack.copy(alpha: 0.65)!, width: 1.5)
            Draw.line(ctx, from: CGPoint(x: nx + 1.6, y: c.y), to: CGPoint(x: nx + 1.6, y: c.y + ry + h),
                      color: comicWhite.copy(alpha: 0.42)!, width: 0.9)
            nx += notchStep
        }
        ctx.restoreGState()

        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(2.6)
        ctx.strokeEllipse(in: botRect)
        Draw.line(ctx, from: CGPoint(x: c.x - rx, y: c.y), to: CGPoint(x: c.x - rx, y: c.y + h), color: inkBlack, width: 2.6)
        Draw.line(ctx, from: CGPoint(x: c.x + rx, y: c.y), to: CGPoint(x: c.x + rx, y: c.y + h), color: inkBlack, width: 2.6)

        // 3. Top Beveled Medallion Rim (Ellipse centered at `c` with semi-axes `rx`, `ry`)
        let topRect = CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2)
        ctx.saveGState()
        ctx.addEllipse(in: topRect)
        ctx.clip()
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [ brassRim, activeRim, brassGold, brassDark ] as CFArray, locations: nil) {
            ctx.drawLinearGradient(g, start: CGPoint(x: topRect.minX, y: topRect.minY),
                                   end: CGPoint(x: topRect.maxX, y: topRect.maxY),
                                   options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        // 8 embossed golden arcade token lugs/studs around the outer bevel (replaces floating text!)
        for s in 0..<8 {
            let a = Double(s) * .pi / 4.0 + 0.39
            let p1 = CGPoint(x: c.x + CGFloat(cos(a)) * (rx * 0.76), y: c.y + CGFloat(sin(a)) * (ry * 0.76))
            let p2 = CGPoint(x: c.x + CGFloat(cos(a)) * (rx * 0.98), y: c.y + CGFloat(sin(a)) * (ry * 0.98))
            Draw.line(ctx, from: p1, to: p2, color: inkBlack.copy(alpha: 0.55)!, width: max(3.0, rx * 0.11))
            Draw.line(ctx, from: p1, to: p2, color: comicWhite.copy(alpha: 0.82)!, width: max(1.8, rx * 0.07))
        }
        ctx.restoreGState()

        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(2.6)
        ctx.strokeEllipse(in: topRect)

        // 4. Inner Recessed Heroine Medallion Portrait + Embossed Golden AI Emblem Crest
        let inRx = rx * 0.72
        let inRy = ry * 0.72
        let inRect = CGRect(x: c.x - inRx, y: c.y - inRy, width: inRx * 2, height: inRy * 2)
        ctx.saveGState()
        ctx.addEllipse(in: inRect)
        ctx.clip()
        ctx.setFillColor(inkBlack)
        ctx.fill(inRect)

        if rx >= 24 && ry >= 11 {
            // Draw upper bust of the AI heroine card inside the recessed medallion!
            let portraitRect = CGRect(x: c.x - inRx, y: c.y - inRy * 1.15, width: inRx * 2, height: inRy * 2.75)
            ctx.saveGState()
            ctx.translateBy(x: portraitRect.minX, y: portraitRect.maxY)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(card.image, in: CGRect(x: 0, y: 0, width: portraitRect.width, height: portraitRect.height))
            ctx.restoreGState()
        } else {
            // For compact/foreshortened coins (like falling in glass chutes or inserting into coin slot):
            // draw an embossed golden AI company star emblem in the recessed center!
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [brandCol, inkBlack] as CFArray, locations: nil) {
                ctx.drawLinearGradient(g, start: CGPoint(x: inRect.minX, y: inRect.minY),
                                       end: CGPoint(x: inRect.minX, y: inRect.maxY), options: [])
            }
            let starPath = CGMutablePath()
            for i in 0..<8 {
                let a = Double(i) * .pi / 4.0
                let radX = (i % 2 == 0) ? inRx * 0.72 : inRx * 0.28
                let radY = (i % 2 == 0) ? inRy * 0.72 : inRy * 0.28
                let pt = CGPoint(x: c.x + CGFloat(cos(a)) * radX, y: c.y + CGFloat(sin(a)) * radY)
                if i == 0 { starPath.move(to: pt) } else { starPath.addLine(to: pt) }
            }
            starPath.closeSubpath()
            ctx.setFillColor(popYellow)
            ctx.addPath(starPath); ctx.fillPath()
            ctx.setStrokeColor(inkBlack); ctx.setLineWidth(1.4)
            ctx.addPath(starPath); ctx.strokePath()
        }

        // Diagonal cel-shaded metallic specular sheen across the top-left of the medallion face
        let sheen = CGMutablePath()
        sheen.move(to: CGPoint(x: c.x - inRx * 0.85, y: c.y - inRy * 0.20))
        sheen.addLine(to: CGPoint(x: c.x - inRx * 0.15, y: c.y - inRy * 0.95))
        sheen.addLine(to: CGPoint(x: c.x + inRx * 0.20, y: c.y - inRy * 0.85))
        sheen.addLine(to: CGPoint(x: c.x - inRx * 0.65, y: c.y + inRy * 0.15))
        sheen.closeSubpath()
        ctx.setFillColor(comicWhite.copy(alpha: 0.30)!)
        ctx.addPath(sheen); ctx.fillPath()
        ctx.restoreGState()

        // Crisp inner bevel ring + bottom brand gem stud (no jittering text!)
        ctx.setStrokeColor(highlight ? comicWhite : brassRim)
        ctx.setLineWidth(highlight ? 2.5 : 1.8)
        ctx.strokeEllipse(in: inRect)

        if rx >= 30 {
            // Small embossed golden brand gem at the bottom rim of the medallion
            let gemPt = CGPoint(x: c.x, y: c.y + inRy * 0.88)
            let gemR = max(3.2, min(5.5, ry * 0.20))
            ctx.setFillColor(inkBlack)
            ctx.fillEllipse(in: CGRect(x: gemPt.x - gemR - 1.2, y: gemPt.y - gemR * 0.75 - 1.2, width: (gemR + 1.2) * 2, height: (gemR * 0.75 + 1.2) * 2))
            ctx.setFillColor(highlight ? popYellow : brandCol)
            ctx.fillEllipse(in: CGRect(x: gemPt.x - gemR, y: gemPt.y - gemR * 0.75, width: gemR * 2, height: gemR * 1.5))
            ctx.setFillColor(comicWhite)
            ctx.fillEllipse(in: CGRect(x: gemPt.x - gemR * 0.35, y: gemPt.y - gemR * 0.35, width: gemR * 0.7, height: gemR * 0.5))
        }
    }

    private func drawHeroineMedallionCoin(_ ctx: CGContext, center c: CGPoint, rx: CGFloat, ry: CGFloat,
                                          thickness h: CGFloat, cardIndex: Int, rimColor: CGColor, highlight: Bool) {
        Self.drawUnifiedArcadeToken(ctx, center: c, rx: rx, ry: ry, thickness: h,
                                    cardIndex: cardIndex, rimColor: rimColor, highlight: highlight)
    }

    // Beveled golden arcade token coin with embossed star crest & milled edge notches
    private func drawBeveledGoldChip(_ ctx: CGContext, center c: CGPoint, rx: CGFloat, ry: CGFloat,
                                     thickness h: CGFloat, rimCol: CGColor) {
        let shadowRect = CGRect(x: c.x - rx - 1.5, y: c.y - ry + h + 2, width: (rx + 1.5) * 2, height: ry * 2)
        ctx.setFillColor(inkBlack.copy(alpha: 0.72)!)
        ctx.fillEllipse(in: shadowRect)

        let botRect = CGRect(x: c.x - rx, y: c.y - ry + h, width: rx * 2, height: ry * 2)
        ctx.setFillColor(brassDark)
        ctx.fillEllipse(in: botRect)
        ctx.setStrokeColor(inkBlack); ctx.setLineWidth(2.2)
        ctx.strokeEllipse(in: botRect)

        let topRect = CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2)
        ctx.saveGState()
        ctx.addEllipse(in: topRect); ctx.clip()
        gradient(ctx, topRect, colors: [brassRim, rimCol, brassGold, brassDark])
        ctx.restoreGState()
        ctx.setStrokeColor(inkBlack); ctx.setLineWidth(2.2)
        ctx.strokeEllipse(in: topRect)

        let inRect = topRect.insetBy(dx: rx * 0.26, dy: ry * 0.26)
        ctx.setFillColor(brassDark.copy(alpha: 0.55)!)
        ctx.fillEllipse(in: inRect)
        ctx.setStrokeColor(brassRim.copy(alpha: 0.85)!); ctx.setLineWidth(1.4)
        ctx.strokeEllipse(in: inRect)

        // Embossed 4-point golden star inside the gold token
        let star = CGMutablePath()
        for i in 0..<8 {
            let a = Double(i) * .pi / 4.0
            let sx = (i % 2 == 0) ? rx * 0.45 : rx * 0.16
            let sy = (i % 2 == 0) ? ry * 0.45 : ry * 0.16
            let pt = CGPoint(x: c.x + CGFloat(cos(a)) * sx, y: c.y + CGFloat(sin(a)) * sy)
            if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
        }
        star.closeSubpath()
        ctx.setFillColor(brassRim); ctx.addPath(star); ctx.fillPath()
        ctx.setStrokeColor(inkBlack.copy(alpha: 0.70)!); ctx.setLineWidth(1.1); ctx.addPath(star); ctx.strokePath()
    }

    // Faceted cel-shaded neon diamond gem sitting among the coins
    private func drawSparklingDiamondGem(_ ctx: CGContext, center c: CGPoint, size s: CGFloat, color: CGColor) {
        let poly = CGMutablePath()
        poly.addLines(between: [
            CGPoint(x: c.x - s * 0.55, y: c.y - s * 0.35),
            CGPoint(x: c.x + s * 0.55, y: c.y - s * 0.35),
            CGPoint(x: c.x + s * 0.85, y: c.y),
            CGPoint(x: c.x,            y: c.y + s * 0.65),
            CGPoint(x: c.x - s * 0.85, y: c.y)
        ])
        poly.closeSubpath()
        ctx.setFillColor(color); ctx.addPath(poly); ctx.fillPath()
        ctx.setStrokeColor(inkBlack); ctx.setLineWidth(2.2); ctx.addPath(poly); ctx.strokePath()
        line(ctx, c.x - s * 0.80, c.y, c.x + s * 0.80, c.y, comicWhite.copy(alpha: 0.85)!, 1.4)
        circle(ctx, CGPoint(x: c.x - s * 0.25, y: c.y - s * 0.15), 2.2, comicWhite)
    }

    // MARK: - 4. Right `JACKPOT 777 FEVER` Plasma Cannon & `Total Win` Digital Scoreboard (`x: 1380..1890`)

    private func drawUnderGlassTotalWinCounter(_ ctx: CGContext, state: AgentStageState, time: Double, release: Bool) {
        // Under-glass dark backing for the tilted `Total Win` screen (`x: 1598..1868, y: 290..396`)
        let scrRect = CGRect(x: 1595, y: 290, width: 275, height: 106)
        fill(ctx, scrRect, radius: 6, color: CGColor(red: 0.03, green: 0.02, blue: 0.06, alpha: 1))
    }

    private func drawRightJackpotCannonAndScoreboard(_ ctx: CGContext, state: AgentStageState, motion: AgentStageMotion,
                                                     time: Double, working: Bool, pressure: Double,
                                                     release: Bool, reducedMotion: Bool) {
        let chargeFrac = release ? 1.0 : Double(state.energy) / Double(AgentStageState.threshold)

        // 1. Crackling Energy Charge Rings along the Giant Right Plasma Cannon Barrel (`x: 1395..1875, y: 150..265`)
        //    Barrel axis runs from breech (1420, 212) to glowing muzzle aperture (1825, 198)
        let ringCount = 6
        for r in 0..<ringCount {
            let u = Double(r) / Double(ringCount - 1)
            let lit = chargeFrac >= u * 0.95 || release
            guard lit else { continue }
            let rxCenter = CGFloat(1445.0 + u * 315.0)
            let ryCenter = CGFloat(210.0 - u * 10.0)
            let ringRx: CGFloat = CGFloat(14.0 + u * 8.0)
            let ringRy: CGFloat = CGFloat(34.0 + u * 14.0)
            let pulse = reducedMotion ? 0 : CGFloat(sin(time * 16 - u * 6.0)) * 2.5
            let ringRect = CGRect(x: rxCenter - ringRx, y: ryCenter - ringRy - pulse,
                                  width: ringRx * 2, height: (ringRy + pulse) * 2)
            let col = release ? popYellow : (r % 2 == 0 ? popPink : popCyan)
            ctx.setStrokeColor(col.copy(alpha: 0.85)!)
            ctx.setLineWidth(release ? 3.8 : 2.6)
            ctx.strokeEllipse(in: ringRect)
        }

        // 2. Glowing Plasma Cannon Muzzle Core at `(1825, 198)`
        let muzzle = CGPoint(x: 1825, y: 198)
        let coreR: CGFloat = CGFloat(22.0 + chargeFrac * 20.0 + (reducedMotion ? 0 : sin(time * 22) * 3.5))
        circle(ctx, muzzle, coreR + 8, (release ? popYellow : popPink).copy(alpha: 0.28)!)
        circle(ctx, muzzle, coreR, (release ? popYellow : popPurple).copy(alpha: 0.65)!)
        circle(ctx, muzzle, coreR * 0.52, comicWhite)
        ring(ctx, muzzle, coreR + 2, release ? popYellow : popCyan, 3.0)

        if !reducedMotion && (working || state.phase == .critical || release) {
            // Crackling plasma arcs radiating from the muzzle core
            for aIdx in 0..<8 {
                let a = time * 8.0 + Double(aIdx) * (.pi / 4.0)
                let r1 = coreR * 0.45
                let r2 = coreR + (release ? 28.0 : 14.0)
                let p1 = CGPoint(x: muzzle.x + CGFloat(cos(a)) * r1, y: muzzle.y + CGFloat(sin(a)) * r1)
                let p2 = CGPoint(x: muzzle.x + CGFloat(cos(a + 0.22)) * r2, y: muzzle.y + CGFloat(sin(a + 0.22)) * r2)
                line(ctx, p1.x, p1.y, p2.x, p2.y, release ? popYellow : popPink, 2.6)
                line(ctx, p1.x, p1.y, p2.x, p2.y, comicWhite, 1.1)
            }
        }

        // 3. Right Chute Ramp Coins (`x: 1255..1375, y: 245..295` under the cannon breech)
        if !reducedMotion && (working || release) {
            let u = CGFloat((time * (release ? 3.5 : 1.5)).truncatingRemainder(dividingBy: 1.0))
            let rx = 1345.0 - u * 82.0
            let ry = 252.0 + u * 36.0
            drawBeveledGoldChip(ctx, center: CGPoint(x: rx, y: ry), rx: 18, ry: 10, thickness: 4,
                                rimCol: release ? popYellow : popCyan)
        }

        // 4. Crisp 5-Digit `Total Win` Digital LED Counter (`x: 1620..1860, y: 295..395`)
        //    Slightly rotated (+6.5 deg) to match the perspective angle of the right scoreboard frame!
        let comboTarget = comboWinScore(for: state.activeCombo) / 10
        let baseScore = state.eruptions * 3_500 + state.totalObservedCalls * 50 + droppedTotalCount * 50 + bonusTrayScore
        let liveWin: Int
        if release {
            let p = min(1.0, state.phaseTime / 1.7)
            liveWin = baseScore + Int(Double(comboTarget) * p)
        } else if state.phase == .cooling {
            liveWin = baseScore + comboTarget
        } else {
            liveWin = max(1_000, baseScore)
        }
        let winStr = String(format: "%05d", 1_000 + (liveWin % 98_999))

        ctx.saveGState()
        let ledCenter = CGPoint(x: 1732, y: 344)
        ctx.translateBy(x: ledCenter.x, y: ledCenter.y)
        ctx.rotate(by: 0.115) // Matches the painted brass bezel tilt

        // Header "TOTAL WIN · AI CREDITS"
        Draw.centeredText(ctx, "TOTAL WIN · AI GOLD", cx: 0, y: -34,
                          font: .monospacedSystemFont(ofSize: 11.5, weight: .bold),
                          color: release ? popPink : popCyan)

        // 5 high-contrast LED digit cells
        let digits = Array(winStr)
        let cellW: CGFloat = 38.0
        let startX: CGFloat = -CGFloat(digits.count) * cellW * 0.5
        for (dIdx, ch) in digits.enumerated() {
            let dx = startX + CGFloat(dIdx) * cellW
            let dRect = CGRect(x: dx + 2, y: -16, width: cellW - 4, height: 42)
            fill(ctx, dRect, radius: 4, color: CGColor(red: 0.08, green: 0.05, blue: 0.15, alpha: 0.95))
            stroke(ctx, dRect, radius: 4, color: (release ? popYellow : popCyan).copy(alpha: 0.55)!, width: 1.4)

            let s = String(ch)
            Draw.centeredText(ctx, s, cx: Int(dRect.midX + 2), y: Int(dRect.minY + 3),
                              font: .monospacedSystemFont(ofSize: 31, weight: .bold), color: inkBlack)
            Draw.centeredText(ctx, s, cx: Int(dRect.midX), y: Int(dRect.minY + 1),
                              font: .monospacedSystemFont(ofSize: 31, weight: .bold),
                              color: release ? comicWhite : popYellow)
        }
        ctx.restoreGState()
    }

    // MARK: - 5. Jackpot Cannon Barrage Beam ("炮台火力全开 / FEVER TIME!") during `erupting`

    private func drawFullScreenJackpotCoinFountain(_ ctx: CGContext, state: AgentStageState,
                                                   time: Double, release: Bool) {
        let fade = release ? 1.0 : max(0.0, 1.0 - state.phaseTime / AgentStageState.cooldownDuration)
        guard fade > 0.05 else { return }

        // Plasma beam flash from the right cannon muzzle `(1825, 198)` onto the coin bed
        // (The actual erupted coins are spawned as `AirborneShot`s in `updateTokenPhysics` and physically land on the Coin Bed!)
        let muzzle = CGPoint(x: 1825, y: 198)
        if release {
            let beamPath = CGMutablePath()
            beamPath.move(to: muzzle)
            beamPath.addLine(to: CGPoint(x: 560, y: 245))
            beamPath.addLine(to: CGPoint(x: 1320, y: 385))
            beamPath.closeSubpath()
            ctx.setFillColor(popYellow.copy(alpha: 0.16 * fade)!)
            ctx.addPath(beamPath); ctx.fillPath()
        }
    }

    // MARK: - 6. Chamfered Brass/Gunmetal Riveted HUD Plaques (`chamferPlaque`)

    private func drawCabinetHUDPlaques(_ ctx: CGContext, state: AgentStageState, motion: AgentStageMotion,
                                       agents: [AgentEntry], time: Double, working: Bool, release: Bool) {
        let val = (release || state.phase == .cooling) ? 20 : state.energy
        let combo = state.activeCombo
        let showCombo = release || state.phase == .cooling || motion.stopped.allSatisfy { $0 }

        // 1. Top-Left Plasma Chute Charge Plaque (`x: 18, y: 12, w: 304, h: 34`)
        chamferPlaque(ctx, CGRect(x: 18, y: 12, width: 304, height: 34),
                      text: release ? "⚡ PLASMA CHUTE · 20/20 FEVER!" : String(format: "⚡ COIN DROP CHARGE · %02d / 20", val),
                      fillCol: release ? popYellow : inkBlack,
                      borderCol: release ? inkBlack : popPink,
                      textCol: release ? inkBlack : popYellow, size: 13.0)

        // 20-step segmented plasma charge bar riveted right below the top-left plaque
        let barRect = CGRect(x: 22, y: 50, width: 296, height: 15)
        chamferPlaque(ctx, barRect, text: "", fillCol: inkBlack, borderCol: brassGold, textCol: comicWhite, size: 9)
        for k in 0..<20 {
            let lit = k < val
            let src = k < state.energySources.count ? state.energySources[k] : state.lastPulseKind
            let seg = CGRect(x: barRect.minX + 5 + CGFloat(k) * 14.3, y: barRect.minY + 3.5, width: 12.2, height: 8)
            fill(ctx, seg, radius: 1.8, color: lit ? (release ? popYellow : agentColor(src)) : panelDark)
        }

        // 2. Left Action Plaque over lower-left signage (`x: 18, y: 312, w: 292, h: 32`)
        let recentCall = state.pulseAt.values.contains { time - $0 < 0.90 }
        let statusStr = release
            ? "🔥 全屏喷泉 · 台面 \(bedTokens.count) 枚 · 落袋 \(droppedTotalCount)!"
            : (recentCall
                ? "🪙 刚投入[\(state.lastToolCategory.label)] · 台面堆积 \(bedTokens.count) 枚!"
                : "🪙 台面堆积 \(bedTokens.count) 枚 · 累计推落 \(droppedTotalCount) 枚")
        chamferPlaque(ctx, CGRect(x: 18, y: 312, width: 292, height: 32),
                      text: statusStr,
                      fillCol: inkBlack,
                      borderCol: (release || recentCall) ? popYellow : popCyan,
                      textCol: (release || recentCall) ? popYellow : comicWhite, size: 11.5)

        // 3. Center Stage Live AI Output & Pusher Status Banner right above the pusher bar (`x: 714, y: 232, w: 500, h: 30`)
        let wheelBanner = CGRect(x: 714, y: 232, width: 500, height: 30)
        let workingAgents = agents.filter(\.isWorking)
        let waitingAgents = agents.filter { $0.waiting || $0.waitingFor != nil }
        let popupAge = time - lastDropPopupTime
        let wheelText: String
        let bannerFill: CGColor
        let bannerBorder: CGColor
        let bannerTextCol: CGColor

        if showCombo {
            wheelText = "★ \(combo.badge) · \(combo.multiplier) · 狂热推币中 ★"
            bannerFill = popYellow
            bannerBorder = inkBlack
            bannerTextCol = inkBlack
        } else if let active = workingAgents.first {
            let proj = (active.project ?? active.kind.rawValue).prefix(14)
            let toolStr = active.toolSignal?.name.prefix(12) ?? (active.stepText?.prefix(12) ?? "思考输出中")
            wheelText = "🟢 [\(active.kind.rawValue)·\(proj)] 正在输出: \(toolStr) ▸ 持续投币推进中!"
            bannerFill = agentColor(active.kind)
            bannerBorder = comicWhite
            bannerTextCol = inkBlack
        } else if popupAge >= 0 && popupAge < 1.8 {
            wheelText = "🪙 [\(lastDropKind.rawValue)·\(lastDropProject.prefix(12))] 刚投币 [\(lastDropTool.prefix(10))] · +1 COIN!"
            bannerFill = popYellow
            bannerBorder = inkBlack
            bannerTextCol = inkBlack
        } else if let wait = waitingAgents.first {
            let proj = (wait.project ?? wait.kind.rawValue).prefix(14)
            wheelText = "⏸ [\(wait.kind.rawValue)·\(proj)] 本轮输出完成 · 推板待机中 (等你输入)"
            bannerFill = inkBlack
            bannerBorder = popYellow
            bannerTextCol = popYellow
        } else {
            wheelText = "⚪ 当前无 AI 正在输出 · 推币杆已停机待命 (台面 \(bedTokens.count) 枚)"
            bannerFill = inkBlack
            bannerBorder = brassGold
            bannerTextCol = comicWhite
        }
        chamferPlaque(ctx, wheelBanner,
                      text: wheelText,
                      fillCol: bannerFill,
                      borderCol: bannerBorder,
                      textCol: bannerTextCol, size: 12.0)

        // Floating "+1 COIN" pop-up badge right above the upper shelf when a coin just dropped!
        if popupAge >= 0 && popupAge < 1.15 {
            let floatY = CGFloat(202.0 - popupAge * 18.0)
            let popRect = CGRect(x: 844, y: floatY, width: 240, height: 24)
            chamferPlaque(ctx, popRect,
                          text: "🪙 +\(lastDropTool.prefix(10)) 投币入台!",
                          fillCol: popYellow, borderCol: inkBlack, textCol: inkBlack, size: 11.5)
        }

        // 4. Right Plasma Cannon Status Plaque (`x: 1384, y: 12, w: 336, h: 32`)
        let cannonStr = release
            ? "💥 JACKPOT CANNON · FIRING 777×!"
            : String(format: "🚀 FEVER CANNON · 充能 %d%% · 爆发 %d 回", Int(val * 5), state.eruptions)
        chamferPlaque(ctx, CGRect(x: 1384, y: 12, width: 336, height: 32),
                      text: cannonStr,
                      fillCol: release ? popYellow : inkBlack,
                      borderCol: release ? inkBlack : popPurple,
                      textCol: release ? inkBlack : comicWhite, size: 12.0)
    }

    private func comboWinScore(for combo: SlotComboKind) -> Int {
        switch combo {
        case .jackpot:    77_700
        case .trinity:    50_000
        case .cnAlliance: 30_000
        case .twinStars:  20_000
        case .fullHouse:  10_000
        }
    }

    // MARK: - Chamfered Brass Plaque & CoreGraphics Helpers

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

        ctx.setFillColor(inkBlack)
        ctx.addPath(shadowPath)
        ctx.fillPath()

        ctx.saveGState()
        ctx.addPath(outerPath)
        ctx.clip()
        gradient(ctx, rect, colors: [brassRim, brassGold, brassDark])
        ctx.restoreGState()
        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(3.0)
        ctx.addPath(outerPath)
        ctx.strokePath()

        let innerRect = rect.insetBy(dx: 3.2, dy: 3.2)
        let innerPath = chamferPath(innerRect, cut: max(2.5, cut - 2.0))
        ctx.saveGState()
        ctx.addPath(innerPath)
        ctx.clip()
        if fillCol == popYellow || fillCol == popPink || fillCol == popCyan || fillCol == popOrange {
            gradient(ctx, innerRect, colors: [fillCol, fillCol.copy(alpha: 0.78)!])
        } else {
            gradient(ctx, innerRect, colors: [gunmetalHi, gunmetalLo])
        }
        line(ctx, innerRect.minX + 4, innerRect.minY + 1.5, innerRect.maxX - 4, innerRect.minY + 1.5, inkBlack.copy(alpha: 0.65)!, 1.8)
        ctx.restoreGState()

        ctx.setStrokeColor(borderCol.copy(alpha: 0.88)!)
        ctx.setLineWidth(1.5)
        ctx.addPath(innerPath)
        ctx.strokePath()

        if rect.width >= 96 && rect.height >= 22 {
            let rx0 = rect.minX + cut + 3
            let rx1 = rect.maxX - cut - 3
            let ry0 = rect.minY + 5.5
            let ry1 = rect.maxY - 5.5
            for pt in [CGPoint(x: rx0, y: ry0), CGPoint(x: rx1, y: ry0), CGPoint(x: rx0, y: ry1), CGPoint(x: rx1, y: ry1)] {
                circle(ctx, pt, 2.0, inkBlack)
                circle(ctx, pt, 1.3, brassRim)
            }
        }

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
        guard rect.height > 0, let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil) else {
            return
        }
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
