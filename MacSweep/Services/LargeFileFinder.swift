import Foundation

protocol LargeFileFinding: Sendable {
    func find(
        in root: URL,
        minimumSize: Int64,
        safetyGuard: SafetyGuard,
        progress: @escaping @Sendable (Int) -> Void
    ) async -> [LargeFile]
}

/// Szuka dużych plików w katalogu domowym (bez ~/Library, Kosza, plików ukrytych i wnętrza pakietów).
struct LargeFileFinder: LargeFileFinding {
    /// Katalogi pomijane względem skanowanego korzenia.
    static let skippedRelativePaths: Set<String> = ["library", ".trash"]

    func find(
        in root: URL,
        minimumSize: Int64,
        safetyGuard: SafetyGuard,
        progress: @escaping @Sendable (Int) -> Void
    ) async -> [LargeFile] {
        let keys: [URLResourceKey] = [
            .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .isPackageKey,
            .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey, .contentModificationDateKey,
        ]
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in true } // pomijamy katalogi bez dostępu
        ) else { return [] }

        var results: [LargeFile] = []
        var scanned = 0

        while let url = enumerator.nextObject() as? URL {
            if Task.isCancelled { break }
            scanned += 1
            if scanned % 500 == 0 { progress(scanned) }

            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            if values.isSymbolicLink == true { continue }

            if values.isDirectory == true {
                if enumerator.level == 1, Self.skippedRelativePaths.contains(url.lastPathComponent.lowercased()) {
                    enumerator.skipDescendants()
                    continue
                }
                // Katalogi chronione (np. .photoslibrary, Keychains) pomijamy w całości.
                // Katalog-korzeń (np. ~/Downloads) sam jest chroniony, ale jego zawartość można przeglądać.
                let verdict = safetyGuard.evaluate(url, context: .userSelectedFile)
                guard verdict == .allowed || verdict == .blocked(.protectedRoot) else {
                    enumerator.skipDescendants()
                    continue
                }
                // Pakiet będący obrazem dysku (np. .sparsebundle) traktujemy jak jeden plik.
                if verdict == .allowed, values.isPackage == true, LargeFile.Kind.classify(url) == .diskImage {
                    let size = FileSizeCalculator.size(of: url)
                    if size >= minimumSize {
                        results.append(LargeFile(url: url, size: size, kind: .diskImage, modified: values.contentModificationDate))
                    }
                }
                continue
            }

            guard values.isRegularFile == true else { continue }
            let size = Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0)
            guard size >= minimumSize, safetyGuard.isAllowed(url, context: .userSelectedFile) else { continue }
            results.append(LargeFile(url: url, size: size, kind: .classify(url), modified: values.contentModificationDate))
        }
        progress(scanned)
        return results.sorted { $0.size > $1.size }
    }
}
