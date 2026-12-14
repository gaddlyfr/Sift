import AppKit
import SwiftUI

struct UninstallerView: View {
    @Environment(AppState.self) private var appState

    private var viewModel: UninstallerViewModel { appState.uninstaller }

    var body: some View {
        @Bindable var viewModel = viewModel
        ScreenContainer {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                ScreenHeader("Deinstalator", subtitle: "Usuń aplikacje razem z ich pozostałościami w ~/Library.") {
                    Button {
                        Task { await viewModel.load() }
                    } label: {
                        Label("Odśwież", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.secondary)
                    .disabled(viewModel.isLoading)
                }

                HStack(spacing: Theme.Spacing.m) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.Colors.textSecondary)
                        TextField("Szukaj aplikacji", text: $viewModel.searchText)
                            .textFieldStyle(.plain)
                            .foregroundStyle(Theme.Colors.textPrimary)
                    }
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.vertical, Theme.Spacing.s)
                    .background(Capsule().fill(Theme.Colors.surface))
                    .overlay(Capsule().strokeBorder(Theme.Colors.border))

                    Picker("Sortuj", selection: $viewModel.sortKey) {
                        Text("Nazwa").tag(UninstallerViewModel.SortKey.name)
                        Text("Rozmiar").tag(UninstallerViewModel.SortKey.size)
                        Text("Ostatnie użycie").tag(UninstallerViewModel.SortKey.lastUsed)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 320)
                }

                if viewModel.isLoading && viewModel.apps.isEmpty {
                    ProgressView("Wczytywanie aplikacji…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.visibleApps.isEmpty {
                    EmptyStateView(symbol: "app.dashed", title: "Brak aplikacji", message: "Nie znaleziono aplikacji pasujących do wyszukiwania.")
                } else {
                    appList
                }

                footer
            }
        }
        .task { if viewModel.apps.isEmpty { await viewModel.load() } }
        .sheet(isPresented: $viewModel.isShowingPlan) {
            UninstallPlanSheet()
                .environment(appState)
        }
    }

    private var appList: some View {
        ScrollView {
            LazyVStack(spacing: Theme.Spacing.xs) {
                ForEach(viewModel.visibleApps) { app in
                    AppRow(
                        app: app,
                        size: viewModel.sizes[app.id],
                        isSelected: viewModel.selection.contains(app.id),
                        canUninstall: viewModel.canUninstall(app)
                    ) { selected in
                        if selected { viewModel.selection.insert(app.id) } else { viewModel.selection.remove(app.id) }
                    }
                }
            }
        }
        .padding(Theme.Spacing.s)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.Colors.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(Theme.Colors.border))
    }

    private var footer: some View {
        HStack {
            Text("Zaznaczono: \(viewModel.selection.count)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(Theme.Colors.textPrimary)
            if !viewModel.selection.isEmpty {
                Button("Odznacz wszystko") { viewModel.selection.removeAll() }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            Spacer()
            if viewModel.isPreparingPlan {
                ProgressView().controlSize(.small)
            }
            Button {
                Task { await viewModel.prepareUninstall() }
            } label: {
                Label("Odinstaluj…", systemImage: "trash")
            }
            .buttonStyle(.accent)
            .disabled(viewModel.selection.isEmpty || viewModel.isPreparingPlan)
            .accessibilityHint(Text("Pokazuje listę plików do usunięcia przed potwierdzeniem"))
        }
        .card(elevated: true, hoverGlow: false)
    }
}

struct AppRow: View {
    let app: InstalledApp
    let size: Int64?
    let isSelected: Bool
    let canUninstall: Bool
    let onSelect: (Bool) -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            Toggle("", isOn: Binding(get: { isSelected }, set: onSelect))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(!canUninstall)
                .accessibilityLabel(Text("Zaznacz \(app.name)"))

            Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path))
                .resizable()
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Theme.Spacing.s) {
                    Text(app.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.Colors.textPrimary)
                    if let version = app.version {
                        Text(version)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    if !canUninstall {
                        Image(systemName: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .help(Text(app.isApple ? "Aplikacja Apple — chroniona" : "Wykluczona w ustawieniach"))
                            .accessibilityLabel(Text("Chroniona"))
                    }
                }
                Text(app.lastUsedDate.map { String(localized: "Ostatnio użyta: \($0.formatted(date: .abbreviated, time: .omitted))") } ?? String(localized: "Brak danych o użyciu"))
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            Spacer()
            if isHovered {
                RevealInFinderButton(url: app.url)
            }
            Group {
                if let size {
                    Text(size.formattedBytes)
                } else {
                    ProgressView().controlSize(.mini)
                }
            }
            .font(.callout.monospacedDigit())
            .foregroundStyle(Theme.Colors.textSecondary)
            .frame(width: 90, alignment: .trailing)
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.s)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.small)
                .fill(isSelected ? Theme.Colors.elevated : (isHovered ? Theme.Colors.elevated.opacity(0.5) : .clear))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.small)
                .strokeBorder(isSelected ? AnyShapeStyle(Theme.accentGradient.opacity(0.6)) : AnyShapeStyle(Color.clear))
        )
        .opacity(canUninstall ? 1 : 0.55)
        .contentShape(Rectangle())
        .onTapGesture { if canUninstall { onSelect(!isSelected) } }
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Arkusz z listą plików do usunięcia i łącznym rozmiarem — potwierdzenie przed deinstalacją.
struct UninstallPlanSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    private var viewModel: UninstallerViewModel { appState.uninstaller }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            if let report = viewModel.lastReport {
                SuccessView(report: report) {
                    viewModel.dismissPlan()
                    dismiss()
                }
                .frame(minHeight: 420)
            } else {
                Text("Odinstaluj \(viewModel.plan.count) aplikacji")
                    .font(.title.weight(.bold))
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text("Poniższe elementy zostaną \(appState.settings.settings.deletionMode == .trash ? String(localized: "przeniesione do Kosza") : String(localized: "usunięte trwale")). Odznacz pozostałości, które chcesz zachować.")
                    .foregroundStyle(Theme.Colors.textSecondary)

                if !viewModel.runningApps.isEmpty {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.Colors.warning)
                        Text("Uruchomione: \(viewModel.runningApps.map(\.name).joined(separator: ", ")). Zamknij je przed deinstalacją.")
                            .foregroundStyle(Theme.Colors.textPrimary)
                        Spacer()
                        Button("Zamknij aplikacje") { viewModel.terminateRunningApps() }
                            .buttonStyle(.secondary)
                    }
                    .card(elevated: true, hoverGlow: false, padding: Theme.Spacing.m)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                        ForEach(viewModel.plan) { entry in
                            planEntry(entry)
                        }
                    }
                }

                HStack {
                    Text("Łącznie: \(viewModel.planTotalSize.formattedBytes)")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Spacer()
                    Button("Anuluj") {
                        viewModel.dismissPlan()
                        dismiss()
                    }
                    .buttonStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                    Button {
                        Task { await viewModel.confirmUninstall() }
                    } label: {
                        if viewModel.isUninstalling {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("Odinstaluj")
                        }
                    }
                    .buttonStyle(.accent)
                    .disabled(!viewModel.runningApps.isEmpty || viewModel.isUninstalling)
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(Theme.Spacing.xl)
        .frame(width: 680, height: 560)
        .background(AuroraBackground(radius: 560))
        .preferredColorScheme(.dark)
    }

    private func planEntry(_ entry: UninstallerViewModel.PlanEntry) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(spacing: Theme.Spacing.m) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: entry.app.url.path))
                    .resizable()
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading) {
                    Text(entry.app.name).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                    Text(entry.app.url.path).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                Text(entry.selectedSize.formattedBytes)
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(Theme.Colors.textPrimary)
            }
            if entry.leftovers.isEmpty {
                Text("Nie znaleziono pozostałości.")
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            } else {
                ForEach(entry.leftovers) { leftover in
                    HStack {
                        Toggle(isOn: Binding(
                            get: { leftover.isSelected },
                            set: { viewModel.setLeftover(leftover.id, in: entry.id, selected: $0) }
                        )) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(leftover.url.lastPathComponent)
                                    .foregroundStyle(Theme.Colors.textPrimary)
                                    .lineLimit(1).truncationMode(.middle)
                                Text("~/\(leftover.location)")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.Colors.textSecondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                        Spacer()
                        Text(leftover.size.formattedBytes)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .padding(.leading, 40)
                    .help(leftover.url.path)
                }
            }
        }
        .card(hoverGlow: false)
    }
}
