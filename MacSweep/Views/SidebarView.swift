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
        .background(Theme.Colors.surface)
        .safeAreaInset(edge: .top) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: "sparkles")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Theme.accentGradient)
                    .accessibilityHidden(true)
                Text("MacSweep")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.Colors.textPrimary)
                Spacer()
            }
            .padding(.horizontal, Theme.Spacing.l)
            .padding(.top, Theme.Spacing.xl)
            .padding(.bottom, Theme.Spacing.s)
        }
    }
}
