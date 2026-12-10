import Foundation

/// Węzeł drzewa zajętości dysku. Drobne elementy są łączone w jeden węzeł „Pozostałe”.
struct DiskNode: Identifiable, Hashable, Sendable {
    var id: String { isAggregate ? url.path + "#other" : url.path }
    let url: URL
    let name: String
    let size: Int64
    let isDirectory: Bool
    var isAggregate = false
    var aggregatedCount = 0
    var children: [DiskNode] = []

    var hasChildren: Bool { !children.isEmpty }

    /// Szuka węzła o podanym id w poddrzewie.
    func find(_ id: DiskNode.ID) -> DiskNode? {
        if self.id == id { return self }
        for child in children {
            if let found = child.find(id) { return found }
        }
        return nil
    }

    /// Ścieżka od tego węzła do węzła o podanym id (włącznie z oboma końcami).
    func path(to id: DiskNode.ID) -> [DiskNode]? {
        if self.id == id { return [self] }
        for child in children {
            if let rest = child.path(to: id) { return [self] + rest }
        }
        return nil
    }

    /// Kopia drzewa bez węzła o podanym id; rozmiary przodków są pomniejszane.
    func removing(_ id: DiskNode.ID) -> DiskNode {
        guard let index = children.firstIndex(where: { $0.id == id }) else {
            var copy = self
            var removed: Int64 = 0
            copy.children = children.map { child in
                let updated = child.removing(id)
                removed += child.size - updated.size
                return updated
            }
            return DiskNode(url: url, name: name, size: size - removed, isDirectory: isDirectory,
                            isAggregate: isAggregate, aggregatedCount: aggregatedCount, children: copy.children)
        }
        var copy = self
        let removedSize = children[index].size
        copy.children.remove(at: index)
        return DiskNode(url: url, name: name, size: size - removedSize, isDirectory: isDirectory,
                        isAggregate: isAggregate, aggregatedCount: aggregatedCount, children: copy.children)
    }
}

/// Liczy rozmiary katalogów rekurencyjnie i buduje przycięte drzewo do wykresu.
struct DiskMapScanner: Sendable {
    /// Elementy mniejsze niż ten ułamek rodzica (i niż `minimumBytes`) trafiają do „Pozostałe”.
    var minimumFraction: Double = 0.004
    var minimumBytes: Int64 = 1_000_000

    final class Counter: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        func increment(by amount: Int) -> Int {
            lock.lock(); defer { lock.unlock() }
            value += amount
            return value
        }
    }

    private static let keys: [URLResourceKey] = [
        .isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey,
    ]

    func scan(root: URL, progress: @escaping @Sendable (Int) -> Void) async -> DiskNode {
        let counter = Counter()
        let task = Task.detached(priority: .userInitiated) {
            scanDirectory(root, counter: counter, progress: progress, isRoot: true)
        }
        return await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    func scanDirectory(_ url: URL, counter: Counter, progress: @escaping @Sendable (Int) -> Void, isRoot: Bool = false) -> DiskNode {
        let name = isRoot ? (url.path as NSString).abbreviatingWithTildeInPath : url.lastPathComponent
        guard !Task.isCancelled,
              let entries = try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: Self.keys, options: []) else {
            return DiskNode(url: url, name: name, size: 0, isDirectory: true)
        }

        var children: [DiskNode] = []
        for entry in entries {
            if Task.isCancelled { break }
            guard let values = try? entry.resourceValues(forKeys: Set(Self.keys)), values.isSymbolicLink != true else { continue }
            // Pomijamy punkty montowania innych woluminów (np. /Volumes, /System/Volumes/Data).
            if values.isDirectory == true {
                if Self.isMountPointOrSystemVolume(entry) { continue }
                children.append(scanDirectory(entry, counter: counter, progress: progress))
            } else {
                let size = Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0)
                children.append(DiskNode(url: entry, name: entry.lastPathComponent, size: size, isDirectory: false))
            }
        }
        let count = counter.increment(by: entries.count)
        if count % 2000 < entries.count { progress(count) }

        let total = children.reduce(Int64(0)) { $0 + $1.size }
        return DiskNode(url: url, name: name, size: total, isDirectory: true, children: prune(children, parentSize: total, parent: url))
    }

    /// Zostawia duże elementy, resztę łączy w jeden węzeł „Pozostałe”.
    func prune(_ children: [DiskNode], parentSize: Int64, parent: URL) -> [DiskNode] {
        let threshold = max(minimumBytes, Int64(Double(parentSize) * minimumFraction))
        let sorted = children.sorted { $0.size > $1.size }
        var kept = sorted.filter { $0.size >= threshold }
        let rest = sorted.filter { $0.size < threshold }
        let restSize = rest.reduce(Int64(0)) { $0 + $1.size }
        if restSize > 0 {
            kept.append(DiskNode(
                url: parent,
                name: String(localized: "Pozostałe (\(rest.count))"),
                size: restSize,
                isDirectory: false,
                isAggregate: true,
                aggregatedCount: rest.count
            ))
        }
        return kept
    }

    static func isMountPointOrSystemVolume(_ url: URL) -> Bool {
        let path = url.path
        if path == "/Volumes" || path == "/System/Volumes" || path == "/dev" || path == "/private/var/vm" { return true }
        let values = try? url.resourceValues(forKeys: [.isVolumeKey])
        return values?.isVolume == true
    }
}
