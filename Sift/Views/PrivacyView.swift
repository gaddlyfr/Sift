import AppKit
import SwiftUI

@Observable
@MainActor
final class PrivacyViewModel {
    private(set) var traces: [PrivacyTrace] = []
    private(set) var permissions: [PrivacyPermission] = []
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    var selection: Set<String> = []
    var lastReport: CleanupReport?
    var message: String?

    private let scanner: PrivacyScanner
    private let reader: TCCReader
    private let trash: TrashServicing
    private let settings: SettingsStore
    private let onFinished: @MainActor (CleanupReport) -> Void

    init(scanner: PrivacyScanner = PrivacyScanner(), reader: TCCReader = TCCReader(), trash: TrashServicing = TrashService(),
         settings: SettingsStore, onFinished: @escaping @MainActor (CleanupReport) -> Void = { _ in }) {
        self.scanner = scanner
        self.reader = reader
        self.trash = trash
        self.settings = settings
        self.onFinished = onFinished
    }

    var groups: [String] {
        var seen: [String] = []
        for trace in traces where !seen.contains(trace.group) { seen.append(trace.group) }
        return seen
    }

    /// Uprawnienia przyznane, pogrupowane po usłudze w kolejności wrażliwości.
    var grantedByService: [(service: String, items: [PrivacyPermission])] {
        let granted = permissions.filter { $0.allowed && TCCService.info($0.service) != nil }
        let grouped = Dictionary(grouping: granted, by: \.service)
        return TCCService.order.compactMap { service in
            guard let items = grouped[service], !items.isEmpty else { return nil }
            return (service, items.sorted { $0.client < $1.client })
        }
    }

    func isBlocked(_ trace: PrivacyTrace) -> Bool {
        let running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() })
        return trace.bundleIDs.contains { running.contains($0.lowercased()) }
    }

    func load() async {
        isLoading = true
        let scanner = scanner
        let reader = reader
        let (traces, permissions) = await Task.detached { (scanner.scan(), reader.read()) }.value
        self.traces = traces
        self.permissions = permissions
        selection = selection.intersection(traces.map(\.id))
        isLoading = false
        hasLoaded = true
    }

    func toggle(_ trace: PrivacyTrace) {
        if selection.contains(trace.id) { selection.remove(trace.id) } else { selection.insert(trace.id) }
    }

    var selectedSize: Int64 { traces.filter { selection.contains($0.id) }.reduce(0) { $0 + $1.size } }

    func clean() async {
        let chosen = traces.filter { selection.contains($0.id) && !isBlocked($0) }
        let items = chosen.flatMap { trace in
            trace.urls.map { CleanupItem(url: $0, name: trace.group + " — " + trace.title, size: FileSizeCalculator.size(of: $0), isSelected: true) }
        }
        guard !items.isEmpty else { return }
        // Ślady prywatności usuwamy trwale — w Koszu dalej dałoby się je odczytać.
        let report = await trash.remove(items, mode: .permanent, safetyGuard: settings.makeSafetyGuard(), context: .cleanup) { _ in }
        lastReport = report
        if chosen.contains(where: { $0.kind == .recentItems }) {
            // Usługa listy ostatnich plików trzyma dane w pamięci — restart odświeża listę.
            _ = try? await ShellRunner.run("/usr/bin/killall", ["sharedfilelistd"])
        }
        selection = []
        onFinished(report)
        await load()
    }

    func revoke(_ permission: PrivacyPermission) async {
        let name = TCCReader.appInfo(for: permission).name
        if await TCCReader.revoke(permission) {
            message = String(localized: "Odebrano uprawnienie: \(name)")
            await load()
        } else {
            message = String(localized: "Nie udało się odebrać uprawnienia — zrób to w Ustawieniach systemowych.")
        }
    }
}

struct PrivacyView: View {
    @Environment(AppState.self) private var appState
    @State private var tab = 0
    @State private var confirmClean = false
    @State private var confirmRevoke: PrivacyPermission?

    private var viewModel: PrivacyViewModel { appState.privacy }

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                ScreenHeader("Prywatność", subtitle: "Ślady w przeglądarkach i uprawnienia, które dałeś aplikacjom.") {
                    Button {
                        Task { await viewModel.load() }
                    } label: {
                        Label("Odśwież", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.secondary)
                    .disabled(viewModel.isLoading)
                }
                Picker("Widok", selection: $tab) {
                    Text("Ślady").tag(0)
                    Text("Uprawnienia aplikacji").tag(1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 360)

                if !viewModel.hasLoaded {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if tab == 0 {
                    tracesView
                } else {
                    permissionsView
                }
            }
        }
        .task { if !viewModel.hasLoaded { await viewModel.load() } }
        .alert("Usunąć zaznaczone ślady?", isPresented: $confirmClean) {
            Button("Usuń trwale", role: .destructive) { Task { await viewModel.clean() } }
            Button("Anuluj", role: .cancel) {}
        } message: {
            Text("Tych danych nie da się przywrócić. Po usunięciu ciasteczek zostaniesz wylogowany ze stron. Zakładki i hasła zostają.")
        }
        .alert("Odebrać uprawnienie?", isPresented: Binding(get: { confirmRevoke != nil }, set: { if !$0 { confirmRevoke = nil } })) {
            Button("Odbierz", role: .destructive) {
                if let permission = confirmRevoke { Task { await viewModel.revoke(permission) } }
            }
            Button("Anuluj", role: .cancel) {}
        } message: {
            Text("Aplikacja straci dostęp i przy następnej próbie zapyta o niego ponownie.")
        }
    }

