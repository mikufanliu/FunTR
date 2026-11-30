// ClawCraneRenderer.swift — Theme 6: Cyber Claw Crane & 9-Heroine Gacha Catcher (街机天车抓娃娃机)
//
// Dedicated 1920 × 480 60fps CoreGraphics UFO Catcher / Claw Crane arcade machine renderer built around
// all 9 `CrewPassAsset.cards` heroines (`双子猫娘 GM`, `暖橘娘 CL`, `白龙娘 GPT`, `鲸鱼娘 DS`,
// `千问娘 QW`, `月白娘 KM`, `阔耳狐娘 GL`, `金发娘 GK`, `豆包 DB`):
//   1. Clean Cel-Shaded Cyberpunk UFO Catcher Cabinet Backdrop (`ClawCraneAsset.cabinetBackdrop`)
//      with NO fake AI-generated faces in the pit so our 9 real `CrewPassAsset.cards` heroines are front and center!
//   2. Left Panel (`x: 18..430, y: 14..466`):
//      - Top-left (`x: 24..424, y: 50..268`): 9-Heroine Collection Matrix (3×3 grid of `CrewPassAsset.cards`)
//        with crisp portrait thumbnails (`CrewPassAsset.card(at: i).image`), brand-colored neon borders,
//        catch counter badges (`×2`, `NEW!`, glowing gold frame when caught!).
//      - Bottom-left (`x: 28..418, y: 276..462`): Heavy brass & neon-magenta `DROP CHUTE · 出奖口` bin with
//        laser sensor beams. When a capsule drops into the chute, laser beams flash, the capsule pops open
//        with gold/rainbow light rays, and a large holographic `CrewPassAsset.Card` rises out with a
//        `🎉 GOTCHA! 捕获 [暖橘娘 CL] +500!` banner!
//   3. Center Glass UFO Catcher Pit (`x: 446..1470, y: 14..466`):
//      - Top Overhead Steel Gantry Rail (`y: 28..64`) with moving motorized trolley (`clawX`), glowing coiled
//        power cable, and heavy 3-pronged 24K Gold-Brass & Neon-Cyan Mechanical Claw (`clawX`, `clawY`, `prongAngle`, `swingAngle`).
//      - Bottom Prize Pit (`y: 255..448`): Heaped with 20 physical translucent Gacha Capsules & Golden Star Blocks!
//        Inside each translucent glossy capsule sphere (`radius: 34..40`), renders the real circular/rounded-rect
//        cropped portrait of one of the 9 `CrewPassAsset.cards` heroines (`CrewPassAsset.card(at: capsule.heroineIndex).image`),
//        tinted with her `brandColor` rim, specular glass crescent highlight, and mini code tag (`1·GM` .. `9·DB`).
//      - Real 60fps Claw State Machine driven by AI activity (`entries`, `scene.state`):
//        `.patrolAiming` -> `.descending` -> `.grabbing` -> `.lifting` -> `.carryingToChute` -> `.droppingInChute`
//        (or `.slipDrop` at 15% chance during normal mode where the capsule slips halfway and bounces back into the
//        pile with a comic `💦 SLIP! ALMOST!` popup, while 85% of the time or 100% on tool pulse / critical / eruption it succeeds!).
//      - During `state.phase == .erupting` (`20/20 MAX OVERDRIVE`), activates `⚡ MAGNETIC OVERDRIVE · 万磁王暴走连抓!`,
//        where lightning arcs from the claw magnetizing 3 heroine capsules at once into the Drop Chute!
//   4. Right Control Deck (`x: 1486..1902, y: 14..466`):
//      - Top-right: Live AI Operator & Target Heroine Card Preview (`CrewPassAsset.Card` + tool badge `READ AIM` / `EDIT GRAB` / `RUN DROP`).
//      - Middle-right: `CATCH RATE 99%` / `COMBO` Digital Readout + 20/20 Segmented Neon Energy Bar.
//      - Bottom-right: Animated 3D Arcade Joystick & Big Glowing `CATCH!` Button tilting/pressing in sync with the claw!
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

/**
 * 60fps CoreGraphics UFO Catcher / Claw Crane arcade renderer (`ClawCraneRenderer`) for the 1920 × 480 USB LCD.
 *
 * @author liuyuxiang
 */
final class ClawCraneRenderer {

    /**
     * Claw state machine phases for the 60fps UFO catcher simulation.
     *
     * @author liuyuxiang
     */
    private enum ClawPhase {
        case patrolAiming
        case descending
        case grabbing
        case lifting
        case carryingToChute
        case slipDrop
        case droppingInChute
    }

    /**
     * Physical translucent Gacha Capsule or Golden Star Block sitting in the UFO Catcher prize pit.
     *
     * @author liuyuxiang
     */
    private struct PitCapsule {
        var id: Int
        var heroineIndex: Int
        var homeX: CGFloat
        var homeY: CGFloat
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var radius: CGFloat
        var rotation: CGFloat
        var isStarBlock: Bool
        var isGrabbed: Bool
        var isMagnetized: Bool
        var highlightUntil: Double
    }

    /**
     * Floating comic callout popup (`🎉 GOTCHA! +500!`, `💦 SLIP! ALMOST!`, `⚡ MAGNETIC TRIPLE CATCH!`).
     *
     * @author liuyuxiang
     */
    private struct CranePopup {
        var id: Int
        var x: CGFloat
        var y: CGFloat
        var text: String
        var color: CGColor
        var spawnTime: Double
        var duration: Double
    }

    /**
     * Popped-open capsule reveal inside the Left `DROP CHUTE` bin showing the real `CrewPassAsset.Card`.
     *
     * @author liuyuxiang
     */
    private struct ChuteReveal {
        var heroineIndex: Int
        var bonusScore: Int
        var spawnTime: Double
        var duration: Double
        var isOverdriveTriple: Bool
        var extraIndices: [Int]
    }

    private var capsules: [PitCapsule] = []
    private var popups: [CranePopup] = []
    private var activeReveal: ChuteReveal?
    private var heroineCatchCounts: [Int] = [1, 1, 1, 0, 1, 0, 0, 1, 0]
    private var heroineLastCaughtAt: [Double] = Array(repeating: -99.0, count: 9)
    private var lastCaughtHeroineIndex: Int = 1
    private var totalCraneScore: Int = 2500
    private var comboStreak: Int = 3
    private var nextPopupID: Int = 1

    // Claw kinematics & state machine
    private var clawPhase: ClawPhase = .patrolAiming
    private var phaseElapsed: Double = 0.0
    private var clawX: CGFloat = 940.0
    private var clawY: CGFloat = 108.0
    private var clawTargetX: CGFloat = 940.0
    private var clawTargetY: CGFloat = 330.0
    private var prevClawX: CGFloat = 940.0
    private var swingAngle: CGFloat = 0.0
    private var swingVelocity: CGFloat = 0.0
    private var prongOpenAngle: CGFloat = 0.42
    private var targetCapsuleID: Int?
    private var overdriveCapsuleIDs: [Int] = []
    private var willSlipThisCycle: Bool = false
    private var slipTriggeredInLift: Bool = false

    // AI observation tracking
    private var lastSimTime: Double?
    private var lastObservedCalls: Int = -1
    private var lastObservedEnergy: Int = -1
    private var lastPulseTriggerTime: Double = -10.0
    private var activeToolCategory: AgentToolCategory = .run
    private var activeOperatorKind: AgentKind = .claude
    private var activeProjectName: String = "MacTR"
    private var activeToolName: String = "RUN"
    private var buttonPressUntil: Double = -10.0

    // Palette constants
    private let bgDeep     = CGColor(red: 0.035, green: 0.022, blue: 0.078, alpha: 1)
    private let bgMid      = CGColor(red: 0.092, green: 0.048, blue: 0.175, alpha: 1)
    private let inkBlack   = CGColor(red: 0.030, green: 0.024, blue: 0.050, alpha: 1)
    private let panelDark  = CGColor(red: 0.062, green: 0.048, blue: 0.115, alpha: 0.95)
    private let comicWhite = CGColor(red: 0.992, green: 0.984, blue: 0.950, alpha: 1)
    private let popYellow  = CGColor(red: 1.000, green: 0.865, blue: 0.125, alpha: 1)
    private let popPink    = CGColor(red: 1.000, green: 0.165, blue: 0.565, alpha: 1)
    private let popCyan    = CGColor(red: 0.060, green: 0.935, blue: 0.990, alpha: 1)
    private let popOrange  = CGColor(red: 1.000, green: 0.465, blue: 0.120, alpha: 1)
    private let popGreen   = CGColor(red: 0.180, green: 0.960, blue: 0.520, alpha: 1)
    private let popPurple  = CGColor(red: 0.685, green: 0.280, blue: 1.000, alpha: 1)
    private let brassGold  = CGColor(red: 0.895, green: 0.675, blue: 0.225, alpha: 1)
    private let brassDark  = CGColor(red: 0.440, green: 0.285, blue: 0.082, alpha: 1)
    private let brassRim   = CGColor(red: 0.988, green: 0.858, blue: 0.445, alpha: 1)
    private let gunmetalHi = CGColor(red: 0.165, green: 0.142, blue: 0.238, alpha: 0.96)
    private let gunmetalLo = CGColor(red: 0.055, green: 0.045, blue: 0.098, alpha: 0.98)

