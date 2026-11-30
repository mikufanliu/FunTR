// OceanFishingRenderer.swift — Theme 5: Top-Down 9-Player Rectangular Arcade Ocean Fishing Table (九娘围台 · 深海捕鱼机)
//
// Dedicated 1920 × 480 60fps Top-Down Rectangular Multiplayer Arcade Fishing Table combining:
//   1. Top-down crystal-clear coral reef seabed & 4-side brass/neon arcade cabinet frame (`OceanFishingAsset.oceanBackdrop`)
//   2. Pure Real Marine Creatures swimming across the central ocean tank (`x: 230..1690, y: 64..416`)
//      with 4-slice sinusoidal tail-wagging animation (`drawArticulatedFishSprite`) & bubble wakes:
//      - Golden Emperor Manta Ray (`黄金魔鬼鱼 · 777×`)
//      - Deep-Sea Blue Humpback Whale (`深海巨鲸 · 500×`)
//      - Great Hammerhead Shark (`深海巨鲨 · 300×`)
//      - Electric Blue Marlin / Swordfish (`疾风剑鱼 · 150×`)
//      - Emerald & Gold Sea Turtle (`万年海龟 · 120×`)
//      - Schools of Tropical Reef Clownfish (`珊瑚小丑鱼 · 40×`)
//   3. All 9 AI Crew Pass Heroines (`GM`, `CL`, `GPT`, `DS`, `QW`, `KM`, `GLM`, `GK`, `DB`) seated around
//      ALL FOUR EDGES of the rectangular table operating their own rotating plasma/harpoon/net turrets:
//      - Bottom Edge (3 Turrets, firing UP):    GM (`x = 540`), GPT/Codex (`x = 960`), CL (`x = 1380`)
//      - Top Edge    (3 Turrets, firing DOWN):  DS (`x = 540`), QW (`x = 960`), KM (`x = 1380`)
//      - Left Edge   (2 Turrets, firing RIGHT): GLM (`y = 162`), GK (`y = 318`)
//      - Right Edge  (1 Flagship Turret, firing LEFT): DB (`y = 240`)
//   4. Real AI Tool Input (`state.totalObservedCalls` & `state.pulseAt`) -> Corresponding heroine's turret
//      recoils, flashes, and fires high-energy shells into the tank, accompanied by cooperative crossfire!
//   5. Expanding Hexagonal Arcade Laser Nets (`READ`, `EDIT`, `RUN`, `SEARCH`), crisp multiplier popups (`×500`),
//      and parabolic cascades of `CoinPusherRenderer.drawUnifiedArcadeToken` 3D medallions flying directly
//      back to the firing heroine's seat around the 4 sides of the table!
//   6. Full-Screen `20/20` Super Tide Eruption (`九娘合围 · 万炮齐发`): all 9 turrets around the 4 sides fire
//      continuous thick laser beams converging onto the center `777×` Golden Emperor Manta Boss!
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

/**
 * 60fps renderer for the Top-Down Rectangular 9-Player Arcade Ocean Fishing (`oceanFishing`) display theme.
 *
 * @author liuyuxiang
 */
final class OceanFishingRenderer {

    private enum FishSpecies {
        case goldenManta      // 777x 黄金魔鬼鱼
        case blueWhale        // 500x 深海巨鲸
        case hammerheadShark  // 300x 深海巨鲨
        case swordfish        // 150x 疾风剑鱼
        case seaTurtle        // 120x 万年海龟
        case clownfish        // 40x  珊瑚小丑鱼

        var size: CGSize {
            switch self {
            case .goldenManta:     CGSize(width: 196, height: 110)
            case .blueWhale:       CGSize(width: 224, height: 92)
            case .hammerheadShark: CGSize(width: 168, height: 74)
            case .swordfish:       CGSize(width: 164, height: 62)
            case .seaTurtle:       CGSize(width: 108, height: 74)
            case .clownfish:       CGSize(width: 68, height: 40)
            }
        }

        var titleBadge: String {
            switch self {
            case .goldenManta:     "👑 黄金魔鬼鱼 · 777×"
            case .blueWhale:       "🐳 深海巨鲸 · 500×"
            case .hammerheadShark: "🦈 深海巨鲨 · 300×"
            case .swordfish:       "⚔️ 疾风剑鱼 · 150×"
            case .seaTurtle:       "🐢 万年海龟 · 120×"
            case .clownfish:       "🐠 40×"
            }
        }

        var multiplierValue: Int {
            switch self {
            case .goldenManta:     777
            case .blueWhale:       500
            case .hammerheadShark: 300
            case .swordfish:       150
            case .seaTurtle:       120
            case .clownfish:       40
            }
        }
    }

    private enum TableEdge {
        case bottom
        case top
        case left
        case right
    }

    private struct TurretStation {
        let index: Int
        let cardIndex: Int       // 0..<9 in CrewPassAsset.cards
        let edge: TableEdge
        let pivot: CGPoint       // Turret rotation pivot on the inner bezel
        let badgeCenter: CGPoint // Heroine portrait & coin counter dock position
        let coinStackPos: CGPoint
        let cannonLabel: String
        let defaultAngle: CGFloat // Radians in CG coordinates (0 = +X right, -pi/2 = UP, +pi/2 = DOWN, pi = LEFT)
    }

    private struct SwimmingFish {
        let id: Int
        let species: FishSpecies
        let baseX: CGFloat
        let baseY: CGFloat
        let speedX: CGFloat
        let ampY: CGFloat
        let freqY: Double
        let phase: Double
        let scale: CGFloat
        var hitUntil: Double
    }

    private struct PlasmaShell {
        let id: Int
        let stationIndex: Int
        let cardIndex: Int
        let toolCategory: AgentToolCategory
        let startPos: CGPoint
        let targetPos: CGPoint
        let targetFishID: Int
        let multiplier: Int
        let spawnTime: Double
        let flightDuration: Double
    }

    private struct LaserNetBurst {
        let id: Int
        let center: CGPoint
        let stationIndex: Int
        let cardIndex: Int
        let toolCategory: AgentToolCategory
        let multiplier: Int
        let spawnTime: Double
        let duration: Double
    }

    private struct FlyingBountyCoin {
        let id: Int
        let startPos: CGPoint
        let endPos: CGPoint
        let controlPt: CGPoint
        let cardIndex: Int
        let rimColor: CGColor
        let spawnTime: Double
        let duration: Double
    }

    // 4-slice pre-cropped images for realistic sinusoidal body/tail undulation
    private struct SlicedFishSprite {
        let slices: [CGImage] // 4 vertical strips from tail (0) to head (3)
    }

    private lazy var slicedSprites: [FishSpecies: SlicedFishSprite] = [
        .goldenManta:     Self.sliceSprite(OceanFishingAsset.goldenManta, count: 4),
        .blueWhale:       Self.sliceSprite(OceanFishingAsset.blueWhale, count: 4),
        .hammerheadShark: Self.sliceSprite(OceanFishingAsset.hammerheadShark, count: 4),
        .swordfish:       Self.sliceSprite(OceanFishingAsset.swordfish, count: 4),
        .seaTurtle:       Self.sliceSprite(OceanFishingAsset.seaTurtle, count: 4),
        .clownfish:       Self.sliceSprite(OceanFishingAsset.clownfish, count: 4)
    ]

