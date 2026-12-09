import SwiftUI

struct MaintenanceView: View {
    @Environment(AppState.self) private var appState
    @State private var pendingConfirmation: MaintenanceTask?

    private var viewModel: MaintenanceViewModel { appState.maintenance }
    private let columns = [GridItem(.adaptive(minimum: 320), spacing: Theme.Spacing.l)]

    var body: some View {
        ScreenContainer {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    ScreenHeader("Konserwacja", subtitle: "Narzędzia naprawcze macOS. Operacje oznaczone kłódką poproszą o hasło administratora w systemowym oknie.")
                    LazyVGrid(columns: columns, spacing: Theme.Spacing.l) {
                        ForEach(MaintenanceTask.allCases) { task in
                            MaintenanceCard(task: task, state: viewModel.state(of: task), isDisabled: viewModel.isAnyRunning) {
                                if task.needsConfirmation {
                                    pendingConfirmation = task
                                } else {
                                    Task { await viewModel.run(task) }
                                }
                            }
                        }
                    }
                }
            }
        }
        .alert(
            pendingConfirmation?.title ?? "",
            isPresented: Binding(get: { pendingConfirmation != nil }, set: { if !$0 { pendingConfirmation = nil } }),
            presenting: pendingConfirmation
        ) { task in
            Button("Uruchom") { Task { await viewModel.run(task) } }
            Button("Anuluj", role: .cancel) {}
        } message: { task in
            Text(task.explanation)
        }
    }
}

struct MaintenanceCard: View {
    let task: MaintenanceTask
    let state: MaintenanceViewModel.TaskState
    let isDisabled: Bool
    let onRun: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            HStack(spacing: Theme.Spacing.m) {
                Image(systemName: task.symbol)
                    .font(.title2)
                    .foregroundStyle(Theme.accentGradient)
                    .frame(width: 44, height: 44)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.small).fill(Theme.Colors.elevated))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Theme.Spacing.xs) {
                        Text(task.title)
                            .font(.headline)
                            .foregroundStyle(Theme.Colors.textPrimary)
                        if task.requiresAdmin {
                            Image(systemName: "lock.fill")
                                .font(.caption)
                                .foregroundStyle(Theme.Colors.textSecondary)
                                .accessibilityLabel(Text("Wymaga hasła administratora"))
                        }
                    }
                    Text(task.explanation)
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                statusView
                Spacer()
                Button(action: onRun) {
                    if state == .running {
                        ProgressView().controlSize(.small)
                    } else {
                        Text("Uruchom")
                    }
                }
                .buttonStyle(.accent)
                .disabled(isDisabled)
                .accessibilityLabel(Text("Uruchom: \(task.title)"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder
    private var statusView: some View {
        switch state {
        case .idle:
            EmptyView()
        case .running:
            Text("W toku…").font(.caption).foregroundStyle(Theme.Colors.textSecondary)
        case let .succeeded(date):
            Label("Gotowe \(date.formatted(date: .omitted, time: .shortened))", systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(Theme.Colors.success)
        case let .failed(message):
            Label(message, systemImage: "xmark.octagon.fill")
                .font(.caption)
                .foregroundStyle(Theme.Colors.error)
                .lineLimit(2)
        }
    }
}
