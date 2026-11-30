// CyberBartenderRenderer.swift — Theme 2: VA-11 Hall-A / Hi-Fi Rush Interactive Cyberpunk Bartender Arcade Game
//
// Full-screen 1920 × 480 real-time cyberpunk bartender arcade game combining:
//   1. Hand-crafted VA-11 Hall-A bar backdrop (`CyberBartenderAsset.loungeBackdrop`) with rainy neon window,
//      5 bar counter seats, 5 cleaned top holographic project monitors, 5 cleaned comic speech bubbles, and retro Jukebox
//   2. Multi-Pose Cyber-Neko Bartender Sprite Switching (`bartenderSprite` Pouring/Measuring, `bartenderShakeSprite`
//      Vigorous High-Speed Shaker Blur with flying ice crystals, `bartenderSlideServeSprite` Cool Wink & Slide-Serve!)
//   3. Physical Sliding Neon Cocktails Along the Bar Counter (`SlidingCocktail` physics from `x = 1280 -> 380`
//      with `Martini`, `Old Fashioned`, `Layered Rainbow Margarita`, `24K Golden Chalice`, liquid sloshing tilt,
//      trailing ice/neon sparkles, and `+350 TIPS! 🍸` popups on delivery!)
//   4. 9-Heroine VIP Patron Booth at the Left Bar Counter (`CrewPassAsset.cards`: 双子猫娘 GM, 暖橘娘 CL, 白龙娘 GPT,
//      鲸鱼娘 DS, 千问娘 QW, 月白娘 KM, 阔耳狐娘 GL, 金发娘 GK, 豆包 DB) ordering signature drinks (`"来一杯 双子星冰萃!"`,
//      `"再来一杯 满能量特调!"`) and reacting with `💖 DELICIOUS! GOOD TASTE!` hearts when a sliding cocktail arrives!
//   5. Live 5-Seat Project Cockpit + Fizzy Counter Glasses + Bottom Bar Order Ticker Plaque + Retro Jukebox 10-Band Equalizer
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class CyberBartenderRenderer {
    // MARK: - Interactive Bartender Arcade State

    private enum BartenderPose {
        case pourMeasure
        case vigorousShake
        case slideServe
    }

    private enum CocktailGlassKind: Int, CaseIterable {
        case martini = 0
        case oldFashioned = 1
        case layeredRainbowMargarita = 2
        case goldenChalice24K = 3

        var title: String {
            switch self {
            case .martini:                 return "Martini · 星云马天尼"
            case .oldFashioned:            return "Old Fashioned · 琥珀古典杯"
            case .layeredRainbowMargarita: return "Rainbow Margarita · 霓虹分层玛格丽特"
            case .goldenChalice24K:        return "24K Golden Chalice · 满能黄金圣杯"
            }
        }
    }

    private struct SlidingCocktail {
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var targetX: CGFloat
        var kind: CocktailGlassKind
        var targetHeroineIdx: Int
        var primaryColor: (r: Double, g: Double, b: Double)
        var sloshPhase: Double
        var sloshAmp: Double
        var age: Double = 0.0
    }

    private struct BartenderSparkle {
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var size: CGFloat
        var isIceCube: Bool
        var colorKind: Int
        var age: Double = 0.0
        let duration: Double
    }

    private struct DeliveryTipPopup {
        var x: CGFloat
        var y: CGFloat
        var vy: CGFloat
        var tipText: String
        var reactionText: String
        var heroineIdx: Int
        var isGoldenOverdrive: Bool
        var age: Double = 0.0
        let duration: Double = 1.45
    }

    private var lastAnimTime: Double = 0.0
    private var lastObservedTotalCalls: Int = 0
    private var lastObservedEnergy: Int = 0
    private var lastActionTime: Double = -10.0
    private var lastActionCategory: AgentToolCategory = .read
    private var autoMixTimer: Double = 0.0
    private var mixStepCounter: Int = 0

    private var slidingCocktails: [SlidingCocktail] = []
    private var sparkles: [BartenderSparkle] = []
    private var tipPopups: [DeliveryTipPopup] = []

    // VIP Patron Booth state on the left bar counter (x ≈ 240..430)
    private var vipPatronCardIndex: Int = 0
    private var vipPatronSwitchTimer: Double = 0.0
    private var vipDeliciousAge: Double = 99.0
    private var totalTipsEarned: Int = 1400
    private var totalDrinksServed: Int = 4

    // MARK: - Palette

    private let inkBlack   = CGColor(red: 0.035, green: 0.028, blue: 0.055, alpha: 1)
    private let panelDark  = CGColor(red: 0.070, green: 0.055, blue: 0.130, alpha: 0.94)
    private let comicWhite = CGColor(red: 0.992, green: 0.984, blue: 0.960, alpha: 1)
    private let bubbleInk  = CGColor(red: 0.080, green: 0.065, blue: 0.125, alpha: 1)
    private let popYellow  = CGColor(red: 1.000, green: 0.860, blue: 0.140, alpha: 1)
    private let popPink    = CGColor(red: 1.000, green: 0.180, blue: 0.560, alpha: 1)
    private let popCyan    = CGColor(red: 0.080, green: 0.930, blue: 0.990, alpha: 1)
    private let popOrange  = CGColor(red: 1.000, green: 0.480, blue: 0.140, alpha: 1)
    private let popPurple  = CGColor(red: 0.720, green: 0.340, blue: 1.000, alpha: 1)
    private let popGreen   = CGColor(red: 0.220, green: 0.960, blue: 0.540, alpha: 1)
    private let brassGold  = CGColor(red: 0.880, green: 0.660, blue: 0.220, alpha: 1)
    private let brassDark  = CGColor(red: 0.440, green: 0.290, blue: 0.085, alpha: 1)
    private let brassRim   = CGColor(red: 0.980, green: 0.840, blue: 0.420, alpha: 1)
    private let gunmetalHi = CGColor(red: 0.165, green: 0.140, blue: 0.240, alpha: 0.96)
    private let gunmetalLo = CGColor(red: 0.065, green: 0.050, blue: 0.110, alpha: 0.98)

    private struct SeatLayout {
        let index: Int
        let defaultCardIndex: Int
        let screenRect: CGRect
        let bubbleRect: CGRect
        let glassRect: CGRect
        let drinkName: String
        let neonColor: (r: Double, g: Double, b: Double)
    }

    // Exact pixel coordinates matching the 5 seats in `CyberBartenderAsset.loungeBackdrop` (1920 × 480)
    private static let seats: [SeatLayout] = [
        SeatLayout(
            index: 0,
            defaultCardIndex: 0,
            screenRect: CGRect(x: 342, y: 25, width: 190, height: 85),
            bubbleRect: CGRect(x: 186, y: 95, width: 154, height: 64),
            glassRect:  CGRect(x: 504, y: 292, width: 46, height: 42),
            drinkName:  "星云紫猫马天尼",
            neonColor:  (0.75, 0.36, 1.00)
        ),
        SeatLayout(
            index: 1,
            defaultCardIndex: 1,
            screenRect: CGRect(x: 604, y: 25, width: 190, height: 85),
            bubbleRect: CGRect(x: 530, y: 112, width: 154, height: 66),
            glassRect:  CGRect(x: 728, y: 306, width: 44, height: 38),
            drinkName:  "暖橘琥珀古典酒",
            neonColor:  (1.00, 0.54, 0.16)
        ),
        SeatLayout(
            index: 2,
            defaultCardIndex: 2,
            screenRect: CGRect(x: 872, y: 25, width: 192, height: 85),
            bubbleRect: CGRect(x: 806, y: 120, width: 144, height: 62),
            glassRect:  CGRect(x: 882, y: 232, width: 32, height: 38),
            drinkName:  "绯红龙息高脚杯",
            neonColor:  (0.10, 0.94, 0.98)
        ),
        SeatLayout(
            index: 3,
            defaultCardIndex: 3,
            screenRect: CGRect(x: 1152, y: 25, width: 192, height: 85),
            bubbleRect: CGRect(x: 1116, y: 121, width: 123, height: 62),
            glassRect:  CGRect(x: 1144, y: 308, width: 38, height: 36),
            drinkName:  "深海蓝鲸冰特调",
            neonColor:  (0.24, 0.68, 1.00)
        ),
        SeatLayout(
            index: 4,
            defaultCardIndex: 7,
            screenRect: CGRect(x: 1422, y: 25, width: 192, height: 85),
            bubbleRect: CGRect(x: 1397, y: 125, width: 110, height: 50),
            glassRect:  CGRect(x: 1476, y: 318, width: 42, height: 22),
            drinkName:  "霓虹绯粉宽口杯",
            neonColor:  (1.00, 0.22, 0.62)
        ),
    ]

    // Signature lines & VIP bar orders for all 9 AI Crew Pass heroines
    private static let signatureQuotes: [(line1: String, line2: String, orderPrompt: String, drinkShort: String)] = [
        ("认真思考，偶尔摸鱼～", "喵呜！这杯紫猫特调超赞✨", "来一杯 双子星冰萃!", "双子星冰萃"),
        ("把复杂的问题一点点说清", "周五前一定稳稳发版上线！", "来一杯 暖橘琥珀古典!", "暖橘琥珀酒"),
        ("今天也在努力装作很懂✨", "数据表明成功率高达 98.7%", "再来一杯 满能量特调!", "白龙满能杯"),
        ("潜入深海，打捞每一行灵感", "电子蓝鲸也会梦见沙丁鱼吗？", "来一杯 深海极光冰饮!", "深海极光杯"),
        ("通义万象，千问不倒～", "来杯杭州桂花赛博冷萃吧☕", "来一杯 桂花霓虹玛格丽特!", "桂花霓虹杯"),
        ("抬头看星星，低头捡灵感✨", "长文本特调，一口气读完！", "再来一杯 月白银河马天尼!", "月白银河杯"),
        ("清言巧语，智谱新篇～", "大耳朵捕捉到主人的新需求啦", "来一杯 阔耳狐火焰特调!", "赤狐火焰杯"),
        ("ERROR 404: 加班动力未找到", "哼，才不是特意为你调的酒！", "再来一杯 24K黄金圣杯!", "黄金圣杯"),
        ("元气满满，随时待命出击！", "甜甜的豆包特调来咯～🍹", "来一杯 元气彩虹果味酒!", "彩虹果味杯"),
    ]

    private static let fallbackProjects: [String] = [
        "FunTR", "awserver", "knight-server", "web-service", "aw-testkit",
        "asuka", "lens-cli", "aw_protocol", "script-kit"
    ]

    func draw(_ ctx: CGContext, entries agents: [AgentEntry], scene: AgentStageScene,
              audioPlaying: Bool, demo: Bool, reducedMotion: Bool) {
        let state = scene.state
        let t = state.animationTime
        let dt = max(0.0, min(0.15, t - lastAnimTime))
        lastAnimTime = t

        let release = state.phase == .erupting
        let critical = state.phase == .critical
        let working = agents.contains { $0.isWorking }
        let anyWaiting = agents.contains { $0.waiting }
        let pressure = release ? max(0, 1 - state.phaseTime / AgentStageState.eruptionDuration)
            : state.phase == .cooling ? 0 : Double(state.energy) / Double(AgentStageState.threshold)

        // 1. Draw the full 1920 × 480 VA-11 Hall-A Cyberpunk Bar Lounge backdrop
        drawCGImage(ctx, CyberBartenderAsset.loungeBackdrop, in: CGRect(x: 0, y: 0, width: 1920, height: 480))

        // 2. Rainstreaks & Flickering City Neon Reflections outside the Left Cyberpunk Window (x: 18..310)
        drawRainyCyberpunkWindow(ctx, time: t, working: working, release: release, reducedMotion: reducedMotion)

        // 3. Assign the 5 Bar Seats to live `agents` + rotate all 9 AI Crew Pass heroines
        let seatBindings = buildSeatBindings(agents: agents, state: state, time: t)

        // 4. Advance Bartender Pose Choreography, VIP Patron Orders & Sliding Cocktail Physics
        updateBartenderSimulation(
            dt: dt,
            time: t,
            agents: agents,
            seatBindings: seatBindings,
            state: state,
            working: working,
            critical: critical,
            release: release,
            demo: demo,
            reducedMotion: reducedMotion
        )

        let currentPose = resolveBartenderPose(
            time: t,
            state: state,
            working: working,
            release: release,
            demo: demo,
            reducedMotion: reducedMotion
        )

        // 5. Draw the 5 Top Holographic Project Screens & 5 Comic Speech Bubbles
        for (seat, binding) in zip(Self.seats, seatBindings) {
            drawHolographicProjectScreen(
                ctx,
                seat: seat,
                binding: binding,
                state: state,
                time: t,
                release: release,
                reducedMotion: reducedMotion
            )
            drawComicSpeechBubble(
                ctx,
                seat: seat,
                binding: binding,
                state: state,
                time: t,
                release: release
            )
        }

        // 6. Fizzy Glowing Cocktail Glasses on the Counter
        drawCounterCocktailGlasses(
            ctx,
            seatBindings: seatBindings,
            state: state,
            time: t,
            pressure: pressure,
            release: release,
            reducedMotion: reducedMotion
        )

        // 7. Left VIP Patron Order Booth (All 9 `CrewPassAsset.cards` rotating VIP customers + DELICIOUS reactions!)
        drawVIPPatronOrderBooth(
            ctx,
            time: t,
            state: state,
            release: release,
            reducedMotion: reducedMotion
        )

        // 8. Multi-Pose Cyber-Neko Bartender Station (x ≈ 1245..1615) + Shaker Blur Trails & Ice Cubes
        drawMultiPoseCyberBartender(
            ctx,
            pose: currentPose,
            time: t,
            state: state,
            working: working,
            critical: critical,
            release: release,
            reducedMotion: reducedMotion
        )

        // 9. Physical Sliding Neon Cocktails Along the Polished Bar Counter (`x = 1280 -> 380`) + Tip Popups
        drawSlidingCocktailsAndPopups(
            ctx,
            time: t,
            release: release,
            reducedMotion: reducedMotion
        )

        // 10. Bottom-Center Bar Order / Combo Ticker Plaque + 9-Heroine Roster
        drawBottomBarOrderTickerPlaque(
            ctx,
            agents: agents,
            state: state,
            time: t,
            pose: currentPose,
            working: working,
            anyWaiting: anyWaiting,
            release: release
        )

        // 11. Live Retro Jukebox 10-Band Equalizer Spectrum & Floating Notes on the Far Right (x: 1675..1900)
        drawRetroJukeboxSpectrum(
            ctx,
            state: state,
            time: t,
            audioPlaying: audioPlaying,
            working: working,
            release: release,
            reducedMotion: reducedMotion
        )

        // Outer subtle arcade cabinet frame border
        stroke(ctx, CGRect(x: 3, y: 3, width: 1914, height: 474), radius: 8, color: inkBlack, width: 5)
        stroke(ctx, CGRect(x: 5, y: 5, width: 1910, height: 470), radius: 7,
               color: (release ? popYellow : brassGold).copy(alpha: 0.65)!, width: 1.8)

        if demo {
            chamferPlaque(ctx, CGRect(x: 1718, y: 446, width: 184, height: 24),
                          text: "DEMO · 赛博调酒馆演出", fillCol: inkBlack, borderCol: popYellow, textCol: popYellow, size: 11)
        }
    }

    // MARK: - Bartender Simulation, Multi-Pose Switching & Sliding Cocktail Physics

    private func updateBartenderSimulation(dt: Double, time: Double, agents: [AgentEntry],
                                           seatBindings: [SeatBinding], state: AgentStageState,
                                           working: Bool, critical: Bool, release: Bool,
                                           demo: Bool, reducedMotion: Bool) {
        vipDeliciousAge += dt
        vipPatronSwitchTimer += dt

        // Rotate VIP Patron across all 9 heroines when no drink is actively targeted at her
        if vipPatronSwitchTimer >= 7.5 && slidingCocktails.isEmpty && vipDeliciousAge > 1.6 {
            vipPatronSwitchTimer = 0.0
            vipPatronCardIndex = (vipPatronCardIndex + 1) % CrewPassAsset.cards.count
        }

        // Detect live AI tool call category
        if let workingAgent = agents.first(where: { $0.isWorking && $0.toolSignal != nil }),
           let sig = workingAgent.toolSignal {
            lastActionCategory = AgentToolCategory(name: sig.name)
        } else if let anySig = agents.compactMap(\.toolSignal).first {
            lastActionCategory = AgentToolCategory(name: anySig.name)
        } else {
            lastActionCategory = state.lastToolCategory
        }

        let realToolFired = (state.totalObservedCalls > lastObservedTotalCalls) || (state.energy > lastObservedEnergy)
        if state.totalObservedCalls != lastObservedTotalCalls {
            lastObservedTotalCalls = state.totalObservedCalls
        }
        if state.energy != lastObservedEnergy {
            lastObservedEnergy = state.energy
        }

        let cycleSequence: [AgentToolCategory] = [.read, .edit, .run, .search, .edit, .run]
        if realToolFired {
            lastActionTime = time
            mixStepCounter += 1
            // When AI is RUN/EXEC or every 2nd beat or Overdrive -> launch a physical sliding cocktail!
            let shouldSlide = release || lastActionCategory == .run || (mixStepCounter % 2 == 0)
            if shouldSlide {
                lastActionCategory = .run
                spawnSlidingCocktail(time: time, state: state, release: release)
            } else if lastActionCategory == .edit {
                spawnShakerBurstSparkles(origin: CGPoint(x: 1455, y: 205), count: 12, isIce: true)
            } else {
                spawnShakerBurstSparkles(origin: CGPoint(x: 1365, y: 250), count: 7, isIce: false)
            }
            autoMixTimer = 1.05
        } else if !reducedMotion && (working || demo || critical || release) {
            autoMixTimer -= dt
            if autoMixTimer <= 0 {
                let nextCat = release ? .run : cycleSequence[mixStepCounter % cycleSequence.count]
                lastActionCategory = nextCat
                lastActionTime = time
                mixStepCounter += 1

                if nextCat == .run || release {
                    spawnSlidingCocktail(time: time, state: state, release: release)
                    autoMixTimer = release ? 0.62 : 1.35
                } else if nextCat == .edit {
                    spawnShakerBurstSparkles(origin: CGPoint(x: 1455, y: 205), count: 14, isIce: true)
                    autoMixTimer = critical ? 0.78 : 1.05
                } else {
                    spawnShakerBurstSparkles(origin: CGPoint(x: 1365, y: 250), count: 8, isIce: false)
                    autoMixTimer = 0.95
                }
            }
        } else if slidingCocktails.isEmpty && Int(time * 2.0) % 9 == 0 && autoMixTimer <= -2.5 {
            // Cozy ambient bartender slide-serve every few seconds even in quiet lounge mode
            autoMixTimer = 3.2
            lastActionCategory = .run
            lastActionTime = time
            spawnSlidingCocktail(time: time, state: state, release: false)
        } else {
            autoMixTimer -= dt
        }

        // Update physical sliding neon cocktails along the brass bar counter (`x = 1280 -> 380`)
        var remainingDrinks: [SlidingCocktail] = []
        for var drink in slidingCocktails {
            drink.age += dt
            let prevX = drink.x
            drink.x += drink.vx * CGFloat(dt)

            // Slight friction deceleration as the glass approaches the VIP patron on the left
            let distRemaining = max(0.0, drink.x - drink.targetX)
            if distRemaining < 260 {
                drink.vx = max(-220.0, drink.vx * CGFloat(1.0 - 0.55 * dt))
            }
            drink.sloshPhase += dt * 13.5
            drink.sloshAmp = min(1.0, Double(abs(drink.vx)) / 420.0)

            // Emit trailing ice crystals & neon counter reflections while sliding
            if !reducedMotion && Int((prevX - drink.x) * 0.5) > 0 {
                sparkles.append(BartenderSparkle(
                    x: drink.x + 18,
                    y: drink.y + CGFloat.random(in: -14...4),
                    vx: CGFloat.random(in: 28...95),
                    vy: CGFloat.random(in: -48...(-10)),
                    size: CGFloat.random(in: 2.5...5.2),
                    isIceCube: Bool.random(),
                    colorKind: drink.kind.rawValue,
                    duration: 0.48
                ))
            }

            if drink.x <= drink.targetX {
                // Delivered to the VIP Heroine Customer at x = 380!
                vipPatronCardIndex = drink.targetHeroineIdx
                vipDeliciousAge = 0.0
                vipPatronSwitchTimer = 0.0
                let tipAmount = drink.kind == .goldenChalice24K ? 777 : 350
                totalTipsEarned += tipAmount
                totalDrinksServed += 1

                let card = CrewPassAsset.card(at: drink.targetHeroineIdx)
                tipPopups.append(DeliveryTipPopup(
                    x: drink.targetX + 12,
                    y: drink.y - 44,
                    vy: -52.0,
                    tipText: "+\(tipAmount) TIPS! 🍸",
                    reactionText: "💖 DELICIOUS! GOOD TASTE! · \(card.name)",
                    heroineIdx: drink.targetHeroineIdx,
                    isGoldenOverdrive: drink.kind == .goldenChalice24K
                ))
                spawnShakerBurstSparkles(origin: CGPoint(x: drink.targetX, y: drink.y - 18), count: 16, isIce: false)
            } else {
                remainingDrinks.append(drink)
            }
        }
        slidingCocktails = remainingDrinks

        // Update sparkles & flying ice cubes
        var activeSparkles: [BartenderSparkle] = []
        for var sp in sparkles {
            sp.age += dt
            if sp.age < sp.duration {
                sp.x += sp.vx * CGFloat(dt)
                sp.y += sp.vy * CGFloat(dt)
                sp.vy += 110.0 * CGFloat(dt)
                activeSparkles.append(sp)
            }
        }
        sparkles = activeSparkles

        // Update floating `+350 TIPS! 🍸` & `💖 DELICIOUS!` popups
        var activePopups: [DeliveryTipPopup] = []
        for var pop in tipPopups {
            pop.age += dt
            if pop.age < pop.duration {
                pop.y += pop.vy * CGFloat(dt)
                pop.vy *= CGFloat(max(0.0, 1.0 - 2.2 * dt))
                activePopups.append(pop)
            }
        }
        tipPopups = activePopups
    }

    private func resolveBartenderPose(time: Double, state: AgentStageState,
                                      working: Bool, release: Bool, demo: Bool,
                                      reducedMotion: Bool) -> BartenderPose {
        let actionAge = max(0.0, time - lastActionTime)
        if release {
            // During 20/20 Overdrive, alternate rapidly between Slide-Serve and Vigorous Shaker!
            return Int(time * 3.5) % 3 == 0 ? .vigorousShake : .slideServe
        }
        if actionAge < 0.72 {
            switch lastActionCategory {
            case .run:
                return .slideServe
            case .edit:
                return .vigorousShake
            case .read, .search, .unknown:
                return .pourMeasure
            }
        }
        if !slidingCocktails.isEmpty && slidingCocktails.contains(where: { $0.x > 960 }) {
            return .slideServe
        }
        if working || demo {
            let beat = Int(time * 1.4) % 3
            if beat == 1 { return .vigorousShake }
            if beat == 2 { return .slideServe }
        }
        return .pourMeasure
    }

    private func spawnSlidingCocktail(time: Double, state: AgentStageState, release: Bool) {
        guard slidingCocktails.count < 3 else { return }

        // Advance or pick the VIP heroine customer waiting at the left bar booth (all 9 heroines rotate!)
        let targetHeroine = (vipPatronCardIndex + slidingCocktails.count) % CrewPassAsset.cards.count
        let card = CrewPassAsset.card(at: targetHeroine)

        let glassKind: CocktailGlassKind
        if release || state.energy >= 18 {
            glassKind = .goldenChalice24K
        } else {
            let allKinds: [CocktailGlassKind] = [.martini, .oldFashioned, .layeredRainbowMargarita, .goldenChalice24K]
            glassKind = allKinds[(mixStepCounter + targetHeroine) % allKinds.count]
        }

        let drink = SlidingCocktail(
            x: 1280.0,
            y: 352.0,
            vx: release ? -480.0 : -390.0,
            targetX: 380.0,
            kind: glassKind,
            targetHeroineIdx: targetHeroine,
            primaryColor: card.brandColor,
            sloshPhase: time * 8.0,
            sloshAmp: 0.95
        )
        slidingCocktails.append(drink)
        spawnShakerBurstSparkles(origin: CGPoint(x: 1280, y: 340), count: 10, isIce: true)
    }

    private func spawnShakerBurstSparkles(origin: CGPoint, count: Int, isIce: Bool) {
        guard sparkles.count < 64 else { return }
        for i in 0..<count {
            let angle = Double(i) / Double(max(1, count)) * Double.pi * 2.0 + Double.random(in: -0.3...0.3)
            let speed = CGFloat.random(in: 55...165)
            sparkles.append(BartenderSparkle(
                x: origin.x + CGFloat.random(in: -12...12),
                y: origin.y + CGFloat.random(in: -12...12),
                vx: CGFloat(cos(angle)) * speed,
                vy: CGFloat(sin(angle)) * speed - 35.0,
                size: isIce ? CGFloat.random(in: 4.0...7.0) : CGFloat.random(in: 2.5...5.0),
                isIceCube: isIce && (i % 2 == 0),
                colorKind: i % 4,
                duration: Double.random(in: 0.42...0.75)
            ))
        }
    }

    // MARK: - 7. 9-Heroine VIP Patron Order Booth at the Left Bar Counter (x ≈ 200..445)

    private func drawVIPPatronOrderBooth(_ ctx: CGContext, time: Double, state: AgentStageState,
                                         release: Bool, reducedMotion: Bool) {
        let card = CrewPassAsset.card(at: vipPatronCardIndex)
        let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
        let quote = Self.signatureQuotes[vipPatronCardIndex % Self.signatureQuotes.count]
        let isCelebrating = vipDeliciousAge < 1.55 || release

        // VIP Customer Hologram Coaster & Seat Frame at the left end of the brass bar counter (around x = 380, y = 352)
        let boothRect = CGRect(x: 246, y: 214, width: 118, height: 142)
        let bobY: CGFloat = reducedMotion ? 0 : CGFloat(sin(time * (isCelebrating ? 12.0 : 3.6)) * (isCelebrating ? 4.5 : 2.0))
        let cardFrame = boothRect.offsetBy(dx: 0, dy: bobY)

        // Glowing neon VIP booth backplate & portrait
        fill(ctx, cardFrame.insetBy(dx: -3, dy: -3), radius: 10, color: inkBlack.copy(alpha: 0.88)!)
        stroke(ctx, cardFrame.insetBy(dx: -2, dy: -2), radius: 10,
               color: isCelebrating ? popYellow : brandCol, width: isCelebrating ? 2.8 : 2.0)

        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: cardFrame, cornerWidth: 8, cornerHeight: 8, transform: nil))
        ctx.clip()
        drawCGImage(ctx, card.image, in: cardFrame)
        ctx.restoreGState()

        // VIP Patron Name & Model Code Badge on the bottom of her portrait frame
        let nameBadge = CGRect(x: cardFrame.minX - 6, y: cardFrame.maxY - 22, width: cardFrame.width + 12, height: 22)
        chamferPlaque(
            ctx,
            nameBadge,
            text: "VIP · \(card.name) (\(card.code))",
            fillCol: inkBlack,
            borderCol: isCelebrating ? popYellow : brandCol,
            textCol: isCelebrating ? popYellow : comicWhite,
            size: 9.5
        )

        // Glowing Target Coaster Pad on the polished brass counter at x = 380, y = 352 where sliding drinks land!
        let coasterCenter = CGPoint(x: 380, y: 354)
        let coasterPulse = 0.55 + 0.35 * sin(time * 6.0)
        ctx.saveGState()
        ctx.setFillColor((isCelebrating ? popYellow : popCyan).copy(alpha: CGFloat(0.24 * coasterPulse))!)
        ctx.fillEllipse(in: CGRect(x: coasterCenter.x - 32, y: coasterCenter.y - 8, width: 64, height: 16))
        ctx.setStrokeColor((isCelebrating ? popYellow : brandCol).copy(alpha: 0.92)!)
        ctx.setLineWidth(2.0)
        ctx.strokeEllipse(in: CGRect(x: coasterCenter.x - 28, y: coasterCenter.y - 6, width: 56, height: 12))
        ctx.restoreGState()

        // VIP Order / Reaction Speech Bubble above the VIP Booth
        let orderBubble = CGRect(x: 192, y: 164 + bobY * 0.5, width: 210, height: 44)
        fill(ctx, orderBubble.offsetBy(dx: 2, dy: 3), radius: 9, color: inkBlack.copy(alpha: 0.85)!)
        fill(ctx, orderBubble, radius: 9, color: isCelebrating ? CGColor(red: 1.0, green: 0.95, blue: 0.82, alpha: 0.98) : comicWhite)
        stroke(ctx, orderBubble, radius: 9, color: isCelebrating ? popPink : brandCol, width: 2.4)

        let topLine: String
        let botLine: String
        let topCol: CGColor
        if isCelebrating {
            topLine = "💖 DELICIOUS! GOOD TASTE!"
            botLine = "“\(quote.line2)”"
            topCol = popPink
        } else {
            let incomingDrink = slidingCocktails.first
            let orderLine = (Int(time / 4.0) % 2 == 0) ? quote.orderPrompt : "再来一杯 满能量特调!"
            topLine = "🍸 点单: \(orderLine)"
            botLine = incomingDrink != nil ? "✨ 特调正沿吧台滑来..." : "VIP 席轮换 · 9娘全员待命"
            topCol = CGColor(red: 0.68, green: 0.10, blue: 0.42, alpha: 1)
        }

        Draw.centeredText(
            ctx,
            truncateText(topLine, maxChars: 20),
            cx: Int(orderBubble.midX),
            y: Int(orderBubble.minY + 6),
            font: .systemFont(ofSize: 10.5, weight: .bold),
            color: topCol
        )
        Draw.centeredText(
            ctx,
            truncateText(botLine, maxChars: 20),
            cx: Int(orderBubble.midX),
            y: Int(orderBubble.minY + 23),
            font: .systemFont(ofSize: 9.5, weight: .bold),
            color: bubbleInk
        )

        // Floating pink/gold hearts (`💖`, `✨`) when a drink lands at the VIP customer!
        if isCelebrating && !reducedMotion {
            let symbols = ["💖", "✨", "🍸", "💖"]
            for h in 0..<4 {
                let u = min(1.0, vipDeliciousAge / 1.45)
                let hx = Double(cardFrame.midX - 38) + Double(h * 26) + sin(time * 7.0 + Double(h)) * 8.0
                let hy = Double(cardFrame.minY - 8) - u * 34.0 - Double(h % 2) * 10.0
                let alpha = CGFloat(max(0.0, 1.0 - u * 0.85))
                Draw.text(
                    ctx,
                    symbols[h % symbols.count],
                    x: Int(hx),
                    y: Int(hy),
                    font: .systemFont(ofSize: 14, weight: .bold),
                    color: popPink.copy(alpha: alpha)!
                )
            }
        }
    }

    // MARK: - 8. Multi-Pose Cyber-Neko Bartender Station (Pour / Vigorous Shake / Slide-Serve)

    private func drawMultiPoseCyberBartender(_ ctx: CGContext, pose: BartenderPose, time: Double,
                                             state: AgentStageState, working: Bool,
                                             critical: Bool, release: Bool, reducedMotion: Bool) {
        // Bartender station sits on the right side of the brass bar counter (x ≈ 1235..1605, y ≈ 125..395)
        let baseRect = CGRect(x: 1245, y: 122, width: 356, height: 262)

        // Dynamic pose-dependent motion offset (not a static sprite bobbing in place!)
        var dx: CGFloat = 0
        var dy: CGFloat = 0
        let sprite: CGImage
        let poseBadgeText: String
        let poseAccent: CGColor

        switch pose {
        case .pourMeasure:
            sprite = CyberBartenderAsset.bartenderSprite
            poseBadgeText = "🍶 POUR & MEASURE · 精准量酒"
            poseAccent = popCyan
            if !reducedMotion {
                dy = CGFloat(sin(time * 3.8) * 2.5)
            }

        case .vigorousShake:
            sprite = CyberBartenderAsset.bartenderShakeSprite
            poseBadgeText = "🧊 VIGOROUS SHAKER · 极速摇壶!"
            poseAccent = popPink
            if !reducedMotion {
                // High-speed rhythmic diagonal cocktail shaker oscillation!
                dx = CGFloat(sin(time * 34.0) * 5.5)
                dy = CGFloat(cos(time * 34.0) * 4.5)
            }

        case .slideServe:
            sprite = CyberBartenderAsset.bartenderSlideServeSprite
            poseBadgeText = "🍸 SLIDE SERVE · 眨眼滑杯出酒!"
            poseAccent = popYellow
            if !reducedMotion {
                let slideAge = max(0.0, min(1.0, (time - lastActionTime) / 0.55))
                dx = -CGFloat((1.0 - slideAge) * 14.0)
                dy = CGFloat(sin(time * 6.0) * 2.0)
            }
        }

        let spriteRect = baseRect.offsetBy(dx: dx, dy: dy)

        // Glowing neon aura ring & motion afterimage behind the bartender during vigorous shaking or overdrive
        if !reducedMotion && (pose == .vigorousShake || release) {
            let ghostRect = baseRect.offsetBy(dx: -dx * 1.15, dy: -dy * 1.15)
            ctx.saveGState()
            ctx.setAlpha(0.32)
            drawCGImage(ctx, sprite, in: ghostRect)
            ctx.restoreGState()

            // Neon shaker motion-blur arcs & ice crystal rings around the shaker
            let arcCenter = CGPoint(x: spriteRect.midX + 68, y: spriteRect.minY + 95)
            ring(ctx, arcCenter, 54, popCyan.copy(alpha: 0.45)!, 3.0)
            ring(ctx, arcCenter, 66, popPink.copy(alpha: 0.32)!, 2.0)
        } else if !reducedMotion && pose == .pourMeasure {
            // Shimmering neon droplets along the pouring stream
            let streamX = spriteRect.minX + 135
            let streamTopY = spriteRect.minY + 118
            for d in 0..<4 {
                let u = (time * 3.2 + Double(d) * 0.25).truncatingRemainder(dividingBy: 1.0)
                let py = streamTopY + CGFloat(u * 48.0)
                circle(ctx, CGPoint(x: streamX, y: py), 2.6, popCyan.copy(alpha: CGFloat(1.0 - u * 0.6))!)
            }
        }

        // Draw active Cyber-Neko Bartender Pose Sprite
        drawCGImage(ctx, sprite, in: spriteRect)

        // Bartender Pose & Action Callout Plaque on the bar counter in front of her
        let plaqueRect = CGRect(x: 1295, y: 376, width: 266, height: 24)
        chamferPlaque(
            ctx,
            plaqueRect,
            text: poseBadgeText,
            fillCol: inkBlack,
            borderCol: poseAccent,
            textCol: poseAccent,
            size: 10.5
        )
    }

    // MARK: - 9. Physical Sliding Neon Cocktails Along the Bar Counter (`x = 1280 -> 380`)

    private func drawSlidingCocktailsAndPopups(_ ctx: CGContext, time: Double,
                                               release: Bool, reducedMotion: Bool) {
        // Draw flying ice crystals & neon sparkles first
        for sp in sparkles {
            let progress = sp.age / sp.duration
            let alpha = CGFloat(max(0.0, 1.0 - progress))
            let col: CGColor = switch sp.colorKind % 4 {
            case 0: popCyan
            case 1: popPink
            case 2: popYellow
            default: popPurple
            }
            if sp.isIceCube {
                let iceRect = CGRect(x: sp.x - sp.size * 0.5, y: sp.y - sp.size * 0.5, width: sp.size, height: sp.size)
                fill(ctx, iceRect, radius: 1.5, color: popCyan.copy(alpha: alpha * 0.88)!)
                stroke(ctx, iceRect, radius: 1.5, color: comicWhite.copy(alpha: alpha)!, width: 1.0)
            } else {
                circle(ctx, CGPoint(x: sp.x, y: sp.y), sp.size * 0.55, col.copy(alpha: alpha)!)
            }
        }

        // Draw each physical Sliding Cocktail Glass on the polished brass counter (`y ≈ 352`)
        for drink in slidingCocktails {
            drawSingleSlidingCocktail(ctx, drink: drink, time: time, reducedMotion: reducedMotion)
        }

        // Draw floating `+350 TIPS! 🍸` and `💖 DELICIOUS! GOOD TASTE!` popups
        for pop in tipPopups {
            let progress = pop.age / pop.duration
            let alpha = CGFloat(max(0.0, min(1.0, (1.0 - progress) * 1.35)))
            let badgeRect = CGRect(x: pop.x - 74, y: pop.y - 16, width: 228, height: 36)

            ctx.saveGState()
            ctx.setAlpha(alpha)
            fill(ctx, badgeRect.offsetBy(dx: 2, dy: 2), radius: 7, color: inkBlack)
            fill(ctx, badgeRect, radius: 7, color: inkBlack.copy(alpha: 0.94)!)
            stroke(ctx, badgeRect, radius: 7, color: pop.isGoldenOverdrive ? popYellow : popGreen, width: 2.2)

            Draw.centeredText(
                ctx,
                pop.tipText,
                cx: Int(badgeRect.midX),
                y: Int(badgeRect.minY + 3),
                font: .monospacedSystemFont(ofSize: 11.5, weight: .bold),
                color: popYellow
            )
            Draw.centeredText(
                ctx,
                truncateText(pop.reactionText, maxChars: 24),
                cx: Int(badgeRect.midX),
                y: Int(badgeRect.minY + 19),
                font: .systemFont(ofSize: 9.5, weight: .bold),
                color: popPink
            )
            ctx.restoreGState()
        }
    }

    private func drawSingleSlidingCocktail(_ ctx: CGContext, drink: SlidingCocktail,
                                           time: Double, reducedMotion: Bool) {
        let cx = drink.x
        let cy = drink.y
        let brandCol = CGColor(red: drink.primaryColor.r, green: drink.primaryColor.g, blue: drink.primaryColor.b, alpha: 1)
        let sloshTilt = reducedMotion ? 0.0 : sin(drink.sloshPhase) * 4.2 * drink.sloshAmp

        // 1. Polished Bar Counter Neon Speed Trail to the right of the sliding glass
        let trailLen: CGFloat = min(135.0, max(45.0, CGFloat(abs(drink.vx)) * 0.28))
        line(ctx, cx + 8, cy + 2, cx + trailLen, cy + 2, popCyan.copy(alpha: 0.78)!, 3.2)
        line(ctx, cx + 14, cy - 3, cx + trailLen * 0.75, cy - 3, popPink.copy(alpha: 0.65)!, 2.0)
        line(ctx, cx + 4, cy + 5, cx + trailLen * 0.55, cy + 5, popYellow.copy(alpha: 0.60)!, 1.5)

        // Glowing reflection ellipse on the brass counter surface
        ctx.saveGState()
        ctx.setFillColor(brandCol.copy(alpha: 0.35)!)
        ctx.fillEllipse(in: CGRect(x: cx - 22, y: cy - 3, width: 44, height: 9))
        ctx.restoreGState()

        // 2. Draw the specific Cocktail Glass silhouette & sloshing neon liquid
        switch drink.kind {
        case .martini:
            // Classic V-shaped Cyber Martini Glass with glowing olive/cherry pick
            let rimLeft = CGPoint(x: cx - 20, y: cy - 42)
            let rimRight = CGPoint(x: cx + 20, y: cy - 42)
            let bowlTip = CGPoint(x: cx, y: cy - 17)
            let baseCenter = CGPoint(x: cx, y: cy)

            // Sloshing neon liquid triangle inside the martini cone
            let liqLeft = CGPoint(x: cx - 15, y: cy - 35 + CGFloat(sloshTilt))
            let liqRight = CGPoint(x: cx + 15, y: cy - 35 - CGFloat(sloshTilt))
            let liqPath = CGMutablePath()
            liqPath.move(to: liqLeft)
            liqPath.addLine(to: liqRight)
            liqPath.addLine(to: bowlTip)
            liqPath.closeSubpath()
            ctx.setFillColor(popPurple.copy(alpha: 0.88)!)
            ctx.addPath(liqPath)
            ctx.fillPath()
            line(ctx, liqLeft.x, liqLeft.y, liqRight.x, liqRight.y, popCyan, 2.0)

            // Stem, base & crystal cone outline
            line(ctx, bowlTip.x, bowlTip.y, baseCenter.x, baseCenter.y, comicWhite, 2.4)
            line(ctx, cx - 13, cy, cx + 13, cy, comicWhite, 2.6)
            line(ctx, rimLeft.x, rimLeft.y, bowlTip.x, bowlTip.y, comicWhite, 2.2)
            line(ctx, rimRight.x, rimRight.y, bowlTip.x, bowlTip.y, comicWhite, 2.2)
            line(ctx, rimLeft.x, rimLeft.y, rimRight.x, rimRight.y, popCyan.copy(alpha: 0.85)!, 1.6)

            // Cocktail pick + glowing neon cherry
            line(ctx, cx - 4, cy - 28, cx + 14, cy - 49, brassRim, 1.5)
            circle(ctx, CGPoint(x: cx + 9, y: cy - 42), 3.6, popPink)

        case .oldFashioned:
            // Heavy Lowball Rocks Glass with glowing amber liquid & large crystal ice cube
            let glassBox = CGRect(x: cx - 16, y: cy - 34, width: 32, height: 34)
            fill(ctx, glassBox, radius: 3, color: inkBlack.copy(alpha: 0.55)!)

            // Sloshing amber-orange liquid
            let liqPath = CGMutablePath()
            liqPath.move(to: CGPoint(x: glassBox.minX + 3, y: cy - 23 + CGFloat(sloshTilt)))
            liqPath.addLine(to: CGPoint(x: glassBox.maxX - 3, y: cy - 23 - CGFloat(sloshTilt)))
            liqPath.addLine(to: CGPoint(x: glassBox.maxX - 3, y: glassBox.maxY - 3))
            liqPath.addLine(to: CGPoint(x: glassBox.minX + 3, y: glassBox.maxY - 3))
            liqPath.closeSubpath()
            ctx.setFillColor(popOrange.copy(alpha: 0.88)!)
            ctx.addPath(liqPath)
            ctx.fillPath()

            // Floating cyan ice cube inside the rocks glass
            let iceBox = CGRect(x: cx - 7, y: cy - 24 + CGFloat(sloshTilt * 0.4), width: 14, height: 12)
            fill(ctx, iceBox, radius: 2, color: popCyan.copy(alpha: 0.78)!)
            stroke(ctx, iceBox, radius: 2, color: comicWhite, width: 1.2)
            stroke(ctx, glassBox, radius: 3, color: comicWhite, width: 2.2)
            line(ctx, glassBox.minX + 3, cy - 23 + CGFloat(sloshTilt),
                 glassBox.maxX - 3, cy - 23 - CGFloat(sloshTilt), popYellow, 2.0)

        case .layeredRainbowMargarita:
            // Tall Layered Rainbow Margarita Coupé with citrus wheel garnish
            let bowlTopY = cy - 44
            let bowlMidY = cy - 18
            let layerColors = [popCyan, popYellow, popPink]
            for (idx, col) in layerColors.enumerated() {
                let y0 = bowlMidY - CGFloat(idx + 1) * 7.5 + CGFloat(sloshTilt * Double(idx) * 0.25)
                let halfW = 7.0 + CGFloat(idx + 1) * 4.5
                let layerRect = CGRect(x: cx - halfW, y: y0, width: halfW * 2, height: 7.2)
                fill(ctx, layerRect, radius: 2, color: col.copy(alpha: 0.90)!)
            }
            line(ctx, cx, bowlMidY, cx, cy, comicWhite, 2.4)
            line(ctx, cx - 13, cy, cx + 13, cy, comicWhite, 2.6)
            line(ctx, cx - 21, bowlTopY, cx, bowlMidY, comicWhite, 2.2)
            line(ctx, cx + 21, bowlTopY, cx, bowlMidY, comicWhite, 2.2)
            // Citrus slice on the left rim
            circle(ctx, CGPoint(x: cx - 20, y: bowlTopY - 2), 6.5, popOrange)
            ring(ctx, CGPoint(x: cx - 20, y: bowlTopY - 2), 6.5, popYellow, 1.5)

        case .goldenChalice24K:
            // Luxury 24K Golden Chalice with overflowing golden-cyan overdrive foam & star sparkles
            let cupRect = CGRect(x: cx - 18, y: cy - 46, width: 36, height: 26)
            fill(ctx, cupRect, radius: 7, color: brassGold)
            stroke(ctx, cupRect, radius: 7, color: popYellow, width: 2.4)
            // Stem & jeweled base
            line(ctx, cx, cy - 20, cx, cy, popYellow, 4.0)
            line(ctx, cx - 15, cy, cx + 15, cy, popYellow, 3.2)
            circle(ctx, CGPoint(x: cx, y: cy - 33), 5.0, popCyan)
            // Glowing liquid crest
            line(ctx, cx - 15, cy - 45 + CGFloat(sloshTilt),
                 cx + 15, cy - 45 - CGFloat(sloshTilt), popCyan, 3.0)
        }

        // Mini floating label above the sliding cocktail showing which VIP heroine ordered it
        let card = CrewPassAsset.card(at: drink.targetHeroineIdx)
        Draw.centeredText(
            ctx,
            "→ \(card.code)",
            cx: Int(cx),
            y: Int(cy - 60),
            font: .monospacedSystemFont(ofSize: 9.5, weight: .bold),
            color: popYellow
        )
    }

    // MARK: - Seat Binding & 9-Heroine Rotation

    private struct SeatBinding {
        let cardIndex: Int
        let card: CrewPassAsset.Card
        let entry: AgentEntry?
        let projectName: String
        let progressPct: Double
        let isWorking: Bool
        let isWaiting: Bool
        let toolLabel: String
    }

    private func buildSeatBindings(agents: [AgentEntry], state: AgentStageState, time: TimeInterval) -> [SeatBinding] {
        let sorted = agents.sorted { a, b in
            if a.isWorking != b.isWorking { return a.isWorking }
            if a.waiting != b.waiting { return a.waiting }
            return a.secondsSinceActive < b.secondsSinceActive
        }

        let rotStep = Int(max(0, time) / 6.0)
        let extraHeroines = [4, 5, 6, 8, 0, 1, 2, 3, 7]

        var bindings: [SeatBinding] = []
        var usedCardIndices = Set<Int>()

        for seat in Self.seats {
            let entry: AgentEntry? = seat.index < sorted.count ? sorted[seat.index] : nil

            let cardIdx: Int
            if let entry {
                let baseIdx: Int = switch entry.kind {
                case .gemini: 0
                case .claude: 1
                case .codex:  2
                }
                if !usedCardIndices.contains(baseIdx) {
                    cardIdx = baseIdx
                } else {
                    let alt = extraHeroines[(seat.index + rotStep) % extraHeroines.count]
                    cardIdx = usedCardIndices.contains(alt) ? seat.defaultCardIndex : alt
                }
            } else {
                let cyclePool = [seat.defaultCardIndex, 4, 5, 6, 8]
                let candidate = cyclePool[(seat.index + rotStep) % cyclePool.count]
                cardIdx = usedCardIndices.contains(candidate) ? seat.defaultCardIndex : candidate
            }
            usedCardIndices.insert(cardIdx)

            let card = CrewPassAsset.card(at: cardIdx)
            let rawProj = entry?.project?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let projName = rawProj.isEmpty
                ? Self.fallbackProjects[(seat.index + cardIdx) % Self.fallbackProjects.count]
                : rawProj

            let pct: Double
            if state.phase == .erupting || state.phase == .cooling {
                pct = 100.0
            } else if let cur = entry?.stepCurrent, let tot = entry?.stepTotal, tot > 0 {
                pct = min(100.0, max(8.0, Double(cur) / Double(tot) * 100.0))
            } else if entry?.isWorking == true {
                let base = max(15.0, Double(state.energy) / Double(AgentStageState.threshold) * 100.0)
                pct = min(98.0, base + Double((seat.index * 11) % 20))
            } else if entry?.waiting == true {
                pct = 100.0
            } else {
                let base = Double(state.energy) / Double(AgentStageState.threshold) * 100.0
                pct = max(18.0, min(95.0, base > 0 ? base : Double(35 + seat.index * 14)))
            }

            let toolLabel: String
            if let sig = entry?.toolSignal {
                toolLabel = AgentToolCategory(name: sig.name).label
            } else {
                let cats = AgentToolCategory.allCases
                toolLabel = cats[(seat.index + state.energy) % cats.count].label
            }

            bindings.append(SeatBinding(
                cardIndex: cardIdx,
                card: card,
                entry: entry,
                projectName: projName,
                progressPct: pct,
                isWorking: entry?.isWorking ?? false,
                isWaiting: entry?.waiting ?? false,
                toolLabel: toolLabel
            ))
        }
        return bindings
    }

    // MARK: - 1. Rainy Cyberpunk Window on the Far Left (x: 18..310, y: 18..345)

    private func drawRainyCyberpunkWindow(_ ctx: CGContext, time: Double, working: Bool,
                                          release: Bool, reducedMotion: Bool) {
        let winRect = CGRect(x: 18, y: 18, width: 288, height: 326)
        ctx.saveGState()
        ctx.clip(to: winRect)

        let streakCount = 26
        for i in 0..<streakCount {
            let speed = reducedMotion ? 0.0 : (1.35 + Double(i % 5) * 0.32)
            let phase = (time * speed + Double(i) * 0.21).truncatingRemainder(dividingBy: 1.0)
            let xBase = Double(winRect.minX) + Double((i * 37) % 270)
            let yTop = Double(winRect.minY) - 20.0 + phase * Double(winRect.height + 40.0)
            let len = 16.0 + Double((i * 13) % 18)
            let dx = -len * 0.28
            let isPink = (i % 3 == 0)
            let col = (isPink ? popPink : popCyan).copy(alpha: CGFloat(0.28 + 0.18 * sin(time * 4.0 + Double(i))))!
            line(ctx, CGFloat(xBase), CGFloat(yTop), CGFloat(xBase + dx), CGFloat(yTop + len), col, 1.3)
        }

        let flicker = 0.12 + 0.08 * sin(time * (working ? 11.0 : 4.5))
        circle(ctx, CGPoint(x: 68, y: 56), 44, popCyan.copy(alpha: CGFloat(flicker))!)
        circle(ctx, CGPoint(x: 162, y: 92), 36, popPink.copy(alpha: CGFloat(flicker * 0.9))!)

        ctx.restoreGState()

        chamferPlaque(
            ctx,
            CGRect(x: 16, y: 12, width: 236, height: 26),
            text: release ? "🍸 VA-11 HALL-A · 满能出酒!" : "🍸 VA-11 HALL-A · 小费 +\(totalTipsEarned)",
            fillCol: inkBlack.copy(alpha: 0.90)!,
            borderCol: release ? popYellow : popPink,
            textCol: release ? popYellow : popCyan,
            size: 11.0
        )
    }

    // MARK: - 2. Top 5 Holographic Project Screens

    private func drawHolographicProjectScreen(_ ctx: CGContext, seat: SeatLayout, binding: SeatBinding,
                                              state: AgentStageState, time: Double,
                                              release: Bool, reducedMotion: Bool) {
        let r = seat.screenRect
        let neon = CGColor(red: seat.neonColor.r, green: seat.neonColor.g, blue: seat.neonColor.b, alpha: 1)
        let card = binding.card
        let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)

        if binding.isWaiting {
            let pulse = 0.55 + 0.40 * sin(time * 9.0)
            stroke(ctx, r.insetBy(dx: -1.5, dy: -1.5), radius: 6, color: popYellow.copy(alpha: CGFloat(pulse))!, width: 2.6)
        } else if binding.isWorking || release {
            let pulse = 0.45 + 0.35 * sin(time * 6.5 + Double(seat.index))
            stroke(ctx, r.insetBy(dx: -1.0, dy: -1.0), radius: 6, color: neon.copy(alpha: CGFloat(pulse))!, width: 2.0)
        }

        let avatarRect = CGRect(x: r.minX + 6, y: r.minY + 5, width: 24, height: 24)
        ctx.saveGState()
        ctx.addPath(CGPath(ellipseIn: avatarRect, transform: nil))
        ctx.clip()
        drawCGImage(ctx, card.image, in: avatarRect.insetBy(dx: -2, dy: -3))
        ctx.restoreGState()
        ring(ctx, CGPoint(x: avatarRect.midX, y: avatarRect.midY), 12,
             binding.isWaiting ? popYellow : (binding.isWorking ? popCyan : brandCol), 1.8)

        let tagBox = CGRect(x: r.minX + 33, y: r.minY + 5, width: 42, height: 14)
        fill(ctx, tagBox, radius: 3, color: (binding.isWaiting ? popYellow : neon).copy(alpha: 0.90)!)
        Draw.centeredText(
            ctx,
            "\(binding.cardIndex + 1)·\(card.code)",
            cx: Int(tagBox.midX),
            y: Int(tagBox.minY + 1),
            font: .monospacedSystemFont(ofSize: 9.5, weight: .bold),
            color: inkBlack
        )

        let projTitle = truncateText(binding.projectName, maxChars: 13)
        Draw.text(
            ctx,
            projTitle,
            x: Int(tagBox.maxX + 5),
            y: Int(r.minY + 5),
            font: .monospacedSystemFont(ofSize: 11.0, weight: .bold),
            color: comicWhite
        )

        Draw.text(
            ctx,
            "\(card.name) · \(seat.drinkName)",
            x: Int(r.minX + 34),
            y: Int(r.minY + 19),
            font: .systemFont(ofSize: 9.0, weight: .semibold),
            color: neon.copy(alpha: 0.92)!
        )

        let statusText: String
        let statusCol: CGColor
        if release {
            statusText = "★ 满能特调完成!"
            statusCol = popYellow
        } else if binding.isWaiting {
            statusText = "🔔 等你拍板确认!"
            statusCol = popYellow
        } else if binding.isWorking {
            statusText = "▶ 正在执行: \(binding.toolLabel)"
            statusCol = popGreen
        } else {
            statusText = "☕ 特调小酌待机中"
            statusCol = popCyan.copy(alpha: 0.90)!
        }
        Draw.text(
            ctx,
            statusText,
            x: Int(r.minX + 9),
            y: Int(r.minY + 37),
            font: .systemFont(ofSize: 10.5, weight: .bold),
            color: inkBlack
        )
        Draw.text(
            ctx,
            statusText,
            x: Int(r.minX + 8),
            y: Int(r.minY + 36),
            font: .systemFont(ofSize: 10.5, weight: .bold),
            color: statusCol
        )

        let pctInt = Int(binding.progressPct.rounded())
        Draw.text(
            ctx,
            "PROGRESS",
            x: Int(r.minX + 8),
            y: Int(r.minY + 53),
            font: .monospacedSystemFont(ofSize: 8.5, weight: .bold),
            color: comicWhite.copy(alpha: 0.78)!
        )
        Draw.text(
            ctx,
            String(format: "%3d%%", pctInt),
            x: Int(r.maxX - 38),
            y: Int(r.minY + 52),
            font: .monospacedSystemFont(ofSize: 9.5, weight: .bold),
            color: binding.isWaiting || release ? popYellow : neon
        )

        let barRect = CGRect(x: r.minX + 8, y: r.minY + 65, width: r.width - 16, height: 11)
        fill(ctx, barRect, radius: 3, color: inkBlack.copy(alpha: 0.85)!)
        stroke(ctx, barRect, radius: 3, color: neon.copy(alpha: 0.65)!, width: 1.2)

        let totalSegs = 12
        let litSegs = Int((binding.progressPct / 100.0 * Double(totalSegs)).rounded())
        let segGap: CGFloat = 2.0
        let segW = (barRect.width - 6.0 - CGFloat(totalSegs - 1) * segGap) / CGFloat(totalSegs)
        for s in 0..<totalSegs {
            let sx = barRect.minX + 3.0 + CGFloat(s) * (segW + segGap)
            let segRect = CGRect(x: sx, y: barRect.minY + 2.0, width: segW, height: barRect.height - 4.0)
            if s < litSegs {
                let segCol = release || binding.isWaiting ? popYellow : (s >= totalSegs - 2 ? popCyan : neon)
                fill(ctx, segRect, radius: 1.5, color: segCol)
            } else {
                fill(ctx, segRect, radius: 1.5, color: neon.copy(alpha: 0.14)!)
            }
        }
    }

    // MARK: - 3. Middle 5 Comic Speech Bubbles (Witty Live Chinese Lines & Drink Orders)

    private func drawComicSpeechBubble(_ ctx: CGContext, seat: SeatLayout, binding: SeatBinding,
                                       state: AgentStageState, time: Double, release: Bool) {
        let b = seat.bubbleRect
        let maxLineChars = b.width < 120 ? 10 : (b.width < 140 ? 11 : 12)
        let proj = truncateText(binding.projectName, maxChars: maxLineChars - 2)
        let card = binding.card
        let quote = Self.signatureQuotes[binding.cardIndex % Self.signatureQuotes.count]

        let line1: String
        let line2: String
        var highlightColor = bubbleInk

        if release {
            line1 = truncateText("干杯！20/20 满能特调★", maxChars: maxLineChars + 2)
            line2 = truncateText("\(state.activeCombo.badge)!", maxChars: maxLineChars + 2)
            highlightColor = CGColor(red: 0.72, green: 0.12, blue: 0.38, alpha: 1)
        } else if binding.isWaiting {
            line1 = "主人！\(proj)"
            line2 = "等你拍板确认啦 🔔"
            highlightColor = CGColor(red: 0.78, green: 0.14, blue: 0.12, alpha: 1)
        } else if binding.isWorking {
            if let step = binding.entry?.stepText, !step.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let clean = step.trimmingCharacters(in: .whitespacesAndNewlines)
                line1 = "正在猛改 \(proj)"
                line2 = truncateText(clean, maxChars: maxLineChars)
            } else {
                line1 = "正在猛改 \(proj)"
                line2 = truncateText(quote.orderPrompt, maxChars: maxLineChars)
            }
            highlightColor = CGColor(red: 0.10, green: 0.34, blue: 0.62, alpha: 1)
        } else {
            let mode = Int(time / 4.5 + Double(seat.index)) % 3
            if mode == 0 {
                line1 = truncateText("\(card.name)点单:", maxChars: maxLineChars)
                line2 = truncateText(quote.orderPrompt, maxChars: maxLineChars)
                highlightColor = CGColor(red: 0.65, green: 0.12, blue: 0.44, alpha: 1)
            } else if mode == 1 {
                line1 = truncateText("\(card.name)·\(proj)", maxChars: maxLineChars)
                line2 = truncateText(quote.line2, maxChars: maxLineChars)
            } else {
                line1 = truncateText(quote.line1, maxChars: maxLineChars)
                line2 = truncateText(quote.line2, maxChars: maxLineChars)
            }
        }

        let fontSize: CGFloat = b.width < 120 ? 9.0 : (b.width < 135 ? 9.5 : 10.5)
        let cy = Int(b.midY)
        Draw.centeredText(
            ctx,
            line1,
            cx: Int(b.midX),
            y: cy - Int(fontSize) - 2,
            font: .systemFont(ofSize: fontSize, weight: .bold),
            color: highlightColor
        )
        Draw.centeredText(
            ctx,
            line2,
            cx: Int(b.midX),
            y: cy + 2,
            font: .systemFont(ofSize: fontSize, weight: .bold),
            color: bubbleInk
        )
    }

    // MARK: - 4. Fizzy Glowing Cocktail Glasses on the Brass Counter

    private func drawCounterCocktailGlasses(_ ctx: CGContext, seatBindings: [SeatBinding],
                                            state: AgentStageState, time: Double,
                                            pressure: Double, release: Bool, reducedMotion: Bool) {
        for (seat, binding) in zip(Self.seats, seatBindings) {
            let g = seat.glassRect
            let neon = CGColor(red: seat.neonColor.r, green: seat.neonColor.g, blue: seat.neonColor.b, alpha: 1)

            let fillRatio = CGFloat(0.45 + 0.45 * (binding.progressPct / 100.0))
            let waveOffset = reducedMotion ? 0.0 : CGFloat(sin(time * 5.5 + Double(seat.index) * 1.4) * 1.8)
            let surfaceY = g.maxY - g.height * fillRatio + waveOffset

            line(
                ctx,
                g.minX + 5,
                surfaceY,
                g.maxX - 5,
                surfaceY,
                (release ? popYellow : neon).copy(alpha: 0.85)!,
                2.0
            )
            line(
                ctx,
                g.minX + 8,
                surfaceY - 1.5,
                g.maxX - 8,
                surfaceY - 1.5,
                comicWhite.copy(alpha: 0.70)!,
                1.0
            )

            if !reducedMotion {
                let bubbleCount = binding.isWorking || release ? 7 : 4
                for b in 0..<bubbleCount {
                    let speed = (binding.isWorking || release ? 1.45 : 0.75) + Double(b % 3) * 0.25
                    let u = (time * speed + Double(b) * 0.23 + Double(seat.index) * 0.17)
                        .truncatingRemainder(dividingBy: 1.0)
                    let by = Double(g.maxY - 4) - u * Double(g.height + 12)
                    let bx = Double(g.midX) + sin(time * 4.5 + Double(b * 2 + seat.index)) * Double(g.width * 0.28)
                    let rad: CGFloat = (b % 2 == 0) ? 2.2 : 1.5
                    let alpha = CGFloat(max(0, 1.0 - u * 0.85))
                    circle(ctx, CGPoint(x: bx, y: by), rad, (release ? popYellow : neon).copy(alpha: alpha * 0.85)!)
                    circle(ctx, CGPoint(x: bx - 0.5, y: by - 0.5), rad * 0.5, comicWhite.copy(alpha: alpha)!)
                }
            }
        }
    }

    // MARK: - 5. Bottom-Center Bar Order / Combo Ticker Plaque + 9-Heroine Mini Roster

    private func drawBottomBarOrderTickerPlaque(_ ctx: CGContext, agents: [AgentEntry],
                                                state: AgentStageState, time: Double,
                                                pose: BartenderPose, working: Bool,
                                                anyWaiting: Bool, release: Bool) {
        let energyVal = (release || state.phase == .cooling) ? 20 : state.energy
        let combo = state.activeCombo

        let plaqueRect = CGRect(x: 370, y: 432, width: 1180, height: 38)
        chamferPlaque(
            ctx,
            plaqueRect,
            text: "",
            fillCol: inkBlack.copy(alpha: 0.94)!,
            borderCol: release ? popYellow : (anyWaiting ? popOrange : popCyan),
            textCol: comicWhite,
            size: 13
        )

        let shakerRect = CGRect(x: plaqueRect.minX - 18, y: plaqueRect.minY - 14, width: 56, height: 56)
        drawCGImage(ctx, CyberBartenderAsset.shakerEmblem, in: shakerRect)

        let actionTag: String = switch pose {
        case .pourMeasure:   "量酒调配"
        case .vigorousShake: "极速摇壶"
        case .slideServe:    "滑杯送达"
        }
        let tickerText = release
            ? "🍹 满能出酒: 20/20 · \(combo.badge) · 已送达 \(totalDrinksServed) 杯"
            : "🍹 调酒蓄能: \(String(format: "%02d", energyVal))/20 · 动作:[\(actionTag)] · 小费:+\(totalTipsEarned)"
        Draw.text(
            ctx,
            tickerText,
            x: Int(plaqueRect.minX + 44),
            y: Int(plaqueRect.minY + 6),
            font: .monospacedSystemFont(ofSize: 12.0, weight: .bold),
            color: release ? popYellow : comicWhite
        )

        let segStartX = plaqueRect.minX + 44
        for k in 0..<20 {
            let lit = k < energyVal
            let src = k < state.energySources.count ? state.energySources[k] : state.lastPulseKind
            let col: CGColor = switch src {
            case .gemini: popPurple
            case .codex:  popCyan
            case .claude: popOrange
            }
            let seg = CGRect(x: segStartX + CGFloat(k) * 23.5, y: plaqueRect.minY + 24, width: 20.5, height: 7)
            fill(ctx, seg, radius: 2, color: lit ? (release ? popYellow : col) : panelDark)
        }

        // Right section of the plaque: All 9 AI Crew Pass Heroines Mini Portrait Roster Strip
        let rosterStartX = plaqueRect.minX + 538
        let slotW: CGFloat = 68.0
        for idx in 0..<CrewPassAsset.cards.count {
            let card = CrewPassAsset.card(at: idx)
            let bx = rosterStartX + CGFloat(idx) * slotW
            let pillRect = CGRect(x: bx, y: plaqueRect.minY + 5, width: slotW - 4, height: 28)
            let isVIPTarget = (idx == vipPatronCardIndex) || state.stopCardIndices.contains(idx)
            let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)

            fill(ctx, pillRect, radius: 5, color: (isVIPTarget && release ? popYellow : brandCol).copy(alpha: 0.24)!)
            stroke(ctx, pillRect, radius: 5,
                   color: isVIPTarget ? (release ? popYellow : popCyan) : brandCol.copy(alpha: 0.75)!,
                   width: isVIPTarget ? 1.8 : 1.1)

            let pRect = CGRect(x: pillRect.minX + 3, y: pillRect.minY + 3, width: 22, height: 22)
            ctx.saveGState()
            ctx.addPath(CGPath(ellipseIn: pRect, transform: nil))
            ctx.clip()
            drawCGImage(ctx, card.image, in: pRect.insetBy(dx: -1, dy: -2))
            ctx.restoreGState()

            Draw.text(
                ctx,
                card.code,
                x: Int(pRect.maxX + 3),
                y: Int(pillRect.minY + 2),
                font: .monospacedSystemFont(ofSize: 9.0, weight: .bold),
                color: isVIPTarget ? popYellow : comicWhite
            )
            let shortName = String(card.name.prefix(2))
            Draw.text(
                ctx,
                shortName,
                x: Int(pRect.maxX + 3),
                y: Int(pillRect.minY + 13),
                font: .systemFont(ofSize: 8.5, weight: .bold),
                color: brandCol
            )
        }
    }

    // MARK: - 6. Live Retro Jukebox 10-Band Spectrum on the Far Right (x: 1675..1900)

    private func drawRetroJukeboxSpectrum(_ ctx: CGContext, state: AgentStageState, time: Double,
                                          audioPlaying: Bool, working: Bool, release: Bool,
                                          reducedMotion: Bool) {
        let specRect = CGRect(x: 1714, y: 270, width: 138, height: 76)
        let activeAudio = audioPlaying || working || release

        chamferPlaque(
            ctx,
            CGRect(x: 1682, y: 118, width: 210, height: 24),
            text: audioPlaying ? "🎵 JUKEBOX · BGM PLAYING" : (working ? "🎵 JUKEBOX · SYNTH MIX" : "🎵 JUKEBOX · LO-FI CHILL"),
            fillCol: inkBlack.copy(alpha: 0.90)!,
            borderCol: activeAudio ? popPink : popCyan,
            textCol: activeAudio ? popYellow : comicWhite,
            size: 10.5
        )

        let bands = 10
        let gap: CGFloat = 3.0
        let barW = (specRect.width - 10.0 - CGFloat(bands - 1) * gap) / CGFloat(bands)
        let maxSegs = 10
        let segH: CGFloat = (specRect.height - 8.0) / CGFloat(maxSegs)

        for b in 0..<bands {
            let freqPhase = Double(b) * 0.72 + time * (activeAudio ? 8.5 : 2.4)
            let wave1 = abs(sin(freqPhase))
            let wave2 = abs(cos(Double(b) * 1.15 - time * (activeAudio ? 6.2 : 1.8)))
            let energyBoost = release ? 0.95 : (activeAudio ? 0.78 : 0.32)
            let rawLevel = reducedMotion
                ? (0.35 + Double(b % 4) * 0.12)
                : min(1.0, max(0.15, (wave1 * 0.6 + wave2 * 0.4) * energyBoost + 0.12))
            let litSegs = max(1, Int((rawLevel * Double(maxSegs)).rounded()))

            let bx = specRect.minX + 5.0 + CGFloat(b) * (barW + gap)
            for s in 0..<maxSegs {
                let sy = specRect.maxY - 4.0 - CGFloat(s + 1) * segH
                let cell = CGRect(x: bx, y: sy, width: barW, height: segH - 1.5)
                if s < litSegs {
                    let col: CGColor
                    if s >= 8 {
                        col = popYellow
                    } else if s >= 5 {
                        col = popCyan
                    } else {
                        col = popPink
                    }
                    fill(ctx, cell, radius: 1.2, color: col.copy(alpha: 0.92)!)
                } else {
                    fill(ctx, cell, radius: 1.2, color: popPink.copy(alpha: 0.12)!)
                }
            }
        }

        if !reducedMotion && (activeAudio || state.energy > 0) {
            let notes = ["♪", "♫", "♩", "♬"]
            for n in 0..<4 {
                let u = (time * (0.45 + Double(n) * 0.08) + Double(n) * 0.25).truncatingRemainder(dividingBy: 1.0)
                let ny = 265.0 - u * 115.0
                let nx = 1700.0 + Double(n * 42) + sin(time * 3.2 + Double(n)) * 10.0
                let col = (n % 2 == 0 ? popPink : popCyan).copy(alpha: CGFloat(max(0, 1.0 - u)))!
                Draw.text(
                    ctx,
                    notes[n % notes.count],
                    x: Int(nx),
                    y: Int(ny),
                    font: .systemFont(ofSize: 14, weight: .bold),
                    color: col
                )
            }
        }
    }

    // MARK: - Helpers

    private func truncateText(_ s: String, maxChars: Int) -> String {
        guard s.count > maxChars else { return s }
        return String(s.prefix(max(1, maxChars - 1))) + "…"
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

        let innerRect = rect.insetBy(dx: 3.2, dy: 3.2)
        let innerPath = chamferPath(innerRect, cut: max(2.5, cut - 2.0))
        ctx.saveGState()
        ctx.addPath(innerPath)
        ctx.clip()
        gradient(ctx, innerRect, colors: [gunmetalHi, gunmetalLo])
        ctx.restoreGState()

        ctx.setStrokeColor(borderCol.copy(alpha: 0.90)!)
        ctx.setLineWidth(1.5)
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
        guard rect.height > 0,
              let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil)
        else { return }
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.drawLinearGradient(
            g,
            start: CGPoint(x: rect.minX, y: rect.minY),
            end: CGPoint(x: rect.minX, y: rect.maxY),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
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
