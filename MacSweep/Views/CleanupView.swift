import AppKit
import SwiftUI

/// Szczegółowy widok kategorii ze Smart Scan, posortowany po rozmiarze.
struct CleanupView: View {
    @Environment(AppState.self) private var appState
    @State private var selectedKind: CleanupCategoryKind?
    @State private var sortOrder = [KeyPathComparator(\CleanupItem.size, order: .reverse)]

    private var viewModel: SmartScanViewModel { appState.smartScan }

    private var sortedCategories: [CleanupCategory] {
        viewModel.categories.sorted { $0.totalSize > $1.totalSize }
    }

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                ScreenHeader("Czyszczenie", subtitle: "Szczegóły wszystkich kategorii z ostatniego skanu.") {
                    Button {
                        viewModel.startScan()
                    } label: {
                        Label(viewModel.hasResults ? "Skanuj ponownie" : "Skanuj", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.secondary)
                    .disabled(viewModel.isBusy)
                }

                content
            }
        }
        .onChange(of: viewModel.categories.map(\.kind)) { _, kinds in
            if let selectedKind, kinds.contains(selectedKind) { return }
            selectedKind = sortedCategories.first?.kind
        }
        .onAppear {
            if selectedKind == nil { selectedKind = sortedCategories.first?.kind }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.phase {
        case .scanning, .cleaning:
            ProgressStageView(
                title: viewModel.phase == .scanning ? "Skanowanie systemu…" : "Czyszczenie…",
                message: viewModel.statusMessage,
                progress: viewModel.progress
            )
        case .finished where !viewModel.hasResults, .idle:
            EmptyStateView(
                symbol: "magnifyingglass",
                title: "Brak wyników skanu",
                message: "Uruchom skanowanie, żeby zobaczyć, co można bezpiecznie usunąć."
            )
        default:
            if viewModel.hasResults {
                HStack(alignment: .top, spacing: Theme.Spacing.l) {
                    categoryList
                        .frame(width: 280)
                    itemTable
                }
                footer
            } else {
                EmptyStateView(symbol: "checkmark.seal", title: "Wszystko czyste", message: "Nie znaleziono niczego do usunięcia.")
            }
        }
    }

    private var categoryList: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.s) {
                ForEach(sortedCategories) { category in
                    let isSelected = selectedKind == category.kind
                    HStack(spacing: Theme.Spacing.m) {
                        TriStateCheckbox(state: category.selectionState, label: Text(category.kind.title)) {
                            viewModel.toggleCategory(category.kind)
                        }
                        Image(systemName: category.kind.symbol)
                            .foregroundStyle(Theme.accentGradient)
                            .frame(width: 20)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(category.kind.title)
                                .foregroundStyle(Theme.Colors.textPrimary)
                            Text("\(category.selectedSize.formattedBytes) z \(category.totalSize.formattedBytes)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Theme.Colors.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(Theme.Spacing.m)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.Radius.small)
                            .fill(isSelected ? Theme.Colors.elevated : Theme.Colors.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.Radius.small)
                            .strokeBorder(isSelected ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Theme.Colors.border))
                    )
                    .contentShape(Rectangle())
                    .onTapGesture { selectedKind = category.kind }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
                }
            }
        }
    }

    @ViewBuilder
    private var itemTable: some View {
        if let kind = selectedKind, let category = viewModel.categories.first(where: { $0.kind == kind }) {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                Text(category.kind.summary)
                    .font(.callout)
                    .foregroundStyle(Theme.Colors.textSecondary)
                Table(category.items.sorted(using: sortOrder), sortOrder: $sortOrder) {
                    TableColumn("") { item in
                        Toggle("", isOn: Binding(
                            get: { item.isSelected },
                            set: { viewModel.setItem(item.id, in: kind, selected: $0) }
                        ))
                        .toggleStyle(.checkbox)
                        .labelsHidden()
                        .accessibilityLabel(Text(item.name))
                    }
                    .width(24)
                    TableColumn("Nazwa", value: \.name) { item in
                        HStack(spacing: Theme.Spacing.s) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                                .resizable()
                                .frame(width: 16, height: 16)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(item.name).lineLimit(1).truncationMode(.middle)
                                if let note = item.note {
                                    Text(note).font(.caption2).foregroundStyle(Theme.Colors.warning).lineLimit(1)
                                }
                            }
                        }
                        .help(item.url.path)
                        .contextMenu {
                            Button("Pokaż w Finderze") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
                        }
                    }
                    TableColumn("Data", value: \.sortDate) { item in
                        Text(item.date?.formatted(date: .abbreviated, time: .omitted) ?? "—")
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .width(110)
                    TableColumn("Rozmiar", value: \.size) { item in
                        Text(item.size.formattedBytes)
                            .monospacedDigit()
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .width(100)
                }
                .scrollContentBackground(.hidden)
                .background(Theme.Colors.surface)
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(Theme.Colors.border))
            }
        } else {
            EmptyStateView(symbol: "sidebar.left", title: "Wybierz kategorię", message: "Kliknij kategorię po lewej, żeby zobaczyć jej zawartość.")
        }
    }

    private var footer: some View {
        HStack {
            Text("Zaznaczono \(viewModel.selectedCount) elementów · \(viewModel.selectedSize.formattedBytes)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(Theme.Colors.textPrimary)
            Spacer()
            Button {
                viewModel.showSummary()
                appState.selection = .smartScan
            } label: {
                Label("Przejdź do podsumowania", systemImage: "arrow.right.circle")
            }
            .buttonStyle(.accent)
            .disabled(viewModel.selectedCount == 0)
            .accessibilityHint(Text("Otwiera podsumowanie Smart Scan z przyciskiem czyszczenia"))
        }
        .card(elevated: true, hoverGlow: false)
    }
}

extension CleanupItem {
    /// Klucz sortowania po dacie (elementy bez daty na końcu).
    var sortDate: Date { date ?? .distantPast }
}
