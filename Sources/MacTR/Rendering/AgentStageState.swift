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

struct AgentStageState {
    static let threshold = 20
    static let eruptionDuration = 2.4
    static let cooldownDuration = 1.4
    private(set) var phases: [String: AgentStagePhase] = [:]
    private(set) var pulseAt: [String: TimeInterval] = [:]
    private(set) var energy = 0
    var queued: Int { queuedTools.count }
    private var queuedTools: [AgentToolCategory] = []
    private var roundTools: [AgentToolCategory] = []
    private(set) var stopTargets: [AgentToolCategory] = [.unknown, .unknown, .unknown]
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
                if energy < Self.threshold && (phase == .charging || phase == .critical) {
                    energy += 1
                    roundTools.append(AgentToolCategory(name: tool.name))
                    roundTools = Array(roundTools.suffix(3))
                    if energy >= 16 { phase = .critical }
                    if energy == Self.threshold { phaseTime = 0; freezeTargets() }
                } else {
                    // shortcut: retain at most two future cycles; use a durable queue for full accounting.
                    if queuedTools.count < Self.threshold * 2 { queuedTools.append(AgentToolCategory(name: tool.name)) }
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
            queuedTools.removeFirst(energy)
            if energy == Self.threshold { freezeTargets() }
            phase = energy >= 16 ? .critical : .charging
            phaseTime = 0
        }
    }

    private mutating func freezeTargets() {
        stopTargets = Array(repeating: .unknown, count: max(0, 3-roundTools.count)) + roundTools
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
        guard line.contains(kind == .codex ? "call_id" : "tool_use"),
              let data = line.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        if kind == .codex {
            guard let p = object["payload"] as? [String: Any],
                  ["function_call", "custom_tool_call"].contains(p["type"] as? String ?? ""),
                  let id = p["call_id"] as? String, let name = p["name"] as? String else { return [] }
            return [.init(id: String(id.prefix(200)), name: String(name.prefix(80)), failed: false)]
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
    static let stopTimes = [0.48, 0.70, 0.90]
    static let reelRatio = 1.2 * 28/32
    private(set) var wheelAngle = 0.0
    private(set) var reelAngles = [0.0, 0.42, 0.84]
    private(set) var stopped = [false, false, false]
    private(set) var latch = 0.0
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
        if full && stopCycle != state.cycle {
            stopCycle = state.cycle
            starts = reelAngles
            ends = zip(starts, state.stopTargets).map { start, category in
                let target = -Double(category.rawValue)*2*Double.pi/Double(AgentToolCategory.allCases.count)
                let delta = atan2(sin(target-start), cos(target-start))
                return start + delta
            }
        }
        let turning = working && stopCycle == nil || full && state.phaseTime < Self.stopTimes[2]
        if turning && !reducedMotion {
            let delta = dt*(0.018 + state.pressure*state.pressure*0.11)
            wheelAngle += delta
            if stopCycle == nil { reelAngles = reelAngles.map { $0+delta*10*Self.reelRatio } }
        }
        if stopCycle != nil {
            if full {
                for i in 0..<3 {
                    let u = min(1, max(0, state.phaseTime/Self.stopTimes[i]))
                    // Reduced motion keeps a fixed cylinder until the semantic stop, then shows its target.
                    if !reducedMotion || u == 1 { reelAngles[i] = starts[i]+(ends[i]-starts[i])*u*u*(3-2*u) }
                    stopped[i] = u == 1
                }
                latch = min(1, max(0, (state.phaseTime-Self.stopTimes[2])/0.08))
            } else if state.phase == .erupting {
                reelAngles = ends
                stopped = [true, true, true]
                latch = 1
            } else if state.phase == .cooling {
                latch = max(0, 1-state.phaseTime/0.8)
                if latch == 0 { stopped = [false, false, false] }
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
        return (0..<4).map { i in
            let calls = (0..<count).filter { $0%4 == i }.map {
                AgentToolSignal(id: "demo-\(cycle)-\($0)", name: names[($0+cycle)%names.count], failed: false)
            }
            return AgentEntry(kind: i%2 == 0 ? .codex : .claude, id: "demo-\(i)", project: nil,
                              message: nil, secondsSinceActive: 0, waiting: beat > 8.1, flash: false,
                              isWorking: beat <= 8.1, stepCurrent: nil, stepTotal: nil, stepText: nil,
                              toolSignal: calls.last, recentTools: calls)
        }
    }
}
