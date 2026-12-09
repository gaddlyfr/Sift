import Foundation
import Observation

@Observable
@MainActor
final class DashboardViewModel {
    private(set) var snapshot = SystemSnapshot()
    private(set) var cpuHistory: [Double] = []
    private(set) var hasLoaded = false

    private let monitor: SystemMonitoring
    private let interval: Duration
    private let historyLength = 30

    init(monitor: SystemMonitoring = SystemMonitor(), interval: Duration = .seconds(2)) {
        self.monitor = monitor
        self.interval = interval
    }

    /// Odświeża dane co `interval`, dopóki zadanie nie zostanie anulowane (np. zniknięcie widoku).
    func run() async {
        while !Task.isCancelled {
            await refresh()
            try? await Task.sleep(for: interval)
        }
    }

    func refresh() async {
        let next = await monitor.snapshot()
        snapshot = next
        hasLoaded = true
        cpuHistory.append(next.cpuUsage)
        if cpuHistory.count > historyLength {
            cpuHistory.removeFirst(cpuHistory.count - historyLength)
        }
    }
}
