import XCTest
@testable import MacSweep

final class MaintenanceTests: XCTestCase {
    func testAppleScriptEscaping() {
        let source = MaintenanceService.appleScriptSource(for: #"echo "hi" \ there"#)
        XCTAssertEqual(source, #"do shell script "echo \"hi\" \\ there" with administrator privileges"#)
    }

    func testCommandsMatchSpecification() {
        XCTAssertEqual(MaintenanceTask.flushDNS.adminShellCommand, "/usr/bin/dscacheutil -flushcache; /usr/bin/killall -HUP mDNSResponder")
        XCTAssertEqual(MaintenanceTask.purgeMemory.adminShellCommand, "/usr/sbin/purge")
        XCTAssertEqual(MaintenanceTask.reindexSpotlight.adminShellCommand, "/usr/bin/mdutil -E /")
        XCTAssertNil(MaintenanceTask.rebuildLaunchServices.adminShellCommand)
        XCTAssertNotNil(MaintenanceTask.rebuildLaunchServices.userCommand)
        XCTAssertTrue(MaintenanceTask.reindexSpotlight.needsConfirmation)
    }

    @MainActor
    func testViewModelStates() async {
        struct OK: MaintenanceRunning { func run(_ task: MaintenanceTask) async throws {} }
        struct Cancel: MaintenanceRunning {
            func run(_ task: MaintenanceTask) async throws { throw MaintenanceService.MaintenanceError.cancelled }
        }
        struct Fail: MaintenanceRunning {
            func run(_ task: MaintenanceTask) async throws { throw MaintenanceService.MaintenanceError.failed("boom") }
        }
        let ok = MaintenanceViewModel(service: OK())
        await ok.run(.flushDNS)
        if case .succeeded = ok.state(of: .flushDNS) {} else { XCTFail("Oczekiwano sukcesu") }

        let cancel = MaintenanceViewModel(service: Cancel())
        await cancel.run(.purgeMemory)
        XCTAssertEqual(cancel.state(of: .purgeMemory), .idle)

        let fail = MaintenanceViewModel(service: Fail())
        await fail.run(.purgeMemory)
        XCTAssertEqual(fail.state(of: .purgeMemory), .failed("boom"))
    }
}
