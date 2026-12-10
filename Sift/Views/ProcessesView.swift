import AppKit
import SwiftUI

@Observable
@MainActor
final class ProcessesViewModel {
    enum SortKey: String, CaseIterable { case cpu, memory, energy, name }

    private(set) var processes: [ProcessSample] = []
    var sortKey: SortKey = .cpu
    var search = ""
    var onlyApps = false
    var message: String?

    private let monitor = ProcessMonitor()

    var visible: [ProcessSample] {
        var list = processes
        if onlyApps { list = list.filter(\.isApp) }
        if !search.isEmpty { list = list.filter { $0.name.localizedCaseInsensitiveContains(search) || "\($0.pid)" == search } }
        switch sortKey {
        case .cpu: list.sort { $0.cpu > $1.cpu }
        case .memory: list.sort { $0.memory > $1.memory }
        case .energy: list.sort { $0.wakeupsPerSecond > $1.wakeupsPerSecond }
        case .name: list.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        return list
    }

    var totalCPU: Double { processes.reduce(0) { $0 + $1.cpu } }
    var totalMemory: UInt64 { processes.reduce(0) { $0 + $1.memory } }

    func run() async {
        _ = await monitor.sample() // pierwsza próbka — punkt odniesienia dla CPU
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(2))
            if Task.isCancelled { break }
            processes = await monitor.sample()
        }
    }

    func terminate(_ process: ProcessSample, force: Bool) {
        if ProcessMonitor.terminate(process, force: force) {
            message = String(localized: "Wysłano polecenie zamknięcia: \(process.name)")
        } else {
            message = String(localized: "Nie udało się zamknąć: \(process.name)")
        }
    }
}

struct ProcessesView: View {
    @State private var viewModel = ProcessesViewModel()
    @State private var confirm: (process: ProcessSample, force: Bool)?

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                ScreenHeader("Procesy", subtitle: "Co obciąża procesor, pamięć i baterię — odświeżane co 2 sekundy.") {
                    TextField("Szukaj", text: $viewModel.search)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 200)
                }
                HStack(spacing: Theme.Spacing.m) {
                    Picker("Sortuj", selection: $viewModel.sortKey) {
                        Text("Procesor").tag(ProcessesViewModel.SortKey.cpu)
                        Text("Pamięć").tag(ProcessesViewModel.SortKey.memory)
                        Text("Energia").tag(ProcessesViewModel.SortKey.energy)
                        Text("Nazwa").tag(ProcessesViewModel.SortKey.name)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 360)
                    Toggle("Tylko aplikacje", isOn: $viewModel.onlyApps)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    Spacer()
                    Text("Razem: \(viewModel.totalCPU, format: .percent.precision(.fractionLength(0))) CPU · \(Int64(viewModel.totalMemory).formattedBytes)")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(Theme.Colors.textSecondary)
                }

                if viewModel.processes.isEmpty {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            header
                            ForEach(viewModel.visible) { process in
                                ProcessRow(process: process,
                                           onQuit: { confirm = (process, false) },
                                           onForceQuit: { confirm = (process, true) })
                            }
                        }
                    }
                    .card(hoverGlow: false, padding: Theme.Spacing.s)
                }
                HStack {
                    Text("Energia = wybudzenia procesora na sekundę. Im więcej, tym szybciej rozładowuje się bateria. Widoczne są tylko Twoje procesy.")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                    Spacer()
                    if let message = viewModel.message {
                        Text(message).font(.caption).foregroundStyle(Theme.Colors.success)
                    }
                }
            }
        }
        .task { await viewModel.run() }
        .alert(confirm?.force == true ? "Wymusić zamknięcie?" : "Zamknąć proces?",
               isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } })) {
            Button(confirm?.force == true ? "Wymuś zamknięcie" : "Zamknij", role: .destructive) {
                if let confirm { viewModel.terminate(confirm.process, force: confirm.force) }
            }
            Button("Anuluj", role: .cancel) {}
        } message: {
            Text(confirm?.force == true
                 ? "„\(confirm?.process.name ?? "")” zostanie zamknięty natychmiast. Niezapisane zmiany przepadną."
                 : "„\(confirm?.process.name ?? "")” dostanie prośbę o zamknięcie.")
        }
    }

    private var header: some View {
        HStack {
            Text("Nazwa").frame(maxWidth: .infinity, alignment: .leading)
            Text("Procesor").frame(width: 80, alignment: .trailing)
            Text("Pamięć").frame(width: 90, alignment: .trailing)
            Text("Energia").frame(width: 80, alignment: .trailing)
            Text("PID").frame(width: 60, alignment: .trailing)
            Spacer().frame(width: 60)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Theme.Colors.textSecondary)
        .padding(.horizontal, Theme.Spacing.s)
        .padding(.vertical, 6)
    }
}

struct ProcessRow: View {
    let process: ProcessSample
    let onQuit: () -> Void
    let onForceQuit: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack {
            HStack(spacing: Theme.Spacing.s) {
                icon.resizable().frame(width: 18, height: 18)
                Text(process.name)
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(process.cpu, format: .percent.precision(.fractionLength(1)))
                .foregroundStyle(process.cpu > 0.8 ? Theme.Colors.warning : Theme.Colors.textPrimary)
                .frame(width: 80, alignment: .trailing)
            Text(Int64(process.memory).formattedBytes)
                .frame(width: 90, alignment: .trailing)
            Text(process.wakeupsPerSecond, format: .number.precision(.fractionLength(0)))
                .foregroundStyle(process.wakeupsPerSecond > 200 ? Theme.Colors.warning : Theme.Colors.textPrimary)
                .frame(width: 80, alignment: .trailing)
            Text(verbatim: "\(process.pid)")
                .foregroundStyle(Theme.Colors.textSecondary)
                .frame(width: 60, alignment: .trailing)
            HStack(spacing: 6) {
                if ProcessMonitor.canTerminate(process) {
                    Button(action: onQuit) { Image(systemName: "xmark.circle") }
                        .help(Text("Zamknij"))
                        .accessibilityLabel(Text("Zamknij \(process.name)"))
                    Button(action: onForceQuit) { Image(systemName: "bolt.circle") }
                        .help(Text("Wymuś zamknięcie"))
                        .accessibilityLabel(Text("Wymuś zamknięcie \(process.name)"))
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.Colors.textSecondary)
            .opacity(isHovered ? 1 : 0.35)
            .frame(width: 60, alignment: .trailing)
        }
        .font(.callout.monospacedDigit())
        .padding(.horizontal, Theme.Spacing.s)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(isHovered ? Theme.Colors.elevated : .clear))
        .onHover { isHovered = $0 }
        .contextMenu {
            if let path = process.path {
                Button("Pokaż w Finderze") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
            }
            if ProcessMonitor.canTerminate(process) {
                Button("Zamknij", action: onQuit)
                Button("Wymuś zamknięcie", action: onForceQuit)
            }
        }
    }

    private var icon: Image {
        if let app = NSRunningApplication(processIdentifier: process.pid), let image = app.icon {
            return Image(nsImage: image)
        }
        return Image(nsImage: NSWorkspace.shared.icon(for: .unixExecutable))
    }
}
