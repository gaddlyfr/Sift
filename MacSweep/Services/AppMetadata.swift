import AppKit
import Foundation

/// Metadane pakietu `.app` odczytywane z Info.plist i Spotlight.
struct AppMetadata: Sendable {
    let url: URL
    let name: String
    let bundleID: String?
    let version: String?
    let lastUsedDate: Date?

    init?(appURL: URL) {
        guard appURL.pathExtension.lowercased() == "app" else { return nil }
        url = appURL
        let plistURL = appURL.appending(path: "Contents/Info.plist")
        let plist = (try? Data(contentsOf: plistURL))
            .flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] } ?? [:]
        bundleID = plist["CFBundleIdentifier"] as? String
        version = (plist["CFBundleShortVersionString"] as? String) ?? (plist["CFBundleVersion"] as? String)
        let displayName = (plist["CFBundleDisplayName"] as? String) ?? (plist["CFBundleName"] as? String)
        name = displayName?.isEmpty == false ? (displayName ?? "") : appURL.deletingPathExtension().lastPathComponent
        lastUsedDate = Self.lastUsedDate(of: appURL)
    }

    /// `kMDItemLastUsedDate` ze Spotlight.
    static func lastUsedDate(of url: URL) -> Date? {
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }

    var isAppleApp: Bool {
        bundleID.map(SafetyGuard.isAppleBundleID) ?? false
    }

    /// Wszystkie pakiety `.app` w podanych katalogach (także o jeden poziom głębiej, np. /Applications/Utilities).
    static func applicationBundles(in directories: [URL]) -> [URL] {
        var result: [URL] = []
        for directory in directories {
            for child in FileSizeCalculator.children(of: directory) {
                let isSymlink = (try? child.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? false
                guard !isSymlink else { continue }
                if child.pathExtension.lowercased() == "app" {
                    result.append(child)
                } else if (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    result += FileSizeCalculator.children(of: child).filter { $0.pathExtension.lowercased() == "app" }
                }
            }
        }
        return result
    }
}
