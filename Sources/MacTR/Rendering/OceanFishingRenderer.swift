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

        var catchProbability: Double {
            switch self {
            case .goldenManta:     0.28
            case .blueWhale:       0.35
            case .hammerheadShark: 0.48
            case .swordfish:       0.60
            case .seaTurtle:       0.68
            case .clownfish:       0.84
            }
        }
    }

    private enum FishRarityVariant: Int, CaseIterable {
        case normal = 0
        case golden24K = 1       // 24K 纯金鱼 (2×)
        case rubyFlame = 2       // 赤焰红莲稀有鱼 (3×)
        case crystalDiamond = 3  // 冰晶钻石稀有鱼 (3×)
        case amethystPhantom = 4 // 紫晶幽冥稀有鱼 (4×)

        var multiplierBoost: Int {
            switch self {
            case .normal:          1
            case .golden24K:       2
            case .rubyFlame:       3
            case .crystalDiamond:  3
            case .amethystPhantom: 4
            }
        }

        var badgePrefix: String {
            switch self {
            case .normal:          ""
            case .golden24K:       "🌟黄金"
            case .rubyFlame:       "🔥赤焰"
            case .crystalDiamond:  "💎冰晶"
            case .amethystPhantom: "🔮紫晶"
            }
        }
    }

    private enum TideStage {
        case freeSwim
        case clearing(nextPattern: FishMatrixPattern, progress: Double) // 0..1 over 2.4s: old fish sprint off-screen as wave sweeps!
        case marching(pattern: FishMatrixPattern, progress: Double)     // 0..1 over 12.0s: synchronized parade glides across from off-screen!
    }

    private enum FishMatrixPattern: Int {
        case none = 0
        case doubleHelixParade = 1 // 双螺旋奇珍鱼阵
        case diamondEscort     = 2 // 帝王三列黄金护卫阵
        case concentricRing    = 3 // 深海同心圆奇珍风暴阵

        var bannerTitle: String {
            switch self {
            case .none:              ""
            case .doubleHelixParade: "🌊 鱼潮巡游 · 双螺旋奇珍鱼阵 (黄金/赤焰/冰晶/紫晶齐出!)"
            case .diamondEscort:     "👑 鱼潮巡游 · 帝王三列护卫大阵 (稀有鱼种全员高倍!)"
            case .concentricRing:    "🌀 鱼潮巡游 · 深海双环奇珍风暴阵 (锁定海皇高倍悬赏!)"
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
        var species: FishSpecies
        var x: CGFloat
        var y: CGFloat
        var baseY: CGFloat
        var speedX: CGFloat
        var ampY: CGFloat
        var freqY: Double
        var phase: Double
        var scale: CGFloat
        var variant: FishRarityVariant // normal / 24K golden / ruby flame / crystal diamond / amethyst phantom!
        var hitUntil: Double
        var escapedUntil: Double       // When fish breaks free from a torpedo shockwave, flashes & sprints forward!
        var caughtAt: Double?          // When caught, spins/shrinks into the torpedo vortex over 0.65s then respawns!
        var caughtCenter: CGPoint
        var formationSlot: Int?        // Non-nil during synchronized Fish Matrix Parade
    }

    private struct PlasmaShell {
        let id: Int
        let stationIndex: Int
        let cardIndex: Int
        let toolCategory: AgentToolCategory
        let weaponTier: Int            // 1 = Single Torpedo, 2 = Twin Torpedo, 3 = Triple Heavy Warhead, 4 = Quad Nuclear Torpedo!
        let laneOffset: CGFloat        // Parallel offset for twin/triple/quad torpedo salvos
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
        let weaponTier: Int
        let multiplier: Int
        let didCatch: Bool
        let variant: FishRarityVariant
        let spawnTime: Double
        let duration: Double
    }

    private struct FlyingBountyCoin {
        let id: Int
        let startPos: CGPoint
        let endPos: CGPoint
        let controlPt: CGPoint
        let stationIndex: Int
        let cardIndex: Int
        let variant: FishRarityVariant
        let amount: Int                // Total score value carried by this burst (`+3000`, `+7770`)
        let isLeadScoreBanner: Bool    // Renders the large arcade pop-in `+3000` Golden Score Banner that hovers then flies to the turret!
        let spawnTime: Double
        let hoverDuration: Double      // Seconds to pop-up & hover at the catch site before zipping to the turret!
        let flightDuration: Double
    }

    // 4-slice pre-cropped images for all 5 rarity variants (normal, 24K gold, ruby flame, crystal diamond, amethyst phantom)
    private struct SlicedFishSprite {
        let variantSlices: [FishRarityVariant: [CGImage]]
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
    private var totalCaughtCount: Int = 0
    private var totalEscapedCount: Int = 0
    private var currentTideStage: TideStage = .freeSwim
    private var activeMatrixPattern: FishMatrixPattern = .none
    private var matrixPhaseProgress: Double = 0.0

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
        var map: [FishRarityVariant: [CGImage]] = [:]
        for variant in FishRarityVariant.allCases {
            let tinted = (variant == .normal) ? img : (makeRarityFishVariant(from: img, variant: variant) ?? img)
            var strips: [CGImage] = []
            for i in 0..<count {
                let x0 = Int(Double(i) * Double(w) / Double(count))
                let x1 = Int(Double(i + 1) * Double(w) / Double(count))
                let rect = CGRect(x: x0, y: 0, width: max(1, x1 - x0), height: h)
                if let cropped = tinted.cropping(to: rect) {
                    strips.append(cropped)
                }
            }
            map[variant] = strips
        }
        return SlicedFishSprite(variantSlices: map)
    }

    /// Creates gleaming rare marine fish variants (24K Gold, Ruby Flame, Crystal Diamond, Amethyst Phantom)
    /// while preserving crisp comic ink outlines and alpha channels.
    private static func makeRarityFishVariant(from img: CGImage, variant: FishRarityVariant) -> CGImage? {
        let w = img.width
        let h = img.height
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: w, height: h,
            bitsPerComponent: 8, bytesPerRow: w * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = ctx.data else { return nil }

        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        let ptr = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        let total = w * h * 4
        var idx = 0
        while idx < total {
            let a = ptr[idx + 3]
            if a > 12 {
                let r = Double(ptr[idx])
                let g = Double(ptr[idx + 1])
                let b = Double(ptr[idx + 2])
                let lum = 0.299 * r + 0.587 * g + 0.114 * b
                if lum > 30 {
                    let norm = min(1.0, (lum - 30.0) / 215.0)
                    let curve = pow(norm, 0.78)
                    let (nr, ng, nb): (Double, Double, Double) = switch variant {
                    case .normal:
                        (r, g, b)
                    case .golden24K:
                        (min(255.0, 148.0 + curve * 107.0),
                         min(255.0, 96.0  + curve * 144.0),
                         min(255.0, 14.0  + curve * 76.0))
                    case .rubyFlame:
                        (min(255.0, 165.0 + curve * 90.0),
                         min(255.0, 24.0  + curve * 135.0),
                         min(255.0, 42.0  + curve * 85.0))
                    case .crystalDiamond:
                        (min(255.0, 35.0  + curve * 195.0),
                         min(255.0, 145.0 + curve * 110.0),
                         min(255.0, 185.0 + curve * 70.0))
                    case .amethystPhantom:
                        (min(255.0, 118.0 + curve * 125.0),
                         min(255.0, 28.0  + curve * 110.0),
                         min(255.0, 168.0 + curve * 87.0))
                    }
                    let aScale = Double(a) / 255.0
                    ptr[idx]     = UInt8(nr * aScale)
                    ptr[idx + 1] = UInt8(ng * aScale)
                    ptr[idx + 2] = UInt8(nb * aScale)
                }
            }
            idx += 4
        }
        return ctx.makeImage()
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

        let specs: [(FishSpecies, CGFloat, CGFloat, CGFloat, CGFloat, Double, Double, CGFloat, FishRarityVariant)] = [
            // 1. Center-stage Bosses: Golden Emperor Manta Ray (777x) & Deep-Sea Blue Whale (500x)
            (.goldenManta,     920,  254,  34, 14, 1.25, 0.4, 1.05, .golden24K),
            (.blueWhale,       1420, 134, -38, 10, 1.05, 1.8, 1.02, .normal),

            // 2. Apex Predators: 3 Great Hammerhead Sharks (300x) & 3 Blue Marlins / Swordfish (150x)
            (.hammerheadShark, 520,  322,  52, 12, 1.55, 0.9, 0.96, .golden24K),
            (.hammerheadShark, 1380, 336, -48, 12, 1.45, 3.1, 0.92, .rubyFlame),
            (.hammerheadShark, 840,  165,  46, 11, 1.50, 2.0, 0.90, .normal),
            (.swordfish,       680,  118,  68,  9, 1.85, 2.2, 0.95, .crystalDiamond),
            (.swordfish,       1160, 356, -64, 10, 1.75, 4.0, 0.92, .golden24K),
            (.swordfish,       390,  275,  62,  9, 1.80, 1.1, 0.90, .normal),

            // 3. 5 Sea Turtles (Emerald, 24K Gold, Crystal Diamond, Amethyst Phantom)
            (.seaTurtle,       420,  188,  36, 12, 1.35, 0.5, 0.94, .normal),
            (.seaTurtle,       1360, 215, -34, 12, 1.40, 2.7, 0.94, .golden24K),
            (.seaTurtle,       860,  344,  38, 10, 1.30, 4.5, 0.88, .amethystPhantom),
            (.seaTurtle,       620,  136, -35, 11, 1.32, 1.6, 0.90, .normal),
            (.seaTurtle,       1190, 178,  37, 11, 1.38, 3.4, 0.90, .crystalDiamond),

            // 4. 16 Vibrant Reef Fish (Normal, 24K Gold, Ruby Flame, Crystal Diamond, Amethyst Phantom)
            (.clownfish,       310,  102,  62,  8, 2.30, 0.2, 0.86, .normal),
            (.clownfish,       365,  122,  62,  8, 2.30, 0.8, 0.80, .golden24K),
            (.clownfish,       430,  108,  62,  8, 2.30, 1.4, 0.82, .rubyFlame),
            (.clownfish,       650,  248, -58,  9, 2.10, 1.5, 0.85, .normal),
            (.clownfish,       705,  266, -58,  9, 2.10, 2.1, 0.78, .crystalDiamond),
            (.clownfish,       760,  242, -58,  9, 2.10, 2.7, 0.82, .golden24K),
            (.clownfish,       980,  104, -66,  7, 2.40, 3.0, 0.84, .amethystPhantom),
            (.clownfish,       1045, 126, -66,  7, 2.40, 3.6, 0.80, .normal),
            (.clownfish,       1110, 108, -66,  7, 2.40, 4.2, 0.82, .golden24K),
            (.clownfish,       1420, 128,  60,  8, 2.20, 3.8, 0.86, .normal),
            (.clownfish,       1485, 146,  60,  8, 2.20, 4.4, 0.78, .rubyFlame),
            (.clownfish,       1550, 124,  60,  8, 2.20, 5.0, 0.82, .normal),
            (.clownfish,       1190, 286,  56,  9, 2.15, 5.1, 0.84, .crystalDiamond),
            (.clownfish,       1255, 308,  56,  9, 2.15, 5.7, 0.80, .golden24K),
            (.clownfish,       520,  362, -60,  8, 2.25, 0.9, 0.84, .normal),
            (.clownfish,       1590, 332, -60,  8, 2.25, 2.4, 0.84, .amethystPhantom)
        ]

        for (idx, spec) in specs.enumerated() {
            fishes.append(SwimmingFish(
                id: nextID(),
                species: spec.0,
                x: spec.1,
                y: spec.2,
                baseY: spec.2,
                speedX: spec.3,
                ampY: spec.4,
                freqY: spec.5,
                phase: spec.6,
                scale: spec.7,
                variant: spec.8,
                hitUntil: -10,
                escapedUntil: -10,
                caughtAt: nil,
                caughtCenter: CGPoint(x: spec.1, y: spec.2),
                formationSlot: idx
            ))
        }
    }

    private func nextID() -> Int {
        defer { nextEntityID += 1 }
        return nextEntityID
    }

    private func weaponTier(for state: AgentStageState, release: Bool) -> Int {
        if release || state.phase == .cooling { return 4 }
        if state.energy >= 13 { return 3 }
        if state.energy >= 6  { return 2 }
        return 1
    }

    private func evaluateTideStage(at time: Double, state: AgentStageState, release: Bool) -> TideStage {
        if release {
            return .marching(pattern: .concentricRing, progress: min(1.0, state.phaseTime / AgentStageState.eruptionDuration))
        }
        // Full 36-second natural arcade cycle:
        //   0.0s ..  3.8s (`clearing`): Wave sweeps across; existing scattered fish swim all the way off-screen (`x > 1880`) and do NOT respawn!
        //   3.8s .. 18.8s (`marching`): Synchronized formation enters from off-screen, marches across, and swims COMPLETELY off the opposite edge (`progress = 0 -> 1`)!
        //  18.8s .. 36.0s (`freeSwim`): Scattered fish naturally re-enter from both edges!
        let period = 36.0
        let clearDur = 3.8
        let marchDur = 15.0
        let shifted = time + 32.2
        let cycleIdx = Int(floor(shifted / period))
        let inCycle = shifted - Double(cycleIdx) * period
        let patterns: [FishMatrixPattern] = [.doubleHelixParade, .diamondEscort, .concentricRing]
        let pat = patterns[abs(cycleIdx) % patterns.count]

        if inCycle < clearDur {
            return .clearing(nextPattern: pat, progress: inCycle / clearDur)
        } else if inCycle < clearDur + marchDur {
            return .marching(pattern: pat, progress: (inCycle - clearDur) / marchDur)
        } else {
            return .freeSwim
        }
    }

    private func matrixSlotPosition(pattern: FishMatrixPattern, slot: Int, total: Int, progress: Double, time: Double) -> (pos: CGPoint, velAngle: CGFloat, facingRight: Bool) {
        let u = CGFloat(progress)
        switch pattern {
        case .doubleHelixParade:
            // Enters completely from Left off-screen (`leadX = 60` at u=0, so even lead slot is at x=150 under left bezel)
            // and swims ALL THE WAY OFF the Right edge (`leadX = 2960` at u=1, so even tail rank=13 is at x=1972 off-screen)!
            let leadX: CGFloat = 60.0 + u * 2900.0
            if slot == 0 {
                return (CGPoint(x: leadX + 85, y: 240 + CGFloat(sin(time * 2.6)) * 12), 0, true)
            } else if slot == 1 {
                return (CGPoint(x: leadX - 95, y: 240 - CGFloat(sin(time * 2.6)) * 12), 0, true)
            }
            let strand = slot % 2
            let rank = (slot - 2) / 2
            let fx = leadX - 180.0 - CGFloat(rank) * 76.0
            let waveArg = Double(rank) * 0.58 - time * 3.6 + (strand == 0 ? 0.0 : .pi)
            let fy: CGFloat = 240.0 + CGFloat(sin(waveArg)) * 116.0
            let slope = CGFloat(cos(waveArg)) * 0.34
            return (CGPoint(x: fx, y: fy), slope, true)

        case .diamondEscort:
            // Enters completely from Right off-screen (`apexX = 1860` at u=0)
            // and swims ALL THE WAY OFF the Left edge (`apexX = -980` at u=1, so even rear guard is at x=-140 off-screen)!
            let apexX: CGFloat = 1860.0 - u * 2840.0
            let centerY: CGFloat = 240.0
            if slot == 0 {
                return (CGPoint(x: apexX, y: centerY), 0, false)
            } else if slot == 1 {
                return (CGPoint(x: apexX + 280, y: centerY), 0, false)
            }
            let idx = slot - 2
            if idx < 12 {
                let pair = idx / 2 + 1
                let isTop = (idx % 2 == 0)
                let vx = apexX + CGFloat(pair) * 74.0
                let vy = centerY + (isTop ? -1.0 : 1.0) * CGFloat(pair) * 23.0
                return (CGPoint(x: vx, y: vy), 0, false)
            } else {
                let col = (idx - 12) / 2
                let isTop = (idx % 2 == 0)
                let gx = apexX + 40.0 + CGFloat(col) * 86.0
                let gy = centerY + (isTop ? -140.0 : 140.0)
                return (CGPoint(x: gx, y: gy), 0, false)
            }

        case .concentricRing, .none:
            // Smoothly glides in from Left off-screen (`cx = -320 -> 960` during u = 0..0.22),
            // revolves in the center tank (`u = 0.22..0.78`), then glides completely off Right (`cx = 960 -> 2240` during u = 0.78..1.0)!
            let slideX: CGFloat
            if u < 0.22 {
                let p = u / 0.22
                let ease = 1.0 - (1.0 - p) * (1.0 - p)
                slideX = -1280.0 * (1.0 - ease)
            } else if u > 0.78 {
                let p = (u - 0.78) / 0.22
                let ease = p * p
                slideX = 1280.0 * ease
            } else {
                slideX = 0.0
            }
            let cx: CGFloat = 960.0 + slideX
            let cy: CGFloat = 240.0
            if slot == 0 {
                return (CGPoint(x: cx - 75, y: cy), CGFloat(sin(time * 2.5)) * 0.12, true)
            } else if slot == 1 {
                return (CGPoint(x: cx + 85, y: cy), -CGFloat(sin(time * 2.5)) * 0.12, false)
            }
            let isInner = slot <= 11
            let countInRing = isInner ? 10 : max(1, total - 12)
            let idxInRing = isInner ? (slot - 2) : (slot - 12)
            let dir: Double = isInner ? 1.0 : -1.0
            let baseA = Double(idxInRing) * (.pi * 2.0 / Double(countInRing)) + time * 0.95 * dir
            let rx: CGFloat = isInner ? 245.0 : 455.0
            let ry: CGFloat = isInner ? 96.0  : 148.0
            let fx = cx + CGFloat(cos(baseA)) * rx
            let fy = cy + CGFloat(sin(baseA)) * ry
            let vx = -sin(baseA) * Double(rx) * dir + (u < 0.22 || u > 0.78 ? 380.0 : 0.0)
            let vy =  cos(baseA) * Double(ry) * dir
            let facingRight = vx >= 0
            let pitch = CGFloat(atan2(vy, abs(vx) + 30.0)) * 0.42
            return (CGPoint(x: fx, y: fy), pitch, facingRight)
        }
    }

    private func paradeVariant(forSlot slot: Int, pattern: FishMatrixPattern) -> FishRarityVariant {
        if slot == 0 { return .golden24K }
        if slot == 1 { return .crystalDiamond }
        return switch (slot + pattern.rawValue) % 4 {
        case 0: .golden24K
        case 1: .rubyFlame
        case 2: .crystalDiamond
        default: .amethystPhantom
        }
    }

    private func fishPositionAndHeading(_ f: SwimmingFish, time: Double, release: Bool) -> (pos: CGPoint, velAngle: CGFloat, facingRight: Bool) {
        if let cAt = f.caughtAt {
            let age = max(0.0, time - cAt)
            // Stage 1 (0..0.38s): Electric Hit-Stop Stiffening (`僵直抽搐` — rapid horizontal micro-shudder at impact spot!)
            if age < 0.38 {
                let jitterX = CGFloat(sin(age * 95.0)) * 6.5
                let jitterY = CGFloat(cos(age * 82.0)) * 3.5
                let stiffAngle = CGFloat(sin(age * 70.0)) * 0.18
                return (CGPoint(x: f.caughtCenter.x + jitterX, y: f.caughtCenter.y + jitterY), stiffAngle, f.speedX >= 0)
            }
            // Stage 2 (0.38..0.85s): Golden Coin-Burst Spin (`爆金旋转转化` — spins into a golden burst & transforms into flying score!)
            let spinProgress = CGFloat((age - 0.38) / 0.47)
            let spinAngle = spinProgress * .pi * 4.5
            return (f.caughtCenter, spinAngle, f.speedX >= 0)
        }

        if case .marching(let pattern, let progress) = currentTideStage, let slot = f.formationSlot {
            return matrixSlotPosition(pattern: pattern, slot: slot, total: fishes.count,
                                      progress: progress, time: time)
        }

        let facingRight = f.speedX >= 0
        let vy = CGFloat(cos(time * f.freqY + f.phase) * f.freqY) * f.ampY
        let pitch = atan2(vy, abs(f.speedX) + 20) * 0.42
        return (CGPoint(x: f.x, y: f.y), pitch, facingRight)
    }

    private func randomRarityVariant(seed: Int, species: FishSpecies) -> FishRarityVariant {
        if species == .goldenManta { return .golden24K }
        return switch abs(seed) % 9 {
        case 0, 1: .golden24K
        case 2:    .rubyFlame
        case 3:    .crystalDiamond
        case 4:    .amethystPhantom
        default:   .normal
        }
    }

    private func updateTableSimulation(state: AgentStageState, agents: [AgentEntry], time: Double,
                                       working: Bool, release: Bool, reducedMotion: Bool) {
        seedMarineFishesIfNeeded()

        let dt = min(0.12, max(0.0, time - (lastSimTime ?? time)))
        lastSimTime = time

        let prevStage = currentTideStage
        let stage = evaluateTideStage(at: time, state: state, release: release)
        currentTideStage = stage
        switch stage {
        case .freeSwim:
            activeMatrixPattern = .none
            matrixPhaseProgress = 0.0
        case .clearing(_, let p):
            activeMatrixPattern = .none
            matrixPhaseProgress = p
        case .marching(let pat, let p):
            activeMatrixPattern = pat
            matrixPhaseProgress = p
        }

        // When transitioning from `.marching` back to `.freeSwim` (after the formation has swum all the way off-screen!),
        // stagger the fish just outside both left and right edges so they naturally swim back into the tank!
        if case .marching(_, _) = prevStage, case .freeSwim = stage {
            for i in fishes.indices {
                let fromLeft = (i % 2 == 0)
                let stagger = CGFloat((i / 2) * 58)
                fishes[i].x = fromLeft ? (135.0 - stagger) : (1785.0 + stagger)
                fishes[i].speedX = abs(fishes[i].speedX) * (fromLeft ? 1.0 : -1.0)
                fishes[i].y = fishes[i].baseY
                fishes[i].variant = randomRarityVariant(seed: fishes[i].id + Int(time), species: fishes[i].species)
            }
        }

        let tankMinX: CGFloat = 140
        let tankMaxX: CGFloat = 1780
        for i in fishes.indices {
            if let cAt = fishes[i].caughtAt {
                // Full 0.85s capture animation (0.38s electric stiffening + 0.47s golden score burst), then respawn off-screen!
                if time - cAt >= 0.85 {
                    fishes[i].caughtAt = nil
                    // Only respawn at the tank edge during freeSwim; during clearing/marching keep off-screen!
                    let enterFromLeft = (fishes[i].id + Int(time * 10)) % 2 == 0
                    fishes[i].x = enterFromLeft ? (tankMinX - 80) : (tankMaxX + 80)
                    fishes[i].speedX = abs(fishes[i].speedX) * (enterFromLeft ? 1.0 : -1.0)
                    fishes[i].baseY = 92.0 + CGFloat((fishes[i].id * 47 + Int(time * 13)) % 280)
                    fishes[i].y = fishes[i].baseY
                    fishes[i].variant = randomRarityVariant(seed: fishes[i].id + totalCaughtCount, species: fishes[i].species)
                }
                continue
            }

            switch stage {
            case .clearing(_, let clearProg):
                // Phase 1 of Fish Tide: Existing fish accelerate in their natural direction (or swept ahead of the wave)
                // and swim COMPLETELY off-screen (`x < 60` or `x > 1860`) without wrapping back!
                let waveX: CGFloat = 180.0 + CGFloat(clearProg) * 1640.0
                if fishes[i].x < waveX + 40 {
                    // Wave pushes any remaining fish smoothly ahead of the foam crest off the right edge!
                    fishes[i].speedX = abs(fishes[i].speedX)
                    fishes[i].x = max(fishes[i].x + 560.0 * CGFloat(dt), waveX + 18.0)
                } else {
                    fishes[i].speedX = abs(fishes[i].speedX)
                    fishes[i].x += 520.0 * CGFloat(dt)
                }
                fishes[i].y = fishes[i].baseY + CGFloat(sin(time * fishes[i].freqY * 2.4 + fishes[i].phase)) * (fishes[i].ampY * 0.45)

            case .marching(let pat, let prog):
                // Phase 2 of Fish Tide: Synchronized multi-rarity parade enters from off-screen and marches all the way out the other side!
                if let slot = fishes[i].formationSlot {
                    let mPos = matrixSlotPosition(pattern: pat, slot: slot, total: fishes.count,
                                                  progress: prog, time: time)
                    fishes[i].x = mPos.pos.x
                    fishes[i].y = mPos.pos.y
                    fishes[i].variant = paradeVariant(forSlot: slot, pattern: pat)
                }

            case .freeSwim:
                if !reducedMotion {
                    // Hit-stop slowdown when struck by a torpedo (`hitUntil > time` and not escaping)
                    let isStruck = (time < fishes[i].hitUntil) && (time >= fishes[i].escapedUntil)
                    let sprintBoost: CGFloat = isStruck ? 0.15 : ((time < fishes[i].escapedUntil) ? 2.85 : 1.0)
                    fishes[i].x += fishes[i].speedX * sprintBoost * CGFloat(dt)
                    if fishes[i].x > tankMaxX + 60 && fishes[i].speedX > 0 {
                        fishes[i].x = tankMinX - 40
                        fishes[i].variant = randomRarityVariant(seed: fishes[i].id + Int(time), species: fishes[i].species)
                    } else if fishes[i].x < tankMinX - 60 && fishes[i].speedX < 0 {
                        fishes[i].x = tankMaxX + 40
                        fishes[i].variant = randomRarityVariant(seed: fishes[i].id + Int(time), species: fishes[i].species)
                    }
                    let wagFreq = (time < fishes[i].escapedUntil) ? fishes[i].freqY * 2.2 : fishes[i].freqY
                    fishes[i].y = fishes[i].baseY + CGFloat(sin(time * wagFreq + fishes[i].phase)) * fishes[i].ampY
                }
            }
        }

        if lastObservedCalls < 0 {
            lastObservedCalls = state.totalObservedCalls
        }

        // 1. Real AI Tool Call Pulses -> Trigger the corresponding Heroine's Turret + 1 Cooperative Partner Turret!
        let curTier = weaponTier(for: state, release: release)
        if state.totalObservedCalls > lastObservedCalls {
            let delta = min(4, state.totalObservedCalls - lastObservedCalls)
            for d in 0..<delta {
                let seq = lastObservedCalls + d + 1
                let kind = (d == delta - 1) ? state.lastPulseKind : [AgentKind.gemini, .codex, .claude][seq % 3]
                let cat = state.lastToolCategory

                // Primary firing station: map tool call to one of the 9 heroine stations (all 4 sides participate!)
                let pickedCard = AgentStageState.pickCardIndex(toolID: "t-\(seq)", category: cat, kind: kind, seq: seq)
                let primaryStationIdx = stations.firstIndex(where: { $0.cardIndex == pickedCard }) ?? (seq % 9)
                fireTurretShell(stationIndex: primaryStationIdx, category: cat, tier: curTier, seq: seq, time: time, release: release)

                // Also fire the main agent turret on the bottom edge if primary was on top/left/right, or vice versa!
                let bottomAgentStation = switch kind {
                case .gemini: 0
                case .codex:  1
                case .claude: 2
                }
                if bottomAgentStation != primaryStationIdx {
                    fireTurretShell(stationIndex: bottomAgentStation, category: cat, tier: curTier, seq: seq + 3, time: time, release: release)
                }
            }
            lastObservedCalls = state.totalObservedCalls
        } else if working && !reducedMotion {
            // While agents are actively working between tool completions, perimeter heroine stations keep up lively arcade crossfire
            let tick = Int(time * 2.2)
            if tick != ambientFireTick {
                ambientFireTick = tick
                let sIdx = (tick * 4 + 3) % 9
                fireTurretShell(stationIndex: sIdx, category: state.lastToolCategory, tier: curTier, seq: tick, time: time, release: release)
            }
        }

        // 2. Advance in-flight torpedo salvos & trigger sonar shockwave nets + parabolic golden ingots/gems back to the firing station!
        var activeShells: [PlasmaShell] = []
        for sh in shells {
            if time - sh.spawnTime >= sh.flightDuration {
                triggerNetAndBountyToStation(from: sh, at: time)
            } else {
                activeShells.append(sh)
            }
        }
        shells = activeShells

        // 3. During 20/20 FEVER Eruption, rain 24K Gold Ingots & Rarity Gems from the center 777x Manta Boss out to ALL 9 stations!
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
                let rarities: [FishRarityVariant] = [.golden24K, .rubyFlame, .crystalDiamond, .amethystPhantom]
                flyingCoins.append(FlyingBountyCoin(
                    id: nextID(),
                    startPos: bossPos,
                    endPos: st.coinStackPos,
                    controlPt: mid,
                    stationIndex: sIdx,
                    cardIndex: st.cardIndex,
                    variant: rarities[abs(tick) % rarities.count],
                    amount: 7770,
                    isLeadScoreBanner: abs(tick) % 3 == 0,
                    spawnTime: time,
                    hoverDuration: 0.18,
                    flightDuration: 0.58
                ))
            }
        }

        nets.removeAll { time - $0.spawnTime > $0.duration }
        flyingCoins.removeAll { time - $0.spawnTime > ($0.hoverDuration + $0.flightDuration) }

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

    /// Fires a multi-tube underwater torpedo salvo (`1..4` parallel torpedoes depending on energy `tier`)!
    private func fireTurretShell(stationIndex sIdx: Int, category: AgentToolCategory, tier: Int,
                                 seq: Int, time: Double, release: Bool) {
        let st = stations[sIdx]
        turretRecoilUntil[sIdx] = time + 0.28

        // Pick an active (not-yet-caught) fish in the tank to target
        let availableFishes = fishes.filter { $0.caughtAt == nil && $0.x >= 210 && $0.x <= 1710 }
        guard !availableFishes.isEmpty else { return }
        let targetFish: SwimmingFish
        if release, let manta = availableFishes.first(where: { $0.species == .goldenManta }) {
            targetFish = manta
        } else {
            // Prefer fish within comfortable range of this station
            let sortedByDist = availableFishes.sorted { f1, f2 in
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

        // Parallel lane offsets perpendicular to `aimAngle` so upgraded turrets fire 1, 2, 3, or 4 parallel torpedoes!
        let laneOffsets: [CGFloat] = switch tier {
        case 1:  [0.0]
        case 2:  [-8.0, 8.0]
        case 3:  [-12.0, 0.0, 12.0]
        default: [-16.5, -5.5, 5.5, 16.5]
        }
        let perpX = -sin(aimAngle)
        let perpY =  cos(aimAngle)
        let effMult = targetFish.species.multiplierValue * targetFish.variant.multiplierBoost

        for (tIdx, lane) in laneOffsets.enumerated() {
            let muzzleTip = CGPoint(
                x: st.pivot.x + cos(aimAngle) * 44.0 + perpX * lane,
                y: st.pivot.y + sin(aimAngle) * 44.0 + perpY * lane
            )
            let targetPt = CGPoint(
                x: impactPos.x + perpX * lane * 1.15,
                y: impactPos.y + perpY * lane * 1.15
            )
            shells.append(PlasmaShell(
                id: nextID(),
                stationIndex: sIdx,
                cardIndex: st.cardIndex,
                toolCategory: category,
                weaponTier: tier,
                laneOffset: lane,
                startPos: muzzleTip,
                targetPos: targetPt,
                targetFishID: targetFish.id,
                multiplier: effMult,
                spawnTime: time + Double(tIdx) * 0.015,
                flightDuration: flightDur
            ))
        }
    }

    private func triggerNetAndBountyToStation(from shell: PlasmaShell, at time: Double) {
        // For multi-barrel torpedo salvos, only the primary center/first torpedo evaluates the catch & spawns the main popup!
        let isLeadTorpedo = (shell.weaponTier == 1)
            || (shell.weaponTier == 2 && shell.laneOffset < 0)
            || (shell.weaponTier == 3 && abs(shell.laneOffset) < 1.0)
            || (shell.weaponTier >= 4 && abs(shell.laneOffset + 5.5) < 1.0)

        guard isLeadTorpedo else { return }

        let st = stations[shell.stationIndex]
        var didCatch = false
        var caughtVariant: FishRarityVariant = .normal
        var impactCenter = shell.targetPos

        if let idx = fishes.firstIndex(where: { $0.id == shell.targetFishID }) {
            impactCenter = CGPoint(x: fishes[idx].x, y: fishes[idx].y)
            caughtVariant = fishes[idx].variant

            // Evaluate Catch vs Struggle/Break-Free (`挣脱`)!
            // Higher torpedo tier (`weaponTier 2..4`) and `RUN` tool category boost armor penetration against giant sharks/whales!
            let toolBonus: Double = (shell.toolCategory == .run) ? 0.20 : (shell.toolCategory == .edit ? 0.10 : 0.0)
            let tierBonus: Double = Double(shell.weaponTier - 1) * 0.08
            let matrixBonus: Double = (activeMatrixPattern != .none) ? 0.12 : 0.0
            let prob = min(0.94, fishes[idx].species.catchProbability + toolBonus + tierBonus + matrixBonus)
            let roll = Double((shell.id * 37 + idx * 19 + totalCaughtCount * 11) % 100) / 100.0

            if fishes[idx].caughtAt == nil && roll < prob {
                didCatch = true
                fishes[idx].caughtAt = time
                fishes[idx].caughtCenter = impactCenter
                fishes[idx].hitUntil = time + 0.72
                totalCaughtCount += 1
            } else {
                // Fish breaks free (`挣脱!`) — flashes red/white and sprints forward!
                didCatch = false
                fishes[idx].hitUntil = time + 0.35
                fishes[idx].escapedUntil = time + 0.95
                totalEscapedCount += 1
            }
        }

        nets.append(LaserNetBurst(
            id: nextID(),
            center: impactCenter,
            stationIndex: shell.stationIndex,
            cardIndex: shell.cardIndex,
            toolCategory: shell.toolCategory,
            weaponTier: shell.weaponTier,
            multiplier: shell.multiplier,
            didCatch: didCatch,
            variant: caughtVariant,
            spawnTime: time,
            duration: didCatch ? 0.84 : 0.62
        ))

        // ONLY award score & spawn gleaming 24K Gold Ingots / Faceted Gems + Arcade Score Banner when the fish is ACTUALLY CAUGHT (`didCatch == true`)!
        guard didCatch else { return }

        let totalBounty = shell.multiplier * 10 * max(1, shell.weaponTier)
        stationScores[shell.stationIndex] = min(999_999, stationScores[shell.stationIndex] + totalBounty)
        let ingotCount = (caughtVariant != .normal || shell.weaponTier >= 3) ? 5 : 4

        // Spawn right as the fish finishes its 0.36s electric stiffening (`僵直抽搐`) and bursts into gold & score!
        let burstStart = time + 0.34
        for k in 0..<ingotCount {
            let offset = CGFloat(k - ingotCount / 2) * 16
            let start = CGPoint(x: impactCenter.x + offset, y: impactCenter.y + CGFloat(k % 2) * 8)
            let end = st.coinStackPos
            let mid = CGPoint(
                x: (start.x + end.x) * 0.5 + CGFloat(k - 1) * 24,
                y: min(start.y, end.y) - 44
            )
            flyingCoins.append(FlyingBountyCoin(
                id: nextID(),
                startPos: start,
                endPos: end,
                controlPt: mid,
                stationIndex: shell.stationIndex,
                cardIndex: shell.cardIndex,
                variant: caughtVariant,
                amount: totalBounty,
                isLeadScoreBanner: k == 0,
                spawnTime: burstStart + Double(k) * 0.042,
                hoverDuration: k == 0 ? 0.32 : 0.14,
                flightDuration: 0.60
            ))
        }
    }

    // MARK: - Layer 1: Top-Down Water Caustic Ripples, Tide Clearing Wave & Formation Tracks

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

        // Golden Formation Guide Tracks when the Concentric Ring Fish Matrix Parade is active!
        if activeMatrixPattern == .concentricRing {
            let c = CGPoint(x: 960, y: 240)
            ctx.setStrokeColor(popYellow.copy(alpha: 0.22)!)
            ctx.setLineWidth(1.8)
            ctx.strokeEllipse(in: CGRect(x: c.x - 245, y: c.y - 96, width: 490, height: 192))
            ctx.strokeEllipse(in: CGRect(x: c.x - 455, y: c.y - 148, width: 910, height: 296))
        }

        // Phase 1 of Fish Tide (`TideStage.clearing`):
        // Foaming Tide Wave Wall sweeps across from Left (`x = 204`) to Right (`x = 1716`) while existing fish swim off-screen to clear the tank!
        if case .clearing(_, let progress) = currentTideStage {
            let u = CGFloat(max(0.0, min(1.0, progress)))
            let waveX: CGFloat = 204.0 + u * 1512.0
            let waveRect = CGRect(x: waveX - 125, y: 50, width: 125, height: 380)
            gradient(ctx, waveRect, colors: [popCyan.copy(alpha: 0.0)!, popYellow.copy(alpha: 0.42)!])
            line(ctx, waveX, 50, waveX, 430, comicWhite.copy(alpha: 0.90)!, 4.0)
            line(ctx, waveX - 6, 50, waveX - 6, 430, popCyan.copy(alpha: 0.75)!, 2.2)
            for b in 0..<22 {
                let by = 60.0 + CGFloat(b) * 17.0 + CGFloat(sin(Double(b) + time * 14)) * 6.0
                let bx = waveX - CGFloat((b * 17) % 62)
                circle(ctx, CGPoint(x: bx, y: by), CGFloat(3.2 + Double(b % 3) * 1.6), comicWhite.copy(alpha: 0.85)!)
            }
        }
        ctx.restoreGState()
    }

    // MARK: - Layer 2: Real Marine Creatures with 4-Slice Sinusoidal Tail-Wag Swimming & 5 Rarity Variants

    private func drawSwimmingMarineFishes(_ ctx: CGContext, time: Double, release: Bool, reducedMotion: Bool) {
        // Draw smaller reef fish first, then turtles/swordfish/sharks, then giant whale & golden manta on top
        let sorted = fishes.sorted { $0.species.multiplierValue < $1.species.multiplierValue }

        for fish in sorted {
            let (pos, pitchAngle, facingRight) = fishPositionAndHeading(fish, time: reducedMotion ? 1.0 : time, release: release)
            // Skip drawing fish that have swum completely outside the visible tank during Tide Clearing or Matrix Entry/Exit
            if pos.x < 90 || pos.x > 1830 { continue }

            let isHit = (time < fish.hitUntil) || (release && fish.species == .goldenManta)
            let isEscaping = (time < fish.escapedUntil)

            // When a fish is CAUGHT (`caughtAt != nil`):
            //   - Stage 1 (0..0.38s): Stiffens & shudders in place (`僵直抽搐`), puffing up slightly (`1.12x`) with electric arcs!
            //   - Stage 2 (0.38..0.85s): Spins and shrinks (`1.12 -> 0.08`) as it bursts into golden ingots & flying score!
            var effScale = fish.scale
            if let cAt = fish.caughtAt {
                let age = max(0.0, time - cAt)
                if age < 0.38 {
                    effScale = fish.scale * (1.0 + 0.12 * CGFloat(sin(age * 45.0)))
                } else {
                    let p = CGFloat(min(1.0, (age - 0.38) / 0.47))
                    effScale = fish.scale * max(0.08, 1.10 * (1.0 - p))
                }
            }

            drawArticulatedFishSprite(
                ctx,
                species: fish.species,
                center: pos,
                pitchAngle: pitchAngle,
                facingRight: facingRight,
                scale: effScale,
                phase: fish.phase,
                time: reducedMotion ? 0 : time,
                isHit: isHit,
                isEscaping: isEscaping,
                variant: fish.variant,
                isCaught: fish.caughtAt != nil,
                release: release
            )
        }
    }

    private func rarityAuraColor(_ variant: FishRarityVariant) -> CGColor {
        switch variant {
        case .normal:          popCyan
        case .golden24K:       popYellow
        case .rubyFlame:       CGColor(red: 1.00, green: 0.22, blue: 0.32, alpha: 1)
        case .crystalDiamond:  popCyan
        case .amethystPhantom: CGColor(red: 0.82, green: 0.30, blue: 1.00, alpha: 1)
        }
    }

    /// Renders a real marine fish sprite using 4 vertical slices that undulate with a travelling sine wave
    /// from head (slice 3) to tail (slice 0), supporting 5 Rarity Variants (Normal, 24K Gold, Ruby Flame, Crystal Diamond, Amethyst Phantom)!
    private func drawArticulatedFishSprite(_ ctx: CGContext, species: FishSpecies, center c: CGPoint,
                                           pitchAngle: CGFloat, facingRight: Bool, scale: CGFloat,
                                           phase: Double, time: Double, isHit: Bool, isEscaping: Bool,
                                           variant: FishRarityVariant, isCaught: Bool, release: Bool) {
        guard let sliced = slicedSprites[species],
              let activeSlices = sliced.variantSlices[variant] ?? sliced.variantSlices[.normal],
              activeSlices.count == 4 else { return }

        let baseSize = species.size
        let totalW = baseSize.width * scale
        let totalH = baseSize.height * scale
        let sliceW = totalW / 4.0
        let baseWag = species == .clownfish ? 11.0 : (species == .swordfish ? 9.0 : 6.5)
        let wagSpeed = isEscaping ? baseWag * 2.4 : (isCaught ? baseWag * 3.0 : baseWag)
        let wagAmp: CGFloat = (species == .seaTurtle ? 2.5 : 6.5) * scale * (isEscaping ? 1.55 : 1.0)
        let isRare = (variant != .normal)
        let auraCol = rarityAuraColor(variant)

        ctx.saveGState()
        // 1. Subtle deep-sea drop shadow on the sandy reef floor below the swimming fish
        ctx.saveGState()
        ctx.translateBy(x: c.x + 6, y: c.y + 12)
        ctx.rotate(by: facingRight ? pitchAngle : -pitchAngle)
        ctx.setFillColor(inkBlack.copy(alpha: 0.42)!)
        ctx.fillEllipse(in: CGRect(x: -totalW * 0.42, y: -totalH * 0.28, width: totalW * 0.84, height: totalH * 0.56))
        ctx.restoreGState()

        // 2. Luminous Rarity Aura Ring under Rare Fish Variants (Gold / Ruby / Crystal / Amethyst) & Sea Bosses
        if isRare || species == .goldenManta || species == .blueWhale {
            let rad = totalW * 0.46
            ctx.setFillColor(auraCol.copy(alpha: isHit ? 0.32 : (isRare ? 0.18 : 0.10))!)
            ctx.fillEllipse(in: CGRect(x: c.x - rad, y: c.y - rad * 0.62, width: rad * 2, height: rad * 1.24))
            if isRare {
                ring(ctx, c, rad * 0.78, auraCol.copy(alpha: 0.72)!, 1.7)
            }
        }

        // 3. Draw the 4 articulated slices from tail (i=0) to head (i=3)
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: facingRight ? pitchAngle : -pitchAngle)
        if !facingRight && !isCaught {
            ctx.scaleBy(x: -1, y: 1)
        }

        // Trailing water bubble wake (or rarity sparkle trail, or sprint shockwave when escaping!)
        if time > 0 && !isCaught {
            for b in 0..<2 {
                let bx = -totalW * 0.52 - CGFloat(b) * 11.0
                let by = CGFloat(sin(time * wagSpeed + phase + Double(b))) * 4.5
                circle(ctx, CGPoint(x: bx, y: by), CGFloat(2.6 - Double(b) * 0.6),
                       (isRare ? auraCol : comicWhite).copy(alpha: 0.78)!)
            }
            if isEscaping {
                // Struggle / break-free water shockwave arcs behind the sprinting fish
                for w in 0..<2 {
                    let wx = -totalW * 0.48 - CGFloat(w) * 9.0
                    line(ctx, wx, -totalH * 0.35, wx - 8, 0, popOrange.copy(alpha: 0.85)!, 2.4)
                    line(ctx, wx,  totalH * 0.35, wx - 8, 0, popOrange.copy(alpha: 0.85)!, 2.4)
                }
            }
        }

        // Slice 3 is the head (minimal lateral sway), Slice 0 is the tail fluke (maximum lateral sway)
        let tailWeights: [CGFloat] = [1.0, 0.52, 0.18, 0.04]
        for i in 0..<4 {
            let waveOffset = CGFloat(sin(time * wagSpeed + phase - Double(3 - i) * 0.85)) * wagAmp * tailWeights[i]
            let x0 = -totalW * 0.5 + CGFloat(i) * sliceW - (i > 0 ? 1.2 : 0)
            let w = sliceW + (i > 0 ? 1.2 : 0)
            let destRect = CGRect(x: x0, y: -totalH * 0.5 + waveOffset, width: w, height: totalH)
            drawCGImage(ctx, activeSlices[i], in: destRect)
        }

        if isHit || isCaught {
            // Arcade hit-flash & electric shock lightning arcs around the struck/stiffened fish!
            let shockR = min(totalW, totalH) * 0.46
            ring(ctx, .zero, shockR, (isCaught ? popYellow : popOrange).copy(alpha: 0.94)!, 3.0)
            for k in 0..<6 {
                let a1 = Double(k) * (.pi / 3.0) + time * 22.0
                let a2 = a1 + 0.38
                let p1 = CGPoint(x: CGFloat(cos(a1)) * shockR * 0.72, y: CGFloat(sin(a1)) * shockR * 0.55)
                let pm = CGPoint(x: CGFloat(cos((a1 + a2) * 0.5)) * shockR * 1.18, y: CGFloat(sin((a1 + a2) * 0.5)) * shockR * 0.95)
                let p2 = CGPoint(x: CGFloat(cos(a2)) * shockR * 0.72, y: CGFloat(sin(a2)) * shockR * 0.55)
                line(ctx, p1.x, p1.y, pm.x, pm.y, comicWhite, 2.2)
                line(ctx, pm.x, pm.y, p2.x, p2.y, popYellow, 2.0)
            }
        }
        ctx.restoreGState()

        // 4. Clean Multiplier Tag on the giant Sea Bosses & Rarity Predators
        if !isCaught && (species == .goldenManta || species == .blueWhale || (species == .hammerheadShark && isRare)) {
            let mult = species.multiplierValue * (species == .goldenManta ? 1 : variant.multiplierBoost)
            let tagText = isEscaping
                ? "💨 巨兽挣脱! 加速游走"
                : (species == .goldenManta ? species.titleBadge : "\(variant.badgePrefix)巨兽 · \(mult)×")
            let tagW: CGFloat = 148
            let tagY = species == .blueWhale ? (c.y - totalH * 0.58) : (c.y + totalH * 0.44)
            let tagRect = CGRect(x: c.x - tagW * 0.5, y: tagY, width: tagW, height: 18)
            chamferPlaque(ctx, tagRect, text: tagText,
                          fillCol: isEscaping ? popOrange : (isRare ? auraCol : inkBlack.copy(alpha: 0.90)!),
                          borderCol: isEscaping ? comicWhite : (isRare ? inkBlack : popCyan),
                          textCol: (isEscaping || isRare) ? inkBlack : popYellow, size: 9.2)
        }
        ctx.restoreGState()
    }

    // MARK: - Layer 3: Propelled Deep-Sea Torpedoes, Sonar Detonation Nets & 9-Turret 20/20 Convergence

    private func drawInFlightPlasmaShells(_ ctx: CGContext, time: Double) {
        let torpedoImg = OceanFishingAsset.torpedoProjectile
        for sh in shells {
            let age = time - sh.spawnTime
            guard age >= 0 else { continue }
            let u = CGFloat(max(0.0, min(1.0, age / sh.flightDuration)))
            let cur = CGPoint(
                x: sh.startPos.x + (sh.targetPos.x - sh.startPos.x) * u,
                y: sh.startPos.y + (sh.targetPos.y - sh.startPos.y) * u
            )
            let prevU = max(0.0, u - 0.24)
            let tail = CGPoint(
                x: sh.startPos.x + (sh.targetPos.x - sh.startPos.x) * prevU,
                y: sh.startPos.y + (sh.targetPos.y - sh.startPos.y) * prevU
            )
            let angle = atan2(sh.targetPos.y - sh.startPos.y, sh.targetPos.x - sh.startPos.x)
            let col = stationBrandColor(sh.stationIndex)
            let isHeavy = sh.weaponTier >= 3

            // 1. Underwater Super-Cavitation Wake & Thruster Bubbles behind the `gpt-image-2` Torpedo Sprite
            line(ctx, tail.x, tail.y, cur.x, cur.y, col.copy(alpha: 0.36)!, isHeavy ? 7.5 : 5.5)
            line(ctx, tail.x, tail.y, cur.x, cur.y, comicWhite.copy(alpha: 0.78)!, isHeavy ? 2.8 : 2.0)
            for b in 0..<3 {
                let bu = max(0.0, u - CGFloat(b + 1) * 0.065)
                let bx = sh.startPos.x + (sh.targetPos.x - sh.startPos.x) * bu
                let by = sh.startPos.y + (sh.targetPos.y - sh.startPos.y) * bu
                circle(ctx, CGPoint(x: bx, y: by), CGFloat(3.2 - Double(b) * 0.7), comicWhite.copy(alpha: 0.85)!)
            }

            // 2. Render the High-Detail `gpt-image-2` Cel-Shaded Brass & Plasma Torpedo Sprite (`OceanFishingAsset.torpedoProjectile`)!
            let torpW: CGFloat = isHeavy ? 48.0 : 40.0
            let torpH: CGFloat = isHeavy ? 20.0 : 16.5
            ctx.saveGState()
            ctx.translateBy(x: cur.x, y: cur.y)
            ctx.rotate(by: angle)
            drawCGImage(ctx, torpedoImg, in: CGRect(x: -torpW * 0.72, y: -torpH * 0.5, width: torpW, height: torpH))
            ctx.restoreGState()
        }
    }

    private func drawExpandingLaserNets(_ ctx: CGContext, time: Double) {
        for net in nets {
            let age = time - net.spawnTime
            guard age >= 0 && age <= net.duration else { continue }
            let u = CGFloat(age / net.duration)
            let expand = min(1.0, u / 0.25)
            let fade = u < 0.65 ? 1.0 : max(0.0, 1.0 - (u - 0.65) / 0.35)

            let baseRadius: CGFloat = switch net.toolCategory {
            case .run:    66.0
            case .search: 58.0
            case .edit:   52.0
            case .read, .unknown: 48.0
            }
            let tierBoost: CGFloat = 1.0 + CGFloat(net.weaponTier - 1) * 0.12
            let r = baseRadius * tierBoost * (0.35 + 0.65 * expand)
            let col = net.variant != .normal ? rarityAuraColor(net.variant) : stationBrandColor(net.stationIndex)
            let cardCode = CrewPassAsset.card(at: net.cardIndex).code
            let c = net.center

            ctx.saveGState()
            // Sonar Torpedo Shockwave Rings + Hexagonal Capture Field
            ring(ctx, c, r * 1.12, popYellow.copy(alpha: 0.55 * fade)!, 2.2)
            let outerHex = polygonPath(center: c, radius: r, sides: 6, rotation: Double(u) * 0.7)
            let innerHex = polygonPath(center: c, radius: r * 0.55, sides: 6, rotation: -Double(u) * 0.7)

            ctx.setFillColor(col.copy(alpha: 0.22 * fade)!)
            ctx.addPath(outerHex); ctx.fillPath()

            // Hexagonal web spokes & corner nodes
            for i in 0..<6 {
                let a = Double(i) * .pi / 3.0 + Double(u) * 0.7
                let pt = CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r)
                line(ctx, c.x, c.y, pt.x, pt.y, col.copy(alpha: 0.85 * fade)!, 2.0)
                circle(ctx, pt, 3.8, popYellow.copy(alpha: fade)!)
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

            // Crisp Floating Outcome Popup (clamped inside the water tank `x: 345..1575, y: 98..392`)
            let clampedX = max(345.0, min(1575.0, c.x))
            let rawFloatY = c.y - r * 0.58 - u * 14.0
            let clampedY = max(98.0, min(392.0, rawFloatY))
            let badgeW: CGFloat = 152
            let badgeRect = CGRect(x: clampedX - badgeW * 0.5, y: clampedY - 10, width: badgeW, height: 20)
            let popText = net.didCatch
                ? (net.variant != .normal
                    ? "\(net.variant.badgePrefix)\(cardCode)捕获+×\(net.multiplier)"
                    : "🚀 \(cardCode)·\(net.weaponTier)联鱼雷捕获+×\(net.multiplier)")
                : "💨 鱼儿挣脱! [\(net.toolCategory.label)]"
            chamferPlaque(ctx, badgeRect,
                          text: popText,
                          fillCol: (net.didCatch ? popYellow : panelDark).copy(alpha: fade)!,
                          borderCol: (net.didCatch ? inkBlack : popOrange).copy(alpha: fade)!,
                          textCol: (net.didCatch ? inkBlack : popOrange).copy(alpha: fade)!, size: 9.2)
            ctx.restoreGState()
        }
    }

    /// Full-Screen `20/20` Super Tide Eruption (`九娘合围 · 四联超导核鱼雷齐射`):
    /// All 9 AI Heroine Turrets around the 4 sides fire continuous volumetric laser & torpedo streams into the center 777x Manta Boss!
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
        chamferPlaque(ctx, CGRect(x: 650, y: 62, width: 620, height: 30),
                      text: "🔥 九娘合围 · Ⅳ阶四联鱼雷齐射 · \(combo.badge) [\(combo.multiplier)] 🔥",
                      fillCol: popYellow, borderCol: inkBlack, textCol: inkBlack, size: 11.5)
        ctx.restoreGState()
    }

    // MARK: - Layer 4: 9 AI Heroine Evolvable Multi-Tube Torpedo Turrets & 24K Gold Ingot Bounties

    private func drawAllNineHeroineTurretStations(_ ctx: CGContext, state: AgentStageState, agents: [AgentEntry],
                                                  time: Double, working: Bool, critical: Bool, release: Bool) {
        let tier = weaponTier(for: state, release: release)
        let tierRoman = switch tier {
        case 1: "Ⅰ阶·单管鱼雷"
        case 2: "Ⅱ阶·双联鱼雷"
        case 3: "Ⅲ阶·三联鱼雷"
        default: "Ⅳ阶·四联核雷"
        }
        let tubeOffsets: [CGFloat] = switch tier {
        case 1:  [0.0]
        case 2:  [-8.0, 8.0]
        case 3:  [-12.0, 0.0, 12.0]
        default: [-15.0, -5.0, 5.0, 15.0]
        }
        let barrelW: CGFloat = tier >= 4 ? 50.0 : (tier == 3 ? 52.0 : 56.0)
        let barrelH: CGFloat = tier >= 4 ? 12.0 : (tier == 3 ? 13.5 : 15.5)
        let barrelImg = OceanFishingAsset.turretBarrel
        let domeImg   = OceanFishingAsset.turretDome

        for sIdx in 0..<stations.count {
            let st = stations[sIdx]
            let card = CrewPassAsset.card(at: st.cardIndex)
            let brandCol = stationBrandColor(sIdx)
            let angle = turretAngles[sIdx]
            let recoilAge = turretRecoilUntil[sIdx] - time
            let recoilDist: CGFloat = recoilAge > 0 ? CGFloat(recoilAge / 0.28) * 10.0 : 0.0
            let isFiring = recoilAge > 0 || release

            // 1. Draw `gpt-image-2` High-Detail Multi-Tube Plasma Torpedo Barrels + Ornate Brass Pedestal Dome at `st.pivot`!
            ctx.saveGState()
            ctx.translateBy(x: st.pivot.x - cos(angle) * recoilDist,
                            y: st.pivot.y - sin(angle) * recoilDist)
            ctx.rotate(by: angle)

            for by in tubeOffsets {
                let bRect = CGRect(x: 4, y: by - barrelH * 0.5, width: barrelW, height: barrelH)
                drawCGImage(ctx, barrelImg, in: bRect)
                if isFiring {
                    let muzzlePt = CGPoint(x: 4 + barrelW, y: by)
                    circle(ctx, muzzlePt, 7.5, brandCol.copy(alpha: 0.55)!)
                    circle(ctx, muzzlePt, 4.5, popYellow.copy(alpha: 0.90)!)
                    circle(ctx, muzzlePt, 2.2, comicWhite)
                }
            }

            // Ornate Brass & Neon Pivot Dome (`OceanFishingAsset.turretDome`) centered on the turret rotation axis!
            let domeSize: CGFloat = 52.0 + CGFloat(tier - 1) * 2.5
            drawCGImage(ctx, domeImg, in: CGRect(x: -domeSize * 0.5, y: -domeSize * 0.5, width: domeSize, height: domeSize))
            if isFiring {
                ring(ctx, .zero, domeSize * 0.34, popYellow.copy(alpha: 0.85)!, 2.2)
            }
            ctx.restoreGState()

            // 2. Heroine Commander Seat Dock (`st.badgeCenter`): Clipped Portrait + Evolved Torpedo Tier + Score Plaque
            let portraitR: CGFloat = isFiring ? 21.0 : 19.0
            let pCenter = CGPoint(x: st.badgeCenter.x - 48, y: st.badgeCenter.y)

            let infoRect = CGRect(x: st.badgeCenter.x - 34, y: st.badgeCenter.y - 18, width: 128, height: 36)
            chamferPlaque(ctx, infoRect, text: "",
                          fillCol: isFiring ? popYellow : inkBlack,
                          borderCol: isFiring ? inkBlack : brandCol,
                          textCol: comicWhite, size: 9.5)

            let topLine = "\(card.code)·\(tierRoman)"
            let botLine = String(format: "🏆 %06d", stationScores[sIdx])
            Draw.text(ctx, topLine, x: Int(infoRect.minX + 18), y: Int(infoRect.minY + 4),
                      font: .monospacedSystemFont(ofSize: 8.8, weight: .bold),
                      color: isFiring ? inkBlack : (tier >= 3 ? popYellow : comicWhite))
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

            // 3. Gleaming 24K Golden Ingot Pyramid Stack (`黄金元宝垛`) beside the turret (`st.coinStackPos`)
            for cIdx in 0..<3 {
                let stackPt = CGPoint(x: st.coinStackPos.x, y: st.coinStackPos.y + 4.0 - CGFloat(cIdx) * 5.8)
                drawGoldenTreasureIngot(
                    ctx,
                    center: stackPt,
                    scale: 0.84,
                    variant: (cIdx == 2 && tier >= 3) ? .crystalDiamond : .golden24K,
                    sparkle: isFiring && cIdx == 2
                )
            }
        }
    }

    /// Renders a gleaming boat-shaped 24K Gold Ingot (`黄金元宝`) or Faceted Rarity Gem (`赤焰红宝石 / 冰晶蓝钻 / 紫晶宝钻`)
    /// so returning score bounties look bright, celebratory, and unmistakable against the blue water!
    private func drawGoldenTreasureIngot(_ ctx: CGContext, center c: CGPoint, scale: CGFloat,
                                         variant: FishRarityVariant, sparkle: Bool) {
        let w: CGFloat = 28.0 * scale
        let h: CGFloat = 16.5 * scale

        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)

        if sparkle {
            circle(ctx, .zero, w * 0.68, rarityAuraColor(variant).copy(alpha: 0.38)!)
        }

        // Boat-shaped Golden Sycee Ingot (`元宝`) silhouette
        let boat = CGMutablePath()
        boat.move(to: CGPoint(x: -w * 0.50, y: -h * 0.18))
        boat.addQuadCurve(to: CGPoint(x: -w * 0.18, y: -h * 0.48), control: CGPoint(x: -w * 0.42, y: -h * 0.52))
        boat.addQuadCurve(to: CGPoint(x:  w * 0.18, y: -h * 0.48), control: CGPoint(x: 0, y: -h * 0.16))
        boat.addQuadCurve(to: CGPoint(x:  w * 0.50, y: -h * 0.18), control: CGPoint(x:  w * 0.42, y: -h * 0.52))
        boat.addQuadCurve(to: CGPoint(x:  w * 0.30, y:  h * 0.48), control: CGPoint(x:  w * 0.46, y:  h * 0.34))
        boat.addLine(to: CGPoint(x: -w * 0.30, y:  h * 0.48))
        boat.addQuadCurve(to: CGPoint(x: -w * 0.50, y: -h * 0.18), control: CGPoint(x: -w * 0.46, y:  h * 0.34))
        boat.closeSubpath()

        // Drop shadow
        ctx.saveGState()
        ctx.translateBy(x: 1.5, y: 2.0)
        ctx.setFillColor(inkBlack.copy(alpha: 0.75)!)
        ctx.addPath(boat); ctx.fillPath()
        ctx.restoreGState()

        // Bright 24K Gold / Gem Body Gradient
        let (hiCol, midCol, loCol): (CGColor, CGColor, CGColor) = switch variant {
        case .normal, .golden24K:
            (comicWhite, popYellow, brassGold)
        case .rubyFlame:
            (comicWhite, CGColor(red: 1.0, green: 0.32, blue: 0.42, alpha: 1), CGColor(red: 0.72, green: 0.06, blue: 0.16, alpha: 1))
        case .crystalDiamond:
            (comicWhite, popCyan, CGColor(red: 0.04, green: 0.52, blue: 0.85, alpha: 1))
        case .amethystPhantom:
            (comicWhite, CGColor(red: 0.90, green: 0.48, blue: 1.0, alpha: 1), CGColor(red: 0.48, green: 0.10, blue: 0.72, alpha: 1))
        }

        ctx.saveGState()
        ctx.addPath(boat)
        ctx.clip()
        gradient(ctx, CGRect(x: -w * 0.5, y: -h * 0.5, width: w, height: h), colors: [hiCol, midCol, loCol])
        ctx.restoreGState()

        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(1.8)
        ctx.addPath(boat); ctx.strokePath()

        // Center raised golden belly dome + specular gleam
        let domeRect = CGRect(x: -w * 0.22, y: -h * 0.46, width: w * 0.44, height: h * 0.46)
        ctx.setFillColor(hiCol)
        ctx.fillEllipse(in: domeRect)
        ctx.setStrokeColor(brassDark)
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: domeRect)
        circle(ctx, CGPoint(x: -w * 0.06, y: -h * 0.28), 2.2 * scale, comicWhite)

        ctx.restoreGState()
    }

    private func drawFlyingBountyCoins(_ ctx: CGContext, time: Double, release: Bool) {
        for coin in flyingCoins {
            let age = time - coin.spawnTime
            let totalDur = coin.hoverDuration + coin.flightDuration
            guard age >= 0 && age <= totalDur else { continue }

            let x: CGFloat
            let y: CGFloat
            let flightU: CGFloat
            if age < coin.hoverDuration {
                // Phase 1 (`hoverDuration`): Pop-up & bounce right over the caught fish (`爆分弹出悬停`)!
                let hu = CGFloat(age / max(0.01, coin.hoverDuration))
                let bounce = sin(hu * .pi) * 14.0
                x = coin.startPos.x
                y = coin.startPos.y - bounce
                flightU = 0.0
            } else {
                // Phase 2 (`flightDuration`): Smoothly accelerate along the quadratic Bezier curve into the firing heroine's station!
                let rawU = CGFloat((age - coin.hoverDuration) / max(0.01, coin.flightDuration))
                let u = rawU * rawU * (3.0 - 2.0 * rawU)
                let inv = 1.0 - u
                x = inv * inv * coin.startPos.x + 2 * inv * u * coin.controlPt.x + u * u * coin.endPos.x
                y = inv * inv * coin.startPos.y + 2 * inv * u * coin.controlPt.y + u * u * coin.endPos.y
                flightU = u

                // Golden Comet Trail behind the flying treasure!
                let prevU = max(0.0, u - 0.15)
                let pInv = 1.0 - prevU
                let tx = pInv * pInv * coin.startPos.x + 2 * pInv * prevU * coin.controlPt.x + prevU * prevU * coin.endPos.x
                let ty = pInv * pInv * coin.startPos.y + 2 * pInv * prevU * coin.controlPt.y + prevU * prevU * coin.endPos.y
                let trailCol = rarityAuraColor(coin.variant)
                line(ctx, tx, ty, x, y, trailCol.copy(alpha: 0.78)!, 4.6)
                line(ctx, tx, ty, x, y, comicWhite.copy(alpha: 0.92)!, 2.0)
            }

            let pulseScale: CGFloat = (1.02 - flightU * 0.18) + 0.12 * CGFloat(sin(age * 18.0 + Double(coin.id)))
            drawGoldenTreasureIngot(
                ctx,
                center: CGPoint(x: x, y: y),
                scale: pulseScale,
                variant: coin.variant,
                sparkle: true
            )

            // Large Arcade Gold Score Banner (`+3000` / `🌟+9000`) that pops up at the catch site and flies back to the firing turret!
            if coin.isLeadScoreBanner {
                let bannerScale: CGFloat = age < coin.hoverDuration ? 1.14 : max(0.82, 1.10 - flightU * 0.28)
                let scoreStr = "+\(coin.amount)"
                let w: CGFloat = 78.0 * bannerScale
                let h: CGFloat = 22.0 * bannerScale
                let by = y - 24.0 * bannerScale
                let bannerRect = CGRect(x: x - w * 0.5, y: by - h * 0.5, width: w, height: h)
                let bCol = stationBrandColor(coin.stationIndex)

                chamferPlaque(
                    ctx,
                    bannerRect,
                    text: scoreStr,
                    fillCol: popYellow,
                    borderCol: bCol,
                    textCol: inkBlack,
                    size: 11.5 * bannerScale
                )
            }
        }
    }

    // MARK: - Layer 5: 4-Corner Arcade Table HUD Plaques

    private func drawCornerTableHUDPlaques(_ ctx: CGContext, state: AgentStageState, time: Double,
                                           release: Bool, cooling: Bool, demo: Bool) {
        let energyVal = (release || cooling) ? 20 : state.energy
        let tier = weaponTier(for: state, release: release)
        let combo = state.activeCombo
        let recentPulse = state.pulseAt.values.contains { time - $0 < 0.85 }

        // Top-Left Corner HUD (`x: 16..312, y: 10..56`): 20/20 Energy Charge & Torpedo Turret Evolution Tier
        let topLeftTitle = release
            ? "🚀 Ⅳ阶四联超导核鱼雷 · 20/20 FEVER!"
            : String(format: "🚀 能量 %02d/20 · %d阶%d联装鱼雷炮", energyVal, tier, tier)
        chamferPlaque(ctx, CGRect(x: 16, y: 10, width: 292, height: 26),
                      text: topLeftTitle,
                      fillCol: release ? popYellow : inkBlack,
                      borderCol: release ? inkBlack : popCyan,
                      textCol: release ? inkBlack : popYellow, size: 10.6)

        let barRect = CGRect(x: 18, y: 39, width: 288, height: 13)
        chamferPlaque(ctx, barRect, text: "", fillCol: inkBlack, borderCol: brassGold, textCol: comicWhite, size: 8)
        for k in 0..<20 {
            let lit = k < energyVal
            let segCol = k >= 12 ? popYellow : (k >= 5 ? popCyan : popGreen)
            let seg = CGRect(x: barRect.minX + 5 + CGFloat(k) * 13.9, y: barRect.minY + 3.0, width: 11.8, height: 7)
            fill(ctx, seg, radius: 1.5, color: lit ? (release ? popYellow : segCol) : panelDark)
        }

        // Top-Right Corner HUD (`x: 1612..1904, y: 10..56`): Total Table Score Pool & Combo Multiplier
        let tableTotal = stationScores.reduce(0, +)
        chamferPlaque(ctx, CGRect(x: 1612, y: 10, width: 292, height: 26),
                      text: String(format: "🏆 海皇总积分 · %07d", tableTotal),
                      fillCol: release ? popYellow : inkBlack,
                      borderCol: release ? inkBlack : popYellow,
                      textCol: release ? inkBlack : popYellow, size: 11.0)

        chamferPlaque(ctx, CGRect(x: 1612, y: 39, width: 292, height: 20),
                      text: "★ \(combo.badge) · \(combo.multiplier) ★",
                      fillCol: inkBlack, borderCol: popCyan, textCol: popCyan, size: 9.8)

        // Top-Center Tide Clearing or Synchronized Fish Matrix Parade Banner!
        if !release {
            switch currentTideStage {
            case .clearing(let nextPat, _):
                chamferPlaque(ctx, CGRect(x: 660, y: 62, width: 600, height: 26),
                              text: "🌊 潮汐清场中 · 散鱼退散 · 即将入场: \(nextPat.bannerTitle)",
                              fillCol: popCyan, borderCol: inkBlack, textCol: inkBlack, size: 10.5)
            case .marching(let pat, _):
                chamferPlaque(ctx, CGRect(x: 660, y: 62, width: 600, height: 26),
                              text: pat.bannerTitle,
                              fillCol: popYellow, borderCol: inkBlack, textCol: inkBlack, size: 10.8)
            case .freeSwim:
                break
            }
        }

        // Bottom-Left Corner Status Plaque (`x: 16..312, y: 444..470`)
        let statusStr = release
            ? "🔥 四联核雷齐射 · 捕获 \(totalCaughtCount) 尾 · 挣脱 \(totalEscapedCount) 次!"
            : (recentPulse
                ? "🚀 \(tier)联装鱼雷发射 · 捕获 \(totalCaughtCount) 尾 · 挣脱 \(totalEscapedCount) 次"
                : "⚓ 9席围台 · 累计捕获 \(totalCaughtCount) 尾 · 挣脱 \(totalEscapedCount) 次")
        chamferPlaque(ctx, CGRect(x: 16, y: 444, width: 292, height: 26),
                      text: statusStr,
                      fillCol: (release || recentPulse) ? popYellow : inkBlack,
                      borderCol: (release || recentPulse) ? inkBlack : popPink,
                      textCol: (release || recentPulse) ? inkBlack : comicWhite, size: 10.0)

        // Bottom-Right Corner Rarity Legend / Matrix Status Plaque (`x: 1612..1904, y: 444..470`)
        let rightBotText = activeMatrixPattern != .none
            ? "🌟 奇珍鱼潮巡游 · 黄金2× · 赤焰3× · 冰晶3× · 紫晶4×!"
            : (demo ? "DEMO · 九娘深海鱼雷台" : "💎 稀有品种: 黄金2× · 赤焰3× · 冰晶3× · 紫晶4×")
        chamferPlaque(ctx, CGRect(x: 1612, y: 444, width: 292, height: 26),
                      text: rightBotText,
                      fillCol: activeMatrixPattern != .none ? popYellow : inkBlack,
                      borderCol: activeMatrixPattern != .none ? inkBlack : popYellow,
                      textCol: activeMatrixPattern != .none ? inkBlack : popYellow, size: 9.8)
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
