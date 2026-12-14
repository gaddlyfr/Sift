import SwiftUI

struct SmartScanView: View {
    @Environment(AppState.self) private var appState
    @State private var confirmPermanent = false

    private var viewModel: SmartScanViewModel { appState.smartScan }

    var body: some View {
        Group {
            switch viewModel.phase {
            case .idle:
                idleView
            case .scanning:
                ProgressStageView(
                    title: "Skanowanie systemu…",
                    message: viewModel.statusMessage,
                    progress: viewModel.progress,
                    onCancel: viewModel.cancel
                )
            case .summary:
                summaryView
            case .cleaning:
                ProgressStageView(title: "Czyszczenie…", message: viewModel.statusMessage, progress: viewModel.progress)
            case let .finished(report):
                SuccessView(report: report) {
                    withAnimation(Theme.spring) { viewModel.reset() }
                }
            }
        }
        .padding(Theme.Spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AuroraBackground(radius: 560))
        .animation(Theme.spring, value: viewModel.phase)
        .alert("Usunąć trwale?", isPresented: $confirmPermanent) {
            Button("Usuń trwale", role: .destructive) { viewModel.clean() }
            Button("Anuluj", role: .cancel) {}
        } message: {
            Text("W ustawieniach włączono trwałe usuwanie. Zaznaczonych elementów (\(viewModel.selectedSize.formattedBytes)) nie będzie można odzyskać z Kosza.")
        }
    }

    // MARK: Ekran startowy

    private var idleView: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
            ScreenHeader("Smart Scan", subtitle: "Jedno kliknięcie, żeby znaleźć zbędne pliki. Zawsze zobaczysz podsumowanie przed usunięciem.")
            VStack(spacing: Theme.Spacing.xl) {
                OptimizeButton(title: "Skanuj") { viewModel.startScan() }
                FlowChips(kinds: CleanupCategoryKind.allCases)
                    .frame(maxWidth: 640)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: Podsumowanie

    private var summaryView: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.l) {
            ScreenHeader("Wyniki skanowania", subtitle: summarySubtitle) {
                Button {
                    viewModel.startScan()
                } label: {
                    Label("Skanuj ponownie", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.secondary)
            }

            if viewModel.categories.isEmpty {
                EmptyStateView(symbol: "checkmark.seal", title: "Wszystko czyste", message: "Nie znaleziono niczego do usunięcia.")
            } else {
                ScrollView {
                    LazyVStack(spacing: Theme.Spacing.m) {
                        ForEach(viewModel.categories) { category in
                            CategoryRow(
                                category: category,
                                isExpanded: viewModel.expanded.contains(category.kind),
                                onToggleCategory: { viewModel.toggleCategory(category.kind) },
                                onToggleExpanded: { withAnimation(Theme.spring) { viewModel.toggleExpanded(category.kind) } },
                                onSetItem: { id, selected in viewModel.setItem(id, in: category.kind, selected: selected) }
                            )
                        }
                    }
                    .padding(.bottom, Theme.Spacing.l)
                }
                cleanBar
            }
        }
    }

    private var summarySubtitle: LocalizedStringKey {
        "Znaleziono \(viewModel.totalSize.formattedBytes) w \(viewModel.categories.count) kategoriach. Ryzykowne elementy są domyślnie odznaczone."
    }

    private var cleanBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Zaznaczono \(viewModel.selectedCount) elementów")
                    .font(.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(appState.settings.settings.deletionMode == .trash
                     ? "Elementy trafią do Kosza (oprócz zawartości Kosza i symulatorów)."
                     : "Elementy zostaną usunięte trwale.")
                    .font(.caption)
                    .foregroundStyle(appState.settings.settings.deletionMode == .trash ? Theme.Colors.textSecondary : Theme.Colors.warning)
            }
            Spacer()
            Button {
                if appState.settings.settings.deletionMode == .permanent {
                    confirmPermanent = true
                } else {
                    viewModel.clean()
                }
            } label: {
                Label("Wyczyść \(viewModel.selectedSize.formattedBytes)", systemImage: "sparkles")
                    .padding(.horizontal, Theme.Spacing.s)
            }
            .buttonStyle(.accent)
            .disabled(viewModel.selectedCount == 0)
            .keyboardShortcut(.defaultAction)
            .accessibilityHint(Text("Usuwa zaznaczone elementy"))
        }
        .card(elevated: true, hoverGlow: false)
    }
}

/// Lista „pigułek” z nazwami skanowanych kategorii.
struct FlowChips: View {
    let kinds: [CleanupCategoryKind]

    var body: some View {
        let columns = [GridItem(.adaptive(minimum: 170), spacing: Theme.Spacing.s)]
        LazyVGrid(columns: columns, spacing: Theme.Spacing.s) {
            ForEach(kinds) { kind in
                Label(kind.title, systemImage: kind.symbol)
                    .font(.callout)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .padding(.horizontal, Theme.Spacing.m)
                    .padding(.vertical, Theme.Spacing.s)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Capsule().fill(Theme.Colors.surface))
                    .overlay(Capsule().strokeBorder(Theme.Colors.border))
            }
        }
    }
}
