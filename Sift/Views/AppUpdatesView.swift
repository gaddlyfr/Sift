import AppKit
import SwiftUI

@Observable
@MainActor
final class AppUpdatesViewModel {
    private(set) var updates: [AppUpdate] = []
    private(set) var isChecking = false
    private(set) var upgrading: Set<String> = []
    private(set) var lastChecked: Date?
    var message: String?

    private let checker = AppUpdateChecker()

    var brewUpdates: [AppUpdate] { updates.filter { $0.source == .homebrewCask || $0.source == .homebrewFormula } }

    func check() async {
        isChecking = true
        updates = await checker.check()
        lastChecked = Date()
        isChecking = false
    }

    func upgrade(_ items: [AppUpdate]) async {
        upgrading.formUnion(items.map(\.id))
        let output = await AppUpdateChecker.upgrade(items)
        upgrading.subtract(items.map(\.id))
        if output?.succeeded == true {
            message = String(localized: "Zaktualizowano przez Homebrew.")
            updates.removeAll { item in items.contains { $0.id == item.id } }
        } else {
            let detail = output?.stderr.split(separator: "\n").last.map(String.init) ?? ""
            message = String(localized: "Homebrew zgłosił błąd. \(detail)")
        }
    }
}

struct AppUpdatesView: View {
    @Environment(AppState.self) private var appState
    private var viewModel: AppUpdatesViewModel { appState.appUpdates }

    var body: some View {
        @Bindable var store = appState.settings
        ScreenContainer {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                ScreenHeader("Aktualizacje aplikacji", subtitle: "Nowsze wersje programów: Sparkle, Homebrew i GitHub.") {
                    if store.settings.appUpdatesEnabled {
                        HStack {
                            if let checked = viewModel.lastChecked {
                                Text("Sprawdzono \(checked, format: .relative(presentation: .named))")
                                    .font(.caption)
                                    .foregroundStyle(Theme.Colors.textSecondary)
                            }
                            Button {
                                Task { await viewModel.check() }
                            } label: {
                                Label("Sprawdź", systemImage: "arrow.clockwise")
                            }
                            .buttonStyle(.secondary)
                            .disabled(viewModel.isChecking)
                        }
                    }
                }

                if !store.settings.appUpdatesEnabled {
                    VStack(spacing: Theme.Spacing.l) {
                        EmptyStateView(symbol: "arrow.down.app", title: "Sprawdzanie aktualizacji jest wyłączone",
                                       message: "Sift domyślnie nie łączy się z internetem. Po włączeniu pobierze tylko informacje o wersjach: kanały Sparkle aplikacji, listę Homebrew i wydania z GitHuba. Nic nie jest wysyłane.")
                            .frame(maxHeight: 280)
                        Button("Włącz i sprawdź") {
                            store.settings.appUpdatesEnabled = true
                            Task { await viewModel.check() }
                        }
                        .buttonStyle(.accent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.isChecking {
                    VStack(spacing: Theme.Spacing.m) {
                        ProgressView().controlSize(.large)
                        Text("Sprawdzanie aplikacji…").foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.lastChecked == nil {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                        .task { await viewModel.check() }
                } else if viewModel.updates.isEmpty {
                    EmptyStateView(symbol: "checkmark.seal", title: "Wszystko aktualne", message: "Nie znaleziono nowszych wersji.")
                } else {
                    list
                }
            }
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            HStack {
                Text("Dostępne aktualizacje: \(viewModel.updates.count)")
                    .font(.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                if let message = viewModel.message {
                    Text(message).font(.callout).foregroundStyle(Theme.Colors.textSecondary).lineLimit(1)
                }
                Spacer()
                if !viewModel.brewUpdates.isEmpty {
                    Button("Aktualizuj wszystko z Homebrew") { Task { await viewModel.upgrade(viewModel.brewUpdates) } }
                        .buttonStyle(.accent)
                        .disabled(!viewModel.upgrading.isEmpty)
                }
            }
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(viewModel.updates) { update in
                        row(update)
                    }
                }
            }
            .card(hoverGlow: false, padding: Theme.Spacing.s)
        }
    }

    private func row(_ update: AppUpdate) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            Group {
                if let url = update.appURL {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
                } else {
                    Image(systemName: update.source == .homebrewFormula ? "terminal" : "shippingbox")
                        .resizable().scaledToFit().padding(4)
                        .foregroundStyle(Theme.accentGradient)
                }
            }
            .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(update.name).foregroundStyle(Theme.Colors.textPrimary)
                Text(update.source.title).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            }
            Spacer()
            Text("\(update.installed) → \(update.available)")
                .font(.callout.monospacedDigit())
                .foregroundStyle(Theme.Colors.textPrimary)
            actionButton(update)
                .frame(width: 120, alignment: .trailing)
        }
        .padding(.horizontal, Theme.Spacing.s)
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private func actionButton(_ update: AppUpdate) -> some View {
        switch update.source {
        case .homebrewCask, .homebrewFormula:
            if viewModel.upgrading.contains(update.id) {
                ProgressView().controlSize(.small)
            } else {
                Button("Aktualizuj") { Task { await viewModel.upgrade([update]) } }
                    .buttonStyle(.secondary)
                    .disabled(!viewModel.upgrading.isEmpty)
            }
        case .sparkle:
            Button("Otwórz") {
                if let url = update.appURL { NSWorkspace.shared.open(url) }
            }
            .buttonStyle(.secondary)
            .help(Text("Aplikacja sama zaproponuje aktualizację po uruchomieniu"))
        case .github:
            Button("Pobierz") {
                if let link = update.link { NSWorkspace.shared.open(link) }
            }
            .buttonStyle(.secondary)
        }
    }
}
