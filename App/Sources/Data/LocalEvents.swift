import Foundation
import MetricKit

/// 仅保存固定事件类别，永不接受请求内容、错误描述或堆栈。
final class LocalEvents: NSObject, MXMetricManagerSubscriber {
    static let shared = LocalEvents()
    enum Event: String {
        case started = "解释器已启动"
        case python = "Python 调用异常"
        case timeout = "请求超时"
        case offline = "网络不可达"
        case transport = "网络传输异常"
        case client = "HTTP 4xx"
        case server = "HTTP 5xx"
        case crash = "系统报告崩溃"
        case hang = "系统报告卡顿"
    }
    private let lock = NSLock()
    private var url: URL {
        URL.cachesDirectory.appendingPathComponent("diagnostics-v1.json")
    }
    private func read() -> [String] {
        guard let data = try? Data(contentsOf: url),
              let lines = try? JSONDecoder().decode([String].self, from: data)
        else { return [] }
        return lines
    }
    func record(_ event: Event) {
        lock.lock()
        defer { lock.unlock() }
        let lines = Array((read() + [Date().ISO8601Format() + " " + event.rawValue]).suffix(80))
        try? JSONEncoder().encode(lines).write(to: url, options: [.atomic, .completeFileProtection])
    }
    var report: String {
        lock.lock()
        defer { lock.unlock() }
        return ([AppInfo.detailLine()] + read()).joined(separator: "\n")
    }
    func clear() {
        lock.lock()
        defer { lock.unlock() }
        try? FileManager.default.removeItem(at: url)
    }
    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            if payload.crashDiagnostics?.isEmpty == false { record(.crash) }
            if payload.hangDiagnostics?.isEmpty == false { record(.hang) }
        }
    }
    func didReceive(_ payloads: [MXMetricPayload]) {}

    static func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            let result = try await URLSession.shared.data(for: request)
            if let code = (result.1 as? HTTPURLResponse)?.statusCode {
                if (400...499).contains(code) { shared.record(.client) }
                if (500...599).contains(code) { shared.record(.server) }
            }
            return result
        } catch {
            switch (error as? URLError)?.code {
            case .cancelled: break
            case .notConnectedToInternet: shared.record(.offline)
            case .timedOut: shared.record(.timeout)
            default: shared.record(.transport)
            }
            throw error
        }
    }
}
