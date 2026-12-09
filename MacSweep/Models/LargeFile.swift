import Foundation
import UniformTypeIdentifiers

struct LargeFile: Identifiable, Hashable, Sendable {
    enum Kind: String, CaseIterable, Sendable {
        case video, archive, diskImage, other

        var title: String {
            switch self {
            case .video: String(localized: "Wideo")
            case .archive: String(localized: "Archiwa")
            case .diskImage: String(localized: "Obrazy dysków")
            case .other: String(localized: "Inne")
            }
        }

        var symbol: String {
            switch self {
            case .video: "film"
            case .archive: "doc.zipper"
            case .diskImage: "opticaldiscdrive"
            case .other: "doc"
            }
        }

        static let diskImageExtensions: Set<String> = ["dmg", "iso", "img", "sparseimage", "sparsebundle", "toast", "cdr", "vmdk", "qcow2", "vdi"]
        static let archiveExtensions: Set<String> = ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "zst", "pkg", "xip"]

        static func classify(_ url: URL) -> Kind {
            let ext = url.pathExtension.lowercased()
            if diskImageExtensions.contains(ext) { return .diskImage }
            if archiveExtensions.contains(ext) { return .archive }
            if let type = UTType(filenameExtension: ext) {
                if type.conforms(to: .diskImage) { return .diskImage }
                if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
                if type.conforms(to: .archive) { return .archive }
            }
            return .other
        }
    }

    var id: String { url.path }
    let url: URL
    let size: Int64
    let kind: Kind
    let modified: Date?
}
