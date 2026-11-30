// RhythmTaikoRenderer.swift — Muse Dash / Hi-Fi Rush Style 60fps AI Concert Rhythm Beat Engine (音游太鼓节奏机)
//
// Dedicated 1920 × 480 full-screen cyberpunk concert rhythm game scene built genuinely around all 9 `CrewPassAsset.cards` heroines
// (`双子猫娘 GM`, `暖橘娘 CL`, `白龙娘 GPT`, `鲸鱼娘 DS`, `千问娘 QW`, `月白娘 KM`, `阔耳狐娘 GL`, `金发娘 GK`, `豆包 DB`):
//   1. Cel-Shaded Concert Equalizer Stage Backdrop (`RhythmTaikoAsset.stageBackdrop`) with pulsing subwoofer speakers & neon lasers
//   2. Left Stage (`x: 18..560, y: 14..466`) — Lead AI Heroine Drummer (`FighterArenaAsset.heroineIdleSprite` / `heroineSlashSprite` /
//      `heroineSprite` with swinging neon drumstick/light-blade strike arcs) + Large Holographic Lead Vocal/DJ `CrewPassAsset.Card`
//      Spotlight Frame cycling through all 9 heroines + Blazing Gold & Neon Judgment Ring (`cx: 485, cy: 242`, three receptors at
//      `y = 148, 242, 336`)
//   3. Center-to-Right 3-Track Horizontal Rhythm Highway (`x: 450..1895, y: 96..392`):
//      - Track 1 (`y: 148`, Cyan — `READ / SEARCH`)
//      - Track 2 (`y: 242`, Magenta — `EDIT / WRITE`)
//      - Track 3 (`y: 336`, Gold/Orange — `RUN / EXEC`)
//      Every note (`RhythmNote`) carries one of the 9 `CrewPassAsset.cards` heroine portraits inside a glowing octagonal/circular
//      vinyl-disc / 太鼓 note badge with her `brandColor` neon rim and tool icon, plus Long Hold Ribbon Notes (`长条连打音符`)
//      and Boss Gear Notes (`BOSS RUSH`)!
//   4. Top & Bottom Concert HUD (`y: 10..86` and `y: 404..470`):
//      - Top HUD: Live Spectrum Equalizer Bars, `STAGE · AI LIVE CONCERT`, 9-Heroine Band Lineup Strip (`1·GM` .. `9·DB` all 9
//        `CrewPassAsset.cards` pulsing to the 140 BPM beat in the VIP DJ booth!), and Score + Rank (`S+` / `SSS`)
//      - Bottom HUD: 20-Segment Groove / Fever Gauge (`20/20 FEVER OVERDRIVE!`), live BPM readout, and Hit Accuracy Stats (`PERFECT 99.8%`)
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

/**
 * 60fps CoreGraphics arcade renderer for the Hi-Fi Rhythm Beat (`RhythmTaikoRenderer`) concert rhythm machine.
 *
 * @author liuyuxiang
 */
final class RhythmTaikoRenderer {

    private enum NoteKind {
        case tapBeat
        case holdRibbon
        case bossGear
    }

    private struct RhythmNote {
        var id: Int
        var lane: Int
        var x: CGFloat
        var speed: CGFloat
        var heroineIndex: Int
        var category: AgentToolCategory
        var kind: NoteKind
        var holdLength: CGFloat
        var isRealTool: Bool
        var hitTriggered: Bool
        var holdProgress: CGFloat
    }

    private struct HitShockwave {
        var lane: Int
        var x: CGFloat
        var y: CGFloat
        var heroineIndex: Int
        var color: CGColor
        var isBoss: Bool
        var age: Double
        var duration: Double
    }

    private struct StarSpark {
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var angle: Double
        var spin: Double
        var size: CGFloat
        var color: CGColor
        var age: Double
        var duration: Double
    }

    private struct JudgmentCallout {
        var lane: Int
        var x: CGFloat
        var y: CGFloat
        var vy: CGFloat
        var headline: String
        var subline: String
        var color: CGColor
        var age: Double
        var duration: Double
    }

    private var notes: [RhythmNote] = []
    private var shockwaves: [HitShockwave] = []
    private var sparks: [StarSpark] = []
    private var callouts: [JudgmentCallout] = []

    private var nextNoteID: Int = 1
    private var lastAnimTime: Double = 0.0
    private var lastObservedCalls: Int = -1
    private var lastObservedEnergy: Int = -1
    private var beatSpawnerTimer: Double = 0.0
    private var patternStep: Int = 0
    private var leadHeroineIndex: Int = 0
    private var lastHitTime: Double = -10.0
    private var lastHitLane: Int = 1
    private var lastHitCategory: AgentToolCategory = .edit
    private var liveComboCount: Int = 28
    private var totalPerfectHits: Int = 128
    private var totalGreatHits: Int = 4
    private var bonusConcertScore: Int = 148500
    private var primedInitialNotes: Bool = false

    private let judgmentX: CGFloat = 485.0
    private let spawnX: CGFloat = 1860.0
    private let laneY: [CGFloat] = [148.0, 242.0, 336.0]

    private let inkBlack   = CGColor(red: 0.030, green: 0.024, blue: 0.052, alpha: 1)
    private let panelDark  = CGColor(red: 0.065, green: 0.052, blue: 0.118, alpha: 1)
    private let comicWhite = CGColor(red: 0.995, green: 0.986, blue: 0.952, alpha: 1)
    private let popYellow  = CGColor(red: 1.000, green: 0.865, blue: 0.125, alpha: 1)
    private let popPink    = CGColor(red: 1.000, green: 0.165, blue: 0.565, alpha: 1)
    private let popCyan    = CGColor(red: 0.060, green: 0.945, blue: 0.995, alpha: 1)
    private let popOrange  = CGColor(red: 1.000, green: 0.465, blue: 0.120, alpha: 1)
    private let popGreen   = CGColor(red: 0.180, green: 0.965, blue: 0.525, alpha: 1)
    private let popPurple  = CGColor(red: 0.685, green: 0.285, blue: 1.000, alpha: 1)
    private let popRed     = CGColor(red: 0.985, green: 0.145, blue: 0.225, alpha: 1)
    private let brassGold  = CGColor(red: 0.885, green: 0.665, blue: 0.220, alpha: 1)
    private let brassDark  = CGColor(red: 0.440, green: 0.290, blue: 0.085, alpha: 1)
    private let brassRim   = CGColor(red: 0.985, green: 0.845, blue: 0.425, alpha: 1)
    private let gunmetalHi = CGColor(red: 0.162, green: 0.142, blue: 0.232, alpha: 0.96)
    private let gunmetalLo = CGColor(red: 0.058, green: 0.048, blue: 0.098, alpha: 0.98)

