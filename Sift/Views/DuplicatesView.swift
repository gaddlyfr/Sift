import AppKit
import SwiftUI

struct DuplicatesView: View {
    @Environment(AppState.self) private var appState
    @State private var previewURL: URL?
    @State private var confirmTrash = false

    private var viewModel: DuplicatesViewModel { appState.duplicates }

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                ScreenHeader("Duplikaty", subtitle: "Identyczne pliki (porównanie zawartości) w \((viewModel.root.path as NSString).abbreviatingWithTildeInPath).") {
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
                    scanningView
                } else if !viewModel.hasScanned {
                    VStack(spacing: Theme.Spacing.l) {
                        EmptyStateView(symbol: "square.on.square", title: "Znajdź duplikaty",
                                       message: "Sift porówna zawartość plików (SHA-256), więc znajdzie kopie nawet o innych nazwach. Jedna kopia z każdej grupy zawsze zostaje.")
                            .frame(maxHeight: 260)
                        Button("Skanuj") { viewModel.scan() }.buttonStyle(.accent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.groups.isEmpty {
                    EmptyStateView(symbol: "checkmark.seal", title: "Brak duplikatów",
                                   message: "Nie znaleziono identycznych plików powyżej \(viewModel.minimumSizeText).")
                } else {
                    groupList
                    footer
                }
            }
        }
        .quickLookPreview($previewURL)
        .alert("Przenieść duplikaty do Kosza?", isPresented: $confirmTrash) {
            Button("Przenieś do Kosza", role: .destructive) { Task { await viewModel.moveSelectedToTrash() } }
            Button("Anuluj", role: .cancel) {}
        } message: {
            Text("Pliki do przeniesienia do Kosza: \(viewModel.selection.count) (\(viewModel.selectedSize.formattedBytes)). W każdej grupie zostanie co najmniej jedna kopia.")
        }
    }

    private var scanningView: some View {
        VStack(spacing: Theme.Spacing.m) {
            if viewModel.progress.stage == .hashing, viewModel.progress.total > 0 {
                ProgressView(value: Double(viewModel.progress.count), total: Double(viewModel.progress.total))
                    .frame(width: 320)
                Text("Porównywanie zawartości: \(viewModel.progress.count) z \(viewModel.progress.total)")
                    .monospacedDigit()
                    .foregroundStyle(Theme.Colors.textSecondary)
            } else {
                ProgressView().controlSize(.large)
                Text("Przeskanowano \(viewModel.progress.count) plików…")
                    .monospacedDigit()
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var groupList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.Spacing.m) {
                HStack {
                    Text("\(viewModel.groups.count) grup · do odzyskania \(viewModel.wastedBytes.formattedBytes)")
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Spacer()
                    Button("Zaznacz automatycznie") { viewModel.autoSelect() }
                        .buttonStyle(.secondary)
                    Button("Odznacz wszystko") { viewModel.selection = [] }
                        .buttonStyle(.secondary)
                }
                ForEach(viewModel.groups) { group in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: group.files[0].url.path))
                                .resizable().frame(width: 22, height: 22)
                            Text(group.files[0].url.lastPathComponent)
                                .font(.headline)
                                .foregroundStyle(Theme.Colors.textPrimary)
                                .lineLimit(1)
                            Text("\(group.files.count) × \(group.size.formattedBytes)")
                                .font(.callout.monospacedDigit())
                                .foregroundStyle(Theme.Colors.textSecondary)
                            Spacer()
                            Button {
                                previewURL = group.files[0].url
                            } label: { Image(systemName: "eye") }
                                .buttonStyle(.plain)
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .help(Text("Szybki podgląd"))
                        }
                        .padding(.bottom, 4)
                        ForEach(group.files) { file in
                            duplicateRow(file, group: group)
                        }
                    }
                    .card(hoverGlow: false, padding: Theme.Spacing.m)
                }
            }
            .padding(.bottom, Theme.Spacing.l)
        }
    }

    private func duplicateRow(_ file: DuplicateFile, group: DuplicateGroup) -> some View {
        let selected = viewModel.selection.contains(file.id)
        return HStack(spacing: Theme.Spacing.m) {
            Toggle("", isOn: Binding(get: { selected }, set: { _ in viewModel.toggle(file, in: group) }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .accessibilityLabel(Text("Usuń \(file.url.lastPathComponent)"))
            VStack(alignment: .leading, spacing: 1) {
                Text((file.url.path as NSString).abbreviatingWithTildeInPath)
                    .font(.callout)
                    .foregroundStyle(selected ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                    .strikethrough(selected)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let modified = file.modified {
                    Text(modified.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            Spacer()
            if !selected {
                Text("zostaje")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.Colors.success)
            }
            RevealInFinderButton(url: file.url)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .contextMenu {
            Button("Zostaw tylko tę kopię") { viewModel.keepOnly(file, in: group) }
            Button("Szybki podgląd") { previewURL = file.url }
            Button("Pokaż w Finderze") { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
        }
    }

    private var footer: some View {
        HStack {
            Text("Zaznaczono \(viewModel.selection.count) · \(viewModel.selectedSize.formattedBytes)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(Theme.Colors.textPrimary)
            if let report = viewModel.lastReport {
                Text(report.failures.isEmpty
                     ? "Przeniesiono \(report.removedCount) plików do Kosza."
                     : "Przeniesiono \(report.removedCount), pominięto \(report.failures.count).")
                    .font(.callout)
                    .foregroundStyle(report.failures.isEmpty ? Theme.Colors.success : Theme.Colors.warning)
            }
            Spacer()
            Button {
                confirmTrash = true
            } label: {
                Label("Przenieś do Kosza", systemImage: "trash")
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

extension DuplicatesViewModel {
    var minimumSizeText: String { (Int64(1_000_000) * Int64(max(1, minimumSizeMB))).formattedBytes }
}