    /**
     * Main 60fps entry point for rendering the Cyber Claw Crane arcade scene (`1920 × 480`).
     */
    func draw(_ ctx: CGContext, entries agents: [AgentEntry], scene: AgentStageScene,
              demo: Bool, reducedMotion: Bool) {
        let state = scene.state
        let t = state.animationTime
        let release = state.phase == .erupting
        let critical = state.phase == .critical
        let cooling = state.phase == .cooling
        let working = agents.contains { $0.isWorking }

        ensurePitCapsulesInitialized()
        updateCraneSimulation(state: state, agents: agents, time: t,
                              working: working, demo: demo,
                              critical: critical, release: release,
                              reducedMotion: reducedMotion)

        // 1. Cel-Shaded Cyberpunk UFO Catcher Cabinet Backdrop (`1920 × 480`)
        drawCabinetBackdrop(ctx, time: t, release: release, critical: critical, reducedMotion: reducedMotion)

        // Subtle screen shake on Magnetic Overdrive or Chute Drop impact
        let revealAge = activeReveal.map { t - $0.spawnTime } ?? 99.0
        let shakeAmp: Double = reducedMotion ? 0.0 : (release ? 2.4 : (revealAge < 0.28 ? 1.8 : (critical ? 0.9 : 0.0)))
        let sx = sin(t * 64.0) * shakeAmp
        let sy = cos(t * 52.0) * shakeAmp * 0.75

        ctx.saveGState()
        ctx.translateBy(x: sx, y: sy)

        // 2. Center Glass UFO Catcher Pit (`x: 446..1470, y: 14..466`)
        drawCenterUFOCatcherPit(ctx, state: state, agents: agents, time: t,
                                working: working, critical: critical,
                                release: release, cooling: cooling,
                                reducedMotion: reducedMotion)

        // 3. Left Panel (`x: 18..430, y: 14..466`) — 9-Heroine Collection Matrix & Illuminated DROP CHUTE
        drawLeftCollectionAndDropChute(ctx, state: state, time: t,
                                       release: release, reducedMotion: reducedMotion)

        // 4. Right Control Deck (`x: 1486..1902, y: 14..466`) — Operator Target Card, Catch Rate, 20/20 Bar & 3D Joystick
        drawRightControlDeck(ctx, state: state, agents: agents, time: t,
                             working: working, critical: critical,
                             release: release, reducedMotion: reducedMotion)

        // 5. Floating Comic Callout Popups (`🎉 GOTCHA!`, `💦 SLIP! ALMOST!`, `⚡ MAGNETIC OVERDRIVE!`)
        drawFloatingPopups(ctx, time: t)

        ctx.restoreGState()

        if demo {
            chamferPlaque(ctx, CGRect(x: 1712, y: 448, width: 192, height: 24),
                          text: "DEMO · 街机天车抓娃娃机", fillCol: inkBlack, borderCol: popYellow, textCol: popYellow, size: 11)
        }
    }

    // MARK: - Initialization of the 20 Pit Capsules & Star Blocks (All 9 CrewPassAsset Heroines!)

    private func ensurePitCapsulesInitialized() {
        if !capsules.isEmpty {
            return
        }

        // 22 capsules arranged in a lush, overlapping 3-layer 3D heap across `x: 610..1435, y: 310..438`
        // (leaving `x: 458..585` inside the glass pit as the internal drop chute mouth!).
        // Every single one of the 9 `CrewPassAsset.cards` heroines appears multiple times with radius `40..46`!
        let deepRowXs: [CGFloat]  = [650, 770, 895, 1020, 1145, 1270, 1390]
        let midRowXs: [CGFloat]   = [615, 725, 835, 955, 1075, 1195, 1315, 1425]
        let frontRowXs: [CGFloat] = [668, 764, 860, 956, 1052, 1148, 1244, 1340, 1418]

        var idCounter = 1
        for (k, dx) in deepRowXs.enumerated() {
            let hIdx = (k + 2) % 9
            let dy: CGFloat = 322.0 + CGFloat((k % 3) * 6 - 6)
            let rad: CGFloat = 40.0 + CGFloat(k % 2) * 1.5
            let rot = CGFloat(Double(k % 5 - 2) * 0.09)
            let isStar = (k == 1 || k == 5)
            capsules.append(PitCapsule(
                id: idCounter,
                heroineIndex: hIdx,
                homeX: dx,
                homeY: dy,
                x: dx,
                y: dy,
                vx: 0,
                vy: 0,
                radius: rad,
                rotation: rot,
                isStarBlock: isStar,
                isGrabbed: false,
                isMagnetized: false,
                highlightUntil: -10.0
            ))
            idCounter += 1
        }

        for (i, bx) in midRowXs.enumerated() {
            let hIdx = (i + 5) % 9
            let by: CGFloat = 368.0 + CGFloat((i % 3) * 7 - 5)
            let rad: CGFloat = 42.0 + CGFloat(i % 2) * 2.0
            let rot = CGFloat(Double(i % 5 - 2) * 0.08)
            let isStar = (i == 3)
            capsules.append(PitCapsule(
                id: idCounter,
                heroineIndex: hIdx,
                homeX: bx,
                homeY: by,
                x: bx,
                y: by,
                vx: 0,
                vy: 0,
                radius: rad,
                rotation: rot,
                isStarBlock: isStar,
                isGrabbed: false,
                isMagnetized: false,
                highlightUntil: -10.0
            ))
            idCounter += 1
        }

        for (j, fx) in frontRowXs.enumerated() {
            // Front row explicitly places all 9 heroines 0..8 right in the foreground (`radius: 44..46`)!
            let hIdx = j % 9
            let fy: CGFloat = 414.0 + CGFloat((j % 2) * 7 - 3)
            let rad: CGFloat = (j % 2 == 0) ? 46.0 : 44.0
            let rot = CGFloat(Double(j % 3 - 1) * 0.06)
            capsules.append(PitCapsule(
                id: idCounter,
                heroineIndex: hIdx,
                homeX: fx,
                homeY: fy,
                x: fx,
                y: fy,
                vx: 0,
                vy: 0,
                radius: rad,
                rotation: rot,
                isStarBlock: false,
                isGrabbed: false,
                isMagnetized: false,
                highlightUntil: -10.0
            ))
            idCounter += 1
        }
    }

    // MARK: - 60fps Claw State Machine & Capsule Physics Simulation

