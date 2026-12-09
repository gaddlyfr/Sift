import Foundation

/// Parsuje pliki plist agentów i demonów launchd.
enum LaunchAgentParser {
    static func parse(url: URL, scope: LaunchItem.Scope) -> LaunchItem? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return parse(data: data, url: url, scope: scope)
    }

    static func parse(data: Data, url: URL, scope: LaunchItem.Scope) -> LaunchItem? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        let label = (plist["Label"] as? String) ?? url.deletingPathExtension().lastPathComponent
        let program = plist["Program"] as? String
        let arguments = (plist["ProgramArguments"] as? [Any])?.compactMap { $0 as? String } ?? []
        guard program != nil || !arguments.isEmpty else { return nil }

        // KeepAlive może być wartością logiczną albo słownikiem warunków.
        let keepAlive: Bool
        switch plist["KeepAlive"] {
        case let value as Bool: keepAlive = value
        case let value as [String: Any]: keepAlive = !value.isEmpty
        default: keepAlive = false
        }

        return LaunchItem(
            url: url,
            label: label,
            program: program,
            arguments: arguments,
            runAtLoad: plist["RunAtLoad"] as? Bool ?? false,
            keepAlive: keepAlive,
            disabledInPlist: plist["Disabled"] as? Bool ?? false,
            scope: scope
        )
    }

    /// Wszystkie pliki `.plist` w katalogu.
    static func items(in directory: URL, scope: LaunchItem.Scope) -> [LaunchItem] {
        FileSizeCalculator.children(of: directory)
            .filter { $0.pathExtension == "plist" }
            .compactMap { parse(url: $0, scope: scope) }
            .sorted { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }
    }

    /// Etykiety z wyjścia `launchctl list` (kolumny: PID, Status, Label).
    static func parseLaunchctlList(_ output: String) -> Set<String> {
        var labels = Set<String>()
        for line in output.split(separator: "\n").dropFirst() {
            let columns = line.split(separator: "\t", omittingEmptySubsequences: false)
            if columns.count >= 3 {
                labels.insert(String(columns[2]).trimmingCharacters(in: .whitespaces))
            }
        }
        return labels
    }

    /// Wyjście `launchctl print-disabled gui/<uid>`: linie `"label" => disabled|enabled|true|false`.
    static func parsePrintDisabled(_ output: String) -> [String: Bool] {
        var result: [String: Bool] = [:]
        for line in output.split(separator: "\n") {
            let parts = line.components(separatedBy: "=>")
            guard parts.count == 2 else { continue }
            let label = parts[0].trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            let value = parts[1].trimmingCharacters(in: .whitespaces).lowercased()
            guard !label.isEmpty else { continue }
            if value == "disabled" || value == "true" {
                result[label] = true
            } else if value == "enabled" || value == "false" {
                result[label] = false
            }
        }
        return result
    }
}
