import Foundation
import Observation

@Observable
@MainActor
final class DuplicatesViewModel {
    private(set) var groups: [DuplicateGroup] = []
    private(set) var isScanning = false
    private(set) var hasScanned = false
    private(set) var progress = DuplicateFinder.Progress(stage: .listing, count: 0, total: 0)
    /// Zaznaczone do usunięcia (ścieżki).
    var selection: Set<String> = []
    var lastReport: CleanupReport?
    var root: URL = FileManager.default.homeDirectoryForCurrentUser

    private let finder: DuplicateFinding
    private let trash: TrashServicing
    private let settings: SettingsStore
    private let onFinished: @MainActor (CleanupReport) -> Void
    private var task: Task<Void, Never>?

    init(
        finder: DuplicateFinding = DuplicateFinder(),
        trash: TrashServicing = TrashService(),
        settings: SettingsStore,
        onFinished: @escaping @MainActor (CleanupReport) -> Void = { _ in }
    ) {
        self.finder = finder
        self.trash = trash
        self.settings = settings
        self.onFinished = onFinished
    }

    var minimumSizeMB: Int { settings.settings.duplicateMinSizeMB }
    var wastedBytes: Int64 { groups.reduce(0) { $0 + $1.wastedBytes } }
    var selectedFiles: [DuplicateFile] { groups.flatMap(\.files).filter { selection.contains($0.id) } }
    var selectedSize: Int64 { selectedFiles.reduce(0) { $0 + $1.size } }

    func scan() {
        task?.cancel()
        isScanning = true
        selection = []
        progress = .init(stage: .listing, count: 0, total: 0)
        let finder = finder
        let root = root
        let minimum = Int64(settings.settings.duplicateMinSizeMB) * 1_000_000
        let guardian = settings.makeSafetyGuard()
        task = Task { [weak self] in
            let result = await finder.find(in: root, minimumSize: minimum, safetyGuard: guardian) { update in
                Task { @MainActor in self?.progress = update }
            }
            guard let self, !Task.isCancelled else { return }
            self.groups = result
            self.isScanning = false
            self.hasScanned = true
            self.autoSelect()
        }
    }

    func cancel() {
        task?.cancel()
        isScanning = false
    }

    /// Zaznacza wszystkie kopie poza pierwszą (proponowaną do zostawienia) w każdej grupie.
    func autoSelect() {
        selection = Set(groups.flatMap { $0.files.dropFirst().map(\.id) })
    }

    func toggle(_ file: DuplicateFile, in group: DuplicateGroup) {
        if selection.contains(file.id) {
            selection.remove(file.id)
        } else {
            // Nigdy nie pozwalamy zaznaczyć wszystkich kopii — jedna musi zostać.
            let others = group.files.filter { $0.id != file.id }
            guard others.contains(where: { !selection.contains($0.id) }) else { return }
            selection.insert(file.id)
        }
    }

    /// Zostawia wskazaną kopię, a pozostałe z grupy zaznacza.
    func keepOnly(_ file: DuplicateFile, in group: DuplicateGroup) {
        for other in group.files { selection.insert(other.id) }
        selection.remove(file.id)
    }

    func moveSelectedToTrash() async {
        // Zabezpieczenie: w każdej grupie musi zostać przynajmniej jedna kopia.
        let safe = groups.flatMap { group -> [DuplicateFile] in
            let chosen = group.files.filter { selection.contains($0.id) }
            return chosen.count >= group.files.count ? Array(chosen.dropFirst()) : chosen
        }
        let items = safe.map { CleanupItem(url: $0.url, name: $0.url.lastPathComponent, size: $0.size, isSelected: true) }
        guard !items.isEmpty else { return }
        let report = await trash.remove(items, mode: .trash, safetyGuard: settings.makeSafetyGuard(), context: .userSelectedFile) { _ in }
        lastReport = report
        let failed = Set(report.failures.map(\.path))
        let removed = Set(items.map(\.url.path)).subtracting(failed)
        groups = groups.compactMap { group in
            var group = group
            group.files.removeAll { removed.contains($0.id) }
            return group.files.count > 1 ? group : nil
        }
        selection.subtract(removed)
        onFinished(report)
    }
}
