import AppKit
import SwiftUI

// MARK: - Checkbox trójstanowy

struct TriStateCheckbox: View {
    let state: CleanupCategory.SelectionState
    let label: Text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(state == .none ? AnyShapeStyle(Theme.Colors.textSecondary) : AnyShapeStyle(Theme.accentGradient))
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(Text(accessibilityValue))
        .accessibilityAddTraits(.isToggle)
    }

    private var symbol: String {
        switch state {
        case .none: "square"
        case .some: "minus.square.fill"
        case .all: "checkmark.square.fill"
        }
    }

    private var accessibilityValue: LocalizedStringKey {
        switch state {
        case .none: "Niezaznaczone"
        case .some: "Częściowo zaznaczone"
        case .all: "Zaznaczone"
        }
    }
}

// MARK: - Wiersz kategorii (rozwijany)

struct CategoryRow: View {
    let category: CleanupCategory
    let isExpanded: Bool
    let onToggleCategory: () -> Void
    let onToggleExpanded: () -> Void
    let onSetItem: (CleanupItem.ID, Bool) -> Void

    private let visibleItemLimit = 200

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Theme.Spacing.m) {
                TriStateCheckbox(state: category.selectionState, label: Text(category.kind.title), action: onToggleCategory)

                Image(systemName: category.kind.symbol)
                    .font(.title3)
                    .foregroundStyle(Theme.accentGradient)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.Colors.elevated))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Theme.Spacing.s) {
                        Text(category.kind.title)
                            .font(.headline)
                            .foregroundStyle(Theme.Colors.textPrimary)
                        if category.kind.isRisky {
                            Text("Sprawdź")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Theme.Colors.warning.opacity(0.18)))
                                .foregroundStyle(Theme.Colors.warning)
                        }
                    }
                    Text(category.kind.summary)
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(2)
                }

                Spacer(minLength: Theme.Spacing.m)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(category.selectedSize.formattedBytes)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text("z \(category.totalSize.formattedBytes) · \(category.items.count) el.")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Theme.Colors.textSecondary)
                }

                Button(action: onToggleExpanded) {
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(isExpanded ? "Zwiń \(category.kind.title)" : "Rozwiń \(category.kind.title)"))
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onToggleExpanded)

            if isExpanded {
                Divider().overlay(Theme.Colors.border).padding(.vertical, Theme.Spacing.m)
                LazyVStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    ForEach(category.items.prefix(visibleItemLimit)) { item in
                        CleanupItemRow(item: item) { selected in onSetItem(item.id, selected) }
                    }
                    if category.items.count > visibleItemLimit {
                        Text("…oraz \(category.items.count - visibleItemLimit) kolejnych elementów")
                            .font(.caption)
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .padding(.leading, 40)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .card(hoverGlow: false)
    }
}

struct CleanupItemRow: View {
    let item: CleanupItem
    let onSet: (Bool) -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            Toggle(isOn: Binding(get: { item.isSelected }, set: onSet)) {
                EmptyView()
            }
            .toggleStyle(.checkbox)
            .labelsHidden()
            .accessibilityLabel(Text(item.name))

            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable()
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(Theme.Colors.textPrimary)
                if let note = item.note {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.warning)
                } else if let date = item.date {
                    Text("Ostatnio: \(date.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            Spacer()
            if isHovered, case .remove = item.action {
                RevealInFinderButton(url: item.url)
            }
            Text(item.size.formattedBytes)
                .font(.callout.monospacedDigit())
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .padding(.vertical, 3)
        .padding(.horizontal, Theme.Spacing.s)
        .background(RoundedRectangle(cornerRadius: 8).fill(isHovered ? Theme.Colors.elevated : .clear))
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Pokaż w Finderze") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
        }
        .help(item.url.path)
    }
}

struct RevealInFinderButton: View {
    let url: URL

    var body: some View {
        Button {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } label: {
            Image(systemName: "magnifyingglass.circle")
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.Colors.textSecondary)
        .help(Text("Pokaż w Finderze"))
        .accessibilityLabel(Text("Pokaż w Finderze"))
    }
}

