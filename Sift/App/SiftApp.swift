import SwiftUI

@main
struct SiftApp: App {
    static let mainWindowID = "main"

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState = AppState()

    var body: some Scene {
        Window("Sift", id: Self.mainWindowID) {
            RootView()
                .environment(appState)
                .preferredColorScheme(.dark)
                .frame(minWidth: Theme.minWindowSize.width, minHeight: Theme.minWindowSize.height)
                .onOpenURL { url in handle(url) }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        MenuBarExtra(isInserted: Binding(
            get: { appState.settings.settings.menuBarEnabled },
            // Zapis tylko przy prawdziwej zmianie: SwiftUI woła ten setter przy każdym
            // odświeżeniu sceny, a każdy zapis odświeża ją znowu → nieskończona pętla
            // i przepełnienie stosu przy starcie (1.3.1 na macOS 27).
            set: { newValue in
                guard appState.settings.settings.menuBarEnabled != newValue else { return }
                appState.settings.settings.menuBarEnabled = newValue
            }
        )) {
            MenuBarView()
                .environment(appState)
                .preferredColorScheme(.dark)
        } label: {
            MenuBarLabel()
                .environment(appState)
        }
        .menuBarExtraStyle(.window)
    }

    /// `sift://scan`, `sift://clean` (szybkie czyszczenie), `sift://open/<sekcja>`.
    private func handle(_ url: URL) {
        guard url.scheme == "sift" else { return }
        switch url.host {
        case "scan": appState.startSmartScan()
        case "clean": Task { await appState.background.quickClean() }
        case "open":
            if let section = SidebarSection(rawValue: url.lastPathComponent) { appState.selection = section }
        default: break
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // Wymuszamy ciemny wygląd w całej aplikacji.
        NSApp.appearance = NSAppearance(named: .darkAqua)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !LegacyMigration.isRunningTests { MoveToApplications.offerIfNeeded() }
        // „Startuj w pasku menu”: zamykamy okno główne zaraz po starcie.
        if Self.storedSettings.menuBarEnabled && Self.storedSettings.startInMenuBar && !LegacyMigration.isRunningTests {
            DispatchQueue.main.async {
                for window in NSApp.windows where window.identifier?.rawValue == SiftApp.mainWindowID {
                    window.close()
                }
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Z ikoną w pasku menu Sift działa dalej (ostrzeżenia, harmonogram).
        !Self.storedSettings.menuBarEnabled
    }

    private static var storedSettings: AppSettings {
        guard let data = UserDefaults.standard.data(forKey: "Sift.settings"),
              let settings = try? JSONDecoder().decode(AppSettings.self, from: data) else { return AppSettings() }
        return settings
    }
}
