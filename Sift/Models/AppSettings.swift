import Foundation

enum DeletionMode: String, Codable, CaseIterable, Sendable {
    case trash
    case permanent
}

/// Ustawienia użytkownika (zapisywane w UserDefaults).
struct AppSettings: Codable, Equatable, Sendable {
    var oldFilesDays = 90
    var unusedAppsDays = 90
    var largeFileThresholdMB = 100
    var excludedPaths: [String] = []
    var excludedBundleIDs: [String] = []
    var deletionMode: DeletionMode = .trash

    init() {}

    // Tolerancyjne dekodowanie — nowe pola w przyszłych wersjach nie zgubią ustawień.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings()
        oldFilesDays = try container.decodeIfPresent(Int.self, forKey: .oldFilesDays) ?? defaults.oldFilesDays
        unusedAppsDays = try container.decodeIfPresent(Int.self, forKey: .unusedAppsDays) ?? defaults.unusedAppsDays
        largeFileThresholdMB = try container.decodeIfPresent(Int.self, forKey: .largeFileThresholdMB) ?? defaults.largeFileThresholdMB
        excludedPaths = try container.decodeIfPresent([String].self, forKey: .excludedPaths) ?? []
        excludedBundleIDs = try container.decodeIfPresent([String].self, forKey: .excludedBundleIDs) ?? []
        deletionMode = try container.decodeIfPresent(DeletionMode.self, forKey: .deletionMode) ?? .trash
    }
}
