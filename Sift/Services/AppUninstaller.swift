import Foundation

protocol AppUninstalling: Sendable {
    func installedApps() async -> [InstalledApp]
    func leftovers(for app: InstalledApp) async -> [Leftover]
}

/// Lista aplikacji i wyszukiwanie ich pozostałości po bundle id i nazwie.
struct AppUninstaller: AppUninstalling {
    let homeDirectory: URL
    let applicationDirectories: [URL]

    init(homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser, applicationDirectories: [URL]? = nil) {
        self.homeDirectory = homeDirectory
        self.applicationDirectories = applicationDirectories ?? [
            URL(fileURLWithPath: "/Applications"),
            homeDirectory.appending(path: "Applications"),
        ]
    }

    /// Katalogi przeszukiwane w poszukiwaniu pozostałości (względem katalogu domowego).
    static let leftoverLocations: [String] = [
        "Library/Application Support",
        "Library/Caches",
        "Library/Preferences",
        "Library/Preferences/ByHost",
        "Library/Containers",
        "Library/Group Containers",
        "Library/Saved Application State",
        "Library/Logs",
        "Library/HTTPStorages",
        "Library/WebKit",
        "Library/LaunchAgents",
    ]

    /// Zbyt ogólne nazwy, których nie dopasowujemy po samej nazwie aplikacji (ryzyko fałszywych trafień).
    static let genericNames: Set<String> = [
        "google", "microsoft", "adobe", "apple", "mozilla", "jetbrains", "app", "application", "helper",
        "updater", "update", "data", "cache", "caches", "logs", "preferences", "support", "default", "common", "shared",
    ]

    func installedApps() async -> [InstalledApp] {
        let bundles = AppMetadata.applicationBundles(in: applicationDirectories)
        return await withTaskGroup(of: InstalledApp?.self) { group in
            for bundle in bundles {
                group.addTask { AppMetadata(appURL: bundle).map(InstalledApp.init(metadata:)) }
            }
            var apps: [InstalledApp] = []
            for await app in group {
                if let app { apps.append(app) }
            }
            return apps.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    func leftovers(for app: InstalledApp) async -> [Leftover] {
        // Aplikacji Apple nie odinstalowujemy — nie szukamy też ich pozostałości.
        guard !app.isApple else { return [] }
        var results: [Leftover] = []
        var seen = Set<String>()
        for location in Self.leftoverLocations {
            let directory = homeDirectory.appending(path: location)
            for entry in FileSizeCalculator.children(of: directory) {
                let isSymlink = (try? entry.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
                guard !isSymlink, !seen.contains(entry.path) else { continue }
                let matched = Self.matches(entryName: entry.lastPathComponent, bundleID: app.bundleID, appName: app.name)
                    || (location == "Library/LaunchAgents" && Self.launchAgent(at: entry, references: app.url))
                guard matched else { continue }
                seen.insert(entry.path)
                results.append(Leftover(url: entry, location: location, size: FileSizeCalculator.size(of: entry)))
            }
        }
        return results.sorted { $0.size > $1.size }
    }

    /// Czy wpis w katalogu Library należy do aplikacji (dopasowanie po bundle id lub dokładnej nazwie).
    static func matches(entryName: String, bundleID: String?, appName: String) -> Bool {
        let entry = entryName.lowercased()

        if let bundleID = bundleID?.lowercased(), bundleID.split(separator: ".").count >= 2 {
            // com.example.app, com.example.app.plist, com.example.app.savedState, com.example.app.helper
            if entry == bundleID || entry.hasPrefix(bundleID + ".") { return true }
            // Group Containers: TEAMID.com.example.app, group.com.example.app
            if entry.hasSuffix("." + bundleID) { return true }
            if entry.hasPrefix("group." + bundleID) { return true }
        }

        let name = appName.lowercased().trimmingCharacters(in: .whitespaces)
        guard name.count >= 3, !genericNames.contains(name) else { return false }
        let stem = (entry as NSString).deletingPathExtension
        return entry == name || stem == name
    }

    /// Czy plik LaunchAgent uruchamia program z wnętrza pakietu aplikacji.
    static func launchAgent(at url: URL, references appURL: URL) -> Bool {
        guard url.pathExtension == "plist", let item = LaunchAgentParser.parse(url: url, scope: .userAgent) else { return false }
        let appPath = appURL.standardizedFileURL.path.lowercased()
        return item.executablePath.map { $0.lowercased().hasPrefix(appPath + "/") } ?? false
    }
}
