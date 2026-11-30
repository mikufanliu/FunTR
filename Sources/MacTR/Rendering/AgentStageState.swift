import Foundation

/// Only tool metadata reaches the stage; commands, messages and tool outputs are not displayed.
struct AgentToolSignal: Equatable, Sendable {
    let id: String
    let name: String
    let failed: Bool

    static func latest(in lines: [String], kind: AgentKind) -> AgentToolSignal? {
        var failures = Set<String>()
        for line in lines.reversed() {
            guard let data = line.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            if kind == .codex {
                guard let payload = object["payload"] as? [String: Any],
                      let type = payload["type"] as? String else { continue }
                // A fresh turn must never replay the previous turn's tool.
                if type == "task_started" || type == "user_message" { return nil }
                if ["function_call", "custom_tool_call"].contains(type),
                   let id = payload["call_id"] as? String,
                   let name = payload["name"] as? String {
                    return AgentToolSignal(id: id, name: String(name.prefix(80)), failed: false)
                }
            } else if kind == .gemini {
                let type = object["type"] as? String
                if type == "USER_INPUT" { return nil }
                guard type == "PLANNER_RESPONSE",
                      let stepIdx = object["step_index"] as? Int,
                      let calls = object["tool_calls"] as? [[String: Any]],
                      let last = calls.last,
                      let name = last["name"] as? String else { continue }
                let failed = (object["status"] as? String) == "ERROR"
                return AgentToolSignal(id: "g-\(stepIdx)-\(calls.count - 1)",
                                       name: String(name.prefix(80)), failed: failed)
            } else {
                guard object["isSidechain"] as? Bool != true,
                      let message = object["message"] as? [String: Any] else { continue }
                guard let blocks = message["content"] as? [[String: Any]] else {
                    if object["type"] as? String == "user" { return nil }
                    continue
                }
                for block in blocks.reversed() {
                    let type = block["type"] as? String
                    if type == "tool_result", block["is_error"] as? Bool == true,
                       let id = block["tool_use_id"] as? String { failures.insert(id) }
                    if type == "tool_use", let id = block["id"] as? String,
                       let name = block["name"] as? String {
                        return AgentToolSignal(id: id, name: String(name.prefix(80)), failed: failures.contains(id))
                    }
                }
                if object["type"] as? String == "user",
                   !blocks.contains(where: { $0["type"] as? String == "tool_result" }) { return nil }
            }
        }
        return nil
    }
}

enum AgentStagePhase: String {
    case working = "运行中", waiting = "等待确认", finished = "本轮结束", failed = "工具出错", idle = "待机"

    init(_ entry: AgentEntry) {
        if entry.waitingFor != nil { self = .waiting }
        else if entry.isWorking { self = entry.toolSignal?.failed == true ? .failed : .working }
        else if entry.waiting { self = .finished }
        else { self = .idle }
    }
}

enum AgentToolCategory: Int, CaseIterable, Sendable {
    case read, edit, run, search, unknown

    init(name: String) {
        let name = name.lowercased()
        if name.contains("read") { self = .read }
        else if name.contains("edit") || name.contains("write") || name.contains("patch") { self = .edit }
        else if name.contains("search") || name.contains("find") || name.contains("grep") { self = .search }
        else if name.contains("run") || name.contains("exec") || name.contains("bash") || name.contains("shell") { self = .run }
        else { self = .unknown }
    }

    var label: String { ["READ", "EDIT", "RUN", "SEARCH", "TOOL"][rawValue] }
}

enum EnergyPhase: String {
    case charging = "蓄能", critical = "临界", erupting = "喷发", cooling = "回落"
}

enum SlotComboKind: Equatable, Sendable {
    case jackpot(String)     // 3 identical character cards (e.g. "JACKPOT · 双子猫娘 3X!")
    case trinity             // Gemini + Claude + ChatGPT ("AI 御三家 · TRINITY!")
    case cnAlliance          // 3 Chinese AI models: DeepSeek/Qwen/Kimi/GLM/Doubao ("国产之光 · 羁绊!")
    case twinStars(String)   // Any pair of identical character cards ("TWIN COMBO · 双星 2X!")
    case fullHouse           // 3 distinct cards ("CREW SYNERGY · 满员协同!")

    var badge: String {
        switch self {
        case .jackpot(let name): "JACKPOT · \(name) 3X"
        case .trinity:           "TRINITY · AI御三家"
        case .cnAlliance:        "COMBO · 国产之光"
        case .twinStars(let n):  "2X COMBO · \(n)"
        case .fullHouse:         "SYNERGY · 满员出击"
        }
    }

