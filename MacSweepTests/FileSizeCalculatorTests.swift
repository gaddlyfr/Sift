import XCTest
@testable import MacSweep

final class FileSizeCalculatorTests: XCTestCase {
    func testSumsNestedFiles() throws {
        let temp = try TempDirectory()
        try temp.makeFile("dir/a.bin", bytes: 10_000)
        try temp.makeFile("dir/nested/b.bin", bytes: 20_000)
        let size = FileSizeCalculator.size(of: temp.path("dir"))
        // Rozmiar zaalokowany jest zaokrąglany do bloków — co najmniej suma bajtów.
        XCTAssertGreaterThanOrEqual(size, 30_000)
        XCTAssertLessThan(size, 30_000 + 64 * 1024)
    }

    func testDoesNotFollowSymlinks() throws {
        let temp = try TempDirectory()
        try temp.makeFile("outside/huge.bin", bytes: 500_000)
        try temp.makeFile("scanned/small.bin", bytes: 1000)
        try FileManager.default.createSymbolicLink(at: temp.path("scanned/link"), withDestinationURL: temp.path("outside"))
        let size = FileSizeCalculator.size(of: temp.path("scanned"))
        XCTAssertLessThan(size, 100_000, "Symlink do katalogu spoza skanowanego obszaru nie może być liczony")
        XCTAssertEqual(FileSizeCalculator.size(of: temp.path("scanned/link")), 0)
    }

    func testMissingFileHasZeroSize() {
        XCTAssertEqual(FileSizeCalculator.size(of: URL(fileURLWithPath: "/nonexistent/\(UUID().uuidString)")), 0)
    }

    func testUnreadableDirectoryDoesNotCrash() throws {
        let temp = try TempDirectory()
        try temp.makeFile("dir/ok.bin", bytes: 5000)
        let locked = try temp.makeDirectory("dir/locked")
        try temp.makeFile("dir/locked/secret.bin", bytes: 5000)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: locked.path) }
        XCTAssertGreaterThanOrEqual(FileSizeCalculator.size(of: temp.path("dir")), 5000)
    }

    func testChildrenSkipsDSStore() throws {
        let temp = try TempDirectory()
        try temp.makeFile("d/.DS_Store")
        try temp.makeFile("d/.hidden")
        try temp.makeFile("d/visible")
        let names = Set(FileSizeCalculator.children(of: temp.path("d")).map(\.lastPathComponent))
        XCTAssertEqual(names, [".hidden", "visible"])
    }
}
