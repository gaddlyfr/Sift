import AppKit
import Foundation
import Observation
import ServiceManagement
import UserNotifications

/// Szybkie czyszczenie: tylko bezpieczne kategorie, zawsze do Kosza, bez pytania.
struct QuickCleaner: Sendable {
    static let safeCategories: [CleanupCategoryKind] = [.userCaches, .logs, .temporaryFiles, .browserCaches, .xcode, .devTools]

    var scanner: CacheScanning = CacheScanner()
    var trash: TrashServicing = TrashService()

    func run(safetyGuard: SafetyGuard) async -> CleanupReport {
        let options = ScanOptions(runningBundleIDs: safetyGuard.runningBundleIDs, safetyGuard: safetyGuard)
        let categories = await scanner.scan(categories: Self.safeCategories, options: options) { _ in }
        var report = CleanupReport()
        report.movedToTrash = true
        for category in categories {
            // Tylko elementy zaznaczone domyślnie (np. bez archiwów Xcode i uruchomionych przeglądarek).
            let items = category.items.filter(\.isSelected)
            guard !items.isEmpty else { continue }
            var partial = await trash.remove(items, mode: .trash, safetyGuard: safetyGuard, context: category.kind.safetyContext) { _ in }
            partial.byCategory[category.kind.rawValue, default: 0] += partial.freedBytes
            report.merge(partial)
        }
        report.date = Date()
        return report
    }
}

/// Praca w tle: monitor dla paska menu, ostrzeżenie o małej ilości miejsca, automatyczne czyszczenie.
@Observable
@MainActor
final class BackgroundService {
    private(set) var snapshot = SystemSnapshot()
    private(set) var isQuickCleaning = false
    private(set) var lastQuickClean: CleanupReport?

    private let settings: SettingsStore
    private let history: HistoryStore
    private let monitor = SystemMonitor()
    private var loop: Task<Void, Never>?
    private var lastLowSpaceWarning: Date?
    private var notificationDelegate: NotificationDelegate?
    var onOpenScan: (() -> Void)?

    nonisolated static let lowSpaceCategory = "SIFT_LOW_SPACE"
    nonisolated static let scanAction = "SIFT_SCAN"

    init(settings: SettingsStore, history: HistoryStore) {
        self.settings = settings
        self.history = history
    }

    var freeSpace: Int64 { snapshot.diskAvailable }

    func start() {
        guard loop == nil, !LegacyMigration.isRunningTests else { return }
        configureNotifications()
        loop = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                guard let self else { return }
                self.snapshot = await self.monitor.snapshot()
                // Co 5 minut: miejsce na dysku i harmonogram.
                if tick % 60 == 0 {
                    self.checkLowSpace()
                    await self.runScheduledCleanIfDue()
                }
                tick += 1
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    // MARK: Szybkie czyszczenie

    func quickClean(source: CleanupHistoryEntry.Source = .quickClean) async {
        guard !isQuickCleaning else { return }
        isQuickCleaning = true
        let report = await QuickCleaner().run(safetyGuard: settings.makeSafetyGuard())
        lastQuickClean = report
        history.record(report, source: source)
        isQuickCleaning = false
        snapshot = await monitor.snapshot()
    }

    // MARK: S5 — harmonogram

    static func isDue(interval: AutoCleanInterval, last: Date?, now: Date = Date()) -> Bool {
        guard let days = interval.days else { return false }
        guard let last else { return true }
        return now.timeIntervalSince(last) >= Double(days) * 86_400 - 3600
    }

    private func runScheduledCleanIfDue() async {
        let current = settings.settings
        guard Self.isDue(interval: current.autoClean, last: current.lastAutoClean) else { return }
        settings.settings.lastAutoClean = Date()
        await quickClean(source: .scheduled)
        if let report = lastQuickClean, report.freedBytes > 0 {
            notify(
                id: "sift-auto-clean",
                title: String(localized: "Sift posprzątał Maca"),
                body: String(localized: "Zwolniono \(report.freedBytes.formattedBytes). Pliki są w Koszu, gdybyś czegoś potrzebował."),
                category: nil
            )
        }
    }

    // MARK: S4 — mało miejsca

    static func isLowSpace(available: Int64, thresholdGB: Int) -> Bool {
        thresholdGB > 0 && available > 0 && available < Int64(thresholdGB) * 1_000_000_000
    }

    private func checkLowSpace() {
        let threshold = settings.settings.lowSpaceWarningGB
        guard Self.isLowSpace(available: snapshot.diskAvailable, thresholdGB: threshold) else { return }
        // Nie częściej niż raz na 6 godzin.
        if let last = lastLowSpaceWarning, Date().timeIntervalSince(last) < 6 * 3600 { return }
        lastLowSpaceWarning = Date()
        notify(
            id: "sift-low-space",
            title: String(localized: "Mało miejsca na dysku"),
            body: String(localized: "Zostało tylko \(snapshot.diskAvailable.formattedBytes). Kliknij, żeby przeskanować Maca."),
            category: Self.lowSpaceCategory
        )
    }

    // MARK: Powiadomienia

    func requestNotificationPermission() {
        guard !LegacyMigration.isRunningTests else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func configureNotifications() {
        let center = UNUserNotificationCenter.current()
        let scan = UNNotificationAction(identifier: Self.scanAction, title: String(localized: "Skanuj"), options: [.foreground])
        center.setNotificationCategories([UNNotificationCategory(identifier: Self.lowSpaceCategory, actions: [scan], intentIdentifiers: [])])
        let delegate = NotificationDelegate { [weak self] in
            Task { @MainActor in self?.onOpenScan?() }
        }
        notificationDelegate = delegate
        center.delegate = delegate
        if settings.settings.lowSpaceWarningGB > 0 || settings.settings.autoClean != .off {
            requestNotificationPermission()
        }
    }

    private func notify(id: String, title: String, body: String, category: String?) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if let category { content.categoryIdentifier = category }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    // MARK: Logowanie

    static var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Sift: logowanie — \(error.localizedDescription)")
            }
        }
    }
}

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    private let onScan: @Sendable () -> Void

    init(onScan: @escaping @Sendable () -> Void) {
        self.onScan = onScan
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if response.notification.request.content.categoryIdentifier == BackgroundService.lowSpaceCategory {
            onScan()
        }
    }
}
