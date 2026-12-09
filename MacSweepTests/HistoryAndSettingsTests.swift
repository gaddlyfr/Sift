import XCTest
@testable import MacSweep

@MainActor
final class HistoryAndSettingsTests: XCTestCase {
    func testHistoryPersistsToJSON() throws {
        let temp = try TempDirectory()
        let store = HistoryStore(directory: temp.path("AppSupport/MacSweep"))
        XCTAssertTrue(store.entries.isEmpty)

        var report = CleanupReport()
        report.freedBytes = 1_500_000
        report.removedCount = 3
        report.failures = [.init(path: "/x", reason: "denied")]
        store.record(report, source: .smartScan)
        report.freedBytes = 500
        store.record(report, source: .uninstaller)

        XCTAssertTrue(FileManager.default.fileExists(atPath: store.fileURL.path))
        let reloaded = HistoryStore(directory: temp.path("AppSupport/MacSweep"))
        XCTAssertEqual(reloaded.entries.count, 2)
        XCTAssertEqual(reloaded.totalFreed, 1_500_500)
        XCTAssertEqual(reloaded.entries.first?.failedCount, 1)

        reloaded.clear()
        XCTAssertTrue(HistoryStore(directory: temp.path("AppSupport/MacSweep")).entries.isEmpty)
    }

    func testEmptyReportsAreNotRecorded() throws {
        let temp = try TempDirectory()
        let store = HistoryStore(directory: temp.url)
        store.record(CleanupReport(), source: .largeFiles)
        XCTAssertTrue(store.entries.isEmpty)
    }

    func testSettingsDefaultsAndPersistence() throws {
        let suite = "MacSweepTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.settings.deletionMode, .trash, "Domyślnie do Kosza")
        XCTAssertEqual(store.settings.oldFilesDays, 90)
        XCTAssertEqual(store.settings.largeFileThresholdMB, 100)

        store.settings.deletionMode = .permanent
        store.settings.excludedPaths = ["/Users/x/keep"]
        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.settings.deletionMode, .permanent)
        XCTAssertEqual(reloaded.settings.excludedPaths, ["/Users/x/keep"])
        XCTAssertEqual(reloaded.makeSafetyGuard().excludedPaths, ["/Users/x/keep"])
    }

    func testSettingsDecodingToleratesMissingKeys() throws {
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"oldFilesDays": 30}"#.utf8))
        XCTAssertEqual(decoded.oldFilesDays, 30)
        XCTAssertEqual(decoded.deletionMode, .trash)
    }

    func testSmartScanFlowWithMocks() async throws {
        struct FakeScanner: CacheScanning {
            func scan(categories: [CleanupCategoryKind], options: ScanOptions, progress: @escaping @Sendable (ScanProgress) -> Void) async -> [CleanupCategory] {
                [
                    CleanupCategory(kind: .userCaches, items: [
                        CleanupItem(url: URL(fileURLWithPath: "/a"), name: "a", size: 100, isSelected: true),
                        CleanupItem(url: URL(fileURLWithPath: "/b"), name: "b", size: 50, isSelected: true),
                    ]),
                    CleanupCategory(kind: .oldDownloads, items: [
                        CleanupItem(url: URL(fileURLWithPath: "/c"), name: "c", size: 1000, isSelected: false),
                    ]),
                ]
            }
        }
        final class RecordingTrash: TrashServicing, @unchecked Sendable {
            var removed: [CleanupItem] = []
            func remove(_ items: [CleanupItem], mode: DeletionMode, safetyGuard: SafetyGuard, context: SafetyGuard.Context, progress: @escaping @Sendable (Double) -> Void) async -> CleanupReport {
                removed += items
                return CleanupReport(freedBytes: items.reduce(0) { $0 + $1.size }, removedCount: items.count, movedToTrash: mode == .trash)
            }
        }
        let suite = "MacSweepTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let trash = RecordingTrash()
        var finished: CleanupReport?
        let viewModel = SmartScanViewModel(scanner: FakeScanner(), trash: trash, settings: SettingsStore(defaults: defaults)) { finished = $0 }

        viewModel.startScan()
        for _ in 0..<100 where viewModel.phase != .summary { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(viewModel.phase, .summary)
        XCTAssertEqual(viewModel.selectedSize, 150, "Ryzykowne elementy domyślnie odznaczone")

        viewModel.setItem("/b#b", in: .userCaches, selected: false)
        XCTAssertEqual(viewModel.categories.first?.selectionState, .some)
        viewModel.clean()
        for _ in 0..<100 where finished == nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(trash.removed.map(\.name), ["a"])
        XCTAssertEqual(finished?.freedBytes, 100)
        XCTAssertEqual(viewModel.categories.flatMap(\.items).map(\.name).sorted(), ["b", "c"])
    }
}