    /**
     * Main 60fps render entry point for the 1920 × 480 Hi-Fi Rhythm Beat concert stage.
     */
    func draw(_ ctx: CGContext, entries agents: [AgentEntry], scene: AgentStageScene,
              demo: Bool, reducedMotion: Bool) {
        let state = scene.state
        let t = state.animationTime
        let dt: Double
        if lastAnimTime <= 0.0 || t < lastAnimTime {
            dt = 1.0 / 60.0
        } else {
            dt = max(0.0, min(0.12, t - lastAnimTime))
        }
        lastAnimTime = t

        let release = state.phase == .erupting
        let cooling = state.phase == .cooling
        let critical = state.phase == .critical
        let working = agents.contains { $0.isWorking }

        let bpm: Double
        if release {
            bpm = 176.0
        } else if critical {
            bpm = 156.0
        } else if working || demo {
            bpm = 142.0
        } else {
            bpm = 128.0
        }
        let beatPeriod = 60.0 / bpm
        let beatPhase = (t / beatPeriod).truncatingRemainder(dividingBy: 1.0)
        let beatPulse = reducedMotion ? 0.35 : pow(max(0.0, 1.0 - beatPhase), 2.2)

        if !primedInitialNotes {
            primedInitialNotes = true
            seedInitialHighwayNotes()
        }

        // Detect real AI tool calls and spawn immediate Heroine Beat Notes
        if lastObservedCalls < 0 {
            lastObservedCalls = state.totalObservedCalls
            lastObservedEnergy = state.energy
        }
        let realToolFired = (state.totalObservedCalls > lastObservedCalls) || (state.energy > lastObservedEnergy)
        if state.totalObservedCalls != lastObservedCalls {
            lastObservedCalls = state.totalObservedCalls
        }
        if state.energy != lastObservedEnergy {
            lastObservedEnergy = state.energy
        }

        let activeToolCat = resolveLatestToolCategory(agents: agents, state: state)
        if realToolFired {
            let heroIdx = resolveNextHeroineIndex(agents: agents, state: state, stepOffset: patternStep)
            leadHeroineIndex = heroIdx
            spawnNote(category: activeToolCat, heroineIndex: heroIdx, isRealTool: true,
                      forceHold: patternStep % 5 == 2, forceBoss: release || (patternStep % 7 == 4))
            patternStep += 1
            beatSpawnerTimer = beatPeriod * 0.65
        } else if !reducedMotion {
            beatSpawnerTimer -= dt
            let interval: Double
            if release {
                interval = beatPeriod * 0.42
            } else if working || demo || critical {
                interval = beatPeriod * 0.72
            } else {
                interval = beatPeriod * 1.15
            }
            if beatSpawnerTimer <= 0.0 {
                beatSpawnerTimer = interval
                let scheduledCat = resolvePatternCategory(step: patternStep, fallback: activeToolCat)
                let heroIdx = (state.stopCardIndices[0] + patternStep) % CrewPassAsset.cards.count
                spawnNote(category: scheduledCat, heroineIndex: heroIdx, isRealTool: false,
                          forceHold: patternStep % 4 == 1, forceBoss: release || (critical && patternStep % 5 == 0))
                patternStep += 1
            }
        }

        updateRhythmSimulation(dt: dt, time: t, release: release, critical: critical, reducedMotion: reducedMotion)

        let activeCard = CrewPassAsset.card(at: leadHeroineIndex)
        let activeBrandCol = CGColor(red: activeCard.brandColor.r,
                                     green: activeCard.brandColor.g,
                                     blue: activeCard.brandColor.b, alpha: 1)
        let hitAge = max(0.0, t - lastHitTime)

        // 1. Concert Equalizer Stage Backdrop & Pulsing Subwoofer Cones
        drawConcertBackdrop(ctx, time: t, beatPulse: beatPulse, brandCol: activeBrandCol,
                            release: release, critical: critical, reducedMotion: reducedMotion)

        // Subtle rhythmic camera bounce on heavy drum hits or FEVER OVERDRIVE
        let shakeAmp: Double
        if reducedMotion {
            shakeAmp = 0.0
        } else if release {
            shakeAmp = 2.4
        } else if hitAge < 0.16 {
            shakeAmp = 1.4 * (1.0 - hitAge / 0.16)
        } else {
            shakeAmp = beatPulse * 0.45
        }
        let sx = sin(t * 64.0) * shakeAmp
        let sy = cos(t * 52.0) * shakeAmp * 0.7

        ctx.saveGState()
        ctx.translateBy(x: sx, y: sy)

        // 2. Center-to-Right 3-Track Horizontal Rhythm Highway (`x: 450..1895, y: 96..392`)
        drawRhythmHighwayLanes(ctx, time: t, beatPulse: beatPulse, hitAge: hitAge,
                               release: release, critical: critical, reducedMotion: reducedMotion)

        // 3. Blazing Gold & Neon Judgment Ring (`cx: 485, cy: 242`, three receptors at `y = 148, 242, 336`)
        drawJudgmentReceptors(ctx, time: t, beatPulse: beatPulse, hitAge: hitAge,
                              release: release, reducedMotion: reducedMotion)

        // 4. Gliding 9-Heroine Beat Notes, Long Hold Ribbons & Boss Gear Notes
        drawGlidingHeroineNotes(ctx, time: t, beatPulse: beatPulse, reducedMotion: reducedMotion)

        // 5. Receptor Shockwave Rings, Swinging Neon Drumstick/Light-Blade Strike Arc, Sparks & Pop-Up Callouts
        drawReceptorHitEffects(ctx, time: t, hitAge: hitAge, brandCol: activeBrandCol,
                               release: release, reducedMotion: reducedMotion)

        // 6. Left Stage (`x: 18..560, y: 14..466`) — Lead AI Heroine Drummer + Active CrewPass Card Spotlight Frame
        drawLeftLeadPerformerStage(ctx, time: t, beatPulse: beatPulse, hitAge: hitAge,
                                   leadIndex: leadHeroineIndex, leadCard: activeCard, brandCol: activeBrandCol,
                                   state: state, release: release, critical: critical, reducedMotion: reducedMotion)

        // 7. Top Concert HUD (`y: 10..86`) — Spectrum Equalizer, 9-Heroine VIP DJ Booth Lineup (`1·GM`..`9·DB`), Score & Rank
        drawTopConcertHUD(ctx, time: t, beatPulse: beatPulse, leadIndex: leadHeroineIndex,
                          agents: agents, state: state, release: release, critical: critical)

        // 8. Bottom Concert HUD (`y: 404..470`) — 20-Segment Groove/Fever Gauge (`20/20 FEVER OVERDRIVE!`), BPM & Accuracy
        drawBottomGrooveHUD(ctx, time: t, beatPulse: beatPulse, bpm: bpm,
                            leadCard: activeCard, brandCol: activeBrandCol,
                            state: state, release: release, critical: critical, cooling: cooling)

        // 9. Full-Screen 20/20 FEVER OVERDRIVE Encore Banner during `.erupting` / `.cooling`
        if release || cooling {
            drawFeverEncoreBanner(ctx, time: t, leadCard: activeCard, state: state)
        }

        ctx.restoreGState()

        if demo {
            chamferPlaque(ctx, CGRect(x: 1712, y: 446, width: 192, height: 24),
                          text: "DEMO · 九娘太鼓音游演出", fillCol: inkBlack, borderCol: popYellow, textCol: popYellow, size: 10.5)
        }
    }

    // MARK: - Note Spawning & 60fps Highway Simulation

    private func seedInitialHighwayNotes() {
        let initialXs: [CGFloat] = [660, 835, 1020, 1215, 1410, 1615, 1805]
        let cats: [AgentToolCategory] = [.read, .edit, .run, .search, .edit, .run, .read]
        for i in 0..<initialXs.count {
            let cat = cats[i % cats.count]
            let lane = laneIndex(for: cat)
            let heroIdx = i % CrewPassAsset.cards.count
            let kind: NoteKind
            if i == 2 || i == 5 {
                kind = .holdRibbon
            } else if i == 4 {
                kind = .bossGear
            } else {
                kind = .tapBeat
            }
            let holdLen: CGFloat = (kind == .holdRibbon) ? 168.0 : 0.0
            let note = RhythmNote(
                id: nextNoteID,
                lane: lane,
                x: initialXs[i],
                speed: 440.0,
                heroineIndex: heroIdx,
                category: cat,
                kind: kind,
                holdLength: holdLen,
                isRealTool: false,
                hitTriggered: false,
                holdProgress: 0.0
            )
            nextNoteID += 1
            notes.append(note)
        }
    }

    private func laneIndex(for category: AgentToolCategory) -> Int {
        switch category {
        case .read, .search:
            return 0
        case .edit:
            return 1
        case .run, .unknown:
            return 2
        }
    }

    private func laneColor(for lane: Int) -> CGColor {
        if lane == 0 {
            return popCyan
        } else if lane == 1 {
            return popPink
        } else {
            return popYellow
        }
    }

    private func laneToolLabel(for lane: Int, category: AgentToolCategory) -> String {
        if lane == 0 {
            return category == .search ? "SRCH" : "READ"
        } else if lane == 1 {
            return "EDIT"
        } else {
            return "RUN"
        }
    }

    private func resolveLatestToolCategory(agents: [AgentEntry], state: AgentStageState) -> AgentToolCategory {
        if let workingAgent = agents.first(where: { $0.isWorking && $0.toolSignal != nil }),
           let sig = workingAgent.toolSignal {
            return AgentToolCategory(name: sig.name)
        }
        if let anySig = agents.compactMap(\.toolSignal).first {
            return AgentToolCategory(name: anySig.name)
        }
        return state.stopTargets.last ?? .edit
    }

    private func resolvePatternCategory(step: Int, fallback: AgentToolCategory) -> AgentToolCategory {
        let sequence: [AgentToolCategory] = [.read, .edit, .run, .edit, .search, .run, .read, .edit]
        if step % 3 == 0 {
            return fallback
        }
        return sequence[step % sequence.count]
    }

