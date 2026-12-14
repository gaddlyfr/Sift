import SwiftUI

struct RootView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        if appState.shouldShowOnboarding {
            OnboardingView()
                .transition(.opacity)
        } else {
            mainSplitView(selection: $appState.selection)
        }
    }

    private func mainSplitView(selection: Binding<SidebarSection?>) -> some View {
        NavigationSplitView {
            SidebarView(selection: selection)
                .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 280)
        } detail: {
            DetailView(section: appState.selection ?? .dashboard)
                .animation(.easeInOut(duration: 0.2), value: appState.selection)
        }
        .background(AuroraBackground(radius: 640))
        .toggleStyle(.switchRow)
    }
}

struct DetailView: View {
    let section: SidebarSection

    var body: some View {
        Group {
            switch section {
            case .dashboard:
                DashboardView()
            case .smartScan:
                SmartScanView()
            case .cleanup:
                CleanupView()
            case .uninstaller:
                UninstallerView()
            case .startupItems:
                StartupItemsView()
            case .largeFiles:
                LargeFilesView()
            case .maintenance:
                MaintenanceView()
            case .settings:
                SettingsView()
            case .report:
                ReportView()
            case .diskMap:
                DiskMapView()
            case .duplicates:
                DuplicatesView()
            case .projects:
                ProjectsView()
            case .processes:
                ProcessesView()
            case .privacy:
                PrivacyView()
            case .appUpdates:
                AppUpdatesView()
            }
        }
        .id(section)
        .transition(.opacity.combined(with: .scale(scale: 0.99)))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AuroraBackground(radius: 560))
    }
}
