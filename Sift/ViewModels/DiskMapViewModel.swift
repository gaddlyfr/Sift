import Foundation
import Observation

@Observable
@MainActor
final class DiskMapViewModel {
    private(set) var root: DiskNode?
    private(set) var isScanning = false
    private(set) var scannedCount = 0
    /// Węzeł aktualnie pokazany w środku wykresu.
    var focusID: DiskNode.ID?
    var scanRoot: URL = FileManager.default.homeDirectoryForCurrentUser
    var lastReport: CleanupReport?

    private let scanner: DiskMapScanner
    private let trash: TrashServicing
    private let settings: SettingsStore
    private let onFinished: @MainActor (CleanupReport) -> Void
    private var task: Task<Void, Never>?

    init(
        scanner: DiskMapScanner = DiskMapScanner(),
        trash: TrashServicing = TrashService(),
        settings: SettingsStore,
        onFinished: @escaping @MainActor (CleanupReport) -> Void = { _ in }
    ) {
        self.scanner = scanner
        self.trash = trash
        self.settings = settings
        self.onFinished = onFinished
    }

    var focus: DiskNode? {
        guard let root else { return nil }
        guard let focusID else { return root }
        return root.find(focusID) ?? root
    }

    /// Okruszki: od korzenia do bieżącego węzła.
    var breadcrumbs: [DiskNode] {
        guard let root else { return [] }
        guard let focusID else { return [root] }
        return root.path(to: focusID) ?? [root]
    }

    func scan() {
        task?.cancel()
        isScanning = true
        scannedCount = 0
        focusID = nil
        let scanner = scanner
        let target = scanRoot
        task = Task { [weak self] in
            let result = await scanner.scan(root: target) { count in
                Task { @MainActor in self?.scannedCount = count }
            }
            guard let self, !Task.isCancelled else { return }
            self.root = result
            self.isScanning = false
        }
    }

    func cancel() {
        task?.cancel()
        isScanning = false
    }

    func zoom(into node: DiskNode) {
        guard node.hasChildren else { return }
        focusID = node.id
    }

    func zoomOut() {
        let crumbs = breadcrumbs
        focusID = crumbs.count >= 2 ? crumbs[crumbs.count - 2].id : nil
    }

    func canTrash(_ node: DiskNode) -> Bool {
        guard !node.isAggregate, node.id != root?.id else { return false }
        return settings.makeSafetyGuard().isAllowed(node.url, context: .userSelectedFile)
    }

    /// Przenosi wybrany element do Kosza (zawsze do Kosza — to dane użytkownika).
    func moveToTrash(_ node: DiskNode) async {
        guard canTrash(node) else { return }
        let item = CleanupItem(url: node.url, name: node.name, size: node.size, isSelected: true)
        let report = await trash.remove([item], mode: .trash, safetyGuard: settings.makeSafetyGuard(), context: .userSelectedFile) { _ in }
        lastReport = report
        if report.removedCount > 0, let root {
            if focusID == node.id { zoomOut() }
            self.root = root.removing(node.id)
        }
        onFinished(report)
    }
}
