import XCTest
@testable import TGYou

final class ExpressTests: XCTestCase {
    #if DEBUG || SF_INTERNAL
    func testSFCampusMapping() throws {
        let row: [String: Any] = ["storeName": "东区", "waitingPickType": 1, "pickUpCode": "12**",
                                  "originateContacts": "甲某", "destinationContacts": "乙某"]
        let rows = try ExpressParser.sfParcels(["obj": [row, row]])
        let first = try XCTUnwrap(rows.first)
        XCTAssertEqual(Set(rows.map(\.id)).count, 2)
        XCTAssertEqual(first.station, "东区（丰巢柜）")
        XCTAssertEqual(first.status, "待取件")
        XCTAssertEqual(first.summary, "寄 甲*** · 收 乙***")
        XCTAssertTrue(first.pickupCode.isEmpty)
        XCTAssertTrue(first.number.isEmpty)
        let regular = try ExpressParser.sfParcels(["obj": [["storeName": "西区", "pickUpCode": "0123"]]])
        XCTAssertEqual(regular.first?.pickupCode, "0123")
        XCTAssertEqual(regular.first?.summary, "")
    }
    #endif

    func testSFRecoveryScope() {
        XCTAssertTrue(SFSessionExpired.matches(status: 200, code: "100111"))
        XCTAssertTrue(SFSessionExpired.matches(status: 401, code: ""))
        XCTAssertFalse(SFSessionExpired.matches(status: 503, code: ""))
        XCTAssertTrue(ExpressPlatform.sf.accepts(domain: ".sf-express.com"))
        XCTAssertTrue(ExpressPlatform.sf.accepts(domain: "mcs-mimp-web.sf-express.com"))
        for domain in ["sf-express.com", "shop.sf-express.com", ".sf-express.com.example.org"] {
            XCTAssertFalse(ExpressPlatform.sf.accepts(domain: domain))
        }
        for platform in ExpressPlatform.allCases where platform != .sf {
            XCTAssertFalse(platform.accepts(domain: ".sf-express.com"))
        }
    }

    func testPddOfficialQRScope() {
        let pdd = ExpressPlatform.pdd
        XCTAssertTrue(pdd.canOpenOfficialQR(at: pdd.loginURL))
        XCTAssertTrue(pdd.startsWithFreshLogin)
        for other in ExpressPlatform.allCases where other != .pdd {
            XCTAssertFalse(other.canOpenOfficialQR(at: pdd.loginURL))
            XCTAssertFalse(other.startsWithFreshLogin)
        }
        // 合成地址，确保只在拼多多官方登录页切换登录方式。
        for url in ["http://mobile.yangkeduo.com/login.html", "https://mobile.yangkeduo.com.example.org/login.html",
                    "https://mobile.yangkeduo.com:444/login.html", "https://mobile.yangkeduo.com/orders.html"] {
            XCTAssertFalse(pdd.canOpenOfficialQR(at: URL(string: url)))
        }
    }

    func testPlatformRestoration() {
        XCTAssertEqual(ExpressPlatform.restored(preferred: "jd") { _ in true }, .jd)
        XCTAssertEqual(ExpressPlatform.restored(preferred: "taobao") { $0 == .pdd }, .pdd)
        XCTAssertEqual(ExpressPlatform.restored(preferred: "sf") { _ in false }, .sf)
        XCTAssertEqual(ExpressPlatform.restored(preferred: nil) { _ in false }, .taobao)
    }

    func testSessionRestorationAndRotation() throws {
        // 合成会话，仅验证本地保存、域隔离与轮换，不代表平台实际登录结果。
        func cookie(_ name: String, _ value: String, domain: String = ".taobao.com") throws -> ExpressCookie {
            ExpressCookie(try XCTUnwrap(HTTPCookie(properties: [.name: name, .value: value, .domain: domain, .path: "/", .secure: "TRUE"])))
        }
        let initial = try [cookie("cookie2", "first"), cookie("unb", "synthetic")]
        let session = ExpressCredentials.Session(cookies: initial, userAgent: "synthetic")
        let data = try JSONEncoder().encode(session)
        let restored = try JSONDecoder().decode(ExpressCredentials.Session.self, from: data)
        XCTAssertEqual(restored, session)
        XCTAssertTrue(ExpressPlatform.taobao.hasCredential(restored.cookies.compactMap { $0.cookie }.map(ExpressCookie.init)))
        XCTAssertNil(restored.refreshed([initial[0]], for: .taobao))
        XCTAssertNil(restored.refreshed(initial, for: .taobao))
        let next = try [cookie("cookie2", "updated"), initial[1], cookie("extra", "ignored", domain: ".jd.com")]
        let rotated = try XCTUnwrap(restored.refreshed(next, for: .taobao))
        XCTAssertEqual(rotated.cookies, Array(next.prefix(2)))
        XCTAssertNotNil(rotated.revision)
        XCTAssertEqual(rotated.userAgent, restored.userAgent)
    }

