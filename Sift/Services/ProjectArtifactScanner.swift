import Foundation

/// Folder z plikami do odtworzenia w projekcie programistycznym (zależności, wyniki budowania).
struct ProjectArtifact: Identifiable, Hashable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        case nodeModules, pythonVenv, gradle, gradleBuild, swiftBuild, rustTarget, mavenTarget, cocoaPods, nextCache, dotnet, cmakeBuild

        var title: String {
            switch self {
            case .nodeModules: "node_modules"
            case .pythonVenv: String(localized: "Środowisko Pythona (venv)")
            case .gradle: String(localized: "Cache Gradle projektu (.gradle)")
            case .gradleBuild: String(localized: "Wynik budowania Gradle (build)")
            case .swiftBuild: String(localized: "Swift Package (.build)")
            case .rustTarget: String(localized: "Rust (target)")
            case .mavenTarget: String(localized: "Maven (target)")
            case .cocoaPods: "CocoaPods (Pods)"
            case .nextCache: String(localized: "Cache Next.js / Turbo / Parcel")
            case .dotnet: ".NET (bin, obj)"
            case .cmakeBuild: String(localized: "CMake / Python (build)")
            }
        }

        var symbol: String {
            switch self {
            case .nodeModules, .nextCache: "shippingbox"
            case .pythonVenv: "chevron.left.forwardslash.chevron.right"
            case .gradle, .gradleBuild: "hammer"
            case .swiftBuild: "swift"
            case .rustTarget, .mavenTarget, .cmakeBuild: "gearshape.2"
            case .cocoaPods: "cube"
            case .dotnet: "number"
            }
        }

        /// Jak odtworzyć folder.
        var restoreHint: String {
            switch self {
            case .nodeModules: "npm install"
            case .pythonVenv: "python3 -m venv"
            case .gradle, .gradleBuild: "./gradlew build"
            case .swiftBuild: "swift build"
            case .rustTarget: "cargo build"
            case .mavenTarget: "mvn package"
            case .cocoaPods: "pod install"
            case .nextCache: "npm run build"
            case .dotnet: "dotnet build"
            case .cmakeBuild: "cmake / pip"
            }
        }
    }

    var id: String { url.path }
    let url: URL
    let kind: Kind
    let projectURL: URL
    let size: Int64
    /// Ostatnia zmiana w projekcie (poza samymi folderami do odtworzenia).
    let lastActivity: Date?

    var projectName: String { projectURL.lastPathComponent }
}

/// Szuka w katalogu domowym folderów, które można bezpiecznie usunąć i odtworzyć jednym poleceniem.
struct ProjectArtifactScanner: Sendable {
    var maxDepth = 9
    static let skippedTopLevel: Set<String> = ["library", ".trash", "applications", "movies", "music", "pictures"]
    static let skippedNames: Set<String> = [".git", ".svn", ".hg", ".idea", ".vscode", ".cache", ".npm", ".cargo", ".rustup", ".gradle-home"]

    /// Rozpoznaje folder artefaktów na podstawie nazwy i plików obok niego.
    static func classify(_ url: URL, siblings: Set<String>) -> ProjectArtifact.Kind? {
        let name = url.lastPathComponent
        let fm = FileManager.default
        switch name {
        case "node_modules":
            return .nodeModules
        case "venv", ".venv", "env", ".env":
            return fm.fileExists(atPath: url.appending(path: "pyvenv.cfg").path) ? .pythonVenv : nil
        case ".gradle":
            return siblings.contains(where: { $0.hasPrefix("build.gradle") || $0.hasPrefix("settings.gradle") }) ? .gradle : nil
        case "build":
            if siblings.contains(where: { $0.hasPrefix("build.gradle") }) { return .gradleBuild }
            if siblings.contains("CMakeLists.txt") || siblings.contains("setup.py") || siblings.contains("pyproject.toml") { return .cmakeBuild }
            return nil
        case ".build":
            return siblings.contains("Package.swift") ? .swiftBuild : nil
        case "target":
            if siblings.contains("Cargo.toml") { return .rustTarget }
            if siblings.contains("pom.xml") { return .mavenTarget }
            return nil
        case "Pods":
            return siblings.contains("Podfile") ? .cocoaPods : nil
        case ".next", ".turbo", ".parcel-cache", ".nuxt", ".svelte-kit":
            return siblings.contains("package.json") ? .nextCache : nil
        case "bin", "obj":
            return siblings.contains(where: { $0.hasSuffix(".csproj") || $0.hasSuffix(".fsproj") }) ? .dotnet : nil
        default:
            return nil
        }
    }

    func scan(root: URL, safetyGuard: SafetyGuard, progress: @escaping @Sendable (Int) -> Void) async -> [ProjectArtifact] {
        let task = Task.detached(priority: .userInitiated) {
            var results: [ProjectArtifact] = []
            var visited = 0
            walk(root, depth: 0, root: root, safetyGuard: safetyGuard, results: &results, visited: &visited, progress: progress)
            return results.sorted { $0.size > $1.size }
        }
        return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    private func walk(_ directory: URL, depth: Int, root: URL, safetyGuard: SafetyGuard,
                      results: inout [ProjectArtifact], visited: inout Int, progress: @escaping @Sendable (Int) -> Void) {
        guard depth <= maxDepth, !Task.isCancelled else { return }
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey]
        guard let entries = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys)) else { return }
        visited += 1
        if visited % 200 == 0 { progress(visited) }
        let names = Set(entries.map(\.lastPathComponent))

        var artifactNames = Set<String>()
        var found: [(URL, ProjectArtifact.Kind)] = []
        var subdirectories: [URL] = []
        for entry in entries {
            guard let values = try? entry.resourceValues(forKeys: keys),
                  values.isDirectory == true, values.isSymbolicLink != true, values.isPackage != true else { continue }
            if let kind = Self.classify(entry, siblings: names) {
                found.append((entry, kind))
                artifactNames.insert(entry.lastPathComponent)
                continue
            }
            let name = entry.lastPathComponent
            if depth == 0, Self.skippedTopLevel.contains(name.lowercased()) { continue }
            if Self.skippedNames.contains(name) { continue }
            if name.hasPrefix(".") { continue }
            subdirectories.append(entry)
        }

        if !found.isEmpty {
            let activity = Self.lastActivity(in: directory, excluding: artifactNames)
            for (url, kind) in found where safetyGuard.isAllowed(url, context: .userSelectedFile) {
                let size = FileSizeCalculator.size(of: url)
                guard size > 0 else { continue }
                results.append(ProjectArtifact(url: url, kind: kind, projectURL: directory, size: size, lastActivity: activity))
            }
        }
        for subdirectory in subdirectories {
            walk(subdirectory, depth: depth + 1, root: root, safetyGuard: safetyGuard, results: &results, visited: &visited, progress: progress)
        }
    }

    /// Najnowsza data zmiany wśród plików projektu (pierwszy poziom + `.git/index`), bez folderów artefaktów.
    static func lastActivity(in project: URL, excluding: Set<String>) -> Date? {
        let fm = FileManager.default
        var dates: [Date] = []
        if let entries = try? fm.contentsOfDirectory(at: project, includingPropertiesForKeys: [.contentModificationDateKey]) {
            for entry in entries where !excluding.contains(entry.lastPathComponent) && entry.lastPathComponent != ".DS_Store" {
                if let date = (try? entry.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate {
                    dates.append(date)
                }
            }
        }
        let gitIndex = project.appending(path: ".git/index")
        if let date = (try? gitIndex.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate {
            dates.append(date)
        }
        return dates.max()
    }
}
