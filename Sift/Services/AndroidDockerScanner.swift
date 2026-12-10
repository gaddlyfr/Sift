import Foundation

/// Kategoria „Android, Gradle i Docker”: cache Gradle i Android Studio, emulatory AVD, dane Dockera.
extension CacheScanner {
    static let gradleCaches: [(name: String, path: String, selected: Bool)] = [
        ("Gradle — cache", ".gradle/caches", true),
        ("Gradle — pobrane wersje (wrapper)", ".gradle/wrapper/dists", true),
        ("Gradle — logi demona", ".gradle/daemon", true),
        ("Android — cache", ".android/cache", true),
        ("Kotlin — cache demona", "Library/Application Support/kotlin/daemon", true),
    ]

    /// Lokalizacje programu `docker` (Docker Desktop, Homebrew, OrbStack).
    static let dockerCandidates = [
        "/usr/local/bin/docker",
        "/opt/homebrew/bin/docker",
        "/Applications/Docker.app/Contents/Resources/bin/docker",
        "/Applications/OrbStack.app/Contents/MacOS/xbin/docker",
    ]

    func scanAndroidAndDocker() -> [CleanupItem] {
        var items: [CleanupItem] = []
        for cache in Self.gradleCaches {
            let url = homeDirectory.appending(path: cache.path)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            items.append(CleanupItem(url: url, name: cache.name, size: FileSizeCalculator.size(of: url), isSelected: cache.selected))
        }

        // Cache Android Studio: ~/Library/Caches/Google/AndroidStudio2024.1 itd.
        let googleCaches = homeDirectory.appending(path: "Library/Caches/Google")
        for url in FileSizeCalculator.children(of: googleCaches) where url.lastPathComponent.hasPrefix("AndroidStudio") {
            items.append(CleanupItem(url: url, name: "Android Studio — cache (\(url.lastPathComponent))",
                                     size: FileSizeCalculator.size(of: url), isSelected: true))
        }

        items += avdItems()
        if queriesSimulators, let docker = dockerItem() { items.append(docker) }
        return items
    }

    /// Emulatory Androida: katalog `<nazwa>.avd` + plik `<nazwa>.ini`. Domyślnie odznaczone.
    func avdItems() -> [CleanupItem] {
        let avdRoot = homeDirectory.appending(path: ".android/avd")
        return FileSizeCalculator.children(of: avdRoot)
            .filter { $0.pathExtension == "avd" }
            .map { url in
                let name = url.deletingPathExtension().lastPathComponent
                var item = CleanupItem(
                    url: url,
                    name: String(localized: "Emulator Androida: \(name.replacingOccurrences(of: "_", with: " "))"),
                    size: FileSizeCalculator.size(of: url),
                    isSelected: false,
                    note: String(localized: "Usunięcie skasuje emulator razem z jego danymi")
                )
                item.extraURLs = [avdRoot.appending(path: name + ".ini")]
                item.date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                return item
            }
    }

    /// Nieużywane obrazy, zatrzymane kontenery i cache budowania (`docker system prune -af`).
    /// Działa tylko, gdy Docker jest uruchomiony. Domyślnie odznaczone — obrazy trzeba będzie pobrać ponownie.
    func dockerItem() -> CleanupItem? {
        guard let docker = Self.dockerCandidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: docker)
        process.arguments = ["system", "df", "--format", "{{json .}}"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        let reclaimable = Self.parseDockerReclaimable(String(decoding: data, as: UTF8.self))
        guard reclaimable > 0 else { return nil }
        return CleanupItem(
            url: URL(fileURLWithPath: docker),
            name: String(localized: "Docker: nieużywane obrazy, kontenery i cache"),
            size: reclaimable,
            isSelected: false,
            action: .command(executable: docker, arguments: ["system", "prune", "-af"]),
            note: String(localized: "Wolumeny zostają. Nieużywane obrazy trzeba będzie pobrać ponownie")
        )
    }

    /// Sumuje pole `Reclaimable` z wyjścia `docker system df --format '{{json .}}'` (bez wolumenów).
    static func parseDockerReclaimable(_ output: String) -> Int64 {
        output.split(separator: "\n").reduce(Int64(0)) { total, line in
            guard let data = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let type = json["Type"] as? String, type != "Local Volumes",
                  let reclaimable = json["Reclaimable"] as? String else { return total }
            return total + parseDockerSize(reclaimable)
        }
    }

    /// „1.234GB (40%)” → bajty.
    static func parseDockerSize(_ text: String) -> Int64 {
        let token = text.split(separator: " ").first.map(String.init) ?? ""
        let units: [(String, Double)] = [("TB", 1e12), ("GB", 1e9), ("MB", 1e6), ("kB", 1e3), ("KB", 1e3), ("B", 1)]
        for (suffix, multiplier) in units where token.hasSuffix(suffix) {
            guard let value = Double(token.dropLast(suffix.count)) else { return 0 }
            return Int64(value * multiplier)
        }
        return 0
    }
}
