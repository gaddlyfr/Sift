import Foundation

struct CleanupHistoryEntry: Codable, Identifiable, Equatable, Sendable {
    enum Source: String, Codable, Sendable {
        case smartScan, uninstaller, largeFiles

        var title: String {
            switch self {
            case .smartScan: String(localized: "Smart Scan")
            case .uninstaller: String(localized: "Deinstalator")
            case .largeFiles: String(localized: "Duże pliki")
            }
        }

        var symbol: String {
            switch self {
            case .smartScan: "sparkles"
            case .uninstaller: "xmark.app"
            case .largeFiles: "doc.on.doc"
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
}
