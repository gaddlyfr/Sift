import XCTest
@testable import MacSweep

final class LaunchAgentParserTests: XCTestCase {
    private func plistData(_ dictionary: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: dictionary, format: .xml, options: 0)
    }

    private let url = URL(fileURLWithPath: "/tmp/com.example.agent.plist")

    func testParsesProgramArguments() throws {
        let data = try plistData([
            "Label": "com.example.agent",
            "ProgramArguments": ["/Applications/Example.app/Contents/MacOS/agent", "--background"],
            "RunAtLoad": true,
            "KeepAlive": ["SuccessfulExit": false],
        ])
        let item = try XCTUnwrap(LaunchAgentParser.parse(data: data, url: url, scope: .userAgent))
        XCTAssertEqual(item.label, "com.example.agent")
        XCTAssertEqual(item.executablePath, "/Applications/Example.app/Contents/MacOS/agent")
        XCTAssertEqual(item.arguments.count, 2)
        XCTAssertTrue(item.runAtLoad)
        XCTAssertTrue(item.keepAlive)
        XCTAssertTrue(item.isEditable)
        XCTAssertTrue(item.isEnabled)
        XCTAssertEqual(item.ownerAppName, "Example")
    }

    func testProgramKeyTakesPrecedence() throws {
        let data = try plistData(["Label": "x", "Program": "/usr/local/bin/tool", "ProgramArguments": ["tool", "-v"], "Disabled": true])
        let item = try XCTUnwrap(LaunchAgentParser.parse(data: data, url: url, scope: .globalDaemon))
        XCTAssertEqual(item.executablePath, "/usr/local/bin/tool")
        XCTAssertFalse(item.isEnabled, "Klucz Disabled w plist")
        XCTAssertFalse(item.isEditable, "Demony systemowe są tylko do odczytu")
        XCTAssertNil(item.ownerAppName)
    }

    func testDisabledOverrideWins() throws {
        let data = try plistData(["Label": "x", "Program": "/bin/true", "Disabled": true])
        var item = try XCTUnwrap(LaunchAgentParser.parse(data: data, url: url, scope: .userAgent))
        item.isDisabledOverride = false
        XCTAssertTrue(item.isEnabled)
    }

    func testMissingLabelFallsBackToFileName() throws {
        let data = try plistData(["Program": "/bin/true"])
        XCTAssertEqual(LaunchAgentParser.parse(data: data, url: url, scope: .userAgent)?.label, "com.example.agent")
    }

    func testInvalidPlistsAreRejected() throws {
        XCTAssertNil(LaunchAgentParser.parse(data: Data("not a plist".utf8), url: url, scope: .userAgent))
        XCTAssertNil(LaunchAgentParser.parse(data: try plistData(["Label": "no-program"]), url: url, scope: .userAgent))
    }

    func testItemsInDirectoryFromTempDir() throws {
        let temp = try TempDirectory()
        let dir = try temp.makeDirectory("LaunchAgents")
        try plistData(["Label": "b.agent", "Program": "/bin/true"]).write(to: dir.appending(path: "b.plist"))
        try plistData(["Label": "a.agent", "Program": "/bin/true"]).write(to: dir.appending(path: "a.plist"))
        try Data("garbage".utf8).write(to: dir.appending(path: "broken.plist"))
        try Data().write(to: dir.appending(path: "readme.txt"))
        let items = LaunchAgentParser.items(in: dir, scope: .userAgent)
        XCTAssertEqual(items.map(\.label), ["a.agent", "b.agent"])
    }

    func testParseLaunchctlList() {
        let output = "PID\tStatus\tLabel\n123\t0\tcom.example.running\n-\t0\tcom.example.idle\n"
        XCTAssertEqual(LaunchAgentParser.parseLaunchctlList(output), ["com.example.running", "com.example.idle"])
    }

    func testParsePrintDisabled() {
        let output = """
        disabled services = {
            "com.example.off" => disabled
            "com.example.on" => enabled
            "com.example.legacy" => true
        }
        """
        let parsed = LaunchAgentParser.parsePrintDisabled(output)
        XCTAssertEqual(parsed["com.example.off"], true)
        XCTAssertEqual(parsed["com.example.on"], false)
        XCTAssertEqual(parsed["com.example.legacy"], true)
    }

    func testServiceRejectsEditingSystemItems() async throws {
        let item = LaunchItem(url: url, label: "x", program: "/bin/true", arguments: [], runAtLoad: false, keepAlive: false, disabledInPlist: false, scope: .globalAgent)
        do {
            try await LoginItemsService().setEnabled(false, for: item)
            XCTFail("Powinno rzucić błąd")
        } catch {
            XCTAssertEqual(error as? LoginItemsService.ServiceError, .notEditable)
        }
    }
}

extension LoginItemsService.ServiceError: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.notEditable, .notEditable): true
        case let (.launchctlFailed(a), .launchctlFailed(b)): a == b
        default: false
        }
    }
}
