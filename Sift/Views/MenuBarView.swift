import AppKit
import SwiftUI

/// Okienko w pasku menu: wolne miejsce, RAM, procesor i szybkie czyszczenie.
struct MenuBarView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow

    private var service: BackgroundService { appState.background }

    var body: some View {
        let snapshot = service.snapshot
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            HStack {
                Image(systemName: "sparkles").foregroundStyle(Theme.accentGradient)
                Text("Sift").font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                Spacer()
                Text("CPU \(snapshot.cpuUsage, format: .percent.precision(.fractionLength(0)))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.Colors.textSecondary)
            }

            UpdateBanner(checker: appState.updates)
            meter(title: "Dysk", symbol: "internaldrive",
                  value: String(localized: "\(snapshot.diskAvailable.formattedBytes) wolne"),
                  fraction: snapshot.diskFraction,
                  tint: BackgroundService.isLowSpace(available: snapshot.diskAvailable, thresholdGB: max(appState.settings.settings.lowSpaceWarningGB, 1))
                      ? Theme.Colors.error : nil)
            meter(title: "Pamięć RAM", symbol: "memorychip",
                  value: "\(Int64(snapshot.memoryUsed).formattedBytes) / \(Int64(snapshot.memoryTotal).formattedBytes)",
                  fraction: snapshot.memoryFraction,
                  tint: snapshot.memoryPressure == .normal ? nil : Theme.Colors.warning)

            Button {
                Task { await service.quickClean() }
            } label: {
                HStack {
                    if service.isQuickCleaning {
                        ProgressView().controlSize(.small)
                        Text("Czyszczenie…")
                    } else {
                        Image(systemName: "bolt.fill")
                        Text("Szybkie czyszczenie")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.accent)
            .disabled(service.isQuickCleaning)
            .help(Text("Cache, logi, pliki tymczasowe i cache narzędzi — do Kosza, bez pytania"))

            if let report = service.lastQuickClean {
                Label(report.freedBytes > 0 ? "Zwolniono \(report.freedBytes.formattedBytes)" : "Nic do sprzątnięcia",
                      systemImage: "checkmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(Theme.Colors.success)
            }

            Divider().overlay(Theme.Colors.border)

            HStack {
                Button("Otwórz Sift") { openMain(nil) }
                Spacer()
                Button("Smart Scan") { openMain(.smartScan) }
                Spacer()
                Button("Zakończ") { NSApp.terminate(nil) }
            }
            .buttonStyle(.plain)
            .font(.callout)
            .foregroundStyle(Theme.Colors.textSecondary)
        }
        .padding(Theme.Spacing.l)
        .frame(width: 300)
        .background(Theme.Colors.surface)
    }

    private func meter(title: LocalizedStringKey, symbol: String, value: String, fraction: Double, tint: Color?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(title, systemImage: symbol).foregroundStyle(Theme.Colors.textPrimary)
                Spacer()
                Text(value).font(.callout.monospacedDigit()).foregroundStyle(Theme.Colors.textSecondary)
            }
            .font(.callout)
            UsageBar(fraction: fraction, tint: tint)
        }
    }

    private func openMain(_ section: SidebarSection?) {
        if let section { appState.selection = section }
        openWindow(id: SiftApp.mainWindowID)
        NSApp.activate(ignoringOtherApps: true)
        if section == .smartScan { appState.smartScan.startScan() }
    }
}

/// Etykieta w pasku menu: ikona + opcjonalnie wolne miejsce.
struct MenuBarLabel: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        if appState.settings.settings.menuBarShowsFreeSpace, appState.background.freeSpace > 0 {
            Text("✦ \(Self.compact(appState.background.freeSpace))")
        } else {
            Image(systemName: "sparkles")
        }
    }

    /// „123 GB” bez miejsc po przecinku — krótko, do paska menu.
    static func compact(_ bytes: Int64) -> String {
        let value = Double(bytes) / (bytes >= 1_000_000_000 ? 1e9 : 1e6)
        return "\(Int(value.rounded(.down))) " + (bytes >= 1_000_000_000 ? "GB" : "MB")
    }
}
