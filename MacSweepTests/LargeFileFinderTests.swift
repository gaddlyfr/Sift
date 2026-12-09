import XCTest
@testable import MacSweep

final class LargeFileFinderTests: XCTestCase {
    func testFindsAndClassifiesLargeFiles() async throws {
        let temp = try TempDirectory()
        let home = temp.path("home")
        try temp.makeFile("home/Movies/film.mov", bytes: 300_000)
        try temp.makeFile("home/Downloads/backup.zip", bytes: 250_000)
        try temp.makeFile("home/Downloads/installer.dmg", bytes: 200_000)
        try temp.makeFile("home/Desktop/data.raw", bytes: 150_000)
        try temp.makeFile("home/Desktop/small.txt", bytes: 10)
        // Pomijane: ~/Library, Kosz, ukryte, wnętrze pakietów, chronione dane, symlinki.
        try temp.makeFile("home/Library/Caches/big.bin", bytes: 300_000)
        try temp.makeFile("home/.Trash/big.bin", bytes: 300_000)
        try temp.makeFile("home/.hidden/big.bin", bytes: 300_000)
        try temp.makeFile("home/Pictures/Photos Library.photoslibrary/originals/a.heic", bytes: 300_000)
        try temp.makeApp("home/Applications/Big.app", bundleID: "com.example.big")
        try temp.makeFile("home/Applications/Big.app/Contents/Resources/huge.bin", bytes: 300_000)
        try FileManager.default.createSymbolicLink(at: temp.path("home/link-outside"), withDestinationURL: temp.path("outside"))
        try temp.makeFile("outside/elsewhere.bin", bytes: 300_000)

        let guardian = SafetyGuard(homeDirectory: home, extraAllowedRoots: [])
        let files = await LargeFileFinder().find(in: home, minimumSize: 100_000, safetyGuard: guardian) { _ in }
        let names = files.map(\.url.lastPathComponent)

        XCTAssertEqual(names, ["film.mov", "backup.zip", "installer.dmg", "data.raw"], "Posortowane malejąco wg rozmiaru")
        XCTAssertEqual(files.map(\.kind), [.video, .archive, .diskImage, .other])
    }

    func testClassification() {
        XCTAssertEqual(LargeFile.Kind.classify(URL(fileURLWithPath: "/a/x.mp4")), .video)
        XCTAssertEqual(LargeFile.Kind.classify(URL(fileURLWithPath: "/a/x.iso")), .diskImage)
        XCTAssertEqual(LargeFile.Kind.classify(URL(fileURLWithPath: "/a/x.tar.gz")), .archive)
        XCTAssertEqual(LargeFile.Kind.classify(URL(fileURLWithPath: "/a/x.psd")), .other)
    }
}
