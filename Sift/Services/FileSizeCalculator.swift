import Foundation

/// Liczy rzeczywiście zajmowane miejsce na dysku. Nie podąża za symlinkami.
enum FileSizeCalculator {
    static let resourceKeys: Set<URLResourceKey> = [
        .isSymbolicLinkKey, .isRegularFileKey, .isDirectoryKey,
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey,
    ]

    static func size(of url: URL) -> Int64 {
        guard let values = try? url.resourceValues(forKeys: resourceKeys) else { return 0 }
        if values.isSymbolicLink == true { return 0 }
        if values.isDirectory != true { return fileSize(values) }

        var total: Int64 = 0
        let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [],
            errorHandler: { _, _ in true } // brak uprawnień: pomijamy i liczymy dalej
        )
        while let child = enumerator?.nextObject() as? URL {
            guard let childValues = try? child.resourceValues(forKeys: resourceKeys),
                  childValues.isSymbolicLink != true,
                  childValues.isDirectory != true else { continue }
            total += fileSize(childValues)
        }
        return total
    }

    private static func fileSize(_ values: URLResourceValues) -> Int64 {
        Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0)
    }

    /// Bezpośrednia zawartość katalogu (łącznie z ukrytymi plikami, bez `.DS_Store`).
    static func children(of directory: URL) -> [URL] {
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: Array(resourceKeys) + [.contentModificationDateKey, .addedToDirectoryDateKey],
            options: []
        )) ?? []
        return contents.filter { $0.lastPathComponent != ".DS_Store" && $0.lastPathComponent != ".localized" }
    }
}
