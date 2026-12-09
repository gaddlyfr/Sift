import XCTest
@testable import MacSweep

final class SmokeTests: XCTestCase {
    func testAllSidebarSectionsHaveSymbols() {
        for section in SidebarSection.allCases {
            XCTAssertFalse(section.symbol.isEmpty)
        }
    }
}
