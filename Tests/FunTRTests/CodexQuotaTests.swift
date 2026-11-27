import XCTest
@testable import FunTR

final class CodexQuotaTests: XCTestCase {
    private let fm = FileManager.default
    private var home: URL!
    private var directory: URL!
    private let now = Date(timeIntervalSince1970: floor(Date().timeIntervalSince1970))

    override func setUpWithError() throws {
        home = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let df = DateFormatter()
        df.dateFormat = "yyyy/MM/dd"
        directory = home.appendingPathComponent(".codex/sessions/" + df.string(from: now))
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try fm.removeItem(at: home)
    }

    private func quota(_ used: Int, timestamp: String? = nil, resets: Date? = nil) -> String {
        let ts = timestamp ?? ISO8601DateFormatter().string(from: now)
        let reset = Int((resets ?? now.addingTimeInterval(3600)).timeIntervalSince1970)
        return "{\"timestamp\":\"\(ts)\",\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"rate_limits\":{\"primary\":{\"used_percent\":\(used),\"resets_at\":\(reset)}}}}\n"
    }

    @discardableResult
    private func write(_ text: String, name: String = "rollout-test.jsonl") throws -> URL {
        let url = directory.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        try fm.setAttributes([.modificationDate: now], ofItemAtPath: url.path)
        return url
    }

    func testNegativeResultIsThrottledForTwentySeconds() throws {
        let collector = AgentUsageCollector(home: home.path)
        try write("{\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\"}}\n")
        collector.updateCodexQuota(now: now)
        XCTAssertNil(collector.codexQuotaCache)
        try write(quota(42), name: "rollout-new.jsonl")
        collector.updateCodexQuota(now: now.addingTimeInterval(19))
        XCTAssertNil(collector.codexQuotaCache, "A missing quota must also throttle file discovery")
        collector.updateCodexQuota(now: now.addingTimeInterval(20))
        XCTAssertEqual(collector.codexQuotaCache?.used, 42)
    }

    /// Same-size in-place writes with restored metadata make cache reuse observable.
    private func hiddenWrite(_ text: String, to url: URL) throws {
        let attrs = try fm.attributesOfItem(atPath: url.path)
        XCTAssertEqual(Data(text.utf8).count, (attrs[.size] as! NSNumber).intValue)
        try Data(text.utf8).write(to: url)
        try fm.setAttributes([.modificationDate: attrs[.modificationDate]!], ofItemAtPath: url.path)
        let after = try fm.attributesOfItem(atPath: url.path)
        XCTAssertEqual(attrs[.systemFileNumber] as? NSNumber, after[.systemFileNumber] as? NSNumber)
        XCTAssertEqual(attrs[.modificationDate] as? Date, after[.modificationDate] as? Date)
    }

    func testUnchangedPositiveAndNegativeFilesAreReusedAfterInterval() throws {
        let collector = AgentUsageCollector(home: home.path)
        let positive = try write(quota(41))
        let invalid = quota(42).replacingOccurrences(of: "event_msg", with: "fake_type")
        let negative = try write(invalid, name: "negative.jsonl")
        collector.updateCodexQuota(now: now)
        try hiddenWrite(quota(99), to: positive)
        try hiddenWrite(quota(42), to: negative)
        collector.updateCodexQuota(now: now.addingTimeInterval(21))
        XCTAssertEqual(collector.codexQuotaCache?.used, 41)
        try write(quota(42, timestamp: ISO8601DateFormatter().string(from: now.addingTimeInterval(2))), name: "negative.jsonl")
        try fm.setAttributes([.modificationDate: now.addingTimeInterval(1)], ofItemAtPath: negative.path)
        collector.updateCodexQuota(now: now.addingTimeInterval(63))
        XCTAssertEqual(collector.codexQuotaCache?.used, 42)
    }