    // 9 AI Heroine Turret Stations around all 4 sides of the rectangular 1920 × 480 table
    private let stations: [TurretStation] = [
        // Bottom Edge (3 Primary Stations firing UP into the ocean tank, defaultAngle = -.pi / 2)
        TurretStation(index: 0, cardIndex: 0, edge: .bottom,
                      pivot: CGPoint(x: 540, y: 428), badgeCenter: CGPoint(x: 418, y: 446),
                      coinStackPos: CGPoint(x: 642, y: 448), cannonLabel: "GM · 1000炮", defaultAngle: -.pi / 2),
        TurretStation(index: 1, cardIndex: 2, edge: .bottom,
                      pivot: CGPoint(x: 960, y: 428), badgeCenter: CGPoint(x: 838, y: 446),
                      coinStackPos: CGPoint(x: 1062, y: 448), cannonLabel: "GPT · 5000炮", defaultAngle: -.pi / 2),
        TurretStation(index: 2, cardIndex: 1, edge: .bottom,
                      pivot: CGPoint(x: 1380, y: 428), badgeCenter: CGPoint(x: 1258, y: 446),
                      coinStackPos: CGPoint(x: 1482, y: 448), cannonLabel: "CL · 9900炮", defaultAngle: -.pi / 2),

        // Top Edge (3 Stations firing DOWN into the ocean tank, defaultAngle = +.pi / 2)
        TurretStation(index: 3, cardIndex: 3, edge: .top,
                      pivot: CGPoint(x: 540, y: 52), badgeCenter: CGPoint(x: 418, y: 34),
                      coinStackPos: CGPoint(x: 642, y: 32), cannonLabel: "DS · 3000炮", defaultAngle: .pi / 2),
        TurretStation(index: 4, cardIndex: 4, edge: .top,
                      pivot: CGPoint(x: 960, y: 52), badgeCenter: CGPoint(x: 838, y: 34),
                      coinStackPos: CGPoint(x: 1062, y: 32), cannonLabel: "QW · 2000炮", defaultAngle: .pi / 2),
        TurretStation(index: 5, cardIndex: 5, edge: .top,
                      pivot: CGPoint(x: 1380, y: 52), badgeCenter: CGPoint(x: 1258, y: 34),
                      coinStackPos: CGPoint(x: 1482, y: 32), cannonLabel: "KM · 2000炮", defaultAngle: .pi / 2),

        // Left Edge (2 Stations firing RIGHT into the ocean tank, defaultAngle = 0)
        TurretStation(index: 6, cardIndex: 6, edge: .left,
                      pivot: CGPoint(x: 206, y: 162), badgeCenter: CGPoint(x: 96, y: 152),
                      coinStackPos: CGPoint(x: 96, y: 206), cannonLabel: "GLM · 1500炮", defaultAngle: 0),
        TurretStation(index: 7, cardIndex: 7, edge: .left,
                      pivot: CGPoint(x: 206, y: 318), badgeCenter: CGPoint(x: 96, y: 308),
                      coinStackPos: CGPoint(x: 96, y: 362), cannonLabel: "GK · 2500炮", defaultAngle: 0),

        // Right Edge (1 Flagship Station firing LEFT into the ocean tank, defaultAngle = .pi)
        TurretStation(index: 8, cardIndex: 8, edge: .right,
                      pivot: CGPoint(x: 1714, y: 240), badgeCenter: CGPoint(x: 1824, y: 226),
                      coinStackPos: CGPoint(x: 1824, y: 282), cannonLabel: "DB · 3500炮", defaultAngle: .pi)
    ]

    private var fishes: [SwimmingFish] = []
    private var shells: [PlasmaShell] = []
    private var nets: [LaserNetBurst] = []
    private var flyingCoins: [FlyingBountyCoin] = []
    private var turretAngles: [CGFloat] = [
        -.pi / 2, -.pi / 2, -.pi / 2,
        .pi / 2, .pi / 2, .pi / 2,
        0, 0, .pi
    ]
    private var turretRecoilUntil: [Double] = Array(repeating: -10.0, count: 9)
    private var stationScores: [Int] = [18_500, 32_400, 29_800, 24_600, 16_200, 15_800, 14_500, 19_200, 17_600]
    private var lastObservedCalls: Int = -1
    private var lastSimTime: Double?
    private var nextEntityID: Int = 1
    private var ambientFireTick: Int = -1
    private var eruptCoinTick: Int = -1

    private let inkBlack   = CGColor(red: 0.025, green: 0.030, blue: 0.060, alpha: 1)
    private let panelDark  = CGColor(red: 0.045, green: 0.075, blue: 0.145, alpha: 1)
    private let comicWhite = CGColor(red: 0.992, green: 0.985, blue: 0.955, alpha: 1)
    private let popYellow  = CGColor(red: 1.000, green: 0.865, blue: 0.120, alpha: 1)
    private let popPink    = CGColor(red: 1.000, green: 0.175, blue: 0.580, alpha: 1)
    private let popCyan    = CGColor(red: 0.050, green: 0.945, blue: 0.995, alpha: 1)
    private let popOrange  = CGColor(red: 1.000, green: 0.475, blue: 0.120, alpha: 1)
    private let popGreen   = CGColor(red: 0.160, green: 0.965, blue: 0.560, alpha: 1)
    private let brassGold  = CGColor(red: 0.890, green: 0.670, blue: 0.220, alpha: 1)
    private let brassDark  = CGColor(red: 0.440, green: 0.285, blue: 0.080, alpha: 1)
    private let brassRim   = CGColor(red: 0.985, green: 0.855, blue: 0.440, alpha: 1)
    private let gunmetalHi = CGColor(red: 0.135, green: 0.175, blue: 0.265, alpha: 0.96)
    private let gunmetalLo = CGColor(red: 0.045, green: 0.065, blue: 0.115, alpha: 0.98)

    private static func sliceSprite(_ img: CGImage, count: Int) -> SlicedFishSprite {
        let w = img.width
        let h = img.height
        var strips: [CGImage] = []
        for i in 0..<count {
            let x0 = Int(Double(i) * Double(w) / Double(count))
            let x1 = Int(Double(i + 1) * Double(w) / Double(count))
            let rect = CGRect(x: x0, y: 0, width: max(1, x1 - x0), height: h)
            if let cropped = img.cropping(to: rect) {
                strips.append(cropped)
            }
        }
        return SlicedFishSprite(slices: strips)
    }

    private func stationBrandColor(_ sIdx: Int) -> CGColor {
        let c = CrewPassAsset.card(at: stations[sIdx].cardIndex).brandColor
        return CGColor(red: c.r, green: c.g, blue: c.b, alpha: 1)
    }

