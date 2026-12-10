import AppKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var confirmClearHistory = false
    @State private var launchAtLogin = BackgroundService.launchAtLogin

    var body: some View {
        @Bindable var store = appState.settings
        ScreenContainer {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    ScreenHeader("Ustawienia")

                    settingsCard("Progi", symbol: "slider.horizontal.3") {
                        StepperRow(
                            title: "Stare pobrane pliki",
                            caption: "Pliki w Pobranych nieużywane dłużej niż:",
                            value: $store.settings.oldFilesDays,
                            range: 7...730,
                            step: 7,
                            unit: "dni"
                        )
                        Divider().overlay(Theme.Colors.border)
                        StepperRow(
                            title: "Nieużywane aplikacje",
                            caption: "Aplikacje nieotwierane dłużej niż:",
                            value: $store.settings.unusedAppsDays,
                            range: 7...730,
                            step: 7,
                            unit: "dni"
                        )
                        Divider().overlay(Theme.Colors.border)
                        StepperRow(
                            title: "Duże pliki",
                            caption: "Pokazuj pliki większe niż:",
                            value: $store.settings.largeFileThresholdMB,
                            range: 10...10_000,
                            step: 50,
                            unit: "MB"
                        )
                    }

                    settingsCard("Pasek menu i praca w tle", symbol: "menubar.rectangle") {
                        Toggle("Ikona w pasku menu", isOn: $store.settings.menuBarEnabled)
                        Toggle("Pokazuj wolne miejsce obok ikony", isOn: $store.settings.menuBarShowsFreeSpace)
                            .disabled(!store.settings.menuBarEnabled)
                        Toggle("Uruchamiaj przy logowaniu", isOn: Binding(
                            get: { launchAtLogin },
                            set: { BackgroundService.launchAtLogin = $0; launchAtLogin = BackgroundService.launchAtLogin }
                        ))
                        Toggle("Przy starcie pokazuj tylko ikonę w pasku menu", isOn: $store.settings.startInMenuBar)
                            .disabled(!store.settings.menuBarEnabled)
                        Text("Gdy ikona jest włączona, zamknięcie okna nie kończy Sift — dzięki temu działają ostrzeżenia i czyszczenie według harmonogramu.")
                            .font(.caption)
                            .foregroundStyle(Theme.Colors.textSecondary)
                        Divider().overlay(Theme.Colors.border)
                        StepperRow(
                            title: "Ostrzeżenie o małej ilości miejsca",
                            caption: "Powiadom, gdy wolnego miejsca jest mniej niż (0 = wyłączone):",
                            value: $store.settings.lowSpaceWarningGB,
                            range: 0...500,
                            step: 5,
                            unit: "GB"
                        )
                        Divider().overlay(Theme.Colors.border)
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Czyszczenie automatyczne").foregroundStyle(Theme.Colors.textPrimary)
                                Text("Cache, logi, pliki tymczasowe i cache narzędzi — zawsze do Kosza.")
                                    .font(.caption)
                                    .foregroundStyle(Theme.Colors.textSecondary)
                                if let last = store.settings.lastAutoClean, store.settings.autoClean != .off {
                                    Text("Ostatnio: \(last.formatted(date: .abbreviated, time: .shortened))")
                                        .font(.caption)
                                        .foregroundStyle(Theme.Colors.textSecondary)
                                }
                            }
                            Spacer()
                            Picker("Czyszczenie automatyczne", selection: $store.settings.autoClean) {
                                Text("Wyłączone").tag(AutoCleanInterval.off)
                                Text("Codziennie").tag(AutoCleanInterval.daily)
                                Text("Co tydzień").tag(AutoCleanInterval.weekly)
                                Text("Co miesiąc").tag(AutoCleanInterval.monthly)
                            }
                            .labelsHidden()
                            .frame(width: 160)
                        }
                    }
                    .onChange(of: store.settings.autoClean) { _, newValue in
                        if newValue != .off {
                            // Pierwsze czyszczenie po pełnym okresie, nie od razu.
                            if store.settings.lastAutoClean == nil { store.settings.lastAutoClean = Date() }
                            appState.background.requestNotificationPermission()
                        }
                    }
                    .onChange(of: store.settings.lowSpaceWarningGB) { old, new in
                        if old == 0 && new > 0 { appState.background.requestNotificationPermission() }
                    }

                    settingsCard("Narzędzia", symbol: "wrench.adjustable") {
                        StepperRow(
                            title: "Duplikaty",
                            caption: "Pomijaj pliki mniejsze niż:",
                            value: $store.settings.duplicateMinSizeMB,
                            range: 1...1000,
                            step: 1,
                            unit: "MB"
                        )
                        Divider().overlay(Theme.Colors.border)
                        StepperRow(
                            title: "Projekty",
                            caption: "Zaznaczaj foldery w projektach nieruszanych dłużej niż:",
                            value: $store.settings.projectAgeDays,
                            range: 7...730,
                            step: 7,
                            unit: "dni"
                        )
                        Divider().overlay(Theme.Colors.border)
                        Toggle("Sprawdzaj aktualizacje innych aplikacji (łączy się z internetem)", isOn: $store.settings.appUpdatesEnabled)
                    }

                    settingsCard("Usuwanie", symbol: "trash") {
                        Picker("Tryb usuwania", selection: $store.settings.deletionMode) {
                            Text("Przenoś do Kosza").tag(DeletionMode.trash)
                            Text("Usuń trwale").tag(DeletionMode.permanent)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .accessibilityLabel(Text("Tryb usuwania"))
                        Label(
                            store.settings.deletionMode == .trash
                                ? "Zalecane. Usunięte elementy możesz przywrócić z Kosza."
                                : "Uwaga: elementów nie będzie można odzyskać. Przed każdym czyszczeniem pojawi się dodatkowe potwierdzenie.",
                            systemImage: store.settings.deletionMode == .trash ? "checkmark.shield" : "exclamationmark.triangle.fill"
                        )
                        .font(.callout)
                        .foregroundStyle(store.settings.deletionMode == .trash ? Theme.Colors.success : Theme.Colors.warning)
                        .animation(Theme.spring, value: store.settings.deletionMode)
                    }

                    settingsCard("Wykluczenia", symbol: "hand.raised") {
                        Text("Tych ścieżek i aplikacji Sift nigdy nie ruszy.")
                            .font(.callout)
                            .foregroundStyle(Theme.Colors.textSecondary)
                        ExclusionList(
                            title: "Foldery i pliki",
                            items: store.settings.excludedPaths,
                            emptyText: "Brak wykluczonych ścieżek.",
                            addTitle: "Dodaj folder lub plik…",
                            onAdd: addExcludedPath,
                            onRemove: { path in store.settings.excludedPaths.removeAll { $0 == path } }
                        )
                        Divider().overlay(Theme.Colors.border)
                        ExclusionList(
                            title: "Aplikacje (bundle id)",
                            items: store.settings.excludedBundleIDs,
                            emptyText: "Brak wykluczonych aplikacji.",
                            addTitle: "Dodaj aplikację…",
                            onAdd: addExcludedApp,
                            onRemove: { id in store.settings.excludedBundleIDs.removeAll { $0 == id } }
                        )
                    }

                    historyCard

                    settingsCard("Aktualizacje Sift", symbol: "arrow.down.circle") {
                        UpdateSettingsSection(checker: appState.updates)
                    }

                    settingsCard("Uprawnienia i prywatność", symbol: "lock.shield") {
                        HStack {
                            Label(
                                appState.hasFullDiskAccess ? "Pełny dostęp do dysku: przyznany" : "Pełny dostęp do dysku: brak",
                                systemImage: appState.hasFullDiskAccess ? "checkmark.circle.fill" : "xmark.circle.fill"
                            )
                            .foregroundStyle(appState.hasFullDiskAccess ? Theme.Colors.success : Theme.Colors.warning)
                            Spacer()
                            Button("Otwórz Ustawienia systemowe") { PermissionService.openFullDiskAccessSettings() }
                                .buttonStyle(.secondary)
                        }
                        Text(store.settings.appUpdatesEnabled
                             ? "Sift działa lokalnie i bez telemetrii. Z internetem łączy się tylko, żeby sprawdzić wersje aplikacji i własne aktualizacje (oba możesz wyłączyć)."
                             : "Sift działa lokalnie i bez telemetrii. Z internetem łączy się tylko, żeby sprawdzić własne aktualizacje na GitHubie (możesz to wyłączyć).")
                            .font(.callout)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                }
                .frame(maxWidth: 760, alignment: .leading)
                .padding(.bottom, Theme.Spacing.xl)
            }
        }
        .onAppear { appState.refreshPermissions() }
        .alert("Wyczyścić historię?", isPresented: $confirmClearHistory) {
            Button("Wyczyść", role: .destructive) { appState.history.clear() }
            Button("Anuluj", role: .cancel) {}
        }
    }

    private var historyCard: some View {
        let history = appState.history
        return settingsCard("Historia czyszczeń", symbol: "clock.arrow.circlepath") {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Łącznie: \(history.totalFreed.formattedBytes)")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text("\(history.entries.count) operacji")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                Spacer()
                Button("Pokaż plik") { NSWorkspace.shared.activateFileViewerSelecting([history.fileURL]) }
                    .buttonStyle(.secondary)
                    .disabled(history.entries.isEmpty)
                Button("Wyczyść historię") { confirmClearHistory = true }
                    .buttonStyle(.destructive)
                    .disabled(history.entries.isEmpty)
            }
            if !history.entries.isEmpty {
                HistoryChartView(entries: history.entries)
                    .padding(.vertical, Theme.Spacing.s)
                Divider().overlay(Theme.Colors.border)
            }
            if history.entries.isEmpty {
                Text("Historia jest pusta.")
                    .font(.callout)
                    .foregroundStyle(Theme.Colors.textSecondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(history.entries.prefix(20)) { entry in
                        HStack(spacing: Theme.Spacing.m) {
                            Image(systemName: entry.source.symbol)
                                .foregroundStyle(Theme.accentGradient)
                                .frame(width: 20)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(entry.source.title).foregroundStyle(Theme.Colors.textPrimary)
                                Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption)
                                    .foregroundStyle(Theme.Colors.textSecondary)
                            }
                            Spacer()
                            if entry.failedCount > 0 {
                                Text("pominięto \(entry.failedCount)")
                                    .font(.caption)
                                    .foregroundStyle(Theme.Colors.warning)
                            }
                            Text(entry.freedBytes.formattedBytes)
                                .font(.callout.weight(.medium).monospacedDigit())
                                .foregroundStyle(Theme.Colors.textPrimary)
                        }
                        .padding(.vertical, 6)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func settingsCard<Content: View>(_ title: LocalizedStringKey, symbol: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol).foregroundStyle(Theme.accentGradient)
            }
            .font(.title3.weight(.semibold))
            .foregroundStyle(Theme.Colors.textPrimary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(hoverGlow: false, padding: Theme.Spacing.xl)
    }

    // MARK: Panele wyboru

    private func addExcludedPath() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "Wyklucz")
        guard panel.runModal() == .OK else { return }
        let paths = panel.urls.map(\.path).filter { !appState.settings.settings.excludedPaths.contains($0) }
        appState.settings.settings.excludedPaths += paths
    }

    private func addExcludedApp() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = String(localized: "Wyklucz")
        guard panel.runModal() == .OK else { return }
        let ids = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
            .filter { !appState.settings.settings.excludedBundleIDs.contains($0) }
        appState.settings.settings.excludedBundleIDs += ids
    }
}

