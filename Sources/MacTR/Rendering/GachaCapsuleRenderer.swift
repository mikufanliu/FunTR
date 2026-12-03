// GachaCapsuleRenderer.swift — Theme 8: Giant Mechanical Gacha Arcade Machine (赛博巨型扭蛋机)
//
// Dedicated 1920 × 480 60fps Steampunk & Cyberpunk Giant Mechanical Gacha Arcade Machine combining:
//   1. Hand-painted Guilty Gear / Zenless Zone Zero cel-shaded 24K brass-and-neon workshop backdrop (`GachaCapsuleAsset.cabinetBackdrop`)
//   2. Left Panel (`x: 18..438, y: 12..468`) — 9-Heroine SSR Collection Matrix (Real 3×3 `CrewPassAsset.cards` Wall):
//      Displays all 9 `CrewPassAsset.cards` heroines (`0..8`: 双子猫娘 GM, 暖橘娘 CL, 白龙娘 GPT, 鲸鱼娘 DS, 千问娘 QW,
//      月白娘 KM, 阔耳狐娘 GL, 金发娘 GK, 豆包 DB) with real `card.image`, `brandColor` neon frame, `★★★★★` rarity,
//      name plaque (`1·GM 双子猫娘`), pull count badge (`×3`), and pulsing golden SSR holographic border on recent pulls!
//   3. Left-Center Spiral Roller-Coaster Chute & Mid-Air SSR Capsule Pop-Open Reveal (`x: 452..825, y: 20..465`):
//      Curving translucent neon-lit Spiral Glass Roller-Coaster Track leading from the central globe's dispenser chute
//      up into the SSR Reveal Stage (`x: 470..790, y: 40..280`). Real 60fps capsule roll (`u = 0.0 -> 1.0`) & pop-open
//      into top/bottom golden hemisphere shells (`shellSeparation`), bursting a Golden/Rainbow SSR Light Cone and the
//      full high-res `CrewPassAsset.card(at: revealedHeroineIdx).image` with comic callout banner!
//   4. Center Colossal Spherical Glass Gacha Dome (`cx: 1125, cy: 215, radius: 182`):
//      Central rotating 24K Brass Spiral Auger Screw + 24 physical swirling translucent Gacha Orbs (Normal Cyan,
//      Rare Ruby, Rainbow SSR Gold) in circular vortex physics around the auger, each rendering the real mini portrait
//      of one of the 9 `CrewPassAsset.cards` heroines (`CrewPassAsset.card(at: orb.heroineIndex).image`) under a glossy
//      glass dome highlight! Below (`y: 385..468`): Heavy riveted brass `出货口 · CAPSULE EXIT` hatch + `20/20 PITY` meter.
//   5. Right Panel (`x: 1404..1912, y: 8..472`) — Heavy Brass SSR Telemetry & Drop Vault Console (`GachaCapsuleAsset.rightVaultCabinet`):
//      Replaces the rotary wheel with a cel-shaded brass/neon armored vault bay displaying live Claude/Codex/Gemini
//      telemetry cards, recent SSR drop history badges, active tool trigger & vertical plasma pressure column.
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

/**
 * 60fps CoreGraphics arcade machine renderer for the Giant Mechanical Gacha (`《赛博巨型扭蛋机》`) display theme.
 *
 * @author liuyuxiang
 */
final class GachaCapsuleRenderer {

    private enum OrbRarity: Int {
        case normalCyan = 0
        case rareRuby = 1
        case ssrRainbowGold = 2
    }

    private struct SwirlingOrb {
        let id: Int
        var heroineIndex: Int
        var rarity: OrbRarity
        var baseRadius: CGFloat
        var angle: Double
        var angularSpeed: Double
        var radialPhase: Double
        var verticalBobPhase: Double
        var orbRadius: CGFloat
        var depthLayer: Int
    }

    private struct RollingCapsule {
        let id: Int
        let heroineIndex: Int
        let rarity: OrbRarity
        let triggerCategory: AgentToolCategory
        let agentKind: AgentKind
        let spawnTime: Double
        let rollDuration: Double
        let revealHoldDuration: Double
    }

    private struct SteamPuff {
        let id: Int
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var baseRadius: CGFloat
        var spawnTime: Double
        var duration: Double
        var tintColor: CGColor
    }

    private struct JackpotBurstCapsule {
        let index: Int
        let heroineIndex: Int
        let center: CGPoint
        let phaseOffset: Double
    }

    private var swirlingOrbs: [SwirlingOrb] = []
    private var rollingCapsules: [RollingCapsule] = []
    private var steamPuffs: [SteamPuff] = []
    private var pullCounts: [Int] = [3, 2, 3, 2, 2, 2, 1, 2, 2]
    private var recentDrops: [Int] = [0, 1, 2, 6]
    private var lastPulledTime: [Double] = Array(repeating: -20.0, count: 9)
    private var revealedHeroineIdx: Int = 0
    private var revealedRarity: OrbRarity = .ssrRainbowGold
    private var revealedToolCategory: AgentToolCategory = .run
    private var revealedAgentKind: AgentKind = .gemini
    private var revealStartTime: Double = -10.0
    private var lastObservedCalls: Int = -1
    private var lastObservedEnergy: Int = -1
    private var lastAutoDispenseTime: Double = -10.0
    private var lastAnimTime: Double?
    private var nextEntityID: Int = 1
    private var totalPullsCounter: Int = 19
    private var augerPhase: Double = 0.0
    private var crankAngle: Double = 0.0
    private var crankAngularBoost: Double = 0.0
    private var exitHatchOpenAmount: Double = 0.0
    private var wasErupting: Bool = false

    private let bgDeep     = CGColor(red: 0.038, green: 0.026, blue: 0.082, alpha: 1)
    private let bgMid      = CGColor(red: 0.095, green: 0.052, blue: 0.175, alpha: 1)
    private let inkBlack   = CGColor(red: 0.030, green: 0.024, blue: 0.050, alpha: 1)
    private let panelDark  = CGColor(red: 0.068, green: 0.054, blue: 0.122, alpha: 0.94)
    private let comicWhite = CGColor(red: 0.992, green: 0.984, blue: 0.950, alpha: 1)
    private let popYellow  = CGColor(red: 1.000, green: 0.865, blue: 0.140, alpha: 1)
    private let popPink    = CGColor(red: 1.000, green: 0.175, blue: 0.560, alpha: 1)
    private let popCyan    = CGColor(red: 0.070, green: 0.935, blue: 0.990, alpha: 1)
    private let popOrange  = CGColor(red: 1.000, green: 0.475, blue: 0.130, alpha: 1)
    private let popPurple  = CGColor(red: 0.675, green: 0.285, blue: 0.990, alpha: 1)
    private let popGreen   = CGColor(red: 0.180, green: 0.955, blue: 0.530, alpha: 1)
    private let popRuby    = CGColor(red: 1.000, green: 0.210, blue: 0.360, alpha: 1)
    private let brassGold  = CGColor(red: 0.895, green: 0.675, blue: 0.225, alpha: 1)
    private let brassDark  = CGColor(red: 0.435, green: 0.280, blue: 0.078, alpha: 1)
    private let brassRim   = CGColor(red: 0.988, green: 0.865, blue: 0.455, alpha: 1)
    private let copperMid  = CGColor(red: 0.785, green: 0.425, blue: 0.215, alpha: 1)
    private let gunmetalHi = CGColor(red: 0.162, green: 0.138, blue: 0.232, alpha: 0.96)
    private let gunmetalLo = CGColor(red: 0.054, green: 0.044, blue: 0.096, alpha: 0.98)

    init() {
        setupSwirlingOrbs()
    }

    private func setupSwirlingOrbs() {
        var orbs: [SwirlingOrb] = []
        for i in 0..<24 {
            let heroineIdx = i % 9
            let rarity: OrbRarity
            if i % 3 == 0 {
                rarity = .ssrRainbowGold
            } else if i % 3 == 1 {
                rarity = .rareRuby
            } else {
                rarity = .normalCyan
            }
            let ringIndex = i / 8
            let baseR: CGFloat
            if ringIndex == 0 {
                baseR = 52.0 + CGFloat(i % 4) * 8.5
            } else if ringIndex == 1 {
                baseR = 92.0 + CGFloat(i % 4) * 9.5
            } else {
                baseR = 128.0 + CGFloat(i % 4) * 6.5
            }
            let angle = Double(i) * (.pi * 2.0 / 8.0) + Double(ringIndex) * 0.42
            let speed = (ringIndex % 2 == 0 ? 1.0 : -0.82) * (1.28 - Double(ringIndex) * 0.22)
            let orbR: CGFloat = ringIndex == 2 ? 31.5 : (ringIndex == 1 ? 29.0 : 26.5)
            orbs.append(SwirlingOrb(
                id: i + 1,
                heroineIndex: heroineIdx,
                rarity: rarity,
                baseRadius: baseR,
                angle: angle,
                angularSpeed: speed,
                radialPhase: Double(i) * 0.77,
                verticalBobPhase: Double(i) * 1.13,
                orbRadius: orbR,
                depthLayer: ringIndex
            ))
        }
        swirlingOrbs = orbs
    }

    private func agentColor(_ kind: AgentKind) -> CGColor {
        switch kind {
        case .gemini:
            return popPink
        case .codex:
            return popCyan
        case .claude:
            return popOrange
        }
    }

    private func heroineBrandColor(_ index: Int, alpha: CGFloat = 1.0) -> CGColor {
        let c = CrewPassAsset.card(at: index).brandColor
        return CGColor(red: c.r, green: c.g, blue: c.b, alpha: alpha)
    }

    private func rarityColor(_ rarity: OrbRarity) -> CGColor {
        switch rarity {
        case .normalCyan:
            return popCyan
        case .rareRuby:
            return popRuby
        case .ssrRainbowGold:
            return popYellow
        }
    }

    private func triggerDescriptor(for cat: AgentToolCategory, release: Bool) -> String {
        if release {
            return "RUN 10-PULL!"
        }
        switch cat {
        case .read:
            return "READ SPIN"
        case .edit:
            return "EDIT DISPENSE"
        case .run:
            return "RUN 10-PULL!"
        case .search:
            return "SEARCH VORTEX"
        case .unknown:
            return "TOOL CRANK"
        }
    }

