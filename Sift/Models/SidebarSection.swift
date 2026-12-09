import SwiftUI

/// Sekcje widoczne w pasku bocznym.
enum SidebarSection: String, CaseIterable, Identifiable, Hashable {
    case dashboard
    case smartScan
    case cleanup
    case uninstaller
    case startupItems
    case largeFiles
    case maintenance
    case settings

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .dashboard: "Pulpit"
        case .smartScan: "Smart Scan"
        case .cleanup: "Czyszczenie"
        case .uninstaller: "Deinstalator"
        case .startupItems: "Elementy startowe"
        case .largeFiles: "Duże pliki"
        case .maintenance: "Konserwacja"
        case .settings: "Ustawienia"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: "gauge.with.dots.needle.67percent"
        case .smartScan: "sparkles"
        case .cleanup: "trash.circle"
        case .uninstaller: "xmark.app"
        case .startupItems: "power.circle"
        case .largeFiles: "doc.on.doc"
        case .maintenance: "wrench.and.screwdriver"
        case .settings: "gearshape"
        }
    }

    /// Grupy sekcji w pasku bocznym.
    static let groups: [(title: LocalizedStringKey, sections: [SidebarSection])] = [
        ("Przegląd", [.dashboard, .smartScan]),
        ("Narzędzia", [.cleanup, .uninstaller, .startupItems, .largeFiles, .maintenance]),
        ("Aplikacja", [.settings]),
    ]
}
