// FighterArenaRenderer.swift — Guilty Gear Strive / Hi-Fi Rush Style 60fps AI Fighting Game Engine
//
// Dedicated 1920 × 480 full-screen cyberpunk fighting game scene combining:
//   1. Hand-painted Guilty Gear / Hi-Fi Rush cel-shaded neon arena stage + cheering AI girl teammates (`FighterArenaAsset.arenaBackdrop`)
//   2. Sandwich-composited Top Arcade HUD Frame (`FighterArenaAsset.hudFrame`) with live P1 Heroine & P2 Boss portraits,
//      live 99 countdown timer, animated HP bars with classic fighting-game red delayed damage trail, and round win gems
//   3. Left P1 AI Heroine Fighter (`FighterArenaAsset.heroineSprite` + all 9 `CrewPassAsset.cards` heroines:
//      双子猫娘, 暖橘娘, 白龙娘, 鲸鱼娘, 千问娘, 月白娘, 阔耳狐娘, 金发娘, 豆包) with active cardholo badge & TENSION meter
//   4. Right P2 Boss `GIGA-BUG.EXE` (`FighterArenaAsset.bossSprite`) with recoil knockback, hit-flash, and overload meter
//   5. Real-Time Tool Call Attacks (Read/Search Dash & Aura, Edit Multi-Slash Sparks, Run Plasma Wave Beam, 20/20 MAX OVERDRIVE K.O.!)
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

final class FighterArenaRenderer {
    // Classic fighting-game delayed red damage trail state for P2 Boss HP bar
    private var bossLagHP: Double = 1.0
    private var lastAnimTime: Double = 0.0
    // Track recent tool action category for dynamic attack choreography
    private var lastObservedEnergy: Int = 0
    private var lastObservedTotalCalls: Int = 0
    private var lastAttackTime: Double = -10.0
    private var lastAttackCategory: AgentToolCategory = .run

    // Dynamic Multi-Pose & Continuous Combo Choreography State
    private enum HeroinePose {
        case idleGuard
        case katanaSlashLunge
        case plasmaCannonBlast
    }

    private struct DamagePopup {
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var text: String
        var isCritical: Bool
        var colorKind: Int
        var age: Double = 0.0
        let duration: Double = 0.88
    }

    private struct ArmorShard {
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var angle: Double
        var spin: Double
        var size: CGFloat
        var isGlowingCore: Bool
        var age: Double = 0.0
        let duration: Double = 0.72
    }

    private struct CommandInputLog {
        var motion: String
        var button: String
        var moveName: String
        var colorKind: Int
        var spawnTime: Double
    }

    private var damagePopups: [DamagePopup] = []
    private var armorShards: [ArmorShard] = []
    private var commandLogs: [CommandInputLog] = []
    private var autoComboCooldown: Double = 0.0
    private var comboStepIndex: Int = 0
    private var activeStrikerAge: Double = 99.0
    private var activeStrikerCardIndex: Int = 1

    private let inkBlack   = CGColor(red: 0.030, green: 0.025, blue: 0.050, alpha: 1)
    private let panelDark  = CGColor(red: 0.065, green: 0.055, blue: 0.115, alpha: 1)
    private let comicWhite = CGColor(red: 0.995, green: 0.985, blue: 0.950, alpha: 1)
    private let popYellow  = CGColor(red: 1.000, green: 0.860, blue: 0.120, alpha: 1)
    private let popPink    = CGColor(red: 1.000, green: 0.160, blue: 0.560, alpha: 1)
    private let popCyan    = CGColor(red: 0.060, green: 0.940, blue: 0.990, alpha: 1)
    private let popOrange  = CGColor(red: 1.000, green: 0.460, blue: 0.120, alpha: 1)
    private let popGreen   = CGColor(red: 0.180, green: 0.960, blue: 0.520, alpha: 1)
    private let popRed     = CGColor(red: 0.980, green: 0.140, blue: 0.220, alpha: 1)
    private let lagRed     = CGColor(red: 1.000, green: 0.260, blue: 0.180, alpha: 0.92)
    private let brassGold  = CGColor(red: 0.880, green: 0.660, blue: 0.220, alpha: 1)
    private let brassDark  = CGColor(red: 0.440, green: 0.290, blue: 0.085, alpha: 1)
    private let brassRim   = CGColor(red: 0.980, green: 0.840, blue: 0.420, alpha: 1)
    private let gunmetalHi = CGColor(red: 0.160, green: 0.140, blue: 0.230, alpha: 0.96)
    private let gunmetalLo = CGColor(red: 0.060, green: 0.050, blue: 0.100, alpha: 0.98)

