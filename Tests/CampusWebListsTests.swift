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
        try await waitForFixture(web)
        return try await CampusWebLists.evaluate(script, on: web)
    }

    // 冷启动时 isLoading 可能早于文档就绪变为 false，须确认加载的是本次合成页面。
    @MainActor
    private func waitForFixture(_ web: WKWebView) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(240))
        while ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(200))
            if web.isLoading { continue }
            let ready = try await CampusWebLists.evaluate(
                "String(document.readyState === 'complete' && document.body?.id === 'fixture')", on: web
            )
            if ready == "true" { return }
        }
        throw ExpressFailure.message("合成页面加载超时")
    }

    @MainActor
    func testTodoFiltersAndLinks() async throws {
        let html = """
        <ul>
        <li onclick="goTask()" data="?courseId=1&amp;clazzId=2&amp;taskrefId=3&amp;noticeId=123&amp;cpi=4&amp;enc_task=test%2Bx"><a href="cxStudy://task?workId=9">其他</a><a data-app-url="cxStudy://task?workId=3&amp;classId=2"><p>合成练习</p></a>《课程》未提交 剩余 2 天 3 小时</li>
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
        XCTAssertNil(item.request)
        XCTAssertNil(CourseWorkRoute(#"["1","2","3&other"]"#))
        let route = try XCTUnwrap(CourseWorkRoute(item.id))
        XCTAssertEqual(route.entry.path, "/visit/stucoursemiddle")
        let course = "<input id='cpi' value='4'><input id='workEnc' value='fresh'><input id='enc' value='student'><input id='t' value='1'>"
        let url = try await parse(route.script(list: false), html: course)
        XCTAssertTrue(url.contains("enc=fresh"))
        let rows = "<li data='?taskrefId=3&amp;clazzId=5&amp;cpi=4&amp;enc_task=wrong'></li>" + html
        let detail = try await parse(route.script(list: true), html: rows)
        XCTAssertEqual(URL(string: detail)?.path, "/mooc-ans/mooc2/work/task")
        let query = try XCTUnwrap(URLComponents(string: detail)?.queryItems)
        XCTAssertEqual(query.first { $0.name == "workId" }?.value, "3")
        XCTAssertEqual(query.first { $0.name == "enc" }?.value, "test+x")
        XCTAssertEqual(list.first?.request?.url?.absoluteString, "https://mooc1.chaoxing.com/work/task?workId=8")
        let invalid = StudyTodo(id: "0", title: "合成", course: "", remaining: "", detail: "https://other.example/work/task?id=3")
        XCTAssertNil(invalid.request)
        XCTAssertNil(invalid.appLink)
        XCTAssertNil(item.appLink)
        XCTAssertEqual(item.nativeLink?.absoluteString, "cxStudy://task?workId=3&classId=2")
        var rejected = item
        rejected.nativeCandidates = ["cxStudy://", "cxStudy://task?workId=3&workId=4",
                                     "cxStudy://task?workId=3&clazzId=4", "other://task?workId=3",
                                     "cxStudy://task?workId=3&url=https://example.org"]
        XCTAssertNil(rejected.nativeLink)
        XCTAssertEqual(item.usesTaskHandler, true)
        let other = StudyTodo(id: #"["1","99","3"]"#, title: item.title, course: item.course,
                              remaining: "", detail: "", nativeCandidates: item.nativeCandidates)
        XCTAssertNil(other.nativeLink)
        XCTAssertFalse(item.linkSummary.contains("合成练习"))
        XCTAssertFalse(item.linkSummary.contains("test+x"))
        XCTAssertFalse(item.linkSummary.contains("://"))
        XCTAssertTrue(rejected.linkSummary.contains("未通过校验"))
        XCTAssertEqual(list.first?.appLink, list.first?.request?.url)
        let mismatch = StudyTodo(id: item.id, title: "合成", course: "", remaining: "",
                                 detail: "https://mooc1.chaoxing.com/work/task?workId=3&classId=9")
        XCTAssertNil(mismatch.appLink)
    }

    @MainActor
    func testHomeworkClickGeneratedLink() async throws {
        // 合成事件只生成测试 URL，由导航代理取消，不打开任何外部 App。
        let page = HomeworkPage()
        let html = """
        <html><body id='fixture'>
        <script>
        function goTask(row) {
          const count=Number(document.body.dataset.count||0)+1;
          document.body.dataset.count=String(count);
          window.location.href='cxStudy://task?workId=3&classId='+row.dataset.group;
        }
        </script>
        <ul>
        <li data-group="9" onclick="goTask(this)" data="?courseId=1&amp;clazzId=9&amp;taskrefId=3"><p>合成练习</p>未提交</li>
        <li data-group="2" onclick="goTask(this)" data="?courseId=1&amp;clazzId=2&amp;taskrefId=3"><p>合成练习</p>未提交</li>
        </ul></body></html>
        """
        page.web.loadHTMLString(html, baseURL: CampusWebLists.workList)
        try await waitForFixture(page.web)
        page.freezeNavigation()
        let data = try await CampusWebLists.evaluate(CampusWebLists.homeworkScript, on: page.web)
        let items = try JSONDecoder().decode([StudyTodo].self, from: Data(data.utf8))
        let item = try XCTUnwrap(items.first { CourseWorkRoute($0.id)?.group == "2" })
        XCTAssertNil(item.nativeLink)
        XCTAssertNil(item.appLink)
        let (url, note) = await page.resolve(item)
        XCTAssertEqual(url?.scheme?.lowercased(), "cxstudy", note)
        XCTAssertEqual(url?.host, "task")
        XCTAssertEqual(url?.path, "")
        XCTAssertEqual(url?.query, "workId=3&classId=2")
        let missing = StudyTodo(id: #"["1","4","3"]"#, title: item.title, course: "", remaining: "", detail: "")
        let (none, _) = await page.resolve(missing)
        XCTAssertNil(none)
        let count = try await CampusWebLists.evaluate("document.body.dataset.count", on: page.web)
        XCTAssertEqual(count, "1")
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
