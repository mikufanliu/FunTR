// GachaCapsuleRenderer.swift — Swiss Horology Brass Observatory Gacha Machine (精工黄铜扭蛋机)
//
// Minimalist 1920 × 480 60fps luxury horological gacha machine crafted with sandwich compositing:
//   1. Backdrop (`GachaCapsuleAsset.cabinetBackdrop`): Oiled walnut, satin brass, and macro clockwork
//      gears with soft edge vignette and warm tungsten / sapphire spotlight aura.
//   2. Sweeping S-Curve Crystal & Brass Twin-Rail Chute (`GachaCapsuleAsset.crystalBrassChuteRail`):
//      Connects the dispenser exit to the right-side presentation stage; every AI agent tool call
//      launches a glossy glass capsule smoothly rolling along the cubic Bezier centerline.
//   3. Full-Height Armillary Brass Gacha Dome (`GachaCapsuleAsset.armillaryDomeHousing`):
//      Transparent circular observatory dome housing 14 live 60fps swirling translucent heroine
//      capsules under a sapphire glass specular arc, with subtle warm escapement glow.
//   4. Right-Mid Astronomical Compass Reveal Stage & Clean Floating Editorial Readout:
//      Rotating brass degree ring, large crisp circular SSR heroine reveal portrait with golden
//      shimmer on arrival, 20-segment brass power-reserve pity meter, and minimalist 3-agent telemetry.
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation

/**
 * 60fps CoreGraphics renderer for the Swiss Horology Brass Observatory Gacha Machine.
 *
 * @author liuyuxiang
 */
final class GachaCapsuleRenderer {

    private enum OrbRarity: Int {
        case normalSapphire = 0
        case rareRuby = 1
        case ssrGold = 2
    }

    private struct SwirlingOrb {
        let id: Int
        var heroineIndex: Int
        var rarity: OrbRarity
        var baseRadius: CGFloat
        var angle: Double
        var angularSpeed: Double
        var radialPhase: Double
        var bobPhase: Double
        var orbRadius: CGFloat
    }

    private struct RollingCapsule {
        let id: Int
        let heroineIndex: Int
        let rarity: OrbRarity
        let triggerCategory: AgentToolCategory
        let agentKind: AgentKind
        let spawnTime: Double
        let rollDuration: Double
        let holdDuration: Double
    }

    // MARK: - Persistent Animation State

    private var swirlingOrbs: [SwirlingOrb] = []
    private var rollingCapsules: [RollingCapsule] = []
    private var nextEntityID: Int = 1

    private var lastAnimTime: Double?
    private var lastObservedCalls: Int = -1
    private var lastObservedEnergy: Int = 0
    private var lastAutoDispenseTime: Double = -10.0
    private var wasErupting: Bool = false

    private var revealedHeroineIdx: Int = 0
    private var revealedRarity: OrbRarity = .ssrGold
    private var revealedToolCategory: AgentToolCategory = .edit
    private var revealedAgentKind: AgentKind = .claude
    private var revealStartTime: Double = -2.0
    private var totalPullsCounter: Int = 1

    // MARK: - Luxury Horological Palette (Warm Gold / Satin Brass / Blued Steel / Sapphire)

    private let brassHi    = CGColor(red: 0.93, green: 0.79, blue: 0.53, alpha: 1.0)
    private let brassMid   = CGColor(red: 0.71, green: 0.55, blue: 0.29, alpha: 1.0)
    private let brassDark  = CGColor(red: 0.38, green: 0.27, blue: 0.13, alpha: 1.0)
    private let amberGlow  = CGColor(red: 0.97, green: 0.78, blue: 0.40, alpha: 1.0)
    private let sapphire   = CGColor(red: 0.48, green: 0.76, blue: 0.98, alpha: 1.0)
    private let rubyWarm   = CGColor(red: 0.92, green: 0.36, blue: 0.44, alpha: 1.0)
    private let emerald    = CGColor(red: 0.52, green: 0.86, blue: 0.68, alpha: 1.0)
    private let creamWhite = CGColor(red: 0.96, green: 0.94, blue: 0.89, alpha: 1.0)
    private let warmMuted  = CGColor(red: 0.84, green: 0.80, blue: 0.74, alpha: 0.86)
    private let deepNight  = CGColor(red: 0.035, green: 0.051, blue: 0.086, alpha: 1.0)
    private let espresso   = CGColor(red: 0.10, green: 0.078, blue: 0.055, alpha: 0.88)

