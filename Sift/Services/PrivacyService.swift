import AppKit
import Foundation
import SQLite3

// MARK: - Ślady (historia, ciasteczka, ostatnie pliki)

struct PrivacyTrace: Identifiable, Hashable, Sendable {
    enum Kind: String, Sendable { case history, cookies, recentItems, thumbnails }

    var id: String { group + "#" + kind.rawValue }
    let group: String          // „Safari”, „Google Chrome”, „System”
    let bundleIDs: [String]    // aplikacje, które muszą być zamknięte
    let kind: Kind
    let urls: [URL]
    let size: Int64

    var title: String {
        switch kind {
        case .history: String(localized: "Historia przeglądania")
        case .cookies: String(localized: "Ciasteczka (wylogowuje ze stron)")
        case .recentItems: String(localized: "Ostatnio używane pliki i aplikacje")
        case .thumbnails: String(localized: "Miniatury Quick Look")
        }
    }

    var symbol: String {
        switch kind {
        case .history: "clock.arrow.circlepath"
        case .cookies: "birthday.cake"
        case .recentItems: "doc.badge.clock"
        case .thumbnails: "photo.on.rectangle"
        }
    }
}

struct PrivacyScanner: Sendable {
    let homeDirectory: URL

    init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.homeDirectory = homeDirectory
    }

    /// Przeglądarki na Chromium: katalog z profilami.
    static let chromiumBrowsers: [(name: String, bundleID: String, path: String)] = [
        ("Google Chrome", "com.google.Chrome", "Library/Application Support/Google/Chrome"),
        ("Brave", "com.brave.Browser", "Library/Application Support/BraveSoftware/Brave-Browser"),
        ("Microsoft Edge", "com.microsoft.edgemac", "Library/Application Support/Microsoft Edge"),
        ("Arc", "company.thebrowser.Browser", "Library/Application Support/Arc/User Data"),
        ("Opera", "com.operasoftware.Opera", "Library/Application Support/com.operasoftware.Opera"),
    ]

    func scan() -> [PrivacyTrace] {
        var traces: [PrivacyTrace] = []
        let fm = FileManager.default

        func existing(_ relative: [String]) -> [URL] {
            relative.map { homeDirectory.appending(path: $0) }.filter { fm.fileExists(atPath: $0.path) }
        }
        func add(_ group: String, _ ids: [String], _ kind: PrivacyTrace.Kind, _ urls: [URL]) {
            guard !urls.isEmpty else { return }
            let size = urls.reduce(Int64(0)) { $0 + FileSizeCalculator.size(of: $1) }
            traces.append(PrivacyTrace(group: group, bundleIDs: ids, kind: kind, urls: urls, size: size))
        }

        // Safari
        add("Safari", ["com.apple.Safari"], .history, existing([
            "Library/Safari/History.db", "Library/Safari/History.db-wal", "Library/Safari/History.db-shm",
            "Library/Safari/History.db-lock", "Library/Safari/RecentlyClosedTabs.plist",
        ]))
        add("Safari", ["com.apple.Safari"], .cookies, existing([
            "Library/Cookies/Cookies.binarycookies",
            "Library/Containers/com.apple.Safari/Data/Library/Cookies/Cookies.binarycookies",
        ]))

        // Chromium — każdy profil osobno (Default, Profile 1…)
        for browser in Self.chromiumBrowsers {
            let base = homeDirectory.appending(path: browser.path)
            let profiles = FileSizeCalculator.children(of: base).filter { url in
                let name = url.lastPathComponent
                return name == "Default" || name.hasPrefix("Profile ")
            }
            var history: [URL] = []
            var cookies: [URL] = []
            for profile in profiles {
                for name in ["History", "History-journal", "Visited Links", "Top Sites", "Top Sites-journal", "Shortcuts", "Shortcuts-journal"] {
                    let url = profile.appending(path: name)
                    if fm.fileExists(atPath: url.path) { history.append(url) }
                }
                for name in ["Cookies", "Cookies-journal", "Network/Cookies", "Network/Cookies-journal"] {
                    let url = profile.appending(path: name)
                    if fm.fileExists(atPath: url.path) { cookies.append(url) }
                }
            }
            add(browser.name, [browser.bundleID], .history, history)
            add(browser.name, [browser.bundleID], .cookies, cookies)
        }

        // Firefox — tylko ciasteczka (historia jest w jednym pliku z zakładkami).
        let firefoxProfiles = FileSizeCalculator.children(of: homeDirectory.appending(path: "Library/Application Support/Firefox/Profiles"))
        add("Firefox", ["org.mozilla.firefox"], .cookies, firefoxProfiles.flatMap { profile in
            ["cookies.sqlite", "cookies.sqlite-wal"].map { profile.appending(path: $0) }.filter { fm.fileExists(atPath: $0.path) }
        })

        // System: ostatnie dokumenty, aplikacje i serwery.
        let sharedFileList = homeDirectory.appending(path: "Library/Application Support/com.apple.sharedfilelist")
        var recents = FileSizeCalculator.children(of: sharedFileList).filter { $0.pathExtension.hasPrefix("sfl") }
        recents += FileSizeCalculator.children(of: sharedFileList.appending(path: "com.apple.LSSharedFileList.ApplicationRecentDocuments"))
            .filter { $0.pathExtension.hasPrefix("sfl") }
        add(String(localized: "System"), [], .recentItems, recents)

        return traces
    }
}

