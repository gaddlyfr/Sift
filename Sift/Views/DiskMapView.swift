import AppKit
import SwiftUI

struct DiskMapView: View {
    @Environment(AppState.self) private var appState
    @State private var hovered: DiskNode?
    @State private var confirmTrash: DiskNode?

    private var viewModel: DiskMapViewModel { appState.diskMap }

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: Theme.Spacing.l) {
                ScreenHeader("Mapa dysku", subtitle: "Zobacz, co zajmuje miejsce. Kliknij fragment, żeby wejść głębiej.") {
                    HStack {
                        Menu {
                            Button("Katalog domowy") { choose(FileManager.default.homeDirectoryForCurrentUser) }
                            Button("Cały dysk (/)") { choose(URL(fileURLWithPath: "/")) }
                            Divider()
                            Button("Wybierz folder…", action: pickFolder)
                        } label: {
                            Label((viewModel.scanRoot.path as NSString).abbreviatingWithTildeInPath, systemImage: "folder")
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .disabled(viewModel.isScanning)
                        Button {
                            viewModel.isScanning ? viewModel.cancel() : viewModel.scan()
                        } label: {
                            Label(viewModel.isScanning ? "Zatrzymaj" : (viewModel.root == nil ? "Skanuj" : "Skanuj ponownie"),
                                  systemImage: viewModel.isScanning ? "stop.circle" : "magnifyingglass")
                        }
                        .buttonStyle(.secondary)
                    }
                }

                if viewModel.isScanning {
                    VStack(spacing: Theme.Spacing.m) {
                        ProgressView().controlSize(.large)
                        Text("Przeskanowano \(viewModel.scannedCount) plików…")
                            .monospacedDigit()
                            .foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let focus = viewModel.focus {
                    breadcrumbBar
                    HStack(alignment: .top, spacing: Theme.Spacing.xl) {
                        SunburstChart(focus: focus, hovered: $hovered,
                                      onSelect: { viewModel.zoom(into: $0) },
                                      onCenter: { viewModel.zoomOut() })
                            .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)
                            .aspectRatio(1, contentMode: .fit)
                        childList(focus)
                            .frame(width: 340)
                    }
                } else {
                    VStack(spacing: Theme.Spacing.l) {
                        EmptyStateView(symbol: "chart.pie", title: "Mapa zajętości dysku",
                                       message: "Przeskanuj folder, aby zobaczyć wykres tego, co zajmuje najwięcej miejsca.")
                            .frame(maxHeight: 260)
                        Button("Skanuj") { viewModel.scan() }.buttonStyle(.accent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .alert("Przenieść do Kosza?", isPresented: Binding(get: { confirmTrash != nil }, set: { if !$0 { confirmTrash = nil } })) {
            Button("Przenieś do Kosza", role: .destructive) {
                if let node = confirmTrash { Task { await viewModel.moveToTrash(node) } }
            }
            Button("Anuluj", role: .cancel) {}
        } message: {
            Text("„\(confirmTrash?.name ?? "")” (\((confirmTrash?.size ?? 0).formattedBytes)) trafi do Kosza. Możesz go stamtąd przywrócić.")
        }
    }

    private var breadcrumbBar: some View {
        HStack(spacing: 4) {
            ForEach(Array(viewModel.breadcrumbs.enumerated()), id: \.element.id) { index, node in
                if index > 0 {
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.Colors.textSecondary)
                }
                Button(node.name) { viewModel.focusID = index == 0 ? nil : node.id }
                    .buttonStyle(.plain)
                    .foregroundStyle(index == viewModel.breadcrumbs.count - 1 ? Theme.Colors.textPrimary : Theme.Colors.textSecondary)
            }
            Spacer()
            if let report = viewModel.lastReport, report.removedCount > 0 {
                Text("Przeniesiono do Kosza: \(report.freedBytes.formattedBytes)")
                    .font(.callout)
                    .foregroundStyle(Theme.Colors.success)
            }
        }
        .font(.callout.weight(.medium))
    }

    private func childList(_ focus: DiskNode) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(hovered?.name ?? focus.name)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.Colors.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Text((hovered ?? focus).size.formattedBytes)
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.accentGradient)
            }
            ScrollView {
                VStack(spacing: 2) {
                    ForEach(Array(focus.children.enumerated()), id: \.element.id) { index, child in
                        DiskNodeRow(node: child, parentSize: focus.size, color: SunburstChart.color(index: index, depth: 1, node: child),
                                    isHovered: hovered?.id == child.id)
                            .onHover { hovered = $0 ? child : nil }
                            .onTapGesture(count: 2) { viewModel.zoom(into: child) }
                            .contextMenu {
                                if child.hasChildren { Button("Otwórz") { viewModel.zoom(into: child) } }
                                Button("Pokaż w Finderze") { NSWorkspace.shared.activateFileViewerSelecting([child.url]) }
                                if viewModel.canTrash(child) {
                                    Divider()
                                    Button("Przenieś do Kosza…") { confirmTrash = child }
                                }
                            }
                    }
                }
            }
            Text("Dwuklik — wejdź do folderu · prawy przycisk — więcej opcji")
                .font(.caption)
                .foregroundStyle(Theme.Colors.textSecondary)
        }
        .card(hoverGlow: false)
    }

    private func choose(_ url: URL) {
        viewModel.scanRoot = url
        viewModel.scan()
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = String(localized: "Skanuj")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        choose(url)
    }
}