    // Layout geometry matching the baked 468×468 armillary dome & 450×292 crystal brass rail
    private let domeOrigin = CGPoint(x: 356, y: 6)
    private let domeSize = CGSize(width: 468, height: 468)
    private let domeInnerOffset = CGPoint(x: 233.6, y: 174.4)
    private let domeInnerRadius: CGFloat = 120.0

    private let railRect = CGRect(x: 710, y: 218, width: 450, height: 292)
    private let revealCenter = CGPoint(x: 1255, y: 215)

    init() {
        setupInitialOrbs()
    }

    private func setupInitialOrbs() {
        swirlingOrbs.removeAll()
        let ringSpecs: [(count: Int, baseR: CGFloat, orbR: CGFloat, speed: Double)] = [
            (1, 0.0,  31.0,  0.45),
            (5, 52.0, 27.0, -0.82),
            (8, 86.0, 23.0,  0.62)
        ]
        var idx = 0
        for spec in ringSpecs {
            for i in 0..<spec.count {
                let angle = Double(i) * (.pi * 2.0 / Double(spec.count)) + Double(idx) * 0.37
                let rarity: OrbRarity = (idx % 3 == 0) ? .ssrGold : ((idx % 3 == 1) ? .rareRuby : .normalSapphire)
                swirlingOrbs.append(SwirlingOrb(
                    id: nextEntityID,
                    heroineIndex: idx % 9,
                    rarity: rarity,
                    baseRadius: spec.baseR,
                    angle: angle,
                    angularSpeed: spec.speed,
                    radialPhase: Double(idx) * 1.15,
                    bobPhase: Double(idx) * 0.85,
                    orbRadius: spec.orbR
                ))
                nextEntityID += 1
                idx += 1
            }
        }
    }

    // MARK: - Main 60fps Entry Point

    /**
     * Main 60fps entry point for rendering the 1920 × 480 Swiss Horology Gacha Machine.
     */
    func draw(_ ctx: CGContext, entries agents: [AgentEntry], scene: AgentStageScene,
              demo: Bool, reducedMotion: Bool) {
        let state = scene.state
        let t = state.animationTime
        let release = state.phase == .erupting
        let critical = state.phase == .critical
        let working = agents.contains { $0.isWorking }
        let energyVal = (release || state.phase == .cooling) ? AgentStageState.threshold : state.energy

        updateSimulation(state: state, agents: agents, time: t,
                         working: working, demo: demo, release: release,
                         critical: critical, reducedMotion: reducedMotion)

        // 1. Oiled Walnut & Horological Brass Backdrop + Edge Vignette + Soft Spotlight Aura
        drawBackdrop(ctx, time: t, release: release, reducedMotion: reducedMotion)

        // 2. Sweeping S-Curve Crystal & Brass Twin-Rail Chute + Live Rolling Capsules
        //    (Drawn before the armillary dome so the rail's left flange emerges naturally from the exit!)
        drawCrystalRailAndRollingCapsules(ctx, time: t, release: release, reducedMotion: reducedMotion)

        // 3. Full-Height Armillary Brass Gacha Dome (Sandwich: Night Sky -> Swirling Orbs -> Glass -> Brass Housing)
        drawArmillaryBrassDome(ctx, time: t, release: release, reducedMotion: reducedMotion)

        // 4. Right-Mid Astronomical Compass Reveal Stage + Clean Floating Editorial Readout
        drawRevealStageAndEditorial(ctx, state: state, agents: agents,
                                    energyVal: energyVal, time: t,
                                    release: release, demo: demo, reducedMotion: reducedMotion)

        // 5. Subtle Corner Horological Calibre Signature (left bottom)
        Draw.text(ctx, "CHRONO GACHA  ·  CALIBRE IX",
                  x: 54, y: 422,
                  font: .monospacedSystemFont(ofSize: 11.5, weight: .semibold),
                  color: brassMid.copy(alpha: 0.72)!)

        if demo {
            let demoRect = CGRect(x: 1738, y: 440, width: 146, height: 22)
            fillRounded(ctx, demoRect, radius: 5, color: espresso)
            strokeRounded(ctx, demoRect, radius: 5, color: brassMid.copy(alpha: 0.85)!, width: 1.0)
            Draw.centeredText(ctx, "DEMO · 精工扭蛋演出",
                              cx: Int(demoRect.midX), y: Int(demoRect.minY + 4),
                              font: .monospacedSystemFont(ofSize: 10.0, weight: .semibold),
                              color: amberGlow)
        }
    }

