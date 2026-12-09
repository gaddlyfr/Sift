import XCTest
@testable import Sift

final class LegacyMigrationTests: XCTestCase {
    func testSettingsCopiedOnceWithoutOverwriting() throws {
        let oldSuite = "SiftOld-\(UUID().uuidString)", newSuite = "SiftNew-\(UUID().uuidString)"
        let old = try XCTUnwrap(UserDefaults(suiteName: oldSuite)), new = try XCTUnwrap(UserDefaults(suiteName: newSuite))
        defer { old.removePersistentDomain(forName: oldSuite); new.removePersistentDomain(forName: newSuite) }
        var settings = AppSettings()
        settings.excludedPaths = ["/Users/test/Projekty"]
        old.set(try JSONEncoder().encode(settings), forKey: "MacSweep.settings")

        XCTAssertTrue(LegacyMigration.migrateSettings(from: old, to: new, flag: "flag"))
        let store = MainActor.assumeIsolated { SettingsStore(defaults: new) }
        MainActor.assumeIsolated { XCTAssertEqual(store.settings.excludedPaths, ["/Users/test/Projekty"]) }
        XCTAssertFalse(LegacyMigration.migrateSettings(from: old, to: new, flag: "flag"), "Tylko raz")
    }

    func testHistoryDirectoryMovedOnlyWhenNewMissing() throws {
        let base = FileManager.default.temporaryDirectory.appending(path: "SiftMigration-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: base) }
        let old = base.appending(path: "MacSweep"), new = base.appending(path: "Sift")
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
        try Data("[]".utf8).write(to: old.appending(path: "history.json"))

        XCTAssertTrue(LegacyMigration.migrateDirectory(from: old, to: new))
        XCTAssertTrue(FileManager.default.fileExists(atPath: new.appending(path: "history.json").path))
        XCTAssertFalse(LegacyMigration.migrateDirectory(from: old, to: new))
    }

    func testIdentifiers() {
        XCTAssertEqual(LegacyMigration.oldBundleID, "com.local.macsweep")
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.local.sift")
        XCTAssertEqual(HistoryStore.defaultDirectory.lastPathComponent, "Sift")
    }
}
