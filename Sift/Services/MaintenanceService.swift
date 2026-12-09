import Foundation

/// Zadania konserwacyjne.
enum MaintenanceTask: String, CaseIterable, Identifiable, Sendable {
    case flushDNS
    case purgeMemory
    case reindexSpotlight
    case rebuildLaunchServices

    var id: String { rawValue }

    var title: String {
        switch self {
        case .flushDNS: String(localized: "Opróżnij cache DNS")
        case .purgeMemory: String(localized: "Zwolnij pamięć RAM")
        case .reindexSpotlight: String(localized: "Przebuduj indeks Spotlight")
        case .rebuildLaunchServices: String(localized: "Odbuduj bazę Launch Services")
        }
    }

    var explanation: String {
        switch self {
        case .flushDNS: String(localized: "Pomaga, gdy strony się nie ładują po zmianie DNS lub sieci.")
        case .purgeMemory: String(localized: "Zwalnia pamięć podręczną dysku w RAM. Efekt jest chwilowy.")
        case .reindexSpotlight: String(localized: "Gdy wyszukiwanie nie znajduje plików. Indeksowanie potrwa nawet kilka godzin.")
        case .rebuildLaunchServices: String(localized: "Naprawia zduplikowane pozycje w menu „Otwórz za pomocą” i złe ikony.")
        }
    }

    var symbol: String {
        switch self {
        case .flushDNS: "network"
        case .purgeMemory: "memorychip"
        case .reindexSpotlight: "magnifyingglass.circle"
        case .rebuildLaunchServices: "square.stack.3d.up"
        }
    }

    var requiresAdmin: Bool { self != .rebuildLaunchServices }

    /// Zadania kosztowne wymagają dodatkowego potwierdzenia.
    var needsConfirmation: Bool { self == .reindexSpotlight }

    static let lsregisterPath = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

    /// Polecenie powłoki dla zadań uruchamianych przez `do shell script … with administrator privileges`.
    var adminShellCommand: String? {
        switch self {
        case .flushDNS: "/usr/bin/dscacheutil -flushcache; /usr/bin/killall -HUP mDNSResponder"
        case .purgeMemory: "/usr/sbin/purge"
        case .reindexSpotlight: "/usr/bin/mdutil -E /"
        case .rebuildLaunchServices: nil
        }
    }

    /// Program i argumenty dla zadań bez uprawnień administratora.
    var userCommand: (String, [String])? {
        switch self {
        case .rebuildLaunchServices:
            (Self.lsregisterPath, ["-kill", "-r", "-domain", "local", "-domain", "system", "-domain", "user"])
        default: nil
        }
    }
}

protocol MaintenanceRunning: Sendable {
    func run(_ task: MaintenanceTask) async throws
}

struct MaintenanceService: MaintenanceRunning {
    enum MaintenanceError: LocalizedError, Equatable {
        case cancelled
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .cancelled: String(localized: "Anulowano przez użytkownika.")
            case let .failed(message): message
            }
        }
    }

    func run(_ task: MaintenanceTask) async throws {
        if let command = task.adminShellCommand {
            try await Self.runWithAdministratorPrivileges(command)
        } else if let (executable, arguments) = task.userCommand {
            let output = try await ShellRunner.run(executable, arguments)
            guard output.succeeded else {
                throw MaintenanceError.failed(output.stderr.isEmpty ? String(localized: "Kod wyjścia \(output.status)") : output.stderr)
            }
        }
    }

    /// Źródło AppleScript z poprawnie zacytowanym poleceniem.
    static func appleScriptSource(for command: String) -> String {
        let escaped = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "do shell script \"\(escaped)\" with administrator privileges"
    }

    /// Uruchamia polecenie przez `NSAppleScript` — system pokazuje własne okno hasła. Hasło nie jest nigdzie przechowywane.
    @MainActor
    static func runWithAdministratorPrivileges(_ command: String) async throws {
        guard let script = NSAppleScript(source: appleScriptSource(for: command)) else {
            throw MaintenanceError.failed(String(localized: "Nie udało się przygotować skryptu."))
        }
        var errorInfo: NSDictionary?
        script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            // -128 = użytkownik anulował okno hasła.
            if (errorInfo[NSAppleScript.errorNumber] as? Int) == -128 { throw MaintenanceError.cancelled }
            let message = errorInfo[NSAppleScript.errorMessage] as? String ?? String(localized: "Nieznany błąd")
            throw MaintenanceError.failed(message)
        }
    }
}
