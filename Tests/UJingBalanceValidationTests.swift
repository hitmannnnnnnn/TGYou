import XCTest
@testable import TGYou

final class UJingBalanceValidationTests: XCTestCase {
    // 合成数据：验证非法响应不会显示为零余额。
    func testMissingAmountsAreNotZero() {
        XCTAssertNil(UJingModels.balance(.init(code: 0, message: "", data: [:])))
        XCTAssertNil(UJingModels.balance(.init(code: 0, message: "", data: ["rechargeBalance": false, "giftBalance": 0, "channelBalance": 0])))
    }

    // 合成数据：真实零余额与字符串金额仍可识别。
    func testExplicitAmounts() {
        let result = UJingAPI.UJingResult(code: 0, message: "", data: ["rechargeBalance": "0", "giftBalance": "0", "channelBalance": "0"])
        XCTAssertEqual(UJingModels.balance(result)?.totalFen, 0)
    }
}
extension UJingBalanceValidationTests {
    func testSubjectIDs() {
        XCTAssertEqual(UJingAccount.positiveID(" 123 "), 123)
        XCTAssertEqual(UJingAccount.positiveID(123), 123)
        for bad: Any in [0, -1, true, "0", "null", NSNull()] as [Any] {
            XCTAssertNil(UJingAccount.positiveID(bad))
        }
    }

    func testSchoolRetryIsBounded() {
        let failure = UJingAPI.UJingResult(code: 1, message: "E:001-请求参数验证失败", data: nil)
        XCTAssertTrue(UJingAccount.retrySchool(failure, subject: 123))
        XCTAssertFalse(UJingAccount.retrySchool(failure, subject: UJingAPI.defaultSubjectID))
        XCTAssertFalse(UJingAccount.retrySchool(.init(code: 401, message: "登录失效", data: nil), subject: 123))
        XCTAssertTrue(UJingAccount.retrySchool(.init(code: 0, message: "", data: ["stores": [Any]()]), subject: 123))
    }

    func testSchoolWallet() {
        var data: [String: Any] = ["serviceSubjectId": UJingAPI.defaultSubjectID,
            "serviceSubjectName": "天津工业大学", "rechargeBalance": 0, "giftBalance": 0, "channelBalance": 0]
        func read() -> Int64? {
            UJingAccount.schoolBalance(.init(code: 0, message: "", data: data))?.totalFen
        }
        XCTAssertEqual(read(), 0)
        data["channelBalance"] = 100
        XCTAssertNil(read())
        data["rechargeBalance"] = 100
        XCTAssertEqual(read(), 100)
        data["serviceSubjectId"] = 123
        XCTAssertNil(read())
    }
}

extension UJingBalanceValidationTests {
    func testAlternateShowerRows() {
        let result = UJingAPI.UJingResult(code: 0, message: "", data: [
            "stores": [Any](), "storeList": [["storeId": 77, "storeName": "示例"] as [String: Any]]
        ] as [String: Any])
        XCTAssertEqual(UJingModels.showerStores(result).stores.first?.id, "77")
        XCTAssertFalse(UJingAccount.retrySchool(result, subject: 123))
    }

    func testMaskedMobile() {
        var account = UJingAccount()
        account.mobile = " 00012345678 "
        XCTAssertEqual(account.maskedMobile, "000****5678")
        for raw in ["", "1234", "0123456789x"] {
            account.mobile = raw
            XCTAssertEqual(account.maskedMobile, "手机号未获取")
        }
    }
}