    func draw(_ ctx: CGContext, entries agents: [AgentEntry], scene: AgentStageScene,
              demo: Bool, reducedMotion: Bool) {
        let state = scene.state
        let t = state.animationTime
        let release = state.phase == .erupting
        let cooling = state.phase == .cooling
        let critical = state.phase == .critical
        let working = agents.contains { $0.isWorking }

        updateTableSimulation(state: state, agents: agents, time: t,
                              working: working, release: release, reducedMotion: reducedMotion)

        let shakeAmp: Double = reducedMotion ? 0 : (release ? 2.2 : (critical ? 1.0 : (working ? 0.30 : 0)))
        let sx = sin(t * 63) * shakeAmp
        let sy = cos(t * 51) * shakeAmp * 0.75

        ctx.saveGState()
        ctx.translateBy(x: sx, y: sy)

        // =========================================================================================
        // LAYER 1 (TOP-DOWN RECTANGULAR ARCADE FISHING TABLE & WATER CAUSTICS):
        // =========================================================================================
        drawCGImage(ctx, OceanFishingAsset.oceanBackdrop, in: CGRect(x: 0, y: 0, width: 1920, height: 480))
        drawWaterRipplesAndBubbles(ctx, time: t, release: release, reducedMotion: reducedMotion)

        // =========================================================================================
        // LAYER 2 (REAL MARINE FISH SCHOOLS WITH ARTICULATED TAIL-WAGGING ANIMATION):
        // Clipped inside the rectangular water tank (`x: 204..1716, y: 50..430`) so fish swim
        // smoothly under the 4-side brass turret bezels!
        // =========================================================================================
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 204, y: 50, width: 1512, height: 380))
        drawSwimmingMarineFishes(ctx, time: t, release: release, reducedMotion: reducedMotion)
        ctx.restoreGState()

        // =========================================================================================
        // LAYER 3 (EXPANDING HEXAGONAL LASER NETS, TORPEDO SHELLS & 9-TURRET 20/20 CONVERGENCE):
        // =========================================================================================
        drawExpandingLaserNets(ctx, time: t)
        drawInFlightPlasmaShells(ctx, time: t)

        if release || cooling {
            drawNineHeroineSuperConvergence(ctx, state: state, time: t, release: release, reducedMotion: reducedMotion)
        }

        // =========================================================================================
        // LAYER 4 (ALL 9 AI HEROINE TURRET STATIONS AROUND ALL 4 EDGES + FLYING BOUNTY COINS):
        // =========================================================================================
        drawAllNineHeroineTurretStations(ctx, state: state, agents: agents, time: t,
                                         working: working, critical: critical, release: release)
        drawFlyingBountyCoins(ctx, time: t, release: release)

        // =========================================================================================
        // LAYER 5 (CORNER ARCADE HUD PLAQUES: SONAR ENERGY 20/20 & TOTAL JACKPOT POOL):
        // =========================================================================================
        drawCornerTableHUDPlaques(ctx, state: state, time: t, release: release, cooling: cooling, demo: demo)

        ctx.restoreGState()
    }

    // MARK: - Top-Down Fish School Seeding & Multi-Turret Simulation

    private func seedMarineFishesIfNeeded() {
        guard fishes.isEmpty else { return }

        let specs: [(FishSpecies, CGFloat, CGFloat, CGFloat, CGFloat, Double, Double, CGFloat)] = [
            // 1. Center-stage Bosses: Golden Emperor Manta Ray (777x) & Deep-Sea Blue Whale (500x)
            (.goldenManta,     920,  254,  34, 14, 1.25, 0.4, 1.05),
            (.blueWhale,       1420, 134, -38, 10, 1.05, 1.8, 1.02),

            // 2. Apex Predators: Great Hammerhead Sharks (300x) & Blue Marlins / Swordfish (150x)
            (.hammerheadShark, 520,  322,  52, 12, 1.55, 0.9, 0.96),
            (.hammerheadShark, 1380, 336, -48, 12, 1.45, 3.1, 0.92),
            (.swordfish,       680,  118,  68,  9, 1.85, 2.2, 0.95),
            (.swordfish,       1160, 356, -64, 10, 1.75, 4.0, 0.92),

            // 3. Emerald Sea Turtles (120x)
            (.seaTurtle,       420,  188,  36, 12, 1.35, 0.5, 0.94),
            (.seaTurtle,       1360, 215, -34, 12, 1.40, 2.7, 0.94),
            (.seaTurtle,       860,  344,  38, 10, 1.30, 4.5, 0.88),

            // 4. Vibrant Schools of Tropical Reef Clownfish (40x)
            (.clownfish,       330,  102,  62,  8, 2.30, 0.2, 0.86),
            (.clownfish,       385,  122,  62,  8, 2.30, 0.8, 0.80),
            (.clownfish,       670,  248, -58,  9, 2.10, 1.5, 0.85),
            (.clownfish,       725,  266, -58,  9, 2.10, 2.1, 0.78),
            (.clownfish,       1080, 104, -66,  7, 2.40, 3.0, 0.84),
            (.clownfish,       1490, 128,  60,  8, 2.20, 3.8, 0.86),
            (.clownfish,       1545, 146,  60,  8, 2.20, 4.4, 0.78),
            (.clownfish,       1210, 286,  56,  9, 2.15, 5.1, 0.84)
        ]

        for spec in specs {
            fishes.append(SwimmingFish(
                id: nextID(),
                species: spec.0,
                baseX: spec.1,
                baseY: spec.2,
                speedX: spec.3,
                ampY: spec.4,
                freqY: spec.5,
                phase: spec.6,
                scale: spec.7,
                hitUntil: -10
            ))
        }
    }

    private func nextID() -> Int {
        defer { nextEntityID += 1 }
        return nextEntityID
    }

    private func fishPositionAndHeading(_ f: SwimmingFish, time: Double, release: Bool) -> (pos: CGPoint, velAngle: CGFloat, facingRight: Bool) {
        if f.species == .goldenManta && release {
            // During 20/20 FEVER, the 777x Golden Emperor Manta Boss circles the center of the tank!
            let cx: CGFloat = 960 + CGFloat(sin(time * 2.1)) * 95
            let cy: CGFloat = 240 + CGFloat(cos(time * 2.8)) * 28
            let vx = cos(time * 2.1) * 95 * 2.1
            let vy = -sin(time * 2.8) * 28 * 2.8
            let facingRight = vx >= 0
            let pitch = CGFloat(atan2(vy, abs(vx) + 40)) * 0.35
            return (CGPoint(x: cx, y: cy), pitch, facingRight)
        }

        let tankMinX: CGFloat = 140
        let tankSpan: CGFloat = 1640
        let rawX = f.baseX + f.speedX * CGFloat(time)
        var wrapped = (rawX - tankMinX).truncatingRemainder(dividingBy: tankSpan)
        if wrapped < 0 { wrapped += tankSpan }
        let x = tankMinX + wrapped
        let y = f.baseY + CGFloat(sin(time * f.freqY + f.phase)) * f.ampY

        let vy = CGFloat(cos(time * f.freqY + f.phase) * f.freqY) * f.ampY
        let facingRight = f.speedX >= 0
        let pitch = atan2(vy, abs(f.speedX) + 20) * 0.42
        return (CGPoint(x: x, y: y), pitch, facingRight)
    }

    private func updateTableSimulation(state: AgentStageState, agents: [AgentEntry], time: Double,
                                       working: Bool, release: Bool, reducedMotion: Bool) {
        seedMarineFishesIfNeeded()

        let dt = min(0.12, max(0.0, time - (lastSimTime ?? time)))
        lastSimTime = time

        if lastObservedCalls < 0 {
            lastObservedCalls = state.totalObservedCalls
        }

        // 1. Real AI Tool Call Pulses -> Trigger the corresponding Heroine's Turret + 1 Cooperative Partner Turret!
        if state.totalObservedCalls > lastObservedCalls {
            let delta = min(4, state.totalObservedCalls - lastObservedCalls)
            for d in 0..<delta {
                let seq = lastObservedCalls + d + 1
                let kind = (d == delta - 1) ? state.lastPulseKind : [AgentKind.gemini, .codex, .claude][seq % 3]
                let cat = state.lastToolCategory

                // Primary firing station: map tool call to one of the 9 heroine stations (all 4 sides participate!)
                let pickedCard = AgentStageState.pickCardIndex(toolID: "t-\(seq)", category: cat, kind: kind, seq: seq)
                let primaryStationIdx = stations.firstIndex(where: { $0.cardIndex == pickedCard }) ?? (seq % 9)
                fireTurretShell(stationIndex: primaryStationIdx, category: cat, seq: seq, time: time, release: release)

                // Also fire the main agent turret on the bottom edge if primary was on top/left/right, or vice versa!
                let bottomAgentStation = switch kind {
                case .gemini: 0
                case .codex:  1
                case .claude: 2
                }
                if bottomAgentStation != primaryStationIdx {
                    fireTurretShell(stationIndex: bottomAgentStation, category: cat, seq: seq + 3, time: time, release: release)
                }
            }
            lastObservedCalls = state.totalObservedCalls
        } else if working && !reducedMotion {
            // While agents are actively working between tool completions, perimeter heroine stations keep up lively arcade crossfire
            let tick = Int(time * 2.2)
            if tick != ambientFireTick {
                ambientFireTick = tick
                let sIdx = (tick * 4 + 3) % 9
                fireTurretShell(stationIndex: sIdx, category: state.lastToolCategory, seq: tick, time: time, release: release)
            }
        }

        // 2. Advance in-flight shells & trigger hexagonal laser nets + parabolic coins back to the firing station!
        var activeShells: [PlasmaShell] = []
        for sh in shells {
            if time - sh.spawnTime >= sh.flightDuration {
                triggerNetAndBountyToStation(from: sh, at: time)
            } else {
                activeShells.append(sh)
            }
        }
        shells = activeShells

        // 3. During 20/20 FEVER Eruption, rain golden medallions from the center 777x Manta Boss out to ALL 9 stations!
        if release && !reducedMotion {
            let tick = Int(time * 16.0)
            if tick != eruptCoinTick {
                eruptCoinTick = tick
                let sIdx = abs(tick) % 9
                let st = stations[sIdx]
                let bossPos = fishes.first(where: { $0.species == .goldenManta })
                    .map { fishPositionAndHeading($0, time: time, release: true).pos } ?? CGPoint(x: 960, y: 240)
                let mid = CGPoint(
                    x: (bossPos.x + st.coinStackPos.x) * 0.5 + CGFloat(sin(Double(tick))) * 45,
                    y: (bossPos.y + st.coinStackPos.y) * 0.5 - 40
                )
                flyingCoins.append(FlyingBountyCoin(
                    id: nextID(),
                    startPos: bossPos,
                    endPos: st.coinStackPos,
                    controlPt: mid,
                    cardIndex: st.cardIndex,
                    rimColor: popYellow,
                    spawnTime: time,
                    duration: 0.65
                ))
            }
        }

        nets.removeAll { time - $0.spawnTime > $0.duration }
        flyingCoins.removeAll { time - $0.spawnTime > $0.duration }

        // 4. Smoothly aim all 9 turrets around the 4 sides toward nearby swimming fish in the central tank
        for sIdx in 0..<stations.count {
            let st = stations[sIdx]
            let targetPt: CGPoint
            if release {
                targetPt = fishes.first(where: { $0.species == .goldenManta })
                    .map { fishPositionAndHeading($0, time: time, release: true).pos } ?? CGPoint(x: 960, y: 240)
            } else if let sh = shells.last(where: { $0.stationIndex == sIdx }) {
                targetPt = sh.targetPos
            } else {
                // Aim at the closest high-value fish inside this turret's firing hemisphere
                let candidates = fishes.map { f in fishPositionAndHeading(f, time: time, release: false).pos }
                targetPt = candidates.min { a, b in
                    hypot(a.x - st.pivot.x, a.y - st.pivot.y) < hypot(b.x - st.pivot.x, b.y - st.pivot.y)
                } ?? CGPoint(x: 960, y: 240)
            }

            let rawAngle = atan2(targetPt.y - st.pivot.y, targetPt.x - st.pivot.x)
            let clampedAngle = clampTurretAngle(rawAngle, defaultAngle: st.defaultAngle, maxSpread: 1.05)
            let delta = shortestAngleDelta(from: turretAngles[sIdx], to: clampedAngle)
            turretAngles[sIdx] += delta * min(1.0, CGFloat(dt * 9.5))
        }
    }

    private func clampTurretAngle(_ angle: CGFloat, defaultAngle: CGFloat, maxSpread: CGFloat) -> CGFloat {
        let diff = shortestAngleDelta(from: defaultAngle, to: angle)
        let clampedDiff = max(-maxSpread, min(maxSpread, diff))
        return defaultAngle + clampedDiff
    }

    private func shortestAngleDelta(from a: CGFloat, to b: CGFloat) -> CGFloat {
        var d = (b - a).truncatingRemainder(dividingBy: .pi * 2)
        if d > .pi { d -= .pi * 2 }
        if d < -.pi { d += .pi * 2 }
        return d
    }

    private func fireTurretShell(stationIndex sIdx: Int, category: AgentToolCategory,
                                 seq: Int, time: Double, release: Bool) {
        let st = stations[sIdx]
        turretRecoilUntil[sIdx] = time + 0.28

        // Pick a fish in the tank to target
        let targetFish: SwimmingFish
        if release, let manta = fishes.first(where: { $0.species == .goldenManta }) {
            targetFish = manta
        } else {
            // Prefer fish within comfortable range of this station
            let sortedByDist = fishes.sorted { f1, f2 in
                let p1 = fishPositionAndHeading(f1, time: time, release: false).pos
                let p2 = fishPositionAndHeading(f2, time: time, release: false).pos
                return hypot(p1.x - st.pivot.x, p1.y - st.pivot.y) < hypot(p2.x - st.pivot.x, p2.y - st.pivot.y)
            }
            let poolCount = min(5, sortedByDist.count)
            targetFish = sortedByDist[abs(seq + sIdx) % max(1, poolCount)]
        }

        let flightDur = 0.25
        let impactPos = fishPositionAndHeading(targetFish, time: time + flightDur, release: release).pos
        let aimAngle = clampTurretAngle(
            atan2(impactPos.y - st.pivot.y, impactPos.x - st.pivot.x),
            defaultAngle: st.defaultAngle,
            maxSpread: 1.12
        )
        turretAngles[sIdx] = aimAngle

        let muzzleTip = CGPoint(
            x: st.pivot.x + cos(aimAngle) * 44,
            y: st.pivot.y + sin(aimAngle) * 44
        )

        shells.append(PlasmaShell(
            id: nextID(),
            stationIndex: sIdx,
            cardIndex: st.cardIndex,
            toolCategory: category,
            startPos: muzzleTip,
            targetPos: impactPos,
            targetFishID: targetFish.id,
            multiplier: targetFish.species.multiplierValue,
            spawnTime: time,
            flightDuration: flightDur
        ))
    }

    private func triggerNetAndBountyToStation(from shell: PlasmaShell, at time: Double) {
        if let idx = fishes.firstIndex(where: { $0.id == shell.targetFishID }) {
            fishes[idx].hitUntil = time + 0.72
        }
        let st = stations[shell.stationIndex]
        stationScores[shell.stationIndex] = min(999_999, stationScores[shell.stationIndex] + shell.multiplier * 10)

        nets.append(LaserNetBurst(
            id: nextID(),
            center: shell.targetPos,
            stationIndex: shell.stationIndex,
            cardIndex: shell.cardIndex,
            toolCategory: shell.toolCategory,
            multiplier: shell.multiplier,
            spawnTime: time,
            duration: 0.76
        ))

        // Spawn 3 3D Heroine Medallion Coins flying along a curved trajectory directly into the firing station's coin stack!
        let rimCol = stationBrandColor(shell.stationIndex)
        for k in 0..<3 {
            let offset = CGFloat(k - 1) * 14
            let start = CGPoint(x: shell.targetPos.x + offset, y: shell.targetPos.y + CGFloat(k % 2) * 8)
            let end = st.coinStackPos
            let mid = CGPoint(
                x: (start.x + end.x) * 0.5 + CGFloat(k - 1) * 22,
                y: min(start.y, end.y) - 36
            )
            flyingCoins.append(FlyingBountyCoin(
                id: nextID(),
                startPos: start,
                endPos: end,
                controlPt: mid,
                cardIndex: shell.cardIndex,
                rimColor: rimCol,
                spawnTime: time + Double(k) * 0.05,
                duration: 0.62
            ))
        }
    }

    // MARK: - Layer 1: Top-Down Water Caustic Ripples & Rising Bubbles

    private func drawWaterRipplesAndBubbles(_ ctx: CGContext, time: Double, release: Bool, reducedMotion: Bool) {
        guard !reducedMotion else { return }
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 204, y: 50, width: 1512, height: 380))

        // Expanding top-down water surface ripples
        for r in 0..<6 {
            let cyc = (time * 0.45 + Double(r) * 0.37).truncatingRemainder(dividingBy: 1.0)
            let rx = 280.0 + Double((r * 233) % 1340)
            let ry = 95.0 + Double((r * 137) % 290)
            let rad = CGFloat(14.0 + cyc * 58.0)
            let alpha = CGFloat((1.0 - cyc) * (release ? 0.32 : 0.18))
            ring(ctx, CGPoint(x: rx, y: ry), rad, (release ? popYellow : popCyan).copy(alpha: alpha)!, 1.5)
        }
        ctx.restoreGState()
    }

    // MARK: - Layer 2: Real Marine Creatures with 4-Slice Sinusoidal Tail-Wag Swimming

    private func drawSwimmingMarineFishes(_ ctx: CGContext, time: Double, release: Bool, reducedMotion: Bool) {
        // Draw smaller reef fish first, then turtles/swordfish/sharks, then giant whale & golden manta on top
        let sorted = fishes.sorted { $0.species.multiplierValue < $1.species.multiplierValue }

        for fish in sorted {
            let (pos, pitchAngle, facingRight) = fishPositionAndHeading(fish, time: reducedMotion ? 1.0 : time, release: release)
            let isHit = (time < fish.hitUntil) || (release && fish.species == .goldenManta)

            drawArticulatedFishSprite(
                ctx,
                species: fish.species,
                center: pos,
                pitchAngle: pitchAngle,
                facingRight: facingRight,
                scale: fish.scale,
                phase: fish.phase,
                time: reducedMotion ? 0 : time,
                isHit: isHit,
                release: release
            )
        }
    }

    /// Renders a real marine fish sprite using 4 vertical slices that undulate with a travelling sine wave
    /// from head (slice 3) to tail (slice 0), producing lifelike top-down swimming motion!
    private func drawArticulatedFishSprite(_ ctx: CGContext, species: FishSpecies, center c: CGPoint,
                                           pitchAngle: CGFloat, facingRight: Bool, scale: CGFloat,
                                           phase: Double, time: Double, isHit: Bool, release: Bool) {
        guard let sliced = slicedSprites[species], sliced.slices.count == 4 else { return }

        let baseSize = species.size
        let totalW = baseSize.width * scale
        let totalH = baseSize.height * scale
        let sliceW = totalW / 4.0
        let wagSpeed = species == .clownfish ? 11.0 : (species == .swordfish ? 9.0 : 6.5)
        let wagAmp: CGFloat = (species == .seaTurtle ? 2.5 : 6.5) * scale

        ctx.saveGState()
        // 1. Subtle deep-sea drop shadow on the sandy reef floor below the swimming fish
        ctx.saveGState()
        ctx.translateBy(x: c.x + 6, y: c.y + 12)
        ctx.rotate(by: facingRight ? pitchAngle : -pitchAngle)
        ctx.setFillColor(inkBlack.copy(alpha: 0.42)!)
        ctx.fillEllipse(in: CGRect(x: -totalW * 0.42, y: -totalH * 0.28, width: totalW * 0.84, height: totalH * 0.56))
        ctx.restoreGState()

        // 2. Boss Golden/Cyan Sonar Ring under the 777x Manta Ray & 500x Blue Whale
        if species == .goldenManta || species == .blueWhale {
            let auraCol = species == .goldenManta ? popYellow : popCyan
            let rad = totalW * 0.46
            ctx.setFillColor(auraCol.copy(alpha: isHit ? 0.28 : 0.10)!)
            ctx.fillEllipse(in: CGRect(x: c.x - rad, y: c.y - rad * 0.62, width: rad * 2, height: rad * 1.24))
            if isHit {
                ring(ctx, c, rad * 0.82, popYellow.copy(alpha: 0.88)!, 2.4)
            }
        }

        // 3. Draw the 4 articulated slices from tail (i=0) to head (i=3)
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: facingRight ? pitchAngle : -pitchAngle)
        if !facingRight {
            ctx.scaleBy(x: -1, y: 1)
        }

        // Trailing water bubble wake behind the tail (`x = -totalW/2`)
        if time > 0 {
            for b in 0..<2 {
                let bx = -totalW * 0.52 - CGFloat(b) * 11.0
                let by = CGFloat(sin(time * wagSpeed + phase + Double(b))) * 4.5
                circle(ctx, CGPoint(x: bx, y: by), CGFloat(2.4 - Double(b) * 0.6), comicWhite.copy(alpha: 0.55)!)
            }
        }

        // Slice 3 is the head (minimal lateral sway), Slice 0 is the tail fluke (maximum lateral sway)
        let tailWeights: [CGFloat] = [1.0, 0.52, 0.18, 0.04]
        for i in 0..<4 {
            let waveOffset = CGFloat(sin(time * wagSpeed + phase - Double(3 - i) * 0.85)) * wagAmp * tailWeights[i]
            // Overlap adjacent slices by 1.2px so no seam ever appears during sinusoidal flexing
            let x0 = -totalW * 0.5 + CGFloat(i) * sliceW - (i > 0 ? 1.2 : 0)
            let w = sliceW + (i > 0 ? 1.2 : 0)
            let destRect = CGRect(x: x0, y: -totalH * 0.5 + waveOffset, width: w, height: totalH)
            drawCGImage(ctx, sliced.slices[i], in: destRect)
        }

        // Hit golden flash ring when caught inside a laser net
        if isHit {
            ring(ctx, .zero, min(totalW, totalH) * 0.44, popYellow.copy(alpha: 0.90)!, 2.8)
        }
        ctx.restoreGState()

        // 4. Clean Multiplier Tag only on the two giant Sea Bosses (777x Manta & 500x Blue Whale);
        //    captured fish display their multiplier directly on the expanding hexagonal laser net!
        if species == .goldenManta || species == .blueWhale {
            let tagText = isHit ? "🎯 暴击捕获 ×\(species.multiplierValue)!" : species.titleBadge
            let tagW: CGFloat = 136
            let tagY = species == .blueWhale ? (c.y - totalH * 0.58) : (c.y + totalH * 0.44)
            let tagRect = CGRect(x: c.x - tagW * 0.5, y: tagY, width: tagW, height: 18)
            chamferPlaque(ctx, tagRect, text: tagText,
                          fillCol: isHit ? popYellow : inkBlack.copy(alpha: 0.90)!,
                          borderCol: isHit ? inkBlack : (species == .goldenManta ? popYellow : popCyan),
                          textCol: isHit ? inkBlack : popYellow, size: 9.2)
        }
        ctx.restoreGState()
    }

    // MARK: - Layer 3: In-Flight Plasma Shells, Hexagonal Laser Nets & 9-Turret 20/20 Convergence

    private func drawInFlightPlasmaShells(_ ctx: CGContext, time: Double) {
        for sh in shells {
            let u = CGFloat(max(0.0, min(1.0, (time - sh.spawnTime) / sh.flightDuration)))
            let cur = CGPoint(
                x: sh.startPos.x + (sh.targetPos.x - sh.startPos.x) * u,
                y: sh.startPos.y + (sh.targetPos.y - sh.startPos.y) * u
            )
            let prevU = max(0.0, u - 0.26)
            let tail = CGPoint(
                x: sh.startPos.x + (sh.targetPos.x - sh.startPos.x) * prevU,
                y: sh.startPos.y + (sh.targetPos.y - sh.startPos.y) * prevU
            )
            let col = stationBrandColor(sh.stationIndex)

            line(ctx, tail.x, tail.y, cur.x, cur.y, inkBlack, 8.5)
            line(ctx, tail.x, tail.y, cur.x, cur.y, col, 5.5)
            line(ctx, tail.x, tail.y, cur.x, cur.y, comicWhite, 2.2)
            circle(ctx, cur, 7.5, col.copy(alpha: 0.60)!)
            circle(ctx, cur, 4.5, comicWhite)
        }
    }

    private func drawExpandingLaserNets(_ ctx: CGContext, time: Double) {
        for net in nets {
            let age = time - net.spawnTime
            guard age >= 0 && age <= net.duration else { continue }
            let u = CGFloat(age / net.duration)
            let expand = min(1.0, u / 0.26)
            let fade = u < 0.65 ? 1.0 : max(0.0, 1.0 - (u - 0.65) / 0.35)

            let baseRadius: CGFloat = switch net.toolCategory {
            case .run:    64.0
            case .search: 56.0
            case .edit:   50.0
            case .read, .unknown: 46.0
            }
            let r = baseRadius * (0.35 + 0.65 * expand)
            let col = stationBrandColor(net.stationIndex)
            let cardCode = CrewPassAsset.card(at: net.cardIndex).code
            let c = net.center

            ctx.saveGState()
            let outerHex = polygonPath(center: c, radius: r, sides: 6, rotation: Double(u) * 0.7)
            let innerHex = polygonPath(center: c, radius: r * 0.55, sides: 6, rotation: -Double(u) * 0.7)

            ctx.setFillColor(col.copy(alpha: 0.22 * fade)!)
            ctx.addPath(outerHex); ctx.fillPath()

            // Hexagonal web spokes & corner nodes
            for i in 0..<6 {
                let a = Double(i) * .pi / 3.0 + Double(u) * 0.7
                let pt = CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r)
                line(ctx, c.x, c.y, pt.x, pt.y, col.copy(alpha: 0.85 * fade)!, 2.0)
                circle(ctx, pt, 3.6, popYellow.copy(alpha: fade)!)
                circle(ctx, pt, 1.8, comicWhite.copy(alpha: fade)!)
            }

            ctx.setStrokeColor(inkBlack.copy(alpha: 0.85 * fade)!)
            ctx.setLineWidth(4.0)
            ctx.addPath(outerHex); ctx.strokePath()

            ctx.setStrokeColor(col.copy(alpha: 0.95 * fade)!)
            ctx.setLineWidth(2.4)
            ctx.addPath(outerHex); ctx.strokePath()

            ctx.setStrokeColor(comicWhite.copy(alpha: 0.85 * fade)!)
            ctx.setLineWidth(1.5)
            ctx.addPath(innerHex); ctx.strokePath()

            // Crisp Floating Multiplier & Heroine Code Popup (`GM +300× [RUN]`)
            let floatY = c.y - r * 0.62 - u * 16.0
            let badgeRect = CGRect(x: c.x - 58, y: floatY - 10, width: 116, height: 20)
            chamferPlaque(ctx, badgeRect,
                          text: "\(cardCode) +×\(net.multiplier) [\(net.toolCategory.label)]",
                          fillCol: popYellow.copy(alpha: fade)!,
                          borderCol: inkBlack.copy(alpha: fade)!,
                          textCol: inkBlack.copy(alpha: fade)!, size: 9.8)
            ctx.restoreGState()
        }
    }

    /// Full-Screen `20/20` Super Tide Eruption (`九娘合围 · 万炮齐发`):
    /// All 9 AI Heroine Turrets around the 4 sides fire continuous volumetric laser beams into the center 777x Manta Boss!
    private func drawNineHeroineSuperConvergence(_ ctx: CGContext, state: AgentStageState, time: Double,
                                                 release: Bool, reducedMotion: Bool) {
        let fade: CGFloat = release ? 1.0 : CGFloat(max(0.0, 1.0 - state.phaseTime / AgentStageState.cooldownDuration))
        guard fade > 0.05 else { return }

        let bossPt = fishes.first(where: { $0.species == .goldenManta })
            .map { fishPositionAndHeading($0, time: time, release: true).pos } ?? CGPoint(x: 960, y: 240)

        ctx.saveGState()
        for sIdx in 0..<stations.count {
            let st = stations[sIdx]
            let angle = turretAngles[sIdx]
            let muzzle = CGPoint(
                x: st.pivot.x + cos(angle) * 44,
                y: st.pivot.y + sin(angle) * 44
            )
            let bCol = stationBrandColor(sIdx)
            line(ctx, muzzle.x, muzzle.y, bossPt.x, bossPt.y, bCol.copy(alpha: 0.34 * fade)!, 16.0)
            line(ctx, muzzle.x, muzzle.y, bossPt.x, bossPt.y, popYellow.copy(alpha: 0.85 * fade)!, 7.0)
            line(ctx, muzzle.x, muzzle.y, bossPt.x, bossPt.y, comicWhite.copy(alpha: 0.95 * fade)!, 3.0)
        }

        // Giant Golden Electric Octagonal Net locking the center 777x Golden Manta Boss
        let superNetR: CGFloat = 94.0 + CGFloat(sin(time * 14.0)) * 7.0
        let octPath = polygonPath(center: bossPt, radius: superNetR, sides: 8, rotation: time * 1.5)
        ctx.setFillColor(popYellow.copy(alpha: 0.20 * fade)!)
        ctx.addPath(octPath); ctx.fillPath()
        ctx.setStrokeColor(inkBlack.copy(alpha: 0.90 * fade)!)
        ctx.setLineWidth(4.5)
        ctx.addPath(octPath); ctx.strokePath()
        ctx.setStrokeColor(popYellow.copy(alpha: 0.95 * fade)!)
        ctx.setLineWidth(2.6)
        ctx.addPath(octPath); ctx.strokePath()

        let combo = state.activeCombo
        chamferPlaque(ctx, CGRect(x: 670, y: 66, width: 580, height: 30),
                      text: "🔥 九娘合围 · 万炮齐发 · \(combo.badge) [\(combo.multiplier)] 🔥",
                      fillCol: popYellow, borderCol: inkBlack, textCol: inkBlack, size: 12.0)
        ctx.restoreGState()
    }

    // MARK: - Layer 4: 9 AI Heroine Turret Stations Around All 4 Sides of the Rectangular Table

    private func drawAllNineHeroineTurretStations(_ ctx: CGContext, state: AgentStageState, agents: [AgentEntry],
                                                  time: Double, working: Bool, critical: Bool, release: Bool) {
        for sIdx in 0..<stations.count {
            let st = stations[sIdx]
            let card = CrewPassAsset.card(at: st.cardIndex)
            let brandCol = stationBrandColor(sIdx)
            let angle = turretAngles[sIdx]
            let recoilAge = turretRecoilUntil[sIdx] - time
            let recoilDist: CGFloat = recoilAge > 0 ? CGFloat(recoilAge / 0.28) * 9.5 : 0.0
            let isFiring = recoilAge > 0 || release

            // 1. Draw Rotating Turret Cannon Barrel & Riveted Brass Pedestal at `st.pivot`
            ctx.saveGState()
            ctx.translateBy(x: st.pivot.x - cos(angle) * recoilDist,
                            y: st.pivot.y - sin(angle) * recoilDist)
            // Rotate so +X points along `angle`
            ctx.rotate(by: angle)

            // Twin or Heavy Rail Barrel extending from x = 0 to x = +44
            if sIdx % 2 == 0 {
                // Twin-barrel plasma cannon
                for by in [-7.5, 7.5] as [CGFloat] {
                    let barrel = CGRect(x: 4, y: by - 5.0, width: 38, height: 10.0)
                    fill(ctx, barrel, radius: 3.5, color: inkBlack)
                    gradient(ctx, barrel.insetBy(dx: 1.8, dy: 1.8), colors: [brandCol, brassGold, brassDark])
                    stroke(ctx, barrel, radius: 3.5, color: inkBlack, width: 2.2)
                    circle(ctx, CGPoint(x: 42, y: by), 4.0, isFiring ? comicWhite : brandCol)
                }
            } else {
                // Heavy electromagnetic harpoon railgun
                let rail = CGRect(x: 4, y: -9.5, width: 40, height: 19.0)
                fill(ctx, rail, radius: 4.5, color: inkBlack)
                gradient(ctx, rail.insetBy(dx: 2.0, dy: 2.0), colors: [brandCol, brassRim, brassDark])
                stroke(ctx, rail, radius: 4.5, color: inkBlack, width: 2.4)
                for cx in [16, 26, 35] as [CGFloat] {
                    line(ctx, cx, -11, cx, 11, isFiring ? popYellow : brandCol, 2.4)
                }
                circle(ctx, CGPoint(x: 44, y: 0), 5.5, isFiring ? comicWhite : brandCol)
            }

            if isFiring {
                let muzzlePt = CGPoint(x: 48, y: 0)
                circle(ctx, muzzlePt, 14, brandCol.copy(alpha: 0.45)!)
                circle(ctx, muzzlePt, 8.5, popYellow.copy(alpha: 0.88)!)
                circle(ctx, muzzlePt, 4.5, comicWhite)
            }
            ctx.restoreGState()

            // Turret Pivot Dome + Brand Ring
            circle(ctx, CGPoint(x: st.pivot.x, y: st.pivot.y + 2), 24, inkBlack.copy(alpha: 0.80)!)
            circle(ctx, st.pivot, 22, inkBlack)
            circle(ctx, st.pivot, 19.5, isFiring ? popYellow : brassGold)
            circle(ctx, st.pivot, 15.5, panelDark)
            ring(ctx, st.pivot, 15.5, brandCol, 2.2)
            circle(ctx, st.pivot, 6.5, isFiring ? comicWhite : brandCol)

            // 2. Heroine Commander Seat Dock (`st.badgeCenter`): Clipped Portrait + Cannon Label + Score Plaque
            let portraitR: CGFloat = isFiring ? 21.0 : 19.0
            let pCenter = CGPoint(x: st.badgeCenter.x - 48, y: st.badgeCenter.y)

            // Info plaque beside the heroine portrait (wide enough so 4-char name + cannon label never clip)
            let infoRect = CGRect(x: st.badgeCenter.x - 34, y: st.badgeCenter.y - 18, width: 126, height: 36)
            chamferPlaque(ctx, infoRect, text: "",
                          fillCol: isFiring ? popYellow : inkBlack,
                          borderCol: isFiring ? inkBlack : brandCol,
                          textCol: comicWhite, size: 9.5)

            let topLine = "\(card.name)·\(st.cannonLabel)"
            let botLine = String(format: "🪙 %06d", stationScores[sIdx])
            Draw.text(ctx, topLine, x: Int(infoRect.minX + 18), y: Int(infoRect.minY + 4),
                      font: .monospacedSystemFont(ofSize: 8.8, weight: .bold),
                      color: isFiring ? inkBlack : comicWhite)
            Draw.text(ctx, botLine, x: Int(infoRect.minX + 18), y: Int(infoRect.minY + 18),
                      font: .monospacedSystemFont(ofSize: 10.0, weight: .bold),
                      color: isFiring ? inkBlack : popYellow)

            // Circular Armored Heroine Portrait Frame overlapping the left side of the seat plaque
            circle(ctx, CGPoint(x: pCenter.x + 2, y: pCenter.y + 2), portraitR + 3, inkBlack.copy(alpha: 0.80)!)
            circle(ctx, pCenter, portraitR + 3.0, inkBlack)
            circle(ctx, pCenter, portraitR + 1.5, isFiring ? popYellow : brassGold)

            let clipRect = CGRect(x: pCenter.x - portraitR, y: pCenter.y - portraitR,
                                  width: portraitR * 2, height: portraitR * 2)
            ctx.saveGState()
            ctx.addEllipse(in: clipRect)
            ctx.clip()
            drawCGImage(ctx, card.image, in: CGRect(x: pCenter.x - portraitR,
                                                    y: pCenter.y - portraitR * 1.1,
                                                    width: portraitR * 2,
                                                    height: portraitR * 2.5))
            ctx.restoreGState()
            ring(ctx, pCenter, portraitR, isFiring ? comicWhite : brandCol, 2.2)

            // 3. Mini 3D Arcade Coin Stack beside the turret (`st.coinStackPos`)
            for cIdx in 0..<3 {
                let stackPt = CGPoint(x: st.coinStackPos.x, y: st.coinStackPos.y - CGFloat(cIdx) * 4.5)
                CoinPusherRenderer.drawUnifiedArcadeToken(
                    ctx,
                    center: stackPt,
                    rx: 13.5,
                    ry: 9.5,
                    thickness: 3.0,
                    cardIndex: st.cardIndex,
                    rimColor: brandCol,
                    highlight: isFiring && cIdx == 2
                )
            }
        }
    }

    private func drawFlyingBountyCoins(_ ctx: CGContext, time: Double, release: Bool) {
        for coin in flyingCoins {
            let age = time - coin.spawnTime
            guard age >= 0 && age <= coin.duration else { continue }
            let u = CGFloat(age / coin.duration)
            let inv = 1.0 - u
            // Quadratic Bezier curve from captured fish directly to the firing heroine's seat stack!
            let x = inv * inv * coin.startPos.x + 2 * inv * u * coin.controlPt.x + u * u * coin.endPos.x
            let y = inv * inv * coin.startPos.y + 2 * inv * u * coin.controlPt.y + u * u * coin.endPos.y

            line(ctx, x, y - 10, x, y, popYellow.copy(alpha: 0.78)!, 2.6)
            circle(ctx, CGPoint(x: x, y: y - 5), 2.2, comicWhite)

            let rx: CGFloat = 14.5
            let ry: CGFloat = rx * CGFloat(0.65 + 0.25 * abs(cos(age * 15.0 + Double(coin.id))))
            CoinPusherRenderer.drawUnifiedArcadeToken(
                ctx,
                center: CGPoint(x: x, y: y),
                rx: rx,
                ry: ry,
                thickness: 3.2,
                cardIndex: coin.cardIndex,
                rimColor: release ? popYellow : coin.rimColor,
                highlight: true
            )
        }
    }

    // MARK: - Layer 5: 4-Corner Arcade Table HUD Plaques

    private func drawCornerTableHUDPlaques(_ ctx: CGContext, state: AgentStageState, time: Double,
                                           release: Bool, cooling: Bool, demo: Bool) {
        let energyVal = (release || cooling) ? 20 : state.energy
        let combo = state.activeCombo
        let recentPulse = state.pulseAt.values.contains { time - $0 < 0.85 }

        // Top-Left Corner HUD (`x: 16..312, y: 10..56`): 20/20 Energy Charge & Segmented Bar
        chamferPlaque(ctx, CGRect(x: 16, y: 10, width: 292, height: 26),
                      text: release ? "⚡ 九娘万炮齐发 · 20/20 FEVER!" : String(format: "⚡ 捕鱼台总蓄能 · %02d / 20 [%@]", energyVal, state.lastToolCategory.label),
                      fillCol: release ? popYellow : inkBlack,
                      borderCol: release ? inkBlack : popCyan,
                      textCol: release ? inkBlack : popYellow, size: 11.0)

        let barRect = CGRect(x: 18, y: 39, width: 288, height: 13)
        chamferPlaque(ctx, barRect, text: "", fillCol: inkBlack, borderCol: brassGold, textCol: comicWhite, size: 8)
        for k in 0..<20 {
            let lit = k < energyVal
            let seg = CGRect(x: barRect.minX + 5 + CGFloat(k) * 13.9, y: barRect.minY + 3.0, width: 11.8, height: 7)
            fill(ctx, seg, radius: 1.5, color: lit ? (release ? popYellow : popCyan) : panelDark)
        }

        // Top-Right Corner HUD (`x: 1612..1904, y: 10..56`): Total Table Jackpot & Combo Multiplier
        let tableTotal = stationScores.reduce(0, +)
        chamferPlaque(ctx, CGRect(x: 1612, y: 10, width: 292, height: 26),
                      text: String(format: "👑 海皇总奖池 · %07d", tableTotal),
                      fillCol: release ? popYellow : inkBlack,
                      borderCol: release ? inkBlack : popYellow,
                      textCol: release ? inkBlack : popYellow, size: 11.0)

        chamferPlaque(ctx, CGRect(x: 1612, y: 39, width: 292, height: 20),
                      text: "★ \(combo.badge) · \(combo.multiplier) ★",
                      fillCol: inkBlack, borderCol: popCyan, textCol: popCyan, size: 9.8)

        // Bottom-Left Corner Status Plaque (`x: 16..312, y: 444..470`)
        let statusStr = release
            ? "🔥 万炮齐发 · 锁定黄金魔鬼鱼 777×!"
            : (recentPulse
                ? "🚀 触发 [\(state.lastToolCategory.label)] · 累计 \(state.totalObservedCalls) 发炮弹"
                : "⚓ 9席AI娘围台 · 累计发射 \(state.totalObservedCalls) 发")
        chamferPlaque(ctx, CGRect(x: 16, y: 444, width: 292, height: 26),
                      text: statusStr,
                      fillCol: (release || recentPulse) ? popYellow : inkBlack,
                      borderCol: (release || recentPulse) ? inkBlack : popPink,
                      textCol: (release || recentPulse) ? inkBlack : comicWhite, size: 10.5)

        // Bottom-Right Corner Boss Legend / Demo Plaque (`x: 1612..1904, y: 444..470`)
        let rightBotText = demo ? "DEMO · 九娘深海捕鱼台" : "👑 魔鬼鱼777× · 巨鲸500× · 巨鲨300×"
        chamferPlaque(ctx, CGRect(x: 1612, y: 444, width: 292, height: 26),
                      text: rightBotText,
                      fillCol: inkBlack, borderCol: popYellow, textCol: popYellow, size: 10.5)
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
        let cut: CGFloat = min(7.0, rect.height * 0.26)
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
        ctx.setLineWidth(2.6)
        ctx.addPath(outerPath)
        ctx.strokePath()

        let innerRect = rect.insetBy(dx: 2.6, dy: 2.6)
        let innerPath = chamferPath(innerRect, cut: max(2.0, cut - 1.8))
        ctx.saveGState()
        ctx.addPath(innerPath)
        ctx.clip()
        if fillCol == popYellow || fillCol == popPink || fillCol == popCyan || fillCol == popOrange {
            gradient(ctx, innerRect, colors: [fillCol, fillCol.copy(alpha: 0.82)!])
        } else {
            gradient(ctx, innerRect, colors: [gunmetalHi, gunmetalLo])
        }
        ctx.restoreGState()

        ctx.setStrokeColor(borderCol.copy(alpha: 0.88)!)
        ctx.setLineWidth(1.4)
        ctx.addPath(innerPath)
        ctx.strokePath()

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