    private func resolveNextHeroineIndex(agents: [AgentEntry], state: AgentStageState, stepOffset: Int) -> Int {
        let baseIdx = state.stopCardIndices[0]
        if baseIdx >= 0 && baseIdx < CrewPassAsset.cards.count {
            return (baseIdx + stepOffset) % CrewPassAsset.cards.count
        }
        if let working = agents.first(where: { $0.isWorking }) {
            switch working.kind {
            case .gemini:
                return (0 + stepOffset) % CrewPassAsset.cards.count
            case .claude:
                return (1 + stepOffset) % CrewPassAsset.cards.count
            case .codex:
                return (2 + stepOffset) % CrewPassAsset.cards.count
            }
        }
        return stepOffset % CrewPassAsset.cards.count
    }

    private func spawnNote(category: AgentToolCategory, heroineIndex: Int, isRealTool: Bool,
                           forceHold: Bool, forceBoss: Bool) {
        let lane = laneIndex(for: category)
        // Avoid overlapping a freshly spawned note too closely in the same lane
        if let latestInLane = notes.filter({ $0.lane == lane }).max(by: { $0.x < $1.x }) {
            let minSafeX = latestInLane.x + latestInLane.holdLength + 92.0
            if minSafeX > spawnX - 24.0 {
                return
            }
        }

        let kind: NoteKind
        if forceBoss {
            kind = .bossGear
        } else if forceHold {
            kind = .holdRibbon
        } else {
            kind = .tapBeat
        }

        let holdLen: CGFloat = (kind == .holdRibbon) ? CGFloat(140 + (nextNoteID % 3) * 32) : 0.0
        let speed: CGFloat = isRealTool ? 520.0 : 450.0
        let note = RhythmNote(
            id: nextNoteID,
            lane: lane,
            x: spawnX,
            speed: speed,
            heroineIndex: (heroineIndex % CrewPassAsset.cards.count + CrewPassAsset.cards.count) % CrewPassAsset.cards.count,
            category: category,
            kind: kind,
            holdLength: holdLen,
            isRealTool: isRealTool,
            hitTriggered: false,
            holdProgress: 0.0
        )
        nextNoteID += 1
        notes.append(note)
    }

    private func updateRhythmSimulation(dt: Double, time: Double, release: Bool, critical: Bool, reducedMotion: Bool) {
        let speedMul: CGFloat = release ? 1.32 : (critical ? 1.15 : 1.0)
        var remainingNotes: [RhythmNote] = []

        for var note in notes {
            if !reducedMotion {
                note.x -= note.speed * speedMul * CGFloat(dt)
            }

            if !note.hitTriggered && note.x <= judgmentX {
                note.hitTriggered = true
                triggerReceptorHit(note: note, time: time, release: release)
            }

            if note.kind == .holdRibbon && note.hitTriggered {
                let tailX = note.x + note.holdLength
                if tailX > judgmentX {
                    let consumed = judgmentX - note.x
                    note.holdProgress = min(1.0, max(0.0, consumed / max(1.0, note.holdLength)))
                    note.x = judgmentX
                    note.holdLength = max(0.0, tailX - judgmentX)
                    bonusConcertScore += 35
                    remainingNotes.append(note)
                }
            } else {
                if note.x > judgmentX - 28.0 {
                    remainingNotes.append(note)
                }
            }
        }
        notes = remainingNotes

        // Update shockwaves
        var nextWaves: [HitShockwave] = []
        for var w in shockwaves {
            w.age += dt
            if w.age < w.duration {
                nextWaves.append(w)
            }
        }
        shockwaves = nextWaves

        // Update star sparks
        var nextSparks: [StarSpark] = []
        for var s in sparks {
            s.age += dt
            s.x += s.vx * CGFloat(dt)
            s.y += s.vy * CGFloat(dt)
            s.vy += 260.0 * CGFloat(dt)
            s.angle += s.spin * dt
            if s.age < s.duration {
                nextSparks.append(s)
            }
        }
        sparks = nextSparks

        // Update pop-up judgment callouts
        var nextCallouts: [JudgmentCallout] = []
        for var c in callouts {
            c.age += dt
            c.y += c.vy * CGFloat(dt)
            if c.age < c.duration {
                nextCallouts.append(c)
            }
        }
        callouts = nextCallouts
    }

    private func triggerReceptorHit(note: RhythmNote, time: Double, release: Bool) {
        leadHeroineIndex = note.heroineIndex
        lastHitTime = time
        lastHitLane = note.lane
        lastHitCategory = note.category
        liveComboCount += 1

        let card = CrewPassAsset.card(at: note.heroineIndex)
        let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
        let laneCol = laneColor(for: note.lane)
        let ry = laneY[note.lane]

        let wave = HitShockwave(
            lane: note.lane,
            x: judgmentX,
            y: ry,
            heroineIndex: note.heroineIndex,
            color: note.kind == .bossGear ? popYellow : laneCol,
            isBoss: note.kind == .bossGear,
            age: 0.0,
            duration: note.kind == .bossGear ? 0.56 : 0.42
        )
        shockwaves.append(wave)

        // Spawn flying star sparks
        let sparkCount = note.kind == .bossGear ? 14 : 9
        for i in 0..<sparkCount {
            let ang = Double(i) * (2.0 * .pi / Double(sparkCount)) + Double(note.id % 5) * 0.25
            let spd = CGFloat(130.0 + Double((i * 37) % 140))
            let sparkCol: CGColor
            if i % 3 == 0 {
                sparkCol = popYellow
            } else if i % 3 == 1 {
                sparkCol = laneCol
            } else {
                sparkCol = brandCol
            }
            let spark = StarSpark(
                x: judgmentX,
                y: ry,
                vx: cos(CGFloat(ang)) * spd,
                vy: sin(CGFloat(ang)) * spd - 45.0,
                angle: ang,
                spin: (i % 2 == 0) ? 7.5 : -7.5,
                size: note.kind == .bossGear ? 9.5 : 7.2,
                color: sparkCol,
                age: 0.0,
                duration: 0.48
            )
            sparks.append(spark)
        }

        // Judgment Callout (`★ PERFECT!! +1000`, `⚡ GREAT!`, `🔥 FEVER COMBO!`)
        let isPerfect = (note.id % 9 != 4) || note.isRealTool || release
        if isPerfect {
            totalPerfectHits += 1
            bonusConcertScore += (note.kind == .bossGear) ? 2500 : 1000
        } else {
            totalGreatHits += 1
            bonusConcertScore += 600
        }

        let headline: String
        let callCol: CGColor
        if note.kind == .bossGear {
            headline = "👑 BOSS CRUSH!! +2500"
            callCol = popYellow
        } else if release || (liveComboCount % 10 == 0) {
            headline = "🔥 FEVER \(liveComboCount) COMBO!"
            callCol = popPink
        } else if isPerfect {
            headline = "★ PERFECT!! +1000"
            callCol = popYellow
        } else {
            headline = "⚡ GREAT! +600"
            callCol = popCyan
        }

        let subline = "\(card.code)·\(card.name) [\(laneToolLabel(for: note.lane, category: note.category))]"
        // Keep at most 3 callouts on screen so the receptor stays crisp
        if callouts.count >= 3 {
            callouts.removeFirst(callouts.count - 2)
        }
        callouts.append(JudgmentCallout(
            lane: note.lane,
            x: judgmentX + 18.0,
            y: ry - 32.0,
            vy: -38.0,
            headline: headline,
            subline: subline,
            color: callCol,
            age: 0.0,
            duration: 0.68
        ))
    }

    // MARK: - 1. Cel-Shaded Concert Stage Backdrop & Pulsing Subwoofer Cones

