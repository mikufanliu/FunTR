import AppKit
import CoreGraphics

/// Original precision wheel and pressure-release assembly in the LCD's 1920 × 480 space.
final class AgentStageRenderer {
    private var state = AgentStageState()
    private var backdrop: CGImage?
    private var rotor = 0.0
    // Cyberpunk heavy-machinery palette: obsidian recess, titanium gunmetal, neon cyan, magenta & plasma gold
    private let copper = CGColor(red: 0.68,green: 0.38,blue: 0.18,alpha: 1)
    private let paint = CGColor(red: 0.14,green: 0.21,blue: 0.30,alpha: 1)
    private let rust = CGColor(red: 0.26,green: 0.14,blue: 0.22,alpha: 1)
    private let paper = CGColor(red: 0.11, green: 0.135, blue: 0.185, alpha: 1)
    private let ink = CGColor(red: 0.88, green: 0.94, blue: 0.99, alpha: 1)
    private let muted = CGColor(red: 0.48, green: 0.56, blue: 0.68, alpha: 1)
    private let edge = CGColor(red: 0.28, green: 0.35, blue: 0.46, alpha: 1)
    private let amber = CGColor(red: 1.00, green: 0.72, blue: 0.16, alpha: 1)
    private let blue = CGColor(red: 0.08, green: 0.92, blue: 0.98, alpha: 1)
    private let coral = CGColor(red: 0.98, green: 0.18, blue: 0.56, alpha: 1)
    private let claudeOrange = CGColor(red: 0.96, green: 0.48, blue: 0.16, alpha: 1)
    private let hotWhite = CGColor(red: 1.00, green: 0.97, blue: 0.86, alpha: 1)
    private let recess = CGColor(red: 0.025, green: 0.032, blue: 0.052, alpha: 1)
    private let wheel = CGPoint(x: 440, y: 240)

    private func color(for kind: AgentKind) -> CGColor {
        switch kind {
        case .gemini: coral       // Gemini: Cyber Magenta-Violet
        case .codex:  blue        // Codex: Electric Cyan
        case .claude: claudeOrange // Claude: Solar Orange
        }
    }

    func draw(_ ctx: CGContext, entries agents: [AgentEntry], scene: AgentStageScene,
              demo: Bool, reducedMotion: Bool) {
        state = scene.state
        rotor = scene.motion.wheelAngle
        let motion = scene.motion
        let t = state.animationTime
        let release = state.phase == .erupting
        let working = agents.contains { $0.isWorking }
        let pressure = release ? max(0, 1 - state.phaseTime / AgentStageState.eruptionDuration)
            : state.phase == .cooling ? 0 : Double(state.energy) / Double(AgentStageState.threshold)
        let shaft = rotor * 10
        let lock = motion.latch
        drawBackdrop(ctx)
        // Continuous cyberpunk engine micro-rumble whenever agents are working, Critical, or Erupting
        let rumbleAmp: Double = reducedMotion ? 0 : (release ? 1.8 : (state.phase == .critical ? 1.2 : (working ? 0.55 + pressure * 0.45 : 0)))
        let rumbleX = sin(t * 73) * rumbleAmp
        let rumbleY = cos(t * 59) * rumbleAmp * 0.85
        drawWheel(ctx, agents: agents, reducedMotion: reducedMotion, rumble: CGPoint(x: rumbleX * 0.5, y: rumbleY * 0.5))
        ctx.saveGState()
        ctx.translateBy(x: rumbleX, y: rumbleY)
        drawBeltDrive(ctx, angle: shaft)
        drawTransmission(ctx, angle: shaft)
        drawGovernor(ctx, angle: shaft, pressure: pressure, release: release)
        drawConduits(ctx, pressure: pressure, release: release)
        drawReservoir(ctx, time: t, reducedMotion: reducedMotion)
        drawGauge(ctx, pressure: pressure)
        let shake = reducedMotion ? 0 : (state.phase == .critical || release ? sin(t * 61) * max(0.4, pressure) * 0.9 : (working ? sin(t * 47) * 0.35 : 0))
        let lift = release ? (reducedMotion ? 12 : min(1, state.phaseTime * 12) * 14) : 0
        let recoil = release && !reducedMotion ? 4 * exp(-state.phaseTime * 10) : 0
        let nozzle = Self.nozzlePosition(shake: shake, recoil: recoil)
        drawValve(ctx, pressure: pressure, lift: lift, shake: shake, recoil: recoil)
        drawJetTurbineAssembly(ctx, motion: motion, pressure: pressure, release: release, reducedMotion: reducedMotion)
        drawReelCabinet(ctx, drive: shaft, angles: motion.reelAngles, stopped: motion.stopped,
                        lock: lock, pressure: pressure, lift: lift, turbineAngle: motion.turbineAngle, release: release)
        if !reducedMotion {
            drawCyberSteamAndSparks(ctx, time: t, working: working, pressure: pressure, release: release)
        }
        for (id, at) in state.pulseAt where !reducedMotion {
            let p = min(1, max(0, (t - at) / 0.32))
            if p < 1 {
                let point = inletPoint(p)
                let kind = agents.first(where: { $0.id == id })?.kind ?? state.lastPulseKind
                let pCol = color(for: kind)
                line(ctx, point.x - 10, point.y, point.x + 3, point.y, pCol, 3.2)
                line(ctx, point.x - 6, point.y, point.x + 2, point.y, hotWhite, 1.4)
            }
        }
        if !reducedMotion && (release || state.phase == .cooling) {
            drawEruption(ctx, at: release ? state.phaseTime : AgentStageState.eruptionDuration + state.phaseTime, nozzle: nozzle)
        }
        if reducedMotion && release {
            line(ctx, nozzle.x, nozzle.y, 1648, 94, amber, 2.4)
        }
        plate(ctx, CGRect(x: 1279, y: 267, width: 84, height: 23), text: state.phase.rawValue, size: 12)
        ctx.restoreGState()
        if demo { text(ctx, "DEMO · 模拟工具事件", 1690, 454, 12, ink) }
    }

    private func drawBackdrop(_ ctx: CGContext) {
        if backdrop == nil, let bg = CGContext(data: nil, width: 1920, height: 480, bitsPerComponent: 8,
                                               bytesPerRow: 7680, space: CGColorSpaceCreateDeviceRGB(),
                                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            bg.translateBy(x: 0, y: 480); bg.scaleBy(x: 1, y: -1)
            gradient(bg,CGRect(x: 0,y: 0,width: 1920,height: 480),
                     colors: [CGColor(red: 0.05,green: 0.065,blue: 0.095,alpha: 1),recess])
            // Subtle cyber grid in the upper machinery bay
            for gx in stride(from: 940, to: 1880, by: 40) {
                line(bg, CGFloat(gx), 18, CGFloat(gx), 165, blue.copy(alpha: 0.04)!, 1)
            }
            for gy in stride(from: 30, to: 165, by: 28) {
                line(bg, 920, CGFloat(gy), 1880, CGFloat(gy), blue.copy(alpha: 0.04)!, 1)
            }
            // Upper gantry rail & overhead plasma return conduit back to reservoir top
            bevel(bg, CGRect(x: 912, y: 16, width: 972, height: 14), radius: 2)
            line(bg, 916, 23, 1880, 23, blue.copy(alpha: 0.42)!, 1.2)
            for x in stride(from: 944, to: 1868, by: 64) { screw(bg, CGFloat(x), 23, 2.0) }
            tube(bg, [CGPoint(x: 1830, y: 58), CGPoint(x: 1830, y: 38), CGPoint(x: 1090, y: 38), CGPoint(x: 1090, y: 101)], color: copper, width: 7)
            for px: CGFloat in [1150, 1320, 1500, 1690, 1800] {
                bevel(bg, CGRect(x: px - 5, y: 30, width: 10, height: 16), radius: 1)
                screw(bg, px, 43, 1.7)
            }
            bevel(bg,CGRect(x: 920,y: 437,width: 960,height: 14),radius: 2)
            drawWheelHousing(bg)
            // Bolted carrier with open bearing wells and a guided piston bed.
            bevel(bg,CGRect(x: 928,y: 269,width: 260,height: 125),radius: 4)
            fill(bg,CGRect(x: 936,y: 275,width: 243,height: 110),radius: 2,color: recess)
            for x: CGFloat in [940,1178] {
                for y: CGFloat in [280,384] { screw(bg,x,y,3) }
                bevel(bg,CGRect(x: x,y: 394,width: 10,height: 43),radius: 1)
            }
            for x: CGFloat in [978,1058,1130] {
                circle(bg,CGPoint(x: x,y: 326),x == 978 ? 54 : x == 1058 ? 38 : 46,recess)
                line(bg,x,376,x,437,edge.copy(alpha: 0.55)!,5)
            }
            for x in stride(from: 962,to: 1153,by: 12) {
                line(bg,CGFloat(x),390,CGFloat(x+5),394,amber.copy(alpha: 0.42)!,3)
            }
            bevel(bg,CGRect(x: 1194,y: 297,width: 85,height: 59),radius: 2)
            fill(bg,CGRect(x: 1199,y: 307,width: 75,height: 38),radius: 1,color: recess)
            for y: CGFloat in [304,348] {
                line(bg,1199,y,1277,y,edge,2)
                line(bg,1199,y-1,1277,y-1,ink.copy(alpha: 0.25)!,0.7)
            }
            for p in [CGPoint(x: 1200,y: 301),CGPoint(x: 1273,y: 301),CGPoint(x: 1200,y: 352),CGPoint(x: 1273,y: 352)] { screw(bg,p.x,p.y,2) }
            bevel(bg,CGRect(x: 1216,y: 356,width: 9,height: 81),radius: 1)
            for x: CGFloat in [1030,1150] {
                bevel(bg,CGRect(x: x,y: 109,width: 7,height: 161),radius: 1)
                for y: CGFloat in [120,224] { screw(bg,x+3.5,y,2.2) }
            }
            bevel(bg,CGRect(x: 1023,y: 227,width: 135,height: 8),radius: 1)
            bevel(bg,CGRect(x: 969,y: 270,width: 62,height: 6),radius: 1)
            tube(bg,[CGPoint(x: 900,y: 240),CGPoint(x: 960,y: 240),CGPoint(x: 960,y: 164),CGPoint(x: 1034,y: 164)],color: copper,width: 7)
            tube(bg,[CGPoint(x: 1146,y: 164),CGPoint(x: 1164,y: 164),CGPoint(x: 1164,y: 206),CGPoint(x: 1272,y: 206)],color: copper,width: 7)
            tube(bg,[CGPoint(x: 900,y: 271),CGPoint(x: 944,y: 271),CGPoint(x: 944,y: 247),CGPoint(x: 974,y: 247)],color: copper,width: 6)
            tube(bg,[CGPoint(x: 1027,y: 247),CGPoint(x: 1042,y: 247),CGPoint(x: 1042,y: 222)],color: copper,width: 6)
            tube(bg,[CGPoint(x: 1219,y: 251),CGPoint(x: 1219,y: 283),CGPoint(x: 1272,y: 198)],color: muted,width: 6)
            tube(bg,[CGPoint(x: 1371,y: 244),CGPoint(x: 1390,y: 244),CGPoint(x: 1390,y: 415),CGPoint(x: 1182,y: 415)],color: copper,width: 6)
            for p in [CGPoint(x: 960,y: 205),CGPoint(x: 1010,y: 164),CGPoint(x: 1164,y: 234),CGPoint(x: 1247,y: 291),CGPoint(x: 1390,y: 374)] {
                bevel(bg,CGRect(x: p.x-4,y: p.y-8,width: 8,height: 16),radius: 1)
                screw(bg,p.x,p.y+5,1.6)
            }
            for x: CGFloat in [1258,1381] {
                bevel(bg,CGRect(x: x,y: 244,width: 6,height: 193),radius: 1)
                for y: CGFloat in [255,430] { screw(bg,x+3,y,2.2) }
            }
            bevel(bg,CGRect(x: 1249,y: 426,width: 147,height: 10),radius: 1)
            for x in stride(from: 1267,to: 1376,by: 12) { line(bg,CGFloat(x),432,CGFloat(x+5),436,amber.copy(alpha: 0.5)!,3) }
            drawCabinetHousing(bg)
            drawWeathering(bg)
            drawSalvageFinish(bg)
            backdrop = bg.makeImage()
        }
        if let backdrop {
            ctx.saveGState(); ctx.translateBy(x: 0, y: 480); ctx.scaleBy(x: 1, y: -1)
            ctx.draw(backdrop, in: CGRect(x: 0,y: 0,width: 1920,height: 480)); ctx.restoreGState()
        }
    }

