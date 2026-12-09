import Charts
import SwiftUI

/// Wykres słupkowy: ile miejsca zwolniono w kolejnych tygodniach lub miesiącach.
struct HistoryChartView: View {
    let entries: [CleanupHistoryEntry]
    @State private var period: HistoryAggregator.Period = .week

    private var buckets: [HistoryAggregator.Bucket] {
        HistoryAggregator.buckets(for: entries, period: period, count: period == .week ? 12 : 12)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            HStack {
                Text("Zwolnione miejsce")
                    .font(.headline)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Spacer()
                Picker("Okres", selection: $period) {
                    Text("Tygodnie").tag(HistoryAggregator.Period.week)
                    Text("Miesiące").tag(HistoryAggregator.Period.month)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 200)
                .accessibilityLabel(Text("Okres wykresu"))
            }

            Chart(buckets) { bucket in
                BarMark(
                    x: .value("Okres", bucket.start, unit: period == .week ? .weekOfYear : .month),
                    y: .value("Zwolniono", Double(bucket.bytes) / 1_000_000_000)
                )
                .foregroundStyle(Theme.accentGradient)
                .cornerRadius(4)
                .accessibilityLabel(Text(bucket.start.formatted(period == .week ? .dateTime.day().month() : .dateTime.month(.wide).year())))
                .accessibilityValue(Text(bucket.bytes.formattedBytes))
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine().foregroundStyle(Theme.Colors.border)
                    AxisValueLabel {
                        if let gigabytes = value.as(Double.self) {
                            Text(Int64(gigabytes * 1_000_000_000).formattedBytes)
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(Theme.Colors.textSecondary)
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: period == .week ? .weekOfYear : .month, count: period == .week ? 2 : 2)) { value in
                    AxisValueLabel(format: period == .week ? .dateTime.day().month(.abbreviated) : .dateTime.month(.abbreviated))
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            .frame(height: 170)
            .animation(Theme.spring, value: period)

            let total = buckets.reduce(Int64(0)) { $0 + $1.bytes }
            Text(period == .week
                 ? "Ostatnie 12 tygodni: \(total.formattedBytes)"
                 : "Ostatnie 12 miesięcy: \(total.formattedBytes)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.Colors.textSecondary)
        }
    }
}