    /**
     * Main 60fps entry point for rendering the 1920 × 480 Giant Mechanical Gacha Arcade Machine.
     */
    func draw(_ ctx: CGContext, entries agents: [AgentEntry], scene: AgentStageScene,
              demo: Bool, reducedMotion: Bool) {
        let state = scene.state
        let motion = scene.motion
        let t = state.animationTime
        let release = state.phase == .erupting
        let critical = state.phase == .critical
        let working = agents.contains { $0.isWorking }
        let pressure = release
            ? max(0.0, 1.0 - state.phaseTime / AgentStageState.eruptionDuration)
            : (state.phase == .cooling ? 0.0 : Double(state.energy) / Double(AgentStageState.threshold))

        updateSimulation(state: state, motion: motion, agents: agents, time: t,
                         working: working, demo: demo, release: release,
                         critical: critical, reducedMotion: reducedMotion)

        drawBackdrop(ctx, time: t, release: release)

        let shakeAmp: Double = reducedMotion ? 0.0 : (release ? 2.2 : (critical ? 1.0 : (working ? 0.38 : 0.0)))
        let sx = sin(t * 63.0) * shakeAmp
        let sy = cos(t * 51.0) * shakeAmp * 0.75

        ctx.saveGState()
        ctx.translateBy(x: sx, y: sy)

        // 1. Left Panel (`x: 18..438, y: 12..468`) — 9-Heroine SSR Collection Matrix (Real 3×3 `CrewPassAsset.cards` Wall)
        drawLeftCollectionMatrixWall(ctx, state: state, time: t, release: release, reducedMotion: reducedMotion)

        // 2. Left-Center Spiral Roller-Coaster Chute & Mid-Air SSR Capsule Pop-Open Reveal (`x: 452..825, y: 20..465`)
        //    (Drawn BEFORE the center dome's lower dispenser panel so the feed pipe naturally enters behind the exit hatch!)
        drawSpiralChuteAndMidAirReveal(ctx, state: state, time: t, working: working,
                                       pressure: pressure, release: release, reducedMotion: reducedMotion)

        // 3. Center Colossal Spherical Glass Gacha Dome (`cx: 1125, cy: 215, radius: 182`) & Exit Hatch (`y: 385..468`)
        drawCenterColossalGlassGachaDome(ctx, state: state, time: t, working: working,
                                         pressure: pressure, release: release, reducedMotion: reducedMotion)

        // 4. Right Panel (`x: 1404..1912, y: 8..472`) — Heavy Brass SSR Telemetry & Drop Vault Console
        drawRightVaultConsoleAndTelemetry(ctx, state: state, motion: motion, agents: agents,
                                          time: t, working: working, pressure: pressure,
                                          release: release, reducedMotion: reducedMotion)

        // 5. Full-Screen 10-Pull SSR Rainbow Jackpot Eruption Overlay during `state.phase == .erupting` (`20/20`)
        if release {
            drawTenPullRainbowJackpotOverlay(ctx, state: state, time: t, reducedMotion: reducedMotion)
        }

        ctx.restoreGState()

        if demo {
            comicBadge(ctx, CGRect(x: 1732, y: 446, width: 174, height: 22),
                       text: "DEMO · 赛博扭蛋演出", fillCol: inkBlack, borderCol: popYellow, textCol: popYellow, size: 10.0)
        }
    }

    // MARK: - Physics & Capsule Dispense Simulation

    private func updateSimulation(state: AgentStageState, motion: AgentStageMotion,
                                  agents: [AgentEntry], time: Double,
                                  working: Bool, demo: Bool, release: Bool,
                                  critical: Bool, reducedMotion: Bool) {
        let dt: Double
        if let prev = lastAnimTime {
            dt = max(0.0, min(0.12, time - prev))
        } else {
            dt = 1.0 / 60.0
        }
        lastAnimTime = time

        if lastObservedCalls < 0 {
            lastObservedCalls = state.totalObservedCalls
            lastObservedEnergy = state.energy
            revealStartTime = time - 0.35
            spawnCapsuleDispense(heroineIndex: 0, rarity: .ssrRainbowGold,
                                 category: state.lastToolCategory, kind: state.lastPulseKind, at: time - 0.55)
        }

        let newCalls = state.totalObservedCalls - lastObservedCalls
        let energyAdvanced = state.energy > lastObservedEnergy
        if newCalls > 0 || energyAdvanced {
            let countToSpawn = max(1, min(2, newCalls))
            for step in 0..<countToSpawn {
                let seq = state.totalObservedCalls + step
                let cat = state.lastToolCategory
                let kind = state.lastPulseKind
                let hIdx = AgentStageState.pickCardIndex(toolID: "gacha-\(seq)", category: cat, kind: kind, seq: seq)
                let rarity: OrbRarity = (release || cat == .run || seq % 2 == 0) ? .ssrRainbowGold : .rareRuby
                spawnCapsuleDispense(heroineIndex: hIdx, rarity: rarity, category: cat, kind: kind, at: time)
            }
            lastObservedCalls = state.totalObservedCalls
            lastObservedEnergy = state.energy
            lastAutoDispenseTime = time
        } else if !reducedMotion && (working || demo || critical || release) {
            let interval = release ? 0.65 : (critical ? 0.90 : 1.18)
            if time - lastAutoDispenseTime >= interval {
                let nextIdx = (revealedHeroineIdx + 1) % 9
                let activeAgent = agents.first(where: { $0.isWorking }) ?? agents.first
                let kind = activeAgent?.kind ?? state.lastPulseKind
                let cat: AgentToolCategory
                if let sig = activeAgent?.toolSignal {
                    cat = AgentToolCategory(name: sig.name)
                } else {
                    let allCats: [AgentToolCategory] = [.read, .edit, .run, .search]
                    cat = allCats[(totalPullsCounter + nextIdx) % allCats.count]
                }
                let rarity: OrbRarity = (release || nextIdx % 2 == 0) ? .ssrRainbowGold : .rareRuby
                spawnCapsuleDispense(heroineIndex: nextIdx, rarity: rarity, category: cat, kind: kind, at: time)
                lastAutoDispenseTime = time
            }
        }

        if release && !wasErupting {
            // 20/20 10-PULL SSR RAINBOW JACKPOT: increment all 9 heroine pull counts & pulse all borders!
            for i in 0..<9 {
                pullCounts[i] += 1
                lastPulledTime[i] = time
            }
            totalPullsCounter += 10
            crankAngularBoost = 12.0
            spawnWheelSteamBurst(at: time, count: 10, intense: true)
        }
        wasErupting = release

        if !reducedMotion {
            let speedMult: Double = release ? 4.4 : (critical ? 2.6 : (working || demo ? 1.85 : 0.65))
            augerPhase += dt * speedMult * 3.8
            crankAngularBoost = max(0.0, crankAngularBoost - dt * 5.2)
            crankAngle = motion.wheelAngle * 2.8 + time * (working || demo || release ? 2.2 : 0.45) + crankAngularBoost * 0.35

            for i in swirlingOrbs.indices {
                let layerSpeed = swirlingOrbs[i].angularSpeed * speedMult
                swirlingOrbs[i].angle += dt * layerSpeed
            }

            // Update exit hatch opening when a capsule was recently spawned
            let youngestCapsuleAge = rollingCapsules.map { time - $0.spawnTime }.min() ?? 99.0
            let targetHatch = (youngestCapsuleAge < 0.38 || release) ? 1.0 : 0.0
            exitHatchOpenAmount += (targetHatch - exitHatchOpenAmount) * min(1.0, dt * 14.0)

            // Update rolling capsules & transition into the mid-air pop-open reveal stage
            rollingCapsules.removeAll { time - $0.spawnTime > ($0.rollDuration + $0.revealHoldDuration) }
            for cap in rollingCapsules {
                let age = time - cap.spawnTime
                if age >= cap.rollDuration && revealStartTime < cap.spawnTime + cap.rollDuration - 0.02 {
                    revealedHeroineIdx = cap.heroineIndex
                    revealedRarity = cap.rarity
                    revealedToolCategory = cap.triggerCategory
                    revealedAgentKind = cap.agentKind
                    revealStartTime = cap.spawnTime + cap.rollDuration
                    pullCounts[cap.heroineIndex] += 1
                    lastPulledTime[cap.heroineIndex] = time
                    totalPullsCounter += 1
                    recentDrops.insert(cap.heroineIndex, at: 0)
                    if recentDrops.count > 4 {
                        recentDrops.removeLast(recentDrops.count - 4)
                    }
                }
            }

            // Update steam puffs around the rotary hand-wheel
            for i in steamPuffs.indices {
                steamPuffs[i].x += steamPuffs[i].vx * CGFloat(dt)
                steamPuffs[i].y += steamPuffs[i].vy * CGFloat(dt)
            }
            steamPuffs.removeAll { time - $0.spawnTime >= $0.duration }
        }
    }

    private func spawnCapsuleDispense(heroineIndex: Int, rarity: OrbRarity,
                                      category: AgentToolCategory, kind: AgentKind, at time: Double) {
        let safeIdx = ((heroineIndex % 9) + 9) % 9
        let cap = RollingCapsule(
            id: nextEntityID,
            heroineIndex: safeIdx,
            rarity: rarity,
            triggerCategory: category,
            agentKind: kind,
            spawnTime: time,
            rollDuration: 0.62,
            revealHoldDuration: 2.20
        )
        nextEntityID += 1
        rollingCapsules.append(cap)
        if rollingCapsules.count > 4 {
            rollingCapsules.removeFirst(rollingCapsules.count - 4)
        }
        crankAngularBoost = min(10.0, crankAngularBoost + 4.2)
        spawnWheelSteamBurst(at: time, count: 5, intense: rarity == .ssrRainbowGold)
    }

