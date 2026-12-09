import XCTest
@testable import MacSweep

final class SystemMonitorTests: XCTestCase {
    func testSnapshotValuesAreSane() async {
        let monitor = SystemMonitor()
        _ = await monitor.snapshot()
        let snapshot = await monitor.snapshot()
        XCTAssertGreaterThanOrEqual(snapshot.cpuUsage, 0)
        XCTAssertLessThanOrEqual(snapshot.cpuUsage, 1)
        XCTAssertGreaterThan(snapshot.memoryTotal, 0)
        XCTAssertLessThanOrEqual(snapshot.memoryUsed, snapshot.memoryTotal)
        XCTAssertGreaterThan(snapshot.diskTotal, 0)
        XCTAssertGreaterThan(snapshot.uptime, 0)
    }

    func testUptimeFormatting() {
        XCTAssertFalse(DashboardView.uptimeText(3 * 86_400 + 3600).isEmpty)
    }

    @MainActor
    func testViewModelKeepsBoundedHistory() async {
        struct FakeMonitor: SystemMonitoring {
            func snapshot() async -> SystemSnapshot { SystemSnapshot(cpuUsage: 0.5) }
        }
        let viewModel = DashboardViewModel(monitor: FakeMonitor())
        for _ in 0..<50 { await viewModel.refresh() }
        XCTAssertEqual(viewModel.cpuHistory.count, 30)
        XCTAssertEqual(viewModel.snapshot.cpuUsage, 0.5)
    }
}