    // MARK: - Simulation & Capsule Physics

    private func updateSimulation(state: AgentStageState, agents: [AgentEntry], time: Double,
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
            revealStartTime = time - 0.5
            spawnCapsule(heroineIndex: 0, rarity: .ssrGold,
                         category: state.lastToolCategory, kind: state.lastPulseKind, at: time - 0.42)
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
                let rarity: OrbRarity = (release || cat == .run || seq % 2 == 0) ? .ssrGold : .rareRuby
                spawnCapsule(heroineIndex: hIdx, rarity: rarity, category: cat, kind: kind, at: time)
            }
            lastObservedCalls = state.totalObservedCalls
            lastObservedEnergy = state.energy
            lastAutoDispenseTime = time
        } else if !reducedMotion && (working || demo || critical || release) {
            let interval = release ? 0.68 : (critical ? 0.95 : 1.35)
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
                let rarity: OrbRarity = (release || nextIdx % 2 == 0) ? .ssrGold : .rareRuby
                spawnCapsule(heroineIndex: nextIdx, rarity: rarity, category: cat, kind: kind, at: time)
                lastAutoDispenseTime = time
            }
        }

        if release && !wasErupting {
            totalPullsCounter += 10
        }
        wasErupting = release

        if !reducedMotion {
            let speedMult: Double = release ? 3.2 : (critical ? 1.9 : (working || demo ? 1.25 : 0.42))
            for i in swirlingOrbs.indices {
                swirlingOrbs[i].angle += dt * swirlingOrbs[i].angularSpeed * speedMult
            }

            rollingCapsules.removeAll { time - $0.spawnTime > ($0.rollDuration + $0.holdDuration) }
            for cap in rollingCapsules {
                let age = time - cap.spawnTime
                if age >= cap.rollDuration && revealStartTime < cap.spawnTime + cap.rollDuration - 0.02 {
                    revealedHeroineIdx = cap.heroineIndex
                    revealedRarity = cap.rarity
                    revealedToolCategory = cap.triggerCategory
                    revealedAgentKind = cap.agentKind
                    revealStartTime = cap.spawnTime + cap.rollDuration
                    totalPullsCounter += 1
                }
            }
        }
    }

    private func spawnCapsule(heroineIndex: Int, rarity: OrbRarity,
                              category: AgentToolCategory, kind: AgentKind, at time: Double) {
        let safeIdx = ((heroineIndex % 9) + 9) % 9
        let cap = RollingCapsule(
            id: nextEntityID,
            heroineIndex: safeIdx,
            rarity: rarity,
            triggerCategory: category,
            agentKind: kind,
            spawnTime: time,
            rollDuration: 0.88,
            holdDuration: 1.8
        )
        nextEntityID += 1
        rollingCapsules.append(cap)
        if rollingCapsules.count > 4 {
            rollingCapsules.removeFirst(rollingCapsules.count - 4)
        }
    }

    // MARK: - 1. Backdrop, Vignette & Soft Horological Spotlight

    private func drawBackdrop(_ ctx: CGContext, time: Double, release: Bool, reducedMotion: Bool) {
        drawCGImage(ctx, GachaCapsuleAsset.cabinetBackdrop, in: CGRect(x: 0, y: 0, width: 1920, height: 480))

        // Subtle left & right dark walnut edge vignette to keep eyes focused on centerpiece
        let cs = CGColorSpaceCreateDeviceRGB()
        let edgeDark = CGColor(red: 0.02, green: 0.018, blue: 0.015, alpha: 0.62)
        let clearCol = CGColor(red: 0.02, green: 0.018, blue: 0.015, alpha: 0.0)
        if let leftGrad = CGGradient(colorsSpace: cs, colors: [edgeDark, clearCol] as CFArray, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(leftGrad, start: CGPoint(x: 0, y: 240), end: CGPoint(x: 310, y: 240), options: [])
        }
        if let rightGrad = CGGradient(colorsSpace: cs, colors: [clearCol, edgeDark] as CFArray, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(rightGrad, start: CGPoint(x: 1610, y: 240), end: CGPoint(x: 1920, y: 240), options: [])
        }

        // Warm tungsten aura behind the armillary dome & cool sapphire glow behind the reveal stage
        let pulse = reducedMotion ? 1.0 : (0.90 + 0.10 * sin(time * 2.2))
        let domeAuraCenter = CGPoint(x: domeOrigin.x + domeInnerOffset.x, y: 230)
        if let warmGrad = CGGradient(
            colorsSpace: cs,
            colors: [
                amberGlow.copy(alpha: CGFloat((release ? 0.24 : 0.14) * pulse))!,
                amberGlow.copy(alpha: 0.0)!
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawRadialGradient(warmGrad, startCenter: domeAuraCenter, startRadius: 20,
                                   endCenter: domeAuraCenter, endRadius: 290, options: [])
        }

        let revealAuraCol = release ? amberGlow : sapphire
        if let coolGrad = CGGradient(
            colorsSpace: cs,
            colors: [
                revealAuraCol.copy(alpha: CGFloat((release ? 0.24 : 0.13) * pulse))!,
                revealAuraCol.copy(alpha: 0.0)!
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawRadialGradient(coolGrad, startCenter: revealCenter, startRadius: 20,
                                   endCenter: revealCenter, endRadius: 280, options: [])
        }
    }

    // MARK: - 2. Sweeping S-Curve Crystal & Brass Twin-Rail Chute

    /// Cubic Bezier centerline following `GachaCapsuleAsset.crystalBrassChuteRail` from lower-left exit to upper-right cradle.
    private func railCenterPoint(at u: Double) -> CGPoint {
        let t = max(0.0, min(1.0, u))
        let mt = 1.0 - t
        let p0 = CGPoint(x: railRect.minX + railRect.width * 0.10, y: railRect.minY + railRect.height * 0.80)
        let p1 = CGPoint(x: railRect.minX + railRect.width * 0.42, y: railRect.minY + railRect.height * 0.72)
        let p2 = CGPoint(x: railRect.minX + railRect.width * 0.62, y: railRect.minY + railRect.height * 0.40)
        let p3 = CGPoint(x: railRect.minX + railRect.width * 0.94, y: railRect.minY + railRect.height * 0.22)

        let x = mt * mt * mt * p0.x
            + 3.0 * mt * mt * t * p1.x
            + 3.0 * mt * t * t * p2.x
            + t * t * t * p3.x
        let y = mt * mt * mt * p0.y
            + 3.0 * mt * mt * t * p1.y
            + 3.0 * mt * t * t * p2.y
            + t * t * t * p3.y
        return CGPoint(x: x, y: y)
    }

    private func drawCrystalRailAndRollingCapsules(_ ctx: CGContext, time: Double,
                                                   release: Bool, reducedMotion: Bool) {
        // Draw the photorealistic S-curve crystal & brass rail asset
        drawCGImage(ctx, GachaCapsuleAsset.crystalBrassChuteRail, in: railRect)

        // Draw active rolling capsules gliding smoothly along the twin-rail bed
        for cap in rollingCapsules {
            let age = time - cap.spawnTime
            guard age >= 0.0 && age < cap.rollDuration else {
                continue
            }
            let rawU = age / cap.rollDuration
            // Smooth ease-in-out glide along the S-curve
            let u = rawU * rawU * (3.0 - 2.0 * rawU)
            let pt = railCenterPoint(at: u)
            let spin = reducedMotion ? 0.0 : u * .pi * 3.5
            let radius: CGFloat = 23.0 + CGFloat(u) * 3.0
            drawHorologyCapsuleOrb(ctx, center: pt, radius: radius,
                                   heroineIndex: cap.heroineIndex, rarity: cap.rarity,
                                   spinAngle: spin, glowAlpha: release ? 0.95 : 0.72)
        }
    }

    // MARK: - 3. Full-Height Armillary Brass Gacha Dome (Sandwich Compositing)

    private func drawArmillaryBrassDome(_ ctx: CGContext, time: Double,
                                        release: Bool, reducedMotion: Bool) {
        let gCenter = CGPoint(x: domeOrigin.x + domeInnerOffset.x, y: domeOrigin.y + domeInnerOffset.y)
        let gR = domeInnerRadius

        // LAYER 1: Deep astronomical observatory interior + swirling heroine capsules
        ctx.saveGState()
        let innerRect = CGRect(x: gCenter.x - gR - 3, y: gCenter.y - gR - 3,
                               width: (gR + 3) * 2, height: (gR + 3) * 2)
        ctx.addPath(CGPath(ellipseIn: innerRect, transform: nil))
        ctx.clip()

        ctx.setFillColor(deepNight)
        ctx.fill(innerRect)

        // Subtle dark sapphire radial depth inside the glass sphere
        if let depthGrad = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                CGColor(red: 0.09, green: 0.14, blue: 0.24, alpha: 0.75),
                CGColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 0.95)
            ] as CFArray,
            locations: [0.0, 1.0]
        ) {
            ctx.drawRadialGradient(depthGrad,
                                   startCenter: CGPoint(x: gCenter.x - 28, y: gCenter.y - 34), startRadius: 8,
                                   endCenter: gCenter, endRadius: gR + 6, options: [])
        }

        // Swirling capsules inside the dome
        for orb in swirlingOrbs {
            let radBreath = reducedMotion ? 0.0 : CGFloat(sin(time * 1.6 + orb.radialPhase) * 4.5)
            let r = min(gR - orb.orbRadius - 4.0, max(0.0, orb.baseRadius + radBreath))
            let ox = gCenter.x + CGFloat(cos(orb.angle)) * r
            let oy = gCenter.y + CGFloat(sin(orb.angle)) * r + (reducedMotion ? 0.0 : CGFloat(sin(time * 2.1 + orb.bobPhase) * 2.5))
            drawHorologyCapsuleOrb(ctx, center: CGPoint(x: ox, y: oy), radius: orb.orbRadius,
                                   heroineIndex: orb.heroineIndex, rarity: orb.rarity,
                                   spinAngle: reducedMotion ? 0.0 : orb.angle * 0.35,
                                   glowAlpha: release ? 0.90 : 0.60)
        }

        // Subtle sapphire glass curved specular arc
        ctx.saveGState()
        ctx.setStrokeColor(CGColor(red: 0.88, green: 0.95, blue: 1.0, alpha: 0.36))
        ctx.setLineWidth(7.0)
        ctx.setLineCap(.round)
        ctx.addArc(center: gCenter, radius: gR - 11,
                   startAngle: -.pi * 0.84, endAngle: -.pi * 0.28, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()

        ctx.restoreGState()

        // LAYER 2: Photorealistic Hand-Crafted Armillary Brass Dome Housing ON TOP!
        drawCGImage(ctx, GachaCapsuleAsset.armillaryDomeHousing,
                    in: CGRect(origin: domeOrigin, size: domeSize))
    }

    private func drawHorologyCapsuleOrb(_ ctx: CGContext, center: CGPoint, radius: CGFloat,
                                        heroineIndex: Int, rarity: OrbRarity,
                                        spinAngle: Double, glowAlpha: CGFloat) {
        let card = CrewPassAsset.card(at: heroineIndex)
        let rimCol: CGColor
        switch rarity {
        case .ssrGold:
            rimCol = amberGlow
        case .rareRuby:
            rimCol = rubyWarm
        case .normalSapphire:
            rimCol = sapphire
        }

        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)

        ctx.saveGState()
        // Clip portrait circle
        ctx.addPath(CGPath(ellipseIn: rect, transform: nil))
        ctx.clip()
        drawCGImage(ctx, card.image, in: rect)

        // Subtle crystal glass top-left highlight reflection
        ctx.setStrokeColor(CGColor(red: 1.0, green: 0.98, blue: 0.93, alpha: 0.55))
        ctx.setLineWidth(max(1.8, radius * 0.08))
        ctx.setLineCap(.round)
        ctx.addArc(center: center, radius: radius - 3.5,
                   startAngle: -.pi * 0.82, endAngle: -.pi * 0.38, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()

        // Fine satin brass capsule rim + subtle rarity glint
        ctx.saveGState()
        ctx.setStrokeColor(brassHi.copy(alpha: 0.92)!)
        ctx.setLineWidth(2.0)
        ctx.strokeEllipse(in: rect)

        ctx.setStrokeColor(rimCol.copy(alpha: glowAlpha * 0.65)!)
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: rect.insetBy(dx: -1.8, dy: -1.8))

        // Tiny rotating glint dot on the brass collar
        let gx = center.x + CGFloat(cos(spinAngle - 0.8)) * radius
        let gy = center.y + CGFloat(sin(spinAngle - 0.8)) * radius
        ctx.setFillColor(creamWhite.copy(alpha: 0.78)!)
        ctx.fillEllipse(in: CGRect(x: gx - 2.0, y: gy - 2.0, width: 4.0, height: 4.0))
        ctx.restoreGState()
    }

    // MARK: - 4. Right-Mid Astronomical Compass Reveal Stage & Clean Floating Editorial Readout

    private func drawRevealStageAndEditorial(_ ctx: CGContext, state: AgentStageState,
                                             agents: [AgentEntry], energyVal: Int,
                                             time: Double, release: Bool, demo: Bool,
                                             reducedMotion: Bool) {
        let card = CrewPassAsset.card(at: revealedHeroineIdx)
        let revealAge = max(0.0, time - revealStartTime)
        let popScale: CGFloat = reducedMotion ? 1.0 : (revealAge < 0.28 ? CGFloat(0.84 + 0.16 * sin((revealAge / 0.28) * .pi * 0.5)) : 1.0)

        // A. Astronomical Compass Rings & Fine Brass Degree Ticks around Reveal Orb
        let compassAngle = reducedMotion ? 0.0 : time * (release ? 0.55 : 0.14)
        ctx.saveGState()
        ctx.translateBy(x: revealCenter.x, y: revealCenter.y)

        // Outer hairlines
        strokeCircle(ctx, radius: 178, color: brassMid.copy(alpha: 0.28)!, width: 1.0)
        strokeCircle(ctx, radius: 154, color: brassHi.copy(alpha: 0.45)!, width: 1.2)
        strokeCircle(ctx, radius: 134, color: (release ? amberGlow : sapphire).copy(alpha: 0.45)!, width: 1.6)

        // Rotating engraved degree ticks
        ctx.saveGState()
        ctx.rotate(by: CGFloat(compassAngle))
        for deg in stride(from: 0, to: 360, by: 10) {
            let a = Double(deg) * .pi / 180.0
            let isMajor = (deg % 30 == 0)
            let r0: CGFloat = 154.0
            let r1: CGFloat = isMajor ? 165.0 : 159.0
            ctx.setStrokeColor((isMajor ? brassHi : brassMid).copy(alpha: isMajor ? 0.88 : 0.52)!)
            ctx.setLineWidth(isMajor ? 1.8 : 1.0)
            ctx.move(to: CGPoint(x: CGFloat(cos(a)) * r0, y: CGFloat(sin(a)) * r0))
            ctx.addLine(to: CGPoint(x: CGFloat(cos(a)) * r1, y: CGFloat(sin(a)) * r1))
            ctx.strokePath()
        }
        ctx.restoreGState()

        // Large Crisp Circular SSR Heroine Portrait (`r = 118`)
        let orbR: CGFloat = 118.0 * popScale
        let orbRect = CGRect(x: -orbR, y: -orbR, width: orbR * 2, height: orbR * 2)
        ctx.saveGState()
        ctx.addPath(CGPath(ellipseIn: orbRect, transform: nil))
        ctx.clip()
        drawCGImage(ctx, card.image, in: orbRect)

        // Brief warm golden shimmer sweep when a new capsule arrives
        if !reducedMotion && revealAge < 0.75 {
            let frac = CGFloat(revealAge / 0.75)
            let sheenX = -orbR - 40 + frac * (orbR * 2 + 80)
            let sheen = CGMutablePath()
            sheen.move(to: CGPoint(x: sheenX - 24, y: -orbR))
            sheen.addLine(to: CGPoint(x: sheenX + 16, y: -orbR))
            sheen.addLine(to: CGPoint(x: sheenX - 18, y: orbR))
            sheen.addLine(to: CGPoint(x: sheenX - 58, y: orbR))
            sheen.closeSubpath()
            ctx.setFillColor(amberGlow.copy(alpha: CGFloat(0.45 * (1.0 - frac)))!)
            ctx.addPath(sheen)
            ctx.fillPath()
        }
        ctx.restoreGState()

        // Double satin brass & warm gold bezel ring
        strokeCircle(ctx, radius: orbR, color: brassHi, width: 3.6)
        strokeCircle(ctx, radius: orbR + 5.5, color: (release ? amberGlow : brassMid).copy(alpha: 0.65)!, width: 1.5)
        ctx.restoreGState()

        // B. Clean Floating Editorial Typography (`x: 1466 .. 1840`, zero bulky chrome!)
        let tx0: CGFloat = 1466.0

        // Rarity & Number Pill
        let rarityTag = release ? "★  UR  ·  10-PULL" : "★  SSR  ·  NO.\(String(format: "%02d", revealedHeroineIdx + 1))"
        let tagRect = CGRect(x: tx0, y: 98, width: 156, height: 28)
        fillRounded(ctx, tagRect, radius: 6, color: espresso)
        strokeRounded(ctx, tagRect, radius: 6, color: release ? amberGlow : brassMid, width: 1.2)
        Draw.centeredText(ctx, rarityTag, cx: Int(tagRect.midX), y: Int(tagRect.minY + 6),
                          font: .monospacedSystemFont(ofSize: 12.0, weight: .bold),
                          color: amberGlow)

        // Large Heroine Name
        Draw.text(ctx, card.name, x: Int(tx0), y: 142,
                  font: .systemFont(ofSize: 32.0, weight: .heavy),
                  color: creamWhite)

        // Code & Pull Counter Subtitle
        let subStr = "\(card.code) ARCHIVE  ·  ×\(String(format: "%04d", totalPullsCounter))"
        Draw.text(ctx, subStr, x: Int(tx0), y: 186,
                  font: .monospacedSystemFont(ofSize: 13.5, weight: .semibold),
                  color: brassHi)

        // Thin Brass Hairline Divider
        ctx.saveGState()
        ctx.setStrokeColor(brassMid.copy(alpha: 0.48)!)
        ctx.setLineWidth(1.0)
        ctx.move(to: CGPoint(x: tx0, y: 222))
        ctx.addLine(to: CGPoint(x: tx0 + 340, y: 222))
        ctx.strokePath()
        ctx.restoreGState()

        // 20-Segment Brass Power-Reserve Pity Meter
        let pityLabel = release ? "保底蓄能  20 / 20  ·  OVERDRIVE" : "保底蓄能  \(energyVal) / \(AgentStageState.threshold)"
        Draw.text(ctx, pityLabel, x: Int(tx0), y: 238,
                  font: .monospacedSystemFont(ofSize: 13.5, weight: .semibold),
                  color: release ? amberGlow : creamWhite)

        let segY: CGFloat = 268.0
        for s in 0..<20 {
            let sr = CGRect(x: tx0 + CGFloat(s) * 17.0, y: segY, width: 12.0, height: 22.0)
            if s < energyVal {
                let col: CGColor
                if release {
                    col = (s + Int(time * 10)) % 2 == 0 ? amberGlow : sapphire
                } else if s >= 16 {
                    col = sapphire
                } else {
                    col = amberGlow
                }
                fillRounded(ctx, sr, radius: 2.5, color: col)
                strokeRounded(ctx, sr, radius: 2.5, color: brassHi.copy(alpha: 0.65)!, width: 0.8)
            } else {
                fillRounded(ctx, sr, radius: 2.5, color: CGColor(red: 0.16, green: 0.14, blue: 0.12, alpha: 0.82))
                strokeRounded(ctx, sr, radius: 2.5, color: brassDark.copy(alpha: 0.85)!, width: 0.8)
            }
        }

        // Minimalist 3-Agent Live Indicator Line
        let statusKinds: [(AgentKind, String, CGColor)] = [
            (.claude, "CLAUDE", amberGlow),
            (.codex,  "CODEX",  sapphire),
            (.gemini, "GEMINI", emerald)
        ]
        var cursorX = tx0
        for (kind, name, dotCol) in statusKinds {
            let matching = agents.filter { $0.kind == kind }
            let isWork = matching.contains { $0.isWorking }
            let st = isWork ? "RUN" : (matching.isEmpty ? "IDLE" : "RDY")
            let dotRect = CGRect(x: cursorX, y: 316, width: 7, height: 7)
            ctx.setFillColor(isWork ? dotCol : dotCol.copy(alpha: matching.isEmpty ? 0.28 : 0.65)!)
            ctx.fillEllipse(in: dotRect)
            Draw.text(ctx, "\(name) \(st)", x: Int(cursorX + 11), y: 312,
                      font: .monospacedSystemFont(ofSize: 11.5, weight: .semibold),
                      color: isWork ? creamWhite : warmMuted)
            cursorX += 116.0
        }

        // Active Tool Trigger Line
        let fallbackCat: String
        switch revealedToolCategory {
        case .read:    fallbackCat = "read"
        case .edit:    fallbackCat = "edit"
        case .run:     fallbackCat = "run"
        case .search:  fallbackCat = "search"
        case .unknown: fallbackCat = "tool"
        }
        let toolStr = state.lastToolName.isEmpty ? fallbackCat : String(state.lastToolName.prefix(18))
        let trigLine = "触发源  ·  \(revealedAgentKind.rawValue.uppercased()) · \(toolStr)"
        Draw.text(ctx, trigLine, x: Int(tx0), y: 340,
                  font: .monospacedSystemFont(ofSize: 12.0, weight: .medium),
                  color: sapphire.copy(alpha: 0.92)!)
    }

    // MARK: - Drawing Primitives

    private func fillRounded(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, color: CGColor) {
        ctx.saveGState()
        ctx.setFillColor(color)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func strokeRounded(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, color: CGColor, width: CGFloat) {
        ctx.saveGState()
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func strokeCircle(_ ctx: CGContext, radius: CGFloat, color: CGColor, width: CGFloat) {
        ctx.saveGState()
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        ctx.strokeEllipse(in: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2))
        ctx.restoreGState()
    }

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }
}
