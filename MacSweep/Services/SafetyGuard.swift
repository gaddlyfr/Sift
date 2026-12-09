import AppKit
import Foundation

/// Twarda lista blokad: decyduje, czy wolno usunąć dany plik lub katalog.
/// Każda operacja usuwania w aplikacji MUSI przejść przez `SafetyGuard`.
struct SafetyGuard: Sendable {
    /// Kontekst operacji — automatyczne czyszczenie jest bardziej restrykcyjne niż ręczny wybór pliku.
    enum Context: Sendable {
        /// Smart Scan / Czyszczenie — elementy znalezione automatycznie.
        case cleanup
        /// Deinstalacja aplikacji i jej pozostałości.
        case uninstall
        /// Plik wybrany ręcznie przez użytkownika (np. w „Duże pliki”).
        case userSelectedFile
    }

    enum BlockReason: Equatable, Sendable {
        case notAbsolute
        case systemLocation
        case protectedRoot
        case protectedUserData
        case appleApplication
        case runningApplication
        case userExclusion
        case outsideAllowedRoots
    }

    enum Verdict: Equatable, Sendable {
        case allowed
        case blocked(BlockReason)

        var isAllowed: Bool { self == .allowed }
    }

    /// Ścieżki systemowe, których nigdy nie ruszamy (wraz z całą zawartością).
    static let blockedSystemPrefixes: [String] = [
        "/System",
        "/usr",
        "/bin",
        "/sbin",
        "/private/var/db",
        "/var/db",
        "/Library/Apple",
        "/private/etc",
        "/etc",
        "/Library/Keychains",
        "/Library/Security",
        "/Library/Preferences/SystemConfiguration",
        "/cores",
        "/Volumes",
        "/dev",
        "/opt",
    ]

    /// Dane użytkownika chronione zawsze (ścieżki względem katalogu domowego).
    static let alwaysProtectedHomePaths: [String] = [
        "Library/Keychains",
        "Library/Mobile Documents",
        "Library/CloudStorage",
        "Library/Mail",
        "Library/Messages",
        "Library/Photos",
        "Library/Application Support/AddressBook",
        "Library/Application Support/CallHistoryDB",
        "Library/Application Support/com.apple.TCC",
        "Library/Calendars",
        "Library/Group Containers/group.com.apple.notes",
        ".ssh",
        ".gnupg",
    ]

    /// Dokumenty i zdjęcia — chronione przy automatycznym czyszczeniu i deinstalacji.
    static let personalDataHomePaths: [String] = [
        "Documents",
        "Pictures",
        "Desktop",
        "Movies",
        "Music",
    ]

    /// Katalogi, których samych nie wolno usunąć (ich zawartość — tak, jeśli przejdzie inne reguły).
    static let protectedRootHomePaths: [String] = [
        "",
        "Library",
        "Library/Caches",
        "Library/Logs",
        "Library/Application Support",
        "Library/Preferences",
        "Library/Containers",
        "Library/Group Containers",
        "Library/Saved Application State",
        "Library/HTTPStorages",
        "Library/WebKit",
        "Library/LaunchAgents",
        "Library/Developer",
        "Library/Developer/Xcode",
        "Library/Developer/Xcode/DerivedData",
        "Library/Developer/Xcode/Archives",
        "Applications",
        "Downloads",
        ".Trash",
    ]

    static let protectedRootAbsolutePaths: [String] = [
        "/",
        "/Applications",
        "/Applications/Utilities",
        "/Library",
        "/Users",
        "/private",
        "/private/var",
        "/private/var/folders",
        "/private/tmp",
        "/tmp",
        "/var",
    ]

    /// Rozszerzenia pakietów z danymi osobistymi, których nie wolno usuwać.
    static let protectedPackageExtensions: Set<String> = ["photoslibrary", "photolibrary", "keychain", "keychain-db"]

    let homeDirectory: URL
    var excludedPaths: [String]
    var excludedBundleIDs: Set<String>
    var runningBundleIDs: Set<String>
    var extraAllowedRoots: [String]