    private func updateCraneSimulation(state: AgentStageState, agents: [AgentEntry], time: Double,
                                       working: Bool, demo: Bool, critical: Bool,
                                       release: Bool, reducedMotion: Bool) {
        let dt: Double
        if let prev = lastSimTime {
            dt = min(0.12, max(0.0, time - prev))
        } else {
            dt = 1.0 / 60.0
        }
        lastSimTime = time

        // Update active operator & tool call metadata
        if let wAgent = agents.first(where: { $0.isWorking }) {
            activeOperatorKind = wAgent.kind
            if let proj = wAgent.project, !proj.isEmpty {
                activeProjectName = String(proj.prefix(14))
            }
            if let sig = wAgent.toolSignal {
                activeToolName = String(sig.name.prefix(12)).uppercased()
                activeToolCategory = AgentToolCategory(name: sig.name)
            }
        } else if let anyAgent = agents.first {
            activeOperatorKind = anyAgent.kind
            if let proj = anyAgent.project, !proj.isEmpty {
                activeProjectName = String(proj.prefix(14))
            }
            activeToolCategory = state.lastToolCategory
            activeToolName = String(state.lastToolName.prefix(12)).uppercased()
        } else {
            activeOperatorKind = state.lastPulseKind
            activeToolCategory = state.lastToolCategory
            activeToolName = String(state.lastToolName.prefix(12)).uppercased()
        }

        // Detect new AI tool calls
        var toolJustFired = false
        if lastObservedCalls < 0 {
            lastObservedCalls = state.totalObservedCalls
            lastObservedEnergy = state.energy
        } else if state.totalObservedCalls > lastObservedCalls || state.energy > lastObservedEnergy {
            lastObservedCalls = state.totalObservedCalls
            lastObservedEnergy = state.energy
            lastPulseTriggerTime = time
            buttonPressUntil = time + 0.55
            toolJustFired = true
        }

        let recentPulse = (time - lastPulseTriggerTime) < 1.25
        let isActiveSession = working || demo || critical || release || recentPulse

        phaseElapsed += dt
        let dropChuteX: CGFloat = 524.0
        let gantryRestY: CGFloat = 106.0

        // Trigger immediate descent if a real tool call arrives while patrolling
        if toolJustFired && clawPhase == .patrolAiming {
            selectNextTargetCapsule(state: state, time: time, forceSuccess: true)
            clawPhase = .descending
            phaseElapsed = 0.0
            buttonPressUntil = time + 0.65
        }

        // During `20/20 MAX OVERDRIVE` (`release`), speed up the claw and magnetize 3 capsules at once!
        let speedMult: Double = release ? 2.15 : (critical ? 1.45 : (working ? 1.15 : 0.90))

        switch clawPhase {
        case .patrolAiming:
            prongOpenAngle = lerp(prongOpenAngle, 0.48, CGFloat(min(1.0, dt * 8.0)))
            clawY = lerp(clawY, gantryRestY, CGFloat(min(1.0, dt * 7.0)))

            if isActiveSession {
                if targetCapsuleID == nil {
                    selectNextTargetCapsule(state: state, time: time, forceSuccess: recentPulse || critical || release)
                }
                let moveStep = CGFloat(dt * 320.0 * speedMult)
                if abs(clawX - clawTargetX) > 4.0 {
                    clawX += (clawTargetX > clawX ? 1.0 : -1.0) * min(moveStep, abs(clawTargetX - clawX))
                } else {
                    clawX = clawTargetX
                    let aimWait = release ? 0.18 : (recentPulse ? 0.25 : 0.62)
                    if phaseElapsed >= aimWait {
                        clawPhase = .descending
                        phaseElapsed = 0.0
                        buttonPressUntil = time + 0.55
                    }
                }
            } else {
                // Gentle patrol sweep across the pit when idle, with periodic auto-catch every 2.4s so the arcade cabinet feels alive
                let sweepX = CGFloat(980.0 + sin(time * 0.95) * 310.0)
                clawX = lerp(clawX, sweepX, CGFloat(min(1.0, dt * 3.5)))
                if !reducedMotion && phaseElapsed >= 2.4 {
                    selectNextTargetCapsule(state: state, time: time, forceSuccess: false)
                    clawPhase = .descending
                    phaseElapsed = 0.0
                    buttonPressUntil = time + 0.50
                }
            }

        case .descending:
            // Open prongs wide as the claw drops toward the target capsule
            prongOpenAngle = lerp(prongOpenAngle, 0.54, CGFloat(min(1.0, dt * 10.0)))
            clawX = lerp(clawX, clawTargetX, CGFloat(min(1.0, dt * 12.0)))
            let dropSpeed = CGFloat(dt * 285.0 * speedMult)
            let desiredY = max(160.0, clawTargetY - 26.0)
            if clawY < desiredY - 2.0 {
                clawY = min(desiredY, clawY + dropSpeed)
            } else {
                clawY = desiredY
                clawPhase = .grabbing
                phaseElapsed = 0.0
            }

        case .grabbing:
            // Clamp the 3 mechanical prongs tightly around the capsule
            prongOpenAngle = lerp(prongOpenAngle, 0.08, CGFloat(min(1.0, dt * 14.0)))
            if let tID = targetCapsuleID,
               let idx = capsules.firstIndex(where: { $0.id == tID }) {
                capsules[idx].isGrabbed = true
                capsules[idx].highlightUntil = time + 2.5
                capsules[idx].x = lerp(capsules[idx].x, clawX, CGFloat(min(1.0, dt * 14.0)))
                capsules[idx].y = lerp(capsules[idx].y, clawY + 34.0, CGFloat(min(1.0, dt * 14.0)))
            }

            // If in `20/20 MAX OVERDRIVE`, magnetize 2 extra heroine capsules to fly alongside the claw!
            if release && overdriveCapsuleIDs.isEmpty {
                let extras = capsules
                    .filter { !$0.isGrabbed && $0.id != targetCapsuleID }
                    .sorted { abs($0.x - clawX) < abs($1.x - clawX) }
                    .prefix(2)
                    .map(\.id)
                overdriveCapsuleIDs = Array(extras)
                for eID in overdriveCapsuleIDs {
                    if let eIdx = capsules.firstIndex(where: { $0.id == eID }) {
                        capsules[eIdx].isMagnetized = true
                        capsules[eIdx].highlightUntil = time + 3.0
                    }
                }
            }

            if phaseElapsed >= (release ? 0.22 : 0.38) {
                clawPhase = .lifting
                phaseElapsed = 0.0
                slipTriggeredInLift = false
            }

        case .lifting:
            let liftSpeed = CGFloat(dt * 245.0 * speedMult)
            clawY = max(gantryRestY, clawY - liftSpeed)
            updateGrabbedAndMagnetizedPositions(dt: dt)

            // 15% chance during non-critical normal mode to slip halfway up (`💦 SLIP! ALMOST!`)
            if willSlipThisCycle && !release && !critical && !slipTriggeredInLift && clawY <= 215.0 {
                slipTriggeredInLift = true
                clawPhase = .slipDrop
                phaseElapsed = 0.0
                prongOpenAngle = 0.44
                if let tID = targetCapsuleID,
                   let idx = capsules.firstIndex(where: { $0.id == tID }) {
                    capsules[idx].isGrabbed = false
                    capsules[idx].vy = -35.0
                    capsules[idx].vx = CGFloat((idx % 2 == 0 ? 1 : -1) * 42)
                    let hCard = CrewPassAsset.card(at: capsules[idx].heroineIndex)
                    spawnPopup(x: capsules[idx].x, y: capsules[idx].y - 28,
                               text: "💦 SLIP! ALMOST! [\(hCard.name)] 差一点!", color: popOrange, time: time, duration: 1.15)
                }
                targetCapsuleID = nil
            } else if clawY <= gantryRestY + 2.0 {
                clawY = gantryRestY
                clawPhase = .carryingToChute
                phaseElapsed = 0.0
            }

        case .slipDrop:
            prongOpenAngle = lerp(prongOpenAngle, 0.48, CGFloat(min(1.0, dt * 8.0)))
            clawY = max(gantryRestY, clawY - CGFloat(dt * 220.0))
            if phaseElapsed >= 0.65 {
                clawPhase = .patrolAiming
                phaseElapsed = 0.0
                targetCapsuleID = nil
            }

        case .carryingToChute:
            let carrySpeed = CGFloat(dt * 355.0 * speedMult)
            if abs(clawX - dropChuteX) > 4.0 {
                clawX += (dropChuteX > clawX ? 1.0 : -1.0) * min(carrySpeed, abs(dropChuteX - clawX))
            } else {
                clawX = dropChuteX
                clawPhase = .droppingInChute
                phaseElapsed = 0.0
            }
            updateGrabbedAndMagnetizedPositions(dt: dt)

        case .droppingInChute:
            // Open claw prongs over the left Drop Chute (`x = 524`) so the capsule falls through the laser beams!
            prongOpenAngle = lerp(prongOpenAngle, 0.56, CGFloat(min(1.0, dt * 14.0)))
            if let tID = targetCapsuleID,
               let idx = capsules.firstIndex(where: { $0.id == tID }) {
                capsules[idx].y += CGFloat(dt * 420.0)
                capsules[idx].x = lerp(capsules[idx].x, dropChuteX, CGFloat(min(1.0, dt * 10.0)))

                for (mOffset, eID) in overdriveCapsuleIDs.enumerated() {
                    if let eIdx = capsules.firstIndex(where: { $0.id == eID }) {
                        capsules[eIdx].y += CGFloat(dt * 420.0)
                        let targetX = dropChuteX + CGFloat(mOffset == 0 ? -28 : 28)
                        capsules[eIdx].x = lerp(capsules[eIdx].x, targetX, CGFloat(min(1.0, dt * 10.0)))
                    }
                }

                // When capsule crosses the laser sensor plane (`y >= 292`), trigger the Holographic Card Reveal!
                if capsules[idx].y >= 292.0 {
                    completeCatchInChute(primaryCapsuleIndex: idx, state: state, time: time, release: release)
                }
            } else if phaseElapsed >= 0.45 {
                clawPhase = .patrolAiming
                phaseElapsed = 0.0
            }
        }

        // Pendulum swing physics driven by horizontal claw acceleration
        let clawVx = (clawX - prevClawX) / CGFloat(max(0.004, dt))
        prevClawX = clawX
        if reducedMotion {
            swingAngle = 0
            swingVelocity = 0
        } else {
            let targetTilt = max(-0.28, min(0.28, -clawVx * 0.00075))
            let springForce = (targetTilt - swingAngle) * 28.0 - swingVelocity * 6.2
            swingVelocity += springForce * CGFloat(dt)
            swingAngle = max(-0.32, min(0.32, swingAngle + swingVelocity * CGFloat(dt)))
        }

        // Update free-falling / settling capsules in the pit
        for i in capsules.indices {
            if !capsules[i].isGrabbed && !capsules[i].isMagnetized {
                if abs(capsules[i].x - capsules[i].homeX) > 1.0 || abs(capsules[i].y - capsules[i].homeY) > 1.0 || abs(capsules[i].vy) > 1.0 {
                    capsules[i].vy += CGFloat(dt * 560.0)
                    capsules[i].x += capsules[i].vx * CGFloat(dt)
                    capsules[i].y += capsules[i].vy * CGFloat(dt)
                    if capsules[i].y >= capsules[i].homeY {
                        capsules[i].y = capsules[i].homeY
                        if abs(capsules[i].vy) > 45.0 {
                            capsules[i].vy = -capsules[i].vy * 0.38
                        } else {
                            capsules[i].vy = 0
                        }
                        capsules[i].vx *= 0.65
                        capsules[i].x = lerp(capsules[i].x, capsules[i].homeX, CGFloat(min(1.0, dt * 6.0)))
                    }
                }
            }
        }

        // Expire old popups
        popups.removeAll { time - $0.spawnTime > $0.duration }
    }

    private func updateGrabbedAndMagnetizedPositions(dt: Double) {
        let swingOffsetX = sin(swingAngle) * 34.0
        let swingOffsetY = cos(swingAngle) * 34.0
        if let tID = targetCapsuleID,
           let idx = capsules.firstIndex(where: { $0.id == tID }) {
            capsules[idx].x = clawX + swingOffsetX
            capsules[idx].y = clawY + swingOffsetY
        }
        for (mIdx, eID) in overdriveCapsuleIDs.enumerated() {
            if let eIdx = capsules.firstIndex(where: { $0.id == eID }) {
                let side: CGFloat = (mIdx == 0) ? -54.0 : 54.0
                capsules[eIdx].x = lerp(capsules[eIdx].x, clawX + side + swingOffsetX * 0.8, CGFloat(min(1.0, dt * 11.0)))
                capsules[eIdx].y = lerp(capsules[eIdx].y, clawY + swingOffsetY + 14.0, CGFloat(min(1.0, dt * 11.0)))
            }
        }
    }

    private func selectNextTargetCapsule(state: AgentStageState, time: Double, forceSuccess: Bool) {
        let preferredHeroineIdx = resolveTargetHeroineIndex(state: state, time: time)
        let candidates = capsules.filter { !$0.isGrabbed && !$0.isMagnetized }
        guard !candidates.isEmpty else {
            return
        }

        // Prefer a capsule matching the active heroine, cycling between front and back rows
        let chosen: PitCapsule
        let matching = candidates.filter { $0.heroineIndex == preferredHeroineIdx }
        if let pick = matching.randomElement() ?? candidates.randomElement() {
            chosen = pick
        } else {
            chosen = candidates[0]
        }

        targetCapsuleID = chosen.id
        clawTargetX = chosen.homeX
        clawTargetY = chosen.homeY
        // 85% success rate during normal mode (15% slip chance), 100% on tool pulse / critical / eruption!
        if forceSuccess || state.phase == .erupting || state.phase == .critical {
            willSlipThisCycle = false
        } else {
            let roll = (state.totalObservedCalls + Int(time * 7.0) + chosen.id) % 20
            willSlipThisCycle = (roll == 3 || roll == 11 || roll == 18)
        }
    }

    private func completeCatchInChute(primaryCapsuleIndex idx: Int, state: AgentStageState, time: Double, release: Bool) {
        let hIdx = capsules[idx].heroineIndex % 9
        let card = CrewPassAsset.card(at: hIdx)
        heroineCatchCounts[hIdx] += 1
        heroineLastCaughtAt[hIdx] = time
        lastCaughtHeroineIndex = hIdx
        comboStreak += 1

        var extraHeroines: [Int] = []
        for eID in overdriveCapsuleIDs {
            if let eIdx = capsules.firstIndex(where: { $0.id == eID }) {
                let eh = capsules[eIdx].heroineIndex % 9
                heroineCatchCounts[eh] += 1
                heroineLastCaughtAt[eh] = time
                extraHeroines.append(eh)
                // Respawn the magnetized capsule cleanly back in the pit
                capsules[eIdx].isMagnetized = false
                capsules[eIdx].x = capsules[eIdx].homeX
                capsules[eIdx].y = capsules[eIdx].homeY - 24.0
                capsules[eIdx].vy = 40.0
                capsules[eIdx].heroineIndex = (capsules[eIdx].heroineIndex + 3) % 9
            }
        }
        overdriveCapsuleIDs.removeAll()

        let bonus = release ? 1500 : (capsules[idx].isStarBlock ? 800 : 500)
        totalCraneScore += bonus

        activeReveal = ChuteReveal(
            heroineIndex: hIdx,
            bonusScore: bonus,
            spawnTime: time,
            duration: 3.2,
            isOverdriveTriple: !extraHeroines.isEmpty,
            extraIndices: extraHeroines
        )

        let bannerText = !extraHeroines.isEmpty
            ? "⚡ OVERDRIVE 3X GOTCHA! [\(card.name)] +\(bonus)!"
            : "🎉 GOTCHA! 捕获 [\(card.name) \(card.code)] +\(bonus)!"
        spawnPopup(x: 528, y: 248, text: bannerText, color: popYellow, time: time, duration: 1.45)

        // Respawn the caught capsule cleanly in the pit with the next heroine in rotation so all 9 stay stocked
        capsules[idx].isGrabbed = false
        capsules[idx].x = capsules[idx].homeX
        capsules[idx].y = capsules[idx].homeY - 22.0
        capsules[idx].vx = 0
        capsules[idx].vy = 35.0

        targetCapsuleID = nil
        clawPhase = .patrolAiming
        phaseElapsed = 0.0
    }