    func draw(_ ctx: CGContext, entries agents: [AgentEntry], scene: AgentStageScene,
              demo: Bool, reducedMotion: Bool) {
        let state = scene.state
        let t = state.animationTime
        let dt = max(0.0, min(0.15, t - lastAnimTime))
        lastAnimTime = t

        let release = state.phase == .erupting
        let cooling = state.phase == .cooling
        let critical = state.phase == .critical
        let working = agents.contains { $0.isWorking }

        // Determine latest tool call category & pulse age
        let latestPulseAge: Double = state.pulseAt.values.map { max(0.0, t - $0) }.min() ?? 99.0
        if let workingAgent = agents.first(where: { $0.isWorking && $0.toolSignal != nil }),
           let sig = workingAgent.toolSignal {
            lastAttackCategory = AgentToolCategory(name: sig.name)
        } else if let anySig = agents.compactMap(\.toolSignal).first {
            lastAttackCategory = AgentToolCategory(name: anySig.name)
        } else {
            lastAttackCategory = state.stopTargets.last ?? .run
        }

        // Determine active P1 Heroine from CrewPassAsset.cards (all 9 heroines!)
        let activeHeroineIdx = resolveActiveHeroineIndex(agents: agents, state: state)
        let heroineCard = CrewPassAsset.card(at: activeHeroineIdx)
        let brandCol = CGColor(red: heroineCard.brandColor.r,
                               green: heroineCard.brandColor.g,
                               blue: heroineCard.brandColor.b, alpha: 1)

        // Trigger attack choreography on real tool calls OR continuous rhythmic combos while AI is working!
        let realToolFired = (state.totalObservedCalls > lastObservedTotalCalls) || (state.energy > lastObservedEnergy)
        if state.totalObservedCalls != lastObservedTotalCalls {
            lastObservedTotalCalls = state.totalObservedCalls
        }
        if state.energy != lastObservedEnergy {
            lastObservedEnergy = state.energy
        }

        let cycleCategories: [AgentToolCategory] = [.edit, .read, .run, .search, .edit]
        if realToolFired {
            let variedCat: AgentToolCategory = (comboStepIndex % 3 == 1 && lastAttackCategory == .run) ? .edit : lastAttackCategory
            lastAttackCategory = variedCat
            triggerComboStrike(at: t, category: variedCat, activeHeroineIdx: activeHeroineIdx,
                               energy: state.energy, isRealTool: true, release: release, critical: critical)
            autoComboCooldown = 0.88
        } else if !reducedMotion && (working || demo || critical || release) {
            autoComboCooldown -= dt
            if autoComboCooldown <= 0 {
                let effectiveCat = cycleCategories[comboStepIndex % cycleCategories.count]
                lastAttackCategory = effectiveCat
                triggerComboStrike(at: t, category: effectiveCat, activeHeroineIdx: activeHeroineIdx,
                                   energy: max(1, state.energy), isRealTool: false, release: release, critical: critical)
                autoComboCooldown = release ? 0.36 : (critical ? 0.56 : 0.88)
            }
        }

        updateCombatParticles(dt: dt, time: t)

        let attackAge = min(latestPulseAge, max(0.0, t - lastAttackTime))
        let isAttacking = (!reducedMotion && attackAge < 0.46) || release
        let bossIsHitStun = (!reducedMotion && (attackAge < 0.36 || activeStrikerAge < 0.46)) || release

        // Select P1 Heroine Pose dynamically:
        //   · `.idleGuard`         : Breathing martial-arts guard stance when idle or between combo beats
        //   · `.katanaSlashLunge`  : High-speed forward dash with glowing neon katana slash on EDIT / READ / SEARCH melee beats
        //   · `.plasmaCannonBlast` : Heavy outstretched gauntlet stance when firing RUN plasma cannon or 20/20 MAX OVERDRIVE!
        let currentPose: HeroinePose
        if release || (!reducedMotion && attackAge < 0.44 && (lastAttackCategory == .run || lastAttackCategory == .unknown)) {
            currentPose = .plasmaCannonBlast
        } else if !reducedMotion && attackAge < 0.46 {
            currentPose = .katanaSlashLunge
        } else {
            currentPose = .idleGuard
        }

        // Compute P2 Boss HP (depletes 100% -> 0% as state.energy climbs 0 -> 20)
        let targetBossHP: Double
        if release || cooling {
            targetBossHP = 0.0
        } else {
            targetBossHP = max(0.0, min(1.0, 1.0 - Double(state.energy) / Double(AgentStageState.threshold)))
        }
        if targetBossHP > bossLagHP {
            bossLagHP = targetBossHP
        } else {
            // Classic fighting game delayed red damage bar: holds briefly on hit, then drains smoothly
            let drainSpeed = (attackAge < 0.28) ? 0.08 : (release ? 1.8 : 0.55)
            bossLagHP = max(targetBossHP, bossLagHP - dt * drainSpeed)
        }

        // 1. Arena Stage Backdrop + Cheering Teammate Spotlight Pulses
        drawArenaStageBackdrop(ctx, time: t, brandCol: brandCol, working: working,
                               critical: critical, release: release, reducedMotion: reducedMotion)

        // Screen shake during heavy attacks / critical / MAX OVERDRIVE K.O.
        let shakeAmp: Double = reducedMotion ? 0 : (release ? 3.4 : (critical ? 1.5 : (attackAge < 0.25 ? 1.8 : (working ? 0.4 : 0))))
        let sx = sin(t * 71) * shakeAmp
        let sy = cos(t * 59) * shakeAmp * 0.75

        ctx.saveGState()
        ctx.translateBy(x: sx, y: sy)

        // 2. Floor Neon Shockwave & Power Aura Rings under both fighters
        drawArenaFloorAuras(ctx, time: t, heroineCard: heroineCard, brandCol: brandCol,
                            attackAge: attackAge, critical: critical, release: release, reducedMotion: reducedMotion)

        // 3. Right P2 Boss `GIGA-BUG.EXE` with Recoil Knockback, Hit-Stun Pose Switching & Armor Shards
        let bossRecoilX: CGFloat
        if release && !reducedMotion {
            bossRecoilX = CGFloat(24.0 + sin(t * 58.0) * 12.0)
        } else if !reducedMotion && attackAge < 0.42 {
            let decay = max(0.0, 1.0 - attackAge / 0.42)
            bossRecoilX = CGFloat(decay * 28.0 + sin(t * 65.0) * decay * 8.0)
        } else {
            bossRecoilX = 0
        }
        drawBossFighter(ctx, state: state, time: t, recoilX: bossRecoilX,
                        attackAge: attackAge, isHitStun: bossIsHitStun,
                        release: release, reducedMotion: reducedMotion)

        // 4. Left P1 AI Heroine Fighter + Multi-Pose Sprite Switching + Active Crew Card Support Badge
        drawHeroineFighter(ctx, heroineIndex: activeHeroineIdx, heroineCard: heroineCard, brandCol: brandCol,
                           pose: currentPose, state: state, time: t, attackCategory: lastAttackCategory,
                           attackAge: attackAge, critical: critical, release: release, reducedMotion: reducedMotion)

        // 5. Real-Time Tool Call Attack Choreography (Dash / Edit Multi-Slash / Run Plasma Wave / MAX OVERDRIVE Finisher)
        drawRealtimeAttackEffects(ctx, heroineCard: heroineCard, brandCol: brandCol,
                                  pose: currentPose, state: state, time: t, category: lastAttackCategory,
                                  attackAge: attackAge, isAttacking: isAttacking,
                                  bossRecoilX: bossRecoilX, critical: critical,
                                  release: release, cooling: cooling, reducedMotion: reducedMotion)

        // 5B. Tag-Team 9-Heroine Striker Assist Call-In & Flying Damage Popups / Shattered Boss Armor Shards
        drawStrikerAssistAndCombatParticles(ctx, time: t, bossRecoilX: bossRecoilX,
                                            release: release, reducedMotion: reducedMotion)

        // 5C. Arcade Fighting Game Scrolling Command Input Stream (`↓ ↘ → + 🅰`)
        drawCommandInputStream(ctx, time: t, brandCol: brandCol)

        // 6. Sandwich-Composited Top Arcade Health Bar & Timer HUD Frame + Chamfered Name Plaques
        drawTopArcadeHUD(ctx, heroineIndex: activeHeroineIdx, heroineCard: heroineCard, brandCol: brandCol,
                         agents: agents, state: state, time: t, bossHP: targetBossHP, bossLagHP: bossLagHP,
                         critical: critical, release: release, cooling: cooling)

        // 7. Bottom Left P1 TENSION / OVERDRIVE Meter & Bottom Right P2 SYSTEM CORRUPTION Meter
        drawBottomTensionMeters(ctx, heroineIndex: activeHeroineIdx, heroineCard: heroineCard, brandCol: brandCol,
                                state: state, time: t, critical: critical, release: release)

        // 8. Center K.O. / MAX OVERDRIVE / Combo Callout Banner
        drawComboAndKOCallouts(ctx, heroineCard: heroineCard, brandCol: brandCol,
                               state: state, time: t, category: lastAttackCategory,
                               attackAge: attackAge, critical: critical, release: release, cooling: cooling)

        ctx.restoreGState()

        if demo {
            chamferPlaque(ctx, CGRect(x: 1716, y: 448, width: 188, height: 24),
                          text: "DEMO · AI格斗擂台演出", fillCol: inkBlack, borderCol: popYellow, textCol: popYellow, size: 11)
        }
    }

    // MARK: - Active Heroine Selection (All 9 CrewPassAsset Heroines)

    private func resolveActiveHeroineIndex(agents: [AgentEntry], state: AgentStageState) -> Int {
        // When a tool call recently fired or reels have cycled, state.stopCardIndices[0] walks across all 9 heroines
        // (双子猫娘, 暖橘娘, 白龙娘, 鲸鱼娘, 千问娘, 月白娘, 阔耳狐娘, 金发娘, 豆包).
        // If energy > 0, blend the working agent kind with stopCardIndices[0] so all 9 heroines take the stage!
        if state.energy > 0 || state.phase == .erupting || state.phase == .cooling {
            let idx = state.stopCardIndices[0]
            if idx >= 0 && idx < CrewPassAsset.cards.count {
                return idx
            }
        }
        if let workingAgent = agents.first(where: { $0.isWorking }) {
            switch workingAgent.kind {
            case .gemini: return 0 // 双子猫娘
            case .claude: return 1 // 暖橘娘
            case .codex:  return 2 // 白龙娘
            }
        }
        switch state.lastPulseKind {
        case .gemini: return 0
        case .claude: return 1
        case .codex:  return 2
        }
    }

    // MARK: - 1. Arena Stage Backdrop & Cheering AI Sisters

    private func drawArenaStageBackdrop(_ ctx: CGContext, time: Double, brandCol: CGColor,
                                        working: Bool, critical: Bool, release: Bool, reducedMotion: Bool) {
        drawCGImage(ctx, FighterArenaAsset.arenaBackdrop, in: CGRect(x: 0, y: 0, width: 1920, height: 480))

        // Dynamic cheering lightstick glow & neon rope pulse behind the fighters
        if !reducedMotion {
            let pulse = 0.5 + 0.5 * sin(time * (release ? 18.0 : (critical ? 11.0 : 5.5)))
            // Spotlight cones over the 3 cheering AI girl teammates in the upper-middle gallery
            let stickPositions: [(CGPoint, CGColor)] = [
                (CGPoint(x: 562, y: 68), popPink),
                (CGPoint(x: 856, y: 102), popCyan),
                (CGPoint(x: 1086, y: 92), popCyan),
                (CGPoint(x: 1368, y: 72), popPink)
            ]
            for (pt, col) in stickPositions {
                circle(ctx, pt, CGFloat(14.0 + pulse * 10.0), col.copy(alpha: CGFloat(0.22 + pulse * 0.20))!)
                circle(ctx, pt, 4.5, comicWhite.copy(alpha: 0.85)!)
            }

            // Cheering speech/signboard callout plaques above the background AI sisters (hidden during K.O. banner)
            if !release && !critical {
                let signBounce = CGFloat(sin(time * 6.5) * 2.5)
                chamferPlaque(ctx, CGRect(x: 615, y: 112 + signBounce, width: 162, height: 22),
                              text: "AI SISTERS · 全员应援!", fillCol: inkBlack.copy(alpha: 0.88)!,
                              borderCol: popCyan, textCol: popCyan, size: 10.0)
                chamferPlaque(ctx, CGRect(x: 1142, y: 112 - signBounce, width: 166, height: 22),
                              text: "CRUSH GIGA-BUG.EXE!",
                              fillCol: inkBlack.copy(alpha: 0.88)!,
                              borderCol: popPink,
                              textCol: comicWhite, size: 10.0)
            }
        }
    }

    // MARK: - 2. Floor Neon Aura Rings & Perspective Grid Pulses

