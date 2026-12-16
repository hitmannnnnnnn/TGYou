import XCTest
@testable import TGYou

final class RecoverySiteTests: XCTestCase {
    func testSchoolRedirects() throws {
        for path in ["gotoLogin", "login"] {
            let url = try XCTUnwrap(URL(string: "http://jwxs.tiangong.edu.cn/" + path))
            XCTAssertFalse(RecoverySite.allowed(url))
            let upgraded = try XCTUnwrap(RecoverySite.secureRedirect(url, method: "GET"))
            XCTAssertTrue(RecoverySite.allowed(upgraded))
            XCTAssertEqual(upgraded.path, "/" + path)
            XCTAssertNil(RecoverySite.secureRedirect(url, method: "POST"))
        }
    }

    func testRejectsUntrustedNavigation() throws {
        for value in ["https://jwxs.tiangong.edu.cn.example.org/login",
                      "https://jwxs.tiangong.edu.cn:8080/login", "http://example.org/login",
                      "http://jwxs.tiangong.edu.cn/forgetPassword/inputLoginID"] {
            let url = try XCTUnwrap(URL(string: value))
            XCTAssertFalse(RecoverySite.allowed(url))
            XCTAssertNil(RecoverySite.secureRedirect(url, method: "GET"))
        }
    }
}
