import Foundation
import Observation

@Observable
@MainActor
final class LargeFilesViewModel {
    private(set) var files: [LargeFile] = []
    private(set) var isScanning = false
    private(set) var scannedCount = 0
    private(set) var hasScanned = false
    var selection: Set<LargeFile.ID> = []
    var lastReport: CleanupReport?

    private let finder: LargeFileFinding
    private let trash: TrashServicing
    private let settings: SettingsStore
    private let root: URL
    private let onFinished: @MainActor (CleanupReport) -> Void
    private var scanTask: Task<Void, Never>?

    init(
        finder: LargeFileFinding = LargeFileFinder(),
        trash: TrashServicing = TrashService(),
        settings: SettingsStore,
        root: URL = FileManager.default.homeDirectoryForCurrentUser,
        onFinished: @escaping @MainActor (CleanupReport) -> Void = { _ in }
    ) {
        self.finder = finder
        self.trash = trash
        self.settings = settings
        self.root = root
        self.onFinished = onFinished
    }

    var thresholdBytes: Int64 { Int64(settings.settings.largeFileThresholdMB) * 1_000_000 }

    func files(of kind: LargeFile.Kind) -> [LargeFile] {
        files.filter { $0.kind == kind }
    }

    var selectedFiles: [LargeFile] { files.filter { selection.contains($0.id) } }
    var selectedSize: Int64 { selectedFiles.reduce(0) { $0 + $1.size } }

    func scan() {
        scanTask?.cancel()
        isScanning = true
        scannedCount = 0
        selection = []
        let finder = finder
        let root = root
        let threshold = thresholdBytes
        let guardian = settings.makeSafetyGuard()
        scanTask = Task { [weak self] in
            let result = await finder.find(in: root, minimumSize: threshold, safetyGuard: guardian) { count in
                Task { @MainActor in self?.scannedCount = count }
            }
            guard let self, !Task.isCancelled else { return }
            self.files = result
            self.isScanning = false
            self.hasScanned = true
        }
    }

    func cancel() {
        scanTask?.cancel()
        isScanning = false
    }

    func toggle(_ file: LargeFile) {
        if selection.contains(file.id) { selection.remove(file.id) } else { selection.insert(file.id) }
    }

    /// Duże pliki zawsze trafiają do Kosza — to dane użytkownika.
    func moveSelectedToTrash() async {
        let items = selectedFiles.map { CleanupItem(url: $0.url, name: $0.url.lastPathComponent, size: $0.size, isSelected: true) }
        guard !items.isEmpty else { return }
        let report = await trash.remove(items, mode: .trash, safetyGuard: settings.makeSafetyGuard(), context: .userSelectedFile) { _ in }
        lastReport = report
        let failed = Set(report.failures.map(\.path))
        let removed = Set(items.map(\.url.path)).subtracting(failed)
        files.removeAll { removed.contains($0.url.path) }
        selection.subtract(removed)
        onFinished(report)
    }
}
