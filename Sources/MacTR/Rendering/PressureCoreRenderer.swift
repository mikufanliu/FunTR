import AppKit
import CoreGraphics

/// Original pressure engine; the same CoreGraphics scene drives previews and USB frames.
final class PressureCoreRenderer {
    private var state = AgentStageState()
    private var backdrop: CGImage?
    private var rotor = 0.0
    private let ink = CGColor(gray: 0.94, alpha: 1)
    private let muted = CGColor(red: 0.42, green: 0.55, blue: 0.62, alpha: 1)
    private let metal = CGColor(red: 0.10, green: 0.16, blue: 0.20, alpha: 1)
    private let palette: [CGColor] = [
        CGColor(red: 0.15, green: 0.95, blue: 0.81, alpha: 1),
        CGColor(red: 1, green: 0.47, blue: 0.23, alpha: 1),
        CGColor(red: 0.80, green: 0.38, blue: 1, alpha: 1),
        CGColor(red: 0.24, green: 0.67, blue: 1, alpha: 1)
    ]

    func draw(_ ctx: CGContext, entries agents: [AgentEntry], state snapshot: AgentStageState,
              rotor angle: Double, demo: Bool, reducedMotion: Bool) {
        state = snapshot
        rotor = angle
        let t = state.animationTime
        let pressure = state.phase == .erupting ? max(0, 1 - state.phaseTime / AgentStageState.eruptionDuration)
            : state.phase == .cooling ? 0 : Double(state.energy) / 20
        let hot = state.phase == .critical || state.phase == .erupting
        let color = hot ? palette[1] : palette[0]
        drawBackdrop(ctx)
        label(ctx, "FUNTR / PRESSURE ENGINE", 40, 22, 20, ink, mono: true)
        label(ctx, "能量反应堆", 430, 21, 21, muted)
        label(ctx, demo ? "DEMO · 明确模拟事件" : "LIVE · 观察到的调用", 1610, 24, 18, demo ? palette[1] : palette[0])

        // Session rails carry only a newly deduplicated event, never decorative fake calls.
        for (i, entry) in agents.prefix(4).enumerated() {
            let y = CGFloat(135 + i * 76)
            let c = palette[AgentStageState.colorIndex(entry.id)]
            let phase = AgentStagePhase(entry)
            label(ctx, entry.kind.rawValue.uppercased(), 42, Int(y) - 29, 17, c, mono: true)
            label(ctx, phase.rawValue, 177, Int(y) - 29, 17, muted)
            line(ctx, 45, y, 505, y, c.copy(alpha: 0.24)!, 3)
            line(ctx, 505, y, 570, 250, c.copy(alpha: 0.24)!, 3)
            for j in 0..<8 { dot(ctx, CGFloat(55 + j * 58), y, 2, muted) }
            if let at = state.pulseAt[entry.id] {
                let p = reducedMotion ? 1 : min(1, max(0, t - at))
                let x = 45 + p * 525
                let py = y + max(0, (x - 505) / 65) * (250 - y)
                dot(ctx, x, py, reducedMotion ? 5 : 11, c.copy(alpha: 0.22)!)
                dot(ctx, x, py, 5, c)
            }
        }
        if agents.isEmpty {
            label(ctx, "等待 Claude / Codex", 45, 181, 25, muted)
            label(ctx, "新工具事件 → 充入能量", 45, 226, 18, muted)
        }

        ctx.saveGState()
        let recoil = state.phase == .erupting && !reducedMotion ? 15 * exp(-state.phaseTime * 5) : 0
        let shake = hot && !reducedMotion ? sin(t * 72) * pressure * 2.4 : 0
        ctx.translateBy(x: shake, y: recoil)
        drawCore(ctx, time: t, pressure: pressure, color: color, reducedMotion: reducedMotion)
        ctx.restoreGState()
        if state.phase == .erupting && !reducedMotion {
            ctx.saveGState(); ctx.clip(to: CGRect(x: 36, y: 80, width: 1459, height: 341))
            drawEruption(ctx); ctx.restoreGState()
        }

        // Readouts sit outside the particle field.
        label(ctx, "ENERGY", 1535, 104, 20, muted, mono: true)
        label(ctx, state.phase.rawValue, 1531, 142, 66, color)
        label(ctx, "\(state.phase == .erupting || state.phase == .cooling ? 0 : state.energy) / 20 格", 1537, 237, 31, ink, mono: true)
        label(ctx, state.queued > 0 ? "下轮保留  \(state.queued) 格" : "每个新工具事件 +1 格", 1537, 289, 19, muted)
        label(ctx, "20 格 → 压力释放", 1537, 345, 22, color)
        label(ctx, "TOOL EVENTS → ENERGY → ERUPTION", 42, 443, 16, muted, mono: true)
        label(ctx, reducedMotion ? "减少动态效果 · 静态释放与回落" : "首次连接只建立基线 · 状态切换不充能", 637, 443, 16, muted)
        label(ctx, demo ? "SIMULATED / 15 FPS" : "LOCAL / 15 FPS", 1650, 444, 15, muted, mono: true)
    }

