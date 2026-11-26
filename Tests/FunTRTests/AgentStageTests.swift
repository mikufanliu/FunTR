import XCTest
import CoreGraphics
@testable import FunTR

final class AgentStageTests: XCTestCase {
    private func entry(_ id: String = "session", working: Bool = true, waiting: Bool = false,
                       blocked: String? = nil, tool: AgentToolSignal? = nil,
                       tools: [AgentToolSignal] = []) -> AgentEntry {
        AgentEntry(kind: .codex, id: id, project: "same-project", message: "never shown",
                   secondsSinceActive: 0, waiting: waiting, flash: false, isWorking: working,
                   stepCurrent: nil, stepTotal: nil, stepText: nil, waitingFor: blocked,
                   toolSignal: tool, recentTools: tools)
    }

    func testPollingDoesNotReplayOrDoubleCount() {
        let tool = AgentToolSignal(id: "call-1", name: "Read", failed: false)
        var state = AgentStageState()
        state.update([entry(tool: tool, tools: [tool])], at: 0)
        state.update([entry(tool: tool, tools: [tool])], at: 2)
        XCTAssertEqual(state.energy, 0)
        XCTAssertTrue(state.pulseAt.isEmpty)
        let next = AgentToolSignal(id: "call-2", name: "Read", failed: false)
        state.update([entry(tool: next, tools: [next])], at: 4)
        state.update([entry(tool: next, tools: [next])], at: 6)
        XCTAssertEqual(state.energy, 1)
        XCTAssertEqual(state.pulseAt["session"], 0.3)
        state.update([], at: 8)
        XCTAssertTrue(state.phases.isEmpty)
        state.update([entry(tool: next, tools: [next])], at: 10)
        XCTAssertEqual(state.energy, 1)
    }

    func testWaitingFinishedFailureAndIndependentSessions() {
        XCTAssertEqual(AgentStagePhase(entry(blocked: "approval")), .waiting)
        XCTAssertEqual(AgentStagePhase(entry(working: false, waiting: true)), .finished)
        XCTAssertEqual(AgentStagePhase(entry(working: false)), .idle)
        XCTAssertEqual(AgentStagePhase(entry(tool: .init(id: "bad", name: "Bash", failed: true))), .failed)
        var state = AgentStageState()
        state.update([entry("a"), entry("b", working: false, waiting: true)], at: 0)
        XCTAssertEqual(state.phases.count, 2)
        XCTAssertEqual(state.phases["a"], .working)
        XCTAssertEqual(state.phases["b"], .finished)
    }

