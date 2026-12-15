import SwiftUI
import GaddlyUI

/// Centralna paleta, odstępy i animacje aplikacji (czarny motyw).
enum Theme {
    enum Colors {
        static var palette: AppAccent { AccentStore.shared.accent(for: "com.local.sift") }
        static var onAccent: Color { palette.ink }
        static let background = Color(hex: 0x000000)
        static let surface = Color(hex: 0x0E0E10)
        static let elevated = Color(hex: 0x16161A)
        static let border = Color(hex: 0x232328)
        static let textPrimary = Color(hex: 0xF5F5F7)
        static let textSecondary = Color(hex: 0x8E8E93)
        static var accentStart: Color { palette == .violet ? Color(hex: 0x7C5CFF) : palette.base }
        static var accentEnd: Color { palette == .violet ? Color(hex: 0x3D8BFF) : palette.deep }
        static let success = Color(hex: 0x30D158)
        static let warning = Color(hex: 0xFFD60A)
        static let error = Color(hex: 0xFF453A)
        /// Aliasy używane przez wspólny kod aktualizacji (Updates/*).
        static var accent: Color { accentStart }
        static var accentLight: Color { palette.light }
    }

    static var accentGradient: LinearGradient {
        LinearGradient(
            colors: [Colors.accentStart, Colors.accentEnd],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var accentAngularGradient: AngularGradient {
        AngularGradient(
            colors: [Colors.accentStart, Colors.accentEnd, Colors.accentStart],
            center: .center
        )
    }

    enum Spacing {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    enum Radius {
        static let card: CGFloat = 16
        static let small: CGFloat = 10
    }

    static let spring = Animation.spring(response: 0.45, dampingFraction: 0.82)
    static let minWindowSize = CGSize(width: 1000, height: 680)
}

extension Color {
    /// Tworzy kolor z wartości szesnastkowej, np. `0x7C5CFF`.
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

extension Int64 {
    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        // Zawsze liczby („0 KB”), nigdy słowne „zero KB”.
        formatter.allowsNonnumericFormatting = false
        return formatter
    }()

    /// Rozmiar pliku sformatowany dla użytkownika (np. „1,2 GB”).
    var formattedBytes: String {
        Self.byteFormatter.string(fromByteCount: self)
    }
}
