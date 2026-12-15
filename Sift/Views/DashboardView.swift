import SwiftUI

struct DashboardView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel = DashboardViewModel()

    private let columns = [GridItem(.adaptive(minimum: 200), spacing: Theme.Spacing.l)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                ScreenHeader("Pulpit", subtitle: "Stan Twojego Maca na żywo")
                UpdateBanner(checker: appState.updates)

                VStack(spacing: Theme.Spacing.l) {
                    OptimizeButton {
                        appState.startSmartScan()
                    }
                    Text("Jedno kliknięcie przeskanuje system. Nic nie zostanie usunięte bez Twojego potwierdzenia.")
                        .font(.callout)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Theme.Spacing.l)

                LazyVGrid(columns: columns, spacing: Theme.Spacing.l) {
                    cpuTile
                    memoryTile
                    diskTile
                    uptimeTile
                    if let battery = viewModel.snapshot.battery {
                        batteryTile(battery)
                    }
                    historyTile
                }
                .redacted(reason: viewModel.hasLoaded ? [] : .placeholder)
            }
            .padding(Theme.Spacing.xl)
        }
        .background(AuroraBackground(radius: 560))
        .task { await viewModel.run() }
    }

    // MARK: Kafelki

    private var cpuTile: some View {
        StatTile(symbol: "cpu", title: "Procesor") {
            HStack(spacing: Theme.Spacing.m) {
                ProgressRing(progress: viewModel.snapshot.cpuUsage, lineWidth: 8)
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.snapshot.cpuUsage, format: .percent.precision(.fractionLength(0)))
                        .font(.title.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .contentTransition(.numericText())
                    Sparkline(values: viewModel.cpuHistory)
                        .frame(height: 18)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Użycie procesora"))
        .accessibilityValue(Text(viewModel.snapshot.cpuUsage, format: .percent.precision(.fractionLength(0))))
    }

    private var memoryTile: some View {
        let snapshot = viewModel.snapshot
        return StatTile(symbol: "memorychip", title: "Pamięć RAM") {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Int64(snapshot.memoryUsed).formattedBytes)
                        .font(.title.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text("z \(Int64(snapshot.memoryTotal).formattedBytes)")
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                UsageBar(fraction: snapshot.memoryFraction, tint: pressureColor(snapshot.memoryPressure))
                Label {
                    Text(pressureText(snapshot.memoryPressure))
                } icon: {
                    Circle().fill(pressureColor(snapshot.memoryPressure)).frame(width: 8, height: 8)
                }
                .font(.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var diskTile: some View {
        let snapshot = viewModel.snapshot
        return StatTile(symbol: "internaldrive", title: "Dysk") {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text(snapshot.diskAvailable.formattedBytes)
                        .font(.title.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text("wolne")
                        .font(.callout)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                UsageBar(fraction: snapshot.diskFraction, tint: snapshot.diskFraction > 0.9 ? Theme.Colors.error : nil)
                Text("Zajęte \(snapshot.diskUsed.formattedBytes) z \(snapshot.diskTotal.formattedBytes)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var uptimeTile: some View {
        StatTile(symbol: "clock", title: "Czas pracy") {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                Text(Self.uptimeText(viewModel.snapshot.uptime))
                    .font(.title.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text(viewModel.snapshot.uptime > 7 * 86_400 ? "Rozważ ponowne uruchomienie" : "Od ostatniego uruchomienia")
                    .font(.caption)
                    .foregroundStyle(viewModel.snapshot.uptime > 7 * 86_400 ? Theme.Colors.warning : Theme.Colors.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func batteryTile(_ battery: BatteryInfo) -> some View {
        StatTile(symbol: battery.isCharging ? "battery.100percent.bolt" : "battery.75percent", title: "Bateria") {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                Text(battery.level, format: .percent.precision(.fractionLength(0)))
                    .font(.title.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.Colors.textPrimary)
                UsageBar(fraction: battery.level, tint: battery.level < 0.2 ? Theme.Colors.error : Theme.Colors.success)
                Text(battery.isCharging ? "Ładowanie" : (battery.isPluggedIn ? "Podłączona do zasilania" : "Na baterii"))
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var historyTile: some View {
        let history = appState.history
        return StatTile(symbol: "clock.arrow.circlepath", title: "Ostatnie czyszczenie") {
            VStack(alignment: .leading, spacing: Theme.Spacing.s) {
                if let last = history.lastEntry {
                    Text(last.freedBytes.formattedBytes)
                        .font(.title.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text(last.date, format: .relative(presentation: .named))
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                    Text("Łącznie: \(history.totalFreed.formattedBytes)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(Theme.Colors.textSecondary)
                } else {
                    Text("Jeszcze nie czyszczono")
                        .font(.headline)
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text("Kliknij „Optymalizuj”, aby zacząć.")
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Pomocnicze

    private func pressureColor(_ pressure: MemoryPressure) -> Color {
        switch pressure {
        case .normal: Theme.Colors.success
        case .warning: Theme.Colors.warning
        case .critical: Theme.Colors.error
        }
    }

    private func pressureText(_ pressure: MemoryPressure) -> LocalizedStringKey {
        switch pressure {
        case .normal: "Presja pamięci: normalna"
        case .warning: "Presja pamięci: podwyższona"
        case .critical: "Presja pamięci: krytyczna"
        }
    }

    static func uptimeText(_ interval: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = interval >= 86_400 ? [.day, .hour] : [.hour, .minute]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: interval) ?? "—"
    }
}

// MARK: - Przycisk „Optymalizuj”

struct OptimizeButton: View {
    var title: LocalizedStringKey = "Optymalizuj"
    let action: () -> Void

    @State private var pulse = false
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Theme.accentGradient)
                    .frame(width: 230, height: 230)
                    .blur(radius: 50)
                    .opacity(pulse ? 0.55 : 0.25)
                    .scaleEffect(pulse ? 1.12 : 0.95)
                Circle()
                    .stroke(Theme.accentGradient, lineWidth: 2)
                    .frame(width: 230, height: 230)
                    .scaleEffect(pulse ? 1.15 : 1)
                    .opacity(pulse ? 0 : 0.6)
                Circle()
                    .fill(Theme.accentGradient)
                    .frame(width: 200, height: 200)
                    .overlay(
                        Circle().fill(
                            RadialGradient(colors: [.white.opacity(0.25), .clear], center: .topLeading, startRadius: 0, endRadius: 160)
                        )
                    )
                    .shadow(color: Theme.Colors.accentStart.opacity(0.6), radius: isHovered ? 30 : 18)
                VStack(spacing: Theme.Spacing.xs) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 34, weight: .semibold))
                    Text(title)
                        .font(.title2.weight(.bold))
                }
                .foregroundStyle(Theme.Colors.onAccent)
            }
            .scaleEffect(isHovered ? 1.03 : 1)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in withAnimation(Theme.spring) { isHovered = hovering } }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { pulse = true }
        }
        .accessibilityLabel(Text(title))
        .accessibilityHint(Text("Rozpoczyna Smart Scan systemu"))
        .keyboardShortcut(.defaultAction)
    }
}

// MARK: - Kafelek statystyki

struct StatTile<Content: View>: View {
    let symbol: String
    let title: LocalizedStringKey
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol).foregroundStyle(Theme.accentGradient)
            }
            .font(.headline)
            .foregroundStyle(Theme.Colors.textSecondary)
            content
        }
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
        .card()
    }
}

struct UsageBar: View {
    let fraction: Double
    var tint: Color?

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.Colors.border)
                Capsule()
                    .fill(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(Theme.accentGradient))
                    .frame(width: proxy.size.width * max(0, min(fraction, 1)))
                    .animation(Theme.spring, value: fraction)
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

struct Sparkline: View {
    let values: [Double]

    var body: some View {
        GeometryReader { proxy in
            Path { path in
                guard values.count > 1 else { return }
                let step = proxy.size.width / CGFloat(values.count - 1)
                for (index, value) in values.enumerated() {
                    let point = CGPoint(x: CGFloat(index) * step, y: proxy.size.height * (1 - CGFloat(min(max(value, 0), 1))))
                    index == 0 ? path.move(to: point) : path.addLine(to: point)
                }
            }
            .stroke(Theme.accentGradient, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