    private func spawnWheelSteamBurst(at time: Double, count: Int, intense: Bool) {
        let wheelCenter = CGPoint(x: 1655, y: 255)
        for i in 0..<count {
            let a = Double(i) * (.pi * 2.0 / Double(max(1, count))) + time * 1.9
            let r: CGFloat = 136.0
            let sx = wheelCenter.x + CGFloat(cos(a)) * r
            let sy = wheelCenter.y + CGFloat(sin(a)) * r
            let vx = CGFloat(cos(a)) * (intense ? 54.0 : 34.0)
            let vy = CGFloat(sin(a)) * (intense ? 42.0 : 26.0) - 18.0
            let col = (i % 2 == 0) ? popCyan : (intense ? popYellow : comicWhite)
            steamPuffs.append(SteamPuff(
                id: nextEntityID,
                x: sx,
                y: sy,
                vx: vx,
                vy: vy,
                baseRadius: intense ? 11.0 : 8.0,
                spawnTime: time,
                duration: 0.68,
                tintColor: col
            ))
            nextEntityID += 1
        }
        if steamPuffs.count > 28 {
            steamPuffs.removeFirst(steamPuffs.count - 28)
        }
    }

    // MARK: - 1. Cel-Shaded Steampunk/Cyberpunk Gacha Cabinet Backdrop

    private func drawBackdrop(_ ctx: CGContext, time: Double, release: Bool) {
        drawCGImage(ctx, GachaCapsuleAsset.cabinetBackdrop, in: CGRect(x: 0, y: 0, width: 1920, height: 480))

        // Darken vignette slightly so foreground 60fps mechanical components & 9 heroine portraits pop crisply
        fill(ctx, CGRect(x: 0, y: 0, width: 1920, height: 480), radius: 0,
             color: CGColor(red: 0.025, green: 0.018, blue: 0.055, alpha: 0.42))

        // Subtle radial comic speed-lines behind the reveal stage and central dome
        let stageCenters = [CGPoint(x: 632, y: 170), CGPoint(x: 1125, y: 215)]
        for (cIdx, center) in stageCenters.enumerated() {
            let rayCount = 28
            for i in 0..<rayCount {
                let a = Double(i) * (.pi * 2.0 / Double(rayCount)) + time * (cIdx == 0 ? 0.25 : -0.18)
                let r1: CGFloat = cIdx == 0 ? 48.0 : 165.0
                let r2: CGFloat = cIdx == 0 ? 220.0 : 255.0
                let p1 = CGPoint(x: center.x + CGFloat(cos(a)) * r1, y: center.y + CGFloat(sin(a)) * r1)
                let p2 = CGPoint(x: center.x + CGFloat(cos(a + 0.022)) * r2, y: center.y + CGFloat(sin(a + 0.022)) * r2)
                let p3 = CGPoint(x: center.x + CGFloat(cos(a - 0.022)) * r2, y: center.y + CGFloat(sin(a - 0.022)) * r2)
                let wedge = CGMutablePath()
                wedge.addLines(between: [p1, p2, p3])
                wedge.closeSubpath()
                let rayCol = (i % 2 == 0) ? popCyan : (release ? popYellow : popPink)
                ctx.setFillColor(rayCol.copy(alpha: release ? 0.11 : 0.05)!)
                ctx.addPath(wedge)
                ctx.fillPath()
            }
        }

        // Outer heavy comic ink & brass cabinet border
        stroke(ctx, CGRect(x: 4, y: 4, width: 1912, height: 472), radius: 10, color: inkBlack, width: 5.5)
        stroke(ctx, CGRect(x: 7, y: 7, width: 1906, height: 466), radius: 8, color: brassGold.copy(alpha: 0.72)!, width: 2.0)
    }

    // MARK: - 2. Left Panel (`x: 18..438, y: 12..468`) — 9-Heroine SSR Collection Matrix (Real 3×3 `CrewPassAsset.cards` Wall)

    private func drawLeftCollectionMatrixWall(_ ctx: CGContext, state: AgentStageState,
                                              time: Double, release: Bool, reducedMotion: Bool) {
        let panelRect = CGRect(x: 18, y: 12, width: 420, height: 456)
        drawOrnateBrassPanelFrame(ctx, rect: panelRect, accentCol: release ? popYellow : popCyan)

        // Header Marquee Plaque
        let collectedUnique = pullCounts.filter { $0 > 0 }.count
        comicBadge(ctx, CGRect(x: panelRect.minX + 12, y: panelRect.minY + 10, width: panelRect.width - 24, height: 32),
                   text: "★ 9-HEROINE SSR COLLECTION · 全员图鉴 \(collectedUnique)/9 ★",
                   fillCol: release ? popYellow : inkBlack,
                   borderCol: release ? inkBlack : brassRim,
                   textCol: release ? inkBlack : popYellow,
                   size: 12.5)

        // 3×3 Illuminated Card Showcase Wall (`0..8`: 双子猫娘, 暖橘娘, 白龙娘, 鲸鱼娘, 千问娘, 月白娘, 阔耳狐娘, 金发娘, 豆包)
        let gridOriginX: CGFloat = panelRect.minX + 13
        let gridOriginY: CGFloat = panelRect.minY + 48
        let colGap: CGFloat = 8
        let rowGap: CGFloat = 7
        let cellW: CGFloat = (panelRect.width - 26 - colGap * 2) / 3.0
        let cellH: CGFloat = (panelRect.height - 88 - rowGap * 2) / 3.0

        for idx in 0..<9 {
            let row = idx / 3
            let col = idx % 3
            let cellRect = CGRect(
                x: gridOriginX + CGFloat(col) * (cellW + colGap),
                y: gridOriginY + CGFloat(row) * (cellH + rowGap),
                width: cellW,
                height: cellH
            )
            drawHeroineCollectionSlot(ctx, index: idx, rect: cellRect, time: time,
                                      release: release, reducedMotion: reducedMotion)
        }

        // Bottom Showcase Summary Bar
        let latestCard = CrewPassAsset.card(at: revealedHeroineIdx)
        let footerText = release
            ? "🎊 UR MAX OVERDRIVE · 九娘全员SSR满星出货!!"
            : "UP池锁定: \(revealedHeroineIdx + 1)·\(latestCard.code) \(latestCard.name)  ·  累计抽数: ×\(totalPullsCounter)"
        comicBadge(ctx, CGRect(x: panelRect.minX + 12, y: panelRect.maxY - 34, width: panelRect.width - 24, height: 25),
                   text: footerText,
                   fillCol: inkBlack,
                   borderCol: heroineBrandColor(revealedHeroineIdx),
                   textCol: comicWhite,
                   size: 11.0)
    }