    private func drawArenaFloorAuras(_ ctx: CGContext, time: Double, heroineCard: CrewPassAsset.Card,
                                     brandCol: CGColor, attackAge: Double,
                                     critical: Bool, release: Bool, reducedMotion: Bool) {
        // Left P1 Floor Aura Ring (centered under heroine feet at x=330, y=432)
        let p1Foot = CGPoint(x: 330, y: 432)
        ctx.saveGState()
        ctx.translateBy(x: p1Foot.x, y: p1Foot.y)
        ctx.scaleBy(x: 1.0, y: 0.24)
        let p1Pulse = reducedMotion ? 0.0 : sin(time * 9.0) * 12.0
        circle(ctx, .zero, CGFloat(155.0 + p1Pulse), brandCol.copy(alpha: release ? 0.38 : 0.22)!)
        ring(ctx, .zero, CGFloat(148.0 + p1Pulse), popCyan.copy(alpha: 0.78)!, 4.0)
        ring(ctx, .zero, CGFloat(112.0 - p1Pulse * 0.6), popPink.copy(alpha: 0.65)!, 3.0)
        ctx.restoreGState()

        // Right P2 Boss Hazard Floor Ring (centered under Boss feet at x=1510, y=434)
        let p2Foot = CGPoint(x: 1510, y: 434)
        ctx.saveGState()
        ctx.translateBy(x: p2Foot.x, y: p2Foot.y)
        ctx.scaleBy(x: 1.0, y: 0.24)
        let p2Pulse = reducedMotion ? 0.0 : cos(time * 8.0) * 14.0
        circle(ctx, .zero, CGFloat(210.0 + p2Pulse), popRed.copy(alpha: release ? 0.45 : 0.24)!)
        ring(ctx, .zero, CGFloat(198.0 + p2Pulse), popRed.copy(alpha: 0.80)!, 4.5)
        ring(ctx, .zero, CGFloat(145.0 - p2Pulse * 0.5), popOrange.copy(alpha: 0.60)!, 3.0)
        ctx.restoreGState()
    }

    // MARK: - 3. Right P2 Boss `GIGA-BUG.EXE` (Dynamic Menacing Pose vs Hit-Stun Recoil Pose!)

    private func drawBossFighter(_ ctx: CGContext, state: AgentStageState, time: Double,
                                 recoilX: CGFloat, attackAge: Double, isHitStun: Bool,
                                 release: Bool, reducedMotion: Bool) {
        let breathY = reducedMotion ? 0.0 : CGFloat(sin(time * 4.2) * 5.5)
        let lurchX  = reducedMotion ? 0.0 : CGFloat(cos(time * 2.8) * 4.0)
        let shakeY  = (isHitStun && !reducedMotion) ? CGFloat(cos(time * 68.0) * (release ? 8.5 : 5.5)) : 0.0

        // Boss sprite bounding box (~516 × 368 on the right side of the arena)
        let bossRect = CGRect(x: 1255 + lurchX + recoilX,
                              y: 88 + breathY + shakeY,
                              width: 516,
                              height: 368)

        let activeBossImg = isHitStun ? FighterArenaAsset.bossHitStunSprite : FighterArenaAsset.bossSprite

        // Crimson glitch afterimage ghost behind Boss when taking damage or during K.O. eruption
        if !reducedMotion && (isHitStun || release) {
            ctx.saveGState()
            ctx.setAlpha(release ? 0.58 : 0.42)
            drawCGImage(ctx, activeBossImg, in: bossRect.offsetBy(dx: 18, dy: -6))
            ctx.restoreGState()
        }

        // Main Boss Sprite (`GIGA-BUG.EXE` — switches to dramatic chest-exploding Hit-Stun sprite on impact!)
        drawCGImage(ctx, activeBossImg, in: bossRect)

        // Glowing red mechanical eye flare & chest core spark burst when in Hit-Stun
        if isHitStun {
            let corePt = CGPoint(x: bossRect.midX - 18, y: bossRect.midY + 6)
            let sparkPulse = reducedMotion ? 1.0 : (0.75 + 0.35 * sin(time * 38.0))
            circle(ctx, corePt, CGFloat(38.0 * sparkPulse), popRed.copy(alpha: 0.34)!)
            circle(ctx, corePt, CGFloat(18.0 * sparkPulse), popYellow.copy(alpha: 0.72)!)
            circle(ctx, corePt, CGFloat(8.0 * sparkPulse), comicWhite)
        } else {
            let eyePt = CGPoint(x: bossRect.minX + 142, y: bossRect.minY + 148)
            let eyePulse = reducedMotion ? 1.0 : (0.7 + 0.3 * sin(time * 16.0))
            circle(ctx, eyePt, CGFloat(16.0 * eyePulse), popRed.copy(alpha: 0.45)!)
            circle(ctx, eyePt, CGFloat(6.0 * eyePulse), comicWhite)
        }

        // Chamfered Boss Status Tag floating near Boss lower chassis
        let bugTagRect = CGRect(x: bossRect.maxX - 234, y: bossRect.maxY - 68, width: 214, height: 26)
        let bugText = release ? "⚠ FATAL EXCEPTION · K.O.!" : (isHitStun ? "💥 ARMOR BREACH · HIT STUN!" : (state.phase == .critical ? "⚠ CORE MELTDOWN · 95%" : "⚠ GIGA-BUG.EXE · ACTIVE"))
        chamferPlaque(ctx, bugTagRect, text: bugText,
                      fillCol: inkBlack.copy(alpha: 0.92)!,
                      borderCol: (release || isHitStun) ? popYellow : popRed,
                      textCol: (release || isHitStun) ? popYellow : popRed, size: 10.5)
    }

    // MARK: - 4. Left P1 AI Heroine Fighter & Multi-Pose Choreography (`Idle Guard` / `Katana Slash Lunge` / `Plasma Cannon`)

