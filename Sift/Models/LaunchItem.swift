import Foundation

/// Agent lub demon launchd opisany plikiem plist.
struct LaunchItem: Identifiable, Hashable, Sendable {
    enum Scope: String, Sendable, CaseIterable {
        case userAgent
        case globalAgent
        case globalDaemon

        var title: String {
            switch self {
            case .userAgent: String(localized: "Agenci użytkownika")
            case .globalAgent: String(localized: "Agenci systemowi")
            case .globalDaemon: String(localized: "Demony systemowe")
            }
        }

        var explanation: String {
            switch self {
            case .userAgent: String(localized: "Uruchamiane po zalogowaniu, tylko dla Ciebie. Możesz je włączać i wyłączać.")
            case .globalAgent: String(localized: "Uruchamiane dla każdego użytkownika. Tylko do odczytu.")
            case .globalDaemon: String(localized: "Usługi działające w tle z uprawnieniami systemu. Tylko do odczytu.")
            }
        }
    }

    var id: String { url.path }
    let url: URL
    let label: String
    let program: String?
    let arguments: [String]
    let runAtLoad: Bool
    let keepAlive: Bool
    let disabledInPlist: Bool
    let scope: Scope
    var isLoaded = false
    /// Wyłączony przez `launchctl disable` (nadpisanie) lub klucz `Disabled` w plist.
    var isDisabledOverride: Bool?

    var isEnabled: Bool { !(isDisabledOverride ?? disabledInPlist) }

    /// Nazwa aplikacji, do której należy agent (jeśli program leży w pakiecie `.app`).
    var ownerAppName: String? {
        guard let path = executablePath, let range = path.range(of: ".app/", options: .caseInsensitive) else { return nil }
        let appPath = String(path[..<range.lowerBound])
        return (appPath as NSString).lastPathComponent
    }

    /// Ścieżka uruchamianego programu.
    var executablePath: String? { program ?? arguments.first }

    var isEditable: Bool { scope == .userAgent }
}
