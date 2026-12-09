import XCTest
@testable import MacSweep

final class SafetyGuardTests: XCTestCase {
    private var home: URL!
    private var guardian: SafetyGuard!

    override func setUpWithError() throws {
        home = FileManager.default.temporaryDirectory
            .appending(path: "MacSweepSafety-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        guardian = SafetyGuard(homeDirectory: home, extraAllowedRoots: ["/Applications"])
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: home)
    }

    private func homePath(_ relative: String) -> URL {
        home.appending(path: relative)
    }

    // MARK: Ścieżki systemowe

    func testBlocksSystemLocations() {
        let paths = [
            "/System", "/System/Library/CoreServices/Finder.app", "/usr/bin/ls", "/usr/local/bin/brew",
            "/bin/sh", "/sbin/mount", "/private/var/db/receipts", "/var/db/x", "/Library/Apple/System",
            "/System/Applications/Notes.app", "/etc/hosts",
        ]
        for path in paths {
            XCTAssertEqual(guardian.evaluate(URL(fileURLWithPath: path)), .blocked(.systemLocation), path)
        }
    }

    func testSystemBlockIsCaseInsensitive() {
        XCTAssertFalse(guardian.isAllowed(URL(fileURLWithPath: "/system/library/Fonts")))
        XCTAssertFalse(guardian.isAllowed(URL(fileURLWithPath: "/USR/lib")))
    }

    func testPrefixMatchingIsComponentWise() {
        XCTAssertTrue(SafetyGuard.isPath("/usr/lib", within: "/usr"))
        XCTAssertFalse(SafetyGuard.isPath("/usrdata/x", within: "/usr"))
        XCTAssertFalse(SafetyGuard.isPath("/Systematic", within: "/System"))
    }

    func testPathTraversalIsNormalized() {
        let sneaky = URL(fileURLWithPath: home.path + "/Library/Caches/../../../../../../System/Library")
        XCTAssertFalse(guardian.isAllowed(sneaky))
    }

    func testBlocksRootDirectories() {
        for path in ["/", "/Applications", "/Library", "/Users", "/Applications/Utilities"] {
            XCTAssertFalse(guardian.isAllowed(URL(fileURLWithPath: path)), path)
        }
        for relative in ["", "Library", "Library/Caches", "Library/Application Support", "Downloads", ".Trash", "Library/Developer/Xcode/DerivedData"] {
            XCTAssertEqual(guardian.evaluate(homePath(relative)), .blocked(.protectedRoot), relative)
        }
    }

    func testBlocksOutsideAllowedRoots() {
        XCTAssertEqual(guardian.evaluate(URL(fileURLWithPath: "/Library/Caches/com.example")), .blocked(.outsideAllowedRoots))
        XCTAssertEqual(guardian.evaluate(URL(fileURLWithPath: "/Users/someoneelse/file")), .blocked(.outsideAllowedRoots))
        XCTAssertFalse(guardian.isAllowed(URL(string: "https://example.com/file")!))
    }

    // MARK: Dane użytkownika

    func testBlocksProtectedUserData() {
        let relatives = [
            "Library/Keychains/login.keychain-db",
            "Library/Mobile Documents/com~apple~CloudDocs/file.txt",
            "Library/Mail/V10",
            "Library/Messages/chat.db",
            "Library/Photos/Libraries",
            "Movies/Something.photoslibrary/database",
        ]
        for relative in relatives {
            XCTAssertEqual(guardian.evaluate(homePath(relative), context: .userSelectedFile), .blocked(.protectedUserData), relative)
        }
    }

    func testPersonalDataBlockedAutomaticallyButAllowedForManualSelection() {
        let movie = homePath("Movies/holiday.mov")
        let document = homePath("Documents/report.pdf")
        XCTAssertEqual(guardian.evaluate(movie, context: .cleanup), .blocked(.protectedUserData))
        XCTAssertEqual(guardian.evaluate(document, context: .uninstall), .blocked(.protectedUserData))
        XCTAssertTrue(guardian.isAllowed(movie, context: .userSelectedFile))
        XCTAssertTrue(guardian.isAllowed(document, context: .userSelectedFile))
    }

