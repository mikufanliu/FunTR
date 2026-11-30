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
        // LAYER 3 (ACTIVE MECHANICAL STAGE): Reciprocating Golden Pusher Bar, 3D Heroine Coin Bed,
        // Chute Exit Coin Drops, Right Plasma Cannon Charge Rings, and Full-Screen Jackpot Fountain!
        // =========================================================================================
        drawReciprocatingPusherAndCoinBed(ctx, state: state, motion: motion, time: t,
                                          working: working, pressure: pressure,
                                          release: release, reducedMotion: reducedMotion)
        drawChuteExitTumblingCoins(ctx, state: state, agents: agents, time: t,
                                   working: working, release: release, reducedMotion: reducedMotion)

        // Composite the foreground lower brass rail & front coin heap lip over the bottom edge of moving coins!
        drawCGImage(ctx, CoinPusherAsset.foregroundLip, in: CGRect(x: 0, y: 340, width: 1920, height: 140))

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
            if !reducedMotion {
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

                // Animated coins tumbling down the glass tube whenever working, pulsing, or erupting
                let coinSpeed = release ? 2.4 : (working ? 1.35 : 0.55)
                let coinCount = 5
                for k in 0..<coinCount {
                    let phase = (time * coinSpeed + Double(k) / Double(coinCount) + Double(cIdx) * 0.27)
                        .truncatingRemainder(dividingBy: 1.0)
                    let u = CGFloat(phase)
                    let cx = chute.top.x + (chute.bot.x - chute.top.x) * u + CGFloat(sin(phase * .pi * 4 + Double(k))) * 9.0
                    let cy = chute.top.y + (chute.bot.y - chute.top.y) * u
                    let kind: AgentKind = (k + cIdx) % 3 == 0 ? .gemini : ((k + cIdx) % 3 == 1 ? .codex : .claude)
                    let cCol = release ? popYellow : agentColor(kind)

                    // Sparkle trail above falling coin
                    line(ctx, cx - 10, cy - 16, cx, cy, cCol.copy(alpha: 0.75)!, 3.0)
                    circle(ctx, CGPoint(x: cx - 5, y: cy - 9), 2.5, comicWhite)

                    // Tumbling 3D neon coin inside glass tube
                    let coinR: CGFloat = 14.5
                    circle(ctx, CGPoint(x: cx, y: cy), coinR + 2, inkBlack)
                    circle(ctx, CGPoint(x: cx, y: cy), coinR, cCol)
                    ring(ctx, CGPoint(x: cx, y: cy), coinR - 2.5, comicWhite, 1.8)
                    let card = CrewPassAsset.card(at: (k * 2 + cIdx * 3 + state.cycle) % 9)
                    Draw.centeredText(ctx, card.code, cx: Int(cx), y: Int(cy - 6),
                                      font: .monospacedSystemFont(ofSize: 10.5, weight: .bold), color: inkBlack)
                }
            }
            ctx.restoreGState()
        }
    }

    // Chute exit coin drops & pulse bursts (`state.pulseAt`) splashing onto the left pusher bed (`x: 390..640, y: 255..335`)
    private func drawChuteExitTumblingCoins(_ ctx: CGContext, state: AgentStageState, agents: [AgentEntry],
                                            time: Double, working: Bool, release: Bool, reducedMotion: Bool) {
        guard !reducedMotion else { return }

        // 1. Explicit tool pulse coins (`state.pulseAt`) shooting out of the twin chute mouths onto the bed!
        let chuteStarts = [CGPoint(x: 472, y: 266), CGPoint(x: 590, y: 260)]
        let bedTargets  = [CGPoint(x: 548, y: 326), CGPoint(x: 648, y: 318)]

        for (idx, (id, at)) in state.pulseAt.enumerated() {
            let age = time - at
            guard age >= 0 && age < 0.85 else { continue }
            let p = CGFloat(age / 0.85)
            let kind = agents.first(where: { $0.id == id })?.kind ?? state.lastPulseKind
            let cIdx = (kind == .codex) ? 1 : 0
            let p0 = chuteStarts[cIdx]
            let p1 = bedTargets[cIdx]
            let cx = p0.x + (p1.x - p0.x) * p
            let cy = p0.y + (p1.y - p0.y) * p - sin(p * .pi) * 34.0
            let col = agentColor(kind)
            let cardIdx = (idx * 3 + state.energy) % 9

            // Bright plasma wake & star sparks
            for s in 1...3 {
                let trailP = max(0, p - CGFloat(s) * 0.08)
                let tx = p0.x + (p1.x - p0.x) * trailP
                let ty = p0.y + (p1.y - p0.y) * trailP - sin(trailP * .pi) * 34.0
                circle(ctx, CGPoint(x: tx, y: ty), CGFloat(8 - s * 2), col.copy(alpha: 0.70)!)
            }
            drawHeroineMedallionCoin(ctx, center: CGPoint(x: cx, y: cy), rx: 22, ry: 16, thickness: 5,
                                     cardIndex: cardIdx, rimColor: col, highlight: true)
        }

        // 2. Continuous stream of coins sliding down the twin lower chute trays when working or erupting
        if working || release {
            for cIdx in 0..<2 {
                let u = CGFloat((time * (release ? 3.2 : 1.6) + Double(cIdx) * 0.5).truncatingRemainder(dividingBy: 1.0))
                let p0 = chuteStarts[cIdx]
                let p1 = bedTargets[cIdx]
                let cx = p0.x + (p1.x - p0.x) * u
                let cy = p0.y + (p1.y - p0.y) * u - sin(u * .pi) * 18.0
                let kind: AgentKind = cIdx == 0 ? .gemini : .codex
                let cardIdx = (Int(time * 3) + cIdx * 4) % 9
                drawHeroineMedallionCoin(ctx, center: CGPoint(x: cx, y: cy), rx: 19, ry: 13.5, thickness: 4.5,
                                         cardIndex: cardIdx, rimColor: release ? popYellow : agentColor(kind), highlight: release)
            }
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

        // Wheel rotation angle: spins smoothly during charging/working; locks onto the winning heroine at top (-pi/2) during eruption!
        let targetCardIdx = state.stopCardIndices[0]
        let baseAngle: Double
        if release || state.phase == .cooling {
            // Lock winning segment `targetCardIdx` right at the top pointer (-pi / 2)
            baseAngle = -.pi / 2.0 - (Double(targetCardIdx) + 0.5) * segAngle
        } else if reducedMotion {
            baseAngle = motion.wheelAngle
        } else {
            baseAngle = motion.wheelAngle * 1.8 + time * (working ? 2.2 : 0.85)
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

    // MARK: - 3. Reciprocating Mechanical Pusher Bed & 9-Heroine AI Medallion Coins (`x: 520..1400, y: 275..472`)

    private func drawReciprocatingPusherAndCoinBed(_ ctx: CGContext, state: AgentStageState, motion: AgentStageMotion,
                                                   time: Double, working: Bool, pressure: Double,
                                                   release: Bool, reducedMotion: Bool) {
        // Reciprocating stroke: `sin(time * 3.2)` as specified (faster overdrive during eruption!)
        let freq = release ? 6.4 : 3.2
        let rawWave = reducedMotion ? 0.0 : sin(time * freq)
        // Pusher shelf slides forward (+y) and backward (-y) between y = 266..296
        let pushOffset = CGFloat((rawWave + 1.0) * 0.5) * (release ? 24.0 : 16.0)
        // Forward pushing phase (derivative > 0) compresses and shoves the coin rows forward!
        let forwardDrive = CGFloat(max(0.0, rawWave)) * (release ? 18.0 : 11.0)

        // -----------------------------------------------------------------------------------------
        // A. Heavy Golden Mechanical Pusher Shelf Bar (`x: 685..1245, y: 256..298 + pushOffset`)
        // -----------------------------------------------------------------------------------------
        let shelfTopY: CGFloat = 252 + pushOffset * 0.75
        let shelfFrontY: CGFloat = 278 + pushOffset
        let shelfThickness: CGFloat = 18.0

        // Top gilded deck of the reciprocating pusher bar (perspective trapezoid)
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

        // Vertical front armored pushing face with yellow/black hazard chevrons & neon plasma vents!
        let frontFace = CGRect(x: 684, y: shelfFrontY, width: 562, height: shelfThickness)
        fill(ctx, frontFace, radius: 3, color: inkBlack)
        gradient(ctx, frontFace.insetBy(dx: 2, dy: 2), colors: [brassGold, brassDark])
        stroke(ctx, frontFace, radius: 3, color: inkBlack, width: 3.2)

        // Glowing neon power cells along the front face of the mechanical pusher bar
        let cellCount = 9
        let cellW: CGFloat = 48.0
        let cellGap: CGFloat = (frontFace.width - 28.0 - CGFloat(cellCount) * cellW) / CGFloat(cellCount - 1)
        for c in 0..<cellCount {
            let cx = frontFace.minX + 14.0 + CGFloat(c) * (cellW + cellGap)
            let cellRect = CGRect(x: cx, y: frontFace.minY + 3.5, width: cellW, height: shelfThickness - 7.0)
            let card = CrewPassAsset.card(at: c)
            let bCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
            let active = (release || state.phase == .cooling)
                ? state.stopCardIndices.contains(c)
                : ((Int(time * 6) + c) % 3 == 0)
            fill(ctx, cellRect, radius: 2.5, color: active ? (release ? popYellow : bCol) : panelDark)
            stroke(ctx, cellRect, radius: 2.5, color: inkBlack, width: 1.6)
        }

        // Row of bonus gem cubes & stacked gold coins riding on top of the reciprocating pusher shelf!
        for g in 0..<7 {
            let gx = 735.0 + CGFloat(g) * 76.0
            let gy = shelfFrontY - 7.0
            let col = g % 3 == 0 ? popPink : (g % 3 == 1 ? popCyan : popYellow)
            drawBeveledGoldChip(ctx, center: CGPoint(x: gx, y: gy), rx: 22, ry: 9.5, thickness: 5.0, rimCol: col)
        }

        // -----------------------------------------------------------------------------------------
        // B. Multi-Row Perspective Bed of 3D-Beveled AI Heroine Medallions & Gold Coins
        //    (`x: 520..1400, y: 295..468`, painter's order back-to-front so front coins overlap back coins)
        // -----------------------------------------------------------------------------------------
        // Row 0 (Back row right against the pusher face, y ~ 308..324)
        let row0Specs: [(xFrac: CGFloat, cardIdx: Int, rim: CGColor)] = [
            (-0.74, 3, popCyan), (-0.49, 4, popPurple), (-0.24, 5, popCyan),
            ( 0.00, 0, popPink), ( 0.24, 1, popOrange), ( 0.49, 2, popCyan), ( 0.74, 6, popPink)
        ]
        let row0Y = shelfFrontY + shelfThickness + 16.0 + forwardDrive * 0.45
        for item in row0Specs {
            let cx = 964.0 + item.xFrac * 355.0
            // Gold filler coins around the heroine medallion
            drawBeveledGoldChip(ctx, center: CGPoint(x: cx - 28, y: row0Y - 6), rx: 19, ry: 9, thickness: 4.5, rimCol: brassRim)
            drawBeveledGoldChip(ctx, center: CGPoint(x: cx + 26, y: row0Y - 4), rx: 19, ry: 9, thickness: 4.5, rimCol: brassGold)
            let isWin = (release || state.phase == .cooling) && state.stopCardIndices.contains(item.cardIdx)
            drawHeroineMedallionCoin(ctx, center: CGPoint(x: cx, y: row0Y), rx: 32, ry: 15.5, thickness: 6.0,
                                     cardIndex: item.cardIdx, rimColor: item.rim, highlight: isWin)
        }

        // Row 1 (Middle-back row, y ~ 348..364)
        let row1Specs: [(xFrac: CGFloat, cardIdx: Int, rim: CGColor)] = [
            (-0.82, 7, popYellow), (-0.54, 8, popPink), (-0.27, 3, popCyan),
            ( 0.00, 4, popPurple), ( 0.27, 5, popCyan), ( 0.54, 6, popOrange), ( 0.82, 0, popPink)
        ]
        let row1Y: CGFloat = 348.0 + forwardDrive * 0.78
        for (idx, item) in row1Specs.enumerated() {
            let wobble = reducedMotion ? 0 : sin(time * 3.2 + Double(idx)) * 2.5
            let cx = 964.0 + item.xFrac * 425.0 + CGFloat(wobble)
            drawBeveledGoldChip(ctx, center: CGPoint(x: cx - 34, y: row1Y - 8), rx: 24, ry: 11.5, thickness: 5.5, rimCol: brassGold)
            drawBeveledGoldChip(ctx, center: CGPoint(x: cx + 34, y: row1Y - 6), rx: 24, ry: 11.5, thickness: 5.5, rimCol: brassRim)
            let isWin = (release || state.phase == .cooling) && state.stopCardIndices.contains(item.cardIdx)
            drawHeroineMedallionCoin(ctx, center: CGPoint(x: cx, y: row1Y), rx: 40, ry: 20.0, thickness: 7.5,
                                     cardIndex: item.cardIdx, rimColor: item.rim, highlight: isWin)
        }

        // Row 2 (Middle-front showcase row featuring all 9 Heroines in bold 3D perspective, y ~ 392..412)
        let row2Specs: [(xFrac: CGFloat, cardIdx: Int, rim: CGColor)] = [
            (-0.86, 5, popCyan),   // 月白娘 KM
            (-0.60, 0, popPink),   // 双子猫娘 GM
            (-0.33, 3, popCyan),   // 鲸鱼娘 DS
            (-0.06, 1, popOrange), // 暖橘娘 CL
            ( 0.22, 2, popCyan),   // 白龙娘 GPT
            ( 0.50, 4, popPurple), // 千问娘 QW
            ( 0.78, 8, popPink)    // 豆包 DB
        ]
        let row2Y: CGFloat = 394.0 + forwardDrive * 1.05
        for (idx, item) in row2Specs.enumerated() {
            let wobble = reducedMotion ? 0 : cos(time * 3.2 + Double(idx) * 0.9) * 3.0
            let cx = 964.0 + item.xFrac * 495.0 + CGFloat(wobble)
            drawBeveledGoldChip(ctx, center: CGPoint(x: cx - 42, y: row2Y - 9), rx: 28, ry: 14, thickness: 6.5, rimCol: brassRim)
            let isWin = (release || state.phase == .cooling) && state.stopCardIndices.contains(item.cardIdx)
            drawHeroineMedallionCoin(ctx, center: CGPoint(x: cx, y: row2Y), rx: 50, ry: 26.0, thickness: 9.5,
                                     cardIndex: item.cardIdx, rimColor: item.rim, highlight: isWin)
            if idx % 2 == 0 {
                drawSparklingDiamondGem(ctx, center: CGPoint(x: cx + 44, y: row2Y + 4), size: 16,
                                        color: idx % 4 == 0 ? popCyan : popPink)
            }
        }

        // Row 3 (Front-edge cliff row teetering at the drop lip! Includes the 3 active Stop Target Heroines
        // plus GLM & Grok so all 9 heroines GM/CL/GPT/DS/QW/KM/GLM/GK/DB are prominently visible on the bed!)
        let s0 = state.stopCardIndices[0]
        let s1 = state.stopCardIndices[1]
        let s2 = state.stopCardIndices[2]
        let row3Specs: [(xFrac: CGFloat, cardIdx: Int, rim: CGColor)] = [
            (-0.78, 6,  popCyan),   // 阔耳狐娘 GLM
            (-0.46, s0, popPink),   // Stop Target 0
            (-0.14, 7,  popYellow), // 金发娘 GK
            ( 0.16, s1, popPurple), // Stop Target 1
            ( 0.48, s2, popCyan),   // Stop Target 2
            ( 0.78, 8,  popPink)    // 豆包 DB
        ]
        let row3Y: CGFloat = 438.0 + forwardDrive * 1.25
        for (idx, item) in row3Specs.enumerated() {
            // Teetering drop motion when the pusher shoves forward!
            let teeter = reducedMotion ? 0 : max(0, sin(time * freq + Double(idx) * 0.5)) * (release ? 14.0 : 7.0)
            let cx = 964.0 + item.xFrac * 540.0
            let cy = row3Y + CGFloat(teeter)
            drawBeveledGoldChip(ctx, center: CGPoint(x: cx - 48, y: cy - 8), rx: 32, ry: 16, thickness: 7.5, rimCol: brassGold)
            let isStopTarget = (idx == 1 || idx == 3 || idx == 4) && (release || state.phase == .cooling)
            drawHeroineMedallionCoin(ctx, center: CGPoint(x: cx, y: cy), rx: 58, ry: 30.0, thickness: 11.0,
                                     cardIndex: item.cardIdx, rimColor: item.rim, highlight: isStopTarget)
            drawSparklingDiamondGem(ctx, center: CGPoint(x: cx + 48, y: cy + 5), size: 19,
                                    color: idx % 2 == 0 ? popPurple : popCyan)
        }
    }

    // Draws a thick, cel-shaded 3D-beveled AI Heroine Medallion Coin with cylinder edge notches,
    // clipped circular heroine portrait thumbnail, company logo vector badge, and code label!
    private func drawHeroineMedallionCoin(_ ctx: CGContext, center c: CGPoint, rx: CGFloat, ry: CGFloat,
                                          thickness h: CGFloat, cardIndex: Int, rimColor: CGColor, highlight: Bool) {
        let card = CrewPassAsset.card(at: cardIndex)
        let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
        let activeRim = highlight ? popYellow : rimColor

        // 1. Heavy comic drop shadow on the coin bed
        let shadowRect = CGRect(x: c.x - rx - 2, y: c.y - ry + h + 3, width: (rx + 2) * 2, height: ry * 2)
        ctx.setFillColor(inkBlack.copy(alpha: 0.80)!)
        ctx.fillEllipse(in: shadowRect)

        // 2. 3D Extruded Cylinder Side Wall (from y = c.y to c.y + h)
        let sidePath = CGMutablePath()
        sidePath.move(to: CGPoint(x: c.x - rx, y: c.y))
        sidePath.addLine(to: CGPoint(x: c.x - rx, y: c.y + h))
        sidePath.addArc(center: CGPoint(x: c.x, y: c.y + h), radius: rx, startAngle: .pi, endAngle: 0, clockwise: true)
        // Use elliptical bottom arc for perspective accuracy
        let botRect = CGRect(x: c.x - rx, y: c.y - ry + h, width: rx * 2, height: ry * 2)
        ctx.saveGState()
        ctx.fillEllipse(in: botRect)
        ctx.restoreGState()

        let wallRect = CGRect(x: c.x - rx, y: c.y, width: rx * 2, height: ry + h)
        ctx.saveGState()
        let wallClip = CGMutablePath()
        wallClip.addRect(CGRect(x: c.x - rx, y: c.y, width: rx * 2, height: h))
        wallClip.addEllipse(in: botRect)
        ctx.addPath(wallClip)
        ctx.clip()
        gradient(ctx, wallRect, colors: [brassRim, brassGold, brassDark])
        // Vertical 3D coin reeding/notches along the cylinder thickness!
        let notchStep = max(6.0, rx / 5.0)
        var nx = c.x - rx + notchStep * 0.6
        while nx < c.x + rx - 3 {
            line(ctx, nx, c.y, nx, c.y + ry + h, inkBlack.copy(alpha: 0.65)!, 1.6)
            line(ctx, nx + 1.8, c.y, nx + 1.8, c.y + ry + h, comicWhite.copy(alpha: 0.45)!, 1.0)
            nx += notchStep
        }
        ctx.restoreGState()

        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(2.8)
        ctx.strokeEllipse(in: botRect)
        line(ctx, c.x - rx, c.y, c.x - rx, c.y + h, inkBlack, 2.8)
        line(ctx, c.x + rx, c.y, c.x + rx, c.y + h, inkBlack, 2.8)

        // 3. Top Beveled Medallion Face (Ellipse centered at `c` with semi-axes `rx`, `ry`)
        let topRect = CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2)
        ctx.saveGState()
        ctx.addEllipse(in: topRect)
        ctx.clip()
        gradient(ctx, topRect, colors: [activeRim, brandCol, brassDark])
        // Casino chip radial stripes around the rim
        for s in 0..<8 {
            let a = Double(s) * .pi / 4.0 + 0.2
            let p1 = CGPoint(x: c.x + CGFloat(cos(a)) * (rx * 0.70), y: c.y + CGFloat(sin(a)) * (ry * 0.70))
            let p2 = CGPoint(x: c.x + CGFloat(cos(a)) * (rx * 1.02), y: c.y + CGFloat(sin(a)) * (ry * 1.02))
            line(ctx, p1.x, p1.y, p2.x, p2.y, comicWhite.copy(alpha: 0.80)!, max(2.5, rx * 0.09))
        }
        ctx.restoreGState()

        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(2.8)
        ctx.strokeEllipse(in: topRect)

        // 4. Inner Recessed Heroine Portrait Thumbnail + Code Badge
        let inRx = rx * 0.74
        let inRy = ry * 0.74
        let inRect = CGRect(x: c.x - inRx, y: c.y - inRy, width: inRx * 2, height: inRy * 2)
        ctx.saveGState()
        ctx.addEllipse(in: inRect)
        ctx.clip()
        fill(ctx, inRect, radius: 0, color: inkBlack)
        // Draw upper face/bust of the heroine card inside the medallion!
        let portraitRect = CGRect(x: c.x - inRx, y: c.y - inRy * 1.15, width: inRx * 2, height: inRy * 2.8)
        drawCGImage(ctx, card.image, in: portraitRect)
        // Subtle bottom dark vignette so the code ribbon is super crisp
        gradient(ctx, CGRect(x: inRect.minX, y: c.y, width: inRect.width, height: inRy),
                 colors: [inkBlack.copy(alpha: 0.0)!, inkBlack.copy(alpha: 0.85)!])
        ctx.restoreGState()

        ctx.setStrokeColor(highlight ? comicWhite : brassRim)
        ctx.setLineWidth(highlight ? 2.6 : 1.8)
        ctx.strokeEllipse(in: inRect)

        // Crisp Heroine Code Label ("GM", "CL", "GPT", "DS", "QW", "KM", "GLM", "GK", "DB")
        if rx >= 26 {
            let fontSz = max(9.5, min(14.5, ry * 0.48))
            let label = rx >= 44 ? "\(card.code)·\(card.name.prefix(2))" : card.code
            Draw.centeredText(ctx, label, cx: Int(c.x + 1), y: Int(c.y + inRy * 0.12 + 1),
                              font: .monospacedSystemFont(ofSize: fontSz, weight: .bold), color: inkBlack)
            Draw.centeredText(ctx, label, cx: Int(c.x), y: Int(c.y + inRy * 0.12),
                              font: .monospacedSystemFont(ofSize: fontSz, weight: .bold),
                              color: highlight ? popYellow : comicWhite)
        }
    }

    // Smaller beveled golden arcade token coin for bed density
    private func drawBeveledGoldChip(_ ctx: CGContext, center c: CGPoint, rx: CGFloat, ry: CGFloat,
                                     thickness h: CGFloat, rimCol: CGColor) {
        let botRect = CGRect(x: c.x - rx, y: c.y - ry + h, width: rx * 2, height: ry * 2)
        ctx.setFillColor(brassDark)
        ctx.fillEllipse(in: botRect)
        ctx.setStrokeColor(inkBlack); ctx.setLineWidth(2.0)
        ctx.strokeEllipse(in: botRect)

        let topRect = CGRect(x: c.x - rx, y: c.y - ry, width: rx * 2, height: ry * 2)
        ctx.saveGState()
        ctx.addEllipse(in: topRect); ctx.clip()
        gradient(ctx, topRect, colors: [rimCol, brassGold, brassDark])
        ctx.restoreGState()
        ctx.setStrokeColor(inkBlack); ctx.setLineWidth(2.0)
        ctx.strokeEllipse(in: topRect)
        ctx.setStrokeColor(comicWhite.copy(alpha: 0.65)!); ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: topRect.insetBy(dx: 3.5, dy: 2.0))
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
        let comboTarget = comboWinScore(for: state.activeCombo)
        let baseScore = state.eruptions * 15_000 + state.energy * 650
        let liveWin: Int
        if release {
            let p = min(1.0, state.phaseTime / 1.7)
            liveWin = baseScore + Int(Double(comboTarget) * p) + Int(time * 950) % 100
        } else if state.phase == .cooling {
            liveWin = baseScore + comboTarget
        } else if working {
            liveWin = baseScore + Int(time * 85) % 650
        } else {
            liveWin = max(12_850, baseScore)
        }
        let winStr = String(format: "%05d", min(99_999, liveWin))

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

    // MARK: - 5. Full-Screen Jackpot Coin Fountain ("全屏金币喷泉 / FEVER TIME!") during `erupting`

    private func drawFullScreenJackpotCoinFountain(_ ctx: CGContext, state: AgentStageState,
                                                   time: Double, release: Bool) {
        let elapsed = release ? state.phaseTime : (AgentStageState.eruptionDuration + state.phaseTime)
        let fade = release ? 1.0 : max(0.0, 1.0 - state.phaseTime / AgentStageState.cooldownDuration)
        guard fade > 0.05 else { return }

        // Plasma beam flash from the right cannon muzzle `(1825, 198)` across the stage
        let muzzle = CGPoint(x: 1825, y: 198)
        if release {
            let beamPath = CGMutablePath()
            beamPath.move(to: muzzle)
            beamPath.addLine(to: CGPoint(x: 520, y: 80))
            beamPath.addLine(to: CGPoint(x: 520, y: 310))
            beamPath.closeSubpath()
            ctx.setFillColor(popYellow.copy(alpha: 0.14 * fade)!)
            ctx.addPath(beamPath); ctx.fillPath()
        }

        // 22 parabolic golden jackpot & heroine coins blasting from the cannon muzzle across the 1920×480 screen!
        let coinCount = 22
        for i in 0..<coinCount {
            let cyclePeriod = 1.15
            let rawT = (elapsed * 1.35 + Double(i) * 0.11).truncatingRemainder(dividingBy: cyclePeriod) / cyclePeriod
            let u = CGFloat(rawT)
            // Launch velocity fans across x = 260..1620
            let targetX = CGFloat(280 + ((i * 173) % 1320))
            let arcHeight = CGFloat(95 + ((i * 67) % 130))
            let x = muzzle.x + (targetX - muzzle.x) * u
            let linearY = muzzle.y + (455.0 - muzzle.y) * u
            let y = linearY - sin(u * .pi) * arcHeight

            let cardIdx = (i + state.cycle) % 9
            let rimCol: CGColor = i % 3 == 0 ? popYellow : (i % 3 == 1 ? popPink : popCyan)
            let rx: CGFloat = CGFloat(18 + (i % 4) * 4)
            let ry: CGFloat = rx * CGFloat(0.55 + 0.30 * abs(sin(time * 9 + Double(i))))

            // Sparkling comet wake
            line(ctx, x + 18, y - 10, x, y, popYellow.copy(alpha: 0.70 * fade)!, 3.0)
            circle(ctx, CGPoint(x: x + 10, y: y - 5), 3.0, comicWhite)

            drawHeroineMedallionCoin(ctx, center: CGPoint(x: x, y: y), rx: rx, ry: ry, thickness: 4.5,
                                     cardIndex: cardIdx, rimColor: rimCol, highlight: true)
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

        // 2. Left Action Plaque over lower-left signage (`x: 18, y: 312, w: 280, h: 34`)
        let workingCount = agents.filter(\.isWorking).count
        let statusStr = release
            ? "🔥 全屏金币喷泉 · \(combo.multiplier)!"
            : (workingCount > 0 ? "🪙 \(workingCount) 个 Agent 正在投币推进!" : "🪙 9 位 AI 同事奖章已在推币台就位")
        chamferPlaque(ctx, CGRect(x: 18, y: 312, width: 292, height: 32),
                      text: statusStr,
                      fillCol: inkBlack,
                      borderCol: release ? popYellow : popCyan,
                      textCol: release ? popYellow : comicWhite, size: 12.0)

        // 3. Center Stage Combo / Fever Roulette Banner right below the backstage wheel (`x: 744, y: 234, w: 440, h: 28`)
        let wheelBanner = CGRect(x: 744, y: 234, width: 440, height: 28)
        let wheelText: String
        if showCombo {
            wheelText = "★ \(combo.badge) · \(combo.multiplier) ★"
        } else {
            let cards = state.stopCardIndices.map { CrewPassAsset.card(at: $0).code }.joined(separator: "·")
            wheelText = "★ FEVER WHEEL · 9 HEROINES [\(cards)] ★"
        }
        chamferPlaque(ctx, wheelBanner,
                      text: wheelText,
                      fillCol: showCombo ? popYellow : inkBlack,
                      borderCol: showCombo ? inkBlack : popCyan,
                      textCol: showCombo ? inkBlack : popYellow, size: 12.5)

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
