import Foundation
import Observation

/// Przepływ „jednego kliknięcia”: skan → podsumowanie → czyszczenie → sukces.
@Observable
@MainActor
final class SmartScanViewModel {
    enum Phase: Equatable {
        case idle
        case scanning
        case summary
        case cleaning
        case finished(CleanupReport)
    }

    private(set) var phase: Phase = .idle
    private(set) var progress: Double = 0
    private(set) var statusMessage = ""
    var categories: [CleanupCategory] = []
    var expanded: Set<CleanupCategoryKind> = []

    private let scanner: CacheScanning
    private let trash: TrashServicing
    private let settings: SettingsStore
    private let onFinished: @MainActor (CleanupReport) -> Void
    private var currentTask: Task<Void, Never>?
    private var safetyGuard: SafetyGuard?

    init(
        scanner: CacheScanning = CacheScanner(),
        trash: TrashServicing = TrashService(),
        settings: SettingsStore,
        onFinished: @escaping @MainActor (CleanupReport) -> Void = { _ in }
    ) {
        self.scanner = scanner
        self.trash = trash
        self.settings = settings
        self.onFinished = onFinished
    }

    // MARK: Wyliczenia

    var selectedSize: Int64 { categories.reduce(0) { $0 + $1.selectedSize } }
    var totalSize: Int64 { categories.reduce(0) { $0 + $1.totalSize } }
    var selectedCount: Int { categories.reduce(0) { $0 + $1.selectedCount } }
    var isBusy: Bool { phase == .scanning || phase == .cleaning }
    var hasResults: Bool { !categories.isEmpty }

    // MARK: Akcje

    func startScan() {
        guard !isBusy else { return }
        currentTask?.cancel()
        phase = .scanning
        progress = 0
        statusMessage = String(localized: "Przygotowywanie skanowania…")
        categories = []
        expanded = []

        let guardian = settings.makeSafetyGuard()
        safetyGuard = guardian
        let options = ScanOptions(
            oldDownloadsDays: settings.settings.oldFilesDays,
            unusedAppsDays: settings.settings.unusedAppsDays,
            runningBundleIDs: guardian.runningBundleIDs,
            safetyGuard: guardian
        )
        let scanner = scanner
        currentTask = Task { [weak self] in
            let result = await scanner.scan(categories: CleanupCategoryKind.allCases, options: options) { [weak self] update in
                Task { @MainActor in
                    guard let self, self.phase == .scanning else { return }
                    self.progress = max(self.progress, update.fraction)
                    self.statusMessage = update.message
                }
            }
            guard let self, !Task.isCancelled else { return }
            self.categories = result
            self.progress = 1
            self.phase = .summary
        }
    }

    func cancel() {
        currentTask?.cancel()
        currentTask = nil
        phase = hasResults ? .summary : .idle
    }

    func setCategory(_ kind: CleanupCategoryKind, selected: Bool) {
        guard let index = categories.firstIndex(where: { $0.kind == kind }) else { return }
        for itemIndex in categories[index].items.indices {
            categories[index].items[itemIndex].isSelected = selected
        }
    }

    func toggleCategory(_ kind: CleanupCategoryKind) {
        guard let category = categories.first(where: { $0.kind == kind }) else { return }
        setCategory(kind, selected: category.selectionState != .all)
    }

    func setItem(_ itemID: CleanupItem.ID, in kind: CleanupCategoryKind, selected: Bool) {
        guard let index = categories.firstIndex(where: { $0.kind == kind }),
              let itemIndex = categories[index].items.firstIndex(where: { $0.id == itemID }) else { return }
        categories[index].items[itemIndex].isSelected = selected
    }

    func toggleExpanded(_ kind: CleanupCategoryKind) {
        if expanded.contains(kind) { expanded.remove(kind) } else { expanded.insert(kind) }
    }

    /// Wykonuje czyszczenie zaznaczonych elementów (wywoływane po potwierdzeniu w podsumowaniu).
    func clean() {
        guard phase == .summary, selectedCount > 0 else { return }
        phase = .cleaning
        progress = 0
        statusMessage = String(localized: "Czyszczenie…")

        let mode = settings.settings.deletionMode
        // Odświeżamy listę uruchomionych aplikacji tuż przed usuwaniem.
        var guardian = safetyGuard ?? settings.makeSafetyGuard()
        guardian.runningBundleIDs = Set(SafetyGuard.currentRunningBundleIDs().map { $0.lowercased() })
        let batches = categories.map { ($0.kind, $0.items.filter(\.isSelected)) }.filter { !$0.1.isEmpty }
        let totalCount = Double(batches.reduce(0) { $0 + $1.1.count })
        let trash = trash

        currentTask = Task { [weak self] in
            var report = CleanupReport()
            report.movedToTrash = mode == .trash
            var done = 0.0
            for (kind, items) in batches {
                let base = done
                var partial = await trash.remove(items, mode: mode, safetyGuard: guardian, context: kind.safetyContext) { [weak self] fraction in
                    Task { @MainActor in
                        self?.progress = (base + fraction * Double(items.count)) / max(totalCount, 1)
                    }
                }
                partial.byCategory[kind.rawValue, default: 0] += partial.freedBytes
                report.merge(partial)
                done += Double(items.count)
            }
            report.date = Date()
            guard let self else { return }
            self.progress = 1
            self.phase = .finished(report)
            self.removeCleanedItems()
            self.onFinished(report)
        }
    }

    /// Po czyszczeniu usuwamy z listy elementy, które były zaznaczone.
    private func removeCleanedItems() {
        categories = categories
            .map { category in
                var category = category
                category.items.removeAll(where: \.isSelected)
                return category
            }
            .filter { !$0.items.isEmpty }
    }

    /// Wraca do podsumowania (np. z widoku Czyszczenie), jeśli są wyniki.
    func showSummary() {
        guard hasResults, !isBusy else { return }
        phase = .summary
    }

    func reset() {
        currentTask?.cancel()
        phase = .idle
        progress = 0
        categories = []
        expanded = []
    }
}