    var multiplier: String {
        switch self {
        case .jackpot:   "MAX 777×"
        case .trinity:   "SSR 500×"
        case .cnAlliance:"SSR 300×"
        case .twinStars: "SR  200×"
        case .fullHouse: "R   100×"
        }
    }

    var isSuper: Bool {
        switch self {
        case .jackpot, .trinity, .cnAlliance: true
        case .twinStars, .fullHouse: false
        }
    }
}

struct AgentStageState {
    static let threshold = 20
    static let eruptionDuration = 2.4
    static let cooldownDuration = 1.4
    private(set) var phases: [String: AgentStagePhase] = [:]
    private(set) var pulseAt: [String: TimeInterval] = [:]
    private(set) var energy = 0
    var queued: Int { queuedTools.count }
    private var queuedTools: [AgentToolCategory] = []
    private var queuedKinds: [AgentKind] = []
    private var queuedCards: [Int] = []
    private var roundTools: [AgentToolCategory] = []
    private var roundCards: [Int] = []
    private(set) var energySources: [AgentKind] = []
    private(set) var lastPulseKind: AgentKind = .gemini
    private(set) var lastToolCategory: AgentToolCategory = .run
    private(set) var lastToolName: String = "Run"
    private(set) var stopTargets: [AgentToolCategory] = [.unknown, .unknown, .unknown]
    private(set) var stopCardTargets: [Int] = [0, 1, 2]
    private(set) var totalObservedCalls = 0
    private(set) var cycle = 0
    private(set) var eruptions = 0
    private(set) var phase = EnergyPhase.charging
    private(set) var phaseTime = 0.0
    private(set) var fill = 0.0
    private(set) var animationTime = 0.0
    private var lastTime: TimeInterval?
    private var seen: [String: [String]] = [:]
    private var sessionOrder: [String] = []

    mutating func update(_ entries: [AgentEntry], at time: TimeInterval) {
        advance(at: time)
        let ids = Set(entries.map(\.id))
        phases = phases.filter { ids.contains($0.key) }
        pulseAt = pulseAt.filter { ids.contains($0.key) && animationTime - $0.value < 1 }
        for entry in entries {
            phases[entry.id] = AgentStagePhase(entry)
            let tools = entry.recentTools
            guard var known = seen[entry.id] else {
                seen[entry.id] = tools.map(\.id)
                sessionOrder.append(entry.id)
                if sessionOrder.count > 64 { seen.removeValue(forKey: sessionOrder.removeFirst()) }
                continue
            }
            for tool in tools where !known.contains(tool.id) {
                known.append(tool.id)
                pulseAt[entry.id] = animationTime
                lastPulseKind = entry.kind
                totalObservedCalls += 1
                let cat = AgentToolCategory(name: tool.name)
                lastToolCategory = cat
                lastToolName = tool.name
                let cardIdx = Self.pickCardIndex(toolID: tool.id, category: cat, kind: entry.kind, seq: totalObservedCalls)
                if energy < Self.threshold && (phase == .charging || phase == .critical) {
                    energy += 1
                    energySources.append(entry.kind)
                    energySources = Array(energySources.suffix(Self.threshold))
                    roundTools.append(cat)
                    roundTools = Array(roundTools.suffix(3))
                    roundCards.append(cardIdx)
                    roundCards = Array(roundCards.suffix(3))
                    if energy >= 16 { phase = .critical }
                    if energy == Self.threshold { phaseTime = 0; freezeTargets() }
                } else {
                    // shortcut: retain at most two future cycles; use a durable queue for full accounting.
                    if queuedTools.count < Self.threshold * 2 {
                        queuedTools.append(cat)
                        queuedKinds.append(entry.kind)
                        queuedCards.append(cardIdx)
                    }
                }
            }
            seen[entry.id] = Array(known.suffix(256))
        }
    }

