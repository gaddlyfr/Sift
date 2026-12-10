import Foundation
import Observation

@Observable
@MainActor
final class ProjectsViewModel {
    private(set) var artifacts: [ProjectArtifact] = []
    private(set) var isScanning = false
    private(set) var hasScanned = false
    private(set) var visitedCount = 0
    var selection: Set<String> = []
    var lastReport: CleanupReport?
    var root: URL = FileManager.default.homeDirectoryForCurrentUser

    private let scanner: ProjectArtifactScanner
    private let trash: TrashServicing
    private let settings: SettingsStore
    private let onFinished: @MainActor (CleanupReport) -> Void
    private var task: Task<Void, Never>?

    init(
        scanner: ProjectArtifactScanner = ProjectArtifactScanner(),
        trash: TrashServicing = TrashService(),
        settings: SettingsStore,
        onFinished: @escaping @MainActor (CleanupReport) -> Void = { _ in }
    ) {
        self.scanner = scanner
        self.trash = trash
        self.settings = settings
        self.onFinished = onFinished
    }

    var ageDays: Int { settings.settings.projectAgeDays }
    var totalSize: Int64 { artifacts.reduce(0) { $0 + $1.size } }
    var selectedSize: Int64 { artifacts.filter { selection.contains($0.id) }.reduce(0) { $0 + $1.size } }

    /// Artefakty pogrupowane po projekcie, projekty od największych.
    var projects: [(project: URL, items: [ProjectArtifact])] {
        Dictionary(grouping: artifacts, by: \.projectURL)
            .map { (project: $0.key, items: $0.value.sorted { $0.size > $1.size }) }
            .sorted { $0.items.reduce(0) { $0 + $1.size } > $1.items.reduce(0) { $0 + $1.size } }
    }

    func isStale(_ artifact: ProjectArtifact, now: Date = Date()) -> Bool {
        guard let activity = artifact.lastActivity else { return true }
        return now.timeIntervalSince(activity) > Double(ageDays) * 86_400
    }

    func scan() {
        task?.cancel()
        isScanning = true
        visitedCount = 0
        selection = []
        let scanner = scanner
        let root = root
        let guardian = settings.makeSafetyGuard()
        task = Task { [weak self] in
            let result = await scanner.scan(root: root, safetyGuard: guardian) { count in
                Task { @MainActor in self?.visitedCount = count }
            }
            guard let self, !Task.isCancelled else { return }
            self.artifacts = result
            self.isScanning = false
            self.hasScanned = true
            self.selectStale()
        }
    }

    func cancel() {
        task?.cancel()
        isScanning = false
    }

    /// Zaznacza foldery w projektach nieruszanych dłużej niż próg z ustawień.
    func selectStale() {
        selection = Set(artifacts.filter { isStale($0) }.map(\.id))
    }

    func toggle(_ artifact: ProjectArtifact) {
        if selection.contains(artifact.id) { selection.remove(artifact.id) } else { selection.insert(artifact.id) }
    }

    func moveSelectedToTrash() async {
        let items = artifacts.filter { selection.contains($0.id) }
            .map { CleanupItem(url: $0.url, name: $0.projectName + "/" + $0.url.lastPathComponent, size: $0.size, isSelected: true) }
        guard !items.isEmpty else { return }
        let report = await trash.remove(items, mode: settings.settings.deletionMode, safetyGuard: settings.makeSafetyGuard(),
                                        context: .userSelectedFile) { _ in }
        lastReport = report
        let failed = Set(report.failures.map(\.path))
        let removed = Set(items.map(\.url.path)).subtracting(failed)
        artifacts.removeAll { removed.contains($0.id) }
        selection.subtract(removed)
        onFinished(report)
    }
}