    static func beltTangents(_ a: CGPoint, _ b: CGPoint, _ ra: Double, _ rb: Double) -> [(CGPoint,CGPoint)] {
        let dx=b.x-a.x,dy=b.y-a.y,d=hypot(dx,dy)
        precondition(d > abs(ra-rb))
        let theta=atan2(dy,dx),offset=acos((ra-rb)/d)
        return [-1.0,1.0].map { sign in
            let t=theta+sign*offset
            return (CGPoint(x:a.x+ra*cos(t),y:a.y+ra*sin(t)),CGPoint(x:b.x+rb*cos(t),y:b.y+rb*sin(t)))
        }
    }

    static func lockRod(lift: Double, lock: Double) -> (CGPoint,CGPoint) {
        let a=CGPoint(x:1370,y:316-lift),dy=lock*13-lift
        return (a,CGPoint(x:a.x+sqrt(94*94-dy*dy),y:316-lock*13))
    }

    private func drawCabinetHousing(_ ctx: CGContext) {
        // Expanded Grand Cyberpunk Slot Machine Cabinet (x: 1396..1908, y: 158..438)
        tube(ctx,[CGPoint(x:1390,y:415),CGPoint(x:1410,y:415),CGPoint(x:1410,y:435),CGPoint(x:1886,y:435),CGPoint(x:1886,y:396)],color:copper,width:11)
        tube(ctx,[CGPoint(x:1371,y:244),CGPoint(x:1396,y:244),CGPoint(x:1396,y:294),CGPoint(x:1416,y:294)],color:copper,width:11)
        bevel(ctx,CGRect(x:1402,y:178,width:502,height:256),radius:4)
        fill(ctx,CGRect(x:1410,y:184,width:486,height:242),radius:2,color:recess)
        let cover=CGMutablePath()
        cover.addLines(between:[CGPoint(x:1408,y:174),CGPoint(x:1428,y:154),CGPoint(x:1880,y:154),CGPoint(x:1900,y:174),CGPoint(x:1900,y:198),CGPoint(x:1408,y:198)])
        cover.closeSubpath();ctx.setFillColor(paint);ctx.addPath(cover);ctx.fillPath()
        ctx.setStrokeColor(edge);ctx.setLineWidth(2);ctx.addPath(cover);ctx.strokePath()
        line(ctx,1428,155,1880,155,blue.copy(alpha:0.65)!,1.4)
        // Reinforced pillars between the 3 wide 142px slot windows
        for x:CGFloat in [1410,1562,1714,1866] {
            bevel(ctx,CGRect(x:x,y:196,width:10,height:186),radius:1)
            for y:CGFloat in [204,372] { screw(ctx,x+5,y,3.2) }
        }
        bevel(ctx,CGRect(x:1878,y:196,width:24,height:226),radius:1)
        for y in stride(from:218,to:305,by:9) {
            line(ctx,1883,CGFloat(y),1898,CGFloat(y),recess,4)
            line(ctx,1883,CGFloat(y)-2,1898,CGFloat(y)-2,blue.copy(alpha:0.30)!,0.8)
        }
        for y:CGFloat in [204,413] { screw(ctx,1890,y,3.8) }
        // Lower gear sump & brake shaft bed
        bevel(ctx,CGRect(x:1414,y:382,width:462,height:42),radius:1)
        fill(ctx,CGRect(x:1422,y:386,width:446,height:32),radius:0,color:recess)
        for x:CGFloat in [1430,1645,1860] { bevel(ctx,CGRect(x:x,y:406,width:8,height:20),radius:1);screw(ctx,x+4,420,2.3) }
        for x:CGFloat in [1420,1872] {
            bevel(ctx,CGRect(x:x,y:422,width:16,height:16),radius:0)
            bevel(ctx,CGRect(x:x-10,y:436,width:37,height:8),radius:1)
            screw(ctx,x+8,440,3.2)
        }
        bevel(ctx,CGRect(x:1554,y:418,width:182,height:24),radius:1)
        for x in stride(from:1563,to:1727,by:11) {
            line(ctx,CGFloat(x),422,CGFloat(x),439,edge,3)
            line(ctx,CGFloat(x)-1,422,CGFloat(x)-1,437,ink.copy(alpha:0.3)!,0.8)
        }
    }

    private func drawBeltDrive(_ ctx: CGContext, angle: Double) {
        let a=CGPoint(x:1130,y:326),b=CGPoint(x:1420,y:378)
        let spans=Self.beltTangents(a,b,28,32)
        for (span,pair) in spans.enumerated() {
            let (from,to)=pair
            line(ctx,from.x,from.y,to.x,to.y,recess,9)
            line(ctx,from.x,from.y-1,to.x,to.y-1,muted,1.3)
            let length=hypot(to.x-from.x,to.y-from.y)
            for i in 0..<22 {
                let u=(Double(i)/22+(span == 0 ? 1 : -1)*angle*28/length+100).truncatingRemainder(dividingBy:1)
                let x=from.x+(to.x-from.x)*u,y=from.y+(to.y-from.y)*u
                line(ctx,x,y-2,x+1,y+2,copper.copy(alpha:0.7)!,1.5)
            }
        }
        for (center,radius,a) in [(a,28.0,angle*1.2),(b,32.0,angle*1.2*28/32)] {
            circle(ctx,center,radius+4,recess);ring(ctx,center,radius,edge,5)
            ring(ctx,center,radius-5,ink.copy(alpha:0.4)!,1)
            for i in 0..<5 {
                let t=a+Double(i) * Double.pi*2/5
                line(ctx,center.x+cos(t)*9,center.y+sin(t)*9,center.x+cos(t)*(radius-5),center.y+sin(t)*(radius-5),edge,4)
            }
            screw(ctx,center.x,center.y,5)
        }
        // A fixed bearing stand supports the cabinet input pulley.
        bevel(ctx,CGRect(x:1409,y:411,width:21,height:25),radius:1)
        line(ctx,1420,397,1420,417,edge,10)
        line(ctx,1420,378,1490,378,edge,8);line(ctx,1425,376,1490,376,ink.copy(alpha:0.4)!,1)
        for x:CGFloat in [1440,1451] { bevel(ctx,CGRect(x:x,y:365,width:7,height:26),radius:1) }
    }