    func testAppendTruncateAndReplacementInvalidateFingerprint() throws {
        let collector = AgentUsageCollector(home: home.path)
        let path = try write(quota(11))
        collector.updateCodexQuota(now: now)
        let newer = quota(22, timestamp: ISO8601DateFormatter().string(from: now.addingTimeInterval(1)))
        let fh = try FileHandle(forWritingTo: path)
        try fh.seekToEnd()
        try fh.write(contentsOf: Data(newer.utf8))
        try fh.close()
        collector.updateCodexQuota(now: now.addingTimeInterval(21))
        XCTAssertEqual(collector.codexQuotaCache?.used, 22)
        try write("{}\n")
        collector.updateCodexQuota(now: now.addingTimeInterval(42))
        XCTAssertNil(collector.codexQuotaCache)
        try write(quota(33))
        collector.updateCodexQuota(now: now.addingTimeInterval(63))
        XCTAssertEqual(collector.codexQuotaCache?.used, 33)
        let attrs = try fm.attributesOfItem(atPath: path.path)
        let replacement = try write(quota(44), name: "replacement.tmp")
        try fm.setAttributes([.modificationDate: attrs[.modificationDate]!], ofItemAtPath: replacement.path)
        try fm.removeItem(at: path)
        try fm.moveItem(at: replacement, to: path)
        collector.updateCodexQuota(now: now.addingTimeInterval(84))
        XCTAssertEqual(collector.codexQuotaCache?.used, 44, "Same size and mtime, different file identity")
    }

    func testNewestValidRecordSurvivesInvalidAndBodyMatches() throws {
        let collector = AgentUsageCollector(home: home.path)
        let old = quota(11, timestamp: ISO8601DateFormatter().string(from: now.addingTimeInterval(-10)))
        let valid = quota(22)
        let invalid = quota(99).replacingOccurrences(of: "token_count", with: "user_message")
        let body = "{\"type\":\"response_item\",\"payload\":{\"text\":\"used_percent\"}}\n"
        let boolean = quota(99).replacingOccurrences(of: "\"used_percent\":99", with: "\"used_percent\":true")
        try write(valid + old + invalid + boolean + quota(101) + "{used_percent:bad}\n" + body)
        try write(quota(33, timestamp: ISO8601DateFormatter().string(from: now.addingTimeInterval(-5))), name: "other.jsonl")
        collector.updateCodexQuota(now: now)
        XCTAssertEqual(collector.codexQuotaCache?.used, 22)
        let nullable = quota(44).replacingOccurrences(of: "\"resets_at\":\(Int(now.addingTimeInterval(3600).timeIntervalSince1970))", with: "\"resets_at\":null")
        try write(nullable)
        collector.updateCodexQuota(now: now.addingTimeInterval(21))
        XCTAssertEqual(collector.codexQuotaCache?.used, 44)
        XCTAssertNil(collector.codexQuotaCache?.resets)
    }

    func testChunkBoundariesLongLinesAndIncompleteAppend() throws {
        let collector = AgentUsageCollector(home: home.path)
        let long = quota(55).replacingOccurrences(of: "\"payload\":", with: "\"padding\":\"" + String(repeating: "界", count: 100_000) + "\",\"payload\":")
        let newer = quota(66, timestamp: ISO8601DateFormatter().string(from: now.addingTimeInterval(1)))
        let path = try write(long + String(repeating: "{}\n", count: 90_000) + String(newer.dropLast()))
        collector.updateCodexQuota(now: now)
        XCTAssertEqual(collector.codexQuotaCache?.used, 55)
        let fh = try FileHandle(forWritingTo: path)
        try fh.seekToEnd()
        try fh.write(contentsOf: Data("\n".utf8))
        try fh.close()
        collector.updateCodexQuota(now: now.addingTimeInterval(21))
        XCTAssertEqual(collector.codexQuotaCache?.used, 66)
        try write(long + String(newer.dropLast()) + String(repeating: " ", count: 300_000))
        collector.updateCodexQuota(now: now.addingTimeInterval(42))
        XCTAssertEqual(collector.codexQuotaCache?.used, 55)
    }

