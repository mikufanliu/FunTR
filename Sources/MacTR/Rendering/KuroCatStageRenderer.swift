// KuroCatStageRenderer.swift — Standalone 1920 × 480 KuroCat Typing Companion Stage (打字小黑猫)
//
// Renders the real-time 2.5D KuroCat typing companion (`KuroCatCore`, MIT License)
// at full height in the center of the 1920 × 480 USB LCD, flanked by clean minimalist
// desk telemetry:
//   · Left Desk Card  (`x: 68 .. 618`): Live KPM speedometer, today's keystroke counter,
//     current mood/state pill (打字中 / 狩猎大眼 / 输密码捂眼 / 打盹中), and permission notice if needed.
//   · Center Stage    (`x: 650 .. 1270`): Full-height `KuroCatCore` 2.5D cat + 3D mechanical
//     keyboard & mouse mirroring real hardware keystrokes and cursor position in real time.
//   · Right Desk Card (`x: 1302 .. 1852`): Live Now Playing mini-card (QQ Music / Apple Music)
//     + compact Claude / Codex / Gemini status pills.
//
// @author liuyuxiang

import AppKit
import CoreGraphics
import Foundation
import KuroCatCore

/**
 * 60fps CoreGraphics renderer for the standalone KuroCat Typing Companion (`打字小黑猫`) scene.
 *
 * @author liuyuxiang
 */
final class KuroCatStageRenderer {

    private var kpmHistory: [Int] = Array(repeating: 0, count: 28)
    private var lastSampleTime: Double = 0.0

    func draw(_ ctx: CGContext, entries agents: [AgentEntry], time: Double,
              demo: Bool, reducedMotion: Bool) {
        // 1. Warm Obsidian Studio Desk Backdrop
        drawBackdrop(ctx, time: time, reducedMotion: reducedMotion)

        // 2. Center Full-Height KuroCat 2.5D Stage (`x: 654 .. 1266, y: 12 .. 468`)
        let catRect = CGRect(x: 654, y: 12, width: 612, height: 456)
        let snap = KuroCatBridge.shared.stepAndDraw(
            in: ctx,
            targetRect: catRect,
            demo: demo,
            reducedMotion: reducedMotion
        )

        if time - lastSampleTime >= 0.45 || lastSampleTime == 0 {
            lastSampleTime = time
            let val = demo ? max(85, Int(135 + 45 * sin(time * 1.7))) : snap.kpm
            kpmHistory.removeFirst()
            kpmHistory.append(val)
        }

        // 3. Left Desk Telemetry Card (`x: 56 .. 612, y: 42 .. 438`)
        drawLeftTypingCard(ctx, snap: snap, demo: demo, time: time)

        // 4. Right Desk Companion Card (`x: 1308 .. 1864, y: 42 .. 438`)
        drawRightCompanionCard(ctx, agents: agents, time: time)
    }

    // MARK: - 1. Warm Obsidian Studio Desk Backdrop

