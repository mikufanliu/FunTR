import XCTest
import CoreGraphics
@testable import FunTR

final class AgentIntegrationTests: XCTestCase {
    private func entry(_ names: [String], firstID: Int = 0, session: String = "s", working: Bool = true) -> AgentEntry {
        let calls = names.enumerated().map { AgentToolSignal(id: "c\(firstID+$0.offset)", name: $0.element, failed: false) }
        return AgentEntry(kind: .codex, id: session, project: nil, message: nil,
                          secondsSinceActive: 0, waiting: !working, flash: false, isWorking: working,
                          stepCurrent: nil, stepTotal: nil, stepText: nil, toolSignal: calls.last, recentTools: calls)
    }

    func testDifferentObservedSequencesFreezeTheirOwnTargets() {
        for tail in [["Read", "Edit", "Run"], ["Search", "custom", "Read"]] {
            var scene = AgentStageScene()
            scene.update([entry([])], at: 0, reducedMotion: false)
            scene.update([entry(Array(repeating: "Read", count: 17)+tail)], at: 0.1, reducedMotion: false)
            XCTAssertEqual(scene.state.stopTargets, tail.map { AgentToolCategory(name: $0) })
            let frozen = scene.state.stopTargets
            scene.update([entry(["Search", "Edit", "custom"], firstID: 20)], at: 0.2, reducedMotion: false)
            XCTAssertEqual(scene.state.stopTargets, frozen)
            XCTAssertEqual(scene.state.queued, 3)
        }
        XCTAssertEqual(AgentToolCategory(name: "mcp__opaque"), .unknown)
    }

    func testThreeCyclesWithQueuedFullRoundsKeepAnglesAndTargets() {
        var scene = AgentStageScene()
        scene.update([entry([])], at: 0, reducedMotion: false)
        scene.update([entry(Array(repeating: "Read", count: 20))], at: 0.1, reducedMotion: false)
        var queued = false
        var targets: [[AgentToolCategory]] = []
        var lastEruptions = 0
        var previousAngles = scene.motion.reelAngles
        for frame in 2...900 {
            let time = Double(frame)/60
            var entries = [entry([], working: false)]
            if !queued && scene.state.phase == .erupting {
                entries = [entry(Array(repeating: "Edit", count: 20)+Array(repeating: "Search", count: 20), firstID: 20, working: false)]
                queued = true
            }
            scene.update(entries, at: time, reducedMotion: false)
            for (old, next) in zip(previousAngles, scene.motion.reelAngles) {
                XCTAssertTrue(next.isFinite)
                XCTAssertLessThan(abs(next-old), 3.0, "Next round jumped to a preset phase")
            }
            previousAngles = scene.motion.reelAngles
            if scene.state.eruptions != lastEruptions {
                targets.append(scene.state.stopTargets)
                lastEruptions = scene.state.eruptions
            }
        }
        XCTAssertEqual(scene.state.eruptions, 3)
        XCTAssertEqual(targets, [Array(repeating: .read, count: 3), Array(repeating: .edit, count: 3), Array(repeating: .search, count: 3)])
        XCTAssertEqual(scene.state.energy, 0)
        XCTAssertEqual(scene.state.queued, 0)
        XCTAssertEqual(scene.motion.latch, 0)
        XCTAssertEqual(scene.motion.stopped, [false, false, false])
        let atRest = scene.motion.reelAngles
        scene.update([entry(["Run"], firstID: 60)], at: 15.1, reducedMotion: false)
        XCTAssertEqual(scene.state.energy, 1)
        for (old, new) in zip(atRest, scene.motion.reelAngles) { XCTAssertLessThan(abs(new-old), 1.2) }
    }

    func testActualRendererSwitchesAllViewsWithoutReplayOrReset() {
        let renderer = MonitorRenderer()
        renderer.demoMode = true
        renderer.stageDemoTime = 0
        XCTAssertNotNil(renderer.render())
        renderer.stageDemoTime = 0.4
        XCTAssertNotNil(renderer.render())
        XCTAssertEqual(renderer.stageSnapshot().state.energy, 1)
        for mode in DisplaySet.allCases {
            renderer.setDisplaySet(mode)
            XCTAssertNotNil(renderer.render(), mode.rawValue)
            XCTAssertEqual(renderer.stageSnapshot().state.energy, 1)
        }
        renderer.stageDemoTime = 8
        XCTAssertNotNil(renderer.render())
        XCTAssertEqual(renderer.stageSnapshot().state.energy, 20)
        let targets = renderer.stageSnapshot().state.stopTargets
        for frame in 1...60 {
            renderer.setDisplaySet(DisplaySet.allCases[frame%DisplaySet.allCases.count])
            renderer.stageDemoTime = 8+Double(frame)/15
            XCTAssertNotNil(renderer.render())
            XCTAssertEqual(renderer.stageSnapshot().state.stopTargets, targets)
        }
        XCTAssertEqual(renderer.stageSnapshot().state.eruptions, 1)
        XCTAssertEqual(renderer.stageSnapshot().state.phase, .cooling)
    }