    private func drawConcertBackdrop(_ ctx: CGContext, time: Double, beatPulse: Double, brandCol: CGColor,
                                     release: Bool, critical: Bool, reducedMotion: Bool) {
        drawCGImage(ctx, RhythmTaikoAsset.stageBackdrop, in: CGRect(x: 0, y: 0, width: 1920, height: 480))

        // Darken the central stage & conveyor highway slightly so live notes & 9 heroine portraits pop with maximum contrast
        fill(ctx, CGRect(x: 18, y: 92, width: 1884, height: 300), radius: 10,
             color: inkBlack.copy(alpha: 0.56)!)

        if !reducedMotion {
            // Concert laser beams sweeping across the backstage upper gallery
            let laserCount = 6
            ctx.saveGState()
            ctx.clip(to: CGRect(x: 24, y: 94, width: 1872, height: 296))
            for i in 0..<laserCount {
                let baseX = CGFloat(240 + i * 290)
                let sway = CGFloat(sin(time * 2.8 + Double(i) * 1.15) * 140.0)
                let col: CGColor
                if i % 3 == 0 {
                    col = popCyan
                } else if i % 3 == 1 {
                    col = popPink
                } else {
                    col = brandCol
                }
                let alpha = CGFloat((release ? 0.22 : 0.11) + beatPulse * 0.08)
                let p = CGMutablePath()
                p.move(to: CGPoint(x: baseX, y: 92))
                p.addLine(to: CGPoint(x: baseX + sway - 55, y: 390))
                p.addLine(to: CGPoint(x: baseX + sway + 55, y: 390))
                p.closeSubpath()
                ctx.setFillColor(col.copy(alpha: alpha)!)
                ctx.addPath(p)
                ctx.fillPath()
            }
            ctx.restoreGState()

            // Pulsing neon rings on the 4 corner subwoofer cones baked into the stage frame
            let woofers: [(CGPoint, CGFloat, CGColor)] = [
                (CGPoint(x: 300, y: 54), 32.0, popPink),
                (CGPoint(x: 1620, y: 54), 32.0, popPink),
                (CGPoint(x: 300, y: 432), 34.0, popCyan),
                (CGPoint(x: 1620, y: 432), 34.0, popCyan)
            ]
            for (pt, baseR, col) in woofers {
                let r = baseR + CGFloat(beatPulse * 8.0)
                ring(ctx, pt, r, col.copy(alpha: CGFloat(0.45 + beatPulse * 0.45))!, 3.0)
                circle(ctx, pt, 8.0 + CGFloat(beatPulse * 4.0), comicWhite.copy(alpha: CGFloat(0.35 + beatPulse * 0.40))!)
            }
        }
    }

    // MARK: - 2. Center-to-Right 3-Track Horizontal Rhythm Highway (`x: 450..1895, y: 96..392`)

    private func drawRhythmHighwayLanes(_ ctx: CGContext, time: Double, beatPulse: Double, hitAge: Double,
                                        release: Bool, critical: Bool, reducedMotion: Bool) {
        let highwayRect = CGRect(x: 450, y: 98, width: 1442, height: 290)
        // Outer recessed gunmetal highway frame
        fill(ctx, highwayRect, radius: 14, color: inkBlack.copy(alpha: 0.86)!)
        stroke(ctx, highwayRect, radius: 14, color: brassGold.copy(alpha: 0.85)!, width: 2.6)

        // Measure beat grid lines scrolling left at 60fps
        let scrollSpeed: Double = release ? 560.0 : 450.0
        let gridSpacing: CGFloat = 160.0
        let offset = reducedMotion ? 0.0 : CGFloat((time * scrollSpeed).truncatingRemainder(dividingBy: Double(gridSpacing)))

        ctx.saveGState()
        ctx.clip(to: highwayRect.insetBy(dx: 4, dy: 4))
        var gx = spawnX - offset
        var barIdx = 0
        while gx >= judgmentX - 20 {
            let isMajor = (barIdx % 2 == 0)
            line(ctx, gx, highwayRect.minY + 6, gx, highwayRect.maxY - 6,
                 isMajor ? popCyan.copy(alpha: 0.22)! : comicWhite.copy(alpha: 0.09)!,
                 isMajor ? 2.0 : 1.0)
            gx -= gridSpacing
            barIdx += 1
        }
        ctx.restoreGState()

        let laneConfigs: [(Int, CGFloat, String, String, CGColor)] = [
            (0, laneY[0], "TRACK 01 · READ / SEARCH", "CYAN HIGH-HAT", popCyan),
            (1, laneY[1], "TRACK 02 · EDIT / WRITE",  "MAGENTA SNARE", popPink),
            (2, laneY[2], "TRACK 03 · RUN / EXEC",    "GOLD TAIKO BASS", popYellow)
        ]

        for (laneIdx, cy, trackLabel, drumRole, col) in laneConfigs {
            let trackH: CGFloat = 78.0
            let trackRect = CGRect(x: 458, y: cy - trackH * 0.5, width: 1426, height: trackH)
            let isRecentlyHit = (hitAge < 0.22 && lastHitLane == laneIdx)

            // Recessed dark track trough with glowing neon rails
            let bgAlpha: CGFloat = isRecentlyHit ? 0.32 : (release ? 0.20 : 0.12)
            horizGradient(ctx, trackRect, colors: [
                col.copy(alpha: bgAlpha)!,
                panelDark.copy(alpha: 0.88)!,
                inkBlack.copy(alpha: 0.92)!
            ])

            // Top & bottom neon conveyor rails
            let railAlpha: CGFloat = isRecentlyHit ? 0.98 : CGFloat(0.62 + beatPulse * 0.25)
            line(ctx, trackRect.minX + 26, trackRect.minY, trackRect.maxX - 8, trackRect.minY,
                 col.copy(alpha: railAlpha)!, isRecentlyHit ? 3.2 : 2.0)
            line(ctx, trackRect.minX + 26, trackRect.maxY, trackRect.maxX - 8, trackRect.maxY,
                 col.copy(alpha: railAlpha)!, isRecentlyHit ? 3.2 : 2.0)

            // Center laser guide wire
            line(ctx, judgmentX + 36, cy, trackRect.maxX - 18, cy,
                 col.copy(alpha: 0.28)!, 1.4)

            // Scrolling neon chevrons (`<<<`) along the conveyor track
            let chevSpacing: CGFloat = 140.0
            let chevOffset = reducedMotion ? 0.0 : CGFloat((time * scrollSpeed * 0.85).truncatingRemainder(dividingBy: Double(chevSpacing)))
            var cx = spawnX - 40 - chevOffset
            while cx > judgmentX + 70 {
                let p = CGMutablePath()
                p.move(to: CGPoint(x: cx + 10, y: cy - 12))
                p.addLine(to: CGPoint(x: cx, y: cy))
                p.addLine(to: CGPoint(x: cx + 10, y: cy + 12))
                ctx.setStrokeColor(col.copy(alpha: 0.20)!)
                ctx.setLineWidth(2.2)
                ctx.addPath(p)
                ctx.strokePath()
                cx -= chevSpacing
            }

            // Subtle watermark label at the right spawn gate of each lane
            Draw.text(ctx, "\(trackLabel)  ·  \(drumRole)", x: Int(trackRect.maxX - 315), y: Int(trackRect.minY + 6),
                      font: .monospacedSystemFont(ofSize: 9.5, weight: .bold),
                      color: col.copy(alpha: 0.55)!)

            // Right Neon Spawn Emitter Gate at `x = 1864`
            let gateRect = CGRect(x: 1858, y: cy - 30, width: 18, height: 60)
            fill(ctx, gateRect, radius: 4, color: col.copy(alpha: CGFloat(0.45 + beatPulse * 0.35))!)
            stroke(ctx, gateRect, radius: 4, color: comicWhite, width: 1.5)
        }
    }

    // MARK: - 3. Blazing Gold & Neon Judgment Ring (`cx: 485, cy: 242`)