    private func spawnPopup(x: CGFloat, y: CGFloat, text: String, color: CGColor, time: Double, duration: Double) {
        popups.append(CranePopup(
            id: nextPopupID,
            x: x,
            y: y,
            text: text,
            color: color,
            spawnTime: time,
            duration: duration
        ))
        nextPopupID += 1
        if popups.count > 8 {
            popups.removeFirst(popups.count - 8)
        }
    }

    private func resolveTargetHeroineIndex(state: AgentStageState, time: Double) -> Int {
        if let tID = targetCapsuleID,
           let cap = capsules.first(where: { $0.id == tID }) {
            return cap.heroineIndex % 9
        }
        if state.energy > 0 || state.phase == .erupting {
            return (state.stopCardIndices[0] + state.totalObservedCalls) % 9
        }
        return (Int(time / 3.2) + state.totalObservedCalls) % 9
    }

    // MARK: - 1. Cel-Shaded Cabinet Backdrop (`ClawCraneAsset.cabinetBackdrop` + procedural fallback)

    private func drawCabinetBackdrop(_ ctx: CGContext, time: Double, release: Bool,
                                     critical: Bool, reducedMotion: Bool) {
        if let bgImg = ClawCraneAsset.cabinetBackdrop {
            drawCGImage(ctx, bgImg, in: CGRect(x: 0, y: 0, width: 1920, height: 480))
            // Darken slightly so the 9 real heroine portraits, capsules, and neon HUD pop with maximum contrast
            fill(ctx, CGRect(x: 0, y: 0, width: 1920, height: 480), radius: 0,
                 color: inkBlack.copy(alpha: 0.34)!)
        } else {
            gradient(ctx, CGRect(x: 0, y: 0, width: 1920, height: 480), colors: [bgMid, bgDeep])
        }

        // Subtle radial arcade spotlight rays behind the center glass pit
        let center = CGPoint(x: 958, y: 220)
        for i in 0..<28 {
            let a = Double(i) * .pi * 2.0 / 28.0 + (reducedMotion ? 0.0 : time * 0.08)
            let p1 = CGPoint(x: center.x + CGFloat(cos(a)) * 120, y: center.y + CGFloat(sin(a)) * 120)
            let p2 = CGPoint(x: center.x + CGFloat(cos(a + 0.028)) * 780, y: center.y + CGFloat(sin(a + 0.028)) * 420)
            let p3 = CGPoint(x: center.x + CGFloat(cos(a - 0.028)) * 780, y: center.y + CGFloat(sin(a - 0.028)) * 420)
            let wedge = CGMutablePath()
            wedge.addLines(between: [p1, p2, p3])
            wedge.closeSubpath()
            let rayCol = (i % 2 == 0 ? popPink : popCyan).copy(alpha: release ? 0.09 : 0.045)!
            ctx.setFillColor(rayCol)
            ctx.addPath(wedge)
            ctx.fillPath()
        }

        // Outer heavy brass & neon arcade cabinet border frame
        stroke(ctx, CGRect(x: 6, y: 6, width: 1908, height: 468), radius: 14, color: inkBlack, width: 5.0)
        stroke(ctx, CGRect(x: 9, y: 9, width: 1902, height: 462), radius: 12,
               color: release ? popYellow : brassGold, width: 2.5)
    }

    // MARK: - 2. Left Panel (`x: 18..430, y: 14..466`): 9-Heroine Collection Matrix & Illuminated DROP CHUTE

    private func drawLeftCollectionAndDropChute(_ ctx: CGContext, state: AgentStageState, time: Double,
                                                release: Bool, reducedMotion: Bool) {
        let leftPanelRect = CGRect(x: 18, y: 14, width: 412, height: 452)
        fill(ctx, leftPanelRect, radius: 12, color: panelDark)
        stroke(ctx, leftPanelRect, radius: 12, color: inkBlack, width: 4.0)
        stroke(ctx, leftPanelRect.insetBy(dx: 2.5, dy: 2.5), radius: 10, color: brassGold, width: 2.0)

        let collectedUnique = heroineCatchCounts.filter { $0 > 0 }.count
        chamferPlaque(ctx, CGRect(x: 26, y: 20, width: 396, height: 28),
                      text: "🏆 9-HEROINE PRIZE MATRIX · 九娘图鉴 (\(collectedUnique)/9)",
                      fillCol: release ? popYellow : inkBlack,
                      borderCol: popPink,
                      textCol: release ? inkBlack : popYellow,
                      size: 11.5)

        // Top-left (`x: 26..422, y: 54..268`): 3×3 Grid of all 9 `CrewPassAsset.cards` heroines!
        let gridX0: CGFloat = 28.0
        let gridY0: CGFloat = 54.0
        let cellW: CGFloat = 126.0
        let cellH: CGFloat = 67.0
        let gapX: CGFloat = 7.0
        let gapY: CGFloat = 6.0

        let targetIdx = resolveTargetHeroineIndex(state: state, time: time)

        for i in 0..<9 {
            let row = i / 3
            let col = i % 3
            let cx = gridX0 + CGFloat(col) * (cellW + gapX)
            let cy = gridY0 + CGFloat(row) * (cellH + gapY)
            let cellRect = CGRect(x: cx, y: cy, width: cellW, height: cellH)

            let card = CrewPassAsset.card(at: i)
            let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
            let count = heroineCatchCounts[i]
            let isCaught = count > 0
            let isJustCaught = (time - heroineLastCaughtAt[i]) < 3.0
            let isTargeted = (i == targetIdx)

            // Cell background & glowing border
            fill(ctx, cellRect, radius: 8,
                 color: isJustCaught ? popYellow.copy(alpha: 0.25)! : inkBlack.copy(alpha: 0.90)!)

            let borderCol: CGColor
            let borderWidth: CGFloat
            if isJustCaught {
                borderCol = popYellow
                borderWidth = 3.0
            } else if isTargeted {
                borderCol = popCyan
                borderWidth = 2.4
            } else if isCaught {
                borderCol = brandCol
                borderWidth = 2.0
            } else {
                borderCol = brandCol.copy(alpha: 0.45)!
                borderWidth = 1.4
            }
            stroke(ctx, cellRect, radius: 8, color: borderCol, width: borderWidth)

            // Crisp heroine portrait thumbnail (`CrewPassAsset.card(at: i).image`)
            let thumbRect = CGRect(x: cx + 5, y: cy + 5, width: 46, height: cellH - 10)
            ctx.saveGState()
            ctx.addPath(CGPath(roundedRect: thumbRect, cornerWidth: 5, cornerHeight: 5, transform: nil))
            ctx.clip()
            drawCGImage(ctx, card.image, in: thumbRect)
            ctx.restoreGState()
            stroke(ctx, thumbRect, radius: 5, color: isCaught ? popYellow : brandCol, width: 1.5)

            // Heroine number + code (`1·GM`) & Chinese name (`双子猫娘`)
            let codeLabel = "\(i + 1)·\(card.code)"
            Draw.text(ctx, codeLabel, x: Int(cx + 56), y: Int(cy + 7),
                      font: .monospacedSystemFont(ofSize: 10.5, weight: .bold),
                      color: isTargeted ? popCyan : brandCol)
            Draw.text(ctx, card.name, x: Int(cx + 56), y: Int(cy + 23),
                      font: .systemFont(ofSize: 11.0, weight: .bold),
                      color: comicWhite)

            // Catch counter badge (`×2`, `NEW!`, or `LOCKED`)
            let badgeRect = CGRect(x: cx + 56, y: cy + 43, width: 64, height: 18)
            if isJustCaught {
                fill(ctx, badgeRect, radius: 4, color: popYellow)
                Draw.centeredText(ctx, "NEW! ×\(count)", cx: Int(badgeRect.midX), y: Int(badgeRect.minY + 2),
                                  font: .monospacedSystemFont(ofSize: 9.5, weight: .bold), color: inkBlack)
            } else if isCaught {
                fill(ctx, badgeRect, radius: 4, color: brandCol.copy(alpha: 0.28)!)
                stroke(ctx, badgeRect, radius: 4, color: popYellow, width: 1.2)
                Draw.centeredText(ctx, "GOT ×\(count)", cx: Int(badgeRect.midX), y: Int(badgeRect.minY + 2),
                                  font: .monospacedSystemFont(ofSize: 9.5, weight: .bold), color: popYellow)
            } else {
                fill(ctx, badgeRect, radius: 4, color: gunmetalHi)
                Draw.centeredText(ctx, isTargeted ? "🎯 AIM" : "×0 待抓", cx: Int(badgeRect.midX), y: Int(badgeRect.minY + 2),
                                  font: .monospacedSystemFont(ofSize: 9.5, weight: .bold),
                                  color: isTargeted ? popCyan : Color.textS)
            }
        }

        // Bottom-left (`x: 28..420, y: 274..458`): Illuminated Brass & Neon-Magenta `DROP CHUTE · 出奖口`
        drawLeftDropChutePrizeBin(ctx, time: time, release: release, reducedMotion: reducedMotion)
    }

