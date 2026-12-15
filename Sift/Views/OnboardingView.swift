import SwiftUI

/// Ekran z instrukcją nadania uprawnienia „Pełny dostęp do dysku”.
struct OnboardingView: View {
    @Environment(AppState.self) private var appState
    @State private var appeared = false

    private let steps: [LocalizedStringKey] = [
        "Kliknij „Otwórz Ustawienia systemowe” poniżej.",
        "W sekcji „Pełny dostęp do dysku” włącz przełącznik przy Sift (lub dodaj aplikację przyciskiem „+”).",
        "Wróć tutaj i kliknij „Sprawdź ponownie”. Jeśli system o to poprosi, uruchom Sift ponownie.",
    ]

    var body: some View {
        VStack(spacing: Theme.Spacing.xl) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Theme.accentGradient)
                    .frame(width: 120, height: 120)
                    .blur(radius: 40)
                    .opacity(0.6)
                Image(systemName: "lock.shield")
                    .font(.system(size: 64, weight: .light))
                    .foregroundStyle(Theme.accentGradient)
            }
            .scaleEffect(appeared ? 1 : 0.8)
            .opacity(appeared ? 1 : 0)
            .accessibilityHidden(true)

            VStack(spacing: Theme.Spacing.s) {
                Text("Sift potrzebuje pełnego dostępu do dysku")
                    .font(.largeTitle.weight(.bold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.Colors.textPrimary)
                Text("Bez tego uprawnienia nie można przeskanować cache, logów ani pozostałości po aplikacjach w ~/Library. Sift działa lokalnie i bez telemetrii — Twoje pliki nigdzie nie są wysyłane.")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .frame(maxWidth: 560)
            }

            VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: Theme.Spacing.m) {
                        Text("\(index + 1)")
                            .font(.callout.weight(.bold).monospacedDigit())
                            .foregroundStyle(Theme.Colors.onAccent)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Theme.accentGradient))
                            .accessibilityHidden(true)
                        Text(step)
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            .card(elevated: true, hoverGlow: false, padding: Theme.Spacing.xl)

            HStack(spacing: Theme.Spacing.m) {
                Button("Otwórz Ustawienia systemowe") {
                    PermissionService.openFullDiskAccessSettings()
                }
                .buttonStyle(.accent)
                .accessibilityHint(Text("Otwiera panel Pełny dostęp do dysku w Ustawieniach systemowych"))

                Button("Sprawdź ponownie") {
                    withAnimation(Theme.spring) { appState.refreshPermissions() }
                }
                .buttonStyle(.secondary)
            }

            Button("Kontynuuj z ograniczonym dostępem") {
                withAnimation(Theme.spring) { appState.onboardingSkipped = true }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.Colors.textSecondary)
            .font(.callout)
            Spacer()
        }
        .padding(Theme.Spacing.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AuroraBackground(radius: 560))
        .onAppear { withAnimation(Theme.spring.delay(0.1)) { appeared = true } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            appState.refreshPermissions()
        }
    }
}