// MARK: - Uprawnienia aplikacji (TCC)

struct PrivacyPermission: Identifiable, Hashable, Sendable {
    var id: String { service + "|" + client }
    let service: String       // np. kTCCServiceCamera
    let client: String        // bundle id albo ścieżka
    let isBundleID: Bool
    let allowed: Bool
    let lastModified: Date?
    let isSystemDatabase: Bool
}

enum TCCService {
    struct Info { let title: String; let symbol: String; let anchor: String }

    static func info(_ service: String) -> Info? {
        switch service {
        case "kTCCServiceCamera": Info(title: String(localized: "Kamera"), symbol: "camera", anchor: "Privacy_Camera")
        case "kTCCServiceMicrophone": Info(title: String(localized: "Mikrofon"), symbol: "mic", anchor: "Privacy_Microphone")
        case "kTCCServiceScreenCapture": Info(title: String(localized: "Nagrywanie ekranu"), symbol: "rectangle.dashed.badge.record", anchor: "Privacy_ScreenCapture")
        case "kTCCServiceSystemPolicyAllFiles": Info(title: String(localized: "Pełny dostęp do dysku"), symbol: "internaldrive", anchor: "Privacy_AllFiles")
        case "kTCCServiceAccessibility": Info(title: String(localized: "Dostępność (sterowanie komputerem)"), symbol: "accessibility", anchor: "Privacy_Accessibility")
        case "kTCCServiceListenEvent": Info(title: String(localized: "Monitorowanie klawiatury"), symbol: "keyboard", anchor: "Privacy_ListenEvent")
        case "kTCCServicePostEvent": Info(title: String(localized: "Sterowanie klawiaturą i myszą"), symbol: "cursorarrow.click", anchor: "Privacy_Accessibility")
        case "kTCCServiceAddressBook": Info(title: String(localized: "Kontakty"), symbol: "person.crop.circle", anchor: "Privacy_Contacts")
        case "kTCCServiceCalendar": Info(title: String(localized: "Kalendarze"), symbol: "calendar", anchor: "Privacy_Calendars")
        case "kTCCServiceReminders": Info(title: String(localized: "Przypomnienia"), symbol: "checklist", anchor: "Privacy_Reminders")
        case "kTCCServicePhotos": Info(title: String(localized: "Zdjęcia"), symbol: "photo", anchor: "Privacy_Photos")
        case "kTCCServiceAppleEvents": Info(title: String(localized: "Automatyzacja (sterowanie innymi aplikacjami)"), symbol: "gearshape.2", anchor: "Privacy_Automation")
        case "kTCCServiceSystemPolicyDesktopFolder": Info(title: String(localized: "Folder Biurko"), symbol: "menubar.dock.rectangle", anchor: "Privacy_FilesAndFolders")
        case "kTCCServiceSystemPolicyDocumentsFolder": Info(title: String(localized: "Folder Dokumenty"), symbol: "doc", anchor: "Privacy_FilesAndFolders")
        case "kTCCServiceSystemPolicyDownloadsFolder": Info(title: String(localized: "Folder Pobrane"), symbol: "arrow.down.circle", anchor: "Privacy_FilesAndFolders")
        case "kTCCServiceBluetoothAlways": Info(title: String(localized: "Bluetooth"), symbol: "dot.radiowaves.left.and.right", anchor: "Privacy_Bluetooth")
        case "kTCCServiceSpeechRecognition": Info(title: String(localized: "Rozpoznawanie mowy"), symbol: "waveform", anchor: "Privacy_SpeechRecognition")
        default: nil
        }
    }

