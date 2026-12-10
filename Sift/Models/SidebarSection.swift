import SwiftUI

/// Sekcje widoczne w pasku bocznym.
enum SidebarSection: String, CaseIterable, Identifiable, Hashable {
    case dashboard
    case smartScan
    case report
    case cleanup
    case diskMap
    case duplicates
    case projects
    case largeFiles
    case uninstaller
    case startupItems
    case processes
    case privacy
    case appUpdates
    case maintenance
    case settings

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .dashboard: "Pulpit"
        case .smartScan: "Smart Scan"
        case .report: "Twój rok"
        case .diskMap: "Mapa dysku"
        case .duplicates: "Duplikaty"
        case .projects: "Projekty"
        case .processes: "Procesy"
        case .privacy: "Prywatność"
        case .appUpdates: "Aktualizacje"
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
        case .report: "chart.bar.xaxis"
        case .diskMap: "chart.pie"
        case .duplicates: "square.on.square"
        case .projects: "folder.badge.gearshape"
        case .processes: "list.bullet.rectangle"
        case .privacy: "hand.raised"
        case .appUpdates: "arrow.down.app"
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
        ("Przegląd", [.dashboard, .smartScan, .report]),
        ("Miejsce na dysku", [.cleanup, .diskMap, .largeFiles, .duplicates, .projects]),
        ("Narzędzia", [.uninstaller, .startupItems, .processes, .privacy, .appUpdates, .maintenance]),
        ("Aplikacja", [.settings]),
    ]
}
