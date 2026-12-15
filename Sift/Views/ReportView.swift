import AppKit
import Charts
import SwiftUI
import UniformTypeIdentifiers

struct ReportView: View {
    @Environment(AppState.self) private var appState
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var animatedTotal: Double = 0

    private var years: [Int] {
        let list = YearReport.years(in: appState.history.entries)
        let current = Calendar.current.component(.year, from: Date())
        return list.contains(current) ? list : [current] + list
    }

    private var report: YearReport { YearReport.build(year: year, entries: appState.history.entries) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                ScreenHeader("Twój rok z Sift", subtitle: "Podsumowanie wszystkiego, co udało się posprzątać.") {
                    HStack {
                        Picker("Rok", selection: $year) {
                            ForEach(years, id: \.self) { Text(verbatim: "\($0)").tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 100)
                        Button {
                            saveImage()
                        } label: {
                            Label("Zapisz jako obraz", systemImage: "square.and.arrow.down")
                        }
                        .buttonStyle(.secondary)
                        .disabled(report.operations == 0)
                    }
                }

                if report.operations == 0 {
                    EmptyStateView(symbol: "sparkles", title: "Jeszcze nic w tym roku",
                                   message: "Zrób pierwsze czyszczenie, a tutaj pojawi się Twoje podsumowanie.")
                        .frame(height: 320)
                } else {
                    ReportHero(report: report, animatedTotal: animatedTotal)
                    tiles
                    HStack(alignment: .top, spacing: Theme.Spacing.l) {
                        monthlyChart
                        categories
                    }
                }
            }
            .padding(Theme.Spacing.xl)
        }
        .background(AuroraBackground(radius: 560))
        .onAppear(perform: animate)
        .onChange(of: year) { _, _ in animate() }
    }

    private func animate() {
        animatedTotal = 0
        withAnimation(.easeOut(duration: 1.2)) { animatedTotal = Double(report.totalFreed) }
    }

    private var tiles: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: Theme.Spacing.l)], spacing: Theme.Spacing.l) {
            ReportTile(symbol: "number", title: "Czyszczeń", value: "\(report.operations)")
            ReportTile(symbol: "doc.on.doc", title: "Usuniętych elementów", value: report.removedItems.formatted())
            if let biggest = report.biggest {
                ReportTile(symbol: "trophy", title: "Największe jednorazowo", value: biggest.freedBytes.formattedBytes,
                           caption: biggest.date.formatted(date: .abbreviated, time: .omitted))
            }
            if let month = report.bestMonth {
                ReportTile(symbol: "calendar", title: "Najlepszy miesiąc",
                           value: Calendar.current.standaloneMonthSymbols[month].capitalized,
                           caption: report.monthly[month].formattedBytes)
            }
            if report.longestWeekStreak > 1 {
                ReportTile(symbol: "flame", title: "Seria tygodni", value: "\(report.longestWeekStreak)",
                           caption: String(localized: "tygodnie z rzędu ze sprzątaniem"))
            }
            if let top = report.topSources.first {
                ReportTile(symbol: top.source.symbol, title: "Ulubione narzędzie", value: top.source.title,
                           caption: String(localized: "\(top.count) razy"))
            }
            ForEach(report.equivalents) { equivalent in
                ReportTile(symbol: equivalent.symbol, title: "To tyle co", value: "≈ \(equivalent.count.formatted())", caption: equivalent.label)
            }
        }
    }

    private var monthlyChart: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Text("Miesiąc po miesiącu").font(.headline).foregroundStyle(Theme.Colors.textPrimary)
            Chart(Array(report.monthly.enumerated()), id: \.offset) { month, bytes in
                BarMark(
                    x: .value("Miesiąc", Calendar.current.veryShortStandaloneMonthSymbols[month] + "\u{200B}\(month)"),
                    y: .value("GB", Double(bytes) / 1e9)
                )
                .foregroundStyle(Theme.accentGradient)
                .cornerRadius(4)
            }
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        if let label = value.as(String.self) { Text(label.components(separatedBy: "\u{200B}").first ?? "") }
                    }
                }
            }
            .chartYAxisLabel("GB")
            .frame(height: 200)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(hoverGlow: false)
    }

    private var categories: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Text("Co zajmowało najwięcej").font(.headline).foregroundStyle(Theme.Colors.textPrimary)
            if report.topCategories.isEmpty {
                Text("Podział na kategorie pojawi się po kolejnych czyszczeniach Smart Scan.")
                    .font(.callout)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
            let maxBytes = Double(report.topCategories.first?.bytes ?? 1)
            ForEach(report.topCategories.prefix(6), id: \.kind) { item in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Label(item.kind.title, systemImage: item.kind.symbol).foregroundStyle(Theme.Colors.textPrimary)
                        Spacer()
                        Text(item.bytes.formattedBytes).font(.callout.monospacedDigit()).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    GeometryReader { proxy in
                        Capsule().fill(Theme.accentGradient)
                            .frame(width: max(6, proxy.size.width * Double(item.bytes) / maxBytes))
                    }
                    .frame(height: 6)
                }
            }
        }
        .frame(width: 340, alignment: .leading)
        .card(hoverGlow: false)
    }

    @MainActor
    private func saveImage() {
        let card = ReportShareCard(report: report).frame(width: 1080, height: 1350)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 1
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Sift \(report.year).png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? png.write(to: url)
    }
}

