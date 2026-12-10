import Foundation

/// Dostępna aktualizacja aplikacji lub programu.
struct AppUpdate: Identifiable, Hashable, Sendable {
    enum Source: String, Sendable {
        case sparkle, homebrewCask, homebrewFormula, github

        var title: String {
            switch self {
            case .sparkle: String(localized: "Aktualizacje w aplikacji")
            case .homebrewCask: "Homebrew (cask)"
            case .homebrewFormula: "Homebrew"
            case .github: "GitHub"
            }
        }
    }

    var id: String { source.rawValue + ":" + name }
    let name: String
    let installed: String
    let available: String
    let source: Source
    let appURL: URL?
    /// Strona wydania (GitHub) albo plik do pobrania (Sparkle).
    let link: URL?
}

/// Porównywanie wersji „1.10.2” > „1.9”. Ignoruje przedrostek „v” i dopiski po myślniku/podkreśleniu.
enum VersionComparator {
    static func components(_ version: String) -> [Int] {
        var text = version.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("v") || text.hasPrefix("V") { text.removeFirst() }
        let core = text.split(whereSeparator: { $0 == "-" || $0 == "_" || $0 == " " || $0 == "+" }).first.map(String.init) ?? text
        return core.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
    }

    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = components(candidate), b = components(current)
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0
            let y = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return false
    }
}

/// Czyta kanał Sparkle (appcast RSS) i zwraca najnowszą wersję.
final class AppcastParser: NSObject, XMLParserDelegate {
    struct Entry: Equatable { var shortVersion: String?; var version: String?; var url: URL? }

    private var entries: [Entry] = []
    private var current: Entry?
    private var text = ""

    static func parse(_ data: Data) -> [Entry] {
        let delegate = AppcastParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldProcessNamespaces = false
        parser.parse()
        return delegate.entries
    }

    /// Najnowszy wpis (po wersji wyświetlanej, a gdy jej brak — po numerze kompilacji).
    static func latest(_ entries: [Entry]) -> Entry? {
        entries.max { a, b in
            let av = a.shortVersion ?? a.version ?? "0", bv = b.shortVersion ?? b.version ?? "0"
            return VersionComparator.isNewer(bv, than: av)
        }
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if name == "item" { current = Entry() }
        if name == "enclosure", current != nil {
            if let short = attributes["sparkle:shortVersionString"] { current?.shortVersion = short }
            if let version = attributes["sparkle:version"] { current?.version = version }
            if let url = attributes["url"] { current?.url = URL(string: url) }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "sparkle:shortVersionString": if !value.isEmpty { current?.shortVersion = value }
        case "sparkle:version": if !value.isEmpty { current?.version = value }
        case "item":
            if let current { entries.append(current) }
            current = nil
        default: break
        }
    }
}

/// Sprawdza aktualizacje: aplikacje ze Sparkle, Homebrew i moje aplikacje z GitHuba.
/// Łączy się z internetem — dlatego działa tylko po włączeniu w ustawieniach.
struct AppUpdateChecker: Sendable {
    var applicationDirectories = [URL(fileURLWithPath: "/Applications"),
                                  FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications")]

    static let brewCandidates = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]

    /// Moje aplikacje: bundle id → repozytorium z wydaniami.
    static let githubApps: [String: String] = [
        "com.local.sift": "gaddlyfr/Sift",
        "com.local.lumen": "gaddlyfr/Lumen",
        "com.local.period": "gaddlyfr/Period",
        "com.local.flurry": "gaddlyfr/Flurry",
        "com.local.orbit": "gaddlyfr/Orbit",
    ]

    static var brewPath: String? { brewCandidates.first { FileManager.default.isExecutableFile(atPath: $0) } }