    /// Animation consumes bounded elapsed time, never manufactures tool events.
    mutating func advance(at time: TimeInterval) {
        let dt = min(0.15, max(0, time - (lastTime ?? time)))
        lastTime = max(lastTime ?? time, time)
        animationTime += dt
        phaseTime += dt
        let target = phase == .erupting || phase == .cooling ? 0 : Double(energy) / Double(Self.threshold)
        fill += (target - fill) * min(1, dt * 8)
        if phase == .critical && energy == Self.threshold && phaseTime >= 1 {
            phase = .erupting; phaseTime = 0; eruptions += 1
        } else if phase == .erupting && phaseTime >= Self.eruptionDuration {
            phase = .cooling; phaseTime = 0
        } else if phase == .cooling && phaseTime >= Self.cooldownDuration {
            cycle += 1
            energy = min(Self.threshold, queuedTools.count)
            roundTools = Array(queuedTools.prefix(energy).suffix(3))
            roundCards = Array(queuedCards.prefix(energy).suffix(3))
            energySources = Array(queuedKinds.prefix(energy))
            queuedTools.removeFirst(energy)
            queuedKinds.removeFirst(min(energy, queuedKinds.count))
            queuedCards.removeFirst(min(energy, queuedCards.count))
            if energy == Self.threshold { freezeTargets() }
            phase = energy >= 16 ? .critical : .charging
            phaseTime = 0
        }
    }

    private mutating func freezeTargets() {
        stopTargets = Array(repeating: .unknown, count: max(0, 3-roundTools.count)) + roundTools
        if stopTargets.count == 3 && Set(stopTargets).count == 1 {
            // 3 identical tool categories -> guarantee a 3-of-a-kind character JACKPOT!
            let c = (stopTargets[0].rawValue + cycle) % 9
            stopCardTargets = [c, c, c]
        } else {
            let fallback = stopTargets.enumerated().map { ($0.element.rawValue * 2 + $0.offset * 3 + cycle) % 9 }
            stopCardTargets = roundCards.count == 3 ? roundCards : fallback
        }
    }

    static func pickCardIndex(toolID: String, category: AgentToolCategory, kind: AgentKind, seq: Int) -> Int {
        // Walk through all 9 heroines evenly as tools fire, shifted by category & kind so all 9 appear frequently!
        let kindShift = kind == .gemini ? 0 : (kind == .codex ? 3 : 6)
        return (seq + category.rawValue * 2 + kindShift) % 9
    }

    /// Maps the 3 reel stop targets to 3 AI Crew Pass heroine cards (indices 0..<9),
    /// and evaluates the resulting Slot Machine Combo!
    var stopCardIndices: [Int] {
        stopCardTargets
    }

    var activeCombo: SlotComboKind {
        let cards = stopCardTargets.map { CrewPassAsset.card(at: $0) }
        let keys = cards.map(\.key)
        let names = cards.map(\.name)
        if keys[0] == keys[1] && keys[1] == keys[2] {
            return .jackpot(names[0])
        }
        let keySet = Set(keys)
        if keySet == Set(["gemini", "claude", "gpt"]) {
            return .trinity
        }
        let cnPool: Set<String> = ["deepseek", "qwen", "kimi", "glm", "doubao"]
        if keySet.count == 3 && keySet.isSubset(of: cnPool) {
            return .cnAlliance
        }
        if keys[0] == keys[1] || keys[0] == keys[2] {
            return .twinStars(names[0])
        }
        if keys[1] == keys[2] {
            return .twinStars(names[1])
        }
        return .fullHouse
    }

    var pressure: Double {
        phase == .erupting ? max(0, 1-phaseTime/Self.eruptionDuration)
            : phase == .cooling ? 0 : Double(energy)/Double(Self.threshold)
    }

    static func colorIndex(_ id: String) -> Int {
        let hash = id.utf8.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        return Int(hash % 4)
    }
}

/// Reads only newly appended, complete records; attachment and truncation establish a baseline.
struct AgentToolFeed {
    private(set) var tools: [AgentToolSignal] = []
    private var offset: UInt64?
    private var discardPartial = false

