import Foundation

/// Podsumowanie roku na podstawie historii czyszczeń („Twój rok z Sift”).
struct YearReport: Equatable, Sendable {
    let year: Int
    let totalFreed: Int64
    let operations: Int
    let removedItems: Int
    let biggest: CleanupHistoryEntry?
    /// Zwolnione miejsce w kolejnych miesiącach (12 wartości).
    let monthly: [Int64]
    /// Kategorie Smart Scan od największej.
    let topCategories: [(kind: CleanupCategoryKind, bytes: Int64)]
    /// Narzędzia (źródła) od najczęściej używanego.
    let topSources: [(source: CleanupHistoryEntry.Source, count: Int)]
    /// Najdłuższa seria kolejnych tygodni z czyszczeniem.
    let longestWeekStreak: Int

    var bestMonth: Int? {
        guard let max = monthly.max(), max > 0 else { return nil }
        return monthly.firstIndex(of: max)
    }

    static func == (lhs: YearReport, rhs: YearReport) -> Bool {
        lhs.year == rhs.year && lhs.totalFreed == rhs.totalFreed && lhs.operations == rhs.operations && lhs.monthly == rhs.monthly
    }

    /// Porównania, żeby liczba coś mówiła.
    struct Equivalent: Identifiable { let id: String; let symbol: String; let count: Int; let label: String }

    var equivalents: [Equivalent] {
        let bytes = Double(totalFreed)
        return [
            Equivalent(id: "photo", symbol: "photo", count: Int(bytes / 3_000_000), label: String(localized: "zdjęć z iPhone'a")),
            Equivalent(id: "song", symbol: "music.note", count: Int(bytes / 8_000_000), label: String(localized: "piosenek MP3")),
            Equivalent(id: "movie", symbol: "film", count: Int(bytes / 15_000_000_000), label: String(localized: "filmów 4K")),
        ].filter { $0.count > 0 }
    }

    static func years(in entries: [CleanupHistoryEntry], calendar: Calendar = .current) -> [Int] {
        Array(Set(entries.map { calendar.component(.year, from: $0.date) })).sorted(by: >)
    }

    static func build(year: Int, entries all: [CleanupHistoryEntry], calendar: Calendar = .current) -> YearReport {
        let entries = all.filter { calendar.component(.year, from: $0.date) == year }
        var monthly = [Int64](repeating: 0, count: 12)
        var categories: [String: Int64] = [:]
        var sources: [CleanupHistoryEntry.Source: Int] = [:]
        var weeks = Set<Int>()
        for entry in entries {
            monthly[calendar.component(.month, from: entry.date) - 1] += entry.freedBytes
            categories.merge(entry.categories ?? [:], uniquingKeysWith: +)
            sources[entry.source, default: 0] += 1
            if entry.freedBytes > 0 {
                let week = calendar.component(.weekOfYear, from: entry.date)
                let weekYear = calendar.component(.yearForWeekOfYear, from: entry.date)
                weeks.insert(weekYear * 100 + week)
            }
        }
        // Najdłuższa seria kolejnych tygodni.
        let sortedWeeks = weeks.sorted()
        var longest = 0, run = 0, previous: Int?
        for week in sortedWeeks {
            if let previous, Self.isNextWeek(week, after: previous) { run += 1 } else { run = 1 }
            longest = max(longest, run)
            previous = week
        }

        return YearReport(
            year: year,
            totalFreed: entries.reduce(0) { $0 + $1.freedBytes },
            operations: entries.count,
            removedItems: entries.reduce(0) { $0 + $1.removedCount },
            biggest: entries.max { $0.freedBytes < $1.freedBytes },
            monthly: monthly,
            topCategories: categories.compactMap { key, value in CleanupCategoryKind(rawValue: key).map { ($0, value) } }
                .filter { $0.1 > 0 }
                .sorted { $0.1 > $1.1 },
            topSources: sources.map { ($0.key, $0.value) }.sorted { $0.1 > $1.1 },
            longestWeekStreak: longest
        )
    }

    /// Klucz tygodnia to rok·100 + numer tygodnia; przejście 52/53 → 1 następnego roku też jest kolejnym tygodniem.
    static func isNextWeek(_ week: Int, after previous: Int) -> Bool {
        if week == previous + 1 { return true }
        let (py, pw) = (previous / 100, previous % 100)
        let (wy, ww) = (week / 100, week % 100)
        return wy == py + 1 && ww == 1 && pw >= 52
    }
}
