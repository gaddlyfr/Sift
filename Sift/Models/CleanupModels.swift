import Foundation

/// Kategorie wyników Smart Scan.
enum CleanupCategoryKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case userCaches
    case logs
    case temporaryFiles
    case browserCaches
    case xcode
    case devTools
    case androidDocker
    case trash
    case oldDownloads
    case unusedApps

    var id: String { rawValue }

    var title: String {
        switch self {
        case .userCaches: String(localized: "Cache użytkownika")
        case .logs: String(localized: "Logi")
        case .temporaryFiles: String(localized: "Pliki tymczasowe")
        case .browserCaches: String(localized: "Cache przeglądarek")
        case .xcode: String(localized: "Xcode")
        case .devTools: String(localized: "Narzędzia deweloperskie")
        case .androidDocker: String(localized: "Android, Gradle i Docker")
        case .trash: String(localized: "Kosz")
        case .oldDownloads: String(localized: "Stare pobrane pliki")
        case .unusedApps: String(localized: "Nieużywane aplikacje")
        }
    }

    var summary: String {
        switch self {
        case .userCaches: String(localized: "Pliki podręczne aplikacji — zostaną odtworzone w razie potrzeby.")
        case .logs: String(localized: "Dzienniki i raporty awarii aplikacji.")
        case .temporaryFiles: String(localized: "Pliki tymczasowe starsze niż 3 dni.")
        case .browserCaches: String(localized: "Cache Safari, Chrome, Firefox, Arc, Edge i Brave. Historia i hasła pozostają nietknięte.")
        case .xcode: String(localized: "DerivedData, archiwa, niedostępne symulatory, cache SPM i CocoaPods.")
        case .devTools: String(localized: "Cache Homebrew, npm, pip i Yarn.")
        case .androidDocker: String(localized: "Cache Gradle i Android Studio, emulatory Androida (do wyboru) oraz nieużywane dane Dockera.")
        case .trash: String(localized: "Elementy w Koszu — zostaną usunięte trwale.")
        case .oldDownloads: String(localized: "Pliki w Pobranych, nieużywane od dawna. Sprawdź przed usunięciem!")
        case .unusedApps: String(localized: "Aplikacje nieotwierane od dawna — tylko sugestie.")
        }
    }

    var symbol: String {
        switch self {
        case .userCaches: "shippingbox"
        case .logs: "doc.text.magnifyingglass"
        case .temporaryFiles: "clock.arrow.circlepath"
        case .browserCaches: "globe"
        case .xcode: "hammer"
        case .devTools: "terminal"
        case .androidDocker: "shippingbox.and.arrow.backward"
        case .trash: "trash"
        case .oldDownloads: "arrow.down.circle"
        case .unusedApps: "app.dashed"
        }
    }

    /// Elementy ryzykowne są domyślnie odznaczone.
    var isRisky: Bool {
        self == .oldDownloads || self == .unusedApps
    }

    var safetyContext: SafetyGuard.Context {
        self == .unusedApps ? .uninstall : .cleanup
    }
}

/// Akcja wykonywana dla elementu.
enum CleanupAction: Hashable, Sendable {
    /// Zgodnie z ustawieniami: do Kosza lub trwale.
    case remove
    /// Zawsze trwale (np. elementy, które już są w Koszu).
    case removePermanently
    /// Polecenie narzędzia (np. `xcrun simctl delete unavailable`).
    case command(executable: String, arguments: [String])
}

struct CleanupItem: Identifiable, Hashable, Sendable {
    var id: String { url.path + "#" + name }
    let url: URL
    let name: String
    let size: Int64
    var isSelected: Bool
    var action: CleanupAction = .remove
    var date: Date?
    var note: String?
    /// Dodatkowe pliki usuwane razem z elementem (np. plik `.ini` emulatora Androida).
    var extraURLs: [URL] = []
}

struct CleanupCategory: Identifiable, Sendable {
    let kind: CleanupCategoryKind
    var items: [CleanupItem]

    var id: CleanupCategoryKind { kind }
    var totalSize: Int64 { items.reduce(0) { $0 + $1.size } }
    var selectedSize: Int64 { items.filter(\.isSelected).reduce(0) { $0 + $1.size } }
    var selectedCount: Int { items.filter(\.isSelected).count }

    enum SelectionState { case none, some, all }

    var selectionState: SelectionState {
        let count = selectedCount
        if count == 0 { return .none }
        return count == items.count ? .all : .some
    }
}

/// Wynik czyszczenia.
struct CleanupReport: Sendable, Codable, Equatable {
    struct Failure: Sendable, Codable, Equatable, Identifiable {
        var id: String { path }
        let path: String
        let reason: String
    }

    var freedBytes: Int64 = 0
    var removedCount: Int = 0
    var failures: [Failure] = []
    var movedToTrash = false
    var date = Date()
    /// Zwolnione miejsce według kategorii (rawValue kategorii → bajty).
    var byCategory: [String: Int64] = [:]

    mutating func merge(_ other: CleanupReport) {
        byCategory.merge(other.byCategory, uniquingKeysWith: +)
        freedBytes += other.freedBytes
        removedCount += other.removedCount
        failures += other.failures
        movedToTrash = movedToTrash || other.movedToTrash
    }
}

struct ScanProgress: Sendable {
    var fraction: Double
    var message: String
}
