import SwiftUI

// MARK: - Karta

/// Karta = panel „ze szkła” z DesignKit; przy hover krawędź rozjaśnia się gradientem akcentu.
struct CardModifier: ViewModifier {
    var elevated: Bool
    var hoverGlow: Bool
    var padding: CGFloat

    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .panel(padding: padding, radius: Theme.Radius.card)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .fill(elevated ? Color.white.opacity(0.04) : .clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
                    .strokeBorder(Theme.accentGradient.opacity(isHovered && hoverGlow ? 0.6 : 0), lineWidth: 1)
            )
            .shadow(color: Theme.Colors.accentStart.opacity(isHovered && hoverGlow ? 0.18 : 0), radius: 16)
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

/// Główny przycisk — ten sam co `.glow` z DesignKit (gradient Sift: fiolet → niebieski).
struct AccentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        GlowButtonStyle().makeBody(configuration: configuration)
    }
}

/// Drugorzędny przycisk — ten sam co `.subtle` z DesignKit.
struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.Colors.textPrimary

    func makeBody(configuration: Configuration) -> some View {
        SubtleButtonStyle(tint: tint).makeBody(configuration: configuration)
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
                    .font(.system(size: 28, weight: .bold))
                    .tracking(-0.5)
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
            .background(AuroraBackground(radius: 560))
    }
}