    private func drawBackdrop(_ ctx: CGContext) {
        if backdrop == nil, let bg = CGContext(data: nil, width: 1920, height: 480, bitsPerComponent: 8,
                                               bytesPerRow: 7680, space: CGColorSpaceCreateDeviceRGB(),
                                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            bg.translateBy(x: 0, y: 480); bg.scaleBy(x: 1, y: -1)
            bg.setFillColor(CGColor(red: 0.025, green: 0.05, blue: 0.075, alpha: 1))
            bg.fill(CGRect(x: 0, y: 0, width: 1920, height: 480))
            for x in stride(from: 40, to: 1920, by: 32) {
                for y in stride(from: 84, to: 428, by: 32) { dot(bg, CGFloat(x), CGFloat(y), 0.7, muted.copy(alpha: 0.22)!) }
            }
            line(bg, 40, 65, 1880, 65, muted.copy(alpha: 0.3)!, 1)
            line(bg, 40, 430, 1880, 430, muted.copy(alpha: 0.3)!, 1)
            backdrop = bg.makeImage()
        }
        if let backdrop {
            ctx.saveGState(); ctx.translateBy(x: 0, y: 480); ctx.scaleBy(x: 1, y: -1)
            ctx.draw(backdrop, in: CGRect(x: 0, y: 0, width: 1920, height: 480)); ctx.restoreGState()
        }
    }

