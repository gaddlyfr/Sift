import XCTest
@testable import Sift

final class SmokeTests: XCTestCase {
    func testAllSidebarSectionsHaveSymbols() {
        for section in SidebarSection.allCases {
            XCTAssertFalse(section.symbol.isEmpty)
        }
    }
}