    mutating func read(path: String, kind: AgentKind) -> [AgentToolSignal] {
        guard let file = FileHandle(forReadingAtPath: path) else { return tools }
        defer { try? file.close() }
        guard let end = try? file.seekToEnd() else { return tools }
        guard let previous = offset, end >= previous else {
            offset = end
            tools = []
            if end > 0 {
                try? file.seek(toOffset: end - 1)
                discardPartial = (try? file.read(upToCount: 1))?.first != 10
            }
            return tools
        }
        guard end > previous else { return tools }
        // shortcut: scan at most 256 KiB per poll and retain 128 calls; bursts beyond that can be missed.
        let start = max(previous, end > 262144 ? end - 262144 : 0)
        try? file.seek(toOffset: start)
        guard let data = try? file.read(upToCount: Int(end - start)),
              let newline = data.lastIndex(of: 10) else { return tools }
        offset = start + UInt64(newline) + 1
        var body = data.prefix(through: newline)
        if discardPartial || start > previous {
            if let first = body.firstIndex(of: 10) { body = body.suffix(from: body.index(after: first)) }
            discardPartial = false
        }
        for bytes in body.split(separator: 10) {
            guard let line = String(data: Data(bytes), encoding: .utf8) else { continue }
            // Parsing is limited to tool metadata; arguments and results never leave this reader.
            for tool in AgentToolSignal.calls(in: line, kind: kind) where !tools.contains(where: { $0.id == tool.id }) {
                tools.append(tool)
            }
        }
        tools = Array(tools.suffix(128))
        return tools
    }
}

extension AgentToolSignal {
    static func calls(in line: String, kind: AgentKind) -> [Self] {
        let keyword = kind == .codex ? "call_id" : (kind == .gemini ? "tool_calls" : "tool_use")
        guard line.contains(keyword),
              let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        if kind == .codex {
            guard let p = object["payload"] as? [String: Any],
                  ["function_call", "custom_tool_call"].contains(p["type"] as? String ?? ""),
                  let id = p["call_id"] as? String, let name = p["name"] as? String else { return [] }
            return [.init(id: String(id.prefix(200)), name: String(name.prefix(80)), failed: false)]
        }
        if kind == .gemini {
            guard object["type"] as? String == "PLANNER_RESPONSE",
                  let stepIdx = object["step_index"] as? Int,
                  let calls = object["tool_calls"] as? [[String: Any]] else { return [] }
            return calls.enumerated().compactMap { idx, call in
                guard let name = call["name"] as? String else { return nil }
                return .init(id: "g-\(stepIdx)-\(idx)", name: String(name.prefix(80)), failed: false)
            }
        }
        guard object["isSidechain"] as? Bool != true,
              let message = object["message"] as? [String: Any],
              let blocks = message["content"] as? [[String: Any]] else { return [] }
        return blocks.compactMap { block in
            guard block["type"] as? String == "tool_use", let id = block["id"] as? String,
                  let name = block["name"] as? String else { return nil }
            return .init(id: String(id.prefix(200)), name: String(name.prefix(80)), failed: false)
        }
    }
}

/// Presentation-only motion. Energy and targets are owned exclusively by AgentStageState.
struct AgentStageMotion {
    static let stopTimes = [1.05, 1.50, 1.95]
    static let spinTurns = [2.0, 3.0, 4.0]
    static let reelRatio = 1.2 * 28/32
    static let reelPermutations: [[Int]] = [
        [0, 1, 2, 3, 4, 5, 6, 7, 8],
        [3, 7, 1, 5, 0, 8, 2, 6, 4],
        [6, 2, 8, 1, 7, 3, 5, 0, 4]
    ]
    static func slotPosition(reel: Int, cardIndex: Int) -> Int {
        let perm = reelPermutations[reel % 3]
        return perm[cardIndex % perm.count]
    }
    private(set) var wheelAngle = 0.0
    private(set) var reelAngles = [0.0, 1.18, 2.75]
    private(set) var stopped = [false, false, false]
    private(set) var latch = 0.0
    private(set) var turbineAngle = 0.0
    private(set) var turbineRPM = 0
    private var stopCycle: Int?
    private var heldCycle: Int?
    private var starts = [0.0, 0.0, 0.0]
    private var ends = [0.0, 0.0, 0.0]
    private var previousTime = 0.0

