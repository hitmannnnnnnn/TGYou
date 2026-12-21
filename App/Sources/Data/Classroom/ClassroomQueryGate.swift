import Foundation

/// 同时只执行一次教室查询；等待者取消后不进入Python串行队列。
actor ClassroomQueryGate {
    static let shared = ClassroomQueryGate()
    private var running = false

    struct Timeout: LocalizedError {
        var errorDescription: String? { "教务响应超时，请下拉重试" }
    }

    // 桥接中的同步调用不能强制中断。页面停止等待后，原任务仍持有串行门直到退出。
    static func bounded<Value: Sendable>(
        limit: Duration = .seconds(18),
        operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        let stream = AsyncThrowingStream<Value, Error> { continuation in
            let worker = Task {
                do {
                    let value = try await operation()
                    continuation.yield(value)
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            let timer = Task {
                do { try await Task.sleep(for: limit) } catch { return }
                continuation.finish(throwing: Timeout())
            }
            continuation.onTermination = { _ in worker.cancel(); timer.cancel() }
        }
        for try await value in stream { return value }
        throw CancellationError()
    }

    // 排队不占用教务查询的两轮时间。超时或取消后由实际执行者释放串行门。
    func run<Value: Sendable>(
        queueLimit: Duration = .seconds(12),
        queryLimit: Duration = .seconds(18),
        _ operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        let deadline = ContinuousClock.now.advanced(by: queueLimit)
        while running {
            guard ContinuousClock.now < deadline else { throw Timeout() }
            try await Task.sleep(for: .milliseconds(40))
        }
        try Task.checkCancellation()
        running = true
        return try await Self.bounded(limit: queryLimit) {
            try await self.execute(operation)
        }
    }

    private func execute<Value: Sendable>(_ operation: @Sendable () async throws -> Value) async throws -> Value {
        defer { running = false }
        try Task.checkCancellation()
        return try await operation()
    }
}