    func testIdentityRefreshBoundaryAndInactiveSuppression() {
        // 合成时钟：验证60秒边界、后台停刷及失败重试间隔，不代表平台有效期。
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let due = start.addingTimeInterval(60)
        XCTAssertTrue(ExpressRefreshPolicy.isFresh(start, now: start.addingTimeInterval(59.9)))
        XCTAssertFalse(ExpressRefreshPolicy.isFresh(start, now: due))
        XCTAssertFalse(ExpressRefreshPolicy.isFresh(start, now: start.addingTimeInterval(-1)))
        XCTAssertFalse(ExpressRefreshPolicy.shouldRefresh(nextAttempt: due, now: start.addingTimeInterval(59), busy: false, active: true))
        XCTAssertTrue(ExpressRefreshPolicy.shouldRefresh(nextAttempt: due, now: due, busy: false, active: true))
        XCTAssertFalse(ExpressRefreshPolicy.shouldRefresh(nextAttempt: due, now: due, busy: true, active: true))
        XCTAssertFalse(ExpressRefreshPolicy.shouldRefresh(nextAttempt: nil, now: due, busy: false, active: false))
        XCTAssertTrue(ExpressRefreshPolicy.shouldRefresh(nextAttempt: nil, now: due, busy: false, active: true))
        XCTAssertTrue(ExpressRefreshPolicy.shouldRefresh(nextAttempt: due, now: start.addingTimeInterval(-10), busy: false, active: true))
    }
    @MainActor
    func testPddWebKitSignatureWithSyntheticTime() async throws {
        // 合成时钟，仅验证真实移植的JS能在iOS WebKit运行，不证明平台放行。
        let generator = PddSignature()
        let signature = try await generator.generate(serverTime: "1800000000000")
        XCTAssertGreaterThan(signature.count, 50)
        XCTAssertLessThan(signature.count, 8192)
    }
    func testCookieDomainBoundaryAndCredentials() throws {
        // 合成Cookie，仅验证边界，不包含真实凭据。
        let platform = ExpressPlatform.taobao
        XCTAssertTrue(platform.accepts(domain: ".taobao.com"))
        XCTAssertTrue(platform.accepts(domain: "login.m.taobao.com"))
        XCTAssertFalse(platform.accepts(domain: "eviltaobao.com"))
        XCTAssertFalse(platform.accepts(domain: "taobao.com.example.org"))
        let good = try ["cookie2", "unb"].map { name -> ExpressCookie in
            ExpressCookie(try XCTUnwrap(HTTPCookie(properties: [.name: name, .value: "synthetic", .domain: ".taobao.com", .path: "/"])))
        }
        XCTAssertTrue(platform.hasCredential(good))
        XCTAssertFalse(platform.hasCredential(Array(good.prefix(1))))
        XCTAssertFalse(ExpressPlatform.pdd.hasCredential(good))
        XCTAssertEqual(ExpressPlatform.allCases.count, 4)
    }
    func testRealRedactedTaobaoIdentity() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "express_taobao_identity_redacted", withExtension: "json"))
        let object = try ExpressParser.object(Data(contentsOf: url))
        XCTAssertEqual(try ExpressParser.identity(object, platform: .taobao), "<身份码>")
        XCTAssertThrowsError(try ExpressParser.identity(["data": [:]], platform: .taobao))
        XCTAssertThrowsError(try ExpressParser.object(Data("[]".utf8)))
    }
    func testPddMergeAndMalformedResponses() throws {
        // 合成响应，验证多源合并，不能证明真实平台可用。
        let assistant: [String: Any] = ["result": ["track_info_list": [
            ["tracking_number": "synthetic-parcel", "goods_name": "合成商品", "pick_code": "12***", "status_type_desc": "待取件"],
            ["tracking_number": "", "status_type": 100]
        ]]]
        let station: [String: Any] = ["result": ["combine_list": [["company_name": "合成驿站", "combine_track_list": [
            ["tracking_number": "synthetic-parcel", "pick_code": "合成取件码"]
        ]]]]]
        let (first, rawCount) = try ExpressParser.pddAssistant(assistant)
        XCTAssertEqual(rawCount, 2)
        XCTAssertEqual(first.first?.pickupCode, "")
        XCTAssertEqual(first.first?.station, "")
        let merged = ExpressParser.merge(first, try ExpressParser.pddStation(station))
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].pickupCode, "合成取件码")
        XCTAssertEqual(merged[0].summary, "合成商品")
        XCTAssertEqual(merged[0].station, "合成驿站")
        XCTAssertEqual(merged[0].status, "待取件")
        XCTAssertThrowsError(try ExpressParser.pddAssistant([:]))
        XCTAssertThrowsError(try ExpressParser.pddStation([:]))
        XCTAssertThrowsError(try ExpressParser.taobaoParcels([:]))
        XCTAssertThrowsError(try ExpressParser.sfParcels(["success": true]))
    }
    func testWaybillRejectsScannerURLsAndMaskedValues() {
        // 合成面单输入，不使用真实运单号。
        XCTAssertEqual(ExpressWaybill.normalized("  synthetic123\n"), "SYNTHETIC123")
        XCTAssertNil(ExpressWaybill.normalized("https://example.invalid/SYNTHETIC123"))
        XCTAssertNil(ExpressWaybill.normalized("SYN***123"))
        XCTAssertNil(ExpressWaybill.normalized("ABC"))
    }

    func testEmptyListsAndCodeExtraction() throws {
        // 合成结构测试；明确空数组才算空结果。
        XCTAssertEqual(try ExpressParser.pddStation(["result": ["combine_list": []]]), [])
        XCTAssertEqual(try ExpressParser.sfParcels(["obj": []]), [])
        XCTAssertEqual(try ExpressParser.taobaoParcels(["data": ["data": ["stationPackageAssembleList": []]]]), [])
        XCTAssertEqual(try ExpressParser.identity(["result": ["identification_code": "synthetic"]], platform: .pdd), "synthetic")
        XCTAssertEqual(try ExpressParser.identity(["obj": "synthetic"], platform: .sf), "synthetic")
        XCTAssertEqual(try ExpressParser.identity(["result": ["identityCode": "synthetic"]], platform: .jd), "synthetic")
        XCTAssertThrowsError(try ExpressParser.identity(["obj": ""], platform: .sf))
    }

    func testSFIdentityLocalFormula() {
        // 合成静态段与时钟：验证移植上游的本地身份码公式，不代表平台扫码接受。
        let segment = "1234567890"
        let epoch = Date(timeIntervalSince1970: 1_640_010_000)
        XCTAssertEqual(ExpressSFIdentity.code(staticSegment: segment, at: epoch), "0ACS1234567890")
        XCTAssertEqual(ExpressSFIdentity.code(staticSegment: segment, at: Date(timeIntervalSince1970: 1_640_070_521)), "60521ACS1234567890")
        XCTAssertEqual(ExpressSFIdentity.staticSegment(from: "150610521ACS1234567890"), segment)
        XCTAssertNil(ExpressSFIdentity.staticSegment(from: "150610521ACS123456789"))
        XCTAssertNil(ExpressSFIdentity.staticSegment(from: "150610521ACS12345678901"))
        XCTAssertNil(ExpressSFIdentity.staticSegment(from: "150610521ACSabcdefghij"))
        XCTAssertNil(ExpressSFIdentity.staticSegment(from: "150610521"))
        XCTAssertFalse(ExpressSFIdentity.isValid(segment: ""))
        XCTAssertTrue(ExpressSFIdentity.isValid(segment: segment))
    }

    func testSFStaticSegmentSessionPersistence() throws {
        // 合成会话：验证静态段随 Keychain 会话保存、Cookie 轮换后保留，并兼容无该字段的旧记录。
        func cookie(_ value: String) throws -> ExpressCookie {
            ExpressCookie(try XCTUnwrap(HTTPCookie(properties: [.name: "sessionId", .value: value,
                                                               .domain: "mcs-mimp-web.sf-express.com", .path: "/"])))
        }
        let initial = try [cookie("first")]
        let session = ExpressCredentials.Session(cookies: initial, userAgent: "synthetic", staticSeg: "1234567890")
        let restored = try JSONDecoder().decode(ExpressCredentials.Session.self, from: try JSONEncoder().encode(session))
        XCTAssertEqual(restored, session)
        XCTAssertEqual(restored.staticSeg, "1234567890")
        let rotated = try XCTUnwrap(restored.refreshed([try cookie("updated")], for: .sf))
        XCTAssertEqual(rotated.staticSeg, "1234567890")
        let legacy = try JSONDecoder().decode(ExpressCredentials.Session.self,
                                              from: Data(#"{"cookies":[],"userAgent":"synthetic"}"#.utf8))
        XCTAssertNil(legacy.staticSeg)
    }

    func testSFIdentityWithCachedSegmentUsesLocalPath() async throws {
        // 合成静态段：已缓存时直接本地出码，不发起网络请求，也不伪造平台响应。
        let cookie = ExpressCookie(try XCTUnwrap(HTTPCookie(properties: [.name: "sessionId", .value: "synthetic",
                                                                        .domain: "mcs-mimp-web.sf-express.com", .path: "/"])))
        let record = ExpressCredentials.Session(cookies: [cookie], userAgent: "synthetic", staticSeg: "1234567890")
        let client = ExpressClient(platform: .sf, record: record)
        let before = Date()
        let code = try await client.identity()
        let after = Date()
        XCTAssertTrue([ExpressSFIdentity.code(staticSegment: "1234567890", at: before),
                       ExpressSFIdentity.code(staticSegment: "1234567890", at: after)].contains(code))
        let segment = await client.staticSegmentForSession()
        XCTAssertEqual(segment, "1234567890")
    }
}
