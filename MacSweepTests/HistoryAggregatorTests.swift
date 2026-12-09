import XCTest
@testable import MacSweep

final class HistoryAggregatorTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Warsaw")!
        calendar.firstWeekday = 2
        return calendar
    }()

    private func date(_ text: String) -> Date {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))!
    }

    private func entry(_ day: String, _ bytes: Int64) -> CleanupHistoryEntry {
        CleanupHistoryEntry(date: date(day), source: .smartScan, freedBytes: bytes, removedCount: 1, failedCount: 0, movedToTrash: true)
    }

    func testWeeklyBucketsIncludeEmptyWeeksAndSum() {
        let entries = [entry("2026-12-07", 100), entry("2026-12-09", 50), entry("2026-11-24", 30), entry("2025-01-01", 999)]
        let buckets = HistoryAggregator.buckets(for: entries, period: .week, count: 4, now: date("2026-12-09"), calendar: calendar)
        XCTAssertEqual(buckets.count, 4)
        XCTAssertEqual(buckets.map(\.bytes), [0, 30, 0, 150], "Tygodnie od 16.11 do 7.12; 24.11 w drugim; pusty tydzień = 0; stare wpisy poza zakresem")
        XCTAssertEqual(buckets.last?.count, 2)
        XCTAssertEqual(calendar.component(.weekday, from: buckets[0].start), 2, "Tydzień od poniedziałku")
    }

    func testMonthlyBuckets() {
        let entries = [entry("2026-12-01", 10), entry("2026-12-31", 20), entry("2026-10-15", 5)]
        let buckets = HistoryAggregator.buckets(for: entries, period: .month, count: 3, now: date("2026-12-09"), calendar: calendar)
        XCTAssertEqual(buckets.map(\.bytes), [5, 0, 30])
        XCTAssertEqual(calendar.component(.month, from: buckets[0].start), 10)
    }

    func testEmptyAndZeroCount() {
        XCTAssertTrue(HistoryAggregator.buckets(for: [], period: .week, count: 0).isEmpty)
        XCTAssertEqual(HistoryAggregator.buckets(for: [], period: .month, count: 12).count, 12)
    }
}