    // MARK: Ślady

    private var tracesView: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            if viewModel.traces.isEmpty {
                EmptyStateView(symbol: "checkmark.shield", title: "Brak śladów", message: "Nie znaleziono historii ani ciasteczek do usunięcia.")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                        ForEach(viewModel.groups, id: \.self) { group in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(group).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                                ForEach(viewModel.traces.filter { $0.group == group }) { trace in
                                    traceRow(trace)
                                }
                            }
                            .card(hoverGlow: false, padding: Theme.Spacing.m)
                        }
                    }
                }
                HStack {
                    Text("Zaznaczono \(viewModel.selection.count) · \(viewModel.selectedSize.formattedBytes)")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Theme.Colors.textPrimary)
                    if let report = viewModel.lastReport, report.removedCount > 0 {
                        Text("Usunięto \(report.removedCount) plików").font(.callout).foregroundStyle(Theme.Colors.success)
                    }
                    Spacer()
                    Button {
                        confirmClean = true
                    } label: {
                        Label("Usuń zaznaczone", systemImage: "hand.raised")
                    }
                    .buttonStyle(.accent)
                    .disabled(viewModel.selection.isEmpty)
                }
                .card(elevated: true, hoverGlow: false)
            }
        }
    }

    private func traceRow(_ trace: PrivacyTrace) -> some View {
        let blocked = viewModel.isBlocked(trace)
        return HStack(spacing: Theme.Spacing.m) {
            Toggle("", isOn: Binding(get: { viewModel.selection.contains(trace.id) }, set: { _ in viewModel.toggle(trace) }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(blocked)
                .accessibilityLabel(Text("\(trace.group): \(trace.title)"))
            Image(systemName: trace.symbol).foregroundStyle(Theme.accentGradient).frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(trace.title).foregroundStyle(Theme.Colors.textPrimary)
                if blocked {
                    Text("Zamknij \(trace.group), żeby usunąć").font(.caption).foregroundStyle(Theme.Colors.warning)
                }
            }
            Spacer()
            Text(trace.size.formattedBytes)
                .font(.callout.monospacedDigit())
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .padding(.vertical, 3)
    }

    // MARK: Uprawnienia

    private var permissionsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                if let message = viewModel.message {
                    Text(message).font(.callout).foregroundStyle(Theme.Colors.textSecondary)
                }
                if viewModel.grantedByService.isEmpty {
                    EmptyStateView(symbol: "lock.shield", title: "Brak danych o uprawnieniach",
                                   message: "Do odczytu uprawnień Sift potrzebuje Pełnego dostępu do dysku.")
                }
                ForEach(viewModel.grantedByService, id: \.service) { group in
                    if let info = TCCService.info(group.service) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Label(info.title, systemImage: info.symbol)
                                    .font(.headline)
                                    .foregroundStyle(Theme.Colors.textPrimary)
                                Text("\(group.items.count)")
                                    .font(.callout.monospacedDigit())
                                    .foregroundStyle(Theme.Colors.textSecondary)
                                Spacer()
                                Button("Otwórz w Ustawieniach") {
                                    if let url = TCCService.settingsURL(group.service) { NSWorkspace.shared.open(url) }
                                }
                                .buttonStyle(.secondary)
                            }
                            ForEach(group.items) { permission in
                                permissionRow(permission)
                            }
                        }
                        .card(hoverGlow: false, padding: Theme.Spacing.m)
                    }
                }
            }
            .padding(.bottom, Theme.Spacing.l)
        }
    }

    private func permissionRow(_ permission: PrivacyPermission) -> some View {
        let app = TCCReader.appInfo(for: permission)
        return HStack(spacing: Theme.Spacing.m) {
            Image(nsImage: app.icon).resizable().frame(width: 20, height: 20)
            Text(app.name).foregroundStyle(Theme.Colors.textPrimary).lineLimit(1).truncationMode(.middle)
            Spacer()
            if let date = permission.lastModified {
                Text(date.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            if permission.isBundleID && !permission.isSystemDatabase {
                Button("Odbierz") { confirmRevoke = permission }
                    .buttonStyle(.destructive)
                    .controlSize(.small)
            }
        }
        .padding(.vertical, 2)
    }
}
