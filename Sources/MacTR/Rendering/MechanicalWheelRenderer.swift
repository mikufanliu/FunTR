import AppKit
import CoreGraphics

/// Original precision wheel and pressure-release assembly in the LCD's 1920 × 480 space.
final class MechanicalWheelRenderer {
    private var state = AgentStageState()
    private var backdrop: CGImage?
    private var rotor = 0.0
    private let paper = CGColor(red: 0.17, green: 0.195, blue: 0.215, alpha: 1)
    private let ink = CGColor(red: 0.82, green: 0.86, blue: 0.88, alpha: 1)
    private let muted = CGColor(red: 0.53, green: 0.59, blue: 0.62, alpha: 1)
    private let edge = CGColor(red: 0.41, green: 0.47, blue: 0.51, alpha: 1)
    private let amber = CGColor(red: 0.97, green: 0.66, blue: 0.17, alpha: 1)
    private let blue = CGColor(red: 0.12, green: 0.78, blue: 0.88, alpha: 1)
    private let coral = CGColor(red: 0.85, green: 0.39, blue: 0.17, alpha: 1)
    private let recess = CGColor(red: 0.055, green: 0.070, blue: 0.083, alpha: 1)
    private let wheel = CGPoint(x: 440, y: 240)

    func draw(_ ctx: CGContext, entries agents: [AgentEntry], state snapshot: AgentStageState,
              rotor angle: Double, demo: Bool, reducedMotion: Bool) {
        state = snapshot
        rotor = angle
        let t = state.animationTime
        let release = state.phase == .erupting
        let pressure = release ? max(0, 1 - state.phaseTime / AgentStageState.eruptionDuration)
            : state.phase == .cooling ? 0 : Double(state.energy) / Double(AgentStageState.threshold)
        drawBackdrop(ctx)
        drawWheel(ctx, agents: agents, reducedMotion: reducedMotion)
        drawTransmission(ctx, angle: reducedMotion ? 0 : rotor * 10)
        drawConduits(ctx, pressure: pressure)
        drawReservoir(ctx, time: t, reducedMotion: reducedMotion)
        drawGauge(ctx, pressure: pressure)
        let shake = reducedMotion || state.phase != .critical ? 0 : sin(t * 61) * pressure * 0.8
        let lift = release ? (reducedMotion ? 12 : min(1, state.phaseTime * 12) * 14) : 0
        let recoil = release && !reducedMotion ? 4 * exp(-state.phaseTime * 10) : 0
        let nozzle = Self.nozzlePosition(shake: shake, recoil: recoil)
        drawValve(ctx, pressure: pressure, lift: lift, shake: shake, recoil: recoil)
        for at in state.pulseAt.values where !reducedMotion {
            let p = min(1, max(0, (t - at) / 0.32))
            if p < 1 {
                let point = inletPoint(p)
                line(ctx, point.x - 8, point.y, point.x + 2, point.y, blue, 2.2)
            }
        }
        if !reducedMotion && (release || state.phase == .cooling) {
            drawEruption(ctx, at: release ? state.phaseTime : AgentStageState.eruptionDuration + state.phaseTime, nozzle: nozzle)
        }
        if reducedMotion && release {
            line(ctx, nozzle.x, nozzle.y, nozzle.x + 86, nozzle.y - 27, amber, 2)
        }
        plate(ctx, CGRect(x: 1279, y: 352, width: 84, height: 23), text: state.phase.rawValue, size: 12)
        if demo { text(ctx, "DEMO", 1828, 451, 11, muted) }
    }

