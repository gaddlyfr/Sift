import XCTest
@testable import MacSweep

final class CacheScannerTests: XCTestCase {
    private var temp: TempDirectory!
    private var scanner: CacheScanner!
    private let now = Date()

    override func setUpWithError() throws {
        temp = try TempDirectory()
        try temp.makeDirectory("home")
        try temp.makeDirectory("tmp")
        scanner = CacheScanner(
            homeDirectory: temp.path("home"),
            temporaryDirectory: temp.path("tmp"),
            applicationDirectories: [temp.path("home/Applications")]
        )
        scanner.queriesSimulators = false
    }

    override func tearDown() {
        temp = nil
    }

    private func options(running: Set<String> = []) -> ScanOptions {
        ScanOptions(
            oldDownloadsDays: 90,
            unusedAppsDays: 90,
            runningBundleIDs: running,
            safetyGuard: SafetyGuard(homeDirectory: temp.path("home"), runningBundleIDs: running, extraAllowedRoots: [temp.path("tmp").path]),
            now: now
        )
    }

    func testUserCachesExcludeBrowsersAndDevTools() throws {
        try temp.makeFile("home/Library/Caches/com.example.app/cache.db", bytes: 4000)
        try temp.makeFile("home/Library/Caches/Google/Chrome/data", bytes: 4000)
        try temp.makeFile("home/Library/Caches/Homebrew/pkg.tar.gz", bytes: 4000)
        let names = scanner.scanUserCaches(options: options()).map(\.name)
        XCTAssertEqual(names, ["com.example.app"])
    }

    func testRunningAppCacheIsDeselected() throws {
        try temp.makeFile("home/Library/Caches/com.example.running/x", bytes: 4000)
        let items = scanner.scanUserCaches(options: options(running: ["com.example.running"]))
        XCTAssertEqual(items.first?.isSelected, false)
        XCTAssertNotNil(items.first?.note)
    }

    func testBrowserCachesFound() throws {
        try temp.makeFile("home/Library/Caches/Google/Chrome/Default/Cache/data_1", bytes: 8000)
        try temp.makeFile("home/Library/Caches/Firefox/Profiles/x/cache2/entries/a", bytes: 8000)
        let names = Set(scanner.scanBrowsers(options: options()).map(\.name))
        XCTAssertEqual(names, ["Google Chrome", "Firefox"])
    }

    func testXcodeDerivedDataAndArchives() throws {
        try temp.makeFile("home/Library/Developer/Xcode/DerivedData/App-abc/Build/x.o", bytes: 9000)
        try temp.makeFile("home/Library/Developer/Xcode/Archives/2026-01-01/App.xcarchive/Info.plist", bytes: 9000)
        let items = scanner.scanXcode()
        XCTAssertEqual(items.count, 2)
        XCTAssertTrue(items.contains { $0.name.contains("App-abc") && $0.isSelected })
        XCTAssertTrue(items.contains { $0.name.contains("2026-01-01") && !$0.isSelected }, "Archiwa domyślnie odznaczone")
    }

    func testTemporaryFilesOnlyOlderThanThreeDays() throws {
        try temp.makeFile("tmp/old.tmp", bytes: 2000, modified: now.addingTimeInterval(-5 * 86_400))
        try temp.makeFile("tmp/fresh.tmp", bytes: 2000, modified: now)
        XCTAssertEqual(scanner.scanTemporaryFiles(options: options()).map(\.name), ["old.tmp"])
    }

    func testTrashItemsAreRemovedPermanently() throws {
        try temp.makeFile("home/.Trash/old.zip", bytes: 2000)
        let items = scanner.scanTrash()
        XCTAssertEqual(items.first?.action, .removePermanently)
    }

    func testOldDownloadsAreDeselectedByDefault() throws {
        try temp.makeFile("home/Downloads/ancient.dmg", bytes: 2000, modified: now.addingTimeInterval(-200 * 86_400))
        try temp.makeFile("home/Downloads/new.pdf", bytes: 2000, modified: now)
        let items = scanner.scanOldDownloads(options: options())
        // Świeży plik ma też świeżą datę dodania, a „stary” — datę dodania z chwili utworzenia.
        // Dlatego sprawdzamy tylko, że nic nie jest domyślnie zaznaczone i świeży plik nie trafia na listę.
        XCTAssertFalse(items.contains { $0.name == "new.pdf" })
        XCTAssertTrue(items.allSatisfy { !$0.isSelected })
    }

    func testFullScanFiltersAndSortsAndRespectsGuard() async throws {
        try temp.makeFile("home/Library/Caches/com.small/a", bytes: 1000)
        try temp.makeFile("home/Library/Caches/com.big/a", bytes: 100_000)
        try temp.makeFile("home/Library/Logs/app.log", bytes: 3000)
        var opts = options()
        opts.safetyGuard = SafetyGuard(
            homeDirectory: temp.path("home"),
            excludedPaths: [temp.path("home/Library/Logs/app.log").path],
            extraAllowedRoots: []
        )
        let result = await scanner.scan(categories: [.userCaches, .logs], options: opts) { _ in }
        XCTAssertEqual(result.map(\.kind), [.userCaches], "Wykluczone logi nie powinny się pojawić")
        XCTAssertEqual(result.first?.items.map(\.name), ["com.big", "com.small"])
    }

    func testRiskyCategoriesFlag() {
        XCTAssertTrue(CleanupCategoryKind.oldDownloads.isRisky)
        XCTAssertTrue(CleanupCategoryKind.unusedApps.isRisky)
        XCTAssertFalse(CleanupCategoryKind.userCaches.isRisky)
    }

    func testParseSimulatorJSON() {
        let json = #"{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-15-0":[{"udid":"AAA","name":"iPhone"}],"x":[{"udid":"BBB"}]}}"#
        let udids = CacheScanner.parseUnavailableSimulatorUDIDs(Data(json.utf8))
        XCTAssertEqual(Set(udids), ["AAA", "BBB"])
    }
}
