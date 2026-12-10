import Foundation
import Observation

/// Historia czyszczeń zapisywana lokalnie w JSON w ~/Library/Application Support/Sift/.
@Observable
@MainActor
final class HistoryStore {
    private(set) var entries: [CleanupHistoryEntry] = []
    private(set) var lastError: String?

    let fileURL: URL
    private let maxEntries = 500

    nonisolated static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support")
        return base.appending(path: "Sift", directoryHint: .isDirectory)
    }

    init(directory: URL = HistoryStore.defaultDirectory) {
        fileURL = directory.appending(path: "history.json")
        load()
    }

    var totalFreed: Int64 { entries.reduce(0) { $0 + $1.freedBytes } }
    var lastEntry: CleanupHistoryEntry? { entries.first }

    func load() {
        guard let data = try? Data(contentsOf: fileURL) else { entries = []; return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        entries = ((try? decoder.decode([CleanupHistoryEntry].self, from: data)) ?? []).sorted { $0.date > $1.date }
    }

    func record(_ report: CleanupReport, source: CleanupHistoryEntry.Source) {
        guard report.removedCount > 0 || !report.failures.isEmpty else { return }
        let entry = CleanupHistoryEntry(
            date: report.date,
            source: source,
            freedBytes: report.freedBytes,
            removedCount: report.removedCount,
            failedCount: report.failures.count,
            movedToTrash: report.movedToTrash,
            categories: report.byCategory.isEmpty ? nil : report.byCategory
        )
        entries.insert(entry, at: 0)
        if entries.count > maxEntries { entries.removeLast(entries.count - maxEntries) }
        save()
    }

    func clear() {
        entries = []
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(entries).write(to: fileURL, options: .atomic)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }
}
