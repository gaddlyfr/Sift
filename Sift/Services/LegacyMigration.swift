import Foundation

/// Jednorazowe przeniesienie danych z czasów, gdy aplikacja nazywała się „MacSweep” (com.local.macsweep, do 1.1.0).
enum LegacyMigration {
    static let oldBundleID = "com.local.macsweep"
    static let oldSettingsKey = "MacSweep.settings"
    static let newSettingsKey = "Sift.settings"
    static let oldDirectoryName = "MacSweep"
    static let flagKey = "migratedFromMacSweep"

    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// Kopiuje ustawienia (progi, wykluczenia), jeśli w nowej domenie jeszcze ich nie ma. Uruchamia się raz.
    @discardableResult
    static func migrateSettings(from old: UserDefaults?, to new: UserDefaults, flag: String = flagKey) -> Bool {
        guard !new.bool(forKey: flag) else { return false }
        defer { new.set(true, forKey: flag) }
        guard let old, new.object(forKey: newSettingsKey) == nil, let data = old.data(forKey: oldSettingsKey) else { return false }
        new.set(data, forKey: newSettingsKey)
        return true
    }

    /// Przenosi historię czyszczeń (katalog w Application Support), jeśli nowego katalogu jeszcze nie ma.
    @discardableResult
    static func migrateDirectory(from old: URL, to new: URL) -> Bool {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: old.path), !fileManager.fileExists(atPath: new.path) else { return false }
        try? fileManager.createDirectory(at: new.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? fileManager.moveItem(at: old, to: new)) != nil
    }

    static func runAll() {
        migrateSettings(from: UserDefaults(suiteName: oldBundleID), to: .standard)
        let history = HistoryStore.defaultDirectory
        migrateDirectory(from: history.deletingLastPathComponent().appending(path: oldDirectoryName), to: history)
    }
}
