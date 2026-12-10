import SwiftUI

/// Globalny stan aplikacji współdzielony przez widoki.
@Observable
@MainActor
final class AppState {
    var selection: SidebarSection? = .dashboard
    var hasFullDiskAccess: Bool
    /// Użytkownik może pominąć onboarding i działać z ograniczonym dostępem.
    var onboardingSkipped = false

    let settings: SettingsStore
    let history: HistoryStore
    let smartScan: SmartScanViewModel
    let uninstaller: UninstallerViewModel
    let startupItems: StartupItemsViewModel
    let largeFiles: LargeFilesViewModel
    let maintenance: MaintenanceViewModel
    let diskMap: DiskMapViewModel
    let duplicates: DuplicatesViewModel
    let projects: ProjectsViewModel
    let privacy: PrivacyViewModel
    let appUpdates: AppUpdatesViewModel
    let background: BackgroundService
    /// Własne aktualizacje Sift (GitHub) — instalują się same, gdy Sift niczego nie skanuje ani nie czyści.
    let updates = UpdateChecker(repository: "Sift")

    private let permissions: PermissionChecking

    var shouldShowOnboarding: Bool { !hasFullDiskAccess && !onboardingSkipped }

    init(
        permissions: PermissionChecking = PermissionService(),
        settings: SettingsStore? = nil,
        history: HistoryStore? = nil
    ) {
        if settings == nil && history == nil && !LegacyMigration.isRunningTests { LegacyMigration.runAll() }
        let settings = settings ?? SettingsStore()
        let history = history ?? HistoryStore()
        self.permissions = permissions
        self.settings = settings
        self.history = history
        self.hasFullDiskAccess = permissions.hasFullDiskAccess()
        self.smartScan = SmartScanViewModel(settings: settings) { history.record($0, source: .smartScan) }
        self.uninstaller = UninstallerViewModel(settings: settings) { history.record($0, source: .uninstaller) }
        self.startupItems = StartupItemsViewModel()
        self.largeFiles = LargeFilesViewModel(settings: settings) { history.record($0, source: .largeFiles) }
        self.maintenance = MaintenanceViewModel()
        self.diskMap = DiskMapViewModel(settings: settings) { history.record($0, source: .diskMap) }
        self.duplicates = DuplicatesViewModel(settings: settings) { history.record($0, source: .duplicates) }
        self.projects = ProjectsViewModel(settings: settings) { history.record($0, source: .projects) }
        self.privacy = PrivacyViewModel(settings: settings) { history.record($0, source: .privacy) }
        self.appUpdates = AppUpdatesViewModel()
        self.background = BackgroundService(settings: settings, history: history)
        self.background.onOpenScan = { [weak self] in
            self?.startSmartScan()
            NSApp.activate(ignoringOtherApps: true)
        }
        self.background.start()
        updates.canRestartNow = { [weak self] in
            guard let self else { return false }
            return !self.smartScan.isBusy && !self.largeFiles.isScanning && !self.duplicates.isScanning
                && !self.projects.isScanning && !self.diskMap.isScanning && !self.background.isQuickCleaning
        }
        if !LegacyMigration.isRunningTests { updates.startAutomaticChecks() }
    }

    /// Uruchamia Smart Scan z przycisku „Optymalizuj”.
    func startSmartScan() {
        selection = .smartScan
        smartScan.startScan()
    }

    func refreshPermissions() {
        hasFullDiskAccess = permissions.hasFullDiskAccess()
    }
}