    private func drawBackdrop(_ ctx: CGContext) {
        if backdrop == nil, let bg = CGContext(data: nil, width: 1920, height: 480, bitsPerComponent: 8,
                                               bytesPerRow: 7680, space: CGColorSpaceCreateDeviceRGB(),
                                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            bg.translateBy(x: 0, y: 480); bg.scaleBy(x: 1, y: -1)
            gradient(bg,CGRect(x: 0,y: 0,width: 1920,height: 480),
                     colors: [CGColor(red: 0.095,green: 0.115,blue: 0.132,alpha: 1),recess])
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
            tube(bg,[CGPoint(x: 900,y: 240),CGPoint(x: 960,y: 240),CGPoint(x: 960,y: 164),CGPoint(x: 1034,y: 164)],color: blue,width: 7)
            tube(bg,[CGPoint(x: 1146,y: 164),CGPoint(x: 1164,y: 164),CGPoint(x: 1164,y: 291),CGPoint(x: 1272,y: 291)],color: blue,width: 7)
            tube(bg,[CGPoint(x: 900,y: 271),CGPoint(x: 944,y: 271),CGPoint(x: 944,y: 247),CGPoint(x: 974,y: 247)],color: blue,width: 6)
            tube(bg,[CGPoint(x: 1027,y: 247),CGPoint(x: 1042,y: 247),CGPoint(x: 1042,y: 222)],color: blue,width: 6)
            tube(bg,[CGPoint(x: 1219,y: 251),CGPoint(x: 1219,y: 283),CGPoint(x: 1272,y: 283)],color: muted,width: 6)
            tube(bg,[CGPoint(x: 1371,y: 329),CGPoint(x: 1390,y: 329),CGPoint(x: 1390,y: 415),CGPoint(x: 1182,y: 415)],color: blue,width: 6)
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
            drawReturnAssembly(bg)
            backdrop = bg.makeImage()
        }
        if let backdrop {
            ctx.saveGState(); ctx.translateBy(x: 0, y: 480); ctx.scaleBy(x: 1, y: -1)
            ctx.draw(backdrop, in: CGRect(x: 0,y: 0,width: 1920,height: 480)); ctx.restoreGState()
        }
    }

