import AppKit
import Foundation
import Observation

@Observable
@MainActor
final class UninstallerViewModel {
    enum SortKey: String, CaseIterable, Identifiable {
        case name, size, lastUsed
        var id: String { rawValue }
    }

    struct PlanEntry: Identifiable {
        var id: String { app.id }
        let app: InstalledApp
        let appSize: Int64
        var leftovers: [Leftover]

        var selectedSize: Int64 {
            appSize + leftovers.filter(\.isSelected).reduce(0) { $0 + $1.size }
        }
    }

    private(set) var apps: [InstalledApp] = []
    private(set) var sizes: [InstalledApp.ID: Int64] = [:]
    private(set) var isLoading = false
    var searchText = ""
    var sortKey: SortKey = .name
    var selection: Set<InstalledApp.ID> = []

    var plan: [PlanEntry] = []
    var isShowingPlan = false
    private(set) var isPreparingPlan = false
    private(set) var isUninstalling = false
    private(set) var runningApps: [InstalledApp] = []
    var lastReport: CleanupReport?

    private let uninstaller: AppUninstalling
    private let trash: TrashServicing
    private let settings: SettingsStore
    private let onFinished: @MainActor (CleanupReport) -> Void
    private var sizeTask: Task<Void, Never>?

    init(
        uninstaller: AppUninstalling = AppUninstaller(),
        trash: TrashServicing = TrashService(),
        settings: SettingsStore,
        onFinished: @escaping @MainActor (CleanupReport) -> Void = { _ in }
    ) {
        self.uninstaller = uninstaller
        self.trash = trash
        self.settings = settings
        self.onFinished = onFinished
    }

    // MARK: Lista

    var visibleApps: [InstalledApp] {
        let filtered = searchText.isEmpty ? apps : apps.filter {
            $0.name.localizedCaseInsensitiveContains(searchText) || ($0.bundleID?.localizedCaseInsensitiveContains(searchText) ?? false)
        }
        switch sortKey {
        case .name:
            return filtered.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .size:
            return filtered.sorted { (sizes[$0.id] ?? -1) > (sizes[$1.id] ?? -1) }
        case .lastUsed:
            return filtered.sorted { ($0.lastUsedDate ?? .distantPast) < ($1.lastUsedDate ?? .distantPast) }
        }
    }

    func canUninstall(_ app: InstalledApp) -> Bool {
        !app.isApple && !settings.settings.excludedBundleIDs.contains { $0.caseInsensitiveCompare(app.bundleID ?? "") == .orderedSame }
    }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        apps = await uninstaller.installedApps()
        isLoading = false
        selection = selection.filter { id in apps.contains { $0.id == id } }
        computeSizes()
    }

    /// Rozmiary liczone w tle, po kilka naraz — lista pojawia się od razu.
    private func computeSizes() {
        sizeTask?.cancel()
        let pending = apps.filter { sizes[$0.id] == nil }
        sizeTask = Task { [weak self] in
            await withTaskGroup(of: (String, Int64).self) { group in
                var iterator = pending.makeIterator()
                for _ in 0..<4 {
                    guard let app = iterator.next() else { break }
                    group.addTask { (app.id, FileSizeCalculator.size(of: app.url)) }
                }
                for await (id, size) in group {
                    guard !Task.isCancelled else { return }
                    self?.sizes[id] = size
                    if let app = iterator.next() {
                        group.addTask { (app.id, FileSizeCalculator.size(of: app.url)) }
                    }
                }
            }
        }
    }

    // MARK: Plan deinstalacji

    func prepareUninstall() async {
        let chosen = apps.filter { selection.contains($0.id) && canUninstall($0) }
        guard !chosen.isEmpty else { return }
        isPreparingPlan = true
        let guardian = settings.makeSafetyGuard()
        var entries: [PlanEntry] = []
        for app in chosen {
            let leftovers = await uninstaller.leftovers(for: app)
                // Pozostałości, których strażnik nie pozwala usunąć, w ogóle nie pokazujemy.
                .filter { leftover in
                    var relaxed = guardian
                    relaxed.runningBundleIDs = [] // kontenery uruchomionej aplikacji są OK po jej zamknięciu
                    return relaxed.isAllowed(leftover.url, context: .uninstall)
                }
            let appSize: Int64
            if let known = sizes[app.id] {
                appSize = known
            } else {
                appSize = await Task.detached { FileSizeCalculator.size(of: app.url) }.value
            }
            entries.append(PlanEntry(app: app, appSize: appSize, leftovers: leftovers))
        }
        plan = entries
        lastReport = nil
        refreshRunningApps()
        isPreparingPlan = false
        isShowingPlan = true
    }

    var planTotalSize: Int64 { plan.reduce(0) { $0 + $1.selectedSize } }

    func setLeftover(_ leftoverID: Leftover.ID, in appID: InstalledApp.ID, selected: Bool) {
        guard let entryIndex = plan.firstIndex(where: { $0.id == appID }),
              let index = plan[entryIndex].leftovers.firstIndex(where: { $0.id == leftoverID }) else { return }
        plan[entryIndex].leftovers[index].isSelected = selected
    }

    func refreshRunningApps() {
        runningApps = plan.map(\.app).filter { app in
            guard let bundleID = app.bundleID else { return false }
            return !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
        }
    }

    /// Prosi uruchomione aplikacje o zamknięcie (`NSRunningApplication.terminate()`).
    func terminateRunningApps() {
        for app in runningApps {
            guard let bundleID = app.bundleID else { continue }
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).forEach { $0.terminate() }
        }
        Task { [weak self] in
            for _ in 0..<10 {
                try? await Task.sleep(for: .milliseconds(500))
                self?.refreshRunningApps()
                if self?.runningApps.isEmpty ?? true { break }
            }
        }
    }

    func confirmUninstall() async {
        refreshRunningApps()
        guard runningApps.isEmpty, !plan.isEmpty else { return }
        isUninstalling = true
        let guardian = settings.makeSafetyGuard()
        let mode = settings.settings.deletionMode
        let items: [CleanupItem] = plan.flatMap { entry in
            [CleanupItem(url: entry.app.url, name: entry.app.name, size: entry.appSize, isSelected: true)]
                + entry.leftovers.filter(\.isSelected).map {
                    CleanupItem(url: $0.url, name: $0.url.lastPathComponent, size: $0.size, isSelected: true)
                }
        }
        let report = await trash.remove(items, mode: mode, safetyGuard: guardian, context: .uninstall) { _ in }
        lastReport = report
        isUninstalling = false
        onFinished(report)
        let removedIDs = Set(plan.map(\.id))
        selection.subtract(removedIDs)
        removedIDs.forEach { sizes[$0] = nil }
        await load()
    }

    func dismissPlan() {
        isShowingPlan = false
        plan = []
    }
}
