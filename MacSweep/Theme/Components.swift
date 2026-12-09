import SwiftUI

// MARK: - Karta

/// Karta z zaokrągleniem 16 pt, obramowaniem 1 px i poświatą akcentu przy hover.
struct CardModifier: ViewModifier {
    var elevated: Bool
    var hoverGlow: Bool
    var padding: CGFloat

    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .fill(elevated ? Theme.Colors.elevated : Theme.Colors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .strokeBorder(
                        isHovered && hoverGlow
                            ? AnyShapeStyle(Theme.accentGradient.opacity(0.7))
                            : AnyShapeStyle(Theme.Colors.border),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: Theme.Colors.accentStart.opacity(isHovered && hoverGlow ? 0.25 : 0),
                radius: 14
            )
            .onHover { hovering in
                guard hoverGlow else { return }
                withAnimation(.easeOut(duration: 0.18)) { isHovered = hovering }
            }
    }
}

extension View {
    func card(elevated: Bool = false, hoverGlow: Bool = true, padding: CGFloat = Theme.Spacing.l) -> some View {
        modifier(CardModifier(elevated: elevated, hoverGlow: hoverGlow, padding: padding))
    }
}

// MARK: - Przyciski

/// Główny przycisk z gradientem akcentu.
struct AccentButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.vertical, Theme.Spacing.s + 2)
            .background(Capsule().fill(Theme.accentGradient))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

/// Drugorzędny przycisk na ciemnej powierzchni.
struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.Colors.textPrimary
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(tint)
            .padding(.horizontal, Theme.Spacing.m + 2)
            .padding(.vertical, Theme.Spacing.s)
            .background(Capsule().fill(Theme.Colors.elevated))
            .overlay(Capsule().strokeBorder(Theme.Colors.border, lineWidth: 1))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
            .contentShape(Capsule())
    }
}

extension ButtonStyle where Self == AccentButtonStyle {
    static var accent: AccentButtonStyle { AccentButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
    static var destructive: SecondaryButtonStyle { SecondaryButtonStyle(tint: Theme.Colors.error) }
}

// MARK: - Pierścień postępu

struct ProgressRing: View {
    var progress: Double
    var lineWidth: CGFloat = 10
    var tint: AnyShapeStyle = AnyShapeStyle(Theme.accentAngularGradient)

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.Colors.border, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(Theme.spring, value: progress)
        }
        .accessibilityElement()
        .accessibilityValue(Text("\(Int(progress * 100)) procent"))
    }
}

// MARK: - Nagłówek ekranu

struct ScreenHeader<Trailing: View>: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey?
    @ViewBuilder var trailing: Trailing

    init(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(title)
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .font(.callout)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
            Spacer()
            trailing
        }
    }
}

// MARK: - Stan pusty

struct EmptyStateView: View {
    let symbol: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    var body: some View {
        VStack(spacing: Theme.Spacing.m) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Theme.accentGradient)
                .accessibilityHidden(true)
            Text(title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.Colors.textPrimary)
            Text(message)
                .font(.callout)
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.Colors.textSecondary)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(Theme.Spacing.xxl)
    }
}

// MARK: - Tło ekranu

struct ScreenContainer<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(Theme.Spacing.xl)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.Colors.background)
    }
}