struct DiskNodeRow: View {
    let node: DiskNode
    let parentSize: Int64
    let color: Color
    let isHovered: Bool

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10)
            Image(systemName: node.isAggregate ? "ellipsis.circle" : (node.isDirectory ? "folder.fill" : "doc"))
                .foregroundStyle(Theme.Colors.textSecondary)
                .frame(width: 16)
            Text(node.name)
                .foregroundStyle(Theme.Colors.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            Text(parentSize > 0 ? Double(node.size) / Double(parentSize) : 0, format: .percent.precision(.fractionLength(0)))
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.Colors.textSecondary)
            Text(node.size.formattedBytes)
                .font(.callout.monospacedDigit())
                .foregroundStyle(Theme.Colors.textPrimary)
                .frame(width: 76, alignment: .trailing)
        }
        .padding(.horizontal, Theme.Spacing.s)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 6).fill(isHovered ? Theme.Colors.elevated : .clear))
        .contentShape(Rectangle())
    }
}

/// Wykres słonecznikowy: pierścienie kolejnych poziomów folderów.
struct SunburstChart: View {
    let focus: DiskNode
    @Binding var hovered: DiskNode?
    let onSelect: (DiskNode) -> Void
    let onCenter: () -> Void

    static let maxDepth = 4

    struct Segment: Identifiable {
        var id: String { node.id }
        let node: DiskNode
        let depth: Int
        let start: Double
        let end: Double
        let color: Color
    }

    static let palette: [UInt32] = [0x7C5CFF, 0x3D8BFF, 0xB15CFF, 0x5C7CFF, 0xE05CFF, 0x2FB8FF, 0x9B7BFF, 0x6A4BD8]

    static func color(index: Int, depth: Int, node: DiskNode) -> Color {
        if node.isAggregate { return Color(hex: 0x3A3A42) }
        let base = palette[index % palette.count]
        return Color(hex: base, opacity: max(0.35, 1 - Double(depth - 1) * 0.18))
    }

    static func segments(for focus: DiskNode) -> [Segment] {
        var result: [Segment] = []
        func walk(_ node: DiskNode, depth: Int, start: Double, span: Double, colorIndex: Int?) {
            guard depth <= maxDepth, node.size > 0 else { return }
            var angle = start
            for (index, child) in node.children.enumerated() {
                let childSpan = span * Double(child.size) / Double(node.size)
                guard childSpan > 0.004 else { angle += childSpan; continue }
                let palette = colorIndex ?? index
                result.append(Segment(node: child, depth: depth, start: angle, end: angle + childSpan,
                                      color: color(index: palette, depth: depth, node: child)))
                walk(child, depth: depth + 1, start: angle, span: childSpan, colorIndex: palette)
                angle += childSpan
            }
        }
        walk(focus, depth: 1, start: 0, span: 2 * .pi, colorIndex: nil)
        return result
    }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let center = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
            let outer = side / 2 - 4
            let inner = outer * 0.26
            let ring = (outer - inner) / Double(Self.maxDepth)
            let segments = Self.segments(for: focus)

            ZStack {
                Canvas { context, _ in
                    for segment in segments {
                        let r0 = inner + ring * Double(segment.depth - 1) + 1
                        let r1 = inner + ring * Double(segment.depth) - 1
                        var path = Path()
                        let a0 = Angle(radians: segment.start - .pi / 2)
                        let a1 = Angle(radians: segment.end - .pi / 2)
                        path.addArc(center: center, radius: r1, startAngle: a0, endAngle: a1, clockwise: false)
                        path.addArc(center: center, radius: r0, startAngle: a1, endAngle: a0, clockwise: true)
                        path.closeSubpath()
                        let isHovered = hovered?.id == segment.node.id
                        context.fill(path, with: .color(segment.color))
                        if isHovered {
                            context.fill(path, with: .color(.white.opacity(0.25)))
                        }
                        context.stroke(path, with: .color(Theme.Colors.background), lineWidth: 1)
                    }
                }
                VStack(spacing: 2) {
                    Text((hovered ?? focus).size.formattedBytes)
                        .font(.title2.weight(.bold).monospacedDigit())
                        .foregroundStyle(Theme.Colors.textPrimary)
                    Text((hovered ?? focus).name)
                        .font(.caption)
                        .foregroundStyle(Theme.Colors.textSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: inner * 1.6)
                }
                .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case let .active(point):
                    hovered = hit(point, center: center, inner: inner, ring: ring, segments: segments)
                case .ended:
                    hovered = nil
                }
            }
            .gesture(SpatialTapGesture().onEnded { value in
                let dx = value.location.x - center.x, dy = value.location.y - center.y
                if (dx * dx + dy * dy).squareRoot() < inner {
                    onCenter()
                } else if let node = hit(value.location, center: center, inner: inner, ring: ring, segments: segments) {
                    onSelect(node)
                }
            })
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Wykres zajętości: \(focus.name), \(focus.size.formattedBytes)"))
    }

    private func hit(_ point: CGPoint, center: CGPoint, inner: Double, ring: Double, segments: [Segment]) -> DiskNode? {
        let dx = point.x - center.x, dy = point.y - center.y
        let radius = (dx * dx + dy * dy).squareRoot()
        guard radius >= inner else { return nil }
        let depth = Int((radius - inner) / ring) + 1
        var angle = atan2(dy, dx) + .pi / 2
        if angle < 0 { angle += 2 * .pi }
        return segments.first { $0.depth == depth && angle >= $0.start && angle < $0.end }?.node
    }
}