    private func drawReelCabinet(_ ctx: CGContext, drive: Double, angles: [Double], stopped brakes: [Bool],
                                 lock: Double, pressure: Double, lift: Double, turbineAngle: Double, release: Bool) {
        let labels=AgentToolCategory.allCases.map(\.label)
        let chainAngle=drive*1.2*28/32
        let combo = state.activeCombo
        let jackpot = combo.isSuper
        for y:CGFloat in [382,414] {
            line(ctx,1491,y,1795,y,recess,5)
            for i in 0..<33 {
                let travel=(Double(i)/33+(y == 382 ? 1 : -1)*chainAngle*24/304+100).truncatingRemainder(dividingBy:1)
                let x=1491+travel*304
                stroke(ctx,CGRect(x:x,y:y-1.8,width:5,height:3.6),radius:1,color:copper,width:1.2)
            }
        }
        for cx:CGFloat in [1491,1795] { ring(ctx,CGPoint(x:cx,y:398),18,copper,1.6) }
        // Vertical Jet-Drive Overdrive Shaft & Horizontal Bevel Distribution Rail into the 3 Grand Slot Reels
        let shaftX: CGFloat = 1648
        bevel(ctx, CGRect(x: shaftX - 10, y: 136, width: 20, height: 64), radius: 2)
        line(ctx, shaftX, 110, shaftX, 198, edge, 8)
        line(ctx, shaftX, 110, shaftX, 198, release ? amber : blue, 3.0)
        for sy in stride(from: 140, to: 192, by: 8) {
            let shift = CGFloat((turbineAngle * 4).truncatingRemainder(dividingBy: 8))
            let y0 = CGFloat(sy) + shift
            if y0 < 194 {
                line(ctx, shaftX - 6, y0, shaftX + 6, y0 + 4, release ? hotWhite : blue, 2.0)
            }
        }
        bevel(ctx, CGRect(x: 1468, y: 186, width: 350, height: 12), radius: 2)
        line(ctx, 1491, 192, 1795, 192, release ? amber : blue, 3.2)

        // 3 Grand Slot Windows: each 142 × 180 px (x: 1420, 1572, 1724, y: 198..378)
        for i in 0..<3 {
            let x = CGFloat(1420 + i * 152), cx = x + 71, cy = 288.0
            bevel(ctx, CGRect(x: cx - 14, y: 184, width: 28, height: 16), radius: 2)
            circle(ctx, CGPoint(x: cx, y: 192), 5.0, release ? amber : blue)
            circle(ctx, CGPoint(x: cx, y: 192), 2.0, hotWhite)
            let rect = CGRect(x: x, y: 198, width: 142, height: 180)
            let angle = angles[i]
            ctx.saveGState(); ctx.clip(to: rect)
            gradient(ctx, rect, colors: [recess, CGColor(red: 0.14, green: 0.18, blue: 0.28, alpha: 1), paper, recess])

            let faceCount = CrewPassAsset.cards.count // All 9 heroines on each reel!
            let cardH: CGFloat = 140.0
            let gapH: CGFloat = 16.0
            let pitch: CGFloat = cardH + gapH // 156px: strict vertical film strip (bottom of card N -> 16px joint -> top of card N+1)
            let phase = (angle / (.pi * 2)) * Double(faceCount)

            for j in 0..<faceCount {
                let slotIdx = AgentStageMotion.slotPosition(reel: i, cardIndex: j)
                var rel = (phase + Double(slotIdx)).truncatingRemainder(dividingBy: Double(faceCount))
                if rel < 0 { rel += Double(faceCount) }
                if rel > Double(faceCount) / 2 { rel -= Double(faceCount) }
                let offsetY = CGFloat(rel) * pitch
                guard abs(offsetY) < 195 else { continue }

                let y = cy + offsetY
                let card = CrewPassAsset.card(at: j)
                let label = labels[(j + i) % labels.count]
                ctx.saveGState()
                ctx.translateBy(x: cx, y: y)
                // Flat 1:1 vertical reel strip (zero perspective scale distortion or stacking overlap!)
                let cardRect = CGRect(x: -66, y: -cardH / 2, width: 132, height: cardH)
                ctx.saveGState()
                ctx.addPath(CGPath(roundedRect: cardRect, cornerWidth: 7, cornerHeight: 7, transform: nil))
                ctx.clip()
                ctx.translateBy(x: cardRect.minX, y: cardRect.maxY)
                ctx.scaleBy(x: 1, y: -1)
                ctx.draw(card.image, in: CGRect(x: 0, y: 0, width: cardRect.width, height: cardRect.height))
                ctx.restoreGState()
                let isFront = abs(offsetY) < pitch * 0.35
                stroke(ctx, cardRect, radius: 7, color: isFront ? (release ? amber : blue) : edge, width: isFront ? 2.2 : 1.2)
                fill(ctx, CGRect(x: -63, y: 44, width: 126, height: 22), radius: 4, color: recess.copy(alpha: 0.90)!)
                stroke(ctx, CGRect(x: -63, y: 44, width: 126, height: 22), radius: 4,
                       color: (isFront ? (release ? coral : blue) : edge).copy(alpha: 0.8)!, width: 1.0)
                Draw.centeredText(ctx, "\(card.name) · \(label)", cx: 0, y: 48,
                                  font: .monospacedSystemFont(ofSize: 11.5, weight: .bold),
                                  color: isFront ? hotWhite : ink)
                // Physical mechanical reel-strip joint bar in the 16px gap right below each card
                let jointY = cardH / 2 + gapH / 2
                fill(ctx, CGRect(x: -66, y: jointY - 3, width: 132, height: 6), radius: 2, color: recess)
                line(ctx, -58, jointY, 58, jointY, edge.copy(alpha: 0.75)!, 1.2)
                circle(ctx, CGPoint(x: -54, y: jointY), 1.8, copper)
                circle(ctx, CGPoint(x: 54, y: jointY), 1.8, copper)
                ctx.restoreGState()
            }
            line(ctx, x + 4, 202, x + 4, 374, ink.copy(alpha: 0.24)!, 1.2)
            line(ctx, x + 137, 202, x + 137, 374, recess, 2)
            ctx.restoreGState()

            let lockedReel = brakes[i] && (release || state.phase == .cooling)
            let frameColor = lockedReel ? (jackpot ? amber : coral) : (release ? blue : blue.copy(alpha: 0.80)!)
            stroke(ctx, rect, radius: 2, color: frameColor, width: lockedReel || release ? 2.8 : 1.8)
            bevel(ctx, CGRect(x: x - 2, y: 194, width: 146, height: 5), radius: 0)
            bevel(ctx, CGRect(x: x - 2, y: 377, width: 146, height: 6), radius: 0)

            // Side payline pointer triangles on left & right of each slot window
            for side: CGFloat in [0, 1] {
                let px = side == 0 ? x : x + 142
                let dir: CGFloat = side == 0 ? 1 : -1
                let pointer = CGMutablePath()
                pointer.addLines(between: [
                    CGPoint(x: px, y: 283),
                    CGPoint(x: px + dir * 9, y: 288),
                    CGPoint(x: px, y: 293)
                ])
                pointer.closeSubpath()
                ctx.setFillColor(lockedReel ? amber : coral)
                ctx.addPath(pointer); ctx.fillPath()
            }

            // Bottom drive gear & ratchet brake pawls
            let stopped = brakes[i]
            let u = stopped ? (state.phase == .cooling ? lock : 1) : 0
            let center = CGPoint(x: cx, y: 398)
            drawGear(ctx, center: center, radius: 17, teeth: 12, angle: angle)
            ring(ctx, center, 9, copper, 1.8)
            let toe = CGPoint(x: cx + 15 - u * 7, y: 386 - u * 4)
            line(ctx, cx + 40, 382, toe.x, toe.y, edge, 4.5)
            circle(ctx, CGPoint(x: cx + 40, y: 382), 3.5, copper); screw(ctx, cx + 40, 382, 2.2)
            line(ctx, cx + 40, 382, cx + 40, 412 - lock * 8, muted, 2.8)
            circle(ctx, CGPoint(x: cx + 58, y: 186), 3.6, u > 0.05 ? amber : pressure > 0 ? blue : recess)
        }
        // Coupled latch rail & valve linkage rod
        line(ctx, 1432, 412 - lock * 8, 1855, 412 - lock * 8, edge, 5.5)
        let rod = Self.lockRod(lift: lift, lock: lock)
        line(ctx, rod.0.x, rod.0.y, rod.1.x, rod.1.y, edge, 6.5)
        for p in [rod.0, rod.1] { circle(ctx, p, 5, edge); screw(ctx, p.x, p.y, 2.8) }
        bevel(ctx, CGRect(x: 1359, y: 305, width: 22, height: 23), radius: 1)
        screw(ctx, 1370, 316, 3.5)
        line(ctx, 1370, 316 - lift, 1350, 241 - 85 - lift, edge, 4)
        circle(ctx, CGPoint(x: 1350, y: 156 - lift), 4, copper)

        // Grand Top Neon Marquee Header (x: 1416..1892, y: 158..183)
        let showCombo = release || state.phase == .cooling || brakes.allSatisfy { $0 }
        cyberPlate(ctx, CGRect(x: 1418, y: 158, width: 134, height: 24),
                   text: showCombo ? combo.multiplier : "AI CREW // 10P",
                   size: 11.0, accent: showCombo && jackpot ? amber : blue)
        fill(ctx, CGRect(x: 1564, y: 163, width: 114, height: 15), radius: 2, color: recess)
        for j in 0..<15 {
            fill(ctx, CGRect(x: 1568 + j * 7, y: 166, width: 5, height: 9), radius: 0.5,
                 color: Double(j) / 15 < pressure || release ? (j >= 11 ? coral : (j >= 7 ? amber : blue)) : edge.copy(alpha: 0.25)!)
        }
        cyberPlate(ctx, CGRect(x: 1690, y: 158, width: 198, height: 24),
                   text: showCombo ? combo.badge : "SPINNING // 喷气抽卡",
                   size: 11.0, accent: showCombo ? (jackpot ? amber : coral) : blue)
    }

    private func drawToolMark(_ ctx: CGContext,index: Int) {
        let color=recess
        switch index {
        case 0:
            stroke(ctx,CGRect(x:-15,y:-21,width:30,height:31),radius:0,color:color,width:2.8)
            for y:CGFloat in [-13,-6,1] { line(ctx,-8,y,8,y,color,2) }
        case 1:
            line(ctx,-13,7,12,-18,color,6);line(ctx,-16,12,-13,4,color,2)
            line(ctx,9,-20,16,-13,color,2);line(ctx,-16,13,-8,10,color,2)
        case 2:
            let path=CGMutablePath();path.addLines(between:[CGPoint(x:-5,y:-22),CGPoint(x:-16,y:0),CGPoint(x:-3,y:-1),CGPoint(x:-7,y:13),CGPoint(x:17,y:-8),CGPoint(x:2,y:-7),CGPoint(x:9,y:-22)])
            path.closeSubpath();ctx.setFillColor(color);ctx.addPath(path);ctx.fillPath()
        case 3:
            ring(ctx,CGPoint(x:-4,y:-8),12,color,3);line(ctx,5,1,16,12,color,5)
        default:
            stroke(ctx,CGRect(x:-13,y:-18,width:26,height:26),radius:2,color:color,width:3)
            line(ctx,-7,-5,7,-5,color,3);line(ctx,0,-12,0,2,color,3)
        }
    }

    private func drawWeathering(_ ctx: CGContext) {
        // Wear is confined to load-bearing edges, joints and service patches.
        for i in 0..<75 {
            let a = -1.2 + Double(i)*0.037
            let r = i%3 == 0 ? 467.0 : 430
            let x=wheel.x+cos(a)*r,y=wheel.y+sin(a)*r
            line(ctx,x,y,x+Double(i%4+2),y-1,rust.copy(alpha:0.75)!,1.4)
            if i%3 == 0 { line(ctx,x,y-1,x+3,y-2,ink.copy(alpha:0.35)!,0.8) }
        }
        for rect in [CGRect(x:955,y:275,width:92,height:12),CGRect(x:1268,y:418,width:108,height:12),CGRect(x:1495,y:167,width:135,height:9),CGRect(x:1803,y:332,width:9,height:68)] {
            for i in 0..<18 {
                let x=rect.minX+Double((i*31)%97)/97*rect.width,y=rect.minY+Double((i*7)%19)/19*rect.height
                line(ctx,x,y,x+Double(i%7+2),y-Double(i%3),i%3==0 ? ink.copy(alpha:0.4)! : rust,1+Double(i%2))
            }
        }
        // Oxide at tube bends, oily streaks beneath bearings, and a repaired carrier.
        for p in [CGPoint(x:960,y:164),CGPoint(x:1164,y:234),CGPoint(x:1404,y:294)] {
            ring(ctx,p,6,copper,2);line(ctx,p.x-3,p.y+5,p.x-2,p.y+15,rust.copy(alpha:0.65)!,2)
        }
        for x:CGFloat in [980,1130,1420] {
            line(ctx,x,386,x+3,412,CGColor(gray:0,alpha:0.45),4)
            line(ctx,x+6,399,x+9,430,rust.copy(alpha:0.5)!,1.5)
        }
        fill(ctx,CGRect(x:929,y:394,width:57,height:35),radius:0,color:paint)
        for y in stride(from:396,to:429,by:5) { line(ctx,928,CGFloat(y),932,CGFloat(y)+2,copper,1.5) }
        for p in [CGPoint(x:936,y:400),CGPoint(x:978,y:421)] { screw(ctx,p.x,p.y,4) }
        text(ctx,"!",950,401,17,coral)
        for p in [CGPoint(x:1238,y:430),CGPoint(x:1443,y:431),CGPoint(x:1856,y:429)] {
            line(ctx,p.x,p.y,p.x+11,p.y,edge,4);line(ctx,p.x+3,p.y-3,p.x+16,p.y-2,recess,2)
        }
    }