    /// Passive return manifold and heat exchanger share the existing chassis and cached backdrop.
    private func drawReturnAssembly(_ ctx: CGContext) {
        // Pipes are behind the valve bodies, feet and exchanger flanges.
        tube(ctx,[CGPoint(x: 1390,y: 367),CGPoint(x: 1418,y: 367),CGPoint(x: 1418,y: 356),CGPoint(x: 1450,y: 356)],color: blue,width: 8)
        tube(ctx,[CGPoint(x: 1508,y: 356),CGPoint(x: 1520,y: 356),CGPoint(x: 1520,y: 364),CGPoint(x: 1532,y: 364)],color: blue,width: 8)
        tube(ctx,[CGPoint(x: 1580,y: 374),CGPoint(x: 1590,y: 374)],color: blue,width: 10)
        tube(ctx,[CGPoint(x: 1650,y: 418),CGPoint(x: 1618,y: 418),CGPoint(x: 1618,y: 426),
                  CGPoint(x: 1424,y: 426),CGPoint(x: 1424,y: 415),CGPoint(x: 1390,y: 415)],color: blue,width: 6)
        tube(ctx,[CGPoint(x: 1570,y: 396),CGPoint(x: 1589,y: 407),CGPoint(x: 1608,y: 407)],color: muted,width: 5)
        for p in [CGPoint(x: 1390,y: 367),CGPoint(x: 1434,y: 356),CGPoint(x: 1518,y: 426),CGPoint(x: 1597,y: 418)] {
            bevel(ctx,CGRect(x: p.x-4,y: p.y-8,width: 8,height: 16),radius: 1)
            screw(ctx,p.x,p.y+5,1.7)
        }
        // The offset rear plate and right end cheek give the exchanger an actual volume.
        let rear = CGMutablePath()
        rear.addLines(between: [CGPoint(x: 1606,y: 307),CGPoint(x: 1626,y: 291),CGPoint(x: 1847,y: 291),
                               CGPoint(x: 1865,y: 309),CGPoint(x: 1865,y: 414),CGPoint(x: 1847,y: 429),CGPoint(x: 1606,y: 429)])
        rear.closeSubpath();ctx.setFillColor(CGColor(red: 0.115,green: 0.14,blue: 0.16,alpha: 1));ctx.addPath(rear);ctx.fillPath()
        ctx.setStrokeColor(edge.copy(alpha: 0.7)!);ctx.setLineWidth(1);ctx.addPath(rear);ctx.strokePath()
        line(ctx,1626,292,1846,292,ink.copy(alpha: 0.25)!,1)
        bevel(ctx,CGRect(x: 1606,y: 304,width: 242,height: 122),radius: 3)
        fill(ctx,CGRect(x: 1634,y: 312,width: 178,height: 106),radius: 1,color: recess)
        bevel(ctx,CGRect(x: 1848,y: 319,width: 28,height: 91),radius: 2)
        for y: CGFloat in [328,401] { screw(ctx,1861,y,3) }
        for y in stride(from: 345,to: 386,by: 8) { line(ctx,1855,CGFloat(y),1870,CGFloat(y),recess,3) }
        for x: CGFloat in [1622,1835] {
            bevel(ctx,CGRect(x: x,y: 426,width: 11,height: 11),radius: 1)
            bevel(ctx,CGRect(x: x-6,y: 435,width: 25,height: 4),radius: 1)
            screw(ctx,x+5.5,441,2.7)
        }
        for p in [CGPoint(x: 1615,y: 313),CGPoint(x: 1839,y: 313),CGPoint(x: 1615,y: 417),CGPoint(x: 1839,y: 417)] { screw(ctx,p.x,p.y,3) }
        // Fins have thick leading edges, deep channels and joined upper/lower collectors.
        for i in 0..<17 {
            let x = CGFloat(1640+i*10)
            bevel(ctx,CGRect(x: x,y: 322,width: 5,height: 84),radius: 0.6)
            line(ctx,x+1,324,x+1,403,ink.copy(alpha: 0.35)!,0.8)
        }
        bevel(ctx,CGRect(x: 1635,y: 313,width: 177,height: 8),radius: 1)
        bevel(ctx,CGRect(x: 1635,y: 407,width: 177,height: 10),radius: 1)
        for y: CGFloat in [343,388] {
            bevel(ctx,CGRect(x: 1632,y: y,width: 185,height: 5),radius: 0.7)
            for x: CGFloat in [1635,1812] { screw(ctx,x,y+2.5,1.6) }
        }
        bevel(ctx,CGRect(x: 1590,y: 352,width: 24,height: 43),radius: 1)
        for y: CGFloat in [359,389] { screw(ctx,1597,y,2.2);screw(ctx,1608,y,2.2) }
        line(ctx,1590,369,1590,380,ink.copy(alpha: 0.4)!,1)
        // Differently sized manual valves, each supported and connected through real ports.
        bevel(ctx,CGRect(x: 1450,y: 334,width: 58,height: 48),radius: 3)
        fill(ctx,CGRect(x: 1457,y: 344,width: 43,height: 30),radius: 1,color: recess)
        bevel(ctx,CGRect(x: 1469,y: 318,width: 20,height: 16),radius: 1)
        circle(ctx,CGPoint(x: 1479,y: 317),12,edge);circle(ctx,CGPoint(x: 1479,y: 317),9,recess)
        line(ctx,1468,317,1490,317,muted,2);line(ctx,1479,306,1479,328,muted,2)
        screw(ctx,1479,317,3)
        for x: CGFloat in [1454,1504] { for y: CGFloat in [339,377] { screw(ctx,x,y,2) } }
        for x: CGFloat in [1446,1504] { bevel(ctx,CGRect(x: x,y: 348,width: 8,height: 16),radius: 1) }
        bevel(ctx,CGRect(x: 1473,y: 382,width: 12,height: 55),radius: 1)
        bevel(ctx,CGRect(x: 1532,y: 351,width: 48,height: 47),radius: 2)
        for x: CGFloat in [1536,1576] { for y: CGFloat in [356,392] { screw(ctx,x,y,1.8) } }
        bevel(ctx,CGRect(x: 1545,y: 337,width: 22,height: 14),radius: 1)
        line(ctx,1540,338,1572,338,muted,3)
        bevel(ctx,CGRect(x: 1545,y: 362,width: 22,height: 23),radius: 1)
        for y: CGFloat in [368,373,378] { line(ctx,1549,y,1563,y,recess,1.5) }
        bevel(ctx,CGRect(x: 1551,y: 398,width: 10,height: 39),radius: 1)
        for x: CGFloat in [1479,1556] { screw(ctx,x,443,2.8) }
        bevel(ctx,CGRect(x: 1870,y: 427,width: 10,height: 24),radius: 1)
        screw(ctx,1875,444,2.8)
    }