    private func drawLeftDropChutePrizeBin(_ ctx: CGContext, time: Double, release: Bool, reducedMotion: Bool) {
        let chuteRect = CGRect(x: 28, y: 274, width: 392, height: 184)
        fill(ctx, chuteRect, radius: 10, color: inkBlack)
        stroke(ctx, chuteRect, radius: 10, color: brassGold, width: 3.0)
        stroke(ctx, chuteRect.insetBy(dx: 3, dy: 3), radius: 8, color: popPink, width: 1.8)

        // Recessed chute interior cavity gradient
        let cavityRect = chuteRect.insetBy(dx: 8, dy: 8)
        gradient(ctx, cavityRect, colors: [
            CGColor(red: 0.14, green: 0.04, blue: 0.22, alpha: 1),
            CGColor(red: 0.03, green: 0.02, blue: 0.06, alpha: 1)
        ])

        // Laser sensor beams across the chute mouth (`y: 306..328`)
        let revealAge = activeReveal.map { time - $0.spawnTime } ?? 99.0
        let laserFlash = revealAge < 0.85 || release
        let laserAlpha: CGFloat = laserFlash ? 0.95 : CGFloat(0.45 + 0.25 * sin(time * 8.0))
        let laserCol = laserFlash ? popYellow : popPink
        for ly in [CGFloat(308.0), CGFloat(320.0), CGFloat(332.0)] {
            line(ctx, cavityRect.minX + 6, ly, cavityRect.maxX - 6, ly, laserCol.copy(alpha: laserAlpha)!, laserFlash ? 2.6 : 1.5)
            circle(ctx, CGPoint(x: cavityRect.minX + 6, y: ly), 3.5, laserCol)
            circle(ctx, CGPoint(x: cavityRect.maxX - 6, y: ly), 3.5, laserCol)
        }

        // Determine which heroine card to showcase in the Drop Chute (`activeReveal` or `lastCaughtHeroineIndex`)
        let showIdx = activeReveal?.heroineIndex ?? lastCaughtHeroineIndex
        let showCard = CrewPassAsset.card(at: showIdx)
        let showBrand = CGColor(red: showCard.brandColor.r, green: showCard.brandColor.g, blue: showCard.brandColor.b, alpha: 1)
        let isPopping = revealAge < 2.8

        // Gold / rainbow burst rays behind the popped capsule inside the chute
        let burstCenter = CGPoint(x: 132, y: 382)
        if isPopping || release {
            let rayCount = 14
            for r in 0..<rayCount {
                let ang = Double(r) * .pi * 2.0 / Double(rayCount) + (reducedMotion ? 0 : time * 2.6)
                let rLen: CGFloat = isPopping ? 78.0 : 58.0
                let rx = burstCenter.x + CGFloat(cos(ang)) * rLen
                let ry = burstCenter.y + CGFloat(sin(ang)) * rLen * 0.72
                let rCol = (r % 2 == 0) ? popYellow : showBrand
                line(ctx, burstCenter.x, burstCenter.y, rx, ry, rCol.copy(alpha: 0.65)!, 3.0)
            }
        }

        // Split-open Gacha Capsule shell halves at the bottom of the chute (`burstCenter`)
        let leftShell = CGRect(x: burstCenter.x - 54, y: burstCenter.y + 12, width: 38, height: 26)
        let rightShell = CGRect(x: burstCenter.x + 16, y: burstCenter.y + 12, width: 38, height: 26)
        fill(ctx, leftShell, radius: 12, color: showBrand.copy(alpha: 0.70)!)
        stroke(ctx, leftShell, radius: 12, color: comicWhite, width: 1.8)
        fill(ctx, rightShell, radius: 12, color: popCyan.copy(alpha: 0.65)!)
        stroke(ctx, rightShell, radius: 12, color: comicWhite, width: 1.8)

        // Rising Holographic `CrewPassAsset.Card` out of the popped capsule!
        let riseOffset: CGFloat = isPopping ? CGFloat(min(1.0, revealAge / 0.35)) * -8.0 : 0.0
        let holoCardRect = CGRect(x: 84, y: 318 + riseOffset, width: 96, height: 118)
        drawHolographicHeroineCard(ctx, card: showCard, index: showIdx, in: holoCardRect,
                                   glowColor: isPopping ? popYellow : showBrand, time: time)

        // If Overdrive Triple Catch occurred, fan out the 2 extra caught heroine cards alongside!
        if let rev = activeReveal, rev.isOverdriveTriple, rev.extraIndices.count >= 2 {
            for (k, exIdx) in rev.extraIndices.prefix(2).enumerated() {
                let exCard = CrewPassAsset.card(at: exIdx)
                let exRect = CGRect(x: 42 + CGFloat(k) * 94, y: 334, width: 68, height: 86)
                drawHolographicHeroineCard(ctx, card: exCard, index: exIdx, in: exRect, glowColor: popCyan, time: time)
            }
        }

        // Right side of the Drop Chute (`x: 194..408`): Prize Reveal Info & Score Banner
        let infoX: CGFloat = 192.0
        Draw.text(ctx, isPopping ? "🎉 PRIZE POPPED OPEN!" : "📦 LAST CAUGHT PRIZE",
                  x: Int(infoX), y: 316,
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .bold),
                  color: isPopping ? popYellow : popCyan)

        Draw.text(ctx, "[\(showIdx + 1)·\(showCard.code)] \(showCard.name)",
                  x: Int(infoX), y: 338,
                  font: .systemFont(ofSize: 15.0, weight: .bold),
                  color: comicWhite)

        let bonusVal = activeReveal?.bonusScore ?? 500
        chamferPlaque(ctx, CGRect(x: infoX, y: 366, width: 214, height: 28),
                      text: "🎉 GOTCHA! 捕获 [\(showCard.name)] +\(bonusVal)!",
                      fillCol: isPopping ? popYellow : inkBlack,
                      borderCol: showBrand,
                      textCol: isPopping ? inkBlack : popYellow,
                      size: 10.5)

        chamferPlaque(ctx, CGRect(x: infoX, y: 402, width: 214, height: 26),
                      text: "SCORE: \(totalCraneScore) PTS · STREAK ×\(comboStreak)",
                      fillCol: inkBlack,
                      borderCol: popCyan,
                      textCol: popCyan,
                      size: 10.5)

