import XCTest
import WebKit
@testable import TGYou

/// 合成页面，只在空白 WebKit 中解析，不访问平台。
final class CampusWebListsTests: XCTestCase {
    @MainActor
    private func parse(_ script: String, html: String) async throws -> String {
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        web.loadHTMLString("<html><body id='fixture'>\(html)</body></html>",
                           baseURL: URL(string: "https://example.org/"))
        let deadline = ContinuousClock.now.advanced(by: .seconds(45))
        while ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
            guard !web.isLoading else { continue }
            let ready = try await web.evaluateJavaScript("document.body?.id === 'fixture'", in: nil, in: .defaultClient)
            if ready as? Bool == true { break }
        }
        let value = try await web.evaluateJavaScript(script, in: nil, in: .defaultClient)
        return try XCTUnwrap(value as? String)
    }

    @MainActor
    func testTodoFiltersAndLinks() async throws {
        let html = """
        <ul>
        <li onclick="goTask()" data="?courseId=1&amp;clazzId=2&amp;taskrefId=3&amp;cpi=4&amp;enc_task=test%2Bx"><p>合成练习</p>《课程》未提交 剩余 2 天 3 小时</li>
        <li onclick="goTask()"><p>已交练习</p>已提交</li>
        <li onclick="goTask()"><p>过期练习</p>未完成 已截止</li>
        <li onclick="goTask()"><a href="https://mooc1.chaoxing.com/work/task?workId=8"><p>今日练习</p></a>未交 剩余 35 分钟</li>
        </ul>
        """
        let raw = try await parse(CampusWebLists.homeworkScript, html: html)
        let list = try JSONDecoder().decode([StudyTodo].self, from: Data(raw.utf8))
        XCTAssertEqual(list.map(\.title), ["今日练习", "合成练习"])
        let item = try XCTUnwrap(list.last)
        XCTAssertEqual(item.course, "课程")
        XCTAssertEqual(item.remaining, "剩余 2 天 3 小时")
        let url = try XCTUnwrap(item.destination)
        XCTAssertEqual(url.path, "/mooc-ans/mooc2/work/task")
        XCTAssertTrue(url.absoluteString.contains("enc=test%2Bx"))
    }

    @MainActor
    func testJDOnlyActiveAndNoOrderNumberAsWaybill() async throws {
        let html = """
        <div class="order-item" data-orderid="123456789"><span class="goods-name">合成包裹</span> 待取件 取件码：A-123</div>
        <div class="order-item">已完成</div>
        """
        let raw = try await parse(CampusWebLists.jdScript, html: html)
        let list = try JSONDecoder().decode([CampusWebLists.Parcel].self, from: Data(raw.utf8))
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list.first?.number, "")
        XCTAssertEqual(list.first?.pickupCode, "A-123")
        XCTAssertEqual(list.first?.summary, "合成包裹")
        let unknown = try await parse(CampusWebLists.jdScript, html: "<p>加载中</p>")
        XCTAssertEqual(unknown, "")
    }
}