struct StepperRow: View {
    let title: LocalizedStringKey
    let caption: LocalizedStringKey
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    let unit: LocalizedStringKey

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(Theme.Colors.textPrimary)
                Text(caption).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            }
            Spacer()
            HStack(spacing: Theme.Spacing.xs) {
                Text("\(value)")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .contentTransition(.numericText())
                    .animation(.default, value: value)
                Text(unit).foregroundStyle(Theme.Colors.textSecondary)
            }
            Stepper("", value: $value, in: range, step: step)
                .labelsHidden()
                .accessibilityLabel(Text(title))
                .accessibilityValue(Text("\(value)"))
        }
    }
}

struct ExclusionList: View {
    let title: LocalizedStringKey
    let items: [String]
    let emptyText: LocalizedStringKey
    let addTitle: LocalizedStringKey
    let onAdd: () -> Void
    let onRemove: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack {
                Text(title).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                Spacer()
                Button(action: onAdd) {
                    Label(addTitle, systemImage: "plus")
                }
                .buttonStyle(.secondary)
            }
            if items.isEmpty {
                Text(emptyText).font(.callout).foregroundStyle(Theme.Colors.textSecondary)
            } else {
                ForEach(items, id: \.self) { item in
                    HStack {
                        Text((item as NSString).abbreviatingWithTildeInPath)
                            .font(.callout)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Button {
                            withAnimation(Theme.spring) { onRemove(item) }
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .foregroundStyle(Theme.Colors.error)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Usuń wykluczenie \(item)"))
                    }
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.Colors.elevated))
                }
            }
        }
    }
}