    func testAllowsTypicalCleanupTargets() {
        let relatives = [
            "Library/Caches/com.example.app",
            "Library/Logs/DiagnosticReports/crash.ips",
            "Library/Developer/Xcode/DerivedData/MyApp-abc",
            "Library/Caches/com.apple.Safari",
            ".Trash/old.zip",
            "Downloads/installer.dmg",
        ]
        for relative in relatives {
            XCTAssertTrue(guardian.isAllowed(homePath(relative)), relative)
        }
    }

    // MARK: Aplikacje

    private func makeApp(named name: String, bundleID: String, in directory: URL) throws -> URL {
        let app = directory.appending(path: "\(name).app")
        let contents = app.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist: [String: Any] = ["CFBundleIdentifier": bundleID, "CFBundleName": name]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appending(path: "Info.plist"))
        return app
    }

    func testBlocksAppleApplications() throws {
        let apps = homePath("Applications")
        let safari = try makeApp(named: "Safari", bundleID: "com.apple.Safari", in: apps)
        let other = try makeApp(named: "Other", bundleID: "com.example.other", in: apps)
        XCTAssertEqual(guardian.evaluate(safari, context: .uninstall), .blocked(.appleApplication))
        XCTAssertTrue(guardian.isAllowed(other, context: .uninstall))
        XCTAssertTrue(SafetyGuard.isAppleBundleID("com.apple.dt.Xcode"))
        XCTAssertFalse(SafetyGuard.isAppleBundleID("com.applesauce.app"))
    }

    func testBlocksRunningApplicationAndItsContainers() throws {
        let running = SafetyGuard(homeDirectory: home, runningBundleIDs: ["com.example.Running"], extraAllowedRoots: [])
        let app = try makeApp(named: "Running", bundleID: "com.example.running", in: homePath("Applications"))
        XCTAssertEqual(running.evaluate(app, context: .uninstall), .blocked(.runningApplication))
        XCTAssertEqual(running.evaluate(homePath("Library/Containers/com.example.Running/Data")), .blocked(.runningApplication))
        XCTAssertEqual(running.evaluate(homePath("Library/Group Containers/ABCDE12345.com.example.running")), .blocked(.runningApplication))
        XCTAssertTrue(running.isAllowed(homePath("Library/Containers/com.example.other")))
    }

    // MARK: Wykluczenia

    func testUserExclusions() {
        let excluded = SafetyGuard(
            homeDirectory: home,
            excludedPaths: [homePath("Library/Caches/keep-me").path],
            excludedBundleIDs: ["com.example.Precious"],
            extraAllowedRoots: []
        )
        XCTAssertEqual(excluded.evaluate(homePath("Library/Caches/keep-me/file")), .blocked(.userExclusion))
        XCTAssertEqual(excluded.evaluate(homePath("Library/Caches/com.example.precious")), .blocked(.userExclusion))
        XCTAssertTrue(excluded.isAllowed(homePath("Library/Caches/other")))
    }

    // MARK: Symlinki

    func testSymlinkPointingToSystemIsBlocked() throws {
        let caches = homePath("Library/Caches")
        try FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)
        let link = caches.appending(path: "evil")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(fileURLWithPath: "/System/Library"))
        XCTAssertFalse(guardian.isAllowed(link))
    }

    func testSymlinkedParentIntoProtectedDataIsBlocked() throws {
        let keychains = homePath("Library/Keychains")
        try FileManager.default.createDirectory(at: keychains, withIntermediateDirectories: true)
        let caches = homePath("Library/Caches")
        try FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)
        let link = caches.appending(path: "redirect")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: keychains)
        XCTAssertFalse(guardian.isAllowed(link.appending(path: "login.keychain-db")))
    }
}
