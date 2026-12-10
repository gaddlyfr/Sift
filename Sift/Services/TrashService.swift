import Foundation

protocol TrashServicing: Sendable {
    func remove(
        _ items: [CleanupItem],
        mode: DeletionMode,
        safetyGuard: SafetyGuard,
        context: SafetyGuard.Context,
        progress: @escaping @Sendable (Double) -> Void
    ) async -> CleanupReport
}

/// Usuwa elementy — domyślnie do Kosza (`FileManager.trashItem`), trwale tylko na życzenie.
/// Każdy element najpierw sprawdza `SafetyGuard`; błędy są pomijane i trafiają do raportu.
struct TrashService: TrashServicing {
    typealias CommandRunner = @Sendable (String, [String]) async throws -> ShellRunner.Output

    var runCommand: CommandRunner = { try await ShellRunner.run($0, $1) }

    func remove(
        _ items: [CleanupItem],
        mode: DeletionMode,
        safetyGuard: SafetyGuard,
        context: SafetyGuard.Context,
        progress: @escaping @Sendable (Double) -> Void
    ) async -> CleanupReport {
        var report = CleanupReport()
        report.movedToTrash = mode == .trash
        let fileManager = FileManager.default

        for (index, item) in items.enumerated() {
            defer { progress(Double(index + 1) / Double(max(items.count, 1))) }

            switch item.action {
            case let .command(executable, arguments):
                do {
                    let output = try await runCommand(executable, arguments)
                    if output.succeeded {
                        report.freedBytes += item.size
                        report.removedCount += 1
                    } else {
                        report.failures.append(.init(path: item.name, reason: output.stderr.trimmingCharacters(in: .whitespacesAndNewlines)))
                    }
                } catch {
                    report.failures.append(.init(path: item.name, reason: error.localizedDescription))
                }
                continue

            case .remove, .removePermanently:
                let verdict = safetyGuard.evaluate(item.url, context: context)
                guard verdict == .allowed else {
                    report.failures.append(.init(path: item.url.path, reason: Self.describe(verdict)))
                    continue
                }
                // Element mógł zniknąć od czasu skanu — nic do zrobienia.
                guard fileManager.fileExists(atPath: item.url.path) || Self.isSymlink(item.url) else { continue }
                do {
                    if mode == .trash && item.action == .remove {
                        try fileManager.trashItem(at: item.url, resultingItemURL: nil)
                    } else {
                        try fileManager.removeItem(at: item.url)
                    }
                    report.freedBytes += item.size
                    report.removedCount += 1
                } catch {
                    report.failures.append(.init(path: item.url.path, reason: error.localizedDescription))
                    continue
                }
                for extra in item.extraURLs where safetyGuard.isAllowed(extra, context: context)
                    && fileManager.fileExists(atPath: extra.path) {
                    if mode == .trash && item.action == .remove {
                        try? fileManager.trashItem(at: extra, resultingItemURL: nil)
                    } else {
                        try? fileManager.removeItem(at: extra)
                    }
                }
            }
        }
        return report
    }

    private static func isSymlink(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true
    }

    static func describe(_ verdict: SafetyGuard.Verdict) -> String {
        switch verdict {
        case .allowed: return ""
        case let .blocked(reason):
            switch reason {
            case .notAbsolute: return String(localized: "Nieprawidłowa ścieżka")
            case .systemLocation: return String(localized: "Lokalizacja systemowa — chroniona")
            case .protectedRoot: return String(localized: "Katalog chroniony")
            case .protectedUserData: return String(localized: "Dane osobiste — chronione")
            case .appleApplication: return String(localized: "Aplikacja Apple — chroniona")
            case .runningApplication: return String(localized: "Aplikacja jest uruchomiona")
            case .userExclusion: return String(localized: "Wykluczone w ustawieniach")
            case .outsideAllowedRoots: return String(localized: "Poza dozwolonym obszarem")
            }
        }
    }
}