struct ReportHero: View {
    let report: YearReport
    let animatedTotal: Double

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            Text("W \(String(report.year)) roku zwolniłeś")
                .font(.title3)
                .foregroundStyle(Theme.Colors.onAccent.opacity(0.8))
            Text(Int64(animatedTotal).formattedBytes)
                .font(.system(size: 72, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.Colors.onAccent)
                .contentTransition(.numericText())
            Text("miejsca na dysku")
                .font(.title3)
                .foregroundStyle(Theme.Colors.onAccent.opacity(0.8))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Spacing.xxl)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [Theme.Colors.palette == .violet ? Color(hex: 0x4B2BB8) : Theme.Colors.accentLight, Theme.Colors.accentStart, Theme.Colors.accentEnd],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .shadow(color: Theme.Colors.accentStart.opacity(0.4), radius: 24)
    }
}

struct ReportTile: View {
    let symbol: String
    let title: LocalizedStringKey
    let value: String
    var caption: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            Label(title, systemImage: symbol)
                .font(.callout)
                .foregroundStyle(Theme.Colors.textSecondary)
            Text(value)
                .font(.title2.weight(.bold).monospacedDigit())
                .foregroundStyle(Theme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let caption {
                Text(caption).font(.caption).foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// Karta do udostępnienia (1080×1350) — renderowana do PNG.
struct ReportShareCard: View {
    let report: YearReport

    var body: some View {
        ZStack {
            LinearGradient(colors: [.black, Color(hex: 0x1A0B3D), Color(hex: 0x2A1170)], startPoint: .top, endPoint: .bottom)
            VStack(spacing: 48) {
                HStack(spacing: 16) {
                    Image(systemName: "sparkles").font(.system(size: 54, weight: .bold))
                    Text(verbatim: "Sift · \(report.year)").font(.system(size: 54, weight: .bold, design: .rounded))
                }
                .foregroundStyle(.white)
                VStack(spacing: 12) {
                    Text("Zwolnione miejsce").font(.system(size: 40)).foregroundStyle(.white.opacity(0.7))
                    Text(report.totalFreed.formattedBytes)
                        .font(.system(size: 150, weight: .heavy, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [Color(hex: 0xB9A6FF), Color(hex: 0x7CC0FF)], startPoint: .leading, endPoint: .trailing))
                }
                HStack(spacing: 40) {
                    stat("\(report.operations)", String(localized: "czyszczeń"))
                    stat(report.removedItems.formatted(), String(localized: "elementów"))
                    if report.longestWeekStreak > 1 { stat("\(report.longestWeekStreak)", String(localized: "tyg. z rzędu")) }
                }
                if let equivalent = report.equivalents.last {
                    Text("≈ \(equivalent.count.formatted()) \(equivalent.label)")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
            .padding(80)
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 6) {
            Text(value).font(.system(size: 72, weight: .bold, design: .rounded)).foregroundStyle(.white)
            Text(label).font(.system(size: 30)).foregroundStyle(.white.opacity(0.7))
        }
    }
}
