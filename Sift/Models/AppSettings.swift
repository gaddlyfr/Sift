import Foundation

enum DeletionMode: String, Codable, CaseIterable, Sendable {
    case trash
    case permanent
}

/// Jak często uruchamiać automatyczne czyszczenie w tle.
enum AutoCleanInterval: String, Codable, CaseIterable, Sendable {
    case off, daily, weekly, monthly

    var days: Int? {
        switch self {
        case .off: nil
        case .daily: 1
        case .weekly: 7
        case .monthly: 30
        }
    }
}

/// Ustawienia użytkownika (zapisywane w UserDefaults).
struct AppSettings: Codable, Equatable, Sendable {
    var oldFilesDays = 90
    var unusedAppsDays = 90
    var largeFileThresholdMB = 100
    var excludedPaths: [String] = []
    var excludedBundleIDs: [String] = []
    var deletionMode: DeletionMode = .trash
    // Pasek menu i praca w tle (1.3.0)
    var menuBarEnabled = true
    var menuBarShowsFreeSpace = true
    var startInMenuBar = false
    var lowSpaceWarningGB = 10
    var autoClean: AutoCleanInterval = .off
    var lastAutoClean: Date?
    // Narzędzia (1.3.0)
    var duplicateMinSizeMB = 1
    var projectAgeDays = 90
    var appUpdatesEnabled = false

    init() {}

    // Tolerancyjne dekodowanie — nowe pola w przyszłych wersjach nie zgubią ustawień.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        oldFilesDays = try container.decodeIfPresent(Int.self, forKey: .oldFilesDays) ?? d.oldFilesDays
        unusedAppsDays = try container.decodeIfPresent(Int.self, forKey: .unusedAppsDays) ?? d.unusedAppsDays
        largeFileThresholdMB = try container.decodeIfPresent(Int.self, forKey: .largeFileThresholdMB) ?? d.largeFileThresholdMB
        excludedPaths = try container.decodeIfPresent([String].self, forKey: .excludedPaths) ?? []
        excludedBundleIDs = try container.decodeIfPresent([String].self, forKey: .excludedBundleIDs) ?? []
        deletionMode = try container.decodeIfPresent(DeletionMode.self, forKey: .deletionMode) ?? .trash
        menuBarEnabled = try container.decodeIfPresent(Bool.self, forKey: .menuBarEnabled) ?? d.menuBarEnabled
        menuBarShowsFreeSpace = try container.decodeIfPresent(Bool.self, forKey: .menuBarShowsFreeSpace) ?? d.menuBarShowsFreeSpace
        startInMenuBar = try container.decodeIfPresent(Bool.self, forKey: .startInMenuBar) ?? d.startInMenuBar
        lowSpaceWarningGB = try container.decodeIfPresent(Int.self, forKey: .lowSpaceWarningGB) ?? d.lowSpaceWarningGB
        autoClean = (try? container.decodeIfPresent(AutoCleanInterval.self, forKey: .autoClean)) ?? d.autoClean
        lastAutoClean = try container.decodeIfPresent(Date.self, forKey: .lastAutoClean)
        duplicateMinSizeMB = try container.decodeIfPresent(Int.self, forKey: .duplicateMinSizeMB) ?? d.duplicateMinSizeMB
        projectAgeDays = try container.decodeIfPresent(Int.self, forKey: .projectAgeDays) ?? d.projectAgeDays
        appUpdatesEnabled = try container.decodeIfPresent(Bool.self, forKey: .appUpdatesEnabled) ?? d.appUpdatesEnabled
    }
}
