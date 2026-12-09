import Foundation

/// Tymczasowy katalog testowy — testy plikowe NIGDY nie dotykają prawdziwego ~/Library.
final class TempDirectory {
    let url: URL

    init(prefix: String = "MacSweepTests") throws {
        url = FileManager.default.temporaryDirectory
            .resolvingSymlinksInPath()
            .appending(path: "\(prefix)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }

    func path(_ relative: String) -> URL {
        url.appending(path: relative)
    }

    @discardableResult
    func makeFile(_ relative: String, bytes: Int = 1024, modified: Date? = nil) throws -> URL {
        let file = path(relative)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0x41, count: bytes).write(to: file)
        if let modified {
            try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: file.path)
        }
        return file
    }

    @discardableResult
    func makeDirectory(_ relative: String) throws -> URL {
        let directory = path(relative)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    @discardableResult
    func makeApp(_ relative: String, bundleID: String, name: String? = nil, version: String = "1.0") throws -> URL {
        let app = path(relative)
        let contents = app.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents.appending(path: "MacOS"), withIntermediateDirectories: true)
        var plist: [String: Any] = ["CFBundleIdentifier": bundleID, "CFBundleShortVersionString": version]
        if let name { plist["CFBundleName"] = name }
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appending(path: "Info.plist"))
        try Data(repeating: 0, count: 4096).write(to: contents.appending(path: "MacOS/binary"))
        return app
    }
}