    private func drawBackdrop(_ ctx: CGContext, time: Double, reducedMotion: Bool) {
        let cs = CGColorSpaceCreateDeviceRGB()
        let bgTop = CGColor(red: 0.055, green: 0.060, blue: 0.082, alpha: 1.0)
        let bgMid = CGColor(red: 0.082, green: 0.086, blue: 0.112, alpha: 1.0)
        let bgBot = CGColor(red: 0.045, green: 0.048, blue: 0.064, alpha: 1.0)
        if let grad = CGGradient(colorsSpace: cs, colors: [bgTop, bgMid, bgBot] as CFArray, locations: [0.0, 0.55, 1.0]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 960, y: 0), end: CGPoint(x: 960, y: 480), options: [])
        }

        // Soft chartreuse/lime spotlight behind KuroCat center stage
        let pulse: CGFloat = reducedMotion ? 1.0 : CGFloat(0.92 + 0.08 * sin(time * 1.8))
        let catGlow = CGColor(red: 0.78, green: 0.94, blue: 0.25, alpha: 0.12 * pulse)
        let clearCol = CGColor(red: 0.78, green: 0.94, blue: 0.25, alpha: 0.0)
        if let rad = CGGradient(colorsSpace: cs, colors: [catGlow, clearCol] as CFArray, locations: [0.0, 1.0]) {
            ctx.drawRadialGradient(rad, startCenter: CGPoint(x: 960, y: 245), startRadius: 30,
                                   endCenter: CGPoint(x: 960, y: 245), endRadius: 340, options: [])
        }

        // Subtle desk surface horizon line at y=408
        ctx.saveGState()
        ctx.setFillColor(CGColor(red: 0.03, green: 0.035, blue: 0.048, alpha: 0.65))
        ctx.fill(CGRect(x: 0, y: 408, width: 1920, height: 72))
        ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.08))
        ctx.setLineWidth(1.0)
        ctx.move(to: CGPoint(x: 48, y: 408))
        ctx.addLine(to: CGPoint(x: 1872, y: 408))
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: - 2. Left Typing Telemetry Card

    private func drawLeftTypingCard(_ ctx: CGContext, snap: KuroCatSnapshot, demo: Bool, time: Double) {
        let card = CGRect(x: 56, y: 42, width: 556, height: 396)
        drawGlassCard(ctx, rect: card)

        let lime = CGColor(red: 0.80, green: 0.95, blue: 0.28, alpha: 1.0)
        let amber = CGColor(red: 0.98, green: 0.76, blue: 0.34, alpha: 1.0)
        let cyan = CGColor(red: 0.42, green: 0.82, blue: 0.98, alpha: 1.0)
        let white = CGColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 1.0)
        let muted = CGColor(red: 0.70, green: 0.74, blue: 0.82, alpha: 0.85)

        let padX = card.minX + 28

        // Header + Mood Pill
        Draw.text(ctx, "KUROCAT · 键鼠伴侣", x: Int(padX), y: Int(card.minY + 24),
                  font: .monospacedSystemFont(ofSize: 13.5, weight: .bold), color: lime)

        let moodText: String
        let moodCol: CGColor
        if snap.isSecureInput {
            moodText = "🙈 密码捂眼中"
            moodCol = amber
        } else if snap.isHunting {
            moodText = "🎯 狩猎大眼"
            moodCol = amber
        } else if snap.isSleeping && !demo {
            moodText = "💤 打盹中"
            moodCol = cyan
        } else if snap.activeKeyCount > 0 || demo {
            moodText = "⌨️ 狂敲键盘"
            moodCol = lime
        } else {
            moodText = "👀 盯梢中"
            moodCol = cyan
        }
        let pill = CGRect(x: card.maxX - 156, y: card.minY + 18, width: 130, height: 28)
        fillRounded(ctx, pill, radius: 7, color: moodCol.copy(alpha: 0.16)!)
        strokeRounded(ctx, pill, radius: 7, color: moodCol.copy(alpha: 0.72)!, width: 1.1)
        Draw.centeredText(ctx, moodText, cx: Int(pill.midX), y: Int(pill.minY + 6),
                          font: .systemFont(ofSize: 12.0, weight: .bold), color: moodCol)

        // Big KPM + Today Keystrokes Readouts
        let displayKPM = demo ? (kpmHistory.last ?? 142) : snap.kpm
        let displayToday = demo ? 3842 : snap.totalKeystrokesToday

        Draw.text(ctx, "实时手速", x: Int(padX), y: Int(card.minY + 68),
                  font: .systemFont(ofSize: 12.5, weight: .medium), color: muted)
        Draw.text(ctx, "\(displayKPM)", x: Int(padX), y: Int(card.minY + 86),
                  font: .monospacedDigitSystemFont(ofSize: 54.0, weight: .heavy), color: white)
        Draw.text(ctx, "KPM", x: Int(padX + 132), y: Int(card.minY + 118),
                  font: .monospacedSystemFont(ofSize: 14.0, weight: .bold), color: lime)

        let rightColX = card.minX + 296
        Draw.text(ctx, "今日累计敲击", x: Int(rightColX), y: Int(card.minY + 68),
                  font: .systemFont(ofSize: 12.5, weight: .medium), color: muted)
        Draw.text(ctx, "\(displayToday)", x: Int(rightColX), y: Int(card.minY + 86),
                  font: .monospacedDigitSystemFont(ofSize: 54.0, weight: .heavy), color: amber)

        // KPM Sparkline Bars (`y: 224 .. 310`)
        let chartX = padX
        let chartW = card.width - 56
        let chartBaseY = card.minY + 286
        let chartMaxH: CGFloat = 84.0
        let maxKpm = max(120, kpmHistory.max() ?? 120)
        let barCount = kpmHistory.count
        let gap: CGFloat = 5.0
        let barW = (chartW - gap * CGFloat(barCount - 1)) / CGFloat(barCount)

        Draw.text(ctx, "手速走势", x: Int(chartX), y: Int(chartBaseY - chartMaxH - 22),
                  font: .systemFont(ofSize: 11.5, weight: .semibold), color: muted)
        for (i, val) in kpmHistory.enumerated() {
            let norm = CGFloat(val) / CGFloat(maxKpm)
            let h = max(5.0, norm * chartMaxH)
            let bx = chartX + CGFloat(i) * (barW + gap)
            let br = CGRect(x: bx, y: chartBaseY - h, width: barW, height: h)
            let col = (i == barCount - 1) ? lime : lime.copy(alpha: 0.25 + 0.55 * norm)!
            fillRounded(ctx, br, radius: 3, color: col)
        }

        // Bottom Status / Permission Bar
        let footerY = card.maxY - 56
        if snap.needsPermission && !demo {
            let warnRect = CGRect(x: padX, y: footerY, width: card.width - 56, height: 34)
            fillRounded(ctx, warnRect, radius: 7, color: amber.copy(alpha: 0.16)!)
            strokeRounded(ctx, warnRect, radius: 7, color: amber.copy(alpha: 0.78)!, width: 1.2)
            Draw.centeredText(ctx, "需在「系统设置 → 输入监控」勾选 FunTR 以捕获全局键盘",
                              cx: Int(warnRect.midX), y: Int(warnRect.minY + 9),
                              font: .systemFont(ofSize: 12.0, weight: .semibold), color: amber)
        } else {
            let statusLine = "\(snap.coatName)  ·  \(snap.keyboardName)"
            Draw.text(ctx, ArknightsMusicRenderer.truncate(statusLine, maxWidth: card.width - 56, font: .systemFont(ofSize: 12.0, weight: .medium)),
                      x: Int(padX), y: Int(footerY + 8),
                      font: .systemFont(ofSize: 12.0, weight: .medium), color: muted)
        }
    }

    // MARK: - 3. Right Companion Card (Live Now Playing + AI Agents)

    private func drawRightCompanionCard(_ ctx: CGContext, agents: [AgentEntry], time: Double) {
        let card = CGRect(x: 1308, y: 42, width: 556, height: 396)
        drawGlassCard(ctx, rect: card)

        let white = CGColor(red: 0.96, green: 0.97, blue: 0.99, alpha: 1.0)
        let muted = CGColor(red: 0.70, green: 0.74, blue: 0.82, alpha: 0.85)
        let cyan = CGColor(red: 0.42, green: 0.82, blue: 0.98, alpha: 1.0)
        let amber = CGColor(red: 0.98, green: 0.76, blue: 0.34, alpha: 1.0)
        let green = CGColor(red: 0.46, green: 0.88, blue: 0.62, alpha: 1.0)
        let padX = card.minX + 28

        // Top Half: Live Now Playing (`y: 66 .. 226`)
        let live = NowPlayingService.shared.currentTrack()
        let hasLive = live?.hasValidTrack == true
        let coverRect = CGRect(x: padX, y: card.minY + 26, width: 138, height: 138)
        let coverImg = (hasLive ? live?.artwork : nil) ?? ArknightsMusicAsset.albums.first?.coverImage

        if let img = coverImg {
            ctx.saveGState()
            let p = CGPath(roundedRect: coverRect, cornerWidth: 12, cornerHeight: 12, transform: nil)
            ctx.addPath(p)
            ctx.clip()
            drawCGImage(ctx, img, in: coverRect)
            ctx.restoreGState()
            strokeRounded(ctx, coverRect, radius: 12, color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.22), width: 1.2)
        }

        let tx = coverRect.maxX + 20
        let tw = card.maxX - 28 - tx
        let srcLabel = hasLive
            ? "\(live!.appName.uppercased()) · \(live!.isPlaying ? "PLAYING" : "PAUSED")"
            : "NOW PLAYING · STANDBY"
        Draw.text(ctx, srcLabel, x: Int(tx), y: Int(coverRect.minY + 6),
                  font: .monospacedSystemFont(ofSize: 11.5, weight: .bold), color: cyan)

        let titleStr = hasLive ? live!.title : "等待音乐播放…"
        let titleFont = NSFont.systemFont(ofSize: 22.0, weight: .heavy)
        Draw.text(ctx, ArknightsMusicRenderer.truncate(titleStr, maxWidth: tw, font: titleFont),
                  x: Int(tx), y: Int(coverRect.minY + 30), font: titleFont, color: white)

        let subStr = hasLive ? (live!.artist.isEmpty ? live!.album : live!.artist) : "QQ 音乐 / Apple Music 实时同步"
        let subFont = NSFont.systemFont(ofSize: 14.0, weight: .medium)
        Draw.text(ctx, ArknightsMusicRenderer.truncate(subStr, maxWidth: tw, font: subFont),
                  x: Int(tx), y: Int(coverRect.minY + 66), font: subFont, color: muted)

        // Live progress bar
        let barRect = CGRect(x: tx, y: coverRect.maxY - 30, width: tw, height: 6)
        fillRounded(ctx, barRect, radius: 3, color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.14))
        let prog = hasLive ? CGFloat(live!.progress) : 0.0
        if prog > 0.005 {
            fillRounded(ctx, CGRect(x: barRect.minX, y: barRect.minY, width: max(6, barRect.width * prog), height: 6),
                        radius: 3, color: cyan)
        }
        if let t = live, hasLive, t.duration > 0.5 {
            let elapsed = t.currentElapsed()
            let fmt: (Double) -> String = { sec in
                let s = max(0, Int(sec.rounded(.down)))
                return String(format: "%d:%02d", s / 60, s % 60)
            }
            let tf = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
            let rightStr = fmt(t.duration)
            let rw = (rightStr as NSString).size(withAttributes: [.font: tf]).width
            Draw.text(ctx, fmt(elapsed), x: Int(tx), y: Int(barRect.maxY + 8), font: tf, color: muted)
            Draw.text(ctx, rightStr, x: Int(barRect.maxX - rw), y: Int(barRect.maxY + 8), font: tf, color: muted)
        }

        // Divider
        let divY = card.minY + 196
        ctx.saveGState()
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.10))
        ctx.setLineWidth(1.0)
        ctx.move(to: CGPoint(x: padX, y: divY))
        ctx.addLine(to: CGPoint(x: card.maxX - 28, y: divY))
        ctx.strokePath()
        ctx.restoreGState()

        // Bottom Half: AI Agents Companion Status (`y: 256 .. 416`)
        Draw.text(ctx, "AI AGENTS · 同桌协作", x: Int(padX), y: Int(divY + 18),
                  font: .monospacedSystemFont(ofSize: 12.0, weight: .bold), color: muted)

        let kinds: [(AgentKind, String, CGColor)] = [
            (.claude, "CLAUDE", amber),
            (.codex,  "CODEX",  cyan),
            (.gemini, "GEMINI", green)
        ]
        let gap: CGFloat = 12.0
        let pillW = (card.width - 56 - gap * 2) / 3.0
        let pillY = divY + 48
        for (i, (kind, name, col)) in kinds.enumerated() {
            let matching = agents.filter { $0.kind == kind }
            let working = matching.contains { $0.isWorking }
            let stStr = working ? "WORKING" : (matching.isEmpty ? "IDLE" : "READY(\(matching.count))")
            let r = CGRect(x: padX + CGFloat(i) * (pillW + gap), y: pillY, width: pillW, height: 78)
            fillRounded(ctx, r, radius: 10, color: working ? col.copy(alpha: 0.16)! : CGColor(red: 1, green: 1, blue: 1, alpha: 0.04))
            strokeRounded(ctx, r, radius: 10, color: working ? col.copy(alpha: 0.85)! : CGColor(red: 1, green: 1, blue: 1, alpha: 0.10), width: working ? 1.5 : 1.0)
            Draw.centeredText(ctx, name, cx: Int(r.midX), y: Int(r.minY + 16),
                              font: .monospacedSystemFont(ofSize: 13.0, weight: .heavy), color: white)
            Draw.centeredText(ctx, stStr, cx: Int(r.midX), y: Int(r.minY + 42),
                              font: .monospacedSystemFont(ofSize: 12.5, weight: .bold), color: working ? col : muted)
        }

        // Clock footer
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss  ·  MM/dd EEEE"
        df.locale = Locale(identifier: "zh_CN")
        Draw.text(ctx, df.string(from: Date()), x: Int(padX), y: Int(card.maxY - 38),
                  font: .monospacedDigitSystemFont(ofSize: 13.5, weight: .semibold), color: muted)
    }

    // MARK: - Helpers

    private func drawGlassCard(_ ctx: CGContext, rect: CGRect) {
        fillRounded(ctx, rect, radius: 16, color: CGColor(red: 0.09, green: 0.10, blue: 0.14, alpha: 0.78))
        strokeRounded(ctx, rect, radius: 16, color: CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.11), width: 1.2)
    }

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

    private func drawCGImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect) {
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }
}