    private func drawCore(_ ctx: CGContext, time: Double, pressure: Double, color: CGColor, reducedMotion: Bool) {
        let cx: CGFloat = 970, cy: CGFloat = 254
        let rotation = reducedMotion ? 0 : rotor
        // Large pressure rings surround the glass reservoir.
        for radius: CGFloat in [172, 164, 150] {
            ctx.setStrokeColor(color.copy(alpha: radius == 172 ? 0.4 : 0.16)!)
            ctx.setLineWidth(radius == 150 ? 8 : 2)
            ctx.strokeEllipse(in: CGRect(x: cx - radius, y: cy - radius, width: radius * 2, height: radius * 2))
        }
        for i in 0..<60 {
            let a = Double(i) * .pi / 30 + rotation
            let r: CGFloat = i % 5 == 0 ? 160 : 166
            line(ctx, cx + cos(a) * r, cy + sin(a) * r, cx + cos(a) * 179, cy + sin(a) * 179,
                 color.copy(alpha: i % 5 == 0 ? 0.85 : 0.35)!, i % 5 == 0 ? 4 : 1)
        }
        for x in [CGFloat(580), 1260] {
            rounded(ctx, CGRect(x: x, y: 182, width: 100, height: 145), 12, metal)
            for j in 0..<8 {
                let lit = Double(j) < pressure * 8
                rounded(ctx, CGRect(x: x + 19, y: 305 - CGFloat(j * 15), width: 62, height: 7), 2,
                        lit ? color : muted.copy(alpha: 0.2)!)
            }
            line(ctx, x + 100, 250, x == 580 ? 780 : 1359, 250, color.copy(alpha: 0.3)!, 6)
        }
        let tank = CGRect(x: 782, y: 135, width: 376, height: 252)
        rounded(ctx, tank.insetBy(dx: -10, dy: -10), 38, metal)
        rounded(ctx, tank, 30, CGColor(red: 0.025, green: 0.09, blue: 0.12, alpha: 1))
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: tank, cornerWidth: 30, cornerHeight: 30, transform: nil)); ctx.clip()
        let level = 384 - state.fill * 239
        ctx.setFillColor(color.copy(alpha: state.phase == .erupting ? 0.12 : 0.50)!)
        ctx.move(to: CGPoint(x: 780, y: 390)); ctx.addLine(to: CGPoint(x: 780, y: level))
        for x in stride(from: 780, through: 1160, by: 8) {
            let wave = reducedMotion ? 0 : sin(Double(x) / 34 + time * 5) * (3 + pressure * 5)
            ctx.addLine(to: CGPoint(x: Double(x), y: level + wave))
        }
        ctx.addLine(to: CGPoint(x: 1160, y: 390)); ctx.closePath(); ctx.fillPath()
        for j in 0..<20 {
            let x = CGFloat(794 + j % 10 * 35), y = CGFloat(360 - j / 10 * 35)
            let lit = j < state.energy && state.phase != .erupting && state.phase != .cooling
            rounded(ctx, CGRect(x: x, y: y, width: 27, height: 23), 5,
                    lit ? palette[j % 4].copy(alpha: 0.9)! : muted.copy(alpha: 0.15)!)
        }
        line(ctx, 799, 151, 799, 350, ink.copy(alpha: 0.17)!, 5)
        ctx.restoreGState()
        ctx.setStrokeColor(color.copy(alpha: 0.8)!); ctx.setLineWidth(3)
        ctx.addPath(CGPath(roundedRect: tank, cornerWidth: 30, cornerHeight: 30, transform: nil)); ctx.strokePath()
        rounded(ctx, CGRect(x: 899, y: 112, width: 142, height: 25), 7, metal)
        let opened = state.phase == .erupting ? (reducedMotion ? 13 : 23 * min(1, state.phaseTime * 8)) : 0
        rounded(ctx, CGRect(x: 884, y: 97 - opened, width: 172, height: 16), 5, color)
        label(ctx, "PRESSURE / \(Int(pressure * 100))%", 833, 169, 21, ink, mono: true)
        label(ctx, state.phase == .erupting ? "ENERGY RELEASE" : "OBSERVED TOOL ENERGY", 824, 212, 20, ink, mono: true)
        if state.phase == .critical {
            label(ctx, state.energy == 20 ? "释放准备" : "压力上升", 903, 254, 27, palette[1])
        } else if state.phase == .cooling {
            label(ctx, "收束 · 准备下一轮", 849, 263, 23, muted)
        } else if state.phase == .erupting && reducedMotion {
            label(ctx, "✦ 能量释放 ✦", 866, 259, 27, palette[1])
        }
        line(ctx, 706, 401, 1235, 401, metal, 12)
    }

    /// 96 analytic ballistic particles, no per-frame allocation or persistent particle pool.
    private func drawEruption(_ ctx: CGContext) {
        let t = state.phaseTime
        let fade = max(0, 1 - t / AgentStageState.eruptionDuration)
        if t < 0.7 {
            for r in 0..<3 {
                let radius = CGFloat(80 + t * 410 + Double(r * 32))
                ctx.setStrokeColor(palette[r].copy(alpha: (0.7 - t) * 0.35)!)
                ctx.setLineWidth(6 - CGFloat(r))
                ctx.strokeEllipse(in: CGRect(x: 970 - radius, y: 125 - radius * 0.3,
                                            width: radius * 2, height: radius * 0.6))
            }
        }
        for i in 0..<96 {
            let age = t - Double(i % 12) * 0.024
            guard age >= 0 else { continue }
            let direction = i % 2 == 0 ? -1.0 : 1.0
            let vx = direction * (150 + Double((i * 83) % 530))
            let vy = -(105 + Double((i * 47) % 190))
            func point(_ a: Double) -> CGPoint {
                CGPoint(x: 970 + vx * a, y: 118 + vy * a + 205 * a * a)
            }
            let p = point(age)
            guard p.y < 421, p.x > 36, p.x < 1495 else { continue }
            let tail = point(max(0, age - 0.08))
            let c = palette[(i / 2) % 4]
            line(ctx, tail.x, tail.y, p.x, p.y, c.copy(alpha: fade * 0.48)!, 3)
            let size = CGFloat(6 + i % 7)
            dot(ctx, p.x, p.y, size + 4, c.copy(alpha: fade * 0.13)!)
            dot(ctx, p.x, p.y, size, c.copy(alpha: fade)!)
            dot(ctx, p.x - size * 0.25, p.y - size * 0.3, size * 0.28, ink.copy(alpha: fade * 0.7)!)
        }
    }

    private func label(_ ctx: CGContext, _ text: String, _ x: Int, _ y: Int,
                       _ size: CGFloat, _ color: CGColor, mono: Bool = false) {
        Draw.text(ctx, text, x: x, y: y, font: mono ? .monospacedSystemFont(ofSize: size, weight: .medium)
                  : .systemFont(ofSize: size, weight: .medium), color: color)
    }
    private func dot(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: CGColor) {
        ctx.setFillColor(color); ctx.fillEllipse(in: CGRect(x: x-r, y: y-r, width: r*2, height: r*2))
    }
    private func line(_ ctx: CGContext, _ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat,
                      _ color: CGColor, _ width: CGFloat) {
        Draw.line(ctx, from: CGPoint(x: x1, y: y1), to: CGPoint(x: x2, y: y2), color: color, width: width)
    }
    private func rounded(_ ctx: CGContext, _ rect: CGRect, _ radius: CGFloat, _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)); ctx.fillPath()
    }

}