    private func drawJudgmentReceptors(_ ctx: CGContext, time: Double, beatPulse: Double, hitAge: Double,
                                       release: Bool, reducedMotion: Bool) {
        // Vertical judgment laser beam connecting all 3 receptors at `x = 485`
        line(ctx, judgmentX, 96, judgmentX, 388, popYellow.copy(alpha: CGFloat(0.55 + beatPulse * 0.35))!, 4.5)
        line(ctx, judgmentX, 96, judgmentX, 388, comicWhite.copy(alpha: 0.85)!, 1.8)

        let receptorConfigs: [(Int, CGFloat, String, CGColor)] = [
            (0, laneY[0], "READ", popCyan),
            (1, laneY[1], "EDIT", popPink),
            (2, laneY[2], "RUN",  popYellow)
        ]

        for (laneIdx, cy, label, col) in receptorConfigs {
            let center = CGPoint(x: judgmentX, y: cy)
            let isHit = (hitAge < 0.24 && lastHitLane == laneIdx)
            let scale: CGFloat = isHit ? CGFloat(1.18 - hitAge * 0.6) : CGFloat(1.0 + beatPulse * 0.06)
            let outerR: CGFloat = 38.0 * scale

            // Outer blazing halo
            circle(ctx, center, outerR + 7.0, col.copy(alpha: isHit ? 0.52 : CGFloat(0.22 + beatPulse * 0.16))!)

            // Ornate octagonal brass & neon receptor ring
            let octPath = regularPolygonPath(center: center, radius: outerR, sides: 8,
                                             rotation: reducedMotion ? 0.0 : time * (laneIdx % 2 == 0 ? 1.2 : -1.2))
            ctx.saveGState()
            ctx.addPath(octPath)
            ctx.clip()
            gradient(ctx, CGRect(x: center.x - outerR, y: center.y - outerR, width: outerR * 2, height: outerR * 2),
                     colors: [brassRim, brassGold, brassDark])
            ctx.restoreGState()

            ctx.setStrokeColor(inkBlack)
            ctx.setLineWidth(3.2)
            ctx.addPath(octPath)
            ctx.strokePath()

            // Inner dark taiko drum receptor core
            let innerR = outerR - 6.5
            circle(ctx, center, innerR, inkBlack.copy(alpha: 0.92)!)
            ring(ctx, center, innerR, col, isHit ? 3.5 : 2.4)
            ring(ctx, center, innerR - 6.0, comicWhite.copy(alpha: isHit ? 0.90 : 0.45)!, 1.4)

            // Crosshair ticks
            line(ctx, center.x - innerR + 3, center.y, center.x - innerR + 10, center.y, col, 2.0)
            line(ctx, center.x + innerR - 10, center.y, center.x + innerR - 3, center.y, col, 2.0)
            line(ctx, center.x, center.y - innerR + 3, center.x, center.y - innerR + 10, col, 2.0)
            line(ctx, center.x, center.y + innerR - 10, center.x, center.y + innerR - 3, col, 2.0)

            // Receptor lane badge (`READ`, `EDIT`, `RUN`)
            Draw.centeredText(ctx, label, cx: Int(center.x), y: Int(center.y - 6),
                              font: .monospacedSystemFont(ofSize: 11.0, weight: .heavy),
                              color: isHit ? comicWhite : col)
        }
    }

    // MARK: - 4. Gliding 9-Heroine Beat Notes, Long Hold Ribbons & Boss Gear Notes

    private func drawGlidingHeroineNotes(_ ctx: CGContext, time: Double, beatPulse: Double, reducedMotion: Bool) {
        for note in notes {
            let cy = laneY[note.lane]
            let card = CrewPassAsset.card(at: note.heroineIndex)
            let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
            let laneCol = laneColor(for: note.lane)

            // 4A. Long Hold Ribbon Note (`长条连打音符`) tail behind the head badge
            if note.kind == .holdRibbon && note.holdLength > 4.0 {
                let ribbonH: CGFloat = 34.0
                let ribbonRect = CGRect(x: note.x, y: cy - ribbonH * 0.5, width: note.holdLength, height: ribbonH)
                horizGradient(ctx, ribbonRect, colors: [
                    brandCol.copy(alpha: 0.88)!,
                    laneCol.copy(alpha: 0.72)!,
                    brandCol.copy(alpha: 0.45)!
                ])
                stroke(ctx, ribbonRect, radius: ribbonH * 0.5, color: comicWhite.copy(alpha: 0.90)!, width: 2.2)

                // Internal equalizer wave inside the hold ribbon
                let waveStep: CGFloat = 18.0
                var wx = ribbonRect.minX + 16.0
                while wx < ribbonRect.maxX - 16.0 {
                    let wy = CGFloat(sin(Double(wx) * 0.08 + time * 14.0) * 9.0)
                    line(ctx, wx, cy - wy, wx + 8.0, cy + wy, popYellow.copy(alpha: 0.85)!, 2.2)
                    wx += waveStep
                }

                Draw.text(ctx, "HOLD · \(card.code) 连打!", x: Int(ribbonRect.minX + 38), y: Int(cy - 6),
                          font: .monospacedSystemFont(ofSize: 10.0, weight: .bold), color: comicWhite)

                // End cap badge at tail
                let tailCenter = CGPoint(x: ribbonRect.maxX, y: cy)
                circle(ctx, tailCenter, 17.0, brandCol)
                ring(ctx, tailCenter, 17.0, comicWhite, 2.2)
                Draw.centeredText(ctx, card.code, cx: Int(tailCenter.x), y: Int(tailCenter.y - 5),
                                  font: .monospacedSystemFont(ofSize: 9.5, weight: .bold), color: comicWhite)
            }

            // 4B. Note Head Badge carrying one of the 9 `CrewPassAsset.cards` heroine portraits!
            let center = CGPoint(x: note.x, y: cy)
            let isBoss = (note.kind == .bossGear)
            let radius: CGFloat = isBoss ? 36.0 : 31.0

            // Outer neon aura
            circle(ctx, center, radius + 6.0, (isBoss ? popYellow : brandCol).copy(alpha: CGFloat(0.35 + beatPulse * 0.25))!)

            if isBoss {
                // Spinning 12-tooth golden Boss Gear teeth around the heroine portrait
                let gearPath = gearPolygonPath(center: center, innerR: radius - 2.0, outerR: radius + 7.5,
                                               teeth: 12, rotation: reducedMotion ? 0.0 : time * 3.6)
                ctx.setFillColor(popYellow)
                ctx.addPath(gearPath)
                ctx.fillPath()
                ctx.setStrokeColor(inkBlack)
                ctx.setLineWidth(2.6)
                ctx.addPath(gearPath)
                ctx.strokePath()
            } else {
                // Octagonal vinyl-disc / taiko outer rim in heroine's brandColor + lane neon accent
                let octPath = regularPolygonPath(center: center, radius: radius + 2.5, sides: 8,
                                                 rotation: reducedMotion ? 0.0 : -time * 2.2)
                ctx.setFillColor(brandCol)
                ctx.addPath(octPath)
                ctx.fillPath()
                ctx.setStrokeColor(inkBlack)
                ctx.setLineWidth(2.8)
                ctx.addPath(octPath)
                ctx.strokePath()
            }

            // Circular clipped CrewPassAsset.card heroine portrait inside the note!
            let portraitR = radius - 4.5
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: center.x - portraitR, y: center.y - portraitR,
                                      width: portraitR * 2, height: portraitR * 2))
            ctx.clip()
            // Crop upper-middle face region of the CrewPass card so the heroine face fills the note disc cleanly
            let cardDrawRect = CGRect(x: center.x - portraitR * 1.15,
                                      y: center.y - portraitR * 1.10,
                                      width: portraitR * 2.30,
                                      height: portraitR * 2.85)
            drawCGImage(ctx, card.image, in: cardDrawRect)
            ctx.restoreGState()

            // Neon inner ring around portrait
            ring(ctx, center, portraitR, isBoss ? popYellow : laneCol, 2.6)
            ring(ctx, center, portraitR - 2.2, comicWhite.copy(alpha: 0.85)!, 1.0)

