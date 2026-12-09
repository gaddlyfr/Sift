import AppKit
import QuickLook
import SwiftUI

struct LargeFilesView: View {
    @Environment(AppState.self) private var appState
    @State private var previewURL: URL?
    @State private var confirmTrash = false
    @State private var collapsed: Set<LargeFile.Kind> = []

    private var viewModel: LargeFilesViewModel { appState.largeFiles }

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                ScreenHeader("Duże pliki", subtitle: "Pliki większe niż \(viewModel.thresholdBytes.formattedBytes) w katalogu domowym (bez ~/Library).") {
                    Button {
                        viewModel.isScanning ? viewModel.cancel() : viewModel.scan()
                    } label: {
                        Label(viewModel.isScanning ? "Zatrzymaj" : (viewModel.hasScanned ? "Skanuj ponownie" : "Skanuj"),
                              systemImage: viewModel.isScanning ? "stop.circle" : "magnifyingglass")
                    }
                    .buttonStyle(.secondary)
                }

                if viewModel.isScanning {
                    VStack(spacing: Theme.Spacing.m) {
                        ProgressView()
                            .controlSize(.large)
                        Text("Przeskanowano \(viewModel.scannedCount) plików…")
                            .monospacedDigit()
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !viewModel.hasScanned {
                    VStack(spacing: Theme.Spacing.l) {
                        EmptyStateView(
                            symbol: "doc.on.doc",
                            title: "Znajdź duże pliki",
                            message: "Przeskanuj katalog domowy, aby znaleźć wideo, archiwa i obrazy dysków zajmujące najwięcej miejsca."
                        )
                        .frame(maxHeight: 260)
                        Button("Skanuj") { viewModel.scan() }
                            .buttonStyle(.accent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if viewModel.files.isEmpty {
                    EmptyStateView(symbol: "checkmark.seal", title: "Brak dużych plików", message: "Nie znaleziono plików powyżej progu. Próg możesz zmienić w Ustawieniach.")
                } else {
                    fileList
                    footer
                }
            }
        }
        .quickLookPreview($previewURL)
        .alert("Przenieść do Kosza?", isPresented: $confirmTrash) {
            Button("Przenieś do Kosza", role: .destructive) {
                Task { await viewModel.moveSelectedToTrash() }
            }
            Button("Anuluj", role: .cancel) {}
        } message: {
            Text("Pliki do przeniesienia do Kosza: \(viewModel.selection.count) (\(viewModel.selectedSize.formattedBytes)). Możesz je stamtąd przywrócić.")
        }
    }

    private var fileList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.Spacing.l, pinnedViews: []) {
                ForEach(LargeFile.Kind.allCases, id: \.self) { kind in
                    let files = viewModel.files(of: kind)
                    if !files.isEmpty {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            Button {
                                withAnimation(Theme.spring) {
                                    if collapsed.contains(kind) { collapsed.remove(kind) } else { collapsed.insert(kind) }
                                }
                            } label: {
                                HStack {
                                    Image(systemName: "chevron.right")
                                        .rotationEffect(.degrees(collapsed.contains(kind) ? 0 : 90))
                                        .foregroundStyle(Theme.Colors.textSecondary)
                                    Label(kind.title, systemImage: kind.symbol)
                                        .font(.title3.weight(.semibold))
                                        .foregroundStyle(Theme.Colors.textPrimary)
                                    Text("\(files.count) · \(files.reduce(0) { $0 + $1.size }.formattedBytes)")
                                        .font(.callout.monospacedDigit())
                                        .foregroundStyle(Theme.Colors.textSecondary)
                                    Spacer()
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if !collapsed.contains(kind) {
                                VStack(spacing: 0) {
                                    ForEach(files) { file in
                                        LargeFileRow(
                                            file: file,
                                            isSelected: viewModel.selection.contains(file.id),
                                            onToggle: { viewModel.toggle(file) },
                                            onPreview: { previewURL = file.url }
                                        )
                                    }
                                }
                                .card(hoverGlow: false, padding: Theme.Spacing.s)
                            }
                        }
                    }
                }
            }
            .padding(.bottom, Theme.Spacing.l)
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
}

struct LargeFileRow: View {
    let file: LargeFile
    let isSelected: Bool
    let onToggle: () -> Void
    let onPreview: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            Toggle("", isOn: Binding(get: { isSelected }, set: { _ in onToggle() }))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .accessibilityLabel(Text("Zaznacz \(file.url.lastPathComponent)"))
            Image(nsImage: NSWorkspace.shared.icon(forFile: file.url.path))
                .resizable()
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(file.url.lastPathComponent)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(displayPath)
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            if let modified = file.modified {
                Text(modified.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            Button(action: onPreview) {
                Image(systemName: "eye")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.Colors.textSecondary)
            .help(Text("Szybki podgląd"))
            .accessibilityLabel(Text("Szybki podgląd"))
            RevealInFinderButton(url: file.url)
            Text(file.size.formattedBytes)
                .font(.callout.weight(.medium).monospacedDigit())
                .foregroundStyle(Theme.Colors.textPrimary)
                .frame(width: 90, alignment: .trailing)
        }
        .padding(.horizontal, Theme.Spacing.s)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(isHovered || isSelected ? Theme.Colors.elevated : .clear))
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onPreview)
        .onTapGesture(perform: onToggle)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Szybki podgląd", action: onPreview)
            Button("Pokaż w Finderze") { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
        }
    }

    private var displayPath: String {
        (file.url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
    }
}
