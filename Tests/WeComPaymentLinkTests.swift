import XCTest
@testable import TGYou

final class WeComPaymentLinkTests: XCTestCase {
    func testPaymentHall() throws {
        let url = try XCTUnwrap(URLComponents(url: WeComPaymentLink.hallURL, resolvingAgainstBaseURL: false))
        XCTAssertEqual(url.queryItems?.first?.value, "http://wxykt.tiangong.edu.cn/charge-app/#/home")
        XCTAssertEqual(url.queryItems?.count, 1)
    }

    func testCampusCardHome() throws {
        let launch = try XCTUnwrap(URLComponents(url: WeComPaymentLink.launchURL, resolvingAgainstBaseURL: false))
        XCTAssertEqual(launch.scheme, "wxwork")
        XCTAssertEqual(launch.host, "openurl")
        XCTAssertNil(launch.fragment)
        XCTAssertEqual(launch.percentEncodedQuery,
                       "url=http%3A%2F%2Fwxykt.tiangong.edu.cn%2Fplat%2FshouyeUser")
        XCTAssertEqual(launch.queryItems?.first(where: { $0.name == "url" })?.value,
                       "http://wxykt.tiangong.edu.cn/plat/shouyeUser")
    }
}