    private func drawSalvageFinish(_ ctx: CGContext) {
        ctx.saveGState()
        let mask=CGMutablePath()
        mask.addEllipse(in:CGRect(x:wheel.x-472,y:wheel.y-472,width:944,height:944))
        mask.addEllipse(in:CGRect(x:wheel.x-153,y:wheel.y-153,width:306,height:306))
        ctx.addPath(mask);ctx.clip(using:.evenOdd)
        // Cast texture follows a few exposed metal patches and the oxidised lower rim.
        for i in 0..<4300 {
            let x=Double((i*137)%941)-30,y=Double((i*59)%479)
            let r=hypot(x-wheel.x,y-wheel.y)
            guard r<470 && r>155 else { continue }
            let patch=sin(x*0.009+y*0.013)+cos(x*0.025-y*0.014)
            guard patch>0.45 || r>459 else { continue }
            let bright=i%7 == 0
            ctx.setFillColor(bright ? ink.copy(alpha:0.08)! : CGColor(gray:0,alpha:0.10))
            ctx.fill(CGRect(x:x,y:y,width:Double(i%3)+0.6,height:Double(i%2)+0.5))
        }
        // Worn paint remnants on two inner-rim repairs, distinct from bare cast iron.
        for (rect,a) in [(CGRect(x:610,y:286,width:56,height:50),0.30),(CGRect(x:270,y:83,width:63,height:42),-0.31)] {
            ctx.saveGState();ctx.translateBy(x:rect.midX,y:rect.midY);ctx.rotate(by:a)
            fill(ctx,CGRect(x:-rect.width/2,y:-rect.height/2,width:rect.width,height:rect.height),radius:0,color:paint)
            for i in 0..<18 {
                let x=Double((i*17)%51)-25,y=Double((i*7)%43)-20
                line(ctx,x,y,x+Double(i%7+3),y-2, i%3 == 0 ? edge : recess,1.4)
            }
            for x:CGFloat in [-22,22] { for y:CGFloat in [-16,16] { screw(ctx,x,y,4) } }
            for y in stride(from:-20,to:21,by:5) { line(ctx,-30,CGFloat(y),-26,CGFloat(y)+2,copper,1.6) }
            ctx.restoreGState()
        }
        for i in 0..<24 {
            let a=Double(i)*0.15+0.22,r=461.0
            let x=wheel.x+cos(a)*r,y=wheel.y+sin(a)*r
            line(ctx,x,y,x+cos(a+0.8)*Double(8+i%15),y+sin(a+0.8)*Double(8+i%15),rust.copy(alpha:0.6)!,2)
        }
        ctx.restoreGState()
        // Deeper casing erosion on exposed upper corners, lower sill and service cheek.
        for rect in [CGRect(x:1469,y:167,width:53,height:9),CGRect(x:1804,y:177,width:34,height:14),CGRect(x:1451,y:423,width:113,height:7),CGRect(x:1832,y:347,width:29,height:11)] {
            for i in 0..<40 {
                let x=rect.minX+Double((i*29)%43)/43*rect.width,y=rect.minY+Double((i*7)%19)/19*rect.height
                fill(ctx,CGRect(x:x,y:y,width:Double(i%6)+2,height:Double(i%3)+0.5),radius:0,color:i%3 == 0 ? edge : recess)
            }
        }
        // A reddish cloth-insulated service lead; no emissive outline on the cabinet.
        tube(ctx,[CGPoint(x:1867,y:304),CGPoint(x:1880,y:312),CGPoint(x:1880,y:404),CGPoint(x:1843,y:425)],color:coral,width:5)
        for y:CGFloat in [329,390] { bevel(ctx,CGRect(x:1874,y:y,width:13,height:7),radius:1);screw(ctx,1880,y+3,2) }
        for p in [CGPoint(x:978,y:352),CGPoint(x:1130,y:355),CGPoint(x:1420,y:408)] {
            ellipse(ctx,CGRect(x:p.x-8,y:p.y,width:17,height:30),CGColor(gray:0,alpha:0.16))
            line(ctx,p.x,p.y,p.x+2,p.y+34,CGColor(gray:0,alpha:0.30),2)
        }
    }

    private func drawWheelHousing(_ ctx: CGContext) {
        ctx.saveGState();ctx.setShadow(offset: CGSize(width: 5,height: -4),blur: 8,color: CGColor(gray: 0,alpha: 0.65))
        circle(ctx,wheel,482,edge);ctx.restoreGState()
        circle(ctx,wheel,478,paper)
        ctx.saveGState();ctx.addEllipse(in:CGRect(x:wheel.x-477,y:wheel.y-477,width:954,height:954));ctx.clip()
        gradient(ctx,CGRect(x:wheel.x-478,y:wheel.y-478,width:956,height:956),colors:[CGColor(red:0.32,green:0.33,blue:0.29,alpha:1),paper,CGColor(red:0.12,green:0.13,blue:0.12,alpha:1)])
        ctx.restoreGState()
        for (r,w,a) in [(474.0,3.0,0.7),(466,7,0.25),(459,1,0.9),(435,2,0.85),
                        (430,1,0.55),(295,2,0.7),(282,8,0.22),(270,1,0.65),(153,2,0.85)] {
            ring(ctx,wheel,r,edge.copy(alpha: a)!,w)
            ring(ctx,CGPoint(x: wheel.x-1,y: wheel.y-1),r-2,CGColor(gray: 0.78,alpha: 0.46),1)
        }
        for i in 0..<720 {
            let a = Double(i) * .pi * 2 / 720
            let major = i % 20 == 0, middle = i % 5 == 0
            let r = major ? 437.0 : middle ? 443 : 449
            line(ctx,wheel.x+cos(a)*r,wheel.y+sin(a)*r,
                 wheel.x+cos(a)*457,wheel.y+sin(a)*457,
                 (major ? ink : muted).copy(alpha: major ? 0.84 : 0.64)!,major ? 1.3 : 0.65)
            if i % 4 == 0 {
                line(ctx,wheel.x+cos(a)*472,wheel.y+sin(a)*472,
                     wheel.x+cos(a)*480,wheel.y+sin(a)*480,edge,1.7)
            }
        }
        for i in 0..<144 {
            let a = Double(i) * .pi * 2 / 144
            line(ctx,wheel.x+cos(a)*262,wheel.y+sin(a)*262,
                 wheel.x+cos(a)*(i%6 == 0 ? 250 : 256),wheel.y+sin(a)*(i%6 == 0 ? 250 : 256),muted,0.8)
        }
        for i in 0..<36 {
            let a = Double(i) * .pi * 2 / 36
            screw(ctx,wheel.x+cos(a)*465,wheel.y+sin(a)*465,3.1)
            // Fixed angular calibration marks, never presented as call totals.
            let p = CGPoint(x: wheel.x+cos(a)*423,y: wheel.y+sin(a)*423)
            ctx.saveGState();ctx.translateBy(x: p.x,y: p.y);ctx.rotate(by: a + .pi/2)
            text(ctx,String(format:"%03d°",i*10),-12,-6,8,muted);ctx.restoreGState()
        }
        for a in [-0.51,0.0,0.51] {
            let p = CGPoint(x: wheel.x+cos(a)*479,y: wheel.y+sin(a)*479)
            bevel(ctx,CGRect(x: p.x-5,y: p.y-10,width: 17,height: 21),radius: 1)
            screw(ctx,p.x+3,p.y,2.6)
        }
        bevel(ctx,CGRect(x: 885,y: 217,width: 38,height: 66),radius: 2)
        for y: CGFloat in [224,276] { screw(ctx,914,y,2.2) }
        fill(ctx,CGRect(x: 890,y: 237,width: 14,height: 13),radius: 1,color: ink.copy(alpha: 0.78)!)
        line(ctx,899,240,915,240,amber,1)
    }

