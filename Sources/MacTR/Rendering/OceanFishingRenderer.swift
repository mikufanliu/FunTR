// OceanFishingRenderer.swift — Theme 5: Deep-Sea Arcade Ocean Fishing Master (深海捕鱼达人)
//
// Dedicated 1920 × 480 60fps full-screen Arcade Ocean Fishing cabinet combining:
//   1. Layered cel-shaded bioluminescent deep-sea coral reef stage & brass porthole HUD bezels (`OceanFishingAsset.oceanBackdrop`)
//   2. Foreground riveted brass submarine turret deck & golden coin trays (`OceanFishingAsset.foregroundDeck`)
//   3. Rich swimming sea creatures across `x: 240..1680, y: 65..380`:
//      - DeepSeek Blue Whale (`鲸鱼娘·DS` Boss, `500×`) with flowing fins & `CrewPassAsset.card(at: 3)` crest
//      - Golden Mecha Manta / Dragon Boss (`777× 海皇BOSS`) surrounded by all 3 turrets' laser beams during `erupting`
//      - 9 AI Crew Pass Heroine Bionic Jellyfish / Mermaid Sub-Pods (`GM`, `CL`, `GPT`, `DS`, `QW`, `KM`, `GLM`, `GK`, `DB`)
//      - Schools of cel-shaded neon tropical fish, glowing pufferfish & cyber-turtles
//   4. 3 Bottom AI Plasma Turrets (`x = 520, 960, 1400, y = 435`):
//      - Left: GEMINI (Pink/Magenta twin-barrel plasma cannon)
//      - Center: CODEX / GPT (Cyan heavy rail-harpooneer)
//      - Right: CLAUDE (Orange solar-flare net launcher)
//      Aiming smoothly at target fish, recoiling & firing plasma torpedoes on real AI tool calls (`state.pulseAt`)
//   5. Expanding Hexagonal Laser Capture Nets (`激光捕鱼网`: `READ`, `EDIT`, `RUN`, `SEARCH`), golden hit-flash,
//      multiplier popups (`+300×`, `+500×`), and parabolic cascades of `CoinPusherRenderer.drawUnifiedArcadeToken`
//      3D medallions flying into the turret coin trays!
//   6. Left & Right Submarine Porthole HUDs & Full-Screen `20/20` Super Tide Boss Laser Eruption (`鱼潮来袭 · 全屏激光暴击`).
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

/**
 * 60fps renderer for the Deep-Sea Arcade Ocean Fishing (`oceanFishing`) display theme.
 *
 * @author liuyuxiang
 */
final class OceanFishingRenderer {

    private enum CreatureKind {
        case heroinePod(Int)     // 0..<9 AI Crew Pass Heroine Bionic Jellyfish / Sub-Pod
        case deepSeekWhale       // Giant glowing cyber blue whale (`鲸鱼娘·DS`, 500x)
        case goldenSeaEmperor    // Golden Mecha Dragon / Manta Ray (`777x 海皇BOSS`)
        case neonTropical        // Small neon tropical reef fish
        case cyberPuffer         // Glowing spiky cyber pufferfish
        case mechaTurtle         // Bioluminescent armored sea turtle
    }

    private struct SeaCreature {
        let id: Int
        let kind: CreatureKind
        var baseX: CGFloat
        var baseY: CGFloat
        let speed: CGFloat       // px/sec (+ right, - left)
        let ampY: CGFloat
        let freqY: Double
        let phase: Double
        let scale: CGFloat
        let multiplierText: String
        let cardIndex: Int
        var hitUntil: Double
    }

    private struct PlasmaShell {
        let id: Int
        let turretIndex: Int     // 0 = Gemini (520), 1 = Codex (960), 2 = Claude (1400)
        let agentKind: AgentKind
        let toolCategory: AgentToolCategory
        let startPos: CGPoint
        let targetPos: CGPoint
        let targetCreatureID: Int
        let cardIndex: Int
        let multiplierText: String
        let spawnTime: Double
        let flightDuration: Double
    }

    private struct LaserCaptureNet {
        let id: Int
        let center: CGPoint
        let agentKind: AgentKind
        let toolCategory: AgentToolCategory
        let cardIndex: Int
        let multiplierText: String
        let spawnTime: Double
        let duration: Double
    }

    private struct FlyingBountyCoin {
        let id: Int
        let startPos: CGPoint
        let endPos: CGPoint
        let apexY: CGFloat
        let cardIndex: Int
        let agentKind: AgentKind
        let spawnTime: Double
        let duration: Double
    }

    private var creatures: [SeaCreature] = []
    private var shells: [PlasmaShell] = []
    private var nets: [LaserCaptureNet] = []
    private var flyingCoins: [FlyingBountyCoin] = []
    private var turretAngles: [CGFloat] = [-0.25, 0.0, 0.25]   // radians from straight up (0 = up)
    private var turretRecoilUntil: [Double] = [-10, -10, -10]
    private var lastObservedCalls: Int = -1
    private var lastSimTime: Double?
    private var nextEntityID: Int = 1
    private var caughtFishCount: Int = 128
    private var eruptCoinSpawnTick: Int = 0

    private let turretPositions: [CGPoint] = [
        CGPoint(x: 520, y: 435),
        CGPoint(x: 960, y: 435),
        CGPoint(x: 1400, y: 435)
    ]

    private let inkBlack   = CGColor(red: 0.025, green: 0.030, blue: 0.060, alpha: 1)
    private let panelDark  = CGColor(red: 0.045, green: 0.075, blue: 0.145, alpha: 1)
    private let abyssBlue  = CGColor(red: 0.020, green: 0.095, blue: 0.220, alpha: 1)
    private let comicWhite = CGColor(red: 0.992, green: 0.985, blue: 0.955, alpha: 1)
    private let popYellow  = CGColor(red: 1.000, green: 0.865, blue: 0.120, alpha: 1)
    private let popPink    = CGColor(red: 1.000, green: 0.175, blue: 0.580, alpha: 1)
    private let popCyan    = CGColor(red: 0.050, green: 0.945, blue: 0.995, alpha: 1)
    private let popOrange  = CGColor(red: 1.000, green: 0.475, blue: 0.120, alpha: 1)
    private let popGreen   = CGColor(red: 0.160, green: 0.965, blue: 0.560, alpha: 1)
    private let popPurple  = CGColor(red: 0.690, green: 0.280, blue: 1.000, alpha: 1)
    private let brassGold  = CGColor(red: 0.890, green: 0.670, blue: 0.220, alpha: 1)
    private let brassDark  = CGColor(red: 0.440, green: 0.285, blue: 0.080, alpha: 1)
    private let brassRim   = CGColor(red: 0.985, green: 0.855, blue: 0.440, alpha: 1)
    private let gunmetalHi = CGColor(red: 0.135, green: 0.175, blue: 0.265, alpha: 0.96)
    private let gunmetalLo = CGColor(red: 0.045, green: 0.065, blue: 0.115, alpha: 0.98)

    private func agentColor(_ kind: AgentKind) -> CGColor {
        switch kind {
        case .gemini: popPink
        case .codex:  popCyan
        case .claude: popOrange
        }
    }

    private func turretIndex(for kind: AgentKind) -> Int {
        switch kind {
        case .gemini: 0
        case .codex:  1
        case .claude: 2
        }
    }

