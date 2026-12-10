import Foundation

struct CleanupHistoryEntry: Codable, Identifiable, Equatable, Sendable {
    enum Source: String, Codable, Sendable {
        case smartScan, uninstaller, largeFiles, quickClean, scheduled, duplicates, projects, privacy, diskMap

        var title: String {
            switch self {
            case .smartScan: String(localized: "Smart Scan")
            case .uninstaller: String(localized: "Deinstalator")
            case .largeFiles: String(localized: "Duże pliki")
            case .quickClean: String(localized: "Szybkie czyszczenie")
            case .scheduled: String(localized: "Czyszczenie automatyczne")
            case .duplicates: String(localized: "Duplikaty")
            case .projects: String(localized: "Projekty")
            case .privacy: String(localized: "Prywatność")
            case .diskMap: String(localized: "Mapa dysku")
            }
        }

        var symbol: String {
            switch self {
            case .smartScan: "sparkles"
            case .uninstaller: "xmark.app"
            case .largeFiles: "doc.on.doc"
            case .quickClean: "bolt"
            case .scheduled: "calendar.badge.clock"
            case .duplicates: "square.on.square"
            case .projects: "folder.badge.gearshape"
            case .privacy: "hand.raised"
            case .diskMap: "chart.pie"
            }
        }
    }

    var id = UUID()
    let date: Date
    let source: Source
    let freedBytes: Int64
    let removedCount: Int
    let failedCount: Int
    let movedToTrash: Bool
    /// Zwolnione miejsce według kategorii Smart Scan (rawValue → bajty). Od 1.3.0.
    var categories: [String: Int64]? = nil
}