    private func drawWheelHousing(_ ctx: CGContext) {
        ctx.saveGState();ctx.setShadow(offset: CGSize(width: 5,height: -4),blur: 8,color: CGColor(gray: 0,alpha: 0.65))
        circle(ctx,wheel,482,edge);ctx.restoreGState()
        circle(ctx,wheel,478,paper)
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

    private func drawWheel(_ ctx: CGContext, agents: [AgentEntry], reducedMotion: Bool) {
        let base = reducedMotion ? 0 : rotor
        let labels = ["READ","EDIT","RUN","SEARCH"]
        let active = Set(agents.filter { state.pulseAt[$0.id] != nil }.map { entry -> String in
            let name = entry.toolSignal?.name.lowercased() ?? ""
            if name.contains("read") { return "READ" }
            if name.contains("edit") || name.contains("write") || name.contains("patch") { return "EDIT" }
            if name.contains("search") || name.contains("find") || name.contains("grep") { return "SEARCH" }
            if name.contains("run") || name.contains("exec") || name.contains("bash") { return "RUN" }
            return ""
        })
        for i in 0..<12 {
            let a = -0.40 + Double(i) * .pi/6 + base
            let title = labels[i%4]
            let lit = active.contains(title)
            let path = CGMutablePath()
            path.addArc(center: wheel,radius: 414,startAngle: a-0.21,endAngle: a+0.21,clockwise: false)
            path.addArc(center: wheel,radius: 300,startAngle: a+0.21,endAngle: a-0.21,clockwise: true)
            path.closeSubpath()
            ctx.saveGState();ctx.addPath(path);ctx.clip()
            gradient(ctx,CGRect(x: 0,y: 0,width: 900,height: 480),colors: [CGColor(red: 0.29,green: 0.33,blue: 0.36,alpha: 1),paper,recess])
            if lit { ctx.setFillColor(blue.copy(alpha: 0.08)!);ctx.fill(CGRect(x: 0,y: 0,width: 900,height: 480)) }
            ctx.restoreGState()
            ctx.setStrokeColor(lit ? blue : edge);ctx.setLineWidth(lit ? 1.5 : 0.8);ctx.addPath(path);ctx.strokePath()
            for r in [310.0,405] {
                for delta in [-0.17,0.17] { screw(ctx,wheel.x+cos(a+delta)*r,wheel.y+sin(a+delta)*r,2.2) }
            }
            let p = CGPoint(x: wheel.x+cos(a)*350,y: wheel.y+sin(a)*350)
            ctx.saveGState();ctx.translateBy(x: p.x,y: p.y)
            // Tangential inscriptions are engraved into the moving sectors.
            ctx.rotate(by: a + (cos(a) > 0 ? .pi/2 : -.pi/2))
            text(ctx,title,-26,-11,17,lit ? blue : ink)
            for j in 0..<11 { line(ctx,CGFloat(-27+j*5),15,CGFloat(-27+j*5),j%5 == 0 ? 28 : 23,edge,0.7) }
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
        circle(ctx,wheel,150,paper);ring(ctx,wheel,148,edge,2)
        ring(ctx,wheel,139,CGColor(gray: 0.78,alpha: 0.40),2);ring(ctx,wheel,130,edge.copy(alpha: 0.6)!,1)
        for i in 0..<12 {
            let a = Double(i) * .pi/6
            screw(ctx,wheel.x+cos(a)*143,wheel.y+sin(a)*143,3.2)
        }
        for i in 0..<20 {
            let a = -.pi/2+Double(i) * .pi/10
            let lit = i < state.energy && state.phase != .erupting && state.phase != .cooling
            line(ctx,wheel.x+cos(a)*115,wheel.y+sin(a)*115,
                 wheel.x+cos(a)*125,wheel.y+sin(a)*125,lit ? (state.phase == .critical ? amber : blue) : edge.copy(alpha: 0.44)!,3)
        }
        circle(ctx,wheel,102,edge);circle(ctx,CGPoint(x: wheel.x-1,y: wheel.y-1),99,paper)
        ring(ctx,wheel,92,edge.copy(alpha: 0.65)!,1)
        plate(ctx,CGRect(x: 399,y: 211,width: 82,height: 26),text: state.phase.rawValue,size: 13)
        let value = state.phase == .erupting || state.phase == .cooling ? 0 : state.energy
        text(ctx,String(format:"%02d / 20",value),405,247,17,ink)
        text(ctx,"能量",424,277,11,muted)
        if state.phases.values.contains(.failed) { circle(ctx,CGPoint(x: 440,y: 193),3,coral) }
        else if state.phases.values.contains(.waiting) { text(ctx,"Ⅱ",434,183,13,muted) }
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
                 colors: [CGColor(red: 0.43,green: 0.48,blue: 0.51,alpha: 1),paper,recess])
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

    private func drawConduits(_ ctx: CGContext, pressure: Double) {
        let opacity = pressure * 0.70
        guard opacity > 0 else { return }
        let color = blue.copy(alpha: opacity)!
        for points in [[CGPoint(x: 904,y: 240),CGPoint(x: 960,y: 240),CGPoint(x: 960,y: 164),CGPoint(x: 1034,y: 164)],
                       [CGPoint(x: 1146,y: 164),CGPoint(x: 1164,y: 164),CGPoint(x: 1164,y: 291),CGPoint(x: 1272,y: 291)],
                       [CGPoint(x: 1390,y: 367),CGPoint(x: 1418,y: 367),CGPoint(x: 1418,y: 356),CGPoint(x: 1446,y: 356)],
                       [CGPoint(x: 1512,y: 356),CGPoint(x: 1520,y: 356),CGPoint(x: 1520,y: 364),CGPoint(x: 1532,y: 364)],
                       [CGPoint(x: 1580,y: 374),CGPoint(x: 1590,y: 374)]] {
            ctx.setStrokeColor(color);ctx.setLineWidth(2);ctx.addLines(between: points);ctx.strokePath()
        }
    }

    private func drawReservoir(_ ctx: CGContext, time: Double, reducedMotion: Bool) {
        let c = CGPoint(x: 1090,y: 164)
        let energyColor = state.phase == .critical ? amber : blue
        circle(ctx,CGPoint(x: c.x+2,y: c.y+3),64,CGColor(gray: 0,alpha: 0.55))
        circle(ctx,c,63,edge);circle(ctx,c,60,paper)
        ctx.saveGState();ctx.addEllipse(in: CGRect(x: 1035,y: 109,width: 110,height: 110));ctx.clip()
        gradient(ctx,CGRect(x: 1035,y: 109,width: 110,height: 110),colors: [CGColor(red: 0.22,green: 0.28,blue: 0.31,alpha: 1),recess])
        let level = 218 - state.fill * 105 + (reducedMotion ? 0 : sin(time*5)*0.7)
        gradient(ctx,CGRect(x: 1035,y: level,width: 110,height: 221-level),colors: [energyColor.copy(alpha: 0.52)!,energyColor.copy(alpha: 0.24)!])
        line(ctx,1035,level,1145,level,energyColor.copy(alpha: 0.9)!,1)
        line(ctx,1054,121,1054,201,CGColor(gray: 1,alpha: 0.35),2)
        for j in 0..<20 { line(ctx,1127,CGFloat(215-j*5),j%5 == 0 ? 1138 : 1133,CGFloat(215-j*5),ink.copy(alpha: 0.6)!,0.8) }
        ctx.restoreGState();ring(ctx,c,55,edge,1);ring(ctx,c,58,ink.copy(alpha: 0.4)!,1)
        for i in 0..<12 { let a = Double(i) * .pi/6;screw(ctx,c.x+cos(a)*60,c.y+sin(a)*60,2) }
        for x: CGFloat in [1029,1147] { bevel(ctx,CGRect(x: x,y: 157,width: 11,height: 15),radius: 1) }
        let cone = CGMutablePath()
        cone.move(to: CGPoint(x: 989,y: 224));cone.addLine(to: CGPoint(x: 1011,y: 224))
        cone.addLine(to: CGPoint(x: 1026,y: 269));cone.addLine(to: CGPoint(x: 974,y: 269));cone.closeSubpath()
        ctx.saveGState();ctx.addPath(cone);ctx.clip()
        gradient(ctx,CGRect(x: 974,y: 224,width: 52,height: 45),colors: [recess,blue.copy(alpha: 0.35)!])
        line(ctx,986,238,981,263,ink.copy(alpha: 0.3)!,1.5)
        ctx.restoreGState();ctx.addPath(cone);ctx.setStrokeColor(edge);ctx.setLineWidth(1);ctx.strokePath()
        bevel(ctx,CGRect(x: 984,y: 218,width: 32,height: 6),radius: 1)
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
        ctx.saveGState();ctx.translateBy(x: shake,y: recoil)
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
        tube(ctx,[CGPoint(x: 1340,y: 262),CGPoint(x: 1352,y: 239),CGPoint(x: 1378,y: 231)],color: muted,width: 13)
        ctx.saveGState();ctx.translateBy(x: 1378,y: 231);ctx.rotate(by: -0.30)
        bevel(ctx,CGRect(x: -15,y: -10,width: 20,height: 20),radius: 1)
        fill(ctx,CGRect(x: 4,y: -6,width: 3,height: 12),radius: 0,color: ink)
        for x in stride(from: -13,through: 0,by: 3) { line(ctx,CGFloat(x),-8,CGFloat(x),8,edge,0.6) }
        ctx.restoreGState();ctx.restoreGState()
    }

    private func inletPoint(_ progress: Double) -> CGPoint {
        let distance = progress * 210
        if distance < 60 { return CGPoint(x: 900+distance,y: 240) }
        if distance < 136 { return CGPoint(x: 960,y: 240-(distance-60)) }
        return CGPoint(x: 960+distance-136,y: 164)
    }

    static func nozzlePosition(shake: Double, recoil: Double) -> CGPoint {
        CGPoint(x: 1378+shake,y: 231+recoil)
    }

    /// Fixed 18 jet filaments + 90 short sparks; no particle storage or idle emissions.
    static func jetFilament(index: Int, age: Double, nozzle: CGPoint = CGPoint(x: 1378,y: 231)) -> (start: CGPoint, end: CGPoint, width: CGFloat, alpha: Double)? {
        guard age.isFinite, age > 0, age < 3, (0..<108).contains(index) else { return nil }
        let envelope = min(1,age/0.12) * min(1,max(0,(2.7-age)/1.2))
        guard envelope > 0 else { return nil }
        if index < 18 {
            let angle = -0.30 + Double(index-9)*0.004 + sin(age*19+Double(index))*0.006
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
            origin = CGPoint(x: nozzle.x+2+along*0.955,y: nozzle.y-along*0.296)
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
        ctx.saveGState();ctx.setLineCap(.butt)
        for i in 0..<108 {
            guard let ray = Self.jetFilament(index: i,age: time,nozzle: nozzle) else { continue }
            let color = i < 18 ? (i == 7 ? blue : i == 13 ? coral : amber) : (i%4 == 0 ? coral : amber)
            if i < 18 {
                line(ctx,ray.start.x,ray.start.y,ray.end.x,ray.end.y,amber.copy(alpha: ray.alpha*0.10)!,ray.width+3)
            }
            line(ctx,ray.start.x,ray.start.y,ray.end.x,ray.end.y,color.copy(alpha: ray.alpha)!,ray.width)
            if i == 0 { line(ctx,ray.start.x,ray.start.y,ray.end.x,ray.end.y,CGColor(red: 1,green: 0.90,blue: 0.54,alpha: ray.alpha),0.7) }
        }
        if let ray = Self.jetFilament(index: 0,age: time,nozzle: nozzle) {
            line(ctx,nozzle.x,nozzle.y,nozzle.x+32,nozzle.y-10,amber.copy(alpha: ray.alpha*0.30)!,5)
            line(ctx,nozzle.x,nozzle.y,nozzle.x+19,nozzle.y-6,CGColor(red: 1,green: 0.90,blue: 0.60,alpha: ray.alpha),2)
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
        gradient(ctx,rect,colors: [CGColor(red: 0.33,green: 0.38,blue: 0.41,alpha: 1),paper,
                                 CGColor(red: 0.105,green: 0.125,blue: 0.145,alpha: 1)])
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