    func draw(_ ctx: CGContext, entries agents: [AgentEntry], scene: AgentStageScene,
              demo: Bool, reducedMotion: Bool) {
        let state = scene.state
        let motion = scene.motion
        let t = state.animationTime
        let release = state.phase == .erupting
        let cooling = state.phase == .cooling
        let critical = state.phase == .critical
        let working = agents.contains { $0.isWorking }
        let pressure = release ? max(0, 1 - state.phaseTime / AgentStageState.eruptionDuration)
            : cooling ? 0 : Double(state.energy) / Double(AgentStageState.threshold)

        updateOceanSimulation(state: state, agents: agents, time: t,
                              working: working, release: release, reducedMotion: reducedMotion)

        let shakeAmp: Double = reducedMotion ? 0 : (release ? 2.4 : (critical ? 1.1 : (working ? 0.35 : 0)))
        let sx = sin(t * 63) * shakeAmp
        let sy = cos(t * 51) * shakeAmp * 0.75

        ctx.saveGState()
        ctx.translateBy(x: sx, y: sy)

        // =========================================================================================
        // LAYER 1 (BIOLUMINESCENT DEEP-SEA STAGE): Hand-painted 1920 × 480 cyber-ocean backdrop
        // + animated volumetric god-rays, rising bubbles & underwater sonar caustic rings
        // =========================================================================================
        drawCGImage(ctx, OceanFishingAsset.oceanBackdrop, in: CGRect(x: 0, y: 0, width: 1920, height: 480))
        drawUnderwaterGodRaysAndBubbles(ctx, time: t, pressure: pressure, release: release, reducedMotion: reducedMotion)

        // =========================================================================================
        // LAYER 2 (SWIMMING SEA CREATURES & 9 AI HEROINE SEA-BOSSES / SUB-PODS):
        // Clipped to the central underwater hunting arena so fish swim naturally behind the left/right
        // brass porthole HUD frames!
        // =========================================================================================
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 232, y: 24, width: 1456, height: 416))
        drawSwimmingSeaCreatures(ctx, state: state, time: t, release: release, cooling: cooling, reducedMotion: reducedMotion)
        ctx.restoreGState()

        // =========================================================================================
        // LAYER 3 (EXPANDING HEXAGONAL LASER NETS, TORPEDO SHELLS & FULL-SCREEN 20/20 SUPER TIDE):
        // =========================================================================================
        drawExpandingLaserNets(ctx, time: t, release: release)
        drawInFlightPlasmaShells(ctx, time: t)

        if release || cooling {
            drawSuperTideLaserEruption(ctx, state: state, time: t, release: release, reducedMotion: reducedMotion)
        }

        // =========================================================================================
        // LAYER 4 (FOREGROUND BRASS SUBMARINE DECK + 3 ROTATING AI PLASMA TURRETS + BOUNTY COINS):
        // =========================================================================================
        drawCGImage(ctx, OceanFishingAsset.foregroundDeck, in: CGRect(x: 0, y: 372, width: 1920, height: 108))
        drawThreeBottomPlasmaTurrets(ctx, state: state, agents: agents, time: t,
                                     working: working, critical: critical, release: release)
        drawParabolicBountyCoins(ctx, time: t, release: release)

        // =========================================================================================
        // LAYER 5 (LEFT & RIGHT SUBMARINE PORTHOLE HUDS & CHAMFERED BRASS PLAQUES):
        // =========================================================================================
        drawSubmarinePortholeHUDs(ctx, state: state, motion: motion, agents: agents,
                                  time: t, working: working, critical: critical, release: release, cooling: cooling)

        ctx.restoreGState()

        if demo {
            chamferPlaque(ctx, CGRect(x: 1712, y: 446, width: 192, height: 24),
                          text: "DEMO · 深海捕鱼达人", fillCol: inkBlack, borderCol: popYellow, textCol: popYellow, size: 11)
        }
    }

    // MARK: - Ocean Simulation & Real-Time Tool Firing Logic

    private func seedCreaturesIfNeeded() {
        guard creatures.isEmpty else { return }

        // 1. All 9 AI Crew Pass Heroine Bionic Jellyfish / Mermaid Sub-Pods
        let podY: [CGFloat] = [96, 152, 214, 276, 118, 184, 252, 312, 140]
        let podX: [CGFloat] = [340, 520, 720, 910, 1080, 1240, 1410, 1560, 620]
        let podSpeeds: [CGFloat] = [46, -42, 52, -48, 44, -50, 38, -45, 49]
        let podMults = ["150×", "180×", "200×", "300×", "160×", "180×", "150×", "220×", "160×"]

        for idx in 0..<9 {
            creatures.append(SeaCreature(
                id: nextID(),
                kind: .heroinePod(idx),
                baseX: podX[idx],
                baseY: podY[idx],
                speed: podSpeeds[idx],
                ampY: CGFloat(10 + (idx % 3) * 4),
                freqY: 1.5 + Double(idx % 4) * 0.35,
                phase: Double(idx) * 0.85,
                scale: 1.0,
                multiplierText: podMults[idx],
                cardIndex: idx,
                hitUntil: -10
            ))
        }

        // 2. DeepSeek Cyber Blue Whale Boss (`鲸鱼娘·DS`, 500x)
        creatures.append(SeaCreature(
            id: nextID(),
            kind: .deepSeekWhale,
            baseX: 1180,
            baseY: 132,
            speed: -34,
            ampY: 9,
            freqY: 1.1,
            phase: 0.4,
            scale: 1.25,
            multiplierText: "500×",
            cardIndex: 3, // DeepSeek
            hitUntil: -10
        ))

        // 3. Golden Mecha Dragon / Manta Ray (`777× 海皇BOSS`)
        creatures.append(SeaCreature(
            id: nextID(),
            kind: .goldenSeaEmperor,
            baseX: 960,
            baseY: 196,
            speed: 30,
            ampY: 12,
            freqY: 1.25,
            phase: 1.7,
            scale: 1.35,
            multiplierText: "777×",
            cardIndex: 0,
            hitUntil: -10
        ))

        // 4. Schools of Neon Tropical Fish, Cyber Pufferfish & Mecha Turtles for rich arcade density
        let schoolSpecs: [(CreatureKind, CGFloat, CGFloat, CGFloat, String)] = [
            (.neonTropical, 290, 82, 68, "20×"),
            (.neonTropical, 330, 94, 68, "20×"),
            (.neonTropical, 820, 336, -64, "30×"),
            (.neonTropical, 865, 348, -64, "30×"),
            (.neonTropical, 1340, 88, -72, "25×"),
            (.neonTropical, 1510, 295, 62, "30×"),
            (.cyberPuffer, 460, 322, 36, "80×"),
            (.cyberPuffer, 1290, 228, -38, "80×"),
            (.mechaTurtle, 640, 240, 32, "120×"),
            (.mechaTurtle, 1480, 168, -34, "120×")
        ]
        for (i, spec) in schoolSpecs.enumerated() {
            creatures.append(SeaCreature(
                id: nextID(),
                kind: spec.0,
                baseX: spec.1,
                baseY: spec.2,
                speed: spec.3,
                ampY: CGFloat(6 + (i % 3) * 3),
                freqY: 2.0 + Double(i % 4) * 0.4,
                phase: Double(i) * 1.1,
                scale: 0.92,
                multiplierText: spec.4,
                cardIndex: i % 9,
                hitUntil: -10
            ))
        }
    }

    private func nextID() -> Int {
        defer { nextEntityID += 1 }
        return nextEntityID
    }

    private func creaturePosition(_ c: SeaCreature, time: Double, release: Bool) -> CGPoint {
        if case .goldenSeaEmperor = c.kind, release {
            // During 20/20 Super Tide Eruption, the Golden Sea Emperor Boss locks near center stage!
            let cx: CGFloat = 960 + CGFloat(sin(time * 2.4)) * 75
            let cy: CGFloat = 192 + CGFloat(cos(time * 3.1)) * 18
            return CGPoint(x: cx, y: cy)
        }
        let arenaMinX: CGFloat = 220
        let arenaSpan: CGFloat = 1480
        let rawX = c.baseX + c.speed * CGFloat(time)
        var wrapped = (rawX - arenaMinX).truncatingRemainder(dividingBy: arenaSpan)
        if wrapped < 0 { wrapped += arenaSpan }
        let x = arenaMinX + wrapped
        let y = c.baseY + CGFloat(sin(time * c.freqY + c.phase)) * c.ampY
        return CGPoint(x: x, y: y)
    }

    private func updateOceanSimulation(state: AgentStageState, agents: [AgentEntry], time: Double,
                                       working: Bool, release: Bool, reducedMotion: Bool) {
        seedCreaturesIfNeeded()

        let dt = min(0.12, max(0.0, time - (lastSimTime ?? time)))
        lastSimTime = time

        if lastObservedCalls < 0 {
            lastObservedCalls = state.totalObservedCalls
        }

        // Fire plasma shells whenever new tool calls arrive (`state.totalObservedCalls` increments)
        if state.totalObservedCalls > lastObservedCalls {
            let delta = min(4, state.totalObservedCalls - lastObservedCalls)
            for d in 0..<delta {
                let seq = lastObservedCalls + d + 1
                let kind: AgentKind
                if d == delta - 1 {
                    kind = state.lastPulseKind
                } else {
                    kind = [AgentKind.gemini, .codex, .claude][seq % 3]
                }
                let cat = state.lastToolCategory
                spawnShellAndCaptureSequence(agentKind: kind, category: cat, seq: seq, time: time, release: release)
            }
            lastObservedCalls = state.totalObservedCalls
        }

        // Convert shells that reached `flightDuration` into expanding hexagonal laser nets + flying bounty coins!
        var remainingShells: [PlasmaShell] = []
        for sh in shells {
            let elapsed = time - sh.spawnTime
            if elapsed >= sh.flightDuration {
                triggerNetAndBounty(from: sh, at: time)
            } else {
                remainingShells.append(sh)
            }
        }
        shells = remainingShells

        // During 20/20 Super Tide Eruption, continuously rain 3D medallions from the Golden Sea Emperor Boss to all 3 trays!
        if release && !reducedMotion {
            let tick = Int(time * 12.0)
            if tick != eruptCoinSpawnTick {
                eruptCoinSpawnTick = tick
                let tIdx = abs(tick) % 3
                let trayPos = CGPoint(x: turretPositions[tIdx].x, y: 454)
                let bossPos = CGPoint(
                    x: 960 + CGFloat(sin(Double(tick) * 1.7)) * 140,
                    y: 190 + CGFloat(cos(Double(tick) * 2.3)) * 45
                )
                let kind = [AgentKind.gemini, .codex, .claude][tIdx]
                flyingCoins.append(FlyingBountyCoin(
                    id: nextID(),
                    startPos: bossPos,
                    endPos: trayPos,
                    apexY: min(bossPos.y, trayPos.y) - CGFloat(45 + (abs(tick) % 3) * 22),
                    cardIndex: abs(tick) % 9,
                    agentKind: kind,
                    spawnTime: time,
                    duration: 0.72
                ))
            }
        }

        // Prune expired nets and coins
        nets.removeAll { time - $0.spawnTime > $0.duration }
        flyingCoins.removeAll { time - $0.spawnTime > $0.duration }

        // Smoothly aim each of the 3 turrets toward its active target or swimming fish
        for tIdx in 0..<3 {
            let turretOrigin = turretPositions[tIdx]
            let targetPt: CGPoint
            if release {
                // Lock all 3 turrets onto the center Golden Sea Emperor Boss during 20/20 FEVER!
                if let boss = creatures.first(where: { if case .goldenSeaEmperor = $0.kind { return true }; return false }) {
                    targetPt = creaturePosition(boss, time: time, release: true)
                } else {
                    targetPt = CGPoint(x: 960, y: 192)
                }
            } else if let activeShell = shells.last(where: { $0.turretIndex == tIdx }) {
                targetPt = activeShell.targetPos
            } else {
                // Track a preferred swimming creature in this turret's sector
                let sectorCreatures = creatures.enumerated().map { (idx, c) -> (CGPoint, Int) in
                    (creaturePosition(c, time: time, release: false), idx)
                }
                let chosen = sectorCreatures.min { a, b in
                    let preferredX = turretOrigin.x + CGFloat(tIdx - 1) * 90
                    return abs(a.0.x - preferredX) < abs(b.0.x - preferredX)
                }
                targetPt = chosen?.0 ?? CGPoint(x: turretOrigin.x, y: 200)
            }
            let dx = targetPt.x - turretOrigin.x
            let dy = targetPt.y - turretOrigin.y
            let desiredAngle = max(-1.08, min(1.08, atan2(dx, max(40, -dy))))
            let blend = min(1.0, CGFloat(dt * 9.0))
            turretAngles[tIdx] += (desiredAngle - turretAngles[tIdx]) * blend
        }
    }

    private func spawnShellAndCaptureSequence(agentKind: AgentKind, category: AgentToolCategory,
                                              seq: Int, time: Double, release: Bool) {
        let tIdx = turretIndex(for: agentKind)
        let origin = turretPositions[tIdx]
        turretRecoilUntil[tIdx] = time + 0.28

        // Pick a target creature in the ocean arena
        let preferredCard = AgentStageState.pickCardIndex(toolID: "fish-\(seq)", category: category, kind: agentKind, seq: seq)
        var chosenIndex = creatures.firstIndex { c in
            if case .heroinePod(let idx) = c.kind { return idx == preferredCard }
            return false
        } ?? (seq % creatures.count)

        if seq % 5 == 0, let whaleIdx = creatures.firstIndex(where: { if case .deepSeekWhale = $0.kind { return true }; return false }) {
            chosenIndex = whaleIdx
        } else if release, let empIdx = creatures.firstIndex(where: { if case .goldenSeaEmperor = $0.kind { return true }; return false }) {
            chosenIndex = empIdx
        }

        let flightDur = 0.24
        let targetCreature = creatures[chosenIndex]
        let impactPos = creaturePosition(targetCreature, time: time + flightDur, release: release)

        // Immediately snap turret angle closer to target for responsive arcade feel
        let dx = impactPos.x - origin.x
        let dy = impactPos.y - origin.y
        turretAngles[tIdx] = max(-1.08, min(1.08, atan2(dx, max(40, -dy))))

        let muzzleTip = CGPoint(
            x: origin.x + sin(turretAngles[tIdx]) * 54,
            y: origin.y - cos(turretAngles[tIdx]) * 54
        )

        shells.append(PlasmaShell(
            id: nextID(),
            turretIndex: tIdx,
            agentKind: agentKind,
            toolCategory: category,
            startPos: muzzleTip,
            targetPos: impactPos,
            targetCreatureID: targetCreature.id,
            cardIndex: targetCreature.cardIndex,
            multiplierText: targetCreature.multiplierText,
            spawnTime: time,
            flightDuration: flightDur
        ))
    }

    private func triggerNetAndBounty(from shell: PlasmaShell, at time: Double) {
        if let idx = creatures.firstIndex(where: { $0.id == shell.targetCreatureID }) {
            creatures[idx].hitUntil = time + 0.75
        }
        caughtFishCount += 1

        nets.append(LaserCaptureNet(
            id: nextID(),
            center: shell.targetPos,
            agentKind: shell.agentKind,
            toolCategory: shell.toolCategory,
            cardIndex: shell.cardIndex,
            multiplierText: shell.multiplierText,
            spawnTime: time,
            duration: 0.78
        ))

        // Spawn 4 parabolic 3D arcade medallions flying from the captured fish down into the firing turret's coin tray!
        let trayCenter = CGPoint(x: turretPositions[shell.turretIndex].x, y: 454)
        for k in 0..<4 {
            let spreadX = CGFloat(k - 1) * 18 - 9
            let start = CGPoint(x: shell.targetPos.x + spreadX, y: shell.targetPos.y + CGFloat(k % 2) * 10)
            let end = CGPoint(x: trayCenter.x + CGFloat(k - 1) * 12, y: trayCenter.y)
            flyingCoins.append(FlyingBountyCoin(
                id: nextID(),
                startPos: start,
                endPos: end,
                apexY: min(start.y, end.y) - CGFloat(48 + k * 14),
                cardIndex: (shell.cardIndex + k) % 9,
                agentKind: shell.agentKind,
                spawnTime: time + Double(k) * 0.055,
                duration: 0.68
            ))
        }
    }

    // MARK: - Layer 1: Underwater Volumetric God-Rays & Bioluminescent Bubbles

    private func drawUnderwaterGodRaysAndBubbles(_ ctx: CGContext, time: Double, pressure: Double,
                                                 release: Bool, reducedMotion: Bool) {
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 240, y: 0, width: 1440, height: 420))

        // Subtle animated volumetric light shafts from the ocean surface
        let rayCount = 7
        for i in 0..<rayCount {
            let phase = Double(i) * 0.9 + (reducedMotion ? 0 : time * 0.55)
            let topX: CGFloat = 520 + CGFloat(i) * 145 + CGFloat(sin(phase)) * 24
            let spread: CGFloat = CGFloat(sin(phase * 1.3)) * 35
            let rayPath = CGMutablePath()
            rayPath.move(to: CGPoint(x: topX - 22, y: 0))
            rayPath.addLine(to: CGPoint(x: topX + 22, y: 0))
            rayPath.addLine(to: CGPoint(x: topX + 95 + spread, y: 390))
            rayPath.addLine(to: CGPoint(x: topX - 95 + spread, y: 390))
            rayPath.closeSubpath()

            let rayCol = release ? popYellow : (i % 2 == 0 ? popCyan : popPink)
            let alpha: CGFloat = release ? 0.11 : CGFloat(0.045 + pressure * 0.035)
            ctx.setFillColor(rayCol.copy(alpha: alpha)!)
            ctx.addPath(rayPath)
            ctx.fillPath()
        }

        // Rising bioluminescent deep-sea bubbles across the hunting arena
        if !reducedMotion {
            for b in 0..<26 {
                let speed = 28.0 + Double(b % 5) * 9.0
                let rawY = 410.0 - ((time * speed + Double(b) * 37.0).truncatingRemainder(dividingBy: 390.0))
                let bx = 270.0 + Double((b * 67) % 1380) + sin(time * 2.2 + Double(b)) * 9.0
                let br = CGFloat(2.2 + Double(b % 4) * 1.3)
                let bPt = CGPoint(x: bx, y: rawY)
                ring(ctx, bPt, br, popCyan.copy(alpha: 0.55)!, 1.2)
                circle(ctx, CGPoint(x: bPt.x - br * 0.3, y: bPt.y - br * 0.3), br * 0.32, comicWhite.copy(alpha: 0.75)!)
            }
        }
        ctx.restoreGState()
    }

    // MARK: - Layer 2: Swimming Sea Creatures & 9 AI Heroine Bionic Pods / Bosses

    private func drawSwimmingSeaCreatures(_ ctx: CGContext, state: AgentStageState, time: Double,
                                          release: Bool, cooling: Bool, reducedMotion: Bool) {
        // Draw smaller school fish first, then Heroine Bionic Pods, then Giant Whale & Sea Emperor Bosses on top
        let sorted = creatures.sorted { a, b in
            rank(of: a.kind) < rank(of: b.kind)
        }

        for creature in sorted {
            let pos = creaturePosition(creature, time: reducedMotion ? 1.0 : time, release: release)
            let facingRight = creature.speed >= 0
            let isHit = (time < creature.hitUntil) || (release && isBoss(creature.kind))

            switch creature.kind {
            case .neonTropical:
                drawNeonTropicalFish(ctx, center: pos, facingRight: facingRight, scale: creature.scale,
                                     cardIndex: creature.cardIndex, time: time, isHit: isHit)
            case .cyberPuffer:
                drawCyberPufferfish(ctx, center: pos, facingRight: facingRight, scale: creature.scale,
                                    time: time, isHit: isHit)
            case .mechaTurtle:
                drawMechaSeaTurtle(ctx, center: pos, facingRight: facingRight, scale: creature.scale,
                                   time: time, isHit: isHit)
            case .heroinePod(let idx):
                let isStopTarget = (release || cooling) && state.stopCardIndices.contains(idx)
                drawHeroineBionicJellyPod(ctx, center: pos, cardIndex: idx, facingRight: facingRight,
                                          multiplier: creature.multiplierText, time: time,
                                          isHit: isHit || isStopTarget)
            case .deepSeekWhale:
                drawDeepSeekBlueWhaleBoss(ctx, center: pos, facingRight: facingRight, time: time, isHit: isHit)
            case .goldenSeaEmperor:
                drawGoldenSeaEmperorBoss(ctx, center: pos, facingRight: facingRight, time: time,
                                         release: release, isHit: isHit)
            }
        }
    }

    private func rank(of kind: CreatureKind) -> Int {
        switch kind {
        case .neonTropical: 0
        case .cyberPuffer: 1
        case .mechaTurtle: 2
        case .heroinePod: 3
        case .deepSeekWhale: 4
        case .goldenSeaEmperor: 5
        }
    }

    private func isBoss(_ kind: CreatureKind) -> Bool {
        switch kind {
        case .deepSeekWhale, .goldenSeaEmperor: true
        default: false
        }
    }

    /// Draws one of the 9 AI Crew Pass Heroine Bionic Jellyfish / Sub-Capsule Pods (`GM`, `CL`, `GPT`, `DS`, `QW`, `KM`, `GLM`, `GK`, `DB`)
    private func drawHeroineBionicJellyPod(_ ctx: CGContext, center c: CGPoint, cardIndex: Int,
                                           facingRight: Bool, multiplier: String, time: Double, isHit: Bool) {
        let card = CrewPassAsset.card(at: cardIndex)
        let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
        let rimCol = isHit ? popYellow : brandCol

        ctx.saveGState()
        // 1. Flowing Bioluminescent Jellyfish Tentacles / Cyber-Fins trailing behind & below
        for t in 0..<4 {
            let spread = CGFloat(t - 1) * 9.5 - 4.5
            let wave1 = CGFloat(sin(time * 5.2 + Double(t + cardIndex))) * 8.0
            let wave2 = CGFloat(cos(time * 4.4 + Double(t * 2))) * 11.0
            let p = CGMutablePath()
            p.move(to: CGPoint(x: c.x + spread * 0.6, y: c.y + 16))
            p.addCurve(to: CGPoint(x: c.x + spread + wave2, y: c.y + 44),
                       control1: CGPoint(x: c.x + spread + wave1, y: c.y + 26),
                       control2: CGPoint(x: c.x + spread - wave1, y: c.y + 35))
            ctx.setStrokeColor(inkBlack)
            ctx.setLineWidth(4.2)
            ctx.addPath(p); ctx.strokePath()
            ctx.setStrokeColor((isHit ? popYellow : brandCol).copy(alpha: 0.88)!)
            ctx.setLineWidth(2.2)
            ctx.addPath(p); ctx.strokePath()
            circle(ctx, CGPoint(x: c.x + spread + wave2, y: c.y + 44), 2.6, comicWhite)
        }

        // 2. Translucent Bioluminescent Jellyfish Bell / Cyber-Dome Halo above the portrait
        let domeRect = CGRect(x: c.x - 28, y: c.y - 26, width: 56, height: 34)
        ctx.setFillColor(rimCol.copy(alpha: isHit ? 0.45 : 0.24)!)
        ctx.fillEllipse(in: domeRect)
        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(2.6)
        ctx.strokeEllipse(in: domeRect)
        ctx.setStrokeColor(rimCol)
        ctx.setLineWidth(1.4)
        ctx.strokeEllipse(in: domeRect.insetBy(dx: 2, dy: 2))

        // 3. Clipped Heroine Portrait Capsule (`r = 19`) with Brass/Neon Porthole Ring
        let r: CGFloat = 19.0
        circle(ctx, CGPoint(x: c.x + 2, y: c.y + 3), r + 3, inkBlack.copy(alpha: 0.75)!)
        circle(ctx, c, r + 3.0, inkBlack)
        circle(ctx, c, r + 1.5, isHit ? popYellow : brassGold)

        let clipRect = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
        ctx.saveGState()
        ctx.addEllipse(in: clipRect)
        ctx.clip()
        drawCGImage(ctx, card.image, in: CGRect(x: c.x - r, y: c.y - r * 1.1, width: r * 2, height: r * 2.5))
        if isHit {
            ctx.setFillColor(popYellow.copy(alpha: 0.35)!)
            ctx.fill(clipRect)
        }
        ctx.restoreGState()

        ring(ctx, c, r, isHit ? comicWhite : rimCol, 2.2)

        // 4. Crisp Heroine Code & Multiplier Tag (`GM·150×`) on a mini brass pill below the pod
        let tagRect = CGRect(x: c.x - 27, y: c.y + 15, width: 54, height: 14)
        fill(ctx, tagRect, radius: 4, color: isHit ? popYellow : inkBlack.copy(alpha: 0.90)!)
        stroke(ctx, tagRect, radius: 4, color: isHit ? inkBlack : rimCol, width: 1.4)
        Draw.centeredText(ctx, "\(card.code)·\(multiplier)", cx: Int(c.x), y: Int(tagRect.minY + 1),
                          font: .monospacedSystemFont(ofSize: 9.0, weight: .bold),
                          color: isHit ? inkBlack : comicWhite)
        ctx.restoreGState()
    }

    /// Draws the Giant DeepSeek Cyber Blue Whale Boss (`鲸鱼娘·DS`, 500x) using `OceanFishingAsset.cyberWhaleBoss`
    private func drawDeepSeekBlueWhaleBoss(_ ctx: CGContext, center c: CGPoint, facingRight: Bool,
                                           time: Double, isHit: Bool) {
        let dsCard = CrewPassAsset.card(at: 3)
        let whaleCyan = isHit ? popYellow : popCyan
        let pitchAngle = CGFloat(sin(time * 2.8)) * 0.045

        ctx.saveGState()
        // Outer bioluminescent sonar aura
        ctx.setFillColor(whaleCyan.copy(alpha: isHit ? 0.28 : 0.12)!)
        ctx.fillEllipse(in: CGRect(x: c.x - 128, y: c.y - 44, width: 256, height: 88))
        if isHit {
            ring(ctx, c, 74, popYellow.copy(alpha: 0.85)!, 2.5)
        }

        // Draw baked cel-shaded `OceanFishingAsset.cyberWhaleBoss` sprite (native orientation: facing left)
        let w: CGFloat = 248
        let h: CGFloat = 80
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: pitchAngle)
        if facingRight {
            ctx.scaleBy(x: -1, y: 1)
        }
        drawCGImage(ctx, OceanFishingAsset.cyberWhaleBoss, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        ctx.restoreGState()

        // DeepSeek Heroine Portrait Medallion Crest mounted on the whale's shoulder
        let dir: CGFloat = facingRight ? 1 : -1
        let crestPt = CGPoint(x: c.x + dir * 22, y: c.y + 4)
        CoinPusherRenderer.drawUnifiedArcadeToken(ctx, center: crestPt, rx: 19, ry: 18, thickness: 3.5,
                                                  cardIndex: 3, rimColor: whaleCyan, highlight: isHit)

        // Boss Name & 500x Multiplier Plaque above the whale
        let badgeRect = CGRect(x: c.x - 62, y: c.y - 54, width: 124, height: 19)
        chamferPlaque(ctx, badgeRect, text: "🐳 \(dsCard.name) · 500×",
                      fillCol: isHit ? popYellow : inkBlack,
                      borderCol: whaleCyan,
                      textCol: isHit ? inkBlack : popYellow, size: 9.5)
        ctx.restoreGState()
    }

    /// Draws the Golden Mecha Manta / Sea Emperor Dragon Boss (`777× 海皇BOSS`) using `OceanFishingAsset.goldenEmperorBoss`
    private func drawGoldenSeaEmperorBoss(_ ctx: CGContext, center c: CGPoint, facingRight: Bool,
                                          time: Double, release: Bool, isHit: Bool) {
        let swayAngle = CGFloat(sin(time * (release ? 8.5 : 3.2))) * 0.055

        ctx.saveGState()
        // Golden electric shockwave rings around the Sea Emperor Boss
        let auraR: CGFloat = release ? 112 : 84
        ctx.setFillColor(popYellow.copy(alpha: release ? 0.26 : 0.12)!)
        ctx.fillEllipse(in: CGRect(x: c.x - auraR, y: c.y - auraR * 0.48, width: auraR * 2, height: auraR * 0.96))
        if release {
            ring(ctx, c, auraR * 0.72, popCyan.copy(alpha: 0.82)!, 2.4)
            ring(ctx, c, auraR * 0.88, popYellow.copy(alpha: 0.92)!, 2.8)
        }

        // Draw baked cel-shaded `OceanFishingAsset.goldenEmperorBoss` sprite (native orientation: facing right)
        let w: CGFloat = 268
        let h: CGFloat = 93
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: swayAngle)
        if !facingRight {
            ctx.scaleBy(x: -1, y: 1)
        }
        drawCGImage(ctx, OceanFishingAsset.goldenEmperorBoss, in: CGRect(x: -w / 2, y: -h / 2, width: w, height: h))
        ctx.restoreGState()

        // Center Heroine Medallion Core mounted on the Sea Emperor Boss's power reactor
        let activeCardIdx = Int(time * 2.0) % 9
        let corePt = CGPoint(x: c.x + (facingRight ? 10 : -10), y: c.y + 4)
        CoinPusherRenderer.drawUnifiedArcadeToken(ctx, center: corePt, rx: 21, ry: 19, thickness: 4.0,
                                                  cardIndex: activeCardIdx, rimColor: popYellow, highlight: true)

        // Crown Boss Plaque (`👑 黄金海皇 · 777×`) positioned cleanly below the Sea Emperor
        let bossBadge = CGRect(x: c.x - 70, y: c.y + 42, width: 140, height: 20)
        chamferPlaque(ctx, bossBadge,
                      text: release ? "👑 暴击捕获 · 777×!" : "👑 黄金海皇 · 777×",
                      fillCol: release ? popYellow : inkBlack,
                      borderCol: release ? inkBlack : popYellow,
                      textCol: release ? inkBlack : popYellow, size: 10.5)
        ctx.restoreGState()
    }

    private func drawNeonTropicalFish(_ ctx: CGContext, center c: CGPoint, facingRight: Bool,
                                      scale: CGFloat, cardIndex: Int, time: Double, isHit: Bool) {
        let dir: CGFloat = facingRight ? 1 : -1
        let col = isHit ? popYellow : [popCyan, popPink, popGreen, popOrange][cardIndex % 4]
        let tailSwing = CGFloat(sin(time * 9.0 + Double(cardIndex))) * 4.0

        let p = CGMutablePath()
        p.move(to: CGPoint(x: c.x + dir * 18 * scale, y: c.y))
        p.addQuadCurve(to: CGPoint(x: c.x - dir * 12 * scale, y: c.y - 4 * scale),
                       control: CGPoint(x: c.x + dir * 4 * scale, y: c.y - 14 * scale))
        p.addLine(to: CGPoint(x: c.x - dir * 22 * scale, y: c.y - 10 * scale + tailSwing))
        p.addLine(to: CGPoint(x: c.x - dir * 17 * scale, y: c.y + tailSwing * 0.5))
        p.addLine(to: CGPoint(x: c.x - dir * 22 * scale, y: c.y + 10 * scale + tailSwing))
        p.addLine(to: CGPoint(x: c.x - dir * 12 * scale, y: c.y + 4 * scale))
        p.addQuadCurve(to: CGPoint(x: c.x + dir * 18 * scale, y: c.y),
                       control: CGPoint(x: c.x + dir * 4 * scale, y: c.y + 14 * scale))
        p.closeSubpath()

        ctx.setFillColor(col)
        ctx.addPath(p); ctx.fillPath()
        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(2.2)
        ctx.addPath(p); ctx.strokePath()
        circle(ctx, CGPoint(x: c.x + dir * 9 * scale, y: c.y - 2 * scale), 2.2, comicWhite)
        circle(ctx, CGPoint(x: c.x + dir * 10 * scale, y: c.y - 2 * scale), 1.1, inkBlack)
    }

    private func drawCyberPufferfish(_ ctx: CGContext, center c: CGPoint, facingRight: Bool,
                                     scale: CGFloat, time: Double, isHit: Bool) {
        let r: CGFloat = (16.0 + CGFloat(sin(time * 4.0)) * 2.0) * scale
        let col = isHit ? popYellow : popPink
        // Spikes around body
        for s in 0..<10 {
            let a = Double(s) * .pi * 2 / 10 + time * 0.8
            let p1 = CGPoint(x: c.x + CGFloat(cos(a)) * (r - 2), y: c.y + CGFloat(sin(a)) * (r - 2))
            let p2 = CGPoint(x: c.x + CGFloat(cos(a)) * (r + 6), y: c.y + CGFloat(sin(a)) * (r + 6))
            line(ctx, p1.x, p1.y, p2.x, p2.y, inkBlack, 3.4)
            line(ctx, p1.x, p1.y, p2.x, p2.y, popCyan, 1.8)
        }
        circle(ctx, c, r, inkBlack)
        circle(ctx, c, r - 2.2, col)
        circle(ctx, CGPoint(x: c.x + (facingRight ? 6 : -6), y: c.y - 3), 3.2, comicWhite)
        circle(ctx, CGPoint(x: c.x + (facingRight ? 7 : -7), y: c.y - 3), 1.6, inkBlack)
    }

    private func drawMechaSeaTurtle(_ ctx: CGContext, center c: CGPoint, facingRight: Bool,
                                    scale: CGFloat, time: Double, isHit: Bool) {
        let dir: CGFloat = facingRight ? 1 : -1
        let finStroke = CGFloat(sin(time * 5.0)) * 6.0
        let shellCol = isHit ? popYellow : popGreen

        // Flippers
        line(ctx, c.x + dir * 8, c.y - 10, c.x - dir * 4, c.y - 22 + finStroke, shellCol, 5.0)
        line(ctx, c.x + dir * 8, c.y + 10, c.x - dir * 4, c.y + 22 - finStroke, shellCol, 5.0)
        // Head
        circle(ctx, CGPoint(x: c.x + dir * 24, y: c.y), 6.5, inkBlack)
        circle(ctx, CGPoint(x: c.x + dir * 24, y: c.y), 4.8, shellCol)
        // Armored Hex Shell
        let shellRect = CGRect(x: c.x - 20 * scale, y: c.y - 14 * scale, width: 40 * scale, height: 28 * scale)
        ctx.setFillColor(inkBlack)
        ctx.fillEllipse(in: shellRect.insetBy(dx: -2.5, dy: -2.5))
        ctx.setFillColor(shellCol)
        ctx.fillEllipse(in: shellRect)
        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(2.0)
        ctx.strokeEllipse(in: shellRect.insetBy(dx: 4, dy: 4))
    }

    // MARK: - Layer 3: In-Flight Plasma Torpedoes, Expanding Hexagonal Laser Nets & 20/20 Super Tide

    private func drawInFlightPlasmaShells(_ ctx: CGContext, time: Double) {
        for sh in shells {
            let u = CGFloat(max(0.0, min(1.0, (time - sh.spawnTime) / sh.flightDuration)))
            let cur = CGPoint(
                x: sh.startPos.x + (sh.targetPos.x - sh.startPos.x) * u,
                y: sh.startPos.y + (sh.targetPos.y - sh.startPos.y) * u
            )
            let prevU = max(0.0, u - 0.24)
            let tail = CGPoint(
                x: sh.startPos.x + (sh.targetPos.x - sh.startPos.x) * prevU,
                y: sh.startPos.y + (sh.targetPos.y - sh.startPos.y) * prevU
            )
            let col = agentColor(sh.agentKind)

            // Plasma wake & torpedo head
            line(ctx, tail.x, tail.y, cur.x, cur.y, inkBlack, 9.0)
            line(ctx, tail.x, tail.y, cur.x, cur.y, col.copy(alpha: 0.92)!, 6.0)
            line(ctx, tail.x, tail.y, cur.x, cur.y, comicWhite, 2.5)
            circle(ctx, cur, 8.5, col.copy(alpha: 0.55)!)
            circle(ctx, cur, 5.0, comicWhite)
        }
    }

    /// Draws the expanding hexagonal laser capture nets (`激光捕鱼网`) upon shell impact!
    private func drawExpandingLaserNets(_ ctx: CGContext, time: Double, release: Bool) {
        for net in nets {
            let age = time - net.spawnTime
            guard age >= 0 && age <= net.duration else { continue }
            let u = CGFloat(age / net.duration)
            // Fast snap expansion in first 0.22s, then glowing hold & fade
            let expand = min(1.0, u / 0.28)
            let fade = u < 0.65 ? 1.0 : max(0.0, 1.0 - (u - 0.65) / 0.35)

            let baseRadius: CGFloat = switch net.toolCategory {
            case .run:    68.0 // Giant overdrive plasma web
            case .search: 58.0 // Multi-target sonar lock net
            case .edit:   52.0 // Precision harpoon net
            case .read, .unknown: 48.0 // Sonar scan net
            }
            let r = baseRadius * (0.35 + 0.65 * expand)
            let col = agentColor(net.agentKind)
            let c = net.center

            ctx.saveGState()
            // 1. Translucent hexagonal energy field
            let outerHex = polygonPath(center: c, radius: r, sides: 6, rotation: Double(u) * 0.6)
            let innerHex = polygonPath(center: c, radius: r * 0.56, sides: 6, rotation: -Double(u) * 0.6)
            ctx.setFillColor(col.copy(alpha: 0.22 * fade)!)
            ctx.addPath(outerHex); ctx.fillPath()

            // 2. Radial laser web spokes & concentric hexagonal rings
            for i in 0..<6 {
                let a = Double(i) * .pi / 3.0 + Double(u) * 0.6
                let pt = CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r)
                line(ctx, c.x, c.y, pt.x, pt.y, col.copy(alpha: 0.85 * fade)!, 2.2)
                circle(ctx, pt, 3.8, popYellow.copy(alpha: fade)!)
                circle(ctx, pt, 2.0, comicWhite.copy(alpha: fade)!)
            }

            ctx.setStrokeColor(inkBlack.copy(alpha: 0.85 * fade)!)
            ctx.setLineWidth(4.2)
            ctx.addPath(outerHex); ctx.strokePath()

            ctx.setStrokeColor(col.copy(alpha: 0.95 * fade)!)
            ctx.setLineWidth(2.6)
            ctx.addPath(outerHex); ctx.strokePath()

            ctx.setStrokeColor(comicWhite.copy(alpha: 0.85 * fade)!)
            ctx.setLineWidth(1.6)
            ctx.addPath(innerHex); ctx.strokePath()

            // 3. Crisp Floating Multiplier & Tool Capture Callout (`+300× [RUN]`) rising above the net!
            let floatY = c.y - r * 0.65 - u * 18.0
            let badgeRect = CGRect(x: c.x - 54, y: floatY - 11, width: 108, height: 22)
            chamferPlaque(ctx, badgeRect,
                          text: "+\(net.multiplierText) [\(net.toolCategory.label)]",
                          fillCol: popYellow.copy(alpha: fade)!,
                          borderCol: inkBlack.copy(alpha: fade)!,
                          textCol: inkBlack.copy(alpha: fade)!, size: 10.5)
            ctx.restoreGState()
        }
    }

    /// Full-Screen `20/20` Super Tide / Boss Capture Eruption (`鱼潮来袭 · 全屏激光暴击`)
    private func drawSuperTideLaserEruption(_ ctx: CGContext, state: AgentStageState, time: Double,
                                            release: Bool, reducedMotion: Bool) {
        let fade: CGFloat = release ? 1.0 : CGFloat(max(0.0, 1.0 - state.phaseTime / AgentStageState.cooldownDuration))
        guard fade > 0.05 else { return }

        let bossPt = creatures.first(where: { if case .goldenSeaEmperor = $0.kind { return true }; return false })
            .map { creaturePosition($0, time: time, release: true) } ?? CGPoint(x: 960, y: 192)

        ctx.saveGState()
        // All 3 bottom AI Plasma Turrets fire continuous thick volumetric laser beams into the center Sea Emperor Boss!
        let beamColors = [popPink, popCyan, popOrange]
        for tIdx in 0..<3 {
            let origin = turretPositions[tIdx]
            let muzzle = CGPoint(
                x: origin.x + sin(turretAngles[tIdx]) * 54,
                y: origin.y - cos(turretAngles[tIdx]) * 54
            )
            let bCol = beamColors[tIdx]
            line(ctx, muzzle.x, muzzle.y, bossPt.x, bossPt.y, bCol.copy(alpha: 0.38 * fade)!, 24.0)
            line(ctx, muzzle.x, muzzle.y, bossPt.x, bossPt.y, popYellow.copy(alpha: 0.85 * fade)!, 10.0)
            line(ctx, muzzle.x, muzzle.y, bossPt.x, bossPt.y, comicWhite.copy(alpha: 0.95 * fade)!, 4.2)

            // Crackling lightning spiral along each laser beam
            if !reducedMotion {
                let segs = 9
                var prev = muzzle
                for s in 1...segs {
                    let u = CGFloat(s) / CGFloat(segs)
                    let jitter = (s == segs) ? 0 : CGFloat(sin(time * 32 + Double(s * 4 + tIdx * 5))) * 12.0
                    let cur = CGPoint(
                        x: muzzle.x + (bossPt.x - muzzle.x) * u + jitter,
                        y: muzzle.y + (bossPt.y - muzzle.y) * u
                    )
                    line(ctx, prev.x, prev.y, cur.x, cur.y, comicWhite.copy(alpha: 0.90 * fade)!, 2.2)
                    prev = cur
                }
            }
        }

        // Giant Golden Electric Octagonal Net enveloping the center Boss
        let superNetR: CGFloat = 104.0 + CGFloat(sin(time * 14.0)) * 8.0
        let octPath = polygonPath(center: bossPt, radius: superNetR, sides: 8, rotation: time * 1.4)
        ctx.setFillColor(popYellow.copy(alpha: 0.18 * fade)!)
        ctx.addPath(octPath); ctx.fillPath()
        ctx.setStrokeColor(inkBlack.copy(alpha: 0.90 * fade)!)
        ctx.setLineWidth(5.0)
        ctx.addPath(octPath); ctx.strokePath()
        ctx.setStrokeColor(popYellow.copy(alpha: 0.95 * fade)!)
        ctx.setLineWidth(2.8)
        ctx.addPath(octPath); ctx.strokePath()

        // Top-Center Super Tide Jackpot Banner
        let combo = state.activeCombo
        let bannerRect = CGRect(x: 650, y: 14, width: 620, height: 34)
        chamferPlaque(ctx, bannerRect,
                      text: "🌊 鱼潮来袭 · 全屏激光暴击 · \(combo.badge) [\(combo.multiplier)] 🌊",
                      fillCol: popYellow, borderCol: inkBlack, textCol: inkBlack, size: 13.0)
        ctx.restoreGState()
    }

    // MARK: - Layer 4: 3 Bottom AI Plasma Turrets & Parabolic 3D Medallion Cascades

    private func drawThreeBottomPlasmaTurrets(_ ctx: CGContext, state: AgentStageState, agents: [AgentEntry],
                                              time: Double, working: Bool, critical: Bool, release: Bool) {
        let specs: [(kind: AgentKind, title: String, weapon: String, col: CGColor, cardIdx: Int)] = [
            (.gemini, "GEMINI · 1000炮", "双管磁轨激光", popPink, 0),
            (.codex,  "CODEX · 5000炮",  "超导重型鱼叉", popCyan, 2),
            (.claude, "CLAUDE · 9900炮", "日冕高能电网", popOrange, 1)
        ]

        for (tIdx, spec) in specs.enumerated() {
            let base = turretPositions[tIdx]
            let angle = turretAngles[tIdx]
            let recoilAge = turretRecoilUntil[tIdx] - time
            let recoilOffset: CGFloat = recoilAge > 0 ? CGFloat(recoilAge / 0.28) * 11.0 : 0.0
            let isFiring = recoilAge > 0 || release

            ctx.saveGState()
            ctx.translateBy(x: base.x, y: base.y)
            ctx.rotate(by: angle)
            ctx.translateBy(x: 0, y: recoilOffset)

            // 1. Turret Barrels (drawn rotated around turret pivot)
            if tIdx == 0 {
                // Gemini Twin-Barrel Magenta Plasma Cannon
                for bx in [-11.0, 11.0] as [CGFloat] {
                    let barrel = CGRect(x: bx - 6.5, y: -56, width: 13, height: 44)
                    fill(ctx, barrel, radius: 4, color: inkBlack)
                    gradient(ctx, barrel.insetBy(dx: 2, dy: 2), colors: [spec.col, brassGold, brassDark])
                    stroke(ctx, barrel, radius: 4, color: inkBlack, width: 2.6)
                    circle(ctx, CGPoint(x: bx, y: -56), 5.0, isFiring ? comicWhite : spec.col)
                }
            } else if tIdx == 1 {
                // Codex / GPT Heavy Cyan Rail-Harpooneer
                let rail = CGRect(x: -12, y: -62, width: 24, height: 50)
                fill(ctx, rail, radius: 5, color: inkBlack)
                gradient(ctx, rail.insetBy(dx: 2.2, dy: 2.2), colors: [spec.col, brassRim, brassDark])
                stroke(ctx, rail, radius: 5, color: inkBlack, width: 2.8)
                // Glowing railgun coils
                for cy in [-48, -36, -24] as [CGFloat] {
                    line(ctx, -14, cy, 14, cy, isFiring ? popYellow : spec.col, 3.0)
                }
                circle(ctx, CGPoint(x: 0, y: -62), 6.5, isFiring ? comicWhite : spec.col)
            } else {
                // Claude Solar-Flare Wide Net Launcher
                let body = CGRect(x: -14, y: -54, width: 28, height: 42)
                fill(ctx, body, radius: 6, color: inkBlack)
                gradient(ctx, body.insetBy(dx: 2.2, dy: 2.2), colors: [spec.col, popYellow, brassDark])
                stroke(ctx, body, radius: 6, color: inkBlack, width: 2.8)
                let nozzle = CGRect(x: -18, y: -60, width: 36, height: 10)
                fill(ctx, nozzle, radius: 3, color: isFiring ? popYellow : spec.col)
                stroke(ctx, nozzle, radius: 3, color: inkBlack, width: 2.4)
            }

            // Muzzle Blast Flash when firing!
            if isFiring {
                let muzzlePt = CGPoint(x: 0, y: -64)
                circle(ctx, muzzlePt, 18, spec.col.copy(alpha: 0.45)!)
                circle(ctx, muzzlePt, 11, popYellow.copy(alpha: 0.85)!)
                circle(ctx, muzzlePt, 6, comicWhite)
            }
            ctx.restoreGState()

            // 2. Riveted Brass Turret Pedestal Dome & Clipped Heroine Emblem at `base`
            circle(ctx, CGPoint(x: base.x, y: base.y + 3), 32, inkBlack.copy(alpha: 0.80)!)
            circle(ctx, base, 30, inkBlack)
            circle(ctx, base, 27.5, isFiring ? popYellow : brassGold)
            circle(ctx, base, 23.5, panelDark)
            ring(ctx, base, 23.5, spec.col, 2.4)

            CoinPusherRenderer.drawUnifiedArcadeToken(ctx, center: base, rx: 18, ry: 17, thickness: 3.0,
                                                      cardIndex: spec.cardIdx, rimColor: spec.col, highlight: isFiring)

            // 3. Chamfered Brass Turret Nameplate on the Bottom Deck (`x = 520, 960, 1400`)
            let plaqueRect = CGRect(x: base.x - 104, y: 452, width: 208, height: 24)
            chamferPlaque(ctx, plaqueRect,
                          text: isFiring ? "🔥 \(spec.title) · 发射!" : "⚓ \(spec.title)",
                          fillCol: isFiring ? popYellow : inkBlack,
                          borderCol: isFiring ? inkBlack : spec.col,
                          textCol: isFiring ? inkBlack : comicWhite, size: 11.0)
        }
    }

    /// Parabolic cascade of 3D `CoinPusherRenderer.drawUnifiedArcadeToken` medallions flying into turret trays!
    private func drawParabolicBountyCoins(_ ctx: CGContext, time: Double, release: Bool) {
        for coin in flyingCoins {
            let age = time - coin.spawnTime
            guard age >= 0 && age <= coin.duration else { continue }
            let u = CGFloat(age / coin.duration)
            let x = coin.startPos.x + (coin.endPos.x - coin.startPos.x) * u
            // Parabolic arc peaking at `apexY`
            let linearY = coin.startPos.y + (coin.endPos.y - coin.startPos.y) * u
            let arcLift = 4.0 * u * (1.0 - u) * (linearY - coin.apexY)
            let y = linearY - arcLift

            let col = release ? popYellow : agentColor(coin.agentKind)
            // Sparkling gold trail
            line(ctx, x, y - 12, x, y, popYellow.copy(alpha: 0.78)!, 2.8)
            circle(ctx, CGPoint(x: x, y: y - 6), 2.5, comicWhite)

            let rx: CGFloat = 15.5
            let ry: CGFloat = rx * CGFloat(0.62 + 0.28 * abs(cos(age * 14.0 + Double(coin.id))))
            CoinPusherRenderer.drawUnifiedArcadeToken(
                ctx,
                center: CGPoint(x: x, y: y),
                rx: rx,
                ry: ry,
                thickness: 3.5,
                cardIndex: coin.cardIndex,
                rimColor: col,
                highlight: true
            )
        }
    }

    // MARK: - Layer 5: Left & Right Submarine Porthole HUDs & Chamfered Brass Plaques

    private func drawSubmarinePortholeHUDs(_ ctx: CGContext, state: AgentStageState, motion: AgentStageMotion,
                                           agents: [AgentEntry], time: Double, working: Bool,
                                           critical: Bool, release: Bool, cooling: Bool) {
        let energyVal = (release || cooling) ? 20 : state.energy
        let combo = state.activeCombo
        let recentPulse = state.pulseAt.values.contains { time - $0 < 0.85 }

        // =========================================================================================
        // LEFT SUBMARINE PORTHOLE HUD (`x: 18..252`):
        //   - Top Plaque: Turret Sonar Energy Charge (`00/20`)
        //   - 20-Segment Bioluminescent Charge Bar
        //   - Porthole Window Center (`~(68, 224)`): Live Turret Sonar Charge Dial & Caught Counter
        //   - Bottom Plaque: Active Tool Firing Ticker (`发射炮弹: [RUN]`)
        // =========================================================================================
        chamferPlaque(ctx, CGRect(x: 16, y: 12, width: 236, height: 32),
                      text: release ? "⚡ 鱼潮暴走 · 20/20 MAX!" : String(format: "⚡ 蓄能鱼雷 · %02d / 20", energyVal),
                      fillCol: release ? popYellow : inkBlack,
                      borderCol: release ? inkBlack : popCyan,
                      textCol: release ? inkBlack : popYellow, size: 12.0)

        let barRect = CGRect(x: 18, y: 48, width: 232, height: 15)
        chamferPlaque(ctx, barRect, text: "", fillCol: inkBlack, borderCol: brassGold, textCol: comicWhite, size: 9)
        for k in 0..<20 {
            let lit = k < energyVal
            let src = k < state.energySources.count ? state.energySources[k] : state.lastPulseKind
            let seg = CGRect(x: barRect.minX + 5 + CGFloat(k) * 11.1, y: barRect.minY + 3.5, width: 9.2, height: 8)
            fill(ctx, seg, radius: 1.6, color: lit ? (release ? popYellow : agentColor(src)) : panelDark)
        }

        // Left Porthole Sonar Readout Badge (`center ~(78, 226)`)
        let leftPortholeCenter = CGPoint(x: 78, y: 226)
        ring(ctx, leftPortholeCenter, 54, (release ? popYellow : popCyan).copy(alpha: 0.70)!, 2.2)
        // Rotating sonar sweep needle inside left porthole
        let sweepA = time * (release ? 5.5 : 2.2)
        let sweepTip = CGPoint(
            x: leftPortholeCenter.x + CGFloat(cos(sweepA)) * 50,
            y: leftPortholeCenter.y + CGFloat(sin(sweepA)) * 50
        )
        line(ctx, leftPortholeCenter.x, leftPortholeCenter.y, sweepTip.x, sweepTip.y,
             release ? popYellow : popGreen, 2.6)
        circle(ctx, sweepTip, 3.5, comicWhite)

        chamferPlaque(ctx, CGRect(x: 16, y: 196, width: 138, height: 26),
                      text: "🎯 捕获 \(caughtFishCount) 尾",
                      fillCol: inkBlack, borderCol: popCyan, textCol: popYellow, size: 11.0)
        chamferPlaque(ctx, CGRect(x: 16, y: 228, width: 138, height: 24),
                      text: "调用 \(state.totalObservedCalls) 次",
                      fillCol: inkBlack, borderCol: brassGold, textCol: comicWhite, size: 10.5)

        let toolTicker = release
            ? "🔥 全炮齐射 · 激光电网!"
            : (recentPulse
                ? "🚀 发射炮弹: [\(state.lastToolCategory.label)]"
                : "📡 声呐锁定: [\(state.lastToolCategory.label)]")
        chamferPlaque(ctx, CGRect(x: 16, y: 336, width: 236, height: 30),
                      text: toolTicker,
                      fillCol: (release || recentPulse) ? popYellow : inkBlack,
                      borderCol: (release || recentPulse) ? inkBlack : popPink,
                      textCol: (release || recentPulse) ? inkBlack : comicWhite, size: 11.5)

        // =========================================================================================
        // RIGHT SUBMARINE PORTHOLE HUD (`x: 1668..1904`):
        //   - Top Plaque: `OCEAN JACKPOT` 5-Digit Rolling Gold Score
        //   - Sub Plaque: Active Boss Multiplier (`state.activeCombo`)
        //   - Porthole Window Center (`~(1842, 226)`): Underwater Radar Sweep & Target Blips
        //   - Bottom Plaque: Active Heroine Squad Pods Status
        // =========================================================================================
        let baseScore = 28_500 + state.totalObservedCalls * 350 + state.eruptions * 15_000
        let eruptBonus = release ? Int(min(1.0, state.phaseTime / 1.5) * 77_700) : 0
        let totalGold = min(999_999, baseScore + eruptBonus)

        chamferPlaque(ctx, CGRect(x: 1668, y: 12, width: 236, height: 32),
                      text: String(format: "🪙 JACKPOT · %06d", totalGold),
                      fillCol: release ? popYellow : inkBlack,
                      borderCol: release ? inkBlack : popYellow,
                      textCol: release ? inkBlack : popYellow, size: 12.0)

        chamferPlaque(ctx, CGRect(x: 1668, y: 48, width: 236, height: 24),
                      text: "★ \(combo.badge) · \(combo.multiplier)",
                      fillCol: inkBlack, borderCol: popCyan, textCol: popCyan, size: 10.0)

        // Right Porthole Underwater Radar Sweep & Blips (`center ~(1842, 226)`)
        let rightPortholeCenter = CGPoint(x: 1842, y: 226)
        ring(ctx, rightPortholeCenter, 54, (release ? popYellow : popCyan).copy(alpha: 0.70)!, 2.2)
        let radarA = -time * (release ? 6.0 : 2.5)
        let radarTip = CGPoint(
            x: rightPortholeCenter.x + CGFloat(cos(radarA)) * 50,
            y: rightPortholeCenter.y + CGFloat(sin(radarA)) * 50
        )
        line(ctx, rightPortholeCenter.x, rightPortholeCenter.y, radarTip.x, radarTip.y, popCyan, 2.4)
        for b in 0..<4 {
            let ba = Double(b) * 1.6 + time * 0.7
            let br: CGFloat = 18 + CGFloat(b * 9)
            let blip = CGPoint(x: rightPortholeCenter.x + CGFloat(cos(ba)) * br,
                               y: rightPortholeCenter.y + CGFloat(sin(ba)) * br)
            circle(ctx, blip, 3.2, b == 0 ? popYellow : popPink)
        }

        let stopCodes = state.stopCardIndices.map { CrewPassAsset.card(at: $0).code }.joined(separator: "·")
        chamferPlaque(ctx, CGRect(x: 1766, y: 196, width: 138, height: 26),
                      text: "👑 BOSS \(combo.multiplier)",
                      fillCol: inkBlack, borderCol: popYellow, textCol: popYellow, size: 11.0)
        chamferPlaque(ctx, CGRect(x: 1766, y: 228, width: 138, height: 24),
                      text: "鱼阵 [\(stopCodes)]",
                      fillCol: inkBlack, borderCol: popCyan, textCol: comicWhite, size: 10.5)

        chamferPlaque(ctx, CGRect(x: 1668, y: 336, width: 236, height: 30),
                      text: release ? "💥 海皇捕获 · 金币狂潮!" : "🐳 鲸鱼娘500× · 海皇777×",
                      fillCol: release ? popYellow : inkBlack,
                      borderCol: release ? inkBlack : popOrange,
                      textCol: release ? inkBlack : popYellow, size: 11.5)
    }

    // MARK: - Chamfered Brass Plaque & CoreGraphics Helpers

    private func polygonPath(center c: CGPoint, radius r: CGFloat, sides: Int, rotation: Double) -> CGPath {
        let p = CGMutablePath()
        for i in 0..<sides {
            let a = rotation + Double(i) * .pi * 2.0 / Double(sides)
            let pt = CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }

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

        let innerRect = rect.insetBy(dx: 3.0, dy: 3.0)
        let innerPath = chamferPath(innerRect, cut: max(2.5, cut - 2.0))
        ctx.saveGState()
        ctx.addPath(innerPath)
        ctx.clip()
        if fillCol == popYellow || fillCol == popPink || fillCol == popCyan || fillCol == popOrange {
            gradient(ctx, innerRect, colors: [fillCol, fillCol.copy(alpha: 0.80)!])
        } else {
            gradient(ctx, innerRect, colors: [gunmetalHi, gunmetalLo])
        }
        line(ctx, innerRect.minX + 4, innerRect.minY + 1.5, innerRect.maxX - 4, innerRect.minY + 1.5,
             inkBlack.copy(alpha: 0.65)!, 1.8)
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
        guard rect.height > 0, let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                                  colors: colors as CFArray, locations: nil) else {
            return
        }
        ctx.saveGState(); ctx.clip(to: rect)
        ctx.drawLinearGradient(g, start: CGPoint(x: rect.minX, y: rect.minY),
                               end: CGPoint(x: rect.minX, y: rect.maxY),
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

    private func line(_ ctx: CGContext, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat,
                      _ color: CGColor, _ width: CGFloat) {
        Draw.line(ctx, from: CGPoint(x: x1, y: y1), to: CGPoint(x: x2, y: y2), color: color, width: width)
    }
}