    func testQuotaRefreshPreservesIncrementalTokensModelAndToolEvents() throws {
        let collector = AgentUsageCollector(home: home.path)
        let timestamp = ISO8601DateFormatter().string(from: now)
        let usage = "{\"timestamp\":\"\(timestamp)\",\"type\":\"event_msg\",\"payload\":{\"type\":\"token_count\",\"info\":{\"last_token_usage\":{\"input_tokens\":10,\"output_tokens\":5},\"total_token_usage\":{\"input_tokens\":999}}}}\n"
        let context = "{\"type\":\"turn_context\",\"payload\":{\"model\":\"fixture-model\"}}\n"
        let tool = "{\"type\":\"response_item\",\"payload\":{\"type\":\"function_call\",\"call_id\":\"fixture-call\",\"name\":\"Read\"}}\n"
        let path = try write(context + usage + quota(11) + tool)
        let first = collector.collect()
        XCTAssertEqual(first.codexTodayTokens, 15)
        XCTAssertEqual(first.entries.first?.model, "fixture-model")
        XCTAssertEqual(first.entries.first?.isWorking, true)
        XCTAssertEqual(first.entries.first?.recentTools.map(\.id), [])
        let unchanged = collector.collect()
        XCTAssertEqual(unchanged.codexTodayTokens, 15)
        XCTAssertEqual(unchanged.entries.first?.recentTools.map(\.id), [])
        let fh = try FileHandle(forWritingTo: path)
        try fh.seekToEnd()
        try fh.write(contentsOf: Data((usage + tool).utf8))
        try fh.close()
        collector.updateCodexQuota(now: now.addingTimeInterval(21))
        let appended = collector.collect()
        XCTAssertEqual(appended.codexTodayTokens, 30)
        XCTAssertEqual(appended.entries.first?.recentTools.map(\.id), ["fixture-call"])
    }

    func testReadFailureIsRetriedAndResetExpiresWithoutFileChange() throws {
        let collector = AgentUsageCollector(home: home.path)
        let path = try write(quota(11, resets: now.addingTimeInterval(30)))
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: path.path)
        defer { try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path.path) }
        collector.updateCodexQuota(now: now)
        XCTAssertNil(collector.codexQuotaCache)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path.path)
        collector.updateCodexQuota(now: now.addingTimeInterval(21))
        XCTAssertEqual(collector.codexQuotaCache?.used, 11)
        collector.updateCodexQuota(now: now.addingTimeInterval(42))
        XCTAssertNil(collector.codexQuotaCache)
    }

    func testDeletedAndAgedPathsAreEvicted() throws {
        for aged in [false, true] {
            let collector = AgentUsageCollector(home: home.path)
            let path = try write(quota(11))
            let original = try fm.attributesOfItem(atPath: path.path)[.modificationDate] as! Date
            collector.updateCodexQuota(now: now)
            let parked = home.appendingPathComponent("parked")
            if aged {
                try fm.setAttributes([.modificationDate: now.addingTimeInterval(-4 * 86400)], ofItemAtPath: path.path)
            } else {
                try fm.moveItem(at: path, to: parked)
            }
            collector.updateCodexQuota(now: now.addingTimeInterval(21))
            XCTAssertNil(collector.codexQuotaCache)
            if !aged { try fm.moveItem(at: parked, to: path) }
            try write(quota(22))
            try fm.setAttributes([.modificationDate: original], ofItemAtPath: path.path)
            collector.updateCodexQuota(now: now.addingTimeInterval(42))
            XCTAssertEqual(collector.codexQuotaCache?.used, 22, "Evicted metadata must not resurrect an old result")
        }
    }

    func testCacheCapacityDoesNotSkipOlderQuotaCandidates() throws {
        let collector = AgentUsageCollector(home: home.path)
        let invalid = quota(11).replacingOccurrences(of: "event_msg", with: "fake_type")
        let oldest = try write(invalid, name: "oldest.jsonl")
        try fm.setAttributes([.modificationDate: now.addingTimeInterval(-60)], ofItemAtPath: oldest.path)
        for index in 0..<256 { try write(invalid, name: "file-\(index).jsonl") }
        collector.updateCodexQuota(now: now)
        XCTAssertNil(collector.codexQuotaCache)
        try hiddenWrite(quota(11), to: oldest)
        collector.updateCodexQuota(now: now.addingTimeInterval(21))
        XCTAssertEqual(collector.codexQuotaCache?.used, 11, "Oldest evicted file is still a scan candidate")
    }
}
