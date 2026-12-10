import Foundation

struct ScanOptions: Sendable {
    var oldDownloadsDays = 90
    var unusedAppsDays = 90
    var temporaryFilesMinAgeDays = 3
    var runningBundleIDs: Set<String> = []
    var safetyGuard: SafetyGuard
    var now = Date()
}

protocol CacheScanning: Sendable {
    func scan(
        categories: [CleanupCategoryKind],
        options: ScanOptions,
        progress: @escaping @Sendable (ScanProgress) -> Void
    ) async -> [CleanupCategory]
}

/// Skanuje cache, logi, pliki tymczasowe, przeglądarki, Xcode, narzędzia deweloperskie, Kosz,
/// stare pobrane pliki i nieużywane aplikacje. Każda kategoria skanowana jest równolegle.
struct CacheScanner: CacheScanning {
    let homeDirectory: URL
    let temporaryDirectory: URL
    let applicationDirectories: [URL]
    /// Pozwala wyłączyć wywołania `xcrun` w testach.
    var queriesSimulators = true

    init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        applicationDirectories: [URL]? = nil
    ) {
        self.homeDirectory = homeDirectory
        self.temporaryDirectory = temporaryDirectory
        self.applicationDirectories = applicationDirectories ?? [
            URL(fileURLWithPath: "/Applications"),
            homeDirectory.appending(path: "Applications"),
        ]
    }

    // MARK: Definicje

    struct BrowserCache: Sendable {
        let name: String
        let bundleIDs: [String]
        let paths: [String]
    }

    static let browsers: [BrowserCache] = [
        BrowserCache(name: "Safari", bundleIDs: ["com.apple.Safari"], paths: [
            "Library/Caches/com.apple.Safari",
            "Library/Containers/com.apple.Safari/Data/Library/Caches",
        ]),
        BrowserCache(name: "Google Chrome", bundleIDs: ["com.google.Chrome"], paths: ["Library/Caches/Google/Chrome"]),
        BrowserCache(name: "Firefox", bundleIDs: ["org.mozilla.firefox"], paths: ["Library/Caches/Firefox"]),
        BrowserCache(name: "Arc", bundleIDs: ["company.thebrowser.Browser"], paths: [
            "Library/Caches/Arc",
            "Library/Caches/company.thebrowser.Browser",
        ]),
        BrowserCache(name: "Microsoft Edge", bundleIDs: ["com.microsoft.edgemac"], paths: ["Library/Caches/Microsoft Edge"]),
        BrowserCache(name: "Brave", bundleIDs: ["com.brave.Browser"], paths: ["Library/Caches/BraveSoftware"]),
    ]

    static let devToolCaches: [(name: String, path: String)] = [
        ("Homebrew", "Library/Caches/Homebrew"),
        ("npm", ".npm/_cacache"),
        ("pip", "Library/Caches/pip"),
        ("Yarn", "Library/Caches/Yarn"),
        ("Yarn Berry", ".yarn/berry/cache"),
    ]

    static let xcodeCaches: [(name: String, path: String)] = [
        ("Swift Package Manager", "Library/Caches/org.swift.swiftpm"),
        ("CocoaPods", "Library/Caches/CocoaPods"),
    ]

    /// Cache, które nie trafiają do „Cache użytkownika” (mają własne kategorie lub są wrażliwe).
    static let userCacheExclusions: Set<String> = [
        "com.apple.safari", "google", "firefox", "arc", "company.thebrowser.browser", "microsoft edge",
        "braveSoftware".lowercased(), "homebrew", "pip", "yarn", "org.swift.swiftpm", "cocoapods",
        // Wrażliwe cache systemowe — iCloud, konta, rodzina.
        "com.apple.bird", "cloudkit", "com.apple.akd", "familycircle", "com.apple.ap.adprivacyd",
        "com.apple.homed", "com.apple.containermanagerd", "com.apple.nsurlsessiond",
    ]

    // MARK: Skanowanie

    func scan(
        categories: [CleanupCategoryKind] = CleanupCategoryKind.allCases,
        options: ScanOptions,
        progress: @escaping @Sendable (ScanProgress) -> Void
    ) async -> [CleanupCategory] {
        let total = Double(max(categories.count, 1))
        progress(ScanProgress(fraction: 0, message: String(localized: "Przygotowywanie skanowania…")))

        let results = await withTaskGroup(of: CleanupCategory.self) { group in
            for kind in categories {
                group.addTask { scanCategory(kind, options: options) }
            }
            var collected: [CleanupCategory] = []
            for await category in group {
                collected.append(category)
                progress(ScanProgress(
                    fraction: Double(collected.count) / total,
                    message: String(localized: "Przeskanowano: \(category.kind.title)")
                ))
            }
            return collected
        }

        let order = Dictionary(uniqueKeysWithValues: CleanupCategoryKind.allCases.enumerated().map { ($1, $0) })
        return results
            .map { category in
                var category = category
                // Tylko elementy, które strażnik pozwala usunąć, posortowane od największych.
                category.items = category.items
                    .filter { item in
                        if case .command = item.action { return true }
                        return options.safetyGuard.isAllowed(item.url, context: category.kind.safetyContext)
                    }
                    .sorted { $0.size > $1.size }
                return category
            }
            .filter { !$0.items.isEmpty }
            .sorted { (order[$0.kind] ?? 0) < (order[$1.kind] ?? 0) }
    }

    func scanCategory(_ kind: CleanupCategoryKind, options: ScanOptions) -> CleanupCategory {
        let items: [CleanupItem]
        switch kind {
        case .userCaches: items = scanUserCaches(options: options)
        case .logs: items = scanLogs()
        case .temporaryFiles: items = scanTemporaryFiles(options: options)
        case .browserCaches: items = scanBrowsers(options: options)
        case .xcode: items = scanXcode()
        case .devTools: items = scanDevTools()
        case .androidDocker: items = scanAndroidAndDocker()
        case .trash: items = scanTrash()
        case .oldDownloads: items = scanOldDownloads(options: options)
        case .unusedApps: items = scanUnusedApps(options: options)
        }
        return CleanupCategory(kind: kind, items: items.filter { $0.size > 0 })
    }

    // MARK: Kategorie

    private func home(_ relative: String) -> URL {
        homeDirectory.appending(path: relative)
    }

    private func item(_ url: URL, name: String? = nil, selected: Bool = true, note: String? = nil) -> CleanupItem {
        CleanupItem(
            url: url,
            name: name ?? url.lastPathComponent,
            size: FileSizeCalculator.size(of: url),
            isSelected: selected,
            note: note
        )
    }

    private func isRunning(_ name: String, options: ScanOptions) -> Bool {
        let lowered = name.lowercased()
        return options.runningBundleIDs.contains { $0.lowercased() == lowered }
    }

    func scanUserCaches(options: ScanOptions) -> [CleanupItem] {
        FileSizeCalculator.children(of: home("Library/Caches"))
            .filter { !Self.userCacheExclusions.contains($0.lastPathComponent.lowercased()) }
            .map { url in
                let running = isRunning(url.lastPathComponent, options: options)
                return item(url, selected: !running, note: running ? String(localized: "Aplikacja jest uruchomiona") : nil)
            }
    }

    func scanLogs() -> [CleanupItem] {
        FileSizeCalculator.children(of: home("Library/Logs")).flatMap { url -> [CleanupItem] in
            // Raporty awarii rozbijamy na pojedyncze pliki, żeby nie usuwać samego katalogu systemowego.
            if url.lastPathComponent == "DiagnosticReports" {
                return FileSizeCalculator.children(of: url).map { item($0) }
            }
            return [item(url)]
        }
    }

    func scanTemporaryFiles(options: ScanOptions) -> [CleanupItem] {
        let cutoff = options.now.addingTimeInterval(-Double(options.temporaryFilesMinAgeDays) * 86_400)
        return FileSizeCalculator.children(of: temporaryDirectory).compactMap { url in
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            guard let date, date < cutoff else { return nil }
            var result = item(url)
            result.date = date
            return result
        }
    }

    func scanBrowsers(options: ScanOptions) -> [CleanupItem] {
        Self.browsers.flatMap { browser -> [CleanupItem] in
            let running = browser.bundleIDs.contains { id in options.runningBundleIDs.contains { $0.lowercased() == id.lowercased() } }
            return browser.paths.compactMap { relative in
                let url = home(relative)
                guard FileManager.default.fileExists(atPath: url.path) else { return nil }
                let suffix = relative.contains("Containers") ? " " + String(localized: "(kontener)") : ""
                return item(
                    url,
                    name: browser.name + suffix,
                    selected: !running,
                    note: running ? String(localized: "Przeglądarka jest uruchomiona — zamknij ją przed czyszczeniem") : nil
                )
            }
        }
    }

    func scanXcode() -> [CleanupItem] {
        var items: [CleanupItem] = []
        let derivedData = home("Library/Developer/Xcode/DerivedData")
        items += FileSizeCalculator.children(of: derivedData).map { item($0, name: "DerivedData: \($0.lastPathComponent)") }

        let archives = home("Library/Developer/Xcode/Archives")
        items += FileSizeCalculator.children(of: archives).map {
            item($0, name: String(localized: "Archiwum: \($0.lastPathComponent)"), selected: false,
                 note: String(localized: "Archiwa zawierają symbole do analizy awarii — usuń tylko, jeśli ich nie potrzebujesz"))
        }

        for cache in Self.xcodeCaches {
            let url = home(cache.path)
            if FileManager.default.fileExists(atPath: url.path) {
                items.append(item(url, name: cache.name))
            }
        }

        if queriesSimulators, let simulators = unavailableSimulatorsItem() {
            items.append(simulators)
        }
        return items
    }

    /// Niedostępne symulatory: rozmiar ich katalogów + polecenie `xcrun simctl delete unavailable`.
    private func unavailableSimulatorsItem() -> CleanupItem? {
        let devicesRoot = home("Library/Developer/CoreSimulator/Devices")
        // Bez zainstalowanego Xcode `xcrun` wyświetliłby okno instalacji narzędzi — sprawdzamy najpierw.
        guard FileManager.default.fileExists(atPath: devicesRoot.path),
              FileManager.default.fileExists(atPath: "/usr/bin/xcrun") else { return nil }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        process.arguments = ["simctl", "list", "devices", "unavailable", "-j"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }

        let udids = Self.parseUnavailableSimulatorUDIDs(data)
        guard !udids.isEmpty else { return nil }
        let size = udids.reduce(Int64(0)) { $0 + FileSizeCalculator.size(of: devicesRoot.appending(path: $1)) }
        return CleanupItem(
            url: devicesRoot,
            name: String(localized: "Niedostępne symulatory (\(udids.count))"),
            size: size,
            isSelected: true,
            action: .command(executable: "/usr/bin/xcrun", arguments: ["simctl", "delete", "unavailable"])
        )
    }

    static func parseUnavailableSimulatorUDIDs(_ data: Data) -> [String] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let devices = json["devices"] as? [String: [[String: Any]]] else { return [] }
        return devices.values.flatMap { $0 }.compactMap { $0["udid"] as? String }
    }

    func scanDevTools() -> [CleanupItem] {
        Self.devToolCaches.compactMap { cache in
            let url = home(cache.path)
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return item(url, name: cache.name)
        }
    }

    func scanTrash() -> [CleanupItem] {
        FileSizeCalculator.children(of: home(".Trash")).map { url in
            var result = item(url)
            result.action = .removePermanently
            return result
        }
    }

    func scanOldDownloads(options: ScanOptions) -> [CleanupItem] {
        let cutoff = options.now.addingTimeInterval(-Double(options.oldDownloadsDays) * 86_400)
        return FileSizeCalculator.children(of: home("Downloads")).compactMap { url in
            let values = try? url.resourceValues(forKeys: [.contentAccessDateKey, .contentModificationDateKey, .addedToDirectoryDateKey])
            // Najnowsza ze znanych dat — plik jest „stary” tylko, jeśli żadna z nich nie jest świeża.
            let dates = [values?.addedToDirectoryDate, values?.contentModificationDate].compactMap { $0 }
            guard let newest = dates.max(), newest < cutoff else { return nil }
            var result = item(url, selected: false)
            result.date = newest
            return result
        }
    }

    func scanUnusedApps(options: ScanOptions) -> [CleanupItem] {
        let cutoff = options.now.addingTimeInterval(-Double(options.unusedAppsDays) * 86_400)
        return AppMetadata.applicationBundles(in: applicationDirectories).compactMap { url in
            guard let metadata = AppMetadata(appURL: url),
                  !metadata.isAppleApp,
                  let lastUsed = metadata.lastUsedDate, lastUsed < cutoff else { return nil }
            if let bundleID = metadata.bundleID, options.runningBundleIDs.contains(bundleID) { return nil }
            var result = item(url, name: metadata.name, selected: false)
            result.date = lastUsed
            return result
        }
    }
}