    mutating func advance(state: AgentStageState, working: Bool, reducedMotion: Bool) {
        let dt = max(0, state.animationTime-previousTime)
        previousTime = state.animationTime
        if heldCycle != state.cycle {
            stopCycle = nil
            heldCycle = state.cycle
            stopped = [false, false, false]
        }
        let full = state.energy == 20 && state.phase == .critical
        let erupting = state.phase == .erupting
        let faceCount = Double(max(1, CrewPassAsset.cards.count)) // 9 heroine faces per drum
        if erupting && stopCycle != state.cycle {
            stopCycle = state.cycle
            starts = reelAngles
            ends = (0..<3).map { i in
                let start = starts[i]
                let cardIdx = state.stopCardIndices[i]
                let slotIdx = Self.slotPosition(reel: i, cardIndex: cardIdx)
                let target = -Double(slotIdx) * 2 * Double.pi / faceCount
                var delta = atan2(sin(target-start), cos(target-start))
                if delta < 0 { delta += 2 * Double.pi }
                return start + Self.spinTurns[i] * 2 * Double.pi + delta
            }
        }
        let turning = working || full || erupting
        if turning && !reducedMotion {
            // Smooth, readable cruise speed during charging, with distinct speed ratios + asynchronous cadence modulation per reel!
            let recentPulse = state.pulseAt.values.map { max(0, 1 - (state.animationTime - $0) / 0.40) }.max() ?? 0
            let pulseKick = recentPulse * 0.16
            let boost = erupting ? 0.50 : (full ? 0.22 : state.pressure * 0.08)
            let delta = dt * (0.08 + boost + pulseKick)
            wheelAngle += delta
            if !erupting && state.phase != .cooling {
                let baseSpeeds = [0.72, 1.15, 1.68]
                let phaseOffsets = [0.0, 2.1, 4.3]
                for i in 0..<3 {
                    let wave = 1.0 + 0.28 * sin(state.animationTime * (1.3 + Double(i) * 0.45) + phaseOffsets[i])
                    reelAngles[i] += delta * 2.6 * Self.reelRatio * baseSpeeds[i] * wave
                }
            }
        }
        // Jet-driven impulse turbine speed: idles with system pressure, surges to 9980 RPM when blasted by the jet.
        let jetSurge: Double
        if erupting {
            jetSurge = 1.0
        } else if full {
            jetSurge = 0.45 + 0.35 * min(1, state.phaseTime)
        } else if state.phase == .cooling {
            jetSurge = max(0, 1 - state.phaseTime / AgentStageState.cooldownDuration) * 0.55
        } else {
            jetSurge = (working ? 0.14 : 0.04) + state.pressure * 0.28
        }
        turbineRPM = reducedMotion ? (erupting ? 9980 : Int(480 + state.pressure * 1800))
            : min(9980, Int(420 + jetSurge * 9560))
        if !reducedMotion {
            turbineAngle += dt * (1.2 + jetSurge * 28.0)
        }
        if stopCycle != nil {
            if erupting {
                for i in 0..<3 {
                    let u = min(1, max(0, state.phaseTime / Self.stopTimes[i]))
                    // Fast jet-driven spin that smoothly brakes into the target slot.
                    let eased = 1 - pow(1 - u, 2.2)
                    if !reducedMotion || u == 1 {
                        reelAngles[i] = starts[i] + (ends[i] - starts[i]) * eased
                    }
                    stopped[i] = u == 1
                }
                latch = min(1, max(0, (state.phaseTime - Self.stopTimes[2]) / 0.12))
            } else if state.phase == .cooling {
                reelAngles = ends
                latch = max(0, 1 - state.phaseTime / 0.8)
                if latch == 0 { stopped = [false, false, false] } else { stopped = [true, true, true] }
            }
        } else {
            latch = 0
        }
    }
}

/// Used by live rendering and tests. Switching artwork never replaces this shared scene.
struct AgentStageScene {
    private(set) var state = AgentStageState()
    private(set) var motion = AgentStageMotion()

    mutating func update(_ entries: [AgentEntry], at time: TimeInterval, reducedMotion: Bool) {
        state.update(entries, at: time)
        motion.advance(state: state, working: entries.contains(where: { $0.isWorking }), reducedMotion: reducedMotion)
    }

    static func demoEntries(at time: TimeInterval) -> [AgentEntry] {
        let cycle = Int(max(0, time)/16)
        let beat = max(0, time).truncatingRemainder(dividingBy: 16)
        let count = min(20, Int(beat/0.4))
        let names = ["Read", "Edit", "Run", "Search", "Tool"]
        let kinds: [AgentKind] = [.gemini, .codex, .claude, .gemini]
        return (0..<4).map { i in
            let calls = (0..<count).filter { $0%4 == i }.map {
                AgentToolSignal(id: "demo-\(cycle)-\($0)", name: names[($0+cycle)%names.count], failed: false)
            }
            return AgentEntry(kind: kinds[i], id: "demo-\(i)", project: nil,
                              message: nil, secondsSinceActive: 0, waiting: beat > 8.1, flash: false,
                              isWorking: beat <= 8.1, stepCurrent: nil, stepTotal: nil, stepText: nil,
                              toolSignal: calls.last, recentTools: calls)
        }
    }
}
