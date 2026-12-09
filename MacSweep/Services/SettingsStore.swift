import Foundation
import Observation

@Observable
@MainActor
final class SettingsStore {
    var settings: AppSettings {
        didSet { save() }
    }

    private let defaults: UserDefaults
    private static let key = "MacSweep.settings"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            settings = decoded
        } else {
            settings = AppSettings()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: Self.key)
        }
    }

    /// Tworzy strażnika z aktualnymi wykluczeniami i listą uruchomionych aplikacji.
    func makeSafetyGuard() -> SafetyGuard {
        SafetyGuard(
            excludedPaths: settings.excludedPaths,
            excludedBundleIDs: Set(settings.excludedBundleIDs),
            runningBundleIDs: SafetyGuard.currentRunningBundleIDs()
        )
    }
}
