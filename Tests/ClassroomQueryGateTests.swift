import XCTest
@testable import TGYou

final class ClassroomQueryGateTests: XCTestCase {
    func testBoundedWait() async throws {
        // 合成慢查询覆盖排队超时和正常返回。
        do {
            _ = try await ClassroomQueryGate.bounded(limit: .milliseconds(40)) {
                try await Task.sleep(for: .seconds(5))
                return 1
            }
            XCTFail("超时仍返回结果")
        } catch is ClassroomQueryGate.Timeout {}
        let next = try await ClassroomQueryGate.bounded { 2 }
        XCTAssertEqual(next, 2)
    }

    actor Probe {
        var started = false
        var released = false
        var calls = 0
        func first() async throws -> Int {
            calls += 1
            started = true
            while !released { try await Task.sleep(for: .milliseconds(10)) }
            return 1
        }
        func release() { released = true }
        func count() -> Int { calls }
        func next() -> Int { calls += 1; return 2 }
    }

    // 合成排队时间超过单次执行上限，真正轮到时仍应有完整的查询时间。
    func testQueueDoesNotConsumeQueryLimit() async throws {
        let gate = ClassroomQueryGate()
        let probe = Probe()
        let first = Task { try await gate.run { try await probe.first() } }
        while !(await probe.started) { try await Task.sleep(for: .milliseconds(10)) }
        let second = Task {
            try await gate.run(queueLimit: .seconds(3), queryLimit: .milliseconds(200)) {
                await probe.next()
            }
        }
        try await Task.sleep(for: .milliseconds(350))
        await probe.release()
        _ = try await first.value
        let value = try await second.value
        XCTAssertEqual(value, 2)
    }

    func testCancelledWaiterNeverRunsAndLatestQueryFollows() async throws {
        let gate = ClassroomQueryGate()
        let probe = Probe()
        let first = Task { try await gate.run { try await probe.first() } }
        while !(await probe.started) { try await Task.sleep(for: .milliseconds(10)) }
        let obsolete = Task { try await gate.run { await probe.next() } }
        try await Task.sleep(for: .milliseconds(80))
        obsolete.cancel()
        do { _ = try await obsolete.value; XCTFail("已取消的查询不得执行") }
        catch is CancellationError { }
        let latest = Task { try await gate.run { await probe.next() } }
        let before = await probe.count()
        XCTAssertEqual(before, 1)
        await probe.release()
        let firstValue = try await first.value
        let latestValue = try await latest.value
        XCTAssertEqual(firstValue, 1)
        XCTAssertEqual(latestValue, 2)
        let count = await probe.count()
        XCTAssertEqual(count, 2)
    }
}
