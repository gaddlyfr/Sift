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
