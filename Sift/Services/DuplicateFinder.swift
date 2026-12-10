import CryptoKit
import Foundation

struct DuplicateFile: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    let size: Int64
    let modified: Date?
    let created: Date?
}

struct DuplicateGroup: Identifiable, Hashable, Sendable {
    let id: String // skrót SHA-256 zawartości
    let size: Int64
    var files: [DuplicateFile]

    /// Miejsce do odzyskania: wszystkie kopie oprócz jednej.
    var wastedBytes: Int64 { size * Int64(max(files.count - 1, 0)) }
}

protocol DuplicateFinding: Sendable {
    func find(in root: URL, minimumSize: Int64, safetyGuard: SafetyGuard,
              progress: @escaping @Sendable (DuplicateFinder.Progress) -> Void) async -> [DuplicateGroup]
}

/// Szuka identycznych plików: najpierw grupuje po rozmiarze, potem po skrócie początku pliku,
/// na końcu po pełnym SHA-256. Twarde dowiązania (ten sam plik na dysku) nie są duplikatami.
struct DuplicateFinder: DuplicateFinding {
    struct Progress: Sendable {
        enum Stage: Sendable { case listing, hashing }
        var stage: Stage
        var count: Int
        var total: Int
    }

    static let skippedTopLevel: Set<String> = ["library", ".trash"]
    static let partialHashBytes = 64 * 1024

    func find(in root: URL, minimumSize: Int64, safetyGuard: SafetyGuard,
              progress: @escaping @Sendable (Progress) -> Void) async -> [DuplicateGroup] {
        let task = Task.detached(priority: .userInitiated) {
            findSync(in: root, minimumSize: minimumSize, safetyGuard: safetyGuard, progress: progress)
        }
        return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    func findSync(in root: URL, minimumSize: Int64, safetyGuard: SafetyGuard,
                  progress: @escaping @Sendable (Progress) -> Void) -> [DuplicateGroup] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey,
                                      .contentModificationDateKey, .creationDateKey, .fileResourceIdentifierKey]
        guard let enumerator = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else { return [] }

        // 1. Pliki pogrupowane po rozmiarze.
        var bySize: [Int64: [DuplicateFile]] = [:]
        var seenInodes = Set<String>()
        var listed = 0
        while let url = enumerator.nextObject() as? URL {
            if Task.isCancelled { return [] }
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isSymbolicLink != true else { continue }
            if values.isDirectory == true {
                if enumerator.level == 1, Self.skippedTopLevel.contains(url.lastPathComponent.lowercased()) {
                    enumerator.skipDescendants()
                } else if !safetyGuard.isAllowed(url, context: .userSelectedFile),
                          safetyGuard.evaluate(url, context: .userSelectedFile) != .blocked(.protectedRoot) {
                    enumerator.skipDescendants()
                }
                continue
            }
            guard values.isRegularFile == true else { continue }
            let size = Int64(values.fileSize ?? 0)
            guard size >= max(minimumSize, 1) else { continue }
            if let inode = values.fileResourceIdentifier.map({ "\($0)" }) {
                guard seenInodes.insert(inode).inserted else { continue }
            }
            listed += 1
            if listed % 500 == 0 { progress(Progress(stage: .listing, count: listed, total: 0)) }
            bySize[size, default: []].append(DuplicateFile(url: url, size: size, modified: values.contentModificationDate,
                                                           created: values.creationDate))
        }

        let candidates = bySize.values.filter { $0.count > 1 }
        let total = candidates.reduce(0) { $0 + $1.count }
        var hashed = 0
        var groups: [DuplicateGroup] = []

        for sameSize in candidates {
            if Task.isCancelled { return [] }
            // 2. Skrót początku pliku (szybko odrzuca większość kandydatów).
            var byPartial: [String: [DuplicateFile]] = [:]
            for file in sameSize {
                if let hash = Self.hash(file.url, limit: Self.partialHashBytes) {
                    byPartial[hash, default: []].append(file)
                }
            }
            // 3. Pełny skrót tylko dla zgodnych początków.
            for partialGroup in byPartial.values where partialGroup.count > 1 {
                var byFull: [String: [DuplicateFile]] = [:]
                for file in partialGroup {
                    if Task.isCancelled { return [] }
                    let full = file.size <= Int64(Self.partialHashBytes)
                        ? Self.hash(file.url, limit: Self.partialHashBytes)
                        : Self.hash(file.url, limit: nil)
                    if let full { byFull[full, default: []].append(file) }
                }
                for (hash, files) in byFull where files.count > 1 {
                    groups.append(DuplicateGroup(id: hash, size: files[0].size, files: Self.ordered(files)))
                }
            }
            hashed += sameSize.count
            progress(Progress(stage: .hashing, count: hashed, total: total))
        }
        return groups.sorted { $0.wastedBytes > $1.wastedBytes }
    }

    /// SHA-256 pliku (lub jego początku, gdy podano `limit`).
    static func hash(_ url: URL, limit: Int?) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        var remaining = limit ?? Int.max
        while remaining > 0 {
            let chunk = min(remaining, 1 << 20)
            guard let data = try? handle.read(upToCount: chunk), !data.isEmpty else { break }
            hasher.update(data: data)
            remaining -= data.count
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Kopie posortowane tak, że pierwsza to ta, którą warto zostawić.
    static func ordered(_ files: [DuplicateFile]) -> [DuplicateFile] {
        files.sorted { keeperScore($0) < keeperScore($1) }
    }

    /// Im mniej, tym lepszy kandydat do zostawienia: nie w Pobranych, bez „kopia”/„(1)”, najstarszy, najkrótsza ścieżka.
    static func keeperScore(_ file: DuplicateFile) -> (Int, Double, Int) {
        var penalty = 0
        let path = file.url.path.lowercased()
        let name = file.url.deletingPathExtension().lastPathComponent.lowercased()
        if path.contains("/downloads/") { penalty += 4 }
        if path.contains("/desktop/") { penalty += 1 }
        if looksLikeCopy(name) { penalty += 3 }
        let date = (file.created ?? file.modified ?? .distantFuture).timeIntervalSince1970
        return (penalty, date, file.url.path.count)
    }

    /// „raport copy”, „raport kopia”, „raport (1)”, „raport 2”, „kopia raport”, „copy of raport”.
    static func looksLikeCopy(_ name: String) -> Bool {
        let name = name.lowercased()
        if name.hasPrefix("copy of ") || name.hasPrefix("kopia ") { return true }
        return name.range(of: #"( copy| kopia| kopia \d+| copy \d+| ?\(\d+\)| \d)$"#, options: .regularExpression) != nil
    }
}
