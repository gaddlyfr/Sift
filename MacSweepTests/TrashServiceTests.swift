import XCTest
@testable import MacSweep

final class TrashServiceTests: XCTestCase {
    func testPermanentRemovalAndGuardBlocking() async throws {
        let temp = try TempDirectory()
        let home = temp.path("home")
        let removable = try temp.makeFile("home/Library/Caches/com.example/a", bytes: 2000)
        let protected = try temp.makeFile("home/Library/Keychains/login.keychain-db", bytes: 2000)
        let guardian = SafetyGuard(homeDirectory: home, extraAllowedRoots: [])
        let items = [
            CleanupItem(url: removable.deletingLastPathComponent(), name: "cache", size: 2000, isSelected: true),
            CleanupItem(url: protected, name: "keychain", size: 2000, isSelected: true),
        ]
        let report = await TrashService().remove(items, mode: .permanent, safetyGuard: guardian, context: .cleanup) { _ in }
        XCTAssertEqual(report.removedCount, 1)
        XCTAssertEqual(report.freedBytes, 2000)
        XCTAssertEqual(report.failures.count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: removable.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: protected.path), "Pęk kluczy nie może zostać usunięty")
    }

    func testCommandItemsUseRunner() async throws {
        let item = CleanupItem(
            url: URL(fileURLWithPath: "/tmp"),
            name: "sims",
            size: 5000,
            isSelected: true,
            action: .command(executable: "/usr/bin/xcrun", arguments: ["simctl", "delete", "unavailable"])
        )
        let service = TrashService(runCommand: { executable, arguments in
            XCTAssertEqual(executable, "/usr/bin/xcrun")
            XCTAssertEqual(arguments, ["simctl", "delete", "unavailable"])
            return ShellRunner.Output(status: 0, stdout: "", stderr: "")
        })
        let report = await service.remove([item], mode: .trash, safetyGuard: SafetyGuard(), context: .cleanup) { _ in }
        XCTAssertEqual(report.freedBytes, 5000)
        XCTAssertTrue(report.failures.isEmpty)
    }

    func testMissingFileIsSkippedSilently() async throws {
        let temp = try TempDirectory()
        let url = temp.path("home/Library/Caches/gone")
        let guardian = SafetyGuard(homeDirectory: temp.path("home"), extraAllowedRoots: [])
        let item = CleanupItem(url: url, name: "gone", size: 10, isSelected: true)
        let report = await TrashService().remove([item], mode: .permanent, safetyGuard: guardian, context: .cleanup) { _ in }
        XCTAssertEqual(report.removedCount, 0)
        XCTAssertTrue(report.failures.isEmpty)
    }
}
