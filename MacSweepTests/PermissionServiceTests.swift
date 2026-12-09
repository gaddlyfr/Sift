import XCTest
@testable import MacSweep

final class PermissionServiceTests: XCTestCase {
    private var tempHome: URL!

    override func setUpWithError() throws {
        tempHome = FileManager.default.temporaryDirectory.appending(path: "MacSweepTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempHome, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempHome)
    }

    func testNoProbesExistMeansNotBlocked() {
        XCTAssertTrue(PermissionService(homeDirectory: tempHome).hasFullDiskAccess())
    }

    func testReadableProbeMeansAccess() throws {
        try FileManager.default.createDirectory(at: tempHome.appending(path: "Library/Safari"), withIntermediateDirectories: true)
        XCTAssertTrue(PermissionService(homeDirectory: tempHome).hasFullDiskAccess())
    }

    func testUnreadableProbeMeansNoAccess() throws {
        let probe = tempHome.appending(path: "Library/Safari")
        try FileManager.default.createDirectory(at: probe, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: probe.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: probe.path) }
        XCTAssertFalse(PermissionService(homeDirectory: tempHome).hasFullDiskAccess())
    }
}