    private func drawWheel(_ ctx: CGContext, agents: [AgentEntry], reducedMotion: Bool, rumble: CGPoint = .zero) {
        ctx.saveGState()
        ctx.translateBy(x: rumble.x, y: rumble.y)
        defer { ctx.restoreGState() }
        let base = rotor
        let labels = ["READ","EDIT","RUN","SEARCH"]
        var activeColors: [String: CGColor] = [:]
        for entry in agents where state.pulseAt[entry.id] != nil || entry.isWorking {
            let name = entry.toolSignal?.name.lowercased() ?? ""
            let cat: String
            if name.contains("read") { cat = "READ" }
            else if name.contains("edit") || name.contains("write") || name.contains("patch") { cat = "EDIT" }
            else if name.contains("search") || name.contains("find") || name.contains("grep") { cat = "SEARCH" }
            else if name.contains("run") || name.contains("exec") || name.contains("bash") || name.contains("command") { cat = "RUN" }
            else { cat = "" }
            if !cat.isEmpty { activeColors[cat] = color(for: entry.kind) }
        }
        for i in 0..<12 {
            let a = -0.40 + Double(i) * .pi/6 + base
            let title = labels[i%4]
            let sectorCol = activeColors[title]
            let lit = sectorCol != nil
            let path = CGMutablePath()
            path.addArc(center: wheel,radius: 414,startAngle: a-0.21,endAngle: a+0.21,clockwise: false)
            path.addArc(center: wheel,radius: 300,startAngle: a+0.21,endAngle: a-0.21,clockwise: true)
            path.closeSubpath()
            ctx.saveGState();ctx.addPath(path);ctx.clip()
            gradient(ctx,CGRect(x: 0,y: 0,width: 900,height: 480),colors: [i%3 == 0 ? paint : CGColor(red:0.20,green:0.25,blue:0.34,alpha:1),paper,recess])
            if let sectorCol {
                ctx.setFillColor(sectorCol.copy(alpha: 0.24)!)
                ctx.fill(CGRect(x: 0,y: 0,width: 900,height: 480))
            }
            ctx.restoreGState()
            ctx.setStrokeColor(sectorCol ?? edge);ctx.setLineWidth(lit ? 2.0 : 0.8);ctx.addPath(path);ctx.strokePath()
            for r in [310.0,405] {
                for delta in [-0.17,0.17] { screw(ctx,wheel.x+cos(a+delta)*r,wheel.y+sin(a+delta)*r,2.2) }
            }
            let p = CGPoint(x: wheel.x+cos(a)*350,y: wheel.y+sin(a)*350)
            ctx.saveGState();ctx.translateBy(x: p.x,y: p.y)
            // Tangential inscriptions are engraved into the moving sectors.
            ctx.rotate(by: a + (cos(a) > 0 ? .pi/2 : -.pi/2))
            text(ctx,title,-26,-11,17,sectorCol != nil ? hotWhite : ink)
            for j in 0..<11 { line(ctx,CGFloat(-27+j*5),15,CGFloat(-27+j*5),j%5 == 0 ? 28 : 23,sectorCol ?? edge,0.7) }
            ctx.restoreGState()
        }
        ctx.saveGState();ctx.translateBy(x: wheel.x,y: wheel.y);ctx.rotate(by: base)
        for i in 0..<12 {
            ctx.saveGState();ctx.rotate(by: Double(i) * .pi/6)
            bevel(ctx,CGRect(x: 120,y: -9,width: 115,height: 18),radius: 2)
            fill(ctx,CGRect(x: 159,y: -3,width: 55,height: 6),radius: 1,color: edge.copy(alpha: 0.45)!)
            screw(ctx,224,0,3);ctx.restoreGState()
        }
        ctx.restoreGState()
        circle(ctx,wheel,150,paper);ring(ctx,wheel,149,(state.phase == .erupting ? amber : color(for: state.lastPulseKind)).copy(alpha: 0.78)!,2.2)
        ring(ctx,wheel,460,blue.copy(alpha: state.phase == .erupting ? 0.55 : 0.30)!,1.5)
        ring(ctx,wheel,296,coral.copy(alpha: state.phase == .erupting ? 0.55 : 0.28)!,1.4)
        ring(ctx,wheel,139,CGColor(gray: 0.78,alpha: 0.40),2);ring(ctx,wheel,130,edge.copy(alpha: 0.6)!,1)
        for i in 0..<12 {
            let a = Double(i) * .pi/6
            screw(ctx,wheel.x+cos(a)*143,wheel.y+sin(a)*143,3.2)
        }
        for i in 0..<20 {
            let a = -.pi/2+Double(i) * .pi/10
            let lit = i < state.energy && state.phase != .erupting && state.phase != .cooling || state.phase == .erupting
            let srcKind = i < state.energySources.count ? state.energySources[i] : state.lastPulseKind
            let tickColor = state.phase == .erupting ? (i % 2 == 0 ? amber : coral) : color(for: srcKind)
            line(ctx,wheel.x+cos(a)*114,wheel.y+sin(a)*114,
                 wheel.x+cos(a)*126,wheel.y+sin(a)*126,lit ? tickColor : edge.copy(alpha: 0.38)!,3.4)
        }
        circle(ctx,wheel,102,edge);circle(ctx,CGPoint(x: wheel.x-1,y: wheel.y-1),99,paper)
        ring(ctx,wheel,92,edge.copy(alpha: 0.65)!,1)
        cyberPlate(ctx,CGRect(x: 396,y: 210,width: 88,height: 27),
                   text: state.phase == .erupting ? "OVERDRIVE" : state.phase.rawValue,
                   size: 12.5, accent: state.phase == .erupting || state.phase == .critical ? amber : blue)
        let value = state.phase == .erupting || state.phase == .cooling ? 0 : state.energy
        text(ctx,String(format:"%02d / 20",value),405,247,17,ink)
        text(ctx,"能量",424,277,11,muted)
        if state.phases.values.contains(.failed) { circle(ctx,CGPoint(x: 440,y: 193),3,coral) }
        else if state.phases.values.contains(.waiting) { text(ctx,"Ⅱ",434,183,13,muted) }
        // 000° Laser Indexing Caliper on Wheel Right Edge
        bevel(ctx, CGRect(x: 880, y: 210, width: 44, height: 70), radius: 2)
        fill(ctx, CGRect(x: 885, y: 217, width: 26, height: 56), radius: 1, color: recess)
        for y in stride(from: 222, through: 268, by: 6) {
            line(ctx, 887, CGFloat(y), y % 12 == 0 ? 901 : 895, CGFloat(y), blue.copy(alpha: 0.75)!, 1)
        }
        circle(ctx, CGPoint(x: 903, y: 240), 5.2, state.phase == .erupting ? coral : blue)
        line(ctx, 864, 240, 920, 240, state.phase == .erupting ? hotWhite : blue, 1.8)
    }

    static let driveCenters = (CGPoint(x: 978,y: 326),CGPoint(x: 1058,y: 326),CGPoint(x: 1130,y: 326))
    static let driveRadii = (48.0,32.0,40.0)

    /// Common module: 24/16/20 teeth. A 23px eccentric drives a 110px rod on the horizontal guide.
    static func transmission(at angle: Double) -> (angles: (Double,Double,Double), pin: CGPoint, slider: CGPoint) {
        let output = angle * driveRadii.0 / driveRadii.2
        let pin = CGPoint(x: driveCenters.2.x + 23*cos(output),y: driveCenters.2.y + 23*sin(output))
        let slider = CGPoint(x: pin.x + sqrt(110*110 - pow(pin.y-driveCenters.2.y,2)),y: driveCenters.2.y)
        return ((angle,-angle * driveRadii.0 / driveRadii.1 + .pi/16,output),pin,slider)
    }

    private func drawTransmission(_ ctx: CGContext, angle: Double) {
        let pose = Self.transmission(at: angle)
        line(ctx,907,326,978,326,edge,12)
        line(ctx,909,323,978,323,ink.copy(alpha: 0.3)!,2)
        for x: CGFloat in [916,929] { bevel(ctx,CGRect(x: x,y: 315,width: 8,height: 22),radius: 1) }
        drawGear(ctx,center: Self.driveCenters.0,radius: Self.driveRadii.0,teeth: 24,angle: pose.angles.0)
        drawGear(ctx,center: Self.driveCenters.1,radius: Self.driveRadii.1,teeth: 16,angle: pose.angles.1)
        drawGear(ctx,center: Self.driveCenters.2,radius: Self.driveRadii.2,teeth: 20,angle: pose.angles.2)
        // The rigid rod eyes share exactly the eccentric pin and slider coordinates.
        line(ctx,pose.pin.x+2,pose.pin.y+3,pose.slider.x+2,pose.slider.y+3,CGColor(gray: 0,alpha: 0.7),10)
        line(ctx,pose.pin.x,pose.pin.y,pose.slider.x,pose.slider.y,edge,8)
        line(ctx,pose.pin.x,pose.pin.y-2,pose.slider.x,pose.slider.y-2,ink.copy(alpha: 0.45)!,1.5)
        line(ctx,pose.slider.x,326,1290,326,edge,6)
        bevel(ctx,CGRect(x: pose.slider.x-13,y: 313,width: 26,height: 26),radius: 2)
        for point in [pose.pin,pose.slider] {
            circle(ctx,point,6,edge);circle(ctx,point,4,recess);screw(ctx,point.x,point.y,2.5)
        }
    }