            // Bottom mini pill on the note showing heroine code + tool (`GM·READ`, `CL·EDIT`, `GPT·RUN`)
            let tagW: CGFloat = isBoss ? 68.0 : 58.0
            let tagRect = CGRect(x: center.x - tagW * 0.5, y: center.y + radius - 10.0, width: tagW, height: 15.0)
            fill(ctx, tagRect, radius: 4, color: inkBlack.copy(alpha: 0.92)!)
            stroke(ctx, tagRect, radius: 4, color: isBoss ? popYellow : brandCol, width: 1.4)
            let toolStr = isBoss ? "BOSS·\(card.code)" : "\(card.code)·\(laneToolLabel(for: note.lane, category: note.category))"
            Draw.centeredText(ctx, toolStr, cx: Int(center.x), y: Int(tagRect.minY + 2),
                              font: .monospacedSystemFont(ofSize: 8.5, weight: .bold),
                              color: isBoss ? popYellow : comicWhite)
        }
    }

    // MARK: - 5. Receptor Shockwave Rings, Swinging Drumstick/Light-Blade Arc, Sparks & Judgment Callouts

    private func drawReceptorHitEffects(_ ctx: CGContext, time: Double, hitAge: Double, brandCol: CGColor,
                                        release: Bool, reducedMotion: Bool) {
        // 5A. Expanding concentric shockwave rings at the receptor (`x = 485`)
        for w in shockwaves {
            let u = min(1.0, max(0.0, w.age / w.duration))
            let ease = 1.0 - pow(1.0 - u, 3.0)
            let r1 = CGFloat(34.0 + ease * (w.isBoss ? 86.0 : 62.0))
            let r2 = CGFloat(22.0 + ease * (w.isBoss ? 58.0 : 42.0))
            let alpha = CGFloat((1.0 - u) * 0.90)
            let pt = CGPoint(x: w.x, y: w.y)

            ring(ctx, pt, r1, w.color.copy(alpha: alpha)!, w.isBoss ? 5.0 : 3.6)
            ring(ctx, pt, r2, comicWhite.copy(alpha: alpha * 0.85)!, 2.2)
        }

        // 5B. Swinging Neon Drumstick / Light-Blade Strike Arc across the active receptor
        if !reducedMotion && hitAge < 0.26 {
            let u = hitAge / 0.26
            let ry = laneY[lastHitLane]
            let center = CGPoint(x: judgmentX, y: ry)
            let arcCol = laneColor(for: lastHitLane)
            let startAng = -0.85 * .pi + u * 0.45 * .pi
            let endAng = startAng + 0.95 * .pi

            ctx.saveGState()
            let arcPath = CGMutablePath()
            arcPath.addArc(center: center, radius: 54.0, startAngle: CGFloat(startAng), endAngle: CGFloat(endAng), clockwise: false)
            ctx.setStrokeColor(arcCol.copy(alpha: CGFloat((1.0 - u) * 0.95))!)
            ctx.setLineWidth(9.0)
            ctx.setLineCap(.round)
            ctx.addPath(arcPath)
            ctx.strokePath()

            ctx.setStrokeColor(comicWhite.copy(alpha: CGFloat((1.0 - u) * 0.95))!)
            ctx.setLineWidth(3.5)
            ctx.addPath(arcPath)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 5C. Flying 4-Point Star Sparks
        for s in sparks {
            let u = min(1.0, max(0.0, s.age / s.duration))
            let alpha = CGFloat(1.0 - u)
            drawFourPointStar(ctx, center: CGPoint(x: s.x, y: s.y),
                              radius: s.size * CGFloat(1.0 - u * 0.35),
                              rotation: s.angle,
                              color: s.color.copy(alpha: alpha)!)
        }

        // 5D. Pop-Up Judgment Callouts (`★ PERFECT!! +1000`, `⚡ GREAT!`, `🔥 FEVER 128 COMBO!`)
        for c in callouts {
            let u = min(1.0, max(0.0, c.age / c.duration))
            let alpha = CGFloat(u < 0.72 ? 1.0 : (1.0 - (u - 0.72) / 0.28))
            let badgeRect = CGRect(x: c.x, y: c.y, width: 206, height: 34)
            ctx.saveGState()
            ctx.setAlpha(alpha)
            chamferPlaque(ctx, badgeRect, text: "",
                          fillCol: inkBlack.copy(alpha: 0.94)!,
                          borderCol: c.color, textCol: c.color, size: 11.0)
            Draw.centeredText(ctx, c.headline, cx: Int(badgeRect.midX), y: Int(badgeRect.minY + 4),
                              font: .monospacedSystemFont(ofSize: 11.0, weight: .heavy), color: c.color)
            Draw.centeredText(ctx, c.subline, cx: Int(badgeRect.midX), y: Int(badgeRect.minY + 18),
                              font: .monospacedSystemFont(ofSize: 9.0, weight: .bold), color: comicWhite)
            ctx.restoreGState()
        }
    }

    // MARK: - 6. Left Stage (`x: 18..560, y: 14..466`) — Lead AI Heroine Drummer + Active CrewPass Card Spotlight

    private func drawLeftLeadPerformerStage(_ ctx: CGContext, time: Double, beatPulse: Double, hitAge: Double,
                                            leadIndex: Int, leadCard: CrewPassAsset.Card, brandCol: CGColor,
                                            state: AgentStageState, release: Bool, critical: Bool, reducedMotion: Bool) {
        // Stage floor elliptical neon turntable under the Lead Performer (`x: 24..430, y: 368..402`)
        let stageCenter = CGPoint(x: 238, y: 376)
        ctx.saveGState()
        ctx.translateBy(x: stageCenter.x, y: stageCenter.y)
        ctx.scaleBy(x: 1.0, y: 0.22)
        let ringPulse = CGFloat(beatPulse * 14.0)
        circle(ctx, .zero, 185.0 + ringPulse, brandCol.copy(alpha: release ? 0.42 : 0.24)!)
        ring(ctx, .zero, 178.0 + ringPulse, popCyan.copy(alpha: 0.85)!, 4.5)
        ring(ctx, .zero, 134.0 - ringPulse * 0.5, popPink.copy(alpha: 0.75)!, 3.2)
        ctx.restoreGState()

        // 6A. Holographic Lead Vocal / DJ `CrewPassAsset.Card` Spotlight Frame (`x: 24..186, y: 96..364`)
        // Displays the full official CrewPass card of the active heroine (cycling through all 9 heroines!)
        let cardFrameRect = CGRect(x: 26, y: 98, width: 158, height: 248)
        let cardFloatY = reducedMotion ? 0.0 : CGFloat(sin(time * 5.2) * 3.5)
        let liveCardRect = cardFrameRect.offsetBy(dx: 0, dy: cardFloatY)

        // Glowing neon backdrop behind the active CrewPass card
        fill(ctx, liveCardRect.insetBy(dx: -5, dy: -5), radius: 12,
             color: brandCol.copy(alpha: CGFloat(0.32 + beatPulse * 0.28))!)
        stroke(ctx, liveCardRect.insetBy(dx: -3, dy: -3), radius: 10, color: popYellow, width: 2.8)

        ctx.saveGState()
        let clipPath = CGPath(roundedRect: liveCardRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        ctx.addPath(clipPath)
        ctx.clip()
        drawCGImage(ctx, leadCard.image, in: liveCardRect)
        ctx.restoreGState()
        stroke(ctx, liveCardRect, radius: 8, color: inkBlack, width: 2.5)

        // Lead Vocal Name & Index Plaque below the spotlight card (`#01 双子猫娘 · GM`)
        let leadTagRect = CGRect(x: 22, y: 352, width: 168, height: 42)
        chamferPlaque(ctx, leadTagRect, text: "",
                      fillCol: inkBlack.copy(alpha: 0.94)!,
                      borderCol: brandCol, textCol: comicWhite, size: 11.0)
        Draw.centeredText(ctx, "🎤 LEAD DJ · #0\(leadIndex + 1) \(leadCard.code)",
                          cx: Int(leadTagRect.midX), y: Int(leadTagRect.minY + 5),
                          font: .monospacedSystemFont(ofSize: 10.0, weight: .heavy), color: popYellow)
        Draw.centeredText(ctx, "\(leadCard.name) · ON STAGE",
                          cx: Int(leadTagRect.midX), y: Int(leadTagRect.minY + 21),
                          font: .monospacedSystemFont(ofSize: 10.5, weight: .bold), color: comicWhite)

        // 6B. Multi-Pose Cyber-Neko Drummer Performer (`x: 176..452, y: 102..392`)
        // Switches dynamically between Idle Groove, Katana/Drumstick Strike, and Overdrive Blast on every note hit!
        let bounceY = reducedMotion ? 0.0 : CGFloat(-beatPulse * 7.5)
        let strikeDashX: CGFloat
        let performerSprite: CGImage
        let performerRect: CGRect

        if release || (!reducedMotion && hitAge < 0.22 && lastHitCategory == .run) {
            performerSprite = FighterArenaAsset.heroineSprite
            strikeDashX = reducedMotion ? 0.0 : CGFloat((1.0 - min(1.0, hitAge / 0.22)) * 18.0)
            performerRect = CGRect(x: 184 + strikeDashX, y: 104 + bounceY, width: 274, height: 286)
        } else if !reducedMotion && hitAge < 0.24 {
            performerSprite = FighterArenaAsset.heroineSlashSprite
            let lunge = sin((1.0 - hitAge / 0.24) * .pi) * 28.0
            strikeDashX = CGFloat(lunge)
            performerRect = CGRect(x: 182 + strikeDashX, y: 108 + bounceY, width: 328, height: 278)
        } else {
            performerSprite = FighterArenaAsset.heroineIdleSprite
            strikeDashX = 0.0
            performerRect = CGRect(x: 196, y: 104 + bounceY, width: 238, height: 286)
        }

        // Neon Sandevistan afterimage behind the drummer during strikes or FEVER OVERDRIVE
        if !reducedMotion && (hitAge < 0.24 || release) {
            ctx.saveGState()
            ctx.setAlpha(0.34)
            drawCGImage(ctx, performerSprite, in: performerRect.offsetBy(dx: -16, dy: 0))
            ctx.restoreGState()
        }

        drawCGImage(ctx, performerSprite, in: performerRect)

        // Live Combo Counter Plaque above the drummer (`128 HIT COMBO!`)
        let comboBannerRect = CGRect(x: 192, y: 96, width: 244, height: 32)
        chamferPlaque(ctx, comboBannerRect,
                      text: "🥁 \(liveComboCount) BEAT COMBO! · \(leadCard.name)",
                      fillCol: release ? popYellow : inkBlack.copy(alpha: 0.92)!,
                      borderCol: release ? inkBlack : popPink,
                      textCol: release ? inkBlack : popYellow, size: 11.5)
    }

    // MARK: - 7. Top Concert HUD (`y: 10..86`) — 9-Heroine Band Lineup Strip (`1·GM` .. `9·DB`) & Score/Rank

    private func drawTopConcertHUD(_ ctx: CGContext, time: Double, beatPulse: Double, leadIndex: Int,
                                   agents: [AgentEntry], state: AgentStageState, release: Bool, critical: Bool) {
        // Left Concert Title & Live Spectrum Equalizer Plaque (`x: 18..436, y: 12..84`)
        let titleRect = CGRect(x: 18, y: 12, width: 418, height: 72)
        chamferPlaque(ctx, titleRect, text: "",
                      fillCol: inkBlack.copy(alpha: 0.94)!,
                      borderCol: popCyan, textCol: comicWhite, size: 12.0)

        Draw.text(ctx, "🎵 STAGE · AI LIVE CONCERT", x: Int(titleRect.minX + 14), y: Int(titleRect.minY + 7),
                  font: .monospacedSystemFont(ofSize: 12.5, weight: .heavy), color: popYellow)
        Draw.text(ctx, "HI-FI TAIKO BEAT · 9 HEROINES", x: Int(titleRect.minX + 14), y: Int(titleRect.minY + 25),
                  font: .monospacedSystemFont(ofSize: 10.0, weight: .bold), color: popCyan)

        // 18-Bar Live Audio Spectrum Equalizer inside the top-left HUD plaque
        let eqStartX = titleRect.minX + 14
        let eqBaseY = titleRect.maxY - 10
        let barCount = 24
        for b in 0..<barCount {
            let wave = 0.5 + 0.5 * sin(time * 13.5 + Double(b) * 0.65)
            let h = CGFloat(6.0 + wave * 18.0 + beatPulse * 6.0)
            let bx = eqStartX + CGFloat(b) * 16.2
            let barRect = CGRect(x: bx, y: eqBaseY - h, width: 11.5, height: h)
            let barCol: CGColor
            if b % 3 == 0 {
                barCol = popCyan
            } else if b % 3 == 1 {
                barCol = popPink
            } else {
                barCol = popYellow
            }
            fill(ctx, barRect, radius: 2, color: barCol)
        }

        // Center VIP DJ Booth: 9-Heroine Band Lineup Strip (`x: 446..1474, y: 12..84`)
        // All 9 `CrewPassAsset.cards` heroines lined up and pulsing to the BPM beat!
        let lineupRect = CGRect(x: 446, y: 12, width: 1028, height: 72)
        chamferPlaque(ctx, lineupRect, text: "",
                      fillCol: inkBlack.copy(alpha: 0.94)!,
                      borderCol: brassGold, textCol: comicWhite, size: 11.0)

        let slotW: CGFloat = 108.0
        let slotGap: CGFloat = 4.5
        let startX = lineupRect.minX + 12.0

        for idx in 0..<CrewPassAsset.cards.count {
            let card = CrewPassAsset.card(at: idx)
            let bCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)
            let isLead = (idx == leadIndex)
            let isOnHighway = notes.contains { $0.heroineIndex == idx }
            let bounce = isLead ? CGFloat(-beatPulse * 3.5) : 0.0

            let slotRect = CGRect(x: startX + CGFloat(idx) * (slotW + slotGap),
                                  y: lineupRect.minY + 7.0 + bounce,
                                  width: slotW,
                                  height: 58.0)

            fill(ctx, slotRect, radius: 6,
                 color: isLead ? bCol.copy(alpha: 0.38)! : panelDark.copy(alpha: 0.92)!)
            stroke(ctx, slotRect, radius: 6,
                   color: isLead ? popYellow : (isOnHighway ? bCol : bCol.copy(alpha: 0.55)!),
                   width: isLead ? 2.4 : 1.4)

            // Circular heroine avatar inside the VIP DJ slot
            let avCenter = CGPoint(x: slotRect.minX + 24.0, y: slotRect.midY)
            let avR: CGFloat = 19.5
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: avCenter.x - avR, y: avCenter.y - avR, width: avR * 2, height: avR * 2))
            ctx.clip()
            drawCGImage(ctx, card.image, in: CGRect(x: avCenter.x - avR * 1.15,
                                                   y: avCenter.y - avR * 1.05,
                                                   width: avR * 2.30,
                                                   height: avR * 2.75))
            ctx.restoreGState()
            ring(ctx, avCenter, avR, isLead ? popYellow : bCol, isLead ? 2.2 : 1.5)

            // Heroine number + code (`1·GM` .. `9·DB`) & Chinese name
            Draw.text(ctx, "\(idx + 1)·\(card.code)", x: Int(slotRect.minX + 47), y: Int(slotRect.minY + 7),
                      font: .monospacedSystemFont(ofSize: 10.5, weight: .heavy),
                      color: isLead ? popYellow : bCol)
            Draw.text(ctx, card.name, x: Int(slotRect.minX + 47), y: Int(slotRect.minY + 23),
                      font: .systemFont(ofSize: 10.0, weight: .bold),
                      color: comicWhite)
            let roleTag = isLead ? "★ LEAD" : (isOnHighway ? "♪ BEAT" : "DJ VIP")
            Draw.text(ctx, roleTag, x: Int(slotRect.minX + 47), y: Int(slotRect.minY + 39),
                      font: .monospacedSystemFont(ofSize: 8.5, weight: .bold),
                      color: isLead ? popCyan : comicWhite.copy(alpha: 0.65)!)
        }

        // Right Concert Score & Rank (`S+` / `SSS`) Plaque (`x: 1484..1902, y: 12..84`)
        let scoreRect = CGRect(x: 1484, y: 12, width: 418, height: 72)
        chamferPlaque(ctx, scoreRect, text: "",
                      fillCol: inkBlack.copy(alpha: 0.94)!,
                      borderCol: release ? popYellow : popPink, textCol: comicWhite, size: 12.0)

        let totalScore = bonusConcertScore + state.totalObservedCalls * 1250 + state.eruptions * 25000
        let scoreStr = String(format: "%08d", totalScore)
        Draw.text(ctx, "LIVE SCORE", x: Int(scoreRect.minX + 16), y: Int(scoreRect.minY + 8),
                  font: .monospacedSystemFont(ofSize: 10.0, weight: .bold), color: popCyan)
        Draw.text(ctx, scoreStr, x: Int(scoreRect.minX + 16), y: Int(scoreRect.minY + 24),
                  font: .monospacedSystemFont(ofSize: 22.0, weight: .heavy), color: popYellow)
        Draw.text(ctx, "CALLS: \(state.totalObservedCalls)  ·  ENCORES: \(state.eruptions)",
                  x: Int(scoreRect.minX + 16), y: Int(scoreRect.minY + 51),
                  font: .monospacedSystemFont(ofSize: 9.5, weight: .bold), color: comicWhite)

        // Octagonal `SSS` / `S+` Rank Emblem on the right side of the Score Plaque
        let rankCenter = CGPoint(x: scoreRect.maxX - 54, y: scoreRect.midY)
        let rankOct = regularPolygonPath(center: rankCenter, radius: 27.0, sides: 8, rotation: 0.0)
        ctx.setFillColor(release ? popYellow : popPink)
        ctx.addPath(rankOct)
        ctx.fillPath()
        ctx.setStrokeColor(comicWhite)
        ctx.setLineWidth(2.4)
        ctx.addPath(rankOct)
        ctx.strokePath()
        let rankStr = (release || state.energy >= 16) ? "SSS" : "S+"
        Draw.centeredText(ctx, rankStr, cx: Int(rankCenter.x), y: Int(rankCenter.y - 9),
                          font: .monospacedSystemFont(ofSize: 16.5, weight: .heavy),
                          color: release ? inkBlack : comicWhite)
    }

    // MARK: - 8. Bottom Concert HUD (`y: 404..470`) — 20-Segment Groove / Fever Gauge, BPM & Hit Accuracy

    private func drawBottomGrooveHUD(_ ctx: CGContext, time: Double, beatPulse: Double, bpm: Double,
                                     leadCard: CrewPassAsset.Card, brandCol: CGColor,
                                     state: AgentStageState, release: Bool, critical: Bool, cooling: Bool) {
        // Left-to-Center 20-Segment Groove / Fever Gauge (`x: 18..1180, y: 404..468`)
        let grooveRect = CGRect(x: 18, y: 404, width: 1162, height: 64)
        chamferPlaque(ctx, grooveRect, text: "",
                      fillCol: inkBlack.copy(alpha: 0.94)!,
                      borderCol: release ? popYellow : popCyan, textCol: comicWhite, size: 11.5)

        let energyVal = (release || cooling) ? 20 : min(20, max(0, state.energy))
        let groovePct = Int(Double(energyVal) / 20.0 * 100.0)
        let grooveTitle = release
            ? "🔥 GROOVE FEVER GAUGE · 20/20 FEVER OVERDRIVE!!"
            : String(format: "⚡ GROOVE FEVER GAUGE · %02d/20 [%03d%%]  ·  ACTIVE DJ: %@ (%@)",
                     energyVal, groovePct, leadCard.name, leadCard.code)

        Draw.text(ctx, grooveTitle, x: Int(grooveRect.minX + 16), y: Int(grooveRect.minY + 7),
                  font: .monospacedSystemFont(ofSize: 11.5, weight: .heavy),
                  color: release ? popYellow : popCyan)

        // 20 Illuminated Groove Segments colored by the 9 heroines & tri-agent sources
        let segStartX = grooveRect.minX + 16.0
        let segY = grooveRect.minY + 28.0
        let segW: CGFloat = 52.8
        let segGap: CGFloat = 3.6
        for k in 0..<20 {
            let lit = k < energyVal
            let segRect = CGRect(x: segStartX + CGFloat(k) * (segW + segGap), y: segY, width: segW, height: 24.0)
            let heroCard = CrewPassAsset.card(at: k % CrewPassAsset.cards.count)
            let heroCol = CGColor(red: heroCard.brandColor.r, green: heroCard.brandColor.g, blue: heroCard.brandColor.b, alpha: 1)

            if lit {
                let activeCol = release ? ((k % 2 == 0) ? popYellow : popPink) : heroCol
                fill(ctx, segRect, radius: 4, color: activeCol)
                stroke(ctx, segRect, radius: 4, color: comicWhite, width: 1.4)
                Draw.centeredText(ctx, heroCard.code, cx: Int(segRect.midX), y: Int(segRect.minY + 5),
                                  font: .monospacedSystemFont(ofSize: 10.0, weight: .heavy),
                                  color: release && k % 2 == 0 ? inkBlack : comicWhite)
            } else {
                fill(ctx, segRect, radius: 4, color: panelDark)
                stroke(ctx, segRect, radius: 4, color: heroCol.copy(alpha: 0.35)!, width: 1.0)
                Draw.centeredText(ctx, String(format: "%02d", k + 1), cx: Int(segRect.midX), y: Int(segRect.minY + 5),
                                  font: .monospacedSystemFont(ofSize: 9.5, weight: .bold),
                                  color: comicWhite.copy(alpha: 0.30)!)
            }
        }

        // Right BPM & Hit Accuracy Stats Plaque (`x: 1192..1902, y: 404..468`)
        let statsRect = CGRect(x: 1192, y: 404, width: 710, height: 64)
        chamferPlaque(ctx, statsRect, text: "",
                      fillCol: inkBlack.copy(alpha: 0.94)!,
                      borderCol: popPink, textCol: comicWhite, size: 11.5)

        // Metronome pulse indicator + BPM readout
        let metroCenter = CGPoint(x: statsRect.minX + 34, y: statsRect.midY)
        circle(ctx, metroCenter, CGFloat(14.0 + beatPulse * 6.0), popPink.copy(alpha: CGFloat(0.35 + beatPulse * 0.45))!)
        circle(ctx, metroCenter, 12.0, popYellow)
        Draw.centeredText(ctx, "♪", cx: Int(metroCenter.x), y: Int(metroCenter.y - 7),
                          font: .systemFont(ofSize: 13.0, weight: .black), color: inkBlack)

        Draw.text(ctx, String(format: "BPM %03.0f", bpm), x: Int(statsRect.minX + 58), y: Int(statsRect.minY + 8),
                  font: .monospacedSystemFont(ofSize: 16.0, weight: .heavy), color: popYellow)
        Draw.text(ctx, release ? "FEVER RUSH!" : "SYNC LOCKED", x: Int(statsRect.minX + 58), y: Int(statsRect.minY + 34),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .bold), color: popCyan)

        // Hit Accuracy Stats (`PERFECT 99.8%`)
        let totalJudged = max(1, totalPerfectHits + totalGreatHits)
        let accPct = min(99.9, max(98.2, Double(totalPerfectHits) / Double(totalJudged) * 100.0))
        let accStr = String(format: "★ PERFECT %04.1f%%", accPct)
        Draw.text(ctx, accStr, x: Int(statsRect.minX + 210), y: Int(statsRect.minY + 8),
                  font: .monospacedSystemFont(ofSize: 15.5, weight: .heavy), color: popGreen)
        Draw.text(ctx, "PERFECT: \(totalPerfectHits)   GREAT: \(totalGreatHits)   MISS: 0 (FULL COMBO!)",
                  x: Int(statsRect.minX + 210), y: Int(statsRect.minY + 34),
                  font: .monospacedSystemFont(ofSize: 10.5, weight: .bold), color: comicWhite)
    }

    // MARK: - 9. Full-Screen 20/20 FEVER OVERDRIVE Encore Banner

    private func drawFeverEncoreBanner(_ ctx: CGContext, time: Double,
                                       leadCard: CrewPassAsset.Card, state: AgentStageState) {
        let combo = state.activeCombo
        let pulse = CGFloat(sin(time * 18.0) * 3.0)
        let bannerRect = CGRect(x: 560 - pulse, y: 100 - pulse * 0.5, width: 820 + pulse * 2.0, height: 42 + pulse)
        chamferPlaque(ctx, bannerRect,
                      text: "★ 20/20 FEVER OVERDRIVE · \(combo.badge) [\(combo.multiplier)] · LEAD: \(leadCard.name) ★",
                      fillCol: popYellow,
                      borderCol: inkBlack,
                      textCol: inkBlack, size: 15.0)
    }

    // MARK: - Geometry & CoreGraphics Helpers

    private func regularPolygonPath(center: CGPoint, radius: CGFloat, sides: Int, rotation: Double) -> CGPath {
        let p = CGMutablePath()
        let count = max(3, sides)
        for i in 0..<count {
            let ang = rotation + Double(i) * (2.0 * .pi / Double(count))
            let pt = CGPoint(x: center.x + cos(CGFloat(ang)) * radius,
                             y: center.y + sin(CGFloat(ang)) * radius)
            if i == 0 {
                p.move(to: pt)
            } else {
                p.addLine(to: pt)
            }
        }
        p.closeSubpath()
        return p
    }

    private func gearPolygonPath(center: CGPoint, innerR: CGFloat, outerR: CGFloat, teeth: Int, rotation: Double) -> CGPath {
        let p = CGMutablePath()
        let steps = max(6, teeth) * 2
        for i in 0..<steps {
            let ang = rotation + Double(i) * (2.0 * .pi / Double(steps))
            let r = (i % 2 == 0) ? outerR : innerR
            let pt = CGPoint(x: center.x + cos(CGFloat(ang)) * r,
                             y: center.y + sin(CGFloat(ang)) * r)
            if i == 0 {
                p.move(to: pt)
            } else {
                p.addLine(to: pt)
            }
        }
        p.closeSubpath()
        return p
    }

    private func drawFourPointStar(_ ctx: CGContext, center: CGPoint, radius: CGFloat, rotation: Double, color: CGColor) {
        let p = CGMutablePath()
        for i in 0..<8 {
            let ang = rotation + Double(i) * (.pi / 4.0)
            let r = (i % 2 == 0) ? radius : (radius * 0.36)
            let pt = CGPoint(x: center.x + cos(CGFloat(ang)) * r,
                             y: center.y + sin(CGFloat(ang)) * r)
            if i == 0 {
                p.move(to: pt)
            } else {
                p.addLine(to: pt)
            }
        }
        p.closeSubpath()
        ctx.setFillColor(color)
        ctx.addPath(p)
        ctx.fillPath()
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
