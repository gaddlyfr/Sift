import SwiftUI

struct SidebarView: View {
    @Binding var selection: SidebarSection?

    var body: some View {
        List(selection: $selection) {
            ForEach(Array(SidebarSection.groups.enumerated()), id: \.offset) { _, group in
                Section {
                    ForEach(group.sections) { section in
                        Label {
                            Text(section.title)
                                .foregroundStyle(Theme.Colors.textPrimary)
                        } icon: {
                            Image(systemName: section.symbol)
                                .foregroundStyle(Theme.accentGradient)
                        }
                        .tag(section)
                        .accessibilityLabel(Text(section.title))
                    }
                } header: {
                    Text(group.title)
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(Theme.Colors.surface.opacity(0.6))
        .safeAreaInset(edge: .top) {
            AppHeader("Sift", size: .compact)
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.top, Theme.Spacing.xl)
            .padding(.bottom, Theme.Spacing.s)
        }
    }
}
