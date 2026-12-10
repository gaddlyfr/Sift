import SQLite3
import XCTest
@testable import Sift

final class NewToolsTests: XCTestCase {
    private var guardian: SafetyGuard { SafetyGuard(excludedPaths: [], excludedBundleIDs: [], runningBundleIDs: []) }

    // MARK: Duplikaty

    func testDuplicateFinderGroupsIdenticalContent() throws {
        let temp = try TempDirectory()
        let a = temp.path("Documents/raport.pdf")
        let b = temp.path("Downloads/raport (1).pdf")
        let c = temp.path("Documents/inny.pdf")
        try FileManager.default.createDirectory(at: a.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: b.deletingLastPathComponent(), withIntermediateDirectories: true)
        let payload = Data((0..<200_000).map { UInt8($0 % 251) })
        try payload.write(to: a)
        try payload.write(to: b)
        var other = payload
        other[150_000] = 7 // ten sam rozmiar i początek, inna końcówka
        try other.write(to: c)
        try temp.makeFile("Library/Caches/kopia.bin", bytes: 200_000) // ~/Library jest pomijane

        let groups = DuplicateFinder().findSync(in: temp.url, minimumSize: 1, safetyGuard: guardian) { _ in }
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].files.count, 2)
        XCTAssertEqual(groups[0].wastedBytes, 200_000)
        // Zostaje kopia spoza Pobranych.
        XCTAssertEqual(groups[0].files.first?.url.lastPathComponent, "raport.pdf")
    }

    func testHardLinksAreNotDuplicates() throws {
        let temp = try TempDirectory()
        let a = try temp.makeFile("Docs/a.bin", bytes: 5000)
        try FileManager.default.linkItem(at: a, to: temp.path("Docs/b.bin"))
        XCTAssertTrue(DuplicateFinder().findSync(in: temp.url, minimumSize: 1, safetyGuard: guardian) { _ in }.isEmpty)
    }

    func testLooksLikeCopy() {
        XCTAssertTrue(DuplicateFinder.looksLikeCopy("raport copy"))
        XCTAssertTrue(DuplicateFinder.looksLikeCopy("raport kopia"))
        XCTAssertTrue(DuplicateFinder.looksLikeCopy("raport (2)"))
        XCTAssertTrue(DuplicateFinder.looksLikeCopy("raport 2"))
        XCTAssertTrue(DuplicateFinder.looksLikeCopy("Kopia raport"))
        XCTAssertFalse(DuplicateFinder.looksLikeCopy("raport"))
        XCTAssertFalse(DuplicateFinder.looksLikeCopy("raport2024"))
    }

    // MARK: Projekty

    func testProjectArtifactsDetection() async throws {
        let temp = try TempDirectory()
        try temp.makeFile("Code/web/package.json")
        try temp.makeFile("Code/web/node_modules/react/index.js", bytes: 4000)
        try temp.makeFile("Code/py/main.py")
        try temp.makeFile("Code/py/.venv/pyvenv.cfg")
        try temp.makeFile("Code/py/.venv/lib/x.py", bytes: 3000)
        try temp.makeFile("Code/android/build.gradle.kts")
        try temp.makeFile("Code/android/build/out.apk", bytes: 2000)
        try temp.makeFile("Code/swift/Package.swift")
        try temp.makeFile("Code/swift/.build/debug/app", bytes: 1000)
        // Fałszywe alarmy: „build” bez pliku projektu, „target” bez Cargo.toml.
        try temp.makeFile("Documents/build/notatka.txt")
        try temp.makeFile("Documents/target/plan.txt")

        let artifacts = await ProjectArtifactScanner().scan(root: temp.url, safetyGuard: guardian) { _ in }
        XCTAssertEqual(Set(artifacts.map(\.kind)), [.nodeModules, .pythonVenv, .gradleBuild, .swiftBuild])
        XCTAssertEqual(artifacts.first { $0.kind == .nodeModules }?.projectName, "web")
        XCTAssertNotNil(artifacts.first?.lastActivity)
    }

    // MARK: Mapa dysku

    func testDiskMapSizesAndAggregation() async throws {
        let temp = try TempDirectory()
        try temp.makeFile("big/video.mov", bytes: 3_000_000)
        try temp.makeFile("big/small1.txt", bytes: 10)
        try temp.makeFile("other/a.bin", bytes: 2_000_000)
        let root = await DiskMapScanner().scan(root: temp.url) { _ in }
        XCTAssertGreaterThanOrEqual(root.size, 5_000_000)
        let big = try XCTUnwrap(root.children.first { $0.name == "big" })
        XCTAssertTrue(big.children.contains { $0.name == "video.mov" })
        XCTAssertTrue(big.children.contains { $0.isAggregate }) // drobny plik trafia do „Pozostałe”
        XCTAssertEqual(root.find(big.id)?.name, "big")
        XCTAssertEqual(root.path(to: big.children[0].id)?.count, 3)
        let trimmed = root.removing(big.id)
        XCTAssertNil(trimmed.find(big.id))
        XCTAssertEqual(trimmed.size, root.size - big.size)
    }

    // MARK: Android i Docker

    func testDockerParsing() {
        let output = """
        {"Active":"2","Reclaimable":"1.5GB (60%)","Size":"2.5GB","TotalCount":"5","Type":"Images"}
        {"Active":"0","Reclaimable":"120MB (100%)","Size":"120MB","TotalCount":"3","Type":"Containers"}
        {"Active":"1","Reclaimable":"5GB (90%)","Size":"6GB","TotalCount":"2","Type":"Local Volumes"}
        {"Active":"0","Reclaimable":"512kB","Size":"512kB","TotalCount":"1","Type":"Build Cache"}
        """
        XCTAssertEqual(CacheScanner.parseDockerReclaimable(output), 1_500_000_000 + 120_000_000 + 512_000)
        XCTAssertEqual(CacheScanner.parseDockerSize("0B"), 0)
    }

    func testAndroidCachesAndEmulators() throws {
        let temp = try TempDirectory()
        try temp.makeFile(".gradle/caches/modules/x.jar", bytes: 5000)
        try temp.makeFile(".android/avd/Pixel_8.avd/userdata.img", bytes: 8000)
        try temp.makeFile(".android/avd/Pixel_8.ini", bytes: 100)
        var scanner = CacheScanner(homeDirectory: temp.url, temporaryDirectory: temp.path("tmp"), applicationDirectories: [])
        scanner.queriesSimulators = false
        let items = scanner.scanAndroidAndDocker()
        XCTAssertTrue(items.contains { $0.name.hasPrefix("Gradle") && $0.isSelected })
        let avd = try XCTUnwrap(items.first { $0.url.pathExtension == "avd" })
        XCTAssertFalse(avd.isSelected)
        XCTAssertEqual(avd.extraURLs.first?.lastPathComponent, "Pixel_8.ini")
    }

    func testExtraURLsAreRemovedWithItem() async throws {
        let temp = try TempDirectory()
        let avd = try temp.makeDirectory("avd/Test.avd")
        let ini = try temp.makeFile("avd/Test.ini")
        var item = CleanupItem(url: avd, name: "Test", size: 1, isSelected: true)
        item.extraURLs = [ini]
        let report = await TrashService().remove([item], mode: .permanent, safetyGuard: guardian, context: .cleanup) { _ in }
        XCTAssertEqual(report.removedCount, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: ini.path))
    }

    // MARK: Aktualizacje

    func testVersionComparator() {
        XCTAssertTrue(VersionComparator.isNewer("1.10.0", than: "1.9.9"))
        XCTAssertTrue(VersionComparator.isNewer("v2.0", than: "1.99"))
        XCTAssertFalse(VersionComparator.isNewer("1.2", than: "1.2.0"))
        XCTAssertFalse(VersionComparator.isNewer("4.0.0_1", than: "4.0.0"))
        XCTAssertTrue(VersionComparator.isNewer("4.1.1_1", than: "4.0.0_1"))
    }

    func testAppcastParser() {
        let xml = """
        <?xml version="1.0"?><rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel>
        <item><title>1.9</title><enclosure url="https://x/a-1.9.zip" sparkle:version="190" sparkle:shortVersionString="1.9"/></item>
        <item><title>1.10</title><sparkle:version>200</sparkle:version><sparkle:shortVersionString>1.10</sparkle:shortVersionString>
        <enclosure url="https://x/a-1.10.zip"/></item>
        </channel></rss>
        """
        let latest = AppcastParser.latest(AppcastParser.parse(Data(xml.utf8)))
        XCTAssertEqual(latest?.shortVersion, "1.10")
        XCTAssertEqual(latest?.url?.lastPathComponent, "a-1.10.zip")
    }

    func testBrewOutdatedParsing() {
        let json = """
        {"formulae":[{"name":"git","installed_versions":["2.40"],"current_version":"2.41","pinned":false},
                     {"name":"node","installed_versions":["20"],"current_version":"22","pinned":true}],
         "casks":[{"name":"firefox","installed_versions":["120.0"],"current_version":"121.0"}]}
        """
        let updates = AppUpdateChecker.parseBrewOutdated(Data(json.utf8))
        XCTAssertEqual(updates.map(\.name), ["firefox", "git"])
        XCTAssertEqual(updates.first?.source, .homebrewCask)
    }

    // MARK: Prywatność

    func testPrivacyScannerFindsBrowserTraces() throws {
        let temp = try TempDirectory()
        try temp.makeFile("Library/Safari/History.db")
        try temp.makeFile("Library/Application Support/Google/Chrome/Default/History")
        try temp.makeFile("Library/Application Support/Google/Chrome/Profile 1/Cookies")
        try temp.makeFile("Library/Application Support/Google/Chrome/Default/Bookmarks") // zakładki zostają
        try temp.makeFile("Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.RecentDocuments.sfl3")
        let traces = PrivacyScanner(homeDirectory: temp.url).scan()
        XCTAssertTrue(traces.contains { $0.group == "Safari" && $0.kind == .history })
        let chrome = traces.filter { $0.group == "Google Chrome" }
        XCTAssertEqual(Set(chrome.map(\.kind)), [.history, .cookies])
        XCTAssertFalse(traces.flatMap(\.urls).contains { $0.lastPathComponent == "Bookmarks" })
        XCTAssertTrue(traces.contains { $0.kind == .recentItems })
    }

    func testTCCReader() throws {
        let temp = try TempDirectory()
        let path = temp.path("TCC.db").path
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(path, &db), SQLITE_OK)
        let sql = """
        CREATE TABLE access (service TEXT, client TEXT, client_type INTEGER, auth_value INTEGER, last_modified INTEGER);
        INSERT INTO access VALUES ('kTCCServiceCamera','us.zoom.xos',0,2,1700000000);
        INSERT INTO access VALUES ('kTCCServiceMicrophone','/usr/local/bin/tool',1,0,0);
        """
        XCTAssertEqual(sqlite3_exec(db, sql, nil, nil, nil), SQLITE_OK)
        sqlite3_close(db)
        let rows = TCCReader.read(database: URL(fileURLWithPath: path), isSystem: false)
        XCTAssertEqual(rows.count, 2)
        let camera = try XCTUnwrap(rows.first { $0.service == "kTCCServiceCamera" })
        XCTAssertTrue(camera.allowed)
        XCTAssertTrue(camera.isBundleID)
        XCTAssertFalse(rows.first { $0.service == "kTCCServiceMicrophone" }!.allowed)
        XCTAssertEqual(TCCService.tccutilName("kTCCServiceCamera"), "Camera")
        XCTAssertNotNil(TCCService.settingsURL("kTCCServiceCamera"))
    }

    // MARK: Raport roczny i praca w tle

    func testYearReport() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Warsaw")!
        func date(_ y: Int, _ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }
        let entries = [
            CleanupHistoryEntry(date: date(2026, 3, 2), source: .smartScan, freedBytes: 2_000_000_000, removedCount: 10, failedCount: 0,
                                movedToTrash: true, categories: ["userCaches": 1_500_000_000, "logs": 500_000_000]),
            CleanupHistoryEntry(date: date(2026, 3, 9), source: .smartScan, freedBytes: 1_000_000_000, removedCount: 5, failedCount: 0,
                                movedToTrash: true, categories: ["xcode": 1_000_000_000]),
            CleanupHistoryEntry(date: date(2026, 7, 1), source: .duplicates, freedBytes: 500_000_000, removedCount: 2, failedCount: 0, movedToTrash: true),
            CleanupHistoryEntry(date: date(2025, 7, 1), source: .largeFiles, freedBytes: 9, removedCount: 1, failedCount: 0, movedToTrash: true),
        ]
        let report = YearReport.build(year: 2026, entries: entries, calendar: calendar)
        XCTAssertEqual(report.totalFreed, 3_500_000_000)
        XCTAssertEqual(report.operations, 3)
        XCTAssertEqual(report.bestMonth, 2)
        XCTAssertEqual(report.topCategories.first?.kind, .userCaches)
        XCTAssertEqual(report.topSources.first?.source, .smartScan)
        XCTAssertEqual(report.longestWeekStreak, 2)
        XCTAssertEqual(YearReport.years(in: entries, calendar: calendar), [2026, 2025])
        XCTAssertTrue(YearReport.isNextWeek(202701, after: 202652))
    }

    @MainActor
    func testScheduleAndLowSpace() {
        let now = Date()
        XCTAssertFalse(BackgroundService.isDue(interval: .off, last: nil, now: now))
        XCTAssertTrue(BackgroundService.isDue(interval: .weekly, last: nil, now: now))
        XCTAssertFalse(BackgroundService.isDue(interval: .weekly, last: now.addingTimeInterval(-3 * 86_400), now: now))
        XCTAssertTrue(BackgroundService.isDue(interval: .weekly, last: now.addingTimeInterval(-7 * 86_400), now: now))
        XCTAssertTrue(BackgroundService.isLowSpace(available: 5_000_000_000, thresholdGB: 10))
        XCTAssertFalse(BackgroundService.isLowSpace(available: 5_000_000_000, thresholdGB: 0))
        XCTAssertFalse(BackgroundService.isLowSpace(available: 50_000_000_000, thresholdGB: 10))
    }

    func testQuickCleanUsesOnlySafeCategories() {
        XCTAssertFalse(QuickCleaner.safeCategories.contains(.oldDownloads))
        XCTAssertFalse(QuickCleaner.safeCategories.contains(.unusedApps))
        XCTAssertFalse(QuickCleaner.safeCategories.contains(.trash))
        XCTAssertFalse(QuickCleaner.safeCategories.contains(.androidDocker))
    }

    func testOldSettingsDecodeWithNewDefaults() throws {
        let old = #"{"oldFilesDays":30,"unusedAppsDays":60,"largeFileThresholdMB":200,"excludedPaths":[],"excludedBundleIDs":[],"deletionMode":"trash"}"#
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(old.utf8))
        XCTAssertEqual(settings.oldFilesDays, 30)
        XCTAssertTrue(settings.menuBarEnabled)
        XCTAssertEqual(settings.autoClean, .off)
        XCTAssertFalse(settings.appUpdatesEnabled)
    }
}