        // Top header plaque for the Drop Chute
        chamferPlaque(ctx, CGRect(x: 36, y: 278, width: 376, height: 24),
                      text: laserFlash ? "🚨 LASER SENSOR TRIGGERED · 出奖口爆闪开盒!" : "📥 DROP CHUTE · 激光感应出奖口 (LASER ARMED)",
                      fillCol: laserFlash ? popPink : inkBlack,
                      borderCol: laserFlash ? popYellow : popPink,
                      textCol: comicWhite,
                      size: 10.5)
    }

    // MARK: - 3. Center Glass UFO Catcher Pit (`x: 446..1470, y: 14..466`)

    private func drawCenterUFOCatcherPit(_ ctx: CGContext, state: AgentStageState, agents: [AgentEntry],
                                         time: Double, working: Bool, critical: Bool,
                                         release: Bool, cooling: Bool, reducedMotion: Bool) {
        let pitRect = CGRect(x: 446, y: 14, width: 1024, height: 452)

        // Glass display case frame & dark arcade pit floor
        fill(ctx, pitRect, radius: 14, color: inkBlack.copy(alpha: 0.58)!)
        stroke(ctx, pitRect, radius: 14, color: inkBlack, width: 5.0)
        stroke(ctx, pitRect.insetBy(dx: 3, dy: 3), radius: 12,
               color: release ? popYellow : popCyan, width: 2.5)

        // Pit Floor Perspective Grid (`y: 325..458`)
        let floorRect = CGRect(x: 454, y: 325, width: 1008, height: 134)
        gradient(ctx, floorRect, colors: [
            CGColor(red: 0.08, green: 0.04, blue: 0.16, alpha: 0.90),
            CGColor(red: 0.03, green: 0.02, blue: 0.07, alpha: 0.96)
        ])
        line(ctx, 454, 325, 1462, 325, popPink.copy(alpha: 0.55)!, 2.0)

        // Internal Drop Chute Partition inside the left end of the glass pit (`x: 456..592, y: 278..456`)
        drawInternalPitChuteMouth(ctx, time: time, release: release)

        // Overhead Steel Gantry Rail (`x: 456..1458, y: 30..64`)
        drawOverheadGantryRail(ctx, time: time, release: release)

        // Draw ungrabbed capsules sorted back-to-front by `homeY` for a lush 3D overlapping heap, then airborne capsules!
        let ungrabbedHeap = capsules
            .filter { !$0.isGrabbed && !$0.isMagnetized }
            .sorted { $0.homeY < $1.homeY }
        let airborneCapsules = capsules.filter { $0.isGrabbed || $0.isMagnetized }

        for cap in ungrabbedHeap {
            drawTranslucentHeroineCapsule(ctx, capsule: cap, time: time, isTargeted: cap.id == targetCapsuleID)
        }

        // Aiming laser reticle from the claw down into the pit when patrolling/descending
        if clawPhase == .patrolAiming || clawPhase == .descending {
            let laserX = clawX
            line(ctx, laserX, clawY + 28, laserX, 432, popCyan.copy(alpha: 0.40)!, 1.8)
            ring(ctx, CGPoint(x: laserX, y: clawTargetY), 46.0, popCyan.copy(alpha: 0.65)!, 2.2)
        }

        // Draw the high-detail `ClawCraneAsset.mechanicalClawSprite` & airborne capsules held inside its glowing pincers!
        drawMechanicalClawAssembly(ctx, airborneCapsules: airborneCapsules, time: time, release: release, critical: critical)

        // Foreground Glass Specular Diagonal Reflection & Top Marquee Banner
        drawPitGlassHighlightsAndMarquee(ctx, state: state, time: time,
                                         working: working, critical: critical,
                                         release: release, cooling: cooling)
    }

    private func drawInternalPitChuteMouth(_ ctx: CGContext, time: Double, release: Bool) {
        let mouthRect = CGRect(x: 458, y: 282, width: 132, height: 174)
        fill(ctx, mouthRect, radius: 8, color: inkBlack.copy(alpha: 0.92)!)
        stroke(ctx, mouthRect, radius: 8, color: brassGold, width: 3.0)
        stroke(ctx, mouthRect.insetBy(dx: 3, dy: 3), radius: 6, color: popPink, width: 1.8)

        // Glowing downward guide arrows inside the chute mouth
        let pulse = CGFloat(0.5 + 0.5 * sin(time * 7.0))
        for k in 0..<3 {
            let ay = CGFloat(312 + k * 34) + pulse * 6.0
            line(ctx, 496, ay - 8, 524, ay + 6, popPink.copy(alpha: 0.85)!, 2.8)
            line(ctx, 552, ay - 8, 524, ay + 6, popPink.copy(alpha: 0.85)!, 2.8)
        }
        Draw.centeredText(ctx, "DROP HERE", cx: 524, y: 290,
                          font: .monospacedSystemFont(ofSize: 10.5, weight: .bold), color: popYellow)
        Draw.centeredText(ctx, "⬇ 出奖通道 ⬇", cx: 524, y: 432,
                          font: .systemFont(ofSize: 11.0, weight: .bold), color: popCyan)
    }

    private func drawOverheadGantryRail(_ ctx: CGContext, time: Double, release: Bool) {
        let railRect = CGRect(x: 456, y: 34, width: 1004, height: 26)
        gradient(ctx, railRect, colors: [gunmetalHi, gunmetalLo])
        stroke(ctx, railRect, radius: 5, color: brassGold, width: 2.2)

        // Industrial truss cross-braces & neon LED strip along the rail
        var rx: CGFloat = 468.0
        while rx < 1445.0 {
            line(ctx, rx, 36, rx + 18, 58, brassDark, 2.0)
            line(ctx, rx + 18, 36, rx, 58, brassDark, 2.0)
            circle(ctx, CGPoint(x: rx + 9, y: 47), 2.2, release ? popYellow : popCyan)
            rx += 36.0
        }

        // Moving Motorized Gantry Carriage Dock (`clawX`)
        let dockRect = CGRect(x: clawX - 52, y: 30, width: 104, height: 32)
        fill(ctx, dockRect, radius: 6, color: inkBlack)
        gradient(ctx, dockRect.insetBy(dx: 2, dy: 2), colors: [brassRim, brassGold, brassDark])
        stroke(ctx, dockRect, radius: 6, color: inkBlack, width: 2.8)
        circle(ctx, CGPoint(x: clawX - 36, y: 46), 4.0, popCyan)
        circle(ctx, CGPoint(x: clawX + 36, y: 46), 4.0, popCyan)
    }

    /**
     * Draws the cel-shaded 24K Gold-Brass & Neon-Cyan Mechanical Claw (`ClawCraneAsset.mechanicalClawSprite`)
     * tilting with `swingAngle`, plus coiled power cables, animated glowing energy pincers, and any grabbed capsules.
     */
    private func drawMechanicalClawAssembly(_ ctx: CGContext, airborneCapsules: [PitCapsule],
                                            time: Double, release: Bool, critical: Bool) {
        let anchorPt = CGPoint(x: clawX, y: 58.0)

        // Glowing coiled power cable + steel hoist wire from gantry rail (`y=58`) down to claw carriage (`clawX, clawY - 46`)
        let cableEndY = max(68.0, clawY - 42.0)
        let cableLen = max(10.0, cableEndY - anchorPt.y)
        let coils = max(4, Int(cableLen / 15.0))
        let coilPath = CGMutablePath()
        coilPath.move(to: anchorPt)
        for c in 1...coils {
            let u = CGFloat(c) / CGFloat(coils)
            let cy = anchorPt.y + cableLen * u
            let side: CGFloat = (c % 2 == 0 ? 12.0 : -12.0)
            let cx = clawX + sin(swingAngle) * (cableLen * u * 0.25) + side
            coilPath.addLine(to: CGPoint(x: cx, y: cy))
        }
        ctx.setStrokeColor((release ? popYellow : popPink).copy(alpha: 0.88)!)
        ctx.setLineWidth(3.4)
        ctx.addPath(coilPath)
        ctx.strokePath()

        // Twin heavy hydraulic hoist rods + center steel tension cable
        line(ctx, anchorPt.x - 16, anchorPt.y, clawX - 16, cableEndY + 8, brassGold, 3.2)
        line(ctx, anchorPt.x + 16, anchorPt.y, clawX + 16, cableEndY + 8, brassGold, 3.2)
        line(ctx, anchorPt.x, anchorPt.y, clawX, cableEndY + 8, comicWhite, 2.4)

        let hubColor = release ? popYellow : (critical ? popPink : popCyan)
        let isClamping = (clawPhase == .grabbing || clawPhase == .lifting || clawPhase == .carryingToChute)

        // 1. Draw the high-detail `ClawCraneAsset.mechanicalClawSprite` tilting around `(clawX, clawY)` by `swingAngle`
        ctx.saveGState()
        ctx.translateBy(x: clawX, y: clawY)
        ctx.rotate(by: swingAngle)

        if let clawImg = ClawCraneAsset.mechanicalClawSprite {
            // Dynamically breathe horizontal width slightly with `prongOpenAngle` so the 3 cel-shaded prongs visibly open & clamp!
            let spreadScaleX: CGFloat = 0.90 + prongOpenAngle * 0.28
            let spriteW: CGFloat = 216.0 * spreadScaleX
            let spriteH: CGFloat = 188.0
            let spriteRect = CGRect(x: -spriteW * 0.5, y: -92.0, width: spriteW, height: spriteH)
            drawCGImage(ctx, clawImg, in: spriteRect)

            // Pulsing hexagonal energy core glow over the claw hub (`y: -14`)
            let corePulse = CGFloat(0.55 + 0.45 * sin(time * 9.0))
            circle(ctx, CGPoint(x: 0, y: -14), 16.0 + corePulse * 4.0, hubColor.copy(alpha: 0.32)!)
            ring(ctx, CGPoint(x: 0, y: -14), 18.0, hubColor.copy(alpha: 0.85)!, 2.2)

            // Animated glowing energy pincers & plasma grip arcs between the 3 claw tips when grabbing/carrying!
            let tipSpreadX: CGFloat = 54.0 * spreadScaleX
            let tipY: CGFloat = 82.0
            let leftTip = CGPoint(x: -tipSpreadX, y: tipY)
            let rightTip = CGPoint(x: tipSpreadX, y: tipY)
            let centerTip = CGPoint(x: 0, y: tipY + 4.0)

            circle(ctx, leftTip, isClamping ? 6.5 : 4.5, hubColor.copy(alpha: 0.85)!)
            circle(ctx, rightTip, isClamping ? 6.5 : 4.5, hubColor.copy(alpha: 0.85)!)
            circle(ctx, centerTip, isClamping ? 6.5 : 4.5, popYellow.copy(alpha: 0.85)!)

            if isClamping || release {
                // Curved neon energy field cradling the capsule between the left & right pincers
                let gripArc = CGMutablePath()
                gripArc.move(to: leftTip)
                gripArc.addQuadCurve(to: rightTip, control: CGPoint(x: 0, y: tipY + 26.0))
                ctx.setStrokeColor((release ? popYellow : popCyan).copy(alpha: 0.80)!)
                ctx.setLineWidth(3.0)
                ctx.addPath(gripArc)
                ctx.strokePath()
            }
        } else {
            // Fallback procedural claw if asset fails to decode
            let spread = prongOpenAngle
            drawClawProng(ctx, side: -1.0, openAngle: spread, glowCol: hubColor)
            drawClawProng(ctx, side: 1.0, openAngle: spread, glowCol: hubColor)
        }
        ctx.restoreGState()

        // 2. Draw airborne (grabbed / magnetized) heroine capsules held right inside the claw's glowing pincer cavity!
        for cap in airborneCapsules {
            if cap.isMagnetized || release {
                drawLightningArc(ctx, from: CGPoint(x: clawX, y: clawY - 8),
                                 to: CGPoint(x: cap.x, y: cap.y),
                                 color: popYellow, time: time)
            }
            drawTranslucentHeroineCapsule(ctx, capsule: cap, time: time, isTargeted: true)
        }

        // 3. Forefront energy clamp ring when holding a capsule
        if isClamping, let grabbedCap = airborneCapsules.first(where: { $0.isGrabbed }) {
            ring(ctx, CGPoint(x: grabbedCap.x, y: grabbedCap.y), grabbedCap.radius + 3.5,
                 (release ? popYellow : popCyan).copy(alpha: 0.75)!, 2.4)
        }
    }

    private func drawClawProng(_ ctx: CGContext, side: CGFloat, openAngle: CGFloat, glowCol: CGColor) {
        let shoulder = CGPoint(x: side * 15.0, y: 8.0)
        let elbowAngle = side * (0.42 + openAngle * 0.85)
        let upperLen: CGFloat = 32.0
        let elbow = CGPoint(
            x: shoulder.x + sin(elbowAngle) * upperLen,
            y: shoulder.y + cos(elbowAngle) * upperLen
        )
        // Lower claw finger curves inward toward the capsule
        let tipAngle = side * (-0.34 + openAngle * 0.95)
        let lowerLen: CGFloat = 34.0
        let tip = CGPoint(
            x: elbow.x + sin(tipAngle) * lowerLen,
            y: elbow.y + cos(tipAngle) * lowerLen
        )

        // Outer black cel-shaded ink outline
        line(ctx, shoulder.x, shoulder.y, elbow.x, elbow.y, inkBlack, 9.5)
        line(ctx, elbow.x, elbow.y, tip.x, tip.y, inkBlack, 8.5)

        // 24K Gold-Brass & Neon-Cyan metallic arm segments
        line(ctx, shoulder.x, shoulder.y, elbow.x, elbow.y, brassGold, 5.5)
        line(ctx, elbow.x, elbow.y, tip.x, tip.y, glowCol, 4.5)

        // Joint rivets & glowing rubberized gripper pad at the tip
        circle(ctx, shoulder, 4.5, brassRim)
        ring(ctx, shoulder, 4.5, inkBlack, 1.8)
        circle(ctx, elbow, 5.5, brassGold)
        ring(ctx, elbow, 5.5, inkBlack, 2.0)
        circle(ctx, tip, 5.0, popYellow)
        ring(ctx, tip, 5.0, inkBlack, 1.8)
    }

    /**
     * Draws a physical translucent glossy Gacha Capsule (or Golden Star Block) containing the real
     * cropped portrait of one of the 9 `CrewPassAsset.cards` heroines!
     */
    private func drawTranslucentHeroineCapsule(_ ctx: CGContext, capsule: PitCapsule, time: Double, isTargeted: Bool) {
        let card = CrewPassAsset.card(at: capsule.heroineIndex)
        let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
        let r = capsule.radius
        let center = CGPoint(x: capsule.x, y: capsule.y)
        let isHighlighted = isTargeted || capsule.isGrabbed || capsule.isMagnetized || (time < capsule.highlightUntil)

        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: capsule.rotation)

        // Drop shadow on the pit floor
        circle(ctx, CGPoint(x: 3, y: 5), r + 1.5, inkBlack.copy(alpha: 0.65)!)

        if capsule.isStarBlock {
            // Golden Star Block Prize Box (`radius * 1.9` square with beveled gold frame & real heroine portrait)
            let boxRect = CGRect(x: -r, y: -r, width: r * 2.0, height: r * 2.0)
            fill(ctx, boxRect, radius: 10, color: brassGold)
            stroke(ctx, boxRect, radius: 10, color: inkBlack, width: 3.5)
            stroke(ctx, boxRect.insetBy(dx: 3, dy: 3), radius: 8, color: popYellow, width: 2.0)

            let portRect = boxRect.insetBy(dx: 7, dy: 7)
            ctx.saveGState()
            ctx.addPath(CGPath(roundedRect: portRect, cornerWidth: 6, cornerHeight: 6, transform: nil))
            ctx.clip()
            drawCGImage(ctx, card.image, in: portRect)
            ctx.restoreGState()
        } else {
            // 3D Translucent Glossy Gacha Capsule Sphere:
            // 1) Deep inner backing + brand-colored lower hemisphere glow
            circle(ctx, .zero, r * 0.96, inkBlack.copy(alpha: 0.90)!)
            circle(ctx, .zero, r * 0.92, brandCol.copy(alpha: 0.24)!)

            // 2) Real `CrewPassAsset.card(at: capsule.heroineIndex).image` portrait clearly visible inside the capsule
            //    with NO horizontal black bar cutting across the heroine's face!
            let portraitR = r * 0.86
            let portraitRect = CGRect(x: -portraitR, y: -portraitR - 3, width: portraitR * 2.0, height: portraitR * 2.15)
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: -portraitR, y: -portraitR, width: portraitR * 2.0, height: portraitR * 2.0))
            ctx.clip()
            drawCGImage(ctx, card.image, in: portraitRect)
            ctx.restoreGState()

            // 3) Composite the high-detail `ClawCraneAsset.glassCapsuleOverlay` 3D glass dome & lower metallic cradle on top!
            if let glassDome = ClawCraneAsset.glassCapsuleOverlay {
                let domeRect = CGRect(x: -r * 1.03, y: -r * 1.03, width: r * 2.06, height: r * 2.06)
                drawCGImage(ctx, glassDome, in: domeRect)
            } else {
                // Specular glass crescent fallback
                let specRect = CGRect(x: -r * 0.62, y: -r * 0.72, width: r * 0.78, height: r * 0.36)
                ctx.saveGState()
                ctx.rotate(by: -0.35)
                fill(ctx, specRect, radius: r * 0.18, color: comicWhite.copy(alpha: 0.52)!)
                ctx.restoreGState()
            }

            // 4) Brand-colored neon rim highlight around the sphere
            ring(ctx, .zero, r, inkBlack, 3.0)
            ring(ctx, .zero, r - 1.5, isHighlighted ? popYellow : brandCol.copy(alpha: 0.90)!, isHighlighted ? 2.8 : 2.0)
        }

        // Mini heroine code tag (`1·GM`, `2·CL`, .. `9·DB`) nestled on the bottom cradle rim
        let tagRect = CGRect(x: -24, y: r - 14, width: 48, height: 15)
        fill(ctx, tagRect, radius: 4, color: inkBlack.copy(alpha: 0.92)!)
        stroke(ctx, tagRect, radius: 4, color: isHighlighted ? popYellow : brandCol, width: 1.3)
        Draw.centeredText(ctx, "\(capsule.heroineIndex + 1)·\(card.code)",
                          cx: 0, y: Int(tagRect.minY + 1),
                          font: .monospacedSystemFont(ofSize: 9.0, weight: .bold),
                          color: isHighlighted ? popYellow : comicWhite)

        ctx.restoreGState()
    }

    private func drawLightningArc(_ ctx: CGContext, from p0: CGPoint, to p1: CGPoint, color: CGColor, time: Double) {
        let segs = 7
        var prev = p0
        for s in 1...segs {
            let u = CGFloat(s) / CGFloat(segs)
            let jitter: CGFloat = (s == segs) ? 0.0 : CGFloat(sin(time * 38.0 + Double(s * 5))) * 14.0
            let cur = CGPoint(
                x: p0.x + (p1.x - p0.x) * u + jitter,
                y: p0.y + (p1.y - p0.y) * u
            )
            line(ctx, prev.x, prev.y, cur.x, cur.y, color, 4.2)
            line(ctx, prev.x, prev.y, cur.x, cur.y, comicWhite, 1.8)
            prev = cur
        }
    }

    private func drawPitGlassHighlightsAndMarquee(_ ctx: CGContext, state: AgentStageState, time: Double,
                                                  working: Bool, critical: Bool,
                                                  release: Bool, cooling: Bool) {
        // Subtle diagonal glass reflection streaks on the UFO catcher window
        let glassStreak1 = CGMutablePath()
        glassStreak1.addLines(between: [
            CGPoint(x: 620, y: 68),
            CGPoint(x: 665, y: 68),
            CGPoint(x: 540, y: 440),
            CGPoint(x: 495, y: 440)
        ])
        glassStreak1.closeSubpath()
        ctx.setFillColor(comicWhite.copy(alpha: 0.04)!)
        ctx.addPath(glassStreak1)
        ctx.fillPath()

        // Top Center Marquee Plaque
        let targetIdx = resolveTargetHeroineIndex(state: state, time: time)
        let targetCard = CrewPassAsset.card(at: targetIdx)
        let marqueeText: String
        if release {
            marqueeText = "⚡ MAGNETIC OVERDRIVE · 万磁王暴走三连抓! [\(state.activeCombo.badge)] ⚡"
        } else if critical {
            marqueeText = "🔥 CRITICAL CLAW POWER · 抓力 100% 锁定 [\(targetCard.name) \(targetCard.code)]!"
        } else if working {
            marqueeText = "🕹️ [\(activeOperatorKind.rawValue)·\(activeProjectName)] \(activeToolName) 正在操控天车 -> 瞄准 [\(targetCard.name)]"
        } else {
            marqueeText = "✨ CYBER UFO CATCHER · 九娘扭蛋天车巡航中 (已集齐 \(heroineCatchCounts.filter { $0 > 0 }.count)/9 位AI娘)"
        }

        chamferPlaque(ctx, CGRect(x: 612, y: 68, width: 696, height: 28),
                      text: marqueeText,
                      fillCol: release ? popYellow : inkBlack.copy(alpha: 0.90)!,
                      borderCol: release ? inkBlack : popCyan,
                      textCol: release ? inkBlack : popYellow,
                      size: 11.5)
    }

    // MARK: - 4. Right Control Deck (`x: 1486..1902, y: 14..466`)

    private func drawRightControlDeck(_ ctx: CGContext, state: AgentStageState, agents: [AgentEntry],
                                      time: Double, working: Bool, critical: Bool,
                                      release: Bool, reducedMotion: Bool) {
        let deckRect = CGRect(x: 1486, y: 14, width: 416, height: 452)
        fill(ctx, deckRect, radius: 12, color: panelDark)
        stroke(ctx, deckRect, radius: 12, color: inkBlack, width: 4.0)
        stroke(ctx, deckRect.insetBy(dx: 2.5, dy: 2.5), radius: 10, color: brassGold, width: 2.0)

        let targetIdx = resolveTargetHeroineIndex(state: state, time: time)
        let targetCard = CrewPassAsset.card(at: targetIdx)
        let brandCol = CGColor(red: targetCard.brandColor.r, green: targetCard.brandColor.g, blue: targetCard.brandColor.b, alpha: 1)

        // 4A. Top-Right (`y: 20..216`): Live AI Operator & Target Heroine Card Preview
        chamferPlaque(ctx, CGRect(x: 1496, y: 20, width: 396, height: 28),
                      text: "🎯 TARGET HEROINE & AI OPERATOR · 锁定目标",
                      fillCol: inkBlack,
                      borderCol: popCyan,
                      textCol: popCyan,
                      size: 11.5)

        // Full crisp `CrewPassAsset.Card` preview on the left of the top-right box (`x: 1502..1612, y: 56..198`)
        let previewCardRect = CGRect(x: 1502, y: 56, width: 112, height: 142)
        drawHolographicHeroineCard(ctx, card: targetCard, index: targetIdx, in: previewCardRect,
                                   glowColor: release ? popYellow : brandCol, time: time)

        // Operator & Tool Call Action Badges on the right of the card (`x: 1624..1892`)
        let infoX: CGFloat = 1624.0
        Draw.text(ctx, "OPERATOR: \(activeOperatorKind.rawValue.uppercased())",
                  x: Int(infoX), y: 58,
                  font: .monospacedSystemFont(ofSize: 12.0, weight: .bold),
                  color: popYellow)
        Draw.text(ctx, "PROJECT:  \(activeProjectName)",
                  x: Int(infoX), y: 78,
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .bold),
                  color: comicWhite)
        Draw.text(ctx, "TARGET:   [\(targetIdx + 1)·\(targetCard.code)] \(targetCard.name)",
                  x: Int(infoX), y: 98,
                  font: .systemFont(ofSize: 13.0, weight: .bold),
                  color: brandCol)

        // Tool Call Action Badge (`READ AIM` / `EDIT GRAB` / `RUN DROP` / `SEARCH SCAN`)
        let actionBadgeText: String
        let actionBadgeCol: CGColor
        switch activeToolCategory {
        case .read:
            actionBadgeText = "🔍 READ AIM · 激光校准"
            actionBadgeCol = popCyan
        case .edit:
            actionBadgeText = "🦾 EDIT GRAB · 强力锁爪"
            actionBadgeCol = popPink
        case .run:
            actionBadgeText = "🚀 RUN DROP · 极速下爪"
            actionBadgeCol = popYellow
        case .search:
            actionBadgeText = "📡 SEARCH SCAN · 稀有探测"
            actionBadgeCol = popGreen
        case .unknown:
            actionBadgeText = "⚡ AI PULSE · 自动抓捕"
            actionBadgeCol = popOrange
        }
        chamferPlaque(ctx, CGRect(x: infoX, y: 124, width: 264, height: 30),
                      text: actionBadgeText,
                      fillCol: inkBlack,
                      borderCol: actionBadgeCol,
                      textCol: actionBadgeCol,
                      size: 11.5)

        // Claw state readout badge
        let phaseLabel: String
        switch clawPhase {
        case .patrolAiming:    phaseLabel = "STATE: PATROL AIMING (横向瞄准)"
        case .descending:      phaseLabel = "STATE: DESCENDING (天车下潜)"
        case .grabbing:        phaseLabel = "STATE: CLAMPING PRONGS (合爪抓取)"
        case .lifting:         phaseLabel = "STATE: LIFTING PRIZE (起吊上升)"
        case .carryingToChute: phaseLabel = "STATE: TO DROP CHUTE (移向出奖口)"
        case .slipDrop:        phaseLabel = "STATE: SLIPPED! (半空滑落!)"
        case .droppingInChute: phaseLabel = "STATE: PRIZE RELEASE (落入出奖口!)"
        }
        chamferPlaque(ctx, CGRect(x: infoX, y: 162, width: 264, height: 28),
                      text: phaseLabel,
                      fillCol: inkBlack,
                      borderCol: brassGold,
                      textCol: comicWhite,
                      size: 10.5)

        // 4B. Middle-Right (`y: 208..318`): `CATCH RATE 99%` / `COMBO` Digital Readout + 20/20 Segmented Neon Energy Bar
        let catchRate = release ? 100 : (critical ? 99 : min(99, 85 + state.energy / 2))
        let readoutRect = CGRect(x: 1498, y: 208, width: 392, height: 44)
        fill(ctx, readoutRect, radius: 8, color: inkBlack)
        stroke(ctx, readoutRect, radius: 8, color: release ? popYellow : popPink, width: 2.2)

        Draw.text(ctx, "CATCH RATE: \(catchRate)%",
                  x: 1512, y: 218,
                  font: .monospacedSystemFont(ofSize: 16.0, weight: .bold),
                  color: release ? popYellow : popGreen)
        Draw.text(ctx, "COMBO ×\(comboStreak)  ·  CALLS \(state.totalObservedCalls)",
                  x: 1696, y: 220,
                  font: .monospacedSystemFont(ofSize: 12.5, weight: .bold),
                  color: popCyan)

        // 20/20 Segmented Neon Energy Bar (`y: 260..314`)
        let barFrame = CGRect(x: 1498, y: 260, width: 392, height: 52)
        fill(ctx, barFrame, radius: 8, color: inkBlack)
        stroke(ctx, barFrame, radius: 8, color: brassGold, width: 2.0)

        let energyVal = release ? 20 : state.energy
        Draw.text(ctx, release ? "⚡ MAGNETIC OVERDRIVE MAX 20/20!" : "⚡ CLAW MAGNET CHARGE: \(energyVal)/20",
                  x: 1510, y: 266,
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .bold),
                  color: release ? popYellow : comicWhite)

        let segX0: CGFloat = 1510.0
        let segY: CGFloat = 286.0
        let segW: CGFloat = 15.6
        let segH: CGFloat = 18.0
        let segGap: CGFloat = 3.0
        for s in 0..<20 {
            let sx = segX0 + CGFloat(s) * (segW + segGap)
            let sRect = CGRect(x: sx, y: segY, width: segW, height: segH)
            if s < energyVal {
                let sCol = release ? popYellow : (s >= 15 ? popPink : (s >= 10 ? popOrange : popCyan))
                fill(ctx, sRect, radius: 3, color: sCol)
            } else {
                fill(ctx, sRect, radius: 3, color: gunmetalHi)
            }
            stroke(ctx, sRect, radius: 3, color: inkBlack, width: 1.0)
        }

        // 4C. Bottom-Right (`y: 322..458`): Animated 3D Arcade Joystick & Big Glowing `CATCH!` Button
        drawArcadeJoystickAndCatchButton(ctx, time: time, release: release, reducedMotion: reducedMotion)
    }

    private func drawArcadeJoystickAndCatchButton(_ ctx: CGContext, time: Double,
                                                  release: Bool, reducedMotion: Bool) {
        let ctrlDeckRect = CGRect(x: 1494, y: 316, width: 400, height: 146)
        let isPressed = (time < buttonPressUntil) || clawPhase == .descending || clawPhase == .grabbing || release

        if let deckSprite = ClawCraneAsset.joystickDeckSprite {
            // High-detail cel-shaded 3D Arcade Control Deck (`ClawCraneAsset.joystickDeckSprite`)
            drawCGImage(ctx, deckSprite, in: ctrlDeckRect)

            // Dynamic directional gate & ball-top glow synced with claw movement (`x: 1622, y: 364`)
            let joyGateCenter = CGPoint(x: 1622, y: 400)
            let joyBallCenter = CGPoint(x: 1622, y: 356)
            let activeDirCol = release ? popYellow : popCyan
            ring(ctx, joyGateCenter, 36.0, activeDirCol.copy(alpha: 0.45)!, 2.2)
            if clawPhase != .patrolAiming || release {
                circle(ctx, joyBallCenter, 28.0, (release ? popYellow : popPink).copy(alpha: 0.24)!)
            }

            // Dynamic glowing ring & action label on the heavy brass CATCH push-button (`center: (1764, 386)`)
            let btnCenter = CGPoint(x: 1764, y: 386)
            if isPressed {
                circle(ctx, btnCenter, 44.0, popYellow.copy(alpha: 0.35)!)
                ring(ctx, btnCenter, 46.0, popYellow, 3.0)
            }
            chamferPlaque(ctx, CGRect(x: 1692, y: 432, width: 192, height: 24),
                          text: isPressed ? "⚡ CATCHING! 强力下爪 ⚡" : "🔴 CATCH! 脉冲抓捕",
                          fillCol: isPressed ? popYellow : inkBlack,
                          borderCol: isPressed ? inkBlack : popPink,
                          textCol: isPressed ? inkBlack : popYellow,
                          size: 10.5)
            chamferPlaque(ctx, CGRect(x: 1502, y: 432, width: 178, height: 24),
                          text: "🕹️ 3D ARCADE STICK",
                          fillCol: inkBlack,
                          borderCol: popCyan,
                          textCol: popCyan,
                          size: 10.5)
        } else {
            gradient(ctx, ctrlDeckRect, colors: [gunmetalHi, gunmetalLo])
            stroke(ctx, ctrlDeckRect, radius: 10, color: brassGold, width: 2.5)
        }
    }

    // MARK: - Holographic Heroine Card Helper (`CrewPassAsset.Card`)

    private func drawHolographicHeroineCard(_ ctx: CGContext, card: CrewPassAsset.Card, index: Int,
                                            in rect: CGRect, glowColor: CGColor, time: Double) {
        // Outer drop shadow & neon glow frame
        fill(ctx, rect.offsetBy(dx: 3, dy: 3), radius: 9, color: inkBlack)
        fill(ctx, rect, radius: 9, color: inkBlack)

        let imgRect = rect.insetBy(dx: 3.5, dy: 3.5)
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: imgRect, cornerWidth: 6.5, cornerHeight: 6.5, transform: nil))
        ctx.clip()
        drawCGImage(ctx, card.image, in: imgRect)

        // Bottom gradient name ribbon inside the card
        let ribRect = CGRect(x: imgRect.minX, y: imgRect.maxY - 24, width: imgRect.width, height: 24)
        fill(ctx, ribRect, radius: 0, color: inkBlack.copy(alpha: 0.84)!)
        Draw.centeredText(ctx, "\(index + 1)·\(card.code) \(card.name)",
                          cx: Int(imgRect.midX), y: Int(imgRect.maxY - 18),
                          font: .systemFont(ofSize: 10.0, weight: .bold), color: popYellow)
        ctx.restoreGState()

        stroke(ctx, rect, radius: 9, color: glowColor, width: 2.6)
        stroke(ctx, rect.insetBy(dx: 2, dy: 2), radius: 7, color: comicWhite.copy(alpha: 0.70)!, width: 1.2)
    }

    // MARK: - 5. Floating Comic Callout Popups

    private func drawFloatingPopups(_ ctx: CGContext, time: Double) {
        for p in popups {
            let age = time - p.spawnTime
            guard age >= 0 && age <= p.duration else {
                continue
            }
            let u = CGFloat(age / p.duration)
            let py = p.y - u * 34.0
            let pw = max(220.0, CGFloat(p.text.count) * 11.5 + 36.0)
            let pRect = CGRect(x: max(455.0, min(1455.0 - pw, p.x - pw * 0.5)), y: py, width: pw, height: 28)
            chamferPlaque(ctx, pRect,
                          text: p.text,
                          fillCol: p.color,
                          borderCol: inkBlack,
                          textCol: inkBlack,
                          size: 11.5)
        }
    }

    // MARK: - Chamfered Brass Plaque & CoreGraphics Primitives

    private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat {
        a + (b - a) * t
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
        let cut: CGFloat = min(8.0, rect.height * 0.28)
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
        let innerPath = chamferPath(innerRect, cut: max(2.5, cut - 1.8))
        ctx.saveGState()
        ctx.addPath(innerPath)
        ctx.clip()
        if fillCol == popYellow || fillCol == popPink || fillCol == popCyan || fillCol == popOrange {
            gradient(ctx, innerRect, colors: [fillCol, fillCol.copy(alpha: 0.82)!])
        } else {
            gradient(ctx, innerRect, colors: [gunmetalHi, gunmetalLo])
        }
        line(ctx, innerRect.minX + 4, innerRect.minY + 1.5, innerRect.maxX - 4, innerRect.minY + 1.5,
             inkBlack.copy(alpha: 0.65)!, 1.6)
        ctx.restoreGState()

        ctx.setStrokeColor(borderCol.copy(alpha: 0.90)!)
        ctx.setLineWidth(1.5)
        ctx.addPath(innerPath)
        ctx.strokePath()

        if rect.width >= 96 && rect.height >= 22 {
            let rx0 = rect.minX + cut + 3
            let rx1 = rect.maxX - cut - 3
            let ry0 = rect.minY + 5.0
            let ry1 = rect.maxY - 5.0
            for pt in [CGPoint(x: rx0, y: ry0), CGPoint(x: rx1, y: ry0),
                       CGPoint(x: rx0, y: ry1), CGPoint(x: rx1, y: ry1)] {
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

    private func line(_ ctx: CGContext, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat,
                      _ color: CGColor, _ width: CGFloat) {
        Draw.line(ctx, from: CGPoint(x: x1, y: y1), to: CGPoint(x: x2, y: y2), color: color, width: width)
    }
}
