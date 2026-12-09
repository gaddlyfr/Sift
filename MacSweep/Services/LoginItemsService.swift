import Foundation
import ServiceManagement

protocol LoginItemsManaging: Sendable {
    func launchItems() async -> [LaunchItem]
    func setEnabled(_ enabled: Bool, for item: LaunchItem) async throws
}

/// Agenci i demony launchd: odczyt z trzech lokalizacji, włączanie/wyłączanie agentów użytkownika.
struct LoginItemsService: LoginItemsManaging {
    enum ServiceError: LocalizedError {
        case notEditable
        case launchctlFailed(String)

        var errorDescription: String? {
            switch self {
            case .notEditable: String(localized: "Elementy systemowe są tylko do odczytu.")
            case let .launchctlFailed(message): String(localized: "launchctl: \(message)")
            }
        }
    }

    static let launchctl = "/bin/launchctl"

    let homeDirectory: URL
    let userID: uid_t

    init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser, userID: uid_t = getuid()) {
        self.homeDirectory = homeDirectory
        self.userID = userID
    }

    var domain: String { "gui/\(userID)" }

    var locations: [(URL, LaunchItem.Scope)] {
        [
            (homeDirectory.appending(path: "Library/LaunchAgents"), .userAgent),
            (URL(fileURLWithPath: "/Library/LaunchAgents"), .globalAgent),
            (URL(fileURLWithPath: "/Library/LaunchDaemons"), .globalDaemon),
        ]
    }

    func launchItems() async -> [LaunchItem] {
        let loaded = (try? await ShellRunner.run(Self.launchctl, ["list"]))
            .map { LaunchAgentParser.parseLaunchctlList($0.stdout) } ?? []
        let disabled = (try? await ShellRunner.run(Self.launchctl, ["print-disabled", domain]))
            .map { LaunchAgentParser.parsePrintDisabled($0.stdout) } ?? [:]

        return locations.flatMap { directory, scope in
            LaunchAgentParser.items(in: directory, scope: scope).map { item in
                var item = item
                item.isLoaded = loaded.contains(item.label)
                if scope != .globalDaemon {
                    item.isDisabledOverride = disabled[item.label]
                }
                return item
            }
        }
    }

    /// Włączenie: `launchctl enable` + `bootstrap`; wyłączenie: `launchctl disable` + `bootout`.
    func setEnabled(_ enabled: Bool, for item: LaunchItem) async throws {
        guard item.isEditable else { throw ServiceError.notEditable }
        let target = "\(domain)/\(item.label)"
        if enabled {
            _ = try await ShellRunner.run(Self.launchctl, ["enable", target])
            let result = try await ShellRunner.run(Self.launchctl, ["bootstrap", domain, item.url.path])
            // Kod 5/37 = usługa już załadowana — to nie błąd.
            if !result.succeeded && ![5, 37].contains(result.status) {
                throw ServiceError.launchctlFailed(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        } else {
            _ = try await ShellRunner.run(Self.launchctl, ["disable", target])
            let result = try await ShellRunner.run(Self.launchctl, ["bootout", domain, item.url.path])
            // Kod 3/36/113 = usługa nie była załadowana — wystarczy samo `disable`.
            if !result.succeeded && ![3, 36, 113].contains(result.status) {
                throw ServiceError.launchctlFailed(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
    }

    // MARK: SMAppService — MacSweep jako element logowania

    static var isMainAppLoginItemEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    static func setMainAppLoginItem(enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    static func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}