    private func drawGear(_ ctx: CGContext, center: CGPoint, radius: Double, teeth: Int, angle: Double) {
        let path = CGMutablePath(), pitch = .pi*2/Double(teeth)
        for tooth in 0..<teeth {
            for (j,pair) in [(-0.5,radius-4),(-0.30,radius-4),(-0.23,radius+3.5),(0.23,radius+3.5),(0.30,radius-4),(0.5,radius-4)].enumerated() {
                let a = angle + (Double(tooth)+pair.0)*pitch
                let point = CGPoint(x: center.x+cos(a)*pair.1,y: center.y+sin(a)*pair.1)
                if tooth == 0 && j == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
        path.closeSubpath();ctx.saveGState();ctx.addPath(path);ctx.clip()
        gradient(ctx,CGRect(x: center.x-radius-4,y: center.y-radius-4,width: radius*2+8,height: radius*2+8),
                 colors: [CGColor(red: 0.47,green: 0.45,blue: 0.35,alpha: 1),paper,recess])
        ctx.restoreGState();ctx.addPath(path);ctx.setStrokeColor(edge);ctx.setLineWidth(1);ctx.strokePath()
        ring(ctx,center,radius-8,ink.copy(alpha: 0.32)!,0.8)
        ring(ctx,center,radius-11,recess,1.5)
        for i in 0..<6 {
            let a = angle + Double(i) * .pi/3
            let point = CGPoint(x: center.x+cos(a)*(radius-18),y: center.y+sin(a)*(radius-18))
            circle(ctx,point,4.6,recess);ring(ctx,point,4.6,edge.copy(alpha: 0.7)!,0.7)
        }
        circle(ctx,center,12,edge);circle(ctx,center,10,recess)
        ring(ctx,center,8,muted,1);screw(ctx,center.x,center.y,3)
    }

    private func drawConduits(_ ctx: CGContext, pressure: Double, release: Bool) {
        let opacity = release ? 0.85 : pressure * 0.70
        guard opacity > 0 else { return }
        let color = (release ? amber : blue).copy(alpha: opacity)!
        for points in [[CGPoint(x: 904,y: 240),CGPoint(x: 960,y: 240),CGPoint(x: 960,y: 164),CGPoint(x: 1034,y: 164)],
                       [CGPoint(x: 1146,y: 164),CGPoint(x: 1164,y: 164),CGPoint(x: 1164,y: 206),CGPoint(x: 1272,y: 206)],
                       [CGPoint(x: 1830,y: 58),CGPoint(x: 1830,y: 38),CGPoint(x: 1090,y: 38),CGPoint(x: 1090,y: 101)]] {
            ctx.setStrokeColor(color);ctx.setLineWidth(2.2);ctx.addLines(between: points);ctx.strokePath()
        }
        if release {
            for k in 0..<8 {
                let px = CGFloat(1120 + k * 82)
                line(ctx, px, 38, px + 20, 38, hotWhite, 2.8)
            }
        }
    }

    private func drawGovernor(_ ctx: CGContext, angle: Double, pressure: Double, release: Bool) {
        line(ctx, 978, 150, 978, 274, edge, 7)
        line(ctx, 978, 150, 978, 274, blue.copy(alpha: 0.42)!, 1.4)
        bevel(ctx, CGRect(x: 934, y: 52, width: 88, height: 96), radius: 3)
        fill(ctx, CGRect(x: 941, y: 59, width: 74, height: 82), radius: 2, color: recess)
        let govC = CGPoint(x: 978, y: 101)
        drawGear(ctx, center: govC, radius: 24, teeth: 16, angle: angle * 1.4)
        ring(ctx, govC, 16, (release ? coral : blue).copy(alpha: 0.65)!, 1.2)
        let spread: CGFloat = release ? 24 : CGFloat(12 + pressure * 10)
        let ballY: CGFloat = release ? 93 : CGFloat(106 - pressure * 10)
        for dir: CGFloat in [-1, 1] {
            let bx = govC.x + dir * spread
            line(ctx, govC.x, 68, bx, ballY, edge, 2.5)
            line(ctx, govC.x, ballY + 22, bx, ballY, muted, 2.0)
            circle(ctx, CGPoint(x: bx, y: ballY), 7, release ? amber : blue)
            circle(ctx, CGPoint(x: bx, y: ballY), 3, hotWhite)
        }
        cyberPlate(ctx, CGRect(x: 938, y: 34, width: 80, height: 18), text: "MAG-GOV", size: 9.5, accent: blue)
    }

    private func drawJetTurbineAssembly(_ ctx: CGContext, motion: AgentStageMotion, pressure: Double,
                                        release: Bool, reducedMotion: Bool) {
        bevel(ctx, CGRect(x: 1500, y: 44, width: 364, height: 100), radius: 4)
        fill(ctx, CGRect(x: 1508, y: 51, width: 348, height: 86), radius: 2, color: recess)
        stroke(ctx, CGRect(x: 1508, y: 51, width: 348, height: 86), radius: 2,
               color: (release ? amber : blue).copy(alpha: 0.55)!, width: 1.2)
        let funnel = CGMutablePath()
        funnel.move(to: CGPoint(x: 1482, y: 94))
        funnel.addLine(to: CGPoint(x: 1582, y: 68))
        funnel.addLine(to: CGPoint(x: 1582, y: 126))
        funnel.addLine(to: CGPoint(x: 1482, y: 136))
        funnel.closeSubpath()
        ctx.saveGState(); ctx.addPath(funnel); ctx.clip()
        gradient(ctx, CGRect(x: 1482, y: 68, width: 100, height: 68),
                 colors: [recess, (release ? amber : blue).copy(alpha: 0.30)!, recess])
        ctx.restoreGState()
        ctx.setStrokeColor(release ? amber : blue); ctx.setLineWidth(2.0); ctx.addPath(funnel); ctx.strokePath()
        for v in 0..<3 {
            let y0 = CGFloat(102 + v * 11)
            line(ctx, 1494, y0, 1572, y0 - 15, release ? hotWhite : blue, 2.6)
        }
        let turbC = CGPoint(x: 1648, y: 94)
        circle(ctx, turbC, 42, recess)
        ring(ctx, turbC, 40, release ? amber : blue, 2.8)
        ring(ctx, turbC, 34, coral.copy(alpha: 0.55)!, 1.2)
        for b in 0..<18 {
            let a = motion.turbineAngle + Double(b) * .pi * 2 / 18
            let p1 = CGPoint(x: turbC.x + cos(a) * 14, y: turbC.y + sin(a) * 14)
            let p2 = CGPoint(x: turbC.x + cos(a + 0.28) * 37, y: turbC.y + sin(a + 0.28) * 37)
            let hot = release && (b % 2 == 0 || (7...10).contains(b))
            line(ctx, p1.x, p1.y, p2.x, p2.y, hot ? hotWhite : (release ? amber : blue), hot ? 2.6 : 1.8)
        }
        drawGear(ctx, center: turbC, radius: 16, teeth: 10, angle: -motion.turbineAngle * 1.2)
        bevel(ctx, CGRect(x: 1708, y: 50, width: 8, height: 88), radius: 1)
        let activeBars = release ? 10 : max(2, Int(pressure * 9))
        for k in 0..<10 {
            let bx = CGFloat(1724 + k * 12)
            let lit = k < activeBars
            let barCol = k >= 7 ? coral : (k >= 4 ? amber : blue)
            fill(ctx, CGRect(x: bx, y: 98, width: 8, height: 28), radius: 1,
                 color: lit ? barCol : edge.copy(alpha: 0.22)!)
        }
        fill(ctx, CGRect(x: 1724, y: 60, width: 120, height: 30), radius: 2, color: recess)
        stroke(ctx, CGRect(x: 1724, y: 60, width: 120, height: 30), radius: 2, color: release ? coral : blue, width: 1.2)
        let rpmLabel = String(format: "%@ %04d RPM", release ? "TURBO" : "DRIVE", motion.turbineRPM)
        Draw.centeredText(ctx, rpmLabel, cx: 1784, y: 69, font: .monospacedSystemFont(ofSize: 11, weight: .bold),
                          color: release ? hotWhite : blue)
        cyberPlate(ctx, CGRect(x: 1502, y: 32, width: 92, height: 18), text: "VECTOR INTAKE", size: 9, accent: blue)
        cyberPlate(ctx, CGRect(x: 1604, y: 32, width: 96, height: 18), text: "JET TURBINE", size: 9, accent: release ? amber : blue)
        cyberPlate(ctx, CGRect(x: 1732, y: 32, width: 112, height: 18),
                   text: release ? "REEL OVERDRIVE!" : "BOOST DYNAMO", size: 9, accent: release ? coral : blue)
    }

    private func drawReservoir(_ ctx: CGContext, time: Double, reducedMotion: Bool) {
        let c = CGPoint(x: 1090,y: 164)
        let topKind = state.energySources.last ?? state.lastPulseKind
        let topColor = state.phase == .erupting ? amber : color(for: topKind)
        circle(ctx,CGPoint(x: c.x+2,y: c.y+3),64,CGColor(gray: 0,alpha: 0.55))
        circle(ctx,c,63,edge);circle(ctx,c,60,paper)
        ctx.saveGState();ctx.addEllipse(in: CGRect(x: 1035,y: 109,width: 110,height: 110));ctx.clip()
        gradient(ctx,CGRect(x: 1035,y: 109,width: 110,height: 110),colors: [CGColor(red: 0.08,green: 0.11,blue: 0.16,alpha: 1),recess])
        // Tri-color stratified agent fluid: Gemini (Magenta), Codex (Cyan), Claude (Orange)
        let totalH = state.fill * 105
        let level = 218 - totalH + (reducedMotion ? 0 : sin(time*6.5)*1.4)
        let sources = state.energySources
        if !sources.isEmpty && totalH > 1 {
            let gCount = Double(sources.filter { $0 == .gemini }.count)
            let xCount = Double(sources.filter { $0 == .codex }.count)
            let cCount = Double(sources.filter { $0 == .claude }.count)
            let sum = max(1, gCount + xCount + cCount)
            var curY = 219.0
            for (cnt, col) in [(cCount, claudeOrange), (xCount, blue), (gCount, coral)] where cnt > 0 {
                let h = totalH * (cnt / sum)
                let nextY = max(level, curY - h)
                gradient(ctx, CGRect(x: 1035, y: nextY, width: 110, height: curY - nextY + 1),
                         colors: [col.copy(alpha: 0.72)!, col.copy(alpha: 0.38)!])
                line(ctx, 1035, nextY, 1145, nextY, col.copy(alpha: 0.90)!, 1.2)
                curY = nextY
            }
            // Rising plasma bubbles inside the multi-agent fluid
            if !reducedMotion {
                for b in 0..<8 {
                    let u = ((time * (0.8 + Double(b % 3) * 0.35) + Double(b) * 0.21)
                        .truncatingRemainder(dividingBy: 1.0))
                    let by = 216 - u * totalH
                    let bx = 1052 + Double((b * 17) % 76) + sin(time * 5 + Double(b)) * 3
                    let bCol = color(for: sources[b % sources.count])
                    circle(ctx, CGPoint(x: bx, y: by), 1.8 + CGFloat(b % 2), bCol.copy(alpha: 0.85)!)
                }
            }
        } else {
            gradient(ctx,CGRect(x: 1035,y: level,width: 110,height: 221-level),colors: [topColor.copy(alpha: 0.58)!,topColor.copy(alpha: 0.24)!])
        }
        line(ctx,1035,level,1145,level,hotWhite.copy(alpha: 0.85)!,1.4)
        line(ctx,1054,121,1054,201,CGColor(gray: 1,alpha: 0.35),2)
        for j in 0..<20 { line(ctx,1127,CGFloat(215-j*5),j%5 == 0 ? 1138 : 1133,CGFloat(215-j*5),ink.copy(alpha: 0.6)!,0.8) }
        ctx.restoreGState();ring(ctx,c,55,edge,1);ring(ctx,c,58,topColor.copy(alpha: 0.55)!,1.2)
        for i in 0..<12 { let a = Double(i) * .pi/6;screw(ctx,c.x+cos(a)*60,c.y+sin(a)*60,2) }
        for x: CGFloat in [1029,1147] { bevel(ctx,CGRect(x: x,y: 157,width: 11,height: 15),radius: 1) }
        // Agent fluid color legend badges above reservoir: GEMINI / CODEX / CLAUDE
        for (idx, item) in [("GEMINI", coral), ("CODEX", blue), ("CLAUDE", claudeOrange)].enumerated() {
            let lx = CGFloat(1032 + idx * 42)
            fill(ctx, CGRect(x: lx, y: 84, width: 38, height: 13), radius: 2, color: recess)
            stroke(ctx, CGRect(x: lx, y: 84, width: 38, height: 13), radius: 2, color: item.1.copy(alpha: 0.8)!, width: 0.9)
            Draw.centeredText(ctx, item.0, cx: Int(lx + 19), y: 86,
                              font: .monospacedSystemFont(ofSize: 7.5, weight: .bold), color: item.1)
        }
        let cone = CGMutablePath()
        cone.move(to: CGPoint(x: 989,y: 224));cone.addLine(to: CGPoint(x: 1011,y: 224))
        cone.addLine(to: CGPoint(x: 1026,y: 269));cone.addLine(to: CGPoint(x: 974,y: 269));cone.closeSubpath()
        ctx.saveGState();ctx.addPath(cone);ctx.clip()
        gradient(ctx,CGRect(x: 974,y: 224,width: 52,height: 45),colors: [recess,topColor.copy(alpha: 0.48)!])
        line(ctx,986,238,981,263,ink.copy(alpha: 0.3)!,1.5)
        ctx.restoreGState();ctx.addPath(cone);ctx.setStrokeColor(edge);ctx.setLineWidth(1);ctx.strokePath()
        bevel(ctx,CGRect(x: 984,y: 218,width: 32,height: 6),radius: 1)
    }

    private func drawCyberSteamAndSparks(_ ctx: CGContext, time: Double, working: Bool,
                                         pressure: Double, release: Bool) {
        let intensity = release ? 1.0 : (working ? max(0.38, pressure) : 0.18)
        let ventPoints: [(CGPoint, CGPoint, CGColor)] = [
            (CGPoint(x: 1322, y: 92),  CGPoint(x: -10, y: -38), blue),         // Valve top cooling stack
            (CGPoint(x: 1090, y: 100), CGPoint(x: -14, y: -30), coral),        // Reservoir top pressure relief
            (CGPoint(x: 1858, y: 235), CGPoint(x:  28, y: -24), blue),         // Cabinet right louver vents
            (CGPoint(x: 1236, y: 302), CGPoint(x:  -8, y: -34), claudeOrange)  // Piston cylinder exhaust
        ]
        for (vIdx, vent) in ventPoints.enumerated() {
            for p in 0..<5 {
                let phase = (time * (0.65 + Double(p) * 0.14) + Double(vIdx) * 0.37 + Double(p) * 0.2)
                    .truncatingRemainder(dividingBy: 1.0)
                let px = vent.0.x + vent.1.x * phase + sin(time * 4 + Double(p * 3)) * 5 * phase
                let py = vent.0.y + vent.1.y * phase
                let radius = CGFloat(3.5 + phase * 12.0)
                let alpha = (1 - phase) * 0.24 * intensity
                circle(ctx, CGPoint(x: px, y: py), radius, vent.2.copy(alpha: alpha)!)
                circle(ctx, CGPoint(x: px + 1, y: py - 1), radius * 0.55, ink.copy(alpha: alpha * 0.7)!)
            }
        }
        // Ambient welding / gear mesh sparks when agents are actively working
        if working || release {
            let sparkOrigins = [
                CGPoint(x: 904, y: 240),  // 000° Wheel caliper contact
                CGPoint(x: 1018, y: 326), // Gear 0-1 mesh
                CGPoint(x: 1094, y: 326), // Gear 1-2 mesh
                CGPoint(x: 1648, y: 204)  // Vertical shaft bevel gear clutch
            ]
            for (sIdx, origin) in sparkOrigins.enumerated() {
                for k in 0..<3 {
                    let u = (time * (3.2 + Double(k) * 0.7) + Double(sIdx) * 0.41 + Double(k) * 0.33)
                        .truncatingRemainder(dividingBy: 1.0)
                    guard u < 0.55 else { continue }
                    let ang = -1.8 + Double((sIdx * 5 + k * 7) % 11) * 0.22
                    let dist = u * 36.0
                    let x1 = origin.x + cos(ang) * dist * 0.6
                    let y1 = origin.y + sin(ang) * dist * 0.6 + u * u * 18
                    let x2 = origin.x + cos(ang) * dist
                    let y2 = origin.y + sin(ang) * dist + u * u * 24
                    let sCol = (sIdx + k) % 3 == 0 ? coral : ((sIdx + k) % 3 == 1 ? blue : amber)
                    line(ctx, x1, y1, x2, y2, sCol.copy(alpha: (1 - u / 0.55) * 0.9)!, 1.5)
                }
            }
        }
    }

    private func drawGauge(_ ctx: CGContext, pressure: Double) {
        let c = CGPoint(x: 1219,y: 207)
        circle(ctx,CGPoint(x: c.x+2,y: c.y+3),44,CGColor(gray: 0,alpha: 0.65))
        circle(ctx,c,43,edge);circle(ctx,c,40,paper);ring(ctx,c,37,CGColor(gray: 1,alpha: 0.9),1)
        for i in 0...40 {
            let a = 2.35+Double(i)/40*4.70, r = i%5 == 0 ? 28.0 : 31
            line(ctx,c.x+cos(a)*r,c.y+sin(a)*r,c.x+cos(a)*35,c.y+sin(a)*35,i>=32 ? amber : muted,i%5 == 0 ? 1 : 0.6)
        }
        for i in 0...4 {
            let a = 2.35+Double(i)/4*4.70
            text(ctx,String(i*5),Int(c.x+cos(a)*22)-4,Int(c.y+sin(a)*22)-4,8,muted)
        }
        let a = 2.35+pressure*4.70
        line(ctx,c.x-cos(a)*9,c.y-sin(a)*9,c.x+cos(a)*32,c.y+sin(a)*32,state.phase == .critical ? amber : blue,1.6)
        ring(ctx,c,41,blue.copy(alpha: pressure*0.7)!,1);
        circle(ctx,c,3,edge);circle(ctx,CGPoint(x: c.x-1,y: c.y-1),1.5,paper)
        text(ctx,"能量",1207,225,8,muted)
    }

    private func drawValve(_ ctx: CGContext, pressure: Double, lift: Double, shake: Double, recoil: Double) {
        ctx.saveGState();ctx.translateBy(x: shake,y: recoil-85)
        let body = CGRect(x: 1272,y: 250,width: 100,height: 173)
        bevel(ctx,body,radius: 4)
        for x: CGFloat in [1281,1364] { line(ctx,x,263,x,410,edge.copy(alpha: 0.58)!,0.8) }
        for y: CGFloat in [260,278,329,409,417] {
            bevel(ctx,CGRect(x: 1268,y: y,width: 108,height: 7),radius: 1)
            for x: CGFloat in [1275,1369] { screw(ctx,x,y+3.5,1.7) }
        }
        for y in stride(from: 386,to: 408,by: 4) { line(ctx,1289,CGFloat(y),1351,CGFloat(y),edge.copy(alpha: 0.6)!,0.6) }
        fill(ctx,CGRect(x: 1290,y: 290,width: 18,height: 54),radius: 1,color: edge)
        fill(ctx,CGRect(x: 1293,y: 293,width: 12,height: 48),radius: 0,color: paper)
        fill(ctx,CGRect(x: 1293,y: 341-pressure*48,width: 12,height: pressure*48),radius: 0,color: blue.copy(alpha: 0.64)!)
        line(ctx,1295,294,1295,339,CGColor(gray: 1,alpha: 0.8),1)
        for j in 0..<9 { line(ctx,1310,CGFloat(341-j*6),1318,CGFloat(341-j*6),edge,0.7) }
        for x: CGFloat in [1294,1350] {
            line(ctx,x,179,x,252,paper,5);line(ctx,x+1,179,x+1,252,edge,1)
        }
        bevel(ctx,CGRect(x: 1288,y: 173,width: 69,height: 10),radius: 1)
        let top = 188 + (state.phase == .critical ? pressure*12 : 0), bottom = 241-lift
        line(ctx,1322,183,1322,249,muted,3)
        ctx.setStrokeColor(state.phase == .critical ? amber.copy(alpha: 0.8)! : edge);ctx.setLineWidth(1.6);ctx.move(to: CGPoint(x: 1322,y: top))
        for i in 0...48 { let u = Double(i)/48;ctx.addLine(to: CGPoint(x: 1322+sin(u * .pi * 16)*17,y: top+(bottom-top)*u)) }
        ctx.strokePath()
        bevel(ctx,CGRect(x: 1279,y: 241-lift,width: 85,height: 10),radius: 1)
        circle(ctx,CGPoint(x: 1346,y: 304),2.7,(state.phase == .critical ? amber : blue).copy(alpha: pressure)!)
        for y in stride(from: 293,to: 325,by: 5) { line(ctx,1330,CGFloat(y),1340,CGFloat(y),recess,2) }
        // Articulated Cyberpunk Vector Thruster Nozzle (cooling coils + hydraulic struts + vector petals)
        let erupting = state.phase == .erupting
        tube(ctx,[CGPoint(x: 1340,y: 262),CGPoint(x: 1352,y: 239),CGPoint(x: 1372,y: 233)],color: muted,width: 14)
        ctx.saveGState();ctx.translateBy(x: 1378,y: 231);ctx.rotate(by: -0.19)
        bevel(ctx,CGRect(x: -36,y: -18,width: 38,height: 36),radius: 3)
        fill(ctx,CGRect(x: -31,y: -13,width: 28,height: 26),radius: 2,color: recess)
        for cx in stride(from: -27,through: -7,by: 5) {
            line(ctx,CGFloat(cx),-11,CGFloat(cx),11,erupting ? amber : blue,2.4)
            line(ctx,CGFloat(cx-1),-11,CGFloat(cx-1),11,hotWhite.copy(alpha: 0.65)!,0.8)
        }
        line(ctx,-34,-21,6,-16,edge,3)
        line(ctx,-34,21,6,16,edge,3)
        circle(ctx,CGPoint(x: -16,y: -19),3,copper)
        circle(ctx,CGPoint(x: -16,y: 19),3,copper)
        let petalOpen: CGFloat = erupting ? 4.0 : 1.0
        for sign: CGFloat in [-1, 1] {
            let petal = CGMutablePath()
            petal.addLines(between: [
                CGPoint(x: -2, y: sign * 14),
                CGPoint(x: 20, y: sign * (10 + petalOpen)),
                CGPoint(x: 18, y: sign * (4 + petalOpen * 0.5)),
                CGPoint(x: -2, y: sign * 5)
            ])
            petal.closeSubpath()
            ctx.setFillColor(paper); ctx.addPath(petal); ctx.fillPath()
            ctx.setStrokeColor(erupting ? amber : blue); ctx.setLineWidth(1.3); ctx.addPath(petal); ctx.strokePath()
        }
        fill(ctx,CGRect(x: -4,y: -16,width: 5,height: 32),radius: 1,color: copper)
        circle(ctx,CGPoint(x: 2,y: 0),erupting ? 5.5 : 3.5,erupting ? hotWhite : blue)
        ctx.restoreGState();ctx.restoreGState()
    }

    private func inletPoint(_ progress: Double) -> CGPoint {
        let distance = progress * 210
        if distance < 60 { return CGPoint(x: 900+distance,y: 240) }
        if distance < 136 { return CGPoint(x: 960,y: 240-(distance-60)) }
        return CGPoint(x: 960+distance-136,y: 164)
    }

    static func nozzlePosition(shake: Double, recoil: Double) -> CGPoint {
        CGPoint(x: 1378+shake,y: 146+recoil)
    }

    /// Fixed 18 jet filaments + 90 short sparks; no particle storage or idle emissions.
    static func jetFilament(index: Int, age: Double, nozzle: CGPoint = CGPoint(x: 1378,y: 146)) -> (start: CGPoint, end: CGPoint, width: CGFloat, alpha: Double)? {
        guard age.isFinite, age > 0, age < 3, (0..<108).contains(index) else { return nil }
        let envelope = min(1,age/0.12) * min(1,max(0,(2.7-age)/1.2))
        guard envelope > 0 else { return nil }
        if index < 18 {
            let angle = -0.19 + Double(index-9)*0.004 + sin(age*19+Double(index))*0.006
            let length = (447+Double((index*17)%68)) * (0.18+0.82*envelope)
            let start = CGPoint(x: nozzle.x,y: nozzle.y+Double(index-9)*0.22)
            return (start,CGPoint(x: start.x+cos(angle)*length,y: start.y+sin(angle)*length),
                    index == 0 ? 1.8 : 0.55+Double(index%3)*0.25,envelope * (index == 0 ? 1 : 0.48))
        }
        let i = index-18
        let birth = Double(i%30)*0.045, life = 0.38+Double((i*13)%34)*0.013
        let local = age-birth
        guard local >= 0, local < life else { return nil }
        let origin: CGPoint
        if i%5 == 0 {
            origin = CGPoint(x: 911,y: 120+Double((i*31)%230))
        } else if i%7 == 0 {
            origin = CGPoint(x: 1280+Double((i*11)%80),y: 205+Double((i*17)%160))
        } else {
            let along = Double((i*37)%390)
            origin = CGPoint(x: nozzle.x+2+along*0.955,y: nozzle.y-along*0.189)
        }
        let angle = i%5 == 0 ? -0.9+Double((i*7)%18)*0.1 : -1.35+Double((i*11)%29)*0.095
        let speed = min(115+Double((i*19)%130),
                        (1900-origin.x)/max(0.1,cos(angle))/life,
                        (origin.y-22)/max(0.1,-sin(angle))/life,
                        (436-origin.y)/max(0.1,sin(angle))/life)
        let head = CGPoint(x: origin.x+cos(angle)*speed*local,y: origin.y+sin(angle)*speed*local+25*local*local)
        let trail = 0.065+Double(i%5)*0.012
        let previous = max(0,local-trail)
        let tail = CGPoint(x: origin.x+cos(angle)*speed*previous,y: origin.y+sin(angle)*speed*previous+25*previous*previous)
        let alpha = min(1,local/0.04) * pow(1-local/life,0.4) * envelope
        return (tail,head,0.90+Double(i%3)*0.22,alpha)
    }

    private func drawEruption(_ ctx: CGContext, at time: Double, nozzle: CGPoint) {
        ctx.saveGState();ctx.setLineCap(.round)
        let impact = CGPoint(x: 1648, y: 94)
        // Clip the main jet filaments at x <= 1656 so the supersonic beam terminates inside the Jet Turbine
        // rather than piercing out the right side of the turbine housing.
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: 0, width: 1656, height: 480))
        if let core = Self.jetFilament(index: 0, age: time, nozzle: nozzle) {
            line(ctx, nozzle.x, nozzle.y, impact.x, impact.y, coral.copy(alpha: core.alpha * 0.28)!, 16)
            line(ctx, nozzle.x, nozzle.y, impact.x, impact.y, blue.copy(alpha: core.alpha * 0.45)!, 9)
            line(ctx, nozzle.x, nozzle.y, impact.x, impact.y, amber.copy(alpha: core.alpha * 0.85)!, 4.2)
            // Supersonic Mach shock diamonds along the plasma jet plume
            for d in 1...5 {
                let u = CGFloat(d) * 0.16
                let dx = nozzle.x + (impact.x - nozzle.x) * u
                let dy = nozzle.y + (impact.y - nozzle.y) * u
                circle(ctx, CGPoint(x: dx, y: dy), 4.5, blue.copy(alpha: core.alpha * 0.65)!)
                circle(ctx, CGPoint(x: dx, y: dy), 2.3, hotWhite.copy(alpha: core.alpha)!)
            }
        }
        for i in 0..<18 {
            guard let ray = Self.jetFilament(index: i, age: time, nozzle: nozzle) else { continue }
            let color = i == 7 ? blue : i == 13 ? coral : amber
            line(ctx, ray.start.x, ray.start.y, ray.end.x, ray.end.y, color.copy(alpha: ray.alpha)!, ray.width)
            if i == 0 {
                line(ctx, ray.start.x, ray.start.y, ray.end.x, ray.end.y, hotWhite.copy(alpha: ray.alpha)!, 0.9)
            }
        }
        ctx.restoreGState()
        for i in 18..<108 {
            guard let ray = Self.jetFilament(index: i, age: time, nozzle: nozzle) else { continue }
            let color = i % 3 == 0 ? blue : (i % 4 == 0 ? coral : amber)
            line(ctx, ray.start.x, ray.start.y, ray.end.x, ray.end.y, color.copy(alpha: ray.alpha)!, ray.width)
        }
        if let ray = Self.jetFilament(index: 0, age: time, nozzle: nozzle) {
            line(ctx, nozzle.x, nozzle.y, nozzle.x + 32, nozzle.y - 6, amber.copy(alpha: ray.alpha * 0.40)!, 6)
            line(ctx, nozzle.x, nozzle.y, nozzle.x + 19, nozzle.y - 4, hotWhite.copy(alpha: ray.alpha)!, 2.4)
            // Impact plasma burst on the turbine wheel + energy sparks down the vertical drive shaft
            circle(ctx, impact, 14, amber.copy(alpha: ray.alpha * 0.42)!)
            circle(ctx, impact, 6.5, hotWhite.copy(alpha: ray.alpha)!)
            for (x2, y2, col) in [(1604.0, 56.0, blue), (1692.0, 52.0, amber), (1698.0, 134.0, coral),
                                  (1610.0, 132.0, amber), (1648.0, 206.0, hotWhite)] {
                line(ctx, impact.x, impact.y, x2, y2, col.copy(alpha: ray.alpha * 0.85)!, 1.8)
            }
        }
        ctx.restoreGState()
    }