// MARK: - Animowany licznik bajtów

struct AnimatedBytesText: View, Animatable {
    var value: Double

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(Int64(value).formattedBytes)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }
}

// MARK: - Ekran postępu

struct ProgressStageView: View {
    let title: LocalizedStringKey
    let message: String
    let progress: Double
    var onCancel: (() -> Void)?

    @State private var rotation = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Theme.Spacing.xl) {
            ZStack {
                Circle()
                    .fill(Theme.accentGradient)
                    .frame(width: 200, height: 200)
                    .blur(radius: 60)
                    .opacity(0.35)
                ProgressRing(progress: progress, lineWidth: 14)
                    .frame(width: 220, height: 220)
                VStack(spacing: Theme.Spacing.xs) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Theme.accentGradient)
                        .rotationEffect(.degrees(rotation))
                    Text(progress, format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 44, weight: .bold).monospacedDigit())
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .contentTransition(.numericText())
                        .animation(.default, value: progress)
                }
            }
            VStack(spacing: Theme.Spacing.s) {
                Text(title)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(message)
                    .font(.callout)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 420)
            }
            if let onCancel {
                Button("Anuluj", action: onCancel)
                    .buttonStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 4).repeatForever(autoreverses: false)) { rotation = 360 }
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Ekran sukcesu

struct SuccessView: View {
    let report: CleanupReport
    let onDone: () -> Void

    @State private var displayedBytes = 0.0
    @State private var appeared = false
    @State private var showFailures = false

    var body: some View {
        VStack(spacing: Theme.Spacing.xl) {
            ZStack {
                Circle()
                    .fill(Theme.Colors.success.opacity(0.25))
                    .frame(width: 180, height: 180)
                    .blur(radius: 40)
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 96, weight: .regular))
                    .foregroundStyle(Theme.Colors.success)
                    .symbolEffect(.bounce, value: appeared)
            }
            .scaleEffect(appeared ? 1 : 0.6)
            .opacity(appeared ? 1 : 0)
            .accessibilityHidden(true)

            VStack(spacing: Theme.Spacing.s) {
                Text(report.movedToTrash ? "Przeniesiono do Kosza" : "Zwolniono miejsce")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Theme.Colors.textSecondary)
                AnimatedBytesText(value: displayedBytes)
                    .font(.system(size: 64, weight: .bold))
                    .foregroundStyle(Theme.accentGradient)
                    .accessibilityLabel(Text(report.freedBytes.formattedBytes))
                Text("Usunięto \(report.removedCount) elementów")
                    .foregroundStyle(Theme.Colors.textSecondary)
                if report.movedToTrash && report.freedBytes > 0 {
                    Text("Miejsce zostanie odzyskane po opróżnieniu Kosza.")
                        .font(.callout)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }

            if !report.failures.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                    Button {
                        withAnimation(Theme.spring) { showFailures.toggle() }
                    } label: {
                        Label("Pominięto \(report.failures.count) elementów", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(Theme.Colors.warning)
                    }
                    .buttonStyle(.plain)
                    if showFailures {
                        ScrollView {
                            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                                ForEach(report.failures) { failure in
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(failure.path).font(.caption).lineLimit(1).truncationMode(.middle)
                                            .foregroundStyle(Theme.Colors.textPrimary)
                                        Text(failure.reason).font(.caption2).foregroundStyle(Theme.Colors.textSecondary)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 160)
                    }
                }
                .frame(maxWidth: 520)
                .card(elevated: true, hoverGlow: false)
            }

            HStack(spacing: Theme.Spacing.m) {
                Button("Gotowe", action: onDone)
                    .buttonStyle(.accent)
                    .keyboardShortcut(.defaultAction)
                if report.movedToTrash {
                    Button("Otwórz Kosz") {
                        let trash = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".Trash")
                        NSWorkspace.shared.open(trash)
                    }
                    .buttonStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            withAnimation(Theme.spring) { appeared = true }
            withAnimation(.easeOut(duration: 1.6).delay(0.2)) { displayedBytes = Double(report.freedBytes) }
        }
    }
}
