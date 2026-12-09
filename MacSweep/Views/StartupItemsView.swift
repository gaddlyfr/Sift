import AppKit
import SwiftUI

struct StartupItemsView: View {
    @Environment(AppState.self) private var appState
    @State private var showInfo = false

    private var viewModel: StartupItemsViewModel { appState.startupItems }

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                ScreenHeader("Elementy startowe", subtitle: "Programy uruchamiane automatycznie przy logowaniu i starcie systemu.") {
                    HStack(spacing: Theme.Spacing.s) {
                        Button {
                            showInfo.toggle()
                        } label: {
                            Image(systemName: "questionmark.circle")
                        }
                        .buttonStyle(.secondary)
                        .accessibilityLabel(Text("Co to są agenci i demony?"))
                        .popover(isPresented: $showInfo, arrowEdge: .bottom) { infoPopover }

                        Button {
                            Task { await viewModel.load() }
                        } label: {
                            Label("Odśwież", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.secondary)
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                        loginItemsCard
                        ForEach(LaunchItem.Scope.allCases, id: \.self) { scope in
                            scopeSection(scope)
                        }
                    }
                    .padding(.bottom, Theme.Spacing.l)
                }
            }
        }
        .task { await viewModel.load() }
        .alert(
            "Nie udało się zmienić elementu",
            isPresented: Binding(get: { viewModel.errorMessage != nil }, set: { if !$0 { viewModel.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    private var loginItemsCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Label("Elementy logowania", systemImage: "person.crop.circle.badge.checkmark")
                .font(.headline)
                .foregroundStyle(Theme.Colors.textPrimary)
            Text("Aplikacje dodane jako elementy logowania (SMAppService) są zarządzane przez system. Każda aplikacja może sterować tylko własnym wpisem — pozostałe zmienisz w Ustawieniach systemowych.")
                .font(.callout)
                .foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Toggle("Uruchamiaj MacSweep po zalogowaniu", isOn: Binding(
                    get: { viewModel.launchAtLogin },
                    set: { viewModel.setLaunchAtLogin($0) }
                ))
                .toggleStyle(.switch)
                .tint(Theme.Colors.accentStart)
                Spacer()
                Button("Otwórz Elementy logowania") { LoginItemsService.openLoginItemsSettings() }
                    .buttonStyle(.secondary)
            }
        }
        .card(hoverGlow: false)
    }

    private func scopeSection(_ scope: LaunchItem.Scope) -> some View {
        let items = viewModel.items(in: scope)
        return VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(scope.title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text("\(items.count)")
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(Theme.Colors.textSecondary)
                if !scopeIsEditable(scope) {
                    Label("Tylko odczyt", systemImage: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            Text(scope.explanation)
                .font(.caption)
                .foregroundStyle(Theme.Colors.textSecondary)

            if items.isEmpty {
                Text(viewModel.isLoading ? "Wczytywanie…" : "Brak elementów.")
                    .font(.callout)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .padding(.vertical, Theme.Spacing.s)
            } else {
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        LaunchItemRow(
                            item: item,
                            isBusy: viewModel.busyItemIDs.contains(item.id)
                        ) { enabled in
                            Task { await viewModel.setEnabled(enabled, for: item) }
                        }
                        if item.id != items.last?.id {
                            Divider().overlay(Theme.Colors.border)
                        }
                    }
                }
                .card(hoverGlow: false, padding: Theme.Spacing.s)
            }
        }
    }

    private func scopeIsEditable(_ scope: LaunchItem.Scope) -> Bool {
        scope == .userAgent
    }

    private var infoPopover: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Text("Co to jest?").font(.headline)
            Text("**Agenci** (LaunchAgents) to programy pomocnicze uruchamiane po zalogowaniu — np. aktualizatory, synchronizacja, ikony w pasku menu.")
            Text("**Demony** (LaunchDaemons) działają w tle niezależnie od zalogowanego użytkownika, z uprawnieniami systemu.")
            Text("Wyłączenie agenta użytkownika zatrzymuje go teraz (`launchctl bootout`) i zapobiega uruchamianiu przy kolejnym logowaniu. Możesz go w każdej chwili włączyć ponownie — plik nie jest usuwany.")
        }
        .font(.callout)
        .foregroundStyle(Theme.Colors.textPrimary)
        .padding(Theme.Spacing.l)
        .frame(width: 380)
    }
}

struct LaunchItemRow: View {
    let item: LaunchItem
    let isBusy: Bool
    let onToggle: (Bool) -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            Image(systemName: item.scope == .globalDaemon ? "gearshape.2" : "person.badge.clock")
                .foregroundStyle(Theme.accentGradient)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: Theme.Spacing.s) {
                    Text(item.ownerAppName ?? item.label)
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.Colors.textPrimary)
                    if item.isLoaded {
                        Text("Działa")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.Colors.success.opacity(0.18)))
                            .foregroundStyle(Theme.Colors.success)
                    }
                    if item.runAtLoad || item.keepAlive {
                        Text(item.keepAlive ? "Zawsze aktywny" : "Przy starcie")
                            .font(.caption2)
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                }
                if item.ownerAppName != nil {
                    Text(item.label).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                }
                Text(item.executablePath ?? "")
                    .font(.caption2)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            RevealInFinderButton(url: item.url)
            if isBusy {
                ProgressView().controlSize(.small)
            }
            Toggle("", isOn: Binding(get: { item.isEnabled }, set: onToggle))
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(Theme.Colors.accentStart)
                .disabled(!item.isEditable || isBusy)
                .accessibilityLabel(Text("Włącz \(item.ownerAppName ?? item.label)"))
        }
        .padding(Theme.Spacing.s)
        .help(item.url.path)
    }
}