    func testCodexMetadataIgnoresContentAndTurnBoundary() {
        let call = #"{"payload":{"type":"function_call","call_id":"c1","name":"functions.exec","arguments":"private command"}}"#
        XCTAssertEqual(AgentToolSignal.latest(in: ["broken JSON", call], kind: .codex),
                       .init(id: "c1", name: "functions.exec", failed: false))
        XCTAssertNil(AgentToolSignal.latest(in: [call, #"{"payload":{"type":"task_started"}}"#], kind: .codex))
    }

    func testClaudeErrorIsMatchedToItsCall() {
        let call = #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"c1","name":"Bash"}]}}"#
        let error = #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"c1","is_error":true,"content":"private output"}]}}"#
        XCTAssertEqual(AgentToolSignal.latest(in: [call, error], kind: .claude),
                       .init(id: "c1", name: "Bash", failed: true))
        XCTAssertNil(AgentToolSignal.latest(in: [call, error, #"{"type":"user","message":{"content":"new turn"}}"#], kind: .claude))
    }
    private func calls(_ count: Int, session: String = "s") -> AgentEntry {
        var e = entry(session)
        e.recentTools = (0..<count).map { .init(id: "call-\($0)", name: "Read", failed: false) }
        return e
    }

    private func advance(_ state: inout AgentStageState, from: Double, duration: Double) {
        for i in 1...Int(duration * 20) { state.advance(at: from + Double(i) / 20) }
    }

    func testBaselineDedupAndStateChanges() {
        var state = AgentStageState()
        state.update([calls(10)], at: 0)
        state.update([calls(10)], at: 0.1)
        XCTAssertEqual(state.energy, 0)
        state.update([calls(13)], at: 0.2)
        XCTAssertEqual(state.energy, 3)
        var updated = calls(13)
        updated.recentTools[12] = .init(id: "call-12", name: "Updated", failed: true)
        updated = AgentEntry(kind: updated.kind, id: updated.id, project: nil, message: nil,
                             secondsSinceActive: 0, waiting: true, flash: false, isWorking: false,
                             stepCurrent: nil, stepTotal: nil, stepText: nil, recentTools: updated.recentTools)
        state.update([updated], at: 0.3)
        XCTAssertEqual(state.energy, 3)
        state.update([], at: 0.4)
        state.update([calls(13)], at: 0.5)
        XCTAssertEqual(state.energy, 3)
    }

    func testThresholdSingleEruptionQueueAndCooldown() {
        var state = AgentStageState()
        state.update([calls(0)], at: 0)
        state.update([calls(20)], at: 0.1)
        XCTAssertEqual(state.phase, .critical)
        XCTAssertEqual(state.eruptions, 0)
        advance(&state, from: 0.1, duration: 1.1)
        XCTAssertEqual(state.phase, .erupting)
        XCTAssertEqual(state.eruptions, 1)
        state.update([calls(25)], at: 1.25)
        XCTAssertEqual(state.queued, 5)
        state.update([calls(25)], at: 1.3)
        XCTAssertEqual(state.queued, 5)
        advance(&state, from: 1.3, duration: 2.5)
        XCTAssertEqual(state.phase, .cooling)
        advance(&state, from: 3.8, duration: 1.5)
        XCTAssertEqual(state.phase, .charging)
        XCTAssertEqual(state.energy, 5)
        XCTAssertEqual(state.queued, 0)
        XCTAssertEqual(state.eruptions, 1)
        advance(&state, from: 5.3, duration: 3)
        XCTAssertEqual(state.energy, 5)
    }

    func testMultipleSessionsLongFrameAndQueueLimit() {
        var state = AgentStageState()
        state.update([calls(0, session: "a"), calls(0, session: "b")], at: 0)
        state.update([calls(10, session: "a"), calls(10, session: "b")], at: 0.1)
        XCTAssertEqual(state.energy, 20)
        state.advance(at: 100)
        XCTAssertEqual(state.phase, .critical)
        XCTAssertLessThanOrEqual(state.animationTime, 0.25)
        state.advance(at: 99)
        XCTAssertLessThanOrEqual(state.animationTime, 0.25)
        state.update([calls(100, session: "a")], at: 100.1)
        XCTAssertEqual(state.queued, 40)
    }

    func testIncrementalMetadataSequenceBaselinePartialAndTruncation() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        func line(_ id: Int) -> String {
            "{\"payload\":{\"type\":\"function_call\",\"call_id\":\"c\(id)\",\"name\":\"exec\",\"arguments\":\"private\"}}\n"
        }
        try Data(line(0).utf8).write(to: url)
        var feed = AgentToolFeed()
        XCTAssertTrue(feed.read(path: url.path, kind: .codex).isEmpty)
        let file = try FileHandle(forWritingTo: url)
        try file.seekToEnd()
        try file.write(contentsOf: Data((line(1) + line(2) + line(3).dropLast()).utf8))
        XCTAssertEqual(feed.read(path: url.path, kind: .codex).map(\.id), ["c1", "c2"])
        try file.write(contentsOf: Data("\n".utf8))
        XCTAssertEqual(feed.read(path: url.path, kind: .codex).map(\.id), ["c1", "c2", "c3"])
        XCTAssertEqual(feed.read(path: url.path, kind: .codex).count, 3)
        try file.close()
        try Data(line(9).utf8).write(to: url)
        XCTAssertTrue(feed.read(path: url.path, kind: .codex).isEmpty)
        let claude = #"{"message":{"content":[{"type":"tool_use","id":"a","name":"Read"},{"type":"tool_use","id":"b","name":"Edit"}]}}"#
        XCTAssertEqual(AgentToolSignal.calls(in: claude, kind: .claude).map(\.id), ["a", "b"])
    }

    func testExplicitDemoCompletesFullCycle() {
        var state = AgentStageState()
        var phases = Set<String>()
        for i in 0..<210 {
            let t = Double(i) / 15
            state.update(AgentStageScene.demoEntries(at: t), at: t)
            phases.insert(state.phase.rawValue)
        }
        XCTAssertEqual(phases, Set(["蓄能", "临界", "喷发", "回落"]))
        XCTAssertEqual(state.eruptions, 1)
        XCTAssertEqual(state.energy, 0)
    }

    func testFeedBaselineDoesNotReplayLatestHistoryIntoState() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        func line(_ id: Int) -> String {
            "{\"payload\":{\"type\":\"function_call\",\"call_id\":\"c\(id)\",\"name\":\"exec\"}}\n"
        }
        func append(_ records: String) throws {
            let file = try FileHandle(forWritingTo: url)
            defer { try? file.close() }
            try file.seekToEnd()
            try file.write(contentsOf: Data(records.utf8))
        }
        var feed = AgentToolFeed()
        var state = AgentStageState()
        var time = 0.0
        func poll() throws {
            var snapshot = entry()
            snapshot.recentTools = feed.read(path: url.path, kind: .codex)
            snapshot.toolSignal = AgentToolSignal.latest(
                in: try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n"), kind: .codex)
            state.update([snapshot], at: time)
            time += 0.1
        }

        try Data(line(0).utf8).write(to: url)
        try poll(); try poll()
        XCTAssertEqual(state.energy, 0)
        try append(line(1) + line(2) + line(3))
        try poll(); try poll()
        XCTAssertEqual(state.energy, 3)
        try Data(line(9).utf8).write(to: url)
        try poll(); try poll()
        XCTAssertEqual(state.energy, 3)
        try append(line(10))
        try poll(); try poll()
        XCTAssertEqual(state.energy, 4)

        try append(line(11))
        feed = AgentToolFeed()
        try poll(); try poll()
        XCTAssertEqual(state.energy, 4)
        try append(line(12))
        try poll(); try poll()
        XCTAssertEqual(state.energy, 5)
    }

    func testJetGeometryIsThinBoundedAndExpires() {
        for i in 0..<108 {
            XCTAssertNil(MechanicalWheelRenderer.jetFilament(index: i, age: -0.1))
            XCTAssertNil(MechanicalWheelRenderer.jetFilament(index: i, age: .nan))
            XCTAssertNil(MechanicalWheelRenderer.jetFilament(index: i, age: 3))
            for frame in 1..<180 {
                guard let ray = MechanicalWheelRenderer.jetFilament(index: i, age: Double(frame)/60) else { continue }
                for p in [ray.start, ray.end] {
                    XCTAssertTrue(p.x.isFinite && p.y.isFinite)
                    XCTAssertTrue((0...1920).contains(p.x) && (12...468).contains(p.y))
                }
                XCTAssertTrue((0...1).contains(ray.alpha))
                XCTAssertTrue(ray.width > 0 && ray.width <= 1.8)
            }
        }
        let beam = MechanicalWheelRenderer.jetFilament(index: 0, age: 0.4)!
        XCTAssertEqual(beam.start, CGPoint(x: 1378, y: 229.02))
        XCTAssertGreaterThan(hypot(beam.end.x-beam.start.x, beam.end.y-beam.start.y), 440)
        XCTAssertLessThan(beam.end.y, beam.start.y)
        XCTAssertLessThan(MechanicalWheelRenderer.jetFilament(index: 0, age: 2.6)!.alpha, beam.alpha)
        XCTAssertNil(MechanicalWheelRenderer.jetFilament(index: 108, age: 0.4))
    }

    func testTransmissionMaintainsMeshRodLengthAndGuideStroke() {
        let centers = MechanicalWheelRenderer.driveCenters
        let radii = MechanicalWheelRenderer.driveRadii
        XCTAssertEqual(hypot(centers.1.x-centers.0.x,centers.1.y-centers.0.y),radii.0+radii.1)
        XCTAssertEqual(hypot(centers.2.x-centers.1.x,centers.2.y-centers.1.y),radii.1+radii.2)
        for frame in 0...240 {
            let pose = MechanicalWheelRenderer.transmission(at: Double(frame) * .pi/60)
            XCTAssertTrue(pose.pin.x.isFinite && pose.pin.y.isFinite && pose.slider.x.isFinite)
            XCTAssertEqual(hypot(pose.pin.x-centers.2.x,pose.pin.y-centers.2.y),23,accuracy: 0.0001)
            XCTAssertEqual(hypot(pose.pin.x-pose.slider.x,pose.pin.y-pose.slider.y),110,accuracy: 0.0001)
            XCTAssertEqual(pose.slider.y,326)
            XCTAssertTrue((1217...1263).contains(pose.slider.x))
            // Opposing tooth phases stay meshed on both contacts throughout rotation.
            XCTAssertEqual(cos(pose.angles.0*24 + pose.angles.1*16),-1,accuracy: 0.0001)
            XCTAssertEqual(cos(pose.angles.1*16 + pose.angles.2*20),-1,accuracy: 0.0001)
        }
        let first = MechanicalWheelRenderer.transmission(at: 0)
        let next = MechanicalWheelRenderer.transmission(at: 0.1)
        XCTAssertGreaterThan(next.angles.0-first.angles.0,0)
        XCTAssertLessThan(next.angles.1-first.angles.1,0)
        XCTAssertGreaterThan(next.angles.2-first.angles.2,0)
        XCTAssertEqual((next.angles.1-first.angles.1)/(next.angles.0-first.angles.0),-1.5,accuracy: 0.0001)
        XCTAssertEqual((next.angles.2-first.angles.2)/(next.angles.0-first.angles.0),1.2,accuracy: 0.0001)
        for recoil in [0.0,0.5,4.0] {
            let nozzle = MechanicalWheelRenderer.nozzlePosition(shake: 0.8,recoil: recoil)
            let ray = MechanicalWheelRenderer.jetFilament(index: 9,age: 0.05,nozzle: nozzle)!
            XCTAssertEqual(ray.start,nozzle)
            XCTAssertEqual(nozzle.y,231+recoil)
            XCTAssertEqual(nozzle.x,1378.8)
            XCTAssertTrue((12...468).contains(ray.end.y))
        }
    }

}