    private func tube(_ ctx: CGContext, _ points: [CGPoint], color: CGColor, width: CGFloat) {
        let path = CGMutablePath();path.addLines(between: points)
        ctx.saveGState();ctx.setLineCap(.round);ctx.setLineJoin(.round)
        ctx.setStrokeColor(CGColor(gray: 0,alpha: 0.6));ctx.setLineWidth(width+5)
        ctx.saveGState();ctx.translateBy(x: 2,y: 3);ctx.addPath(path);ctx.strokePath();ctx.restoreGState()
        ctx.setStrokeColor(edge);ctx.setLineWidth(width+2);ctx.addPath(path);ctx.strokePath()
        ctx.setStrokeColor(paper);ctx.setLineWidth(width);ctx.addPath(path);ctx.strokePath()
        ctx.setStrokeColor(color.copy(alpha: 0.42)!);ctx.setLineWidth(width-4);ctx.addPath(path);ctx.strokePath()
        ctx.saveGState();ctx.translateBy(x: -1,y: -2);ctx.setStrokeColor(CGColor(gray: 1,alpha: 0.25));ctx.setLineWidth(1)
        ctx.addPath(path);ctx.strokePath();ctx.restoreGState();ctx.restoreGState()
    }

    private func bevel(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat) {
        let path = CGPath(roundedRect: rect,cornerWidth: radius,cornerHeight: radius,transform: nil)
        ctx.saveGState();ctx.setShadow(offset: CGSize(width: 2,height: -3),blur: 4,color: CGColor(gray: 0,alpha: 0.65))
        ctx.setFillColor(paper);ctx.addPath(path);ctx.fillPath();ctx.restoreGState()
        ctx.saveGState();ctx.addPath(path);ctx.clip()
        gradient(ctx,rect,colors: [CGColor(red: 0.36,green: 0.37,blue: 0.35,alpha: 1),paper,
                                 CGColor(red: 0.10,green: 0.10,blue: 0.083,alpha: 1)])
        ctx.restoreGState();stroke(ctx,rect,radius: radius,color: edge.copy(alpha: 0.8)!,width: 0.8)
        stroke(ctx,rect.insetBy(dx: 1.6,dy: 1.6),radius: max(0,radius-1.6),color: CGColor(gray: 1,alpha: 0.20),width: 1)
    }
    private func plate(_ ctx: CGContext, _ rect: CGRect, text value: String, size: CGFloat) {
        fill(ctx,rect,radius: 3,color: recess)
        stroke(ctx,rect,radius: 3,color: edge,width: 0.8)
        line(ctx,rect.minX+2,rect.maxY-1,rect.maxX-2,rect.maxY-1,CGColor(gray: 1,alpha: 0.9),1)
        Draw.centeredText(ctx,value,cx: Int(rect.midX),y: Int(rect.midY-size*0.6),
                          font: .monospacedSystemFont(ofSize: size,weight: .medium),color: ink)
    }
    private func cyberPlate(_ ctx: CGContext, _ rect: CGRect, text value: String, size: CGFloat, accent: CGColor) {
        fill(ctx, rect, radius: 2, color: recess)
        stroke(ctx, rect, radius: 2, color: accent.copy(alpha: 0.85)!, width: 1.1)
        let b: CGFloat = 4
        line(ctx, rect.minX, rect.minY + b, rect.minX, rect.minY, accent, 1.8)
        line(ctx, rect.minX, rect.minY, rect.minX + b, rect.minY, accent, 1.8)
        line(ctx, rect.maxX - b, rect.maxY, rect.maxX, rect.maxY, accent, 1.8)
        line(ctx, rect.maxX, rect.maxY - b, rect.maxX, rect.maxY, accent, 1.8)
        Draw.centeredText(ctx, value, cx: Int(rect.midX), y: Int(rect.midY - size * 0.6),
                          font: .monospacedSystemFont(ofSize: size, weight: .bold), color: accent)
    }
    private func screw(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
        circle(ctx,CGPoint(x: x+0.8,y: y+1),radius,edge.copy(alpha: 0.5)!)
        circle(ctx,CGPoint(x: x,y: y),radius,paper);ring(ctx,CGPoint(x: x,y: y),radius,edge,0.7)
        line(ctx,x-radius*0.5,y+radius*0.35,x+radius*0.5,y-radius*0.35,muted,0.7)
    }
    private func gradient(_ ctx: CGContext, _ rect: CGRect, colors: [CGColor]) {
        guard rect.height > 0,let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),colors: colors as CFArray,locations: nil) else { return }
        ctx.saveGState();ctx.clip(to: rect)
        ctx.drawLinearGradient(g,start: CGPoint(x: rect.minX,y: rect.minY),end: CGPoint(x: rect.maxX,y: rect.maxY),options: [.drawsBeforeStartLocation,.drawsAfterEndLocation]);ctx.restoreGState()
    }
    private func fill(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, color: CGColor) {
        ctx.setFillColor(color);ctx.addPath(CGPath(roundedRect: rect,cornerWidth: radius,cornerHeight: radius,transform: nil));ctx.fillPath()
    }
    private func stroke(_ ctx: CGContext, _ rect: CGRect, radius: CGFloat, color: CGColor, width: CGFloat) {
        ctx.setStrokeColor(color);ctx.setLineWidth(width);ctx.addPath(CGPath(roundedRect: rect,cornerWidth: radius,cornerHeight: radius,transform: nil));ctx.strokePath()
    }
    private func ellipse(_ ctx: CGContext, _ rect: CGRect, _ color: CGColor) { ctx.setFillColor(color);ctx.fillEllipse(in: rect) }
    private func circle(_ ctx: CGContext, _ p: CGPoint, _ radius: CGFloat, _ color: CGColor) {
        ellipse(ctx,CGRect(x: p.x-radius,y: p.y-radius,width: radius*2,height: radius*2),color)
    }
    private func ring(_ ctx: CGContext, _ p: CGPoint, _ radius: CGFloat, _ color: CGColor, _ width: CGFloat) {
        ctx.setStrokeColor(color);ctx.setLineWidth(width);ctx.strokeEllipse(in: CGRect(x: p.x-radius,y: p.y-radius,width: radius*2,height: radius*2))
    }
    private func line(_ ctx: CGContext, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ color: CGColor, _ width: CGFloat) {
        Draw.line(ctx,from: CGPoint(x: x1,y: y1),to: CGPoint(x: x2,y: y2),color: color,width: width)
    }
    private func text(_ ctx: CGContext, _ value: String, _ x: Int, _ y: Int, _ size: CGFloat, _ color: CGColor) {
        Draw.text(ctx,value,x: x,y: y,font: .monospacedSystemFont(ofSize: size,weight: .medium),color: color)
    }

}
