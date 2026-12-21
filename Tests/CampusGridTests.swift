import XCTest
@testable import TGYou

final class CampusGridTests: XCTestCase {
    func testOrderAndBounds() {
        let ids = Array(0..<9)
        XCTAssertEqual(CampusGrid.order("1,1,2,3,4,5,6,7,8"), ids)
        for id in ids {
            for target in ids {
                let result = CampusGrid.move(ids, id, to: target)
                XCTAssertEqual(result[target], id)
                XCTAssertEqual(CampusGrid.order(result.map(String.init).joined(separator: ",")), result)
                XCTAssertEqual(CampusGrid.move(result, id, to: id), ids)
            }
        }
        let end = CampusGrid.position(4, CGSize(width: 800, height: -500), 120)
        XCTAssertEqual(end.target, 2)
        XCTAssertEqual(end.offset, CGSize(width: 120, height: -120))
    }
}