    private func drawHeroineFighter(_ ctx: CGContext, heroineIndex: Int, heroineCard: CrewPassAsset.Card,
                                    brandCol: CGColor, pose: HeroinePose, state: AgentStageState, time: Double,
                                    attackCategory: AgentToolCategory, attackAge: Double,
                                    critical: Bool, release: Bool, reducedMotion: Bool) {
        let bobY = reducedMotion ? 0.0 : CGFloat(sin(time * 6.4) * 5.5)

        // Dynamic Fighting Game Lunge Across the Stage!
        // When `pose == .katanaSlashLunge`, P1 lunges deep across the arena right up to the Boss (`x: 185 -> 845`)!
        let dashOffset: CGFloat
        if !reducedMotion && pose == .katanaSlashLunge && attackAge < 0.48 {
            let u = min(1.0, max(0.0, attackAge / 0.48))
            // Fast snap-in lunge (peaks at u=0.32), holds briefly for Hit-Stop, then springs back!
            let lungeCurve: Double
            if u < 0.28 {
                lungeCurve = sin((u / 0.28) * (.pi * 0.5))
            } else if u < 0.52 {
                lungeCurve = 1.0
            } else {
                lungeCurve = cos(((u - 0.52) / 0.48) * (.pi * 0.5))
            }
            let maxReach: Double = (attackCategory == .edit) ? 670.0 : 540.0
            dashOffset = CGFloat(lungeCurve * maxReach)
        } else if !reducedMotion && pose == .plasmaCannonBlast && attackAge < 0.42 {
            let u = 1.0 - attackAge / 0.42
            dashOffset = CGFloat(sin(u * .pi) * 32.0)
        } else {
            dashOffset = 0
        }

        // Select sprite & aspect-matched bounding box for current pose
        let activeHeroSprite: CGImage
        let heroRect: CGRect
        switch pose {
        case .idleGuard:
            activeHeroSprite = FighterArenaAsset.heroineIdleSprite
            heroRect = CGRect(x: 176 + dashOffset, y: 92 + bobY, width: 302, height: 360)
        case .katanaSlashLunge:
            activeHeroSprite = FighterArenaAsset.heroineSlashSprite
            heroRect = CGRect(x: 162 + dashOffset, y: 96 + bobY * 0.4, width: 476, height: 344)
        case .plasmaCannonBlast:
            activeHeroSprite = FighterArenaAsset.heroineSprite
            heroRect = CGRect(x: 148 + dashOffset, y: 94 + bobY * 0.5, width: 374, height: 356)
        }

        // Sandevistan-style neon afterimage ghost trails when dashing across the stage or in Overdrive!
        if !reducedMotion && (dashOffset > 18 || critical || release) {
            let ghostCount = dashOffset > 120 ? 4 : 3
            for g in (1...ghostCount).reversed() {
                let stepX = dashOffset > 120 ? (dashOffset * CGFloat(g) / CGFloat(ghostCount + 1)) : (CGFloat(g) * 22.0)
                let trailRect = CGRect(x: heroRect.minX - stepX, y: heroRect.minY,
                                       width: heroRect.width, height: heroRect.height)
                ctx.saveGState()
                ctx.setAlpha(CGFloat(0.32 / Double(g)))
                drawCGImage(ctx, activeHeroSprite, in: trailRect)
                ctx.restoreGState()
            }
        }

        // Brand-colored Cyber Battle Aura behind the P1 Heroine
        let auraCenter = CGPoint(x: heroRect.midX - 16, y: heroRect.midY + 14)
        let auraR = CGFloat(132.0 + (reducedMotion ? 0 : sin(time * 12.0) * 10.0))
        circle(ctx, auraCenter, auraR, brandCol.copy(alpha: release ? 0.34 : (critical ? 0.24 : 0.14))!)

        // Draw the Active Multi-Pose P1 Cyber-Neko Fighter Sprite
        drawCGImage(ctx, activeHeroSprite, in: heroRect)

        // Active CrewPass Heroine Card Holo-Assist Frame floating on the left side (x: 20, y: 178..314)
        let cardFloatY = reducedMotion ? 0.0 : CGFloat(cos(time * 4.6) * 3.5)
        let assistRect = CGRect(x: 20, y: 176 + cardFloatY, width: 102, height: 132)
        let shadowRect = assistRect.offsetBy(dx: 3, dy: 3)
        fill(ctx, shadowRect, radius: 8, color: inkBlack)

        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: assistRect, cornerWidth: 8, cornerHeight: 8, transform: nil))
        ctx.clip()
        drawCGImage(ctx, heroineCard.image, in: assistRect)
        ctx.restoreGState()

        stroke(ctx, assistRect, radius: 8, color: inkBlack, width: 3.5)
        stroke(ctx, assistRect.insetBy(dx: 2, dy: 2), radius: 6,
               color: release ? popYellow : brandCol, width: 2.2)

        // Mini chamfered badge under the assist card showing the heroine's number & code ("1·GM", "2·CL", etc.)
        chamferPlaque(ctx, CGRect(x: assistRect.minX - 2, y: assistRect.maxY - 12, width: 114, height: 21),
                      text: "\(heroineIndex + 1)·\(heroineCard.code) \(heroineCard.name)",
                      fillCol: inkBlack.copy(alpha: 0.94)!,
                      borderCol: release ? popYellow : brandCol,
                      textCol: release ? popYellow : comicWhite, size: 10.0)

        // Glowing Plasma Charge Orb ONLY when in `.plasmaCannonBlast` stance!
        if pose == .plasmaCannonBlast {
            let palmPt = CGPoint(x: heroRect.minX + 294, y: heroRect.minY + 104)
            let orbPulse = reducedMotion ? 1.0 : (0.85 + 0.25 * sin(time * 22.0))
            circle(ctx, palmPt, CGFloat(28.0 * orbPulse), brandCol.copy(alpha: 0.55)!)
            circle(ctx, palmPt, CGFloat(17.0 * orbPulse), popCyan.copy(alpha: 0.82)!)
            circle(ctx, palmPt, CGFloat(9.5 * orbPulse), comicWhite)
        }
    }

    // MARK: - 5. Real-Time Tool Call Attack Effects (Read/Search, Edit, Run, 20/20 Finisher)

    private func drawRealtimeAttackEffects(_ ctx: CGContext, heroineCard: CrewPassAsset.Card,
                                           brandCol: CGColor, pose: HeroinePose, state: AgentStageState, time: Double,
                                           category: AgentToolCategory, attackAge: Double, isAttacking: Bool,
                                           bossRecoilX: CGFloat, critical: Bool,
                                           release: Bool, cooling: Bool, reducedMotion: Bool) {
        let bobY = reducedMotion ? 0.0 : CGFloat(sin(time * 5.8) * 5.0)
        let beamOrigin = CGPoint(x: 452, y: 198 + bobY)
        let bossTarget = CGPoint(x: 1395 + bossRecoilX, y: 248)

        // A. When `Read` or `Search` fires: Concentric Cyber Scanner Rings & Data Matrix Lock-On around P1 -> P2
        if isAttacking && (category == .read || category == .search) && !release {
            let scanProgress = reducedMotion ? 0.5 : (time * 3.2).truncatingRemainder(dividingBy: 1.0)
            for r in 0..<4 {
                let frac = (scanProgress + Double(r) * 0.25).truncatingRemainder(dividingBy: 1.0)
                let cx = beamOrigin.x + (bossTarget.x - beamOrigin.x) * CGFloat(frac)
                let cy = beamOrigin.y + (bossTarget.y - beamOrigin.y) * CGFloat(frac)
                let rad = CGFloat(24.0 + frac * 68.0)
                ring(ctx, CGPoint(x: cx, y: cy), rad, popCyan.copy(alpha: CGFloat(1.0 - frac * 0.75))!, 3.2)
                ring(ctx, CGPoint(x: cx, y: cy), rad * 0.65, brandCol.copy(alpha: CGFloat(0.85 - frac * 0.6))!, 2.0)
            }
            // Target lock crosshair on Boss
            ring(ctx, bossTarget, 58, popCyan, 3.0)
            line(ctx, bossTarget.x - 74, bossTarget.y, bossTarget.x + 74, bossTarget.y, popCyan, 2.2)
            line(ctx, bossTarget.x, bossTarget.y - 74, bossTarget.x, bossTarget.y + 74, popCyan, 2.2)
        }

        // B. When `pose == .katanaSlashLunge`: Layered Glowing Neon Cross-Slashes & Sonic Impact Rings on the Boss!
        if (pose == .katanaSlashLunge || (isAttacking && category == .edit)) && !release {
            let slashAngles: [Double] = [-0.46, 0.42, -0.14]
            for (idx, ang) in slashAngles.enumerated() {
                let phase = reducedMotion ? 1.0 : (0.72 + 0.28 * sin(time * 32.0 + Double(idx) * 1.4))
                let len = CGFloat(145.0 * phase)
                let sc = CGPoint(x: bossTarget.x + CGFloat((idx - 1) * 24),
                                 y: bossTarget.y + CGFloat((idx - 1) * 22))
                let dx = CGFloat(cos(ang)) * len
                let dy = CGFloat(sin(ang)) * len
                let glowCol = idx % 2 == 0 ? popPink : popCyan
                line(ctx, sc.x - dx, sc.y - dy, sc.x + dx, sc.y + dy, glowCol.copy(alpha: 0.28)!, 20.0)
                line(ctx, sc.x - dx, sc.y - dy, sc.x + dx, sc.y + dy, glowCol, 7.5)
                line(ctx, sc.x - dx * 0.88, sc.y - dy * 0.88, sc.x + dx * 0.88, sc.y + dy * 0.88, comicWhite, 3.0)
            }
            // Concentric glowing hit-shockwave rings instead of spiky polygon starburst
            let ringPulse = reducedMotion ? 0.5 : (time * 4.5).truncatingRemainder(dividingBy: 1.0)
            circle(ctx, bossTarget, 52.0, popPink.copy(alpha: 0.28)!)
            circle(ctx, bossTarget, 24.0, comicWhite.copy(alpha: 0.88)!)
            ring(ctx, bossTarget, CGFloat(34.0 + ringPulse * 68.0), popCyan.copy(alpha: CGFloat(0.92 - ringPulse * 0.65))!, 4.0)
            ring(ctx, bossTarget, CGFloat(20.0 + ringPulse * 44.0), popYellow.copy(alpha: CGFloat(0.88 - ringPulse * 0.60))!, 3.0)
        }

        // C. When `pose == .plasmaCannonBlast` or `release` (20/20 Full Energy):
        //    Multi-layered Plasma Wave Cannon Beam blasting across the 1920px arena with sinusoidal shockwaves!
        let fireBeam = release || (pose == .plasmaCannonBlast && (isAttacking || critical))
        if fireBeam {
            // Soft Volumetric Plasma Beam (multi-layered glowing beam + rotating energy rings, replacing flat polygonal starbursts!)
            let beamScale: CGFloat = release ? 1.75 : (critical ? 1.25 : 0.95)
            let spanX = bossTarget.x - beamOrigin.x
            let spanY = bossTarget.y - beamOrigin.y

            // 5 concentric soft-alpha plasma beam layers for realistic neon bloom
            line(ctx, beamOrigin.x, beamOrigin.y, bossTarget.x, bossTarget.y,
                 (release ? popPink : brandCol).copy(alpha: 0.18)!, 72.0 * beamScale)
            line(ctx, beamOrigin.x, beamOrigin.y, bossTarget.x, bossTarget.y,
                 (release ? popPink : brandCol).copy(alpha: 0.38)!, 48.0 * beamScale)
            line(ctx, beamOrigin.x, beamOrigin.y, bossTarget.x, bossTarget.y,
                 inkBlack.copy(alpha: 0.75)!, 32.0 * beamScale)
            line(ctx, beamOrigin.x, beamOrigin.y, bossTarget.x, bossTarget.y,
                 (release ? popYellow : popCyan).copy(alpha: 0.92)!, 24.0 * beamScale)
            line(ctx, beamOrigin.x, beamOrigin.y, bossTarget.x, bossTarget.y,
                 comicWhite, 11.0 * beamScale)

            // Travelling Mach shock-rings along the plasma beam
            for r in 0..<6 {
                let u = ((time * 3.8 + Double(r) * 0.165).truncatingRemainder(dividingBy: 1.0))
                let rx = beamOrigin.x + spanX * CGFloat(u)
                let ry = beamOrigin.y + spanY * CGFloat(u)
                let ringH = CGFloat(22.0 + sin(u * .pi) * 26.0) * beamScale
                ctx.saveGState()
                ctx.translateBy(x: rx, y: ry)
                ctx.scaleBy(x: 0.36, y: 1.0)
                ring(ctx, .zero, ringH, comicWhite.copy(alpha: CGFloat(0.85 * sin(u * .pi)))!, 3.0)
                ring(ctx, .zero, ringH + 4, (r % 2 == 0 ? popCyan : popPink).copy(alpha: CGFloat(0.65 * sin(u * .pi)))!, 2.0)
                ctx.restoreGState()
            }

            // Soft glowing muzzle flare & multi-ring impact shockwave on Boss
            for (pt, rad, col) in [(beamOrigin, 44.0 * beamScale, popCyan), (bossTarget, 82.0 * beamScale, release ? popYellow : popPink)] {
                circle(ctx, pt, rad * 1.35, col.copy(alpha: 0.22)!)
                circle(ctx, pt, rad * 0.85, col.copy(alpha: 0.48)!)
                circle(ctx, pt, rad * 0.42, comicWhite)
            }
            for s in 0..<10 {
                let a = Double(s) * .pi / 5 + time * 9.0
                let r1 = 22.0 * beamScale
                let r2 = (58.0 + CGFloat((s % 3) * 18)) * beamScale
                line(ctx, bossTarget.x + CGFloat(cos(a)) * r1, bossTarget.y + CGFloat(sin(a)) * r1,
                     bossTarget.x + CGFloat(cos(a)) * r2, bossTarget.y + CGFloat(sin(a)) * r2,
                     (s % 2 == 0 ? comicWhite : popYellow).copy(alpha: 0.88)!, 3.0)
            }

            // Extra explosion shockwave rings on Boss during 20/20 MAX OVERDRIVE K.O.!
            if release {
                let ringPhase = reducedMotion ? 0.6 : (time * 3.2).truncatingRemainder(dividingBy: 1.0)
                let r1 = CGFloat(60.0 + ringPhase * 180.0)
                ring(ctx, bossTarget, r1, popYellow.copy(alpha: CGFloat(1.0 - ringPhase))!, 6.0)
                ring(ctx, bossTarget, r1 * 0.72, popCyan.copy(alpha: CGFloat(1.0 - ringPhase * 0.8))!, 4.0)
            }
        }
    }

    private func drawImpactStarburst(_ ctx: CGContext, center: CGPoint, outerR: CGFloat, innerR: CGFloat,
                                     spikes: Int, time: Double, fillCol: CGColor, rimCol: CGColor) {
        let path = CGMutablePath()
        let totalVerts = spikes * 2
        for i in 0..<totalVerts {
            let angle = Double(i) * .pi / Double(spikes) + time * 4.0
            let isOuter = (i % 2 == 0)
            let jitter = isOuter ? CGFloat(1.0 + 0.18 * sin(Double(i) * 2.7 + time * 15.0)) : 1.0
            let r = (isOuter ? outerR : innerR) * jitter
            let pt = CGPoint(x: center.x + CGFloat(cos(angle)) * r,
                             y: center.y + CGFloat(sin(angle)) * r)
            if i == 0 {
                path.move(to: pt)
            } else {
                path.addLine(to: pt)
            }
        }
        path.closeSubpath()

        ctx.setFillColor(rimCol.copy(alpha: 0.88)!)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.setStrokeColor(inkBlack)
        ctx.setLineWidth(3.0)
        ctx.addPath(path)
        ctx.strokePath()

        // Hot white inner core
        circle(ctx, center, innerR * 0.65, fillCol)
        circle(ctx, center, innerR * 0.35, comicWhite)
    }

    // MARK: - 5B & 5C. Combo Strike Spawner, Tag-Team Striker Assist, Flying Damage Numbers & Command Input Stream

    private func triggerComboStrike(at time: Double, category: AgentToolCategory, activeHeroineIdx: Int,
                                    energy: Int, isRealTool: Bool, release: Bool, critical: Bool) {
        lastAttackTime = time
        comboStepIndex += 1

        // 1. Spawn arcade fighting command input log (`↓ ↘ → + 🅰`)
        let motion: String
        let button: String
        let moveName: String
        let colorKind: Int
        if release {
            motion = "↓ ↘ → ↓ ↘ →"
            button = "EX"
            moveName = "MAX OVERDRIVE"
            colorKind = 3
        } else {
            switch category {
            case .edit:
                motion = (comboStepIndex % 2 == 0) ? "→ ↓ ↘" : "↓ ↙ ←"
                button = "🅱"
                moveName = "KATANA SLASH"
                colorKind = 0
            case .read:
                motion = "↓ ↘ →"
                button = "🅰"
                moveName = "CYBER SCAN"
                colorKind = 1
            case .search:
                motion = "← ↙ ↓ ↘ →"
                button = "🅲"
                moveName = "MATRIX LOCK"
                colorKind = 1
            case .run, .unknown:
                motion = "↓ ↘ → ↓ ↘ →"
                button = "🆂"
                moveName = "PLASMA WAVE"
                colorKind = 2
            }
        }
        commandLogs.append(CommandInputLog(motion: motion, button: button, moveName: moveName,
                                           colorKind: colorKind, spawnTime: time))
        if commandLogs.count > 4 {
            commandLogs.removeFirst(commandLogs.count - 4)
        }

        // 2. Spawn flying damage number popup over Boss (`GIGA-BUG.EXE`)
        let isCrit = release || critical || isRealTool || (comboStepIndex % 3 == 0)
        let baseDmg = 1480 + ((comboStepIndex * 673 + energy * 210) % 2800)
        let dmgVal = release ? 9999 : (isCrit ? baseDmg * 2 : baseDmg)
        let dmgStr = release ? "💥 9999 K.O.!!" : (isCrit ? "⚡ CRIT \(dmgVal)!" : "+\(dmgVal) DMG")
        let jitterX = CGFloat(((comboStepIndex * 53) % 140) - 70)
        let jitterY = CGFloat(((comboStepIndex * 37) % 90) - 45)
        damagePopups.append(DamagePopup(
            x: 1380 + jitterX,
            y: 196 + jitterY,
            vx: CGFloat(25.0 + Double((comboStepIndex * 29) % 75)),
            vy: CGFloat(-135.0 - Double((comboStepIndex * 41) % 65)),
            text: dmgStr,
            isCritical: isCrit,
            colorKind: colorKind
        ))
        if damagePopups.count > 7 {
            damagePopups.removeFirst(damagePopups.count - 7)
        }

        // 3. Spawn shattered red/dark-metal Boss armor shards flying off with gravity!
        let shardCount = release ? 10 : (isCrit ? 7 : 5)
        for s in 0..<shardCount {
            let seed = comboStepIndex * 19 + s * 31
            let vx = CGFloat(-160.0 + Double(seed % 340))
            let vy = CGFloat(-220.0 - Double((seed * 13) % 160))
            armorShards.append(ArmorShard(
                x: 1410 + CGFloat((seed % 90) - 45),
                y: 235 + CGFloat(((seed * 7) % 90) - 45),
                vx: vx,
                vy: vy,
                angle: Double(seed % 360) * .pi / 180.0,
                spin: Double((seed % 2 == 0 ? 1 : -1) * (6 + (seed % 9))),
                size: CGFloat(7.0 + Double(seed % 9)),
                isGlowingCore: (s % 2 == 0)
            ))
        }
        if armorShards.count > 26 {
            armorShards.removeFirst(armorShards.count - 26)
        }

        // 4. Trigger 9-Heroine Tag-Team Striker Assist Call-In on every 3rd combo hit, critical, or Overdrive!
        if release || critical || (comboStepIndex % 3 == 0) {
            activeStrikerAge = 0.0
            let totalCards = max(1, CrewPassAsset.cards.count)
            var candidate = (activeHeroineIdx + 1 + (comboStepIndex % (totalCards - 1))) % totalCards
            if candidate == activeHeroineIdx {
                candidate = (activeHeroineIdx + 1) % totalCards
            }
            activeStrikerCardIndex = candidate
        }
    }

    private func updateCombatParticles(dt: Double, time: Double) {
        guard dt > 0 else {
            return
        }
        activeStrikerAge += dt

        for i in damagePopups.indices.reversed() {
            damagePopups[i].age += dt
            if damagePopups[i].age >= damagePopups[i].duration {
                damagePopups.remove(at: i)
            } else {
                damagePopups[i].x += damagePopups[i].vx * CGFloat(dt)
                damagePopups[i].y += damagePopups[i].vy * CGFloat(dt)
                damagePopups[i].vy += 240.0 * CGFloat(dt)
            }
        }

        for i in armorShards.indices.reversed() {
            armorShards[i].age += dt
            if armorShards[i].age >= armorShards[i].duration {
                armorShards.remove(at: i)
            } else {
                armorShards[i].x += armorShards[i].vx * CGFloat(dt)
                armorShards[i].y += armorShards[i].vy * CGFloat(dt)
                armorShards[i].vy += 520.0 * CGFloat(dt)
                armorShards[i].angle += armorShards[i].spin * dt
            }
        }
    }

    private func drawStrikerAssistAndCombatParticles(_ ctx: CGContext, time: Double, bossRecoilX: CGFloat,
                                                     release: Bool, reducedMotion: Bool) {
        // 1. 9-Heroine Tag-Team Striker Assist Cut-In Banner & Diagonal Assist Laser/Slash!
        let showStriker = !reducedMotion && (activeStrikerAge < 0.78 || release)
        if showStriker {
            let partnerCard = CrewPassAsset.card(at: activeStrikerCardIndex)
            let partnerCol = CGColor(red: partnerCard.brandColor.r,
                                     green: partnerCard.brandColor.g,
                                     blue: partnerCard.brandColor.b, alpha: 1)
            let u = release ? 0.25 : min(1.0, activeStrikerAge / 0.78)
            let slideIn: CGFloat = u < 0.18 ? CGFloat((1.0 - u / 0.18) * -220.0) : (u > 0.78 ? CGFloat(((u - 0.78) / 0.22) * -220.0) : 0.0)

            // Diagonal Assist Laser / Cross-Slash firing from the upper-left Striker Banner straight into Boss's chest!
            let assistOrigin = CGPoint(x: 685 + slideIn, y: 158)
            let bossChest = CGPoint(x: 1410 + bossRecoilX, y: 242)
            line(ctx, assistOrigin.x, assistOrigin.y, bossChest.x, bossChest.y, partnerCol.copy(alpha: 0.30)!, 34.0)
            line(ctx, assistOrigin.x, assistOrigin.y, bossChest.x, bossChest.y, inkBlack.copy(alpha: 0.80)!, 16.0)
            line(ctx, assistOrigin.x, assistOrigin.y, bossChest.x, bossChest.y, partnerCol, 10.0)
            line(ctx, assistOrigin.x, assistOrigin.y, bossChest.x, bossChest.y, comicWhite, 4.0)
            circle(ctx, bossChest, 36.0, partnerCol.copy(alpha: 0.45)!)
            circle(ctx, bossChest, 16.0, comicWhite)

            // Striker Partner Cut-In Card & Callout Plaque at upper-left (`x: 368..694, y: 106..164`) — clear of center banner!
            let bannerRect = CGRect(x: 368 + slideIn, y: 106, width: 326, height: 56)
            chamferPlaque(ctx, bannerRect, text: "",
                          fillCol: inkBlack.copy(alpha: 0.95)!,
                          borderCol: partnerCol,
                          textCol: comicWhite, size: 11.0)

            let portRect = CGRect(x: bannerRect.minX + 8, y: bannerRect.minY + 6, width: 52, height: 46)
            fill(ctx, portRect, radius: 5, color: panelDark)
            ctx.saveGState()
            ctx.addPath(CGPath(roundedRect: portRect, cornerWidth: 5, cornerHeight: 5, transform: nil))
            ctx.clip()
            drawCGImage(ctx, partnerCard.image, in: CGRect(x: portRect.minX - 4, y: portRect.minY - 4, width: 60, height: 68))
            ctx.restoreGState()
            stroke(ctx, portRect, radius: 5, color: partnerCol, width: 2.0)

            Draw.text(ctx, "⚡ STRIKER ASSIST · 乱入合击!",
                      x: Int(portRect.maxX + 10), y: Int(bannerRect.minY + 9),
                      font: .monospacedSystemFont(ofSize: 11.5, weight: .black), color: popYellow)
            Draw.text(ctx, "\(activeStrikerCardIndex + 1)·\(partnerCard.code) \(partnerCard.name) · DUAL SLASH!",
                      x: Int(portRect.maxX + 10), y: Int(bannerRect.minY + 30),
                      font: .monospacedSystemFont(ofSize: 11.0, weight: .bold), color: partnerCol)
        }

        // 2. Shattered Boss Armor Shards flying with rotation & gravity
        for shard in armorShards {
            let lifeFrac = max(0.0, min(1.0, 1.0 - shard.age / shard.duration))
            ctx.saveGState()
            ctx.translateBy(x: shard.x, y: shard.y)
            ctx.rotate(by: CGFloat(shard.angle))
            let r = shard.size
            let p = CGMutablePath()
            p.move(to: CGPoint(x: -r, y: -r * 0.6))
            p.addLine(to: CGPoint(x: r * 0.9, y: -r * 0.8))
            p.addLine(to: CGPoint(x: r * 1.1, y: r * 0.5))
            p.addLine(to: CGPoint(x: -r * 0.5, y: r * 0.9))
            p.closeSubpath()

            ctx.setFillColor((shard.isGlowingCore ? popRed : gunmetalHi).copy(alpha: CGFloat(lifeFrac))!)
            ctx.addPath(p)
            ctx.fillPath()
            ctx.setStrokeColor((shard.isGlowingCore ? popYellow : inkBlack).copy(alpha: CGFloat(lifeFrac))!)
            ctx.setLineWidth(2.0)
            ctx.addPath(p)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 3. Flying Arcade Damage Number Popups (`⚡ CRIT 4820!`, `+2390 DMG`)
        for popup in damagePopups {
            let u = popup.age / popup.duration
            let alpha = CGFloat(max(0.0, min(1.0, u < 0.7 ? 1.0 : (1.0 - (u - 0.7) / 0.3))))
            let popCol: CGColor
            switch popup.colorKind {
            case 0:  popCol = popPink
            case 1:  popCol = popCyan
            case 2:  popCol = popYellow
            default: popCol = popOrange
            }
            let w: CGFloat = popup.isCritical ? 168 : 132
            let h: CGFloat = popup.isCritical ? 28 : 24
            let rect = CGRect(x: popup.x - w * 0.5, y: popup.y - h * 0.5, width: w, height: h)
            ctx.saveGState()
            ctx.setAlpha(alpha)
            chamferPlaque(ctx, rect, text: popup.text,
                          fillCol: popup.isCritical ? popYellow : inkBlack.copy(alpha: 0.94)!,
                          borderCol: popup.isCritical ? inkBlack : popCol,
                          textCol: popup.isCritical ? inkBlack : popCol,
                          size: popup.isCritical ? 12.5 : 11.0)
            ctx.restoreGState()
        }
    }

    private func drawCommandInputStream(_ ctx: CGContext, time: Double, brandCol: CGColor) {
        // Guilty Gear / Street Fighter 6 Training Mode Input History along bottom-left above Tension bar (`x: 18, y: 316..424`)
        let recentLogs = commandLogs.suffix(3)
        guard !recentLogs.isEmpty else {
            return
        }
        var rowY: CGFloat = 318
        for log in recentLogs.reversed() {
            let age = max(0.0, time - log.spawnTime)
            let isNewest = (log.spawnTime == commandLogs.last?.spawnTime) && age < 0.85
            let borderCol: CGColor
            switch log.colorKind {
            case 0:  borderCol = popPink
            case 1:  borderCol = popCyan
            case 2:  borderCol = popYellow
            default: borderCol = popOrange
            }
            let pillRect = CGRect(x: 18, y: rowY, width: 256, height: 24)
            chamferPlaque(ctx, pillRect,
                          text: "\(log.motion) + \(log.button) [\(log.moveName)]",
                          fillCol: isNewest ? borderCol : inkBlack.copy(alpha: 0.90)!,
                          borderCol: isNewest ? comicWhite : borderCol,
                          textCol: isNewest ? inkBlack : comicWhite,
                          size: 10.0)
            rowY += 27
        }
    }

    // MARK: - 6. Sandwich-Composited Top Arcade HUD Frame (1920 × 110)

    private func drawTopArcadeHUD(_ ctx: CGContext, heroineIndex: Int, heroineCard: CrewPassAsset.Card,
                                  brandCol: CGColor, agents: [AgentEntry], state: AgentStageState,
                                  time: Double, bossHP: Double, bossLagHP: Double,
                                  critical: Bool, release: Bool, cooling: Bool) {
        // Exact transparent window coordinates in `FighterArenaAsset.hudFrame` (1920 × 110):
        //   P1 Portrait Octagon : x = 38..170 (w = 132), y = 14..78 (h = 64)
        //   P1 HP Bar Trough    : x = 186..816 (w = 630), y = 30..60 (h = 30)
        //   Center Timer Shield : x = 880..1040 (w = 160), y = 18..78 (h = 60)
        //   P2 HP Bar Trough    : x = 1102..1728 (w = 626), y = 30..60 (h = 30)
        //   P2 Portrait Octagon : x = 1746..1878 (w = 132), y = 14..78 (h = 64)

        // LAYER 1 (Underneath HUD Frame): Draw Portraits, Recessed HP Bars, and Timer Interior!

        // 1A. P1 Active Heroine Portrait inside Left Octagon
        let p1PortRect = CGRect(x: 36, y: 12, width: 136, height: 68)
        fill(ctx, p1PortRect, radius: 8, color: panelDark)
        ctx.saveGState()
        ctx.clip(to: p1PortRect)
        // Crop top half of the CrewPass card so her face fills the portrait octagon
        let p1FaceDrawRect = CGRect(x: p1PortRect.minX - 6, y: p1PortRect.minY - 8, width: 148, height: 158)
        drawCGImage(ctx, heroineCard.image, in: p1FaceDrawRect)
        ctx.restoreGState()

        // 1B. P2 Boss Portrait inside Right Octagon
        let p2PortRect = CGRect(x: 1744, y: 12, width: 136, height: 68)
        fill(ctx, p2PortRect, radius: 8, color: CGColor(red: 0.14, green: 0.03, blue: 0.05, alpha: 1))
        ctx.saveGState()
        ctx.clip(to: p2PortRect)
        drawCGImage(ctx, FighterArenaAsset.bossSprite, in: CGRect(x: p2PortRect.minX - 18, y: p2PortRect.minY - 12, width: 180, height: 130))
        ctx.restoreGState()

        // 1C. Left P1 Heroine Health / Shield Bar (Full 100% Vital + Brand Neon Pulse)
        let p1BarRect = CGRect(x: 186, y: 31, width: 628, height: 28)
        fill(ctx, p1BarRect, radius: 4, color: inkBlack)
        let p1VitalFrac: CGFloat = release ? 1.0 : CGFloat(0.88 + 0.12 * Double(state.energy) / 20.0)
        let p1FillW = p1BarRect.width * p1VitalFrac
        // In fighting games, P1 bar fills from right-to-left (anchored at center timer) or left-to-right;
        // anchoring at the left portrait and filling right toward the center timer looks super clean:
        let p1FillRect = CGRect(x: p1BarRect.minX, y: p1BarRect.minY + 2, width: p1FillW, height: p1BarRect.height - 4)
        horizGradient(ctx, p1FillRect, colors: [brandCol, popCyan, popGreen])
        // Top specular highlight strip
        fill(ctx, CGRect(x: p1FillRect.minX, y: p1FillRect.minY, width: p1FillRect.width, height: 5),
             radius: 0, color: comicWhite.copy(alpha: 0.42)!)
        // Segment tick dividers every 31.4px (20 segments)
        for seg in 1..<20 {
            let tx = p1BarRect.minX + CGFloat(seg) * (p1BarRect.width / 20.0)
            line(ctx, tx, p1BarRect.minY + 2, tx, p1BarRect.maxY - 2, inkBlack.copy(alpha: 0.45)!, 1.5)
        }

        // 1D. Right P2 Boss `GIGA-BUG.EXE` Health Bar (Depletes from 100% -> 0% with Red Delayed Damage Trail!)
        let p2BarRect = CGRect(x: 1102, y: 31, width: 624, height: 28)
        fill(ctx, p2BarRect, radius: 4, color: inkBlack)

        // Red delayed damage trail bar (anchored on the right portrait side so damage eats inward from the left!)
        let lagW = p2BarRect.width * CGFloat(bossLagHP)
        if lagW > 1 {
            let lagRect = CGRect(x: p2BarRect.maxX - lagW, y: p2BarRect.minY + 2, width: lagW, height: p2BarRect.height - 4)
            fill(ctx, lagRect, radius: 2, color: lagRed)
        }
        // Live Boss HP bar on top of the red lag bar
        let hpW = p2BarRect.width * CGFloat(bossHP)
        if hpW > 1 {
            let hpRect = CGRect(x: p2BarRect.maxX - hpW, y: p2BarRect.minY + 2, width: hpW, height: p2BarRect.height - 4)
            horizGradient(ctx, hpRect, colors: [popYellow, popOrange, popRed])
            fill(ctx, CGRect(x: hpRect.minX, y: hpRect.minY, width: hpRect.width, height: 5),
                 radius: 0, color: comicWhite.copy(alpha: 0.38)!)
        }
        for seg in 1..<20 {
            let tx = p2BarRect.minX + CGFloat(seg) * (p2BarRect.width / 20.0)
            line(ctx, tx, p2BarRect.minY + 2, tx, p2BarRect.maxY - 2, inkBlack.copy(alpha: 0.50)!, 1.5)
        }

        // 1E. Center Octagonal Timer Shield Backing
        let timerBackRect = CGRect(x: 880, y: 16, width: 160, height: 64)
        fill(ctx, timerBackRect, radius: 10, color: inkBlack)
        gradient(ctx, timerBackRect, colors: [gunmetalHi, inkBlack])

        // LAYER 2 (Sandwich Middle): Composite the Ornate Gold Brass & Neon `hudFrame` ON TOP!
        drawCGImage(ctx, FighterArenaAsset.hudFrame, in: CGRect(x: 0, y: 0, width: 1920, height: 110))

        // LAYER 3 (Top Overlays): Live Timer Digits, Chamfered Fighter Name Plaques & Round Win Gems!
        let timerVal: Int
        if release || cooling {
            timerVal = 99
        } else {
            timerVal = max(10, 99 - Int(time * 2.0) % 89)
        }
        let timerStr = String(format: "%02d", timerVal)
        let timerColor = release ? popYellow : (critical ? popPink : comicWhite)
        Draw.centeredText(ctx, timerStr, cx: 962, y: 24,
                          font: .monospacedSystemFont(ofSize: 38, weight: .black), color: inkBlack)
        Draw.centeredText(ctx, timerStr, cx: 960, y: 22,
                          font: .monospacedSystemFont(ofSize: 38, weight: .black), color: timerColor)

        // Top-Center "MAX OVERDRIVE" / Round Indicator Pill above the timer
        chamferPlaque(ctx, CGRect(x: 874, y: 2, width: 172, height: 19),
                      text: release ? "★ MAX OVERDRIVE ★" : "ROUND \(state.cycle + 1) · FIGHT!",
                      fillCol: inkBlack.copy(alpha: 0.94)!,
                      borderCol: release ? popYellow : popCyan,
                      textCol: release ? popYellow : popCyan, size: 9.5)

        // P1 Fighter Name & Active Agent Status Plaque (below left HP bar)
        let activeKind = agents.first(where: { $0.isWorking })?.kind ?? state.lastPulseKind
        let p1Title = "P1 · \(heroineIndex + 1)·\(heroineCard.code) \(heroineCard.name) [\(activeKind.rawValue.uppercased())]"
        chamferPlaque(ctx, CGRect(x: 192, y: 68, width: 356, height: 26),
                      text: p1Title,
                      fillCol: inkBlack.copy(alpha: 0.94)!,
                      borderCol: brandCol,
                      textCol: popYellow, size: 11.5)

        // P1 Round Win Gems (Lit according to `state.eruptions` K.O. victories!)
        for g in 0..<3 {
            let lit = g < (state.eruptions % 4) || release
            let gemCenter = CGPoint(x: 786 - CGFloat(g * 28), y: 80)
            circle(ctx, gemCenter, 9.5, inkBlack)
            circle(ctx, gemCenter, 7.0, lit ? popCyan : panelDark)
            ring(ctx, gemCenter, 7.0, brassGold, 1.8)
            if lit {
                circle(ctx, CGPoint(x: gemCenter.x - 2, y: gemCenter.y - 2), 2.2, comicWhite)
            }
        }

        // P2 Boss Name & HP Percentage Plaque (below right HP bar)
        let bossPct = Int(round(bossHP * 100.0))
        let p2Title = String(format: "GIGA-BUG.EXE · HP %03d%% · P2", bossPct)
        chamferPlaque(ctx, CGRect(x: 1372, y: 68, width: 350, height: 26),
                      text: p2Title,
                      fillCol: inkBlack.copy(alpha: 0.94)!,
                      borderCol: popRed,
                      textCol: bossPct == 0 ? popYellow : comicWhite, size: 11.5)

        // P2 Danger / Guard Gems
        for g in 0..<3 {
            let lit = bossHP > Double(g) * 0.33
            let gemCenter = CGPoint(x: 1134 + CGFloat(g * 28), y: 80)
            circle(ctx, gemCenter, 9.5, inkBlack)
            circle(ctx, gemCenter, 7.0, lit ? popRed : panelDark)
            ring(ctx, gemCenter, 7.0, brassGold, 1.8)
        }
    }

    // MARK: - 7. Bottom Left P1 TENSION / OVERDRIVE Meter & Bottom Right P2 Meter

    private func drawBottomTensionMeters(_ ctx: CGContext, heroineIndex: Int, heroineCard: CrewPassAsset.Card,
                                         brandCol: CGColor, state: AgentStageState, time: Double,
                                         critical: Bool, release: Bool) {
        let energyVal = (release || state.phase == .cooling) ? 20 : state.energy
        let tensionPct = energyVal * 5

        // Bottom-Left P1 TENSION / OVERDRIVE Gauge Plaque (x: 18..538, y: 432..472)
        let p1GaugeRect = CGRect(x: 18, y: 432, width: 520, height: 40)
        chamferPlaque(ctx, p1GaugeRect, text: "",
                      fillCol: inkBlack.copy(alpha: 0.94)!,
                      borderCol: release ? popYellow : popCyan,
                      textCol: comicWhite, size: 11)

        let p1Label = String(format: "⚡ TENSION %03d%% [%02d/20]", tensionPct, energyVal)
        Draw.text(ctx, p1Label, x: Int(p1GaugeRect.minX + 14), y: Int(p1GaugeRect.minY + 6),
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .bold),
                  color: release ? popYellow : popCyan)
        Draw.text(ctx, "K.O. WIN: \(state.eruptions)", x: Int(p1GaugeRect.maxX - 116), y: Int(p1GaugeRect.minY + 6),
                  font: .monospacedSystemFont(ofSize: 11.0, weight: .bold),
                  color: popYellow)

        // 20-Segment Neon Tension Bar inside P1 Gauge Plaque
        let segStartX = p1GaugeRect.minX + 14
        let segY = p1GaugeRect.minY + 22
        let segW: CGFloat = 22.8
        let segGap: CGFloat = 2.0
        let sources = state.energySources
        for k in 0..<20 {
            let lit = k < energyVal
            let segRect = CGRect(x: segStartX + CGFloat(k) * (segW + segGap), y: segY, width: segW, height: 11)
            let segCol: CGColor
            if !lit {
                segCol = panelDark
            } else if release {
                segCol = (k % 2 == 0) ? popYellow : popCyan
            } else if k < sources.count {
                switch sources[k] {
                case .gemini: segCol = popPink
                case .codex:  segCol = popCyan
                case .claude: segCol = popOrange
                }
            } else {
                segCol = brandCol
            }
            fill(ctx, segRect, radius: 2, color: segCol)
        }

        // Bottom-Right P2 Boss Overload / Queue Meter Plaque (x: 1382..1706, y: 432..472)
        let p2GaugeRect = CGRect(x: 1382, y: 432, width: 324, height: 40)
        chamferPlaque(ctx, p2GaugeRect, text: "",
                      fillCol: inkBlack.copy(alpha: 0.94)!,
                      borderCol: critical || release ? popYellow : popRed,
                      textCol: comicWhite, size: 11)

        let statusStr = release ? "STATUS: SYSTEM TERMINATED!" : "STATUS: \(state.phase.rawValue) · QUEUE: \(state.queued)"
        Draw.text(ctx, statusStr, x: Int(p2GaugeRect.minX + 14), y: Int(p2GaugeRect.minY + 6),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .bold),
                  color: release ? popYellow : popRed)

        let overBarBg = CGRect(x: p2GaugeRect.minX + 14, y: p2GaugeRect.minY + 22, width: p2GaugeRect.width - 28, height: 11)
        fill(ctx, overBarBg, radius: 2, color: panelDark)
        let overFillW = overBarBg.width * CGFloat(Double(energyVal) / 20.0)
        if overFillW > 1 {
            horizGradient(ctx, CGRect(x: overBarBg.minX, y: overBarBg.minY, width: overFillW, height: overBarBg.height),
                          colors: [popOrange, popRed, popPink])
        }
    }

    // MARK: - 8. Chamfered Action Callout Plaques & Full-Screen K.O. Combo Banner

    private func drawComboAndKOCallouts(_ ctx: CGContext, heroineCard: CrewPassAsset.Card,
                                        brandCol: CGColor, state: AgentStageState, time: Double,
                                        category: AgentToolCategory, attackAge: Double,
                                        critical: Bool, release: Bool, cooling: Bool) {
        let comboCount = max(1, (release || cooling) ? 20 : state.energy)

        // Left Arcade Action & Hit-Combo Callout Plaques (x: 18, y: 106..176)
        let moveName: String
        switch category {
        case .read:    moveName = "⚡ READ DASH · CYBER SCAN!"
        case .search:  moveName = "⚡ SEARCH LOCK · MATRIX PULSE!"
        case .edit:    moveName = "⚡ EDIT SLASH · \(comboCount) HIT COMBO!"
        case .run:     moveName = "⚡ RUN TEST WAVE · PLASMA CANNON!"
        case .unknown: moveName = "⚡ AI SKILL STRIKE · \(comboCount) HIT COMBO!"
        }

        chamferPlaque(ctx, CGRect(x: 18, y: 108, width: 326, height: 30),
                      text: release ? "🔥 MAX OVERDRIVE FINISHER!" : moveName,
                      fillCol: release ? popYellow : inkBlack.copy(alpha: 0.94)!,
                      borderCol: release ? inkBlack : popCyan,
                      textCol: release ? inkBlack : popYellow, size: 12.5)

        chamferPlaque(ctx, CGRect(x: 18, y: 144, width: 256, height: 28),
                      text: "💥 \(comboCount) HIT COMBO!  ·  \(heroineCard.name)",
                      fillCol: inkBlack.copy(alpha: 0.94)!,
                      borderCol: popPink,
                      textCol: comicWhite, size: 12.0)

        // Center-Screen Giant K.O. / Combo Finisher Banner when `state.phase == .erupting` or `.cooling`!
        if release || cooling {
            let combo = state.activeCombo
            let pulse = CGFloat(sin(time * 18.0) * 3.0)
            let koRect = CGRect(x: 590 - pulse, y: 124 - pulse * 0.5, width: 740 + pulse * 2, height: 54 + pulse)
            chamferPlaque(ctx, koRect,
                          text: "★ MAX OVERDRIVE · K.O.!! — \(combo.badge) [\(combo.multiplier)] ★",
                          fillCol: popYellow,
                          borderCol: inkBlack,
                          textCol: inkBlack, size: 18.5)

            let subRect = CGRect(x: 700, y: 184, width: 520, height: 30)
            chamferPlaque(ctx, subRect,
                          text: "GIGA-BUG.EXE DEFEATED BY \(heroineCard.name) · 20/20 FULL CHARGE!",
                          fillCol: inkBlack.copy(alpha: 0.95)!,
                          borderCol: popCyan,
                          textCol: popCyan, size: 12.5)
        } else if critical {
            chamferPlaque(ctx, CGRect(x: 720, y: 140, width: 480, height: 34),
                          text: "⚠ CRITICAL OVERDRIVE READY · \(state.energy)/20 HIT! ⚠",
                          fillCol: inkBlack.copy(alpha: 0.92)!,
                          borderCol: popPink,
                          textCol: popYellow, size: 13.5)
        }
    }

    // MARK: - Chamfered Brass/Gunmetal Riveted Plaque & Drawing Helpers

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

        let innerRect = rect.insetBy(dx: 3.2, dy: 3.2)
        let innerPath = chamferPath(innerRect, cut: max(2.5, cut - 1.8))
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

        ctx.setStrokeColor(borderCol.copy(alpha: 0.90)!)
        ctx.setLineWidth(1.6)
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

    private func horizGradient(_ ctx: CGContext, _ rect: CGRect, colors: [CGColor]) {
        guard rect.width > 0,
              let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil) else {
            return
        }
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.drawLinearGradient(g, start: CGPoint(x: rect.minX, y: rect.midY),
                               end: CGPoint(x: rect.maxX, y: rect.midY),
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
