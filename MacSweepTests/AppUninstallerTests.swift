import XCTest
@testable import MacSweep

final class AppUninstallerTests: XCTestCase {
    // MARK: Dopasowanie nazw

    func testMatchesByBundleID() {
        let id = "com.example.Editor"
        XCTAssertTrue(AppUninstaller.matches(entryName: "com.example.Editor", bundleID: id, appName: "Editor"))
        XCTAssertTrue(AppUninstaller.matches(entryName: "com.example.editor.plist", bundleID: id, appName: "Editor"))
        XCTAssertTrue(AppUninstaller.matches(entryName: "com.example.Editor.savedState", bundleID: id, appName: "Editor"))
        XCTAssertTrue(AppUninstaller.matches(entryName: "ABCDE12345.com.example.Editor", bundleID: id, appName: "Editor"))
        XCTAssertTrue(AppUninstaller.matches(entryName: "group.com.example.Editor.shared", bundleID: id, appName: "Editor"))
    }

    func testDoesNotMatchSimilarBundleIDs() {
        let id = "com.example.Editor"
        XCTAssertFalse(AppUninstaller.matches(entryName: "com.example.EditorPro", bundleID: id, appName: "Editor"))
        XCTAssertFalse(AppUninstaller.matches(entryName: "com.example", bundleID: id, appName: "Editor"))
        XCTAssertFalse(AppUninstaller.matches(entryName: "com.example.Other.plist", bundleID: id, appName: "Editor"))
    }

    func testMatchesByExactNameOnly() {
        XCTAssertTrue(AppUninstaller.matches(entryName: "Editor", bundleID: nil, appName: "Editor"))
        XCTAssertTrue(AppUninstaller.matches(entryName: "editor.log", bundleID: nil, appName: "Editor"))
        XCTAssertFalse(AppUninstaller.matches(entryName: "Editor Helper", bundleID: nil, appName: "Editor"))
        XCTAssertFalse(AppUninstaller.matches(entryName: "TextEditor", bundleID: nil, appName: "Editor"))
    }

    func testGenericAndShortNamesAreIgnored() {
        XCTAssertFalse(AppUninstaller.matches(entryName: "Google", bundleID: nil, appName: "Google"))
        XCTAssertFalse(AppUninstaller.matches(entryName: "Go", bundleID: nil, appName: "Go"))
    }

    // MARK: Wyszukiwanie na dysku (katalog tymczasowy)

    func testFindsLeftoversInAllLocations() async throws {
        let temp = try TempDirectory()
        let home = temp.path("home")
        let app = try temp.makeApp("home/Applications/Editor.app", bundleID: "com.example.Editor", name: "Editor")

        try temp.makeFile("home/Library/Application Support/Editor/data.db", bytes: 5000)
        try temp.makeFile("home/Library/Application Support/com.example.Editor/x", bytes: 100)
        try temp.makeFile("home/Library/Caches/com.example.Editor/cache", bytes: 3000)
        try temp.makeFile("home/Library/Preferences/com.example.Editor.plist", bytes: 200)
        try temp.makeFile("home/Library/Preferences/ByHost/com.example.Editor.1234-ABCD.plist", bytes: 200)
        try temp.makeFile("home/Library/Containers/com.example.Editor/Data/x", bytes: 200)
        try temp.makeFile("home/Library/Group Containers/TEAM123.com.example.Editor/x", bytes: 200)
        try temp.makeFile("home/Library/Saved Application State/com.example.Editor.savedState/windows.plist", bytes: 200)
        try temp.makeFile("home/Library/Logs/Editor/log.txt", bytes: 200)
        try temp.makeFile("home/Library/HTTPStorages/com.example.Editor/x", bytes: 200)
        try temp.makeFile("home/Library/WebKit/com.example.Editor/x", bytes: 200)
        try temp.makeFile("home/Library/LaunchAgents/com.example.Editor.helper.plist", bytes: 200)

        // Nie powinny zostać dopasowane:
        try temp.makeFile("home/Library/Application Support/OtherApp/data", bytes: 100)
        try temp.makeFile("home/Library/Caches/com.example.EditorPro/x", bytes: 100)
        try temp.makeFile("home/Documents/Editor/notes.txt", bytes: 100)

        let uninstaller = AppUninstaller(homeDirectory: home, applicationDirectories: [temp.path("home/Applications")])
        let installed = InstalledApp(url: app, name: "Editor", bundleID: "com.example.Editor", version: "1.0", lastUsedDate: nil)
        let leftovers = await uninstaller.leftovers(for: installed)
        let found = Set(leftovers.map { $0.location + "/" + $0.url.lastPathComponent })

        XCTAssertEqual(found, [
            "Library/Application Support/Editor",
            "Library/Application Support/com.example.Editor",
            "Library/Caches/com.example.Editor",
            "Library/Preferences/com.example.Editor.plist",
            "Library/Preferences/ByHost/com.example.Editor.1234-ABCD.plist",
            "Library/Containers/com.example.Editor",
            "Library/Group Containers/TEAM123.com.example.Editor",
            "Library/Saved Application State/com.example.Editor.savedState",
            "Library/Logs/Editor",
            "Library/HTTPStorages/com.example.Editor",
            "Library/WebKit/com.example.Editor",
            "Library/LaunchAgents/com.example.Editor.helper.plist",
        ])
        XCTAssertEqual(leftovers.first?.url.lastPathComponent, "Editor", "Posortowane od największych")
    }

    func testFindsLaunchAgentReferencingAppBundle() async throws {
        let temp = try TempDirectory()
        let app = try temp.makeApp("home/Applications/Tool.app", bundleID: "io.vendor.tool", name: "Tool")
        let plist: [String: Any] = [
            "Label": "io.vendor.updater",
            "ProgramArguments": [app.path + "/Contents/MacOS/updater", "--daemon"],
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try temp.makeDirectory("home/Library/LaunchAgents")
        try data.write(to: temp.path("home/Library/LaunchAgents/io.vendor.updater.plist"))

        let uninstaller = AppUninstaller(homeDirectory: temp.path("home"), applicationDirectories: [])
        let installed = InstalledApp(url: app, name: "Tool", bundleID: "io.vendor.tool", version: nil, lastUsedDate: nil)
        let leftovers = await uninstaller.leftovers(for: installed)
        XCTAssertEqual(leftovers.map(\.url.lastPathComponent), ["io.vendor.updater.plist"])
    }

    func testAppleAppsHaveNoLeftoversAndListIncludesApps() async throws {
        let temp = try TempDirectory()
        try temp.makeApp("apps/Safari.app", bundleID: "com.apple.Safari", name: "Safari")
        try temp.makeApp("apps/Editor.app", bundleID: "com.example.Editor", name: "Editor")
        try temp.makeApp("apps/Utilities/Helper.app", bundleID: "com.example.Helper", name: "Helper")
        try temp.makeFile("home/Library/Caches/com.apple.Safari/x", bytes: 100)
        let uninstaller = AppUninstaller(homeDirectory: temp.path("home"), applicationDirectories: [temp.path("apps")])

        let apps = await uninstaller.installedApps()
        XCTAssertEqual(apps.map(\.name), ["Editor", "Helper", "Safari"])
        let safari = try XCTUnwrap(apps.first { $0.name == "Safari" })
        XCTAssertTrue(safari.isApple)
        let leftovers = await uninstaller.leftovers(for: safari)
        XCTAssertTrue(leftovers.isEmpty)
    }
}