    private func drawHeroineCollectionSlot(_ ctx: CGContext, index: Int, rect: CGRect,
                                           time: Double, release: Bool, reducedMotion: Bool) {
        let card = CrewPassAsset.card(at: index)
        let brandCol = heroineBrandColor(index)
        let pullAge = time - lastPulledTime[index]
        let isRecentlyPulled = (index == revealedHeroineIdx && (time - revealStartTime) < 2.6) || pullAge < 2.2 || release
        let pulse = reducedMotion ? 1.0 : (0.55 + 0.45 * sin(time * 9.5 + Double(index) * 0.9))

        // Slot dark recessed backing
        fill(ctx, rect.offsetBy(dx: 2.5, dy: 2.5), radius: 8, color: inkBlack)
        fill(ctx, rect, radius: 8, color: gunmetalLo)

        // Portrait viewport (`CrewPassAsset.card(at: index).image`)
        let artRect = CGRect(x: rect.minX + 4, y: rect.minY + 4, width: rect.width - 8, height: rect.height - 29)
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: artRect, cornerWidth: 6, cornerHeight: 6, transform: nil))
        ctx.clip()

        // Brand ambient backlight
        gradient(ctx, artRect, colors: [
            brandCol.copy(alpha: isRecentlyPulled ? 0.55 : 0.28)!,
            inkBlack
        ])

        // Draw actual `CrewPassAsset.card(at: index).image` (aspect-fill focused on upper character portrait)
        let img = card.image
        let imgAspect = CGFloat(img.width) / CGFloat(max(1, img.height))
        let drawW = artRect.width * 1.04
        let drawH = drawW / imgAspect
        let drawRect = CGRect(
            x: artRect.midX - drawW * 0.5,
            y: artRect.minY - drawH * 0.04,
            width: drawW,
            height: drawH
        )
        drawCGImage(ctx, img, in: drawRect)

        // Holographic diagonal sheen on recently pulled heroines
        if isRecentlyPulled && !reducedMotion {
            let sweepPhase = CGFloat((time * 1.35 + Double(index) * 0.21).truncatingRemainder(dividingBy: 1.0))
            let sx = artRect.minX - 40 + sweepPhase * (artRect.width + 80)
            let sheen = CGMutablePath()
            sheen.move(to: CGPoint(x: sx - 16, y: artRect.minY))
            sheen.addLine(to: CGPoint(x: sx + 12, y: artRect.minY))
            sheen.addLine(to: CGPoint(x: sx - 8, y: artRect.maxY))
            sheen.addLine(to: CGPoint(x: sx - 36, y: artRect.maxY))
            sheen.closeSubpath()
            ctx.setFillColor(popYellow.copy(alpha: 0.34)!)
            ctx.addPath(sheen)
            ctx.fillPath()
        }

        // Top-left Star Rarity Ribbon (`★★★★★`)
        let starBg = CGRect(x: artRect.minX + 3, y: artRect.minY + 3, width: 54, height: 14)
        fill(ctx, starBg, radius: 4, color: inkBlack.copy(alpha: 0.84)!)
        stroke(ctx, starBg, radius: 4, color: popYellow.copy(alpha: 0.9)!, width: 1.0)
        Draw.text(ctx, "★★★★★", x: Int(starBg.minX + 4), y: Int(starBg.minY + 1),
                  font: .monospacedSystemFont(ofSize: 8.5, weight: .bold), color: popYellow)

        // Top-right Pull Count Badge (`×3`)
        let countStr = "×\(pullCounts[index])"
        let badgeW: CGFloat = 32
        let countRect = CGRect(x: artRect.maxX - badgeW - 3, y: artRect.minY + 3, width: badgeW, height: 15)
        fill(ctx, countRect, radius: 4, color: isRecentlyPulled ? popYellow : inkBlack.copy(alpha: 0.88)!)
        stroke(ctx, countRect, radius: 4, color: isRecentlyPulled ? inkBlack : brandCol, width: 1.2)
        Draw.centeredText(ctx, countStr, cx: Int(countRect.midX), y: Int(countRect.minY + 1),
                          font: .monospacedSystemFont(ofSize: 9.5, weight: .heavy),
                          color: isRecentlyPulled ? inkBlack : comicWhite)

        ctx.restoreGState()

        // Bottom Name Plaque (`1·GM 双子猫娘`)
        let plaqueRect = CGRect(x: rect.minX + 4, y: rect.maxY - 23, width: rect.width - 8, height: 19)
        fill(ctx, plaqueRect, radius: 4, color: isRecentlyPulled ? brandCol.copy(alpha: 0.92)! : inkBlack.copy(alpha: 0.92)!)
        stroke(ctx, plaqueRect, radius: 4, color: isRecentlyPulled ? popYellow : brandCol.copy(alpha: 0.80)!, width: 1.2)

        let titleStr = "\(index + 1)·\(card.code) \(card.name)"
        Draw.centeredText(ctx, titleStr, cx: Int(plaqueRect.midX), y: Int(plaqueRect.minY + 3),
                          font: .systemFont(ofSize: 10.5, weight: .bold),
                          color: isRecentlyPulled ? comicWhite : popYellow)

        // Outer Neon / Golden SSR Holographic Frame
        if isRecentlyPulled {
            let holoCol = (Int(time * 10) + index) % 2 == 0 ? popYellow : popCyan
            stroke(ctx, rect.insetBy(dx: -1.5, dy: -1.5), radius: 9,
                   color: holoCol.copy(alpha: CGFloat(0.65 + 0.35 * pulse))!, width: 3.0)
            stroke(ctx, rect, radius: 8, color: popYellow, width: 2.2)
        } else {
            stroke(ctx, rect, radius: 8, color: inkBlack, width: 2.6)
            stroke(ctx, rect.insetBy(dx: 1.2, dy: 1.2), radius: 7, color: brandCol.copy(alpha: 0.88)!, width: 1.6)
        }
    }

    // MARK: - 3. Left-Center Spiral Roller-Coaster Chute & Mid-Air SSR Capsule Pop-Open Reveal (`x: 452..825, y: 20..465`)

    private func spiralChutePoint(at u: Double) -> CGPoint {
        let clamped = max(0.0, min(1.0, u))
        // Starts at central globe's lower-left dispenser chute `(962, 392)`, swoops down to `(748, 438)`,
        // loops around the glowing roller-coaster spiral `(482..785, 295..435)`, and launches up into `(632, 232)`!
        if clamped < 0.35 {
            let t = clamped / 0.35
            let p0 = CGPoint(x: 962, y: 392)
            let p1 = CGPoint(x: 865, y: 448)
            let p2 = CGPoint(x: 685, y: 446)
            let p3 = CGPoint(x: 545, y: 405)
            return cubicBezierPoint(t: CGFloat(t), p0: p0, p1: p1, p2: p2, p3: p3)
        } else if clamped < 0.72 {
            let t = (clamped - 0.35) / 0.37
            let p0 = CGPoint(x: 545, y: 405)
            let p1 = CGPoint(x: 452, y: 365)
            let p2 = CGPoint(x: 488, y: 298)
            let p3 = CGPoint(x: 655, y: 325)
            return cubicBezierPoint(t: CGFloat(t), p0: p0, p1: p1, p2: p2, p3: p3)
        } else {
            let t = (clamped - 0.72) / 0.28
            let p0 = CGPoint(x: 655, y: 325)
            let p1 = CGPoint(x: 785, y: 345)
            let p2 = CGPoint(x: 735, y: 268)
            let p3 = CGPoint(x: 632, y: 226)
            return cubicBezierPoint(t: CGFloat(t), p0: p0, p1: p1, p2: p2, p3: p3)
        }
    }

    private func cubicBezierPoint(t: CGFloat, p0: CGPoint, p1: CGPoint, p2: CGPoint, p3: CGPoint) -> CGPoint {
        let mt = 1.0 - t
        let mt2 = mt * mt
        let t2 = t * t
        let x = mt2 * mt * p0.x + 3.0 * mt2 * t * p1.x + 3.0 * mt * t2 * p2.x + t2 * t * p3.x
        let y = mt2 * mt * p0.y + 3.0 * mt2 * t * p1.y + 3.0 * mt * t2 * p2.y + t2 * t * p3.y
        return CGPoint(x: x, y: y)
    }

    private func drawSpiralChuteAndMidAirReveal(_ ctx: CGContext, state: AgentStageState,
                                                time: Double, working: Bool,
                                                pressure: Double, release: Bool, reducedMotion: Bool) {
        let stageRect = CGRect(x: 452, y: 14, width: 374, height: 454)
        drawOrnateBrassPanelFrame(ctx, rect: stageRect, accentCol: release ? popYellow : popPink)

        // Top Stage Header Plaque
        comicBadge(ctx, CGRect(x: stageRect.minX + 12, y: stageRect.minY + 10, width: stageRect.width - 24, height: 28),
                   text: "⚡ SPIRAL CHUTE & SSR POP-OPEN STAGE · 螺旋出货台 ⚡",
                   fillCol: inkBlack,
                   borderCol: popPink,
                   textCol: popYellow,
                   size: 11.0)

        // 1. Draw the Cel-Shaded 3D Spiral Glass Roller-Coaster Track (`u = 0.0 -> 1.0`)
        drawSpiralRollerCoasterTrack(ctx, time: time, working: working, release: release, reducedMotion: reducedMotion)

        // 2. Draw Rolling Capsules along the Spiral Track (`u = 0.0 -> 1.0`)
        for cap in rollingCapsules {
            let age = time - cap.spawnTime
            if age >= 0.0 && age < cap.rollDuration {
                let u = age / cap.rollDuration
                let easedU = 1.0 - pow(1.0 - u, 1.65)
                let pt = spiralChutePoint(at: easedU)
                let spinAngle = easedU * .pi * 6.0
                drawGachaOrbWithHeroine(ctx, center: pt, radius: 26.5, heroineIndex: cap.heroineIndex,
                                        rarity: cap.rarity, spinAngle: spinAngle, time: time, highlightAlpha: 0.98)
            }
        }

        // 3. Draw the Mid-Air SSR Capsule Pop-Open Reveal (`x: 470..790, y: 40..280`)
        drawMidAirPopOpenReveal(ctx, state: state, time: time, release: release, reducedMotion: reducedMotion)
    }

    private func drawSpiralRollerCoasterTrack(_ ctx: CGContext, time: Double,
                                              working: Bool, release: Bool, reducedMotion: Bool) {
        // Entry bridge tube connecting central globe exit hatch `(962, 392)` into the S-curve glass chute
        let entrySteps = 20
        let entryPath = CGMutablePath()
        for i in 0...entrySteps {
            let u = Double(i) / Double(entrySteps) * 0.28
            let pt = spiralChutePoint(at: u)
            if i == 0 {
                entryPath.move(to: pt)
            } else {
                entryPath.addLine(to: pt)
            }
        }
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(30.0)
        ctx.addPath(entryPath)
        ctx.strokePath()
        ctx.setStrokeColor(brassDark)
        ctx.setLineWidth(24.0)
        ctx.addPath(entryPath)
        ctx.strokePath()
        ctx.setStrokeColor(CGColor(red: 0.06, green: 0.16, blue: 0.28, alpha: 0.88))
        ctx.setLineWidth(18.0)
        ctx.addPath(entryPath)
        ctx.strokePath()
        ctx.setStrokeColor((release ? popYellow : popCyan).copy(alpha: 0.85)!)
        ctx.setLineWidth(3.0)
        ctx.addPath(entryPath)
        ctx.strokePath()
        ctx.restoreGState()

        // High-detail cel-shaded 3D S-curve spiral glass roller-coaster chute asset (`GachaCapsuleAsset.spiralGlassChuteTrack`)
        let chuteRect = CGRect(x: 460, y: 204, width: 356, height: 250)
        drawCGImage(ctx, GachaCapsuleAsset.spiralGlassChuteTrack, in: chuteRect)

        // Traveling neon energy pulse beads along the spiral chute
        let steps = 56
        for i in stride(from: 2, to: steps, by: 4) {
            let u = Double(i) / Double(steps)
            let p = spiralChutePoint(at: u)
            let pulseWave = sin(u * 14.0 - time * (working || release ? 11.0 : 4.0))
            if pulseWave > 0.42 {
                let dotCol = (i % 8 == 0) ? popPink : (release ? popYellow : popCyan)
                circle(ctx, p, 4.2, dotCol.copy(alpha: CGFloat(pulseWave * 0.9))!)
            }
        }
    }

    private func drawMidAirPopOpenReveal(_ ctx: CGContext, state: AgentStageState,
                                         time: Double, release: Bool, reducedMotion: Bool) {
        let card = CrewPassAsset.card(at: revealedHeroineIdx)
        let brandCol = heroineBrandColor(revealedHeroineIdx)
        let revealAge = max(0.0, time - revealStartTime)
        let popProgress = reducedMotion ? 1.0 : min(1.0, revealAge / 0.38)
        // Smooth spring overshoot for shell separation & card emergence
        let spring = 1.0 - exp(-6.5 * popProgress) * cos(11.0 * popProgress)
        let shellSeparation = CGFloat(max(0.0, min(1.22, spring))) * 64.0
        let stageCenter = CGPoint(x: 638, y: 150)

        // 1. Golden / Rainbow SSR Volumetric Light Cone bursting from the open capsule!
        ctx.saveGState()
        let coneSpread: CGFloat = 148.0 * CGFloat(min(1.12, popProgress * 1.28))
        let coneTopY: CGFloat = 44.0
        let coneOrigin = CGPoint(x: stageCenter.x, y: stageCenter.y + 52)
        let conePath = CGMutablePath()
        conePath.move(to: coneOrigin)
        conePath.addLine(to: CGPoint(x: stageCenter.x - coneSpread, y: coneTopY))
        conePath.addLine(to: CGPoint(x: stageCenter.x + coneSpread, y: coneTopY))
        conePath.closeSubpath()
        ctx.addPath(conePath)
        ctx.clip()
        let coneTopCol = release ? popPink.copy(alpha: 0.54)! : brandCol.copy(alpha: 0.50)!
        let coneMidCol = popYellow.copy(alpha: 0.68)!
        gradient(ctx, CGRect(x: stageCenter.x - coneSpread, y: coneTopY, width: coneSpread * 2, height: coneOrigin.y - coneTopY),
                 colors: [coneTopCol, coneMidCol, comicWhite.copy(alpha: 0.90)!])
        ctx.restoreGState()

        // Rotating SSR Starburst Rays behind the popped-open heroine card
        let rayCount = 18
        for i in 0..<rayCount {
            let a = Double(i) * (.pi * 2.0 / Double(rayCount)) + time * 1.4
            let rIn: CGFloat = 22.0
            let rOut: CGFloat = (i % 2 == 0 ? 118.0 : 86.0) * CGFloat(min(1.0, popProgress * 1.3))
            let p1 = CGPoint(x: stageCenter.x + CGFloat(cos(a)) * rIn, y: stageCenter.y + CGFloat(sin(a)) * rIn)
            let p2 = CGPoint(x: stageCenter.x + CGFloat(cos(a + 0.048)) * rOut, y: stageCenter.y + CGFloat(sin(a + 0.048)) * rOut)
            let p3 = CGPoint(x: stageCenter.x + CGFloat(cos(a - 0.048)) * rOut, y: stageCenter.y + CGFloat(sin(a - 0.048)) * rOut)
            let ray = CGMutablePath()
            ray.addLines(between: [p1, p2, p3])
            ray.closeSubpath()
            let col = (i % 3 == 0) ? popYellow : ((i % 3 == 1) ? brandCol : popCyan)
            ctx.setFillColor(col.copy(alpha: 0.42)!)
            ctx.addPath(ray)
            ctx.fillPath()
        }

        // 2. Popped-Open Bottom Golden Brass Capsule Hemisphere Shell (`openCapsuleShellBottom`) cradling the light burst
        let bottomShellPos = CGPoint(x: stageCenter.x, y: stageCenter.y + 44 + shellSeparation * 0.24)
        drawPoppedHemisphereShell(ctx, center: bottomShellPos, radius: 52.0,
                                  tiltAngle: sin(time * 3.2) * 0.04,
                                  isTopHalf: false, color: brassGold, brandCol: brandCol)

        // 3. Full High-Res `CrewPassAsset.card(at: revealedHeroineIdx).image` bursting out of the open capsule!
        let cardScale = CGFloat(min(1.06, max(0.25, spring)))
        let cardW: CGFloat = 128.0 * cardScale
        let cardH: CGFloat = 158.0 * cardScale
        let tilt = reducedMotion ? -0.05 : (-0.06 + sin(time * 4.2) * 0.045)

        ctx.saveGState()
        ctx.translateBy(x: stageCenter.x, y: stageCenter.y - 6)
        ctx.rotate(by: tilt)

        let cardRect = CGRect(x: -cardW * 0.5, y: -cardH * 0.5, width: cardW, height: cardH)
        // Outer golden holographic glow + comic ink drop shadow
        fill(ctx, cardRect.offsetBy(dx: 5, dy: 6), radius: 11, color: inkBlack)
        fill(ctx, cardRect.insetBy(dx: -4, dy: -4), radius: 13, color: popYellow)
        fill(ctx, cardRect, radius: 10, color: gunmetalLo)

        // Clip and draw real `CrewPassAsset.card(at: revealedHeroineIdx).image`
        let innerArt = cardRect.insetBy(dx: 4.5, dy: 4.5)
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: innerArt, cornerWidth: 8, cornerHeight: 8, transform: nil))
        ctx.clip()
        drawCGImage(ctx, card.image, in: innerArt)

        // Bottom gradient & character code tag on the revealed card
        let tagRibbon = CGRect(x: innerArt.minX, y: innerArt.maxY - 24, width: innerArt.width, height: 24)
        fill(ctx, tagRibbon, radius: 0, color: inkBlack.copy(alpha: 0.82)!)
        Draw.centeredText(ctx, "SSR · \(card.code) \(card.name)", cx: 0, y: Int(innerArt.maxY - 19),
                          font: .systemFont(ofSize: 11.0, weight: .heavy), color: popYellow)
        ctx.restoreGState()

        stroke(ctx, cardRect, radius: 10, color: inkBlack, width: 3.2)
        stroke(ctx, cardRect.insetBy(dx: 2, dy: 2), radius: 8.5, color: brandCol, width: 2.0)
        ctx.restoreGState()

        // 4. Popped-Open Top Golden Brass Capsule Hemisphere Shell (`openCapsuleShellTop`) tilted off to top-left!
        let topShellPos = CGPoint(x: stageCenter.x - 54 - shellSeparation * 0.65,
                                  y: stageCenter.y - 26 - shellSeparation * 0.42)
        drawPoppedHemisphereShell(ctx, center: topShellPos, radius: 48.0,
                                  tiltAngle: -0.42 - Double(shellSeparation) * 0.005,
                                  isTopHalf: true, color: popYellow, brandCol: brandCol)

        // 5. Orbiting SSR Sparkle Diamonds around the Revealed Heroine
        if !reducedMotion {
            for s in 0..<8 {
                let sa = Double(s) * (.pi / 4.0) + time * 3.1
                let sr: CGFloat = 78.0 + CGFloat(s % 2) * 22.0
                let sp = CGPoint(x: stageCenter.x + CGFloat(cos(sa)) * sr,
                                 y: stageCenter.y - 6 + CGFloat(sin(sa)) * (sr * 0.68))
                drawSparkleStar(ctx, center: sp, size: s % 2 == 0 ? 8.5 : 6.0,
                                color: s % 2 == 0 ? popYellow : popCyan)
            }
        }

        // 6. Dynamic Comic Callout Banner: `✨ SSR GET!! · 1·GM 双子猫娘 [★★★★★]` (or `UR MAX OVERDRIVE!`)
        let bannerText: String
        if release {
            bannerText = "🎊 UR MAX OVERDRIVE! · \(revealedHeroineIdx + 1)·\(card.code) \(card.name) [★★★★★]"
        } else {
            bannerText = "✨ SSR GET!! · \(revealedHeroineIdx + 1)·\(card.code) \(card.name) [★★★★★]"
        }
        comicBadge(ctx, CGRect(x: 464, y: 248, width: 350, height: 30),
                   text: bannerText,
                   fillCol: release ? popYellow : inkBlack,
                   borderCol: release ? inkBlack : popYellow,
                   textCol: release ? inkBlack : popYellow,
                   size: 12.0)

        // Sub-plaque showing which AI agent & tool dispensed this capsule
        let triggerLabel = triggerDescriptor(for: revealedToolCategory, release: release)
        let subText = "触发源: \(revealedAgentKind.rawValue.uppercased()) · [\(triggerLabel)]  ·  已收录 ×\(pullCounts[revealedHeroineIdx])"
        comicBadge(ctx, CGRect(x: 476, y: 428, width: 326, height: 26),
                   text: subText,
                   fillCol: inkBlack,
                   borderCol: agentColor(revealedAgentKind),
                   textCol: comicWhite,
                   size: 11.0)
    }

    private func drawPoppedHemisphereShell(_ ctx: CGContext, center: CGPoint, radius: CGFloat,
                                           tiltAngle: Double, isTopHalf: Bool,
                                           color: CGColor, brandCol: CGColor) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: tiltAngle)

        let sprite = isTopHalf ? GachaCapsuleAsset.openCapsuleShellTop : GachaCapsuleAsset.openCapsuleShellBottom
        let w = radius * 2.35
        let h = w * (isTopHalf ? (98.0 / 172.0) : (76.0 / 172.0))
        let drawRect = CGRect(x: -w * 0.5, y: -h * 0.5, width: w, height: h)
        drawCGImage(ctx, sprite, in: drawRect)

        ctx.restoreGState()
    }

    // MARK: - 4. Center Colossal Spherical Glass Gacha Dome (`cx: 1125, cy: 215, radius: 182`)

    private func drawCenterColossalGlassGachaDome(_ ctx: CGContext, state: AgentStageState,
                                                  time: Double, working: Bool,
                                                  pressure: Double, release: Bool, reducedMotion: Bool) {
        let domeCenter = CGPoint(x: 1125, y: 215)
        let domeRadius: CGFloat = 178.0

        // Top Crown Banner above the Colossal Dome
        comicBadge(ctx, CGRect(x: domeCenter.x - 195, y: 8, width: 390, height: 28),
                   text: "🔮 COLOSSAL GACHAPON DOME · 赛博巨型扭蛋球舱 🔮",
                   fillCol: release ? popYellow : inkBlack,
                   borderCol: release ? inkBlack : brassRim,
                   textCol: release ? inkBlack : popYellow,
                   size: 12.0)

        // SANDWICH COMPOSITING LAYER 1: Dark cosmic globe backing + 24 swirling heroine capsules (`radius: 26.5..31.5`)
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: domeCenter.x - domeRadius, y: domeCenter.y - domeRadius,
                                  width: domeRadius * 2, height: domeRadius * 2))
        ctx.clip()

        // Deep cosmic plasma chamber interior
        gradient(ctx, CGRect(x: domeCenter.x - domeRadius, y: domeCenter.y - domeRadius,
                             width: domeRadius * 2, height: domeRadius * 2),
                 colors: [
                    CGColor(red: 0.08, green: 0.05, blue: 0.18, alpha: 0.96),
                    CGColor(red: 0.03, green: 0.02, blue: 0.08, alpha: 0.98),
                    CGColor(red: 0.11, green: 0.06, blue: 0.22, alpha: 0.96)
                 ])

        // Swirling Vortex Energy Rings inside the globe
        for ringIdx in 1...4 {
            let rr = CGFloat(ringIdx) * 42.0
            let ringCol = (ringIdx % 2 == 0) ? popCyan : popPink
            ring(ctx, domeCenter, rr, ringCol.copy(alpha: 0.22)!, 1.8)
        }

        // Back, Mid, & Foreground Swirling Translucent Gacha Orbs (`depthLayer == 0, 1, 2`) — 24 Orbs total!
        // Each orb renders the real mini portrait of one of the 9 `CrewPassAsset.cards` heroines (`radius: 26.5..31.5`)!
        drawSwirlingOrbsLayer(ctx, domeCenter: domeCenter, domeRadius: domeRadius,
                              targetLayer: 0, time: time, release: release, reducedMotion: reducedMotion)
        drawSwirlingOrbsLayer(ctx, domeCenter: domeCenter, domeRadius: domeRadius,
                              targetLayer: 1, time: time, release: release, reducedMotion: reducedMotion)
        drawSwirlingOrbsLayer(ctx, domeCenter: domeCenter, domeRadius: domeRadius,
                              targetLayer: 2, time: time, release: release, reducedMotion: reducedMotion)
        ctx.restoreGState()

        // SANDWICH COMPOSITING LAYER 2: Composite `GachaCapsuleAsset.glassGlobeOverlay` ON TOP so the
        // cel-shaded 3D brass spiral auger, heavy riveted brass collar/cap, and curved glass specular reflections
        // wrap around the 24 swirling 9-heroine capsules!
        let globeOverlayRect = CGRect(x: domeCenter.x - 210, y: domeCenter.y - 188, width: 420, height: 400)
        drawCGImage(ctx, GachaCapsuleAsset.glassGlobeOverlay, in: globeOverlayRect)

        // Subtle animated helical energy sheen along the 3D brass auger screw (`augerPhase`)
        drawCentralBrassSpiralAuger(ctx, domeCenter: domeCenter, domeRadius: domeRadius,
                                    time: time, working: working, release: release)

        // Below the Dome (`y: 385..468`): Heavy Riveted Brass `出货口 · CAPSULE EXIT` Hatch + `20/20 PITY / OVERDRIVE` Meter
        drawBelowDomeDispenserAndPityMeter(ctx, state: state, domeCenter: domeCenter,
                                           time: time, pressure: pressure, release: release)
    }

    private func drawCentralBrassSpiralAuger(_ ctx: CGContext, domeCenter: CGPoint, domeRadius: CGFloat,
                                             time: Double, working: Bool, release: Bool) {
        let augerWidth: CGFloat = 52.0
        let topY = domeCenter.y - domeRadius + 30
        let botY = domeCenter.y + domeRadius - 32
        let pitch: CGFloat = 46.0
        let bladeSteps = 36
        let path = CGMutablePath()
        for s in 0...bladeSteps {
            let frac = CGFloat(s) / CGFloat(bladeSteps)
            let y = topY + frac * (botY - topY)
            let waveAngle = Double(y - topY) / Double(pitch) * .pi * 2.0 - augerPhase
            let xOffset = CGFloat(sin(waveAngle)) * (augerWidth * 0.5)
            let pt = CGPoint(x: domeCenter.x + xOffset, y: y)
            if s == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        ctx.saveGState()
        ctx.setLineCap(.round)
        let rimCol = release ? popYellow.copy(alpha: 0.65)! : popCyan.copy(alpha: 0.42)!
        ctx.setStrokeColor(rimCol)
        ctx.setLineWidth(3.0)
        ctx.addPath(path)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawSwirlingOrbsLayer(_ ctx: CGContext, domeCenter: CGPoint, domeRadius: CGFloat,
                                       targetLayer: Int, time: Double,
                                       release: Bool, reducedMotion: Bool) {
        for orb in swirlingOrbs where orb.depthLayer == targetLayer {
            // Circular vortex physics with radial breathing & vertical jostling around the auger
            let radialWobble = reducedMotion ? 0.0 : CGFloat(sin(time * 2.8 + orb.radialPhase)) * 11.0
            let bobY = reducedMotion ? 0.0 : CGFloat(cos(time * 3.6 + orb.verticalBobPhase)) * 9.5
            let r = min(domeRadius - orb.orbRadius - 6.0, max(32.0, orb.baseRadius + radialWobble))
            // Elliptical vortex projection so orbs swirl around the 3D sphere
            let ox = domeCenter.x + CGFloat(cos(orb.angle)) * r
            let oy = domeCenter.y + CGFloat(sin(orb.angle)) * (r * 0.84) + bobY
            let spin = orb.angle * 1.4 + (orb.depthLayer == 1 ? -time * 1.8 : time * 1.5)
            let effectiveRarity: OrbRarity = release ? .ssrRainbowGold : orb.rarity

            drawGachaOrbWithHeroine(ctx, center: CGPoint(x: ox, y: oy), radius: orb.orbRadius,
                                    heroineIndex: orb.heroineIndex, rarity: effectiveRarity,
                                    spinAngle: spin, time: time,
                                    highlightAlpha: targetLayer == 0 ? 0.78 : 0.96)
        }
    }

    /**
     * Renders a physical translucent Gacha Orb containing the mini portrait of `CrewPassAsset.card(at: heroineIndex).image`,
     * colored hemisphere rim (Normal Cyan / Rare Ruby / Rainbow SSR Gold), equator seam, and glossy glass dome highlight.
     */
    private func drawGachaOrbWithHeroine(_ ctx: CGContext, center: CGPoint, radius: CGFloat,
                                         heroineIndex: Int, rarity: OrbRarity,
                                         spinAngle: Double, time: Double, highlightAlpha: CGFloat) {
        let card = CrewPassAsset.card(at: heroineIndex)
        let brandCol = heroineBrandColor(heroineIndex, alpha: highlightAlpha)
        let shellCol = rarityColor(rarity)

        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)

        // 1. Outer Comic Ink Shadow & Colored Capsule Rim
        circle(ctx, CGPoint(x: 2, y: 2.5), radius + 1.5, inkBlack.copy(alpha: highlightAlpha)!)
        circle(ctx, .zero, radius, gunmetalLo)

        // 2. Clip inside the circular Gacha Orb and render the actual `CrewPassAsset.card(at: heroineIndex).image`!
        let innerR = radius - 2.2
        ctx.saveGState()
        ctx.addEllipse(in: CGRect(x: -innerR, y: -innerR, width: innerR * 2, height: innerR * 2))
        ctx.clip()

        // Translucent tinted capsule backing
        fill(ctx, CGRect(x: -innerR, y: -innerR, width: innerR * 2, height: innerR * 2),
             radius: 0, color: brandCol.copy(alpha: 0.42)!)

        // Slightly tilted heroine portrait inside the swirling orb
        ctx.saveGState()
        ctx.rotate(by: sin(spinAngle) * 0.22)
        let portraitRect = CGRect(x: -innerR * 1.05, y: -innerR * 1.05, width: innerR * 2.10, height: innerR * 2.50)
        drawCGImage(ctx, card.image, in: portraitRect)
        ctx.restoreGState()

        // Lower hemisphere translucent colored plastic/glass tint + equator band
        let lowerSemi = CGRect(x: -innerR, y: innerR * 0.22, width: innerR * 2, height: innerR * 0.85)
        fill(ctx, lowerSemi, radius: 0, color: shellCol.copy(alpha: 0.52)!)
        line(ctx, -innerR, innerR * 0.22, innerR, innerR * 0.22, inkBlack, 2.2)
        line(ctx, -innerR, innerR * 0.22, innerR, innerR * 0.22, brassRim.copy(alpha: 0.9)!, 1.1)

        // Mini Heroine Code Tag (`GM`, `CL`, `GPT`, etc.) on the lower shell
        Draw.centeredText(ctx, card.code, cx: 0, y: Int(innerR * 0.26),
                          font: .monospacedSystemFont(ofSize: max(7.5, radius * 0.40), weight: .heavy),
                          color: inkBlack)

        // Glossy top-left glass dome specular highlight
        let glossRect = CGRect(x: -innerR * 0.68, y: -innerR * 0.78, width: innerR * 0.82, height: innerR * 0.42)
        fill(ctx, glossRect, radius: innerR * 0.2, color: comicWhite.copy(alpha: 0.72 * highlightAlpha)!)
        ctx.restoreGState()

        // 3. Outer Capsule Shell Ring (Rainbow Gold for SSR, Ruby for Rare, Cyan for Normal)
        ring(ctx, .zero, radius, inkBlack, 2.4)
        let rimColor: CGColor
        if rarity == .ssrRainbowGold {
            rimColor = (Int(time * 9) + heroineIndex) % 2 == 0 ? popYellow : popPink
        } else {
            rimColor = shellCol
        }
        ring(ctx, .zero, radius - 1.2, rimColor.copy(alpha: highlightAlpha)!, 1.8)

        ctx.restoreGState()
    }

    private func drawBelowDomeDispenserAndPityMeter(_ ctx: CGContext, state: AgentStageState,
                                                    domeCenter: CGPoint, time: Double,
                                                    pressure: Double, release: Bool) {
        let baseRect = CGRect(x: 842, y: 386, width: 554, height: 82)
        drawOrnateBrassPanelFrame(ctx, rect: baseRect, accentCol: release ? popYellow : brassGold)

        // Left: Heavy Riveted Brass `出货口 · CAPSULE EXIT` Hatch (`x: 856..1048, y: 396..458`)
        let hatchRect = CGRect(x: 856, y: 396, width: 192, height: 62)
        fill(ctx, hatchRect, radius: 8, color: inkBlack)
        stroke(ctx, hatchRect, radius: 8, color: brassGold, width: 2.6)

        // Animated mechanical shutter door that slides up when dispensing a capsule
        let shutterH = max(18.0, CGFloat(1.0 - exitHatchOpenAmount * 0.48) * 30.0)
        let shutterRect = CGRect(x: hatchRect.minX + 6, y: hatchRect.minY + 6, width: hatchRect.width - 12, height: shutterH)
        gradient(ctx, shutterRect, colors: [brassRim, brassGold, brassDark])
        stroke(ctx, shutterRect, radius: 4, color: inkBlack, width: 2.0)

        // Glowing exit chute glow underneath the shutter (kept dark enough for crisp text legibility)
        let chuteGlowCol = release ? popYellow : popCyan
        let glowRect = CGRect(x: hatchRect.minX + 8, y: shutterRect.maxY + 2,
                              width: hatchRect.width - 16, height: max(18, hatchRect.maxY - shutterRect.maxY - 6))
        fill(ctx, glowRect, radius: 4, color: inkBlack.copy(alpha: 0.92)!)
        fill(ctx, glowRect, radius: 4, color: chuteGlowCol.copy(alpha: CGFloat(0.18 + exitHatchOpenAmount * 0.16))!)
        stroke(ctx, glowRect, radius: 4, color: chuteGlowCol.copy(alpha: 0.78)!, width: 1.2)

        Draw.centeredText(ctx, "出货口 · CAPSULE EXIT", cx: Int(hatchRect.midX), y: Int(shutterRect.midY - 6),
                          font: .monospacedSystemFont(ofSize: 10.5, weight: .heavy), color: inkBlack)
        let hatchStateStr = (exitHatchOpenAmount > 0.25 || release) ? "▶ 扭蛋滑出中 · DISPENSING!" : "● 舱门待命 · READY"
        Draw.centeredText(ctx, hatchStateStr, cx: Int(hatchRect.midX), y: Int(glowRect.midY - 6),
                          font: .monospacedSystemFont(ofSize: 10.0, weight: .heavy),
                          color: release ? popYellow : comicWhite)

        // Right: `20/20 PITY / OVERDRIVE`Segmented Energy Meter (`x: 1060..1382, y: 396..458`)
        let meterBox = CGRect(x: 1060, y: 396, width: 322, height: 62)
        fill(ctx, meterBox, radius: 8, color: inkBlack)
        stroke(ctx, meterBox, radius: 8, color: release ? popYellow : popCyan, width: 2.2)

        let energyVal = (release || state.phase == .cooling) ? 20 : state.energy
        let pityHeader = release
            ? "🔥 20/20 MAX OVERDRIVE · 十连彩球保底爆发!!"
            : "PITY / OVERDRIVE 保底蓄能: \(energyVal)/20  (\(state.phase.rawValue))"
        Draw.text(ctx, pityHeader, x: Int(meterBox.minX + 12), y: Int(meterBox.minY + 7),
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .heavy),
                  color: release ? popYellow : comicWhite)

        // 20 individual glowing capsule energy segments
        let segX0: CGFloat = meterBox.minX + 12
        let segY: CGFloat = meterBox.minY + 30
        let segGap: CGFloat = 3.0
        let segW: CGFloat = (meterBox.width - 24 - segGap * 19.0) / 20.0
        let segH: CGFloat = 22.0
        for s in 0..<20 {
            let sr = CGRect(x: segX0 + CGFloat(s) * (segW + segGap), y: segY, width: segW, height: segH)
            if s < energyVal {
                let segCol: CGColor
                if release {
                    segCol = (s + Int(time * 12)) % 2 == 0 ? popYellow : popPink
                } else if s >= 16 {
                    segCol = popRuby
                } else if s >= 10 {
                    segCol = popOrange
                } else {
                    segCol = popCyan
                }
                fill(ctx, sr, radius: 3, color: segCol)
                stroke(ctx, sr, radius: 3, color: comicWhite.copy(alpha: 0.75)!, width: 1.0)
            } else {
                fill(ctx, sr, radius: 3, color: gunmetalHi)
                stroke(ctx, sr, radius: 3, color: inkBlack, width: 1.0)
            }
        }
    }

    // MARK: - 5. Right Panel (`x: 1404..1912, y: 8..472`) — Heavy Brass SSR Telemetry & Drop Vault Console

    private func drawRightVaultConsoleAndTelemetry(_ ctx: CGContext, state: AgentStageState,
                                                   motion: AgentStageMotion, agents: [AgentEntry],
                                                   time: Double, working: Bool, pressure: Double,
                                                   release: Bool, reducedMotion: Bool) {
        let cabRect = CGRect(x: 1404, y: 8, width: 508, height: 464)

        // SANDWICH LAYER 1: Live content inside the two transparent cutouts of `GachaCapsuleAsset.rightVaultCabinet`
        //   - Main armored bay: local x=52..357, y=82..310 -> screen (1456..1761, 90..318)
        //   - Side plasma column: local x=418..457, y=150..269 -> screen (1822..1861, 158..277)
        let mainBay = CGRect(x: cabRect.minX + 48, y: cabRect.minY + 78, width: 314, height: 236)
        let sideBay = CGRect(x: cabRect.minX + 414, y: cabRect.minY + 146, width: 48, height: 128)

        // 1A. Main Bay Backing (Deep cyber-vault screen + subtle scanlines)
        ctx.saveGState()
        ctx.clip(to: mainBay)
        gradient(ctx, mainBay, colors: [
            CGColor(red: 0.06, green: 0.04, blue: 0.14, alpha: 1),
            CGColor(red: 0.03, green: 0.02, blue: 0.08, alpha: 1),
            CGColor(red: 0.08, green: 0.04, blue: 0.16, alpha: 1)
        ])
        for sy in stride(from: Int(mainBay.minY), to: Int(mainBay.maxY), by: 6) {
            line(ctx, mainBay.minX, CGFloat(sy), mainBay.maxX, CGFloat(sy), popCyan.copy(alpha: 0.045)!, 1.0)
        }

        // Top row inside Main Bay: Claude / Codex / Gemini Live Status Pills (`y: 116..142`)
        // Kept cleanly below the vault cabinet's upper metallic bevel tabs so no letters are occluded.
        let kinds: [(AgentKind, String)] = [
            (.claude, "CLAUDE"),
            (.codex, "CODEX"),
            (.gemini, "GEMINI")
        ]
        let pillGap: CGFloat = 6.0
        let pillW: CGFloat = (mainBay.width - 20.0 - pillGap * 2.0) / 3.0
        for (idx, (kind, label)) in kinds.enumerated() {
            let matching = agents.filter { $0.kind == kind }
            let isKindWorking = matching.contains { $0.isWorking }
            let statusStr = isKindWorking ? "RUN" : (matching.isEmpty ? "IDLE" : "RDY(\(matching.count))")
            let col = agentColor(kind)
            let px = mainBay.minX + 10.0 + CGFloat(idx) * (pillW + pillGap)
            let pillRect = CGRect(x: px, y: mainBay.minY + 30, width: pillW, height: 26)
            fill(ctx, pillRect, radius: 5, color: isKindWorking ? col.copy(alpha: 0.24)! : gunmetalLo)
            stroke(ctx, pillRect, radius: 5, color: col.copy(alpha: isKindWorking ? 1.0 : 0.65)!, width: isKindWorking ? 2.0 : 1.3)
            Draw.centeredText(ctx, label, cx: Int(pillRect.midX), y: Int(pillRect.minY + 2),
                              font: .monospacedSystemFont(ofSize: 8.5, weight: .heavy), color: comicWhite)
            Draw.centeredText(ctx, statusStr, cx: Int(pillRect.midX), y: Int(pillRect.minY + 13),
                              font: .monospacedSystemFont(ofSize: 9.0, weight: .heavy), color: isKindWorking ? popYellow : col)
        }

        // Middle row inside Main Bay: Current Tool Trigger Readout (`y: 147..169`)
        let triggerText = triggerDescriptor(for: state.lastToolCategory, release: release)
        let triggerRect = CGRect(x: mainBay.minX + 10, y: mainBay.minY + 61, width: mainBay.width - 20, height: 22)
        fill(ctx, triggerRect, radius: 5, color: inkBlack.copy(alpha: 0.86)!)
        stroke(ctx, triggerRect, radius: 5, color: release ? popYellow : popPink, width: 1.5)
        let triggerStr = release
            ? "⚡ MAX OVERDRIVE · 十连彩虹出货!!"
            : "⚡ \(triggerText) · \(state.lastToolName.prefix(12))"
        Draw.centeredText(ctx, triggerStr, cx: Int(triggerRect.midX), y: Int(triggerRect.minY + 4),
                          font: .monospacedSystemFont(ofSize: 10.0, weight: .bold),
                          color: release ? popYellow : comicWhite)

        // Lower section inside Main Bay: Recent 4 SSR Drops Showcase Strip (`y: 174..294`)
        Draw.text(ctx, "★ RECENT SSR DROPS · 近期出货记录", x: Int(mainBay.minX + 12), y: Int(mainBay.minY + 87),
                  font: .monospacedSystemFont(ofSize: 9.5, weight: .heavy), color: popYellow)

        let slotGap: CGFloat = 6.0
        let slotW: CGFloat = (mainBay.width - 20.0 - slotGap * 3.0) / 4.0
        let slotH: CGFloat = 104.0
        let slotY: CGFloat = mainBay.minY + 102.0
        for sIdx in 0..<4 {
            let hIdx = sIdx < recentDrops.count ? recentDrops[sIdx] : sIdx
            let card = CrewPassAsset.card(at: hIdx)
            let bCol = heroineBrandColor(hIdx)
            let sx = mainBay.minX + 10.0 + CGFloat(sIdx) * (slotW + slotGap)
            let sr = CGRect(x: sx, y: slotY, width: slotW, height: slotH)

            fill(ctx, sr, radius: 6, color: gunmetalLo)
            let artRect = CGRect(x: sr.minX + 3, y: sr.minY + 3, width: sr.width - 6, height: sr.height - 24)
            ctx.saveGState()
            ctx.addPath(CGPath(roundedRect: artRect, cornerWidth: 4, cornerHeight: 4, transform: nil))
            ctx.clip()
            drawCGImage(ctx, card.image, in: artRect)
            ctx.restoreGState()

            if sIdx == 0 {
                let latestBadge = CGRect(x: artRect.minX + 2, y: artRect.minY + 2, width: 32, height: 13)
                fill(ctx, latestBadge, radius: 3, color: popYellow)
                Draw.centeredText(ctx, "NEW", cx: Int(latestBadge.midX), y: Int(latestBadge.minY + 1),
                                  font: .monospacedSystemFont(ofSize: 8.0, weight: .heavy), color: inkBlack)
            }

            let tagRect = CGRect(x: sr.minX + 2, y: sr.maxY - 19, width: sr.width - 4, height: 16)
            fill(ctx, tagRect, radius: 3, color: sIdx == 0 ? bCol.copy(alpha: 0.90)! : inkBlack.copy(alpha: 0.90)!)
            Draw.centeredText(ctx, card.code, cx: Int(tagRect.midX), y: Int(tagRect.minY + 2),
                              font: .monospacedSystemFont(ofSize: 9.0, weight: .heavy),
                              color: sIdx == 0 ? comicWhite : popYellow)

            stroke(ctx, sr, radius: 6, color: sIdx == 0 ? popYellow : bCol.copy(alpha: 0.78)!, width: sIdx == 0 ? 2.2 : 1.4)
        }
        ctx.restoreGState()

        // 1B. Side Vertical Plasma Charge Column (`sideBay`) — Live 10-segment Energy & Burst Gauge
        ctx.saveGState()
        ctx.clip(to: sideBay)
        fill(ctx, sideBay, radius: 0, color: CGColor(red: 0.03, green: 0.02, blue: 0.08, alpha: 1))
        let bars = 10
        let filledBars = release ? bars : max(1, Int(round(pressure * Double(bars))))
        let barGap: CGFloat = 3.0
        let barH: CGFloat = (sideBay.height - 16.0 - barGap * CGFloat(bars - 1)) / CGFloat(bars)
        for bi in 0..<bars {
            let by = sideBay.maxY - 8.0 - CGFloat(bi + 1) * barH - CGFloat(bi) * barGap
            let br = CGRect(x: sideBay.minX + 6, y: by, width: sideBay.width - 12, height: barH)
            if bi < filledBars {
                let col: CGColor
                if release {
                    col = (bi + Int(time * 12)) % 2 == 0 ? popYellow : popPink
                } else if bi >= 7 {
                    col = popPink
                } else if bi >= 4 {
                    col = popCyan
                } else {
                    col = popGreen
                }
                fill(ctx, br, radius: 2.5, color: col)
                stroke(ctx, br, radius: 2.5, color: comicWhite.copy(alpha: 0.65)!, width: 0.8)
            } else {
                fill(ctx, br, radius: 2.5, color: gunmetalHi.copy(alpha: 0.55)!)
            }
        }
        ctx.restoreGState()

        // SANDWICH LAYER 2: Hand-painted Heavy Brass & Neon Vault Cabinet (`GachaCapsuleAsset.rightVaultCabinet`) ON TOP!
        drawCGImage(ctx, GachaCapsuleAsset.rightVaultCabinet, in: cabRect)

        // SANDWICH LAYER 3: Clean Header Title inside the top magenta marquee & Footer Metrics Bar
        Draw.centeredText(ctx, "SSR ARCHIVE VAULT · 抽卡档案舱  [\(String(format: "%04d", totalPullsCounter))]",
                          cx: Int(cabRect.minX + 206), y: Int(cabRect.minY + 26),
                          font: .monospacedSystemFont(ofSize: 10.5, weight: .heavy), color: comicWhite)

        // Compact Footer Telemetry Plaque (kept left of DEMO badge so they never collide)
        let rpmVal = motion.turbineRPM
        let footerStr = "AUGER \(rpmVal) RPM · JACKPOTS \(state.eruptions)"
        comicBadge(ctx, CGRect(x: cabRect.minX + 18, y: cabRect.maxY - 30, width: 292, height: 22),
                   text: footerStr,
                   fillCol: inkBlack,
                   borderCol: popCyan,
                   textCol: comicWhite,
                   size: 10.0)
    }

    // MARK: - 6. Full-Screen 10-Pull SSR Rainbow Jackpot Eruption (`state.phase == .erupting`)

    private func drawTenPullRainbowJackpotOverlay(_ ctx: CGContext, state: AgentStageState,
                                                  time: Double, reducedMotion: Bool) {
        // Pop open multiple SSR Heroine Capsules across the screen during `20/20` eruption!
        let burstPositions: [CGPoint] = [
            CGPoint(x: 505, y: 112),
            CGPoint(x: 765, y: 112),
            CGPoint(x: 895, y: 105),
            CGPoint(x: 1355, y: 105),
            CGPoint(x: 895, y: 332),
            CGPoint(x: 1355, y: 332)
        ]

        for (bIdx, pos) in burstPositions.enumerated() {
            let hIdx = (state.cycle + bIdx * 2) % 9
            let bob = reducedMotion ? 0.0 : CGFloat(sin(time * 8.0 + Double(bIdx))) * 6.0
            let center = CGPoint(x: pos.x, y: pos.y + bob)
            let card = CrewPassAsset.card(at: hIdx)
            let brandCol = heroineBrandColor(hIdx)

            // Mini popped capsule shells + heroine badge
            drawPoppedHemisphereShell(ctx, center: CGPoint(x: center.x - 28, y: center.y - 10),
                                      radius: 16.0, tiltAngle: -0.7, isTopHalf: true,
                                      color: popYellow, brandCol: brandCol)
            drawPoppedHemisphereShell(ctx, center: CGPoint(x: center.x + 28, y: center.y + 12),
                                      radius: 16.0, tiltAngle: 0.7, isTopHalf: false,
                                      color: brassGold, brandCol: brandCol)
            drawGachaOrbWithHeroine(ctx, center: center, radius: 24.0, heroineIndex: hIdx,
                                    rarity: .ssrRainbowGold, spinAngle: time * 2.0, time: time, highlightAlpha: 1.0)
            comicBadge(ctx, CGRect(x: center.x - 46, y: center.y + 24, width: 92, height: 18),
                       text: "SSR·\(card.code) \(card.name)",
                       fillCol: inkBlack,
                       borderCol: popYellow,
                       textCol: popYellow,
                       size: 9.0)
        }

        // Top Center Grand Jackpot Marquee Callout
        comicBadge(ctx, CGRect(x: 690, y: 40, width: 540, height: 34),
                   text: "🎊 10-PULL SSR RAINBOW JACKPOT · 十连全员出货! 🎊",
                   fillCol: popYellow,
                   borderCol: inkBlack,
                   textCol: inkBlack,
                   size: 14.5)
    }

    // MARK: - Shared Cel-Shaded Brass Panel & Drawing Primitives

    private func drawOrnateBrassPanelFrame(_ ctx: CGContext, rect: CGRect, accentCol: CGColor) {
        let cut: CGFloat = 12.0
        let outerPath = chamferPath(rect, cut: cut)
        let shadowPath = chamferPath(rect.offsetBy(dx: 4, dy: 4), cut: cut)

        ctx.setFillColor(inkBlack)
        ctx.addPath(shadowPath)
        ctx.fillPath()

        ctx.saveGState()
        ctx.addPath(outerPath)
        ctx.clip()
        gradient(ctx, rect, colors: [brassRim, brassGold, brassDark])
        ctx.restoreGState()

        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(3.5)
        ctx.addPath(outerPath)
        ctx.strokePath()

        let innerRect = rect.insetBy(dx: 5.0, dy: 5.0)
        let innerPath = chamferPath(innerRect, cut: cut - 3.0)
        ctx.setFillColor(panelDark)
        ctx.addPath(innerPath)
        ctx.fillPath()

        ctx.setStrokeColor(accentCol.copy(alpha: 0.72)!)
        ctx.setLineWidth(1.8)
        ctx.addPath(innerPath)
        ctx.strokePath()

        // Corner brass rivets
        let inset: CGFloat = 10.0
        let corners = [
            CGPoint(x: rect.minX + inset, y: rect.minY + inset),
            CGPoint(x: rect.maxX - inset, y: rect.minY + inset),
            CGPoint(x: rect.minX + inset, y: rect.maxY - inset),
            CGPoint(x: rect.maxX - inset, y: rect.maxY - inset)
        ]
        for pt in corners {
            circle(ctx, pt, 3.0, inkBlack)
            circle(ctx, pt, 1.8, brassRim)
        }
    }

    private func drawSparkleStar(_ ctx: CGContext, center: CGPoint, size: CGFloat, color: CGColor) {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: center.x, y: center.y - size))
        p.addQuadCurve(to: CGPoint(x: center.x + size, y: center.y), control: center)
        p.addQuadCurve(to: CGPoint(x: center.x, y: center.y + size), control: center)
        p.addQuadCurve(to: CGPoint(x: center.x - size, y: center.y), control: center)
        p.addQuadCurve(to: CGPoint(x: center.x, y: center.y - size), control: center)
        p.closeSubpath()
        ctx.setFillColor(color)
        ctx.addPath(p)
        ctx.fillPath()
        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(1.2)
        ctx.addPath(p)
        ctx.strokePath()
    }

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }

    private func comicBadge(_ ctx: CGContext, _ rect: CGRect, text value: String,
                            fillCol: CGColor, borderCol: CGColor, textCol: CGColor, size: CGFloat) {
        let cut: CGFloat = min(7.5, rect.height * 0.26)
        let outerPath = chamferPath(rect, cut: cut)
        let shadowPath = chamferPath(rect.offsetBy(dx: 2.5, dy: 2.5), cut: cut)

        ctx.setFillColor(inkBlack)
        ctx.addPath(shadowPath)
        ctx.fillPath()

        ctx.saveGState()
        ctx.addPath(outerPath)
        ctx.clip()
        gradient(ctx, rect, colors: [brassRim, brassGold, brassDark])
        ctx.restoreGState()

        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(2.8)
        ctx.addPath(outerPath)
        ctx.strokePath()

        let innerRect = rect.insetBy(dx: 3.0, dy: 3.0)
        let innerPath = chamferPath(innerRect, cut: max(2.5, cut - 1.8))
        ctx.saveGState()
        ctx.addPath(innerPath)
        ctx.clip()
        if fillCol == popYellow || fillCol == popPink || fillCol == popCyan || fillCol == popOrange {
            gradient(ctx, innerRect, colors: [fillCol, fillCol.copy(alpha: 0.80)!])
        } else {
            gradient(ctx, innerRect, colors: [gunmetalHi, gunmetalLo])
        }
        ctx.restoreGState()

        ctx.setStrokeColor(borderCol.copy(alpha: 0.90)!)
        ctx.setLineWidth(1.5)
        ctx.addPath(innerPath)
        ctx.strokePath()

        if !value.isEmpty {
            let ty = Int(rect.midY - size * 0.60)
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
        guard rect.height > 0,
              let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil) else {
            return
        }
        ctx.saveGState()
        ctx.clip(to: rect)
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
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.strokePath()
    }

    private func circle(_ ctx: CGContext, _ p: CGPoint, _ radius: CGFloat, _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.fillEllipse(in: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
    }

    private func ring(_ ctx: CGContext, _ p: CGPoint, _ radius: CGFloat, _ color: CGColor, _ width: CGFloat) {
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        ctx.strokeEllipse(in: CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2))
    }

    private func line(_ ctx: CGContext, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ color: CGColor, _ width: CGFloat) {
        Draw.line(ctx, from: CGPoint(x: x1, y: y1), to: CGPoint(x: x2, y: y2), color: color, width: width)
    }
}