    func check() async -> [AppUpdate] {
        async let sparkle = checkSparkleAndGitHub()
        async let brew = checkHomebrew()
        let all = await sparkle + brew
        // Aplikacja z Homebrew i ze Sparkle jednocześnie — pokazujemy raz (wpis Homebrew ma przycisk aktualizacji).
        let caskNames = Set(all.filter { $0.source == .homebrewCask }.map { $0.name.lowercased() })
        return all.filter { !($0.source == .sparkle && caskNames.contains($0.name.lowercased().replacingOccurrences(of: " ", with: "-"))) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func checkSparkleAndGitHub() async -> [AppUpdate] {
        let apps = AppMetadata.applicationBundles(in: applicationDirectories)
        return await withTaskGroup(of: AppUpdate?.self) { group in
            for url in apps {
                group.addTask { await checkApp(url) }
            }
            var result: [AppUpdate] = []
            for await update in group { if let update { result.append(update) } }
            return result
        }
    }

    private func checkApp(_ url: URL) async -> AppUpdate? {
        guard let data = try? Data(contentsOf: url.appending(path: "Contents/Info.plist")),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        let name = (plist["CFBundleDisplayName"] as? String) ?? (plist["CFBundleName"] as? String) ?? url.deletingPathExtension().lastPathComponent
        let short = plist["CFBundleShortVersionString"] as? String
        let build = plist["CFBundleVersion"] as? String

        if let bundleID = plist["CFBundleIdentifier"] as? String, let repo = Self.githubApps[bundleID], let short {
            guard let latest = await Self.latestGitHubRelease(repo), VersionComparator.isNewer(latest, than: short) else { return nil }
            return AppUpdate(name: name, installed: short, available: latest.trimmingCharacters(in: CharacterSet(charactersIn: "v")),
                             source: .github, appURL: url, link: URL(string: "https://github.com/\(repo)/releases/latest"))
        }

        guard let feed = (plist["SUFeedURL"] as? String).flatMap(URL.init(string:)), feed.scheme == "https" else { return nil }
        guard let (feedData, response) = try? await URLSession.shared.data(for: URLRequest(url: feed, timeoutInterval: 10)),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let latest = AppcastParser.latest(AppcastParser.parse(feedData)) else { return nil }
        let isNewer: Bool
        let available: String
        if let latestShort = latest.shortVersion, let short {
            isNewer = VersionComparator.isNewer(latestShort, than: short)
            available = latestShort
        } else if let latestBuild = latest.version, let build {
            isNewer = VersionComparator.isNewer(latestBuild, than: build)
            available = latest.shortVersion ?? latestBuild
        } else {
            return nil
        }
        guard isNewer else { return nil }
        return AppUpdate(name: name, installed: short ?? build ?? "?", available: available, source: .sparkle, appURL: url, link: latest.url)
    }

    static func latestGitHubRelease(_ repo: String) async -> String? {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return json["tag_name"] as? String
    }

    func checkHomebrew() async -> [AppUpdate] {
        guard let brew = Self.brewPath,
              let output = try? await ShellRunner.run(brew, ["outdated", "--json=v2"], environment: ["HOMEBREW_NO_AUTO_UPDATE": "1"]),
              output.succeeded else { return [] }
        return Self.parseBrewOutdated(Data(output.stdout.utf8))
    }

    static func parseBrewOutdated(_ data: Data) -> [AppUpdate] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        func entries(_ key: String, _ source: AppUpdate.Source) -> [AppUpdate] {
            (json[key] as? [[String: Any]] ?? []).compactMap { item in
                guard let name = item["name"] as? String, let current = item["current_version"] as? String else { return nil }
                if item["pinned"] as? Bool == true { return nil }
                let installed = (item["installed_versions"] as? [String])?.last ?? "?"
                return AppUpdate(name: name, installed: installed, available: current, source: source, appURL: nil, link: nil)
            }
        }
        return entries("casks", .homebrewCask) + entries("formulae", .homebrewFormula)
    }

    /// `brew upgrade [--cask] <nazwa>` (albo wszystko, gdy `names` jest puste).
    static func upgrade(_ updates: [AppUpdate]) async -> ShellRunner.Output? {
        guard let brew = brewPath else { return nil }
        let casks = updates.filter { $0.source == .homebrewCask }.map(\.name)
        let formulae = updates.filter { $0.source == .homebrewFormula }.map(\.name)
        var last: ShellRunner.Output?
        let env = ["HOMEBREW_NO_AUTO_UPDATE": "1", "HOMEBREW_NO_ENV_HINTS": "1"]
        if !formulae.isEmpty { last = try? await ShellRunner.run(brew, ["upgrade"] + formulae, environment: env) }
        if !casks.isEmpty { last = try? await ShellRunner.run(brew, ["upgrade", "--cask"] + casks, environment: env) }
        return last
    }
}