    init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        excludedPaths: [String] = [],
        excludedBundleIDs: Set<String> = [],
        runningBundleIDs: Set<String> = [],
        extraAllowedRoots: [String] = SafetyGuard.defaultExtraAllowedRoots
    ) {
        self.homeDirectory = homeDirectory
        self.excludedPaths = excludedPaths
        self.excludedBundleIDs = Set(excludedBundleIDs.map { $0.lowercased() })
        self.runningBundleIDs = Set(runningBundleIDs.map { $0.lowercased() })
        self.extraAllowedRoots = extraAllowedRoots
    }

    /// Poza katalogiem domowym wolno działać tylko tutaj: /Applications i własny katalog tymczasowy użytkownika.
    static var defaultExtraAllowedRoots: [String] {
        [
            "/Applications",
            FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path,
        ]
    }

    /// Identyfikatory działających aplikacji.
    static func currentRunningBundleIDs() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    // MARK: - Ocena

    func isAllowed(_ url: URL, context: Context = .cleanup) -> Bool {
        evaluate(url, context: context).isAllowed
    }

    func evaluate(_ url: URL, context: Context = .cleanup) -> Verdict {
        guard url.isFileURL, url.path.hasPrefix("/") else { return .blocked(.notAbsolute) }

        // Sprawdzamy ścieżkę dosłowną oraz z rozwiązanymi symlinkami — obie muszą być bezpieczne.
        let literal = Self.normalize(url.standardizedFileURL.path)
        let resolved = Self.normalize(url.resolvingSymlinksInPath().path)
        let parentResolved = Self.normalize(
            url.deletingLastPathComponent().resolvingSymlinksInPath().appending(path: url.lastPathComponent).path
        )

        for path in Set([literal, resolved, parentResolved]) {
            let verdict = evaluatePath(path, context: context)
            if verdict != .allowed { return verdict }
        }

        if let verdict = evaluateBundle(at: url), verdict != .allowed {
            return verdict
        }
        return .allowed
    }

    private func evaluatePath(_ path: String, context: Context) -> Verdict {
        let home = Self.normalize(homeDirectory.resolvingSymlinksInPath().path)
        let homeLiteral = Self.normalize(homeDirectory.standardizedFileURL.path)
        let homes = Set([home, homeLiteral])

        // 1. Lokalizacje systemowe.
        for prefix in Self.blockedSystemPrefixes where Self.isPath(path, within: prefix) {
            return .blocked(.systemLocation)
        }

        // 2. Katalogi-korzenie.
        let absoluteRoots = Self.protectedRootAbsolutePaths + extraAllowedRoots
        if absoluteRoots.contains(where: { Self.equal(path, $0) }) {
            return .blocked(.protectedRoot)
        }
        for home in homes {
            if Self.protectedRootHomePaths.contains(where: { Self.equal(path, Self.join(home, $0)) }) {
                return .blocked(.protectedRoot)
            }
        }

        // 3. Dane użytkownika.
        for home in homes {
            for relative in Self.alwaysProtectedHomePaths where Self.isPath(path, within: Self.join(home, relative)) {
                return .blocked(.protectedUserData)
            }
            if context != .userSelectedFile {
                for relative in Self.personalDataHomePaths where Self.isPath(path, within: Self.join(home, relative)) {
                    return .blocked(.protectedUserData)
                }
            }
        }
        let components = path.split(separator: "/")
        if components.contains(where: { component in
            let ext = (String(component) as NSString).pathExtension.lowercased()
            return Self.protectedPackageExtensions.contains(ext)
        }) {
            return .blocked(.protectedUserData)
        }

        // 4. Wykluczenia użytkownika.
        for excluded in excludedPaths {
            let expanded = Self.normalize((excluded as NSString).expandingTildeInPath)
            if !expanded.isEmpty, Self.isPath(path, within: expanded) || Self.isPath(expanded, within: path) {
                return .blocked(.userExclusion)
            }
        }
        if !excludedBundleIDs.isEmpty {
            let lowered = path.lowercased()
            if excludedBundleIDs.contains(where: { lowered.contains($0) }) {
                return .blocked(.userExclusion)
            }
        }

        // 5. Kontenery uruchomionych aplikacji.
        for home in homes {
            for containerRoot in ["Library/Containers", "Library/Group Containers"] {
                let root = Self.join(home, containerRoot)
                guard Self.isPath(path, within: root), path.count > root.count + 1 else { continue }
                let rest = path.dropFirst(root.count + 1)
                let containerName = rest.split(separator: "/").first.map { String($0).lowercased() } ?? ""
                if runningBundleIDs.contains(where: { containerName == $0 || containerName.hasSuffix(".\($0)") }) {
                    return .blocked(.runningApplication)
                }
            }
        }

        // 6. Dozwolone obszary: katalog domowy, /Applications, katalog tymczasowy użytkownika.
        let allowedRoots = Array(homes) + extraAllowedRoots.map(Self.normalize)
        guard allowedRoots.contains(where: { Self.isPath(path, within: $0) }) else {
            return .blocked(.outsideAllowedRoots)
        }
        return .allowed
    }

    /// Reguły dla pakietów `.app`: aplikacje Apple i uruchomione aplikacje są nietykalne.
    private func evaluateBundle(at url: URL) -> Verdict? {
        guard url.pathExtension.lowercased() == "app" else { return nil }
        let bundleID = Bundle(url: url)?.bundleIdentifier?.lowercased()
            ?? Self.bundleIdentifier(fromInfoPlistAt: url)?.lowercased()
        guard let bundleID else { return nil }
        if Self.isAppleBundleID(bundleID) { return .blocked(.appleApplication) }
        if excludedBundleIDs.contains(bundleID) { return .blocked(.userExclusion) }
        if runningBundleIDs.contains(bundleID) { return .blocked(.runningApplication) }
        return .allowed
    }

    // MARK: - Pomocnicze

    static func isAppleBundleID(_ bundleID: String) -> Bool {
        bundleID.lowercased().hasPrefix("com.apple.")
    }

    static func bundleIdentifier(fromInfoPlistAt appURL: URL) -> String? {
        let plistURL = appURL.appending(path: "Contents/Info.plist")
        guard let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        return plist["CFBundleIdentifier"] as? String
    }

    /// Normalizuje ścieżkę: bez końcowego „/”, małe litery (APFS domyślnie nie rozróżnia wielkości liter).
    static func normalize(_ path: String) -> String {
        var result = (path as NSString).standardizingPath
        while result.count > 1, result.hasSuffix("/") { result.removeLast() }
        return result.lowercased()
    }

    static func join(_ base: String, _ relative: String) -> String {
        relative.isEmpty ? base : normalize(base + "/" + relative)
    }

    static func equal(_ lhs: String, _ rhs: String) -> Bool {
        normalize(lhs) == normalize(rhs)
    }

    /// `true`, jeśli `path` to `prefix` lub leży wewnątrz niego (porównanie po komponentach).
    static func isPath(_ path: String, within prefix: String) -> Bool {
        let path = normalize(path)
        let prefix = normalize(prefix)
        if prefix == "/" { return true }
        return path == prefix || path.hasPrefix(prefix + "/")
    }
}
