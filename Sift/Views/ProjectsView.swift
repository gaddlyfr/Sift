import AppKit
import SwiftUI

struct ProjectsView: View {
    @Environment(AppState.self) private var appState
    @State private var confirmTrash = false

    private var viewModel: ProjectsViewModel { appState.projects }

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                ScreenHeader("Projekty", subtitle: "Foldery node_modules, venv, build i podobne — można je odtworzyć jednym poleceniem.") {
                    HStack {
                        Button {
                            pickFolder()
                        } label: {
                            Label("Folder…", systemImage: "folder")
                        }
                        .buttonStyle(.secondary)
                        .disabled(viewModel.isScanning)
                        Button {
                            viewModel.isScanning ? viewModel.cancel() : viewModel.scan()
                        } label: {
                            Label(viewModel.isScanning ? "Zatrzymaj" : (viewModel.hasScanned ? "Skanuj ponownie" : "Skanuj"),
                                  systemImage: viewModel.isScanning ? "stop.circle" : "magnifyingglass")
                        }
                        .buttonStyle(.secondary)
                    }
                }

                if viewModel.isScanning {
                    VStack(spacing: Theme.Spacing.m) {
                        ProgressView().controlSize(.large)
                        Text("Przeszukano \(viewModel.visitedCount) folderów…")
                            .monospacedDigit()
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !viewModel.hasScanned {
                    VStack(spacing: Theme.Spacing.l) {
                        EmptyStateView(symbol: "folder.badge.gearshape", title: "Odchudź stare projekty",
                                       message: "Sift znajdzie zależności i wyniki budowania (npm, Python, Gradle, Swift, Rust, Maven, CocoaPods, .NET). Automatycznie zaznaczy te z projektów nieruszanych od \(viewModel.ageDays) dni.")
                            .frame(maxHeight: 260)
                        Button("Skanuj") { viewModel.scan() }.buttonStyle(.accent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.artifacts.isEmpty {
                    EmptyStateView(symbol: "checkmark.seal", title: "Nic do odchudzenia",
                                   message: "Nie znaleziono folderów zależności ani wyników budowania.")
                } else {
                    list
                    footer
                }
            }
        }
        .alert("Usunąć zaznaczone foldery?", isPresented: $confirmTrash) {
            Button(appState.settings.settings.deletionMode == .trash ? "Przenieś do Kosza" : "Usuń trwale", role: .destructive) {
                Task { await viewModel.moveSelectedToTrash() }
            }
            Button("Anuluj", role: .cancel) {}
        } message: {
            Text("Folderów: \(viewModel.selection.count) (\(viewModel.selectedSize.formattedBytes)). Kod projektów zostaje — usuwane są tylko rzeczy do odtworzenia.")
        }
    }

    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.Spacing.m) {
                HStack {
                    Text("\(viewModel.projects.count) projektów · \(viewModel.totalSize.formattedBytes)")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Spacer()
                    Button("Zaznacz stare (> \(viewModel.ageDays) dni)") { viewModel.selectStale() }
                        .buttonStyle(.secondary)
                    Button("Odznacz wszystko") { viewModel.selection = [] }
                        .buttonStyle(.secondary)
                }
                ForEach(viewModel.projects, id: \.project) { project in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: "folder.fill").foregroundStyle(Theme.accentGradient)
                            Text(project.project.lastPathComponent)
                                .font(.headline)
                                .foregroundStyle(Theme.Colors.textPrimary)
                            Text((project.project.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
                                .font(.caption)
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            if let activity = project.items.first?.lastActivity {
                                Text("zmieniany \(activity, format: .relative(presentation: .named))")
                                    .font(.caption)
                                    .foregroundStyle(viewModel.isStale(project.items[0]) ? Theme.Colors.warning : Theme.Colors.textSecondary)
                            }
                        }
                        ForEach(project.items) { artifact in
                            row(artifact)
                        }
                    }
                    .card(hoverGlow: false, padding: Theme.Spacing.m)
                }
            }
            .padding(.bottom, Theme.Spacing.l)
        }
    }

    private func row(_ artifact: ProjectArtifact) -> some View {
        HStack(spacing: Theme.Spacing.m) {
            Toggle("", isOn: Binding(get: { viewModel.selection.contains(artifact.id) }, set: { _ in viewModel.toggle(artifact) }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .accessibilityLabel(Text("Zaznacz \(artifact.url.lastPathComponent)"))
            Image(systemName: artifact.kind.symbol)
                .foregroundStyle(Theme.Colors.textSecondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(artifact.kind.title).foregroundStyle(Theme.Colors.textPrimary)
                Text("\(artifact.url.lastPathComponent) · odtworzysz: \(artifact.kind.restoreHint)")
                    .font(.caption.monospaced())
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            Spacer()
            RevealInFinderButton(url: artifact.url)
            Text(artifact.size.formattedBytes)
                .font(.callout.weight(.medium).monospacedDigit())
                .foregroundStyle(Theme.Colors.textPrimary)
                .frame(width: 90, alignment: .trailing)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture { viewModel.toggle(artifact) }
    }

    private var footer: some View {
        HStack {
            Text("Zaznaczono \(viewModel.selection.count) · \(viewModel.selectedSize.formattedBytes)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(Theme.Colors.textPrimary)
            if let report = viewModel.lastReport {
                Text("Zwolniono \(report.freedBytes.formattedBytes)")
                    .font(.callout)
                    .foregroundStyle(report.failures.isEmpty ? Theme.Colors.success : Theme.Colors.warning)
            }
            Spacer()
            Button {
                confirmTrash = true
            } label: {
                Label("Usuń zaznaczone", systemImage: "trash")
            }
            .buttonStyle(.accent)
            .disabled(viewModel.selection.isEmpty)
        }
        .card(elevated: true, hoverGlow: false)
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = String(localized: "Wybierz")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        viewModel.root = url
        viewModel.scan()
    }
}
