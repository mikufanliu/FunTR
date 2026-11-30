// CyberBartenderRenderer.swift — Theme 2: VA-11 Hall-A Cyberpunk Bartender Lounge & Project Cockpit
//
// Full-screen 1920 × 480 real-time cyberpunk lounge combining:
//   1. Hand-crafted VA-11 Hall-A bar backdrop (`CyberBartenderAsset.loungeBackdrop`) with 5 seated AI heroines,
//      cleaned top holographic project monitors, cleaned comic speech bubbles, and retro neon Jukebox
//   2. Live 5-Seat Project Cockpit + All 9 AI Crew Pass Heroines (`CrewPassAsset.cards`) rotation & portrait badges
//   3. Crisp real-time Chinese/monospaced Project Names, Status Lines, and Segmented Neon Progress Bars inside
//      the 5 top holographic monitors
//   4. Dynamic witty Chinese dialogue inside the 5 white comic speech bubbles (reflecting waiting/working/erupting
//      states + character signature lines from `ai-crew-pass`)
//   5. Fizzy rising neon bubbles & shimmering liquid levels inside the 5 bar counter cocktail glasses + bottom-center
//      Bar Order / Combo Ticker Plaque with `CyberBartenderAsset.shakerEmblem`
//   6. Live 10-band neon equalizer spectrum + floating musical notes (`♪ ♫`) inside the far-right Retro Jukebox
//   7. Diagonal neon rain streaks and flickering city neon reflections outside the left cyberpunk window

import AppKit
import CoreGraphics
import Foundation