    func testStopSequenceLatchAndReducedMotionPreserveLifecycle() {
        var scene = AgentStageScene()
        scene.update([entry([])], at: 0, reducedMotion: false)
        scene.update([entry(Array(repeating: "Run", count: 20))], at: 0.1, reducedMotion: false)
        var counts = Set<Int>()
        for frame in 1...195 {
            scene.update([entry([], working: false)], at: 0.1+Double(frame)/60, reducedMotion: (20...30).contains(frame))
            if scene.state.phase == .erupting {
                counts.insert(scene.motion.stopped.filter { $0 }.count)
            }
            if !scene.motion.stopped.allSatisfy({ $0 }) { XCTAssertEqual(scene.motion.latch, 0) }
            XCTAssertEqual(scene.state.energy, 20)
            XCTAssertEqual(scene.state.stopTargets, [.run, .run, .run])
        }
        XCTAssertEqual(counts, [0, 1, 2, 3])
        XCTAssertEqual(scene.state.phase, .erupting)
        XCTAssertEqual(scene.motion.turbineRPM, 9980)
        XCTAssertGreaterThan(scene.motion.turbineAngle, 5)
        XCTAssertEqual(scene.state.activeCombo, .jackpot("白龙娘"))
        XCTAssertEqual(CrewPassAsset.cards.count, 9)
        for (i, angle) in scene.motion.reelAngles.enumerated() {
            let slotIdx = AgentStageMotion.slotPosition(reel: i, cardIndex: scene.state.stopCardIndices[i])
            XCTAssertEqual(cos(angle + 2 * Double.pi * Double(slotIdx) / 9), 1, accuracy: 0.000001)
        }
    }

    func testNewJetAndRigidConnectionsFollowSharedPose() {
        let a = CGPoint(x: 1130, y: 326), b = CGPoint(x: 1420, y: 378)
        for (from, to) in AgentStageRenderer.beltTangents(a, b, 28, 32) {
            let dx = to.x-from.x, dy = to.y-from.y
            XCTAssertEqual((from.x-a.x)*dx+(from.y-a.y)*dy, 0, accuracy: 0.00001)
            XCTAssertEqual((to.x-b.x)*dx+(to.y-b.y)*dy, 0, accuracy: 0.00001)
        }
        for frame in 0...120 {
            let lock = Double(frame)/120, lift = lock*14
            let rod = AgentStageRenderer.lockRod(lift: lift, lock: lock)
            XCTAssertEqual(hypot(rod.1.x-rod.0.x, rod.1.y-rod.0.y), 94, accuracy: 0.00001)
            let nozzle = AgentStageRenderer.nozzlePosition(shake: lock*0.8, recoil: lock*4)
            let jet = AgentStageRenderer.jetFilament(index: 9, age: 0.1, nozzle: nozzle)!
            XCTAssertEqual(jet.start, nozzle)
            XCTAssertTrue((0...1920).contains(jet.end.x) && (0...480).contains(jet.end.y))
        }
        XCTAssertNil(AgentStageRenderer.jetFilament(index: 0, age: 3))
    }

    func testPersistedDisplayMigrationAndCLISelection() {
        XCTAssertEqual(DisplaySet.allCases, [
            .systemMonitor, .wastelandReels, .comicSlots, .arcadeRoulette,
            .fighterArena, .cyberBartender, .coinPusher, .oceanFishing,
            .clawCrane, .rhythmTaiko, .gachaCapsule, .arknightsModules,
            .arknightsMedals, .arknightsRelics, .arknightsSkins,
            .arknightsMaterials, .arknightsMusic, .arknightsEnemies, .arknightsFurnitures
        ])
        for name in ["Agent Engine · 机械工作台", "旧压力核心", "机械大转盘"] {
            XCTAssertEqual(DisplaySet.restored(name), .wastelandReels)
            XCTAssertEqual(DisplaySet.initial(arguments: ["FunTR"], stored: name), .wastelandReels)
        }
        XCTAssertEqual(DisplaySet.restored("System Monitor"), .systemMonitor)
        XCTAssertEqual(DisplaySet.restored("unknown"), .systemMonitor)
        for set in DisplaySet.allCases {
            XCTAssertEqual(DisplaySet.restored(set.rawValue), set)
            XCTAssertEqual(DisplaySet.initial(arguments: ["FunTR", "--agent-view", set.commandName], stored: "System Monitor"), set)
        }
        XCTAssertEqual(DisplaySet.commandSelection(["FunTR", "--agent-stage"]), .wastelandReels)
        XCTAssertEqual(DisplaySet.commandSelection(["FunTR", "--agent-demo"]), .wastelandReels)
        XCTAssertNil(DisplaySet.commandSelection(["FunTR", "--agent-view", "bad"]))
        for value in ["pressure", "wheel"] {
            XCTAssertNil(DisplaySet.commandSelection(["FunTR", "--agent-view", value, "--agent-stage"]))
        }
        XCTAssertNil(DisplaySet.commandSelection(["FunTR", "--agent-demo", "--agent-view"]))
    }

    func testFirstFrameWaitIsBoundedAndDoesNotInventLiveData() {
        let renderer = MonitorRenderer()
        renderer.demoMode = false
        XCTAssertNil(renderer.waitForFirstFrame(timeout: 0))
        XCTAssertEqual(renderer.stageSnapshot().state.energy, 0)
        renderer.demoMode = true
        renderer.stageDemoTime = 0
        XCTAssertNotNil(renderer.waitForFirstFrame(timeout: 0))
    }
}
