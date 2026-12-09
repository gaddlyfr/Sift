import Foundation

/// Sumy zwolnionego miejsca w tygodniach lub miesiącach — dane do wykresu historii.
enum HistoryAggregator {
    enum Period: String, CaseIterable, Identifiable {
        case week, month
        var id: String { rawValue }
    }

    struct Bucket: Identifiable, Equatable {
        var id: Date { start }
        let start: Date
        let bytes: Int64
        let count: Int
    }

    /// Ostatnie `count` okresów (najstarszy pierwszy), także puste — wykres ma równe odstępy.
    static func buckets(
        for entries: [CleanupHistoryEntry],
        period: Period,
        count: Int,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [Bucket] {
        let component: Calendar.Component = period == .week ? .weekOfYear : .month
        guard count > 0, let current = calendar.dateInterval(of: component, for: now)?.start else { return [] }
        let starts = (0..<count).reversed().compactMap { calendar.date(byAdding: component, value: -$0, to: current) }
        var sums: [Date: (Int64, Int)] = [:]
        for entry in entries {
            guard let start = calendar.dateInterval(of: component, for: entry.date)?.start else { continue }
            let previous = sums[start] ?? (0, 0)
            sums[start] = (previous.0 + entry.freedBytes, previous.1 + 1)
        }
        return starts.map { Bucket(start: $0, bytes: sums[$0]?.0 ?? 0, count: sums[$0]?.1 ?? 0) }
    }
}