final class CyberBartenderRenderer {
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
            defaultCardIndex: 0, // 1·GM 双子猫娘
            screenRect: CGRect(x: 342, y: 25, width: 190, height: 85),
            bubbleRect: CGRect(x: 186, y: 95, width: 154, height: 64),
            glassRect:  CGRect(x: 504, y: 292, width: 46, height: 42),
            drinkName:  "星云紫猫马天尼",
            neonColor:  (0.75, 0.36, 1.00)
        ),
        SeatLayout(
            index: 1,
            defaultCardIndex: 1, // 2·CL 暖橘娘
            screenRect: CGRect(x: 604, y: 25, width: 190, height: 85),
            bubbleRect: CGRect(x: 530, y: 112, width: 154, height: 66),
            glassRect:  CGRect(x: 728, y: 306, width: 44, height: 38),
            drinkName:  "暖橘琥珀古典酒",
            neonColor:  (1.00, 0.54, 0.16)
        ),
        SeatLayout(
            index: 2,
            defaultCardIndex: 2, // 3·GPT 白龙娘
            screenRect: CGRect(x: 872, y: 25, width: 192, height: 85),
            bubbleRect: CGRect(x: 806, y: 120, width: 144, height: 62),
            glassRect:  CGRect(x: 882, y: 232, width: 32, height: 38),
            drinkName:  "绯红龙息高脚杯",
            neonColor:  (0.10, 0.94, 0.98)
        ),
        SeatLayout(
            index: 3,
            defaultCardIndex: 3, // 4·DS 鲸鱼娘
            screenRect: CGRect(x: 1152, y: 25, width: 192, height: 85),
            bubbleRect: CGRect(x: 1116, y: 121, width: 123, height: 62),
            glassRect:  CGRect(x: 1144, y: 308, width: 38, height: 36),
            drinkName:  "深海蓝鲸冰特调",
            neonColor:  (0.24, 0.68, 1.00)
        ),
        SeatLayout(
            index: 4,
            defaultCardIndex: 7, // 8·GK 金发娘
            screenRect: CGRect(x: 1422, y: 25, width: 192, height: 85),
            bubbleRect: CGRect(x: 1397, y: 125, width: 110, height: 50),
            glassRect:  CGRect(x: 1476, y: 318, width: 42, height: 22),
            drinkName:  "霓虹绯粉宽口杯",
            neonColor:  (1.00, 0.22, 0.62)
        ),
    ]

    // Signature lines for all 9 AI Crew Pass heroines (from fanhuayishiy/ai-crew-pass)
    private static let signatureQuotes: [(line1: String, line2: String)] = [
        ("认真思考，偶尔摸鱼～", "喵呜！这杯紫猫特调超赞✨"), // 0: 双子猫娘 (GM)
        ("把复杂的问题一点点说清", "周五前一定稳稳发版上线！"), // 1: 暖橘娘 (CL)
        ("今天也在努力装作很懂✨", "数据表明成功率高达 98.7%"), // 2: 白龙娘 (GPT)
        ("潜入深海，打捞每一行灵感", "电子蓝鲸也会梦见沙丁鱼吗？"), // 3: 鲸鱼娘 (DS)
        ("通义万象，千问不倒～", "来杯杭州桂花赛博冷萃吧☕"),   // 4: 千问娘 (QW)
        ("抬头看星星，低头捡灵感✨", "长文本特调，一口气读完！"), // 5: 月白娘 (KM)
        ("清言巧语，智谱新篇～", "大耳朵捕捉到主人的新需求啦"), // 6: 阔耳狐娘 (GLM)
        ("ERROR 404: 加班动力未找到", "哼，才不是特意为你调的酒！"), // 7: 金发娘 (GK)
        ("元气满满，随时待命出击！", "甜甜的豆包特调来咯～🍹"),     // 8: 豆包 (DB)
    ]

    private static let fallbackProjects: [String] = [
        "FunTR", "awserver", "knight-server", "web-service", "aw-testkit",
        "asuka", "lens-cli", "aw_protocol", "script-kit"
    ]

    func draw(_ ctx: CGContext, entries agents: [AgentEntry], scene: AgentStageScene,
              audioPlaying: Bool, demo: Bool, reducedMotion: Bool) {
        let state = scene.state
        let t = state.animationTime
        let release = state.phase == .erupting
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

        // 4. Draw the 5 Top Holographic Project Screens & 5 Comic Speech Bubbles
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

        // 5. Live Glowing Cocktail Glasses on the Counter + Bottom-Center Bar Order & 9-Heroine Roster Plaque
        drawCounterCocktailGlasses(
            ctx,
            seatBindings: seatBindings,
            state: state,
            time: t,
            pressure: pressure,
            release: release,
            reducedMotion: reducedMotion
        )
        drawBottomBarOrderTickerPlaque(
            ctx,
            agents: agents,
            state: state,
            time: t,
            working: working,
            anyWaiting: anyWaiting,
            release: release
        )

        // 6. Live Retro Jukebox 10-Band Equalizer Spectrum & Floating Notes on the Far Right (x: 1675..1900)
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
        // Prioritize active/working/waiting sessions first
        let sorted = agents.sorted { a, b in
            if a.isWorking != b.isWorking { return a.isWorking }
            if a.waiting != b.waiting { return a.waiting }
            return a.secondsSinceActive < b.secondsSinceActive
        }

        // Rotate through the remaining heroines every 6 seconds so all 9 heroines (0..<9) appear across the 5 seats
        let rotStep = Int(max(0, time) / 6.0)
        let extraHeroines = [4, 5, 6, 8, 0, 1, 2, 3, 7] // QW, KM, GLM, DB + main 5

        var bindings: [SeatBinding] = []
        var usedCardIndices = Set<Int>()

        for seat in Self.seats {
            let entry: AgentEntry? = seat.index < sorted.count ? sorted[seat.index] : nil

            // Pick which of the 9 CrewPassAsset heroines badges this seat
            let cardIdx: Int
            if let entry {
                // Map agent kind + seat to heroine card, rotating secondary heroines when multiple sessions share a kind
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
                // When fewer than 5 live sessions exist, cycle the remaining seats through the other AI Crew Pass heroines
                // (千问娘 QW, 月白娘 KM, 阔耳狐娘 GLM, 豆包 DB, plus the seat's default heroine)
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

        // Diagonal falling neon rain streaks outside the window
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

        // Subtle flickering neon sign glow on the window glass ("KIRIRIN Light")
        let flicker = 0.12 + 0.08 * sin(time * (working ? 11.0 : 4.5))
        circle(ctx, CGPoint(x: 68, y: 56), 44, popCyan.copy(alpha: CGFloat(flicker))!)
        circle(ctx, CGPoint(x: 162, y: 92), 36, popPink.copy(alpha: CGFloat(flicker * 0.9))!)

        ctx.restoreGState()

        // Top-left Cyberpunk Bar Neon Header Badge
        chamferPlaque(
            ctx,
            CGRect(x: 16, y: 12, width: 212, height: 26),
            text: release ? "🍸 VA-11 HALL-A · 满能干杯!" : "🍸 VA-11 HALL-A · 赛博调酒馆",
            fillCol: inkBlack.copy(alpha: 0.90)!,
            borderCol: release ? popYellow : popPink,
            textCol: release ? popYellow : popCyan,
            size: 11.5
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

        // Pulse border glow when this seat is actively working or waiting for confirmation
        if binding.isWaiting {
            let pulse = 0.55 + 0.40 * sin(time * 9.0)
            stroke(ctx, r.insetBy(dx: -1.5, dy: -1.5), radius: 6, color: popYellow.copy(alpha: CGFloat(pulse))!, width: 2.6)
        } else if binding.isWorking || release {
            let pulse = 0.45 + 0.35 * sin(time * 6.5 + Double(seat.index))
            stroke(ctx, r.insetBy(dx: -1.0, dy: -1.0), radius: 6, color: neon.copy(alpha: CGFloat(pulse))!, width: 2.0)
        }

        // Circular Heroine Portrait Avatar Badge on the top-left of the holographic screen
        let avatarRect = CGRect(x: r.minX + 6, y: r.minY + 5, width: 24, height: 24)
        ctx.saveGState()
        ctx.addPath(CGPath(ellipseIn: avatarRect, transform: nil))
        ctx.clip()
        drawCGImage(ctx, card.image, in: avatarRect.insetBy(dx: -2, dy: -3))
        ctx.restoreGState()
        ring(ctx, CGPoint(x: avatarRect.midX, y: avatarRect.midY), 12,
             binding.isWaiting ? popYellow : (binding.isWorking ? popCyan : brandCol), 1.8)

        // Row 1: Heroine Tag (`1·GM 双子猫娘`) + Live Project Name (`PROJECT: FunTR`)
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

        // Subtle heroine name + drink subtitle right under project name
        Draw.text(
            ctx,
            "\(card.name) · \(seat.drinkName)",
            x: Int(r.minX + 34),
            y: Int(r.minY + 19),
            font: .systemFont(ofSize: 9.0, weight: .semibold),
            color: neon.copy(alpha: 0.92)!
        )

        // Row 2: Live Status Line (left of the hologram mascot icon)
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

        // Row 3: Progress label + Percentage readout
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

        // Row 4: Segmented Neon Progress Bar inside the bottom of the Holographic Screen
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

    // MARK: - 3. Middle 5 Comic Speech Bubbles (Witty Live Chinese Lines)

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
                line2 = "已连击 \(state.energy)/20 步!"
            }
            highlightColor = CGColor(red: 0.10, green: 0.34, blue: 0.62, alpha: 1)
        } else {
            // Rotate between character signature lines and cozy bartender lines
            let showAlt = Int(time / 5.0 + Double(seat.index)) % 2 == 1
            if showAlt {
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

            // Shimmering liquid surface wave inside the glass
            let fillRatio = CGFloat(0.45 + 0.45 * (binding.progressPct / 100.0))
            let waveOffset = reducedMotion ? 0.0 : CGFloat(sin(time * 5.5 + Double(seat.index) * 1.4) * 1.8)
            let surfaceY = g.maxY - g.height * fillRatio + waveOffset

            // Glowing liquid meniscus line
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

            // Rising fizzy neon bubbles inside and slightly above each cocktail glass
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
                                                working: Bool, anyWaiting: Bool, release: Bool) {
        let energyVal = (release || state.phase == .cooling) ? 20 : state.energy
        let combo = state.activeCombo

        // Main Bar Order & Combo Ticker Plaque on the front brass bar apron (y: 432..470)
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

        // Draw the high-detail gpt-image-2 Cocktail Shaker & Mixing Console Emblem on the left of the plaque!
        let shakerRect = CGRect(x: plaqueRect.minX - 18, y: plaqueRect.minY - 14, width: 56, height: 56)
        drawCGImage(ctx, CyberBartenderAsset.shakerEmblem, in: shakerRect)

        // Left section: Bar Special Energy & Active Recipe Combo
        let tickerText = release
            ? "🍹 吧台满能爆发: 20/20 · 特调出杯: \(combo.badge) (\(combo.multiplier)) ★"
            : "🍹 吧台特调蓄能: \(String(format: "%02d", energyVal))/20 · 当前配方: \(combo.badge) (\(combo.multiplier))"
        Draw.text(
            ctx,
            tickerText,
            x: Int(plaqueRect.minX + 44),
            y: Int(plaqueRect.minY + 6),
            font: .monospacedSystemFont(ofSize: 12.5, weight: .bold),
            color: release ? popYellow : comicWhite
        )

        // 20-step Neon Cocktail Shaker Energy Bar along the bottom of the plaque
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
        // so all 9 heroines (双子猫娘, 暖橘娘, 白龙娘, 鲸鱼娘, 千问娘, 月白娘, 阔耳狐娘, 金发娘, 豆包) are always visible!
        let rosterStartX = plaqueRect.minX + 538
        let slotW: CGFloat = 68.0
        for idx in 0..<CrewPassAsset.cards.count {
            let card = CrewPassAsset.card(at: idx)
            let bx = rosterStartX + CGFloat(idx) * slotW
            let pillRect = CGRect(x: bx, y: plaqueRect.minY + 5, width: slotW - 4, height: 28)
            let isStopTarget = state.stopCardIndices.contains(idx)
            let brandCol = CGColor(red: card.brandColor.r, green: card.brandColor.g, blue: card.brandColor.b, alpha: 1)

            fill(ctx, pillRect, radius: 5, color: (isStopTarget && release ? popYellow : brandCol).copy(alpha: 0.24)!)
            stroke(ctx, pillRect, radius: 5,
                   color: isStopTarget ? (release ? popYellow : popCyan) : brandCol.copy(alpha: 0.75)!,
                   width: isStopTarget ? 1.8 : 1.1)

            // Mini circular portrait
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
                color: isStopTarget ? popYellow : comicWhite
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
        // The Jukebox spectrum window in `loungeBackdrop` sits at x: 1714..1852, y: 270..346
        let specRect = CGRect(x: 1714, y: 270, width: 138, height: 76)
        let activeAudio = audioPlaying || working || release

        // Top Jukebox Header Badge
        chamferPlaque(
            ctx,
            CGRect(x: 1682, y: 118, width: 210, height: 24),
            text: audioPlaying ? "🎵 JUKEBOX · BGM PLAYING" : (working ? "🎵 JUKEBOX · SYNTH MIX" : "🎵 JUKEBOX · LO-FI CHILL"),
            fillCol: inkBlack.copy(alpha: 0.90)!,
            borderCol: activeAudio ? popPink : popCyan,
            textCol: activeAudio ? popYellow : comicWhite,
            size: 10.5
        )

        // 10-Band Neon Equalizer Bars inside `specRect`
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

        // Floating Musical Notes (`♪`, `♫`) rising from the Jukebox when active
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
