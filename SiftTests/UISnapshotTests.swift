import AppKit
import SwiftUI
import XCTest
@testable import Sift

/// Zrzuty ekranów interfejsu do PNG — do przeglądania wyglądu bez klikania po aplikacji.
/// Uruchamiane tylko na żądanie: `TEST_RUNNER_UI_SNAPSHOT_DIR=/ścieżka xcodebuild test -only-testing:SiftTests/UISnapshotTests`.
@MainActor
final class UISnapshotTests: XCTestCase {
    struct Permissions: PermissionChecking {
        let granted: Bool
        func hasFullDiskAccess() -> Bool { granted }
    }

    func testSnapshots() async throws {
        guard let dir = ProcessInfo.processInfo.environment["UI_SNAPSHOT_DIR"] else {
            throw XCTSkip("Ustaw TEST_RUNNER_UI_SNAPSHOT_DIR, żeby zrobić zrzuty.")
        }
        let folder = FileManager.default.temporaryDirectory.appending(path: "sift-snapshots-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let defaults = UserDefaults(suiteName: "sift.snapshots.\(UUID().uuidString)")!
        func makeState(granted: Bool) -> AppState {
            AppState(permissions: Permissions(granted: granted), settings: SettingsStore(defaults: defaults),
                     history: HistoryStore(directory: folder))
        }

        let onboarding = makeState(granted: false)
        try Snapshot.render(RootView().environment(onboarding), width: 1100, height: 720, to: dir, name: "sift-onboarding")

        let state = makeState(granted: true)
        let only = ProcessInfo.processInfo.environment["UI_SNAPSHOT_ONLY"]
        for section in SidebarSection.allCases where only == nil || only == section.rawValue {
            state.selection = section
            try Snapshot.render(RootView().environment(state), width: 1100, height: 720, to: dir, name: "sift-\(section.rawValue)")
        }
        try Snapshot.render(MenuBarView().environment(state), width: 300, to: dir, name: "sift-menu")
    }
}

/// Renderuje widok SwiftUI w ukrytym oknie (ciemny wygląd) i zapisuje PNG w skali 2×.
@MainActor
enum Snapshot {
    static func render<V: View>(_ view: V, width: CGFloat, height: CGFloat? = nil, to dir: String, name: String) throws {
        let language = ProcessInfo.processInfo.environment["UI_SNAPSHOT_LANGUAGE"]
        let root = view.environment(\.locale, language.map { Locale(identifier: $0) } ?? .current)
            .environment(\.colorScheme, .dark).preferredColorScheme(.dark)
        let host = NSHostingView(rootView: root)
        host.appearance = NSAppearance(named: .darkAqua)
        host.frame = CGRect(x: 0, y: 0, width: width, height: height ?? 100)
        if height == nil {
            host.layoutSubtreeIfNeeded()
            host.frame.size.height = max(100, host.fittingSize.height)
        }
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = .black
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        window.orderFront(nil)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        let scale: CGFloat = 2
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width * scale), pixelsHigh: Int(host.bounds.height * scale),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: rep)
        window.orderOut(nil)
        let url = URL(fileURLWithPath: dir).appending(path: name + ".png")
        try rep.representation(using: .png, properties: [:])!.write(to: url)
    }
}