    /// Kolejność na liście — najbardziej wrażliwe najpierw.
    static let order = [
        "kTCCServiceScreenCapture", "kTCCServiceCamera", "kTCCServiceMicrophone", "kTCCServiceAccessibility",
        "kTCCServiceListenEvent", "kTCCServicePostEvent", "kTCCServiceSystemPolicyAllFiles", "kTCCServiceAppleEvents",
        "kTCCServiceAddressBook", "kTCCServicePhotos", "kTCCServiceCalendar", "kTCCServiceReminders",
        "kTCCServiceSystemPolicyDesktopFolder", "kTCCServiceSystemPolicyDocumentsFolder", "kTCCServiceSystemPolicyDownloadsFolder",
        "kTCCServiceBluetoothAlways", "kTCCServiceSpeechRecognition",
    ]

    static func settingsURL(_ service: String) -> URL? {
        guard let info = info(service) else { return nil }
        return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(info.anchor)")
    }

    /// Nazwa usługi dla `tccutil reset` (bez przedrostka kTCCService).
    static func tccutilName(_ service: String) -> String {
        service.replacingOccurrences(of: "kTCCService", with: "")
    }
}

/// Czyta bazy uprawnień TCC (wymaga Pełnego dostępu do dysku; tylko odczyt).
struct TCCReader: Sendable {
    var userDatabase = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support/com.apple.TCC/TCC.db")
    var systemDatabase = URL(fileURLWithPath: "/Library/Application Support/com.apple.TCC/TCC.db")

    func read() -> [PrivacyPermission] {
        Self.read(database: userDatabase, isSystem: false) + Self.read(database: systemDatabase, isSystem: true)
    }

    static func read(database: URL, isSystem: Bool) -> [PrivacyPermission] {
        guard FileManager.default.fileExists(atPath: database.path) else { return [] }
        // Najpierw zwykły odczyt; gdy baza w trybie WAL nie da się otworzyć bez zapisu — tryb „immutable”.
        for options in ["mode=ro", "mode=ro&immutable=1"] {
            if let rows = query(database: database, options: options, isSystem: isSystem) { return rows }
        }
        return []
    }

    private static func query(database: URL, options: String, isSystem: Bool) -> [PrivacyPermission]? {
        var db: OpaquePointer?
        let path = database.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? database.path
        guard sqlite3_open_v2("file:\(path)?\(options)", &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            sqlite3_close(db)
            return nil
        }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        let query = "SELECT service, client, client_type, auth_value, last_modified FROM access"
        guard sqlite3_prepare_v2(db, query, -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }

        var results: [PrivacyPermission] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let servicePtr = sqlite3_column_text(statement, 0), let clientPtr = sqlite3_column_text(statement, 1) else { continue }
            let service = String(cString: servicePtr)
            let client = String(cString: clientPtr)
            let clientType = sqlite3_column_int(statement, 2)
            let auth = sqlite3_column_int(statement, 3)
            let modified = sqlite3_column_int64(statement, 4)
            results.append(PrivacyPermission(
                service: service, client: client, isBundleID: clientType == 0,
                allowed: auth == 2 || auth == 3,
                lastModified: modified > 0 ? Date(timeIntervalSince1970: TimeInterval(modified)) : nil,
                isSystemDatabase: isSystem
            ))
        }
        return results
    }

    /// Nazwa i ikona aplikacji dla klienta TCC (bundle id lub ścieżka do programu).
    @MainActor
    static func appInfo(for permission: PrivacyPermission) -> (name: String, icon: NSImage) {
        if permission.isBundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: permission.client) {
            let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            return (name, NSWorkspace.shared.icon(forFile: url.path))
        }
        if !permission.isBundleID {
            return ((permission.client as NSString).lastPathComponent, NSWorkspace.shared.icon(forFile: permission.client))
        }
        return (permission.client, NSWorkspace.shared.icon(for: .application))
    }

    /// Odbiera uprawnienie (`tccutil reset <usługa> <bundle id>`). Aplikacja poprosi o nie ponownie.
    static func revoke(_ permission: PrivacyPermission) async -> Bool {
        guard permission.isBundleID else { return false }
        let output = try? await ShellRunner.run("/usr/bin/tccutil", ["reset", TCCService.tccutilName(permission.service), permission.client])
        return output?.succeeded == true
    }
}
