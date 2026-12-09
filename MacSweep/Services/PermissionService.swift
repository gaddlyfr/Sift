import AppKit
import Foundation

protocol PermissionChecking: Sendable {
    func hasFullDiskAccess() -> Bool
}

/// Sprawdza, czy aplikacja ma uprawnienie „Pełny dostęp do dysku” (Full Disk Access).
struct PermissionService: PermissionChecking {
    static let fullDiskAccessSettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")

    let homeDirectory: URL

    init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectory = homeDirectory
    }

    /// Katalogi chronione przez TCC — odczyt możliwy tylko z Full Disk Access.
    private var protectedProbes: [URL] {
        [
            homeDirectory.appending(path: "Library/Application Support/com.apple.TCC", directoryHint: .isDirectory),
            homeDirectory.appending(path: "Library/Safari", directoryHint: .isDirectory),
            homeDirectory.appending(path: "Library/Mail", directoryHint: .isDirectory),
            homeDirectory.appending(path: "Library/Containers/com.apple.stocks", directoryHint: .isDirectory),
        ]
    }

    func hasFullDiskAccess() -> Bool {
        let fileManager = FileManager.default
        var foundAny = false
        for probe in protectedProbes where fileManager.fileExists(atPath: probe.path) {
            foundAny = true
            if (try? fileManager.contentsOfDirectory(atPath: probe.path)) != nil {
                return true
            }
        }
        // Jeśli żaden z katalogów testowych nie istnieje, nie da się tego stwierdzić — nie blokujemy użytkownika.
        return !foundAny
    }

    @MainActor
    static func openFullDiskAccessSettings() {
        guard let url = fullDiskAccessSettingsURL else { return }
        NSWorkspace.shared.open(url)
    }
}
