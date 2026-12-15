// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The local graph of a note (MD-22): the note in the middle, what it links
/// to and what links to it around it. Tap a node to open it, pinch to zoom,
/// drag to pan, double-tap to fit. Depth and filters sit above the graph.
struct NoteGraphPanel: View {
    let path: String
    /// Shown in the full-screen sheet: no expand button.
    var expanded = false
    let onOpen: (NoteGraphNode) -> Void
    var onExpand: (() -> Void)?
    var focusControl: AnyView? = nil

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var options = NoteGraphOptions()
    @State private var loadedOptions = false
    @State private var pendingSave: Task<Void, Never>?
    @State private var graph: NoteGraph?
    @State private var zoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @GestureState private var pinch: (scale: CGFloat, anchor: CGPoint)?
    @GestureState private var drag: CGSize = .zero

    /// Lumen (LumenFlags.knowledge, off by default): the graph on a card with a dot grid, the board's marks and a
    /// legend. What the graph shows and does is the same.
    private var lumen: Bool { LumenKnowledge.isOn }

    var body: some View {
        if lumen {
            lumenBody
        } else {
            classicBody
        }
    }

    private var lumenBody: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            controls
            GeometryReader { geometry in
                ZStack {
                    LumenDotGrid()
                    if let graph {
                        canvas(graph, size: geometry.size)
                            // The graph is a picture of places, not a line of reading: the edges (drawn) and the
                            // nodes (placed) keep one direction, so right to left they still meet. Labels read RTL.
                            .environment(\.layoutDirection, .leftToRight)
                    } else {
                        ProgressView()
                    }
                }
                .clipped()
            }
            .background(colors.surfaceRaised)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .lumenCardShadow(in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                LumenGraphLegend(kinds: Set(graph?.nodes.map(\.kind) ?? []))
                Spacer(minLength: 0)
                if let graph, graph.hidden > 0 {
                    Text("\(graph.hidden) more not shown")
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .accessibilityIdentifier("graph.hidden")
                }
            }
            .padding(.horizontal, Tokens.Spacing.s1)
        }
        .padding(.bottom, Tokens.Spacing.s3)
        .task(id: "\(path)|\(store.revision)|\(options.depth)|\(options.showMissing)|\(options.showDailyNotes)|\(options.showHandwritingPages)|\(options.showPDFsAndFiles)|\(options.tags)|\(options.folders)") {
            await load()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("graph.panel")
    }

    private var classicBody: some View {
        VStack(spacing: 0) {
            controls
            Divider()
            GeometryReader { geometry in
                ZStack {
                    colors.surfaceSunken
                    if let graph {
                        canvas(graph, size: geometry.size)
                            // The graph is a picture of places, not a line of reading: the edges (drawn) and the
                            // nodes (placed) keep one direction, so right to left they still meet. Labels read RTL.
                            .environment(\.layoutDirection, .leftToRight)
                    } else {
                        ProgressView()
                    }
                }
                .clipped()
            }
            if let graph, graph.hidden > 0 {
                Text("\(graph.hidden) more not shown")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.vertical, Tokens.Spacing.s2)
                    .accessibilityIdentifier("graph.hidden")
            }
        }
        .task(id: "\(path)|\(store.revision)|\(options.depth)|\(options.showMissing)|\(options.showDailyNotes)|\(options.showHandwritingPages)|\(options.showPDFsAndFiles)|\(options.tags)|\(options.folders)") {
            await load()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("graph.panel")
    }

    private func load() async {
        guard let backend = store.backend, let source = backend.graph else { return }
        if !loadedOptions {
            let saved: NoteGraphOptions
            if lumen {
                saved = await Task.detached { NoteGraphOptions.load(from: backend) }.value
            } else {
                saved = NoteGraphOptions.load(from: backend)
            }
            guard !Task.isCancelled, !loadedOptions else { return }
            loadedOptions = true
            if saved != options {
                options = saved
                return
            }
        }
        let path = path, options = options, useLumen = lumen
        let result = await Task.detached(priority: .userInitiated) {
            let loaded = (try? source.localGraph(path, options: options)) ?? NoteGraph()
            return useLumen ? loaded.lumenVisibleGraph : loaded
        }.value
        guard !Task.isCancelled else { return }
        if result.nodes.map(\.path) != graph?.nodes.map(\.path) {
            zoom = 1
            pan = .zero
        }
        graph = result
    }

    private func setOptions(_ change: (inout NoteGraphOptions) -> Void) {
        change(&options)
        loadedOptions = true
        guard let backend = store.backend else { return }
        guard lumen else { options.save(to: backend); return }
        // Keep successive depth and filter changes in tap order.
        let previous = pendingSave, snapshot = options
        pendingSave = Task.detached {
            await previous?.value
            snapshot.save(to: backend)
        }
    }

    // MARK: Controls

    private var controls: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s2))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s2))
        return layout {
            if lumen, let focusControl {
                focusControl
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            }
            HStack(spacing: Tokens.Spacing.s2) {
                // Lumen: the segments alone, as the board; they keep "Depth" as their name.
                if !lumen {
                    Text("Depth")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                InkSegmentedControl(Text("Depth"), selection: Binding(get: { options.depth }, set: { d in setOptions { $0.depth = d } }),
                    segments: (1...3).map { InkSegment($0, Text(verbatim: "\($0)")) })
                .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 150)
                .fixedSize(horizontal: lumen && !typeSize.isAccessibilitySize, vertical: false)
                .accessibilityIdentifier("graph.depth")
            }
            if !typeSize.isAccessibilitySize, focusControl == nil { Spacer(minLength: 0) }
            HStack(spacing: Tokens.Spacing.s2) {
                filterMenu
                InkIconButton(Text("Fit graph"), systemImage: "scope") {
                    withInkAnimation(Tokens.Motion.crossfade) {
                        zoom = 1
                        pan = .zero
                    }
                }
                .accessibilityIdentifier("graph.fit")
                if !expanded, let onExpand {
                    InkIconButton(Text("Full screen"), systemImage: "arrow.up.left.and.arrow.down.right", action: onExpand)
                        .accessibilityIdentifier("graph.expand")
                }
            }
        }
        .foregroundStyle(colors.onSurface)
        .padding(.horizontal, lumen ? 0 : Tokens.Spacing.s3)
        .padding(.vertical, Tokens.Spacing.s1)
    }

    private var filtering: Bool {
        !options.tags.isEmpty || !options.folders.isEmpty || !options.showMissing
            || !options.showDailyNotes || !options.showHandwritingPages || !options.showPDFsAndFiles
    }

    private var filterMenu: some View {
        InkMenuButton {
            Section("Show") {
                InkToggle(isOn: Binding(get: { options.showDailyNotes }, set: { on in setOptions { $0.showDailyNotes = on } }), kind: .menuItem) {
                    Label("Daily notes", systemImage: "calendar")
                }
                .accessibilityIdentifier("graph.filter.dailyNotes")
                InkToggle(isOn: Binding(get: { options.showHandwritingPages }, set: { on in setOptions { $0.showHandwritingPages = on } }), kind: .menuItem) {
                    Label("Handwriting pages", systemImage: "pencil.and.outline")
                }
                .accessibilityIdentifier("graph.filter.handwritingPages")
                InkToggle(isOn: Binding(get: { options.showPDFsAndFiles }, set: { on in setOptions { $0.showPDFsAndFiles = on } }), kind: .menuItem) {
                    Label("PDFs and files", systemImage: "doc")
                }
                .accessibilityIdentifier("graph.filter.pdfsAndFiles")
                InkToggle(isOn: Binding(get: { options.showMissing }, set: { on in setOptions { $0.showMissing = on } }), kind: .menuItem) {
                    Label("Notes that don't exist yet", systemImage: "circle.dashed")
                }
                .accessibilityIdentifier("graph.filter.missing")
            }
            if let tags = graph?.tags, !tags.isEmpty {
                Section("Tags") {
                    ForEach(tags, id: \.self) { tag in
                        InkToggle(isOn: chosen(tag, in: \.tags), kind: .menuItem) {
                            Text(verbatim: "#" + tag)
                        }
                    }
                }
            }
            if let folders = graph?.folders, !folders.isEmpty {
                Section("Folders") {
                    ForEach(folders, id: \.self) { folder in
                        InkToggle(isOn: chosen(folder, in: \.folders), kind: .menuItem) {
                            if folder.isEmpty {
                                Text("Top level")
                            } else {
                                Text(verbatim: folder.split(separator: "/").joined(separator: " › "))
                            }
                        }
                    }
                }
            }
            if filtering {
                InkMenuItemButton("Clear filters", systemImage: "xmark.circle") {
                    setOptions {
                        $0.tags = []
                        $0.folders = []
                        $0.showMissing = true
                        $0.showDailyNotes = true
                        $0.showHandwritingPages = true
                        $0.showPDFsAndFiles = true
                    }
                }
            }
        } label: {
            if lumen {
                // Lumen: the board's "Filters" pill, tinted while a filter is on.
                // The word where it fits, the icon alone where it doesn't (a narrow panel, longer words).
                ViewThatFits(in: .horizontal) {
                    LumenToolPill(isOn: filtering) {
                        Label { Text(verbatim: LumenKnowledgeStrings.tr("Filters")).lineLimit(1) } icon: {
                            Image(systemName: "line.3.horizontal.decrease")
                        }
                        .fixedSize()
                    }
                    LumenToolPill(isOn: filtering) {
                        Image(systemName: "line.3.horizontal.decrease")
                    }
                }
                .frame(minHeight: Tokens.Size.hitTarget)
            } else {
                Image(systemName: filtering ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            }
        }
        .menuActionDismissBehavior(.disabled)
        .accessibilityLabel(Text("Filter graph"))
        .accessibilityIdentifier("graph.filter")
    }

    private func chosen(_ value: String, in list: WritableKeyPath<NoteGraphOptions, [String]>) -> Binding<Bool> {
        Binding(
            get: { options[keyPath: list].contains(value) },
            set: { on in
                // Tag and folder filters are for this look only, not synced.
                if on {
                    if !options[keyPath: list].contains(value) { options[keyPath: list].append(value) }
                } else {
                    options[keyPath: list].removeAll { $0 == value }
                }
            }
        )
    }

    // MARK: Graph

    private func viewport(_ graph: NoteGraph, size: CGSize) -> GraphViewport {
        var view = GraphViewport(size: size, nodes: graph.nodes, zoom: zoom, pan: pan)
        if let pinch {
            view = view.zoomed(by: pinch.scale, at: pinch.anchor)
        }
        view.pan.width += drag.width
        view.pan.height += drag.height
        return view
    }

    private func radius(_ node: NoteGraphNode) -> CGFloat {
        if lumen {
            // The mark and the card-coloured ring around it, so an edge stops at the ring.
            return LumenGraphMark.size(isCentre: node.depth == 0) / 2 + (node.depth == 0 ? 4 : 3)
        }
        return node.depth == 0 ? 14 : 6 + CGFloat(min(node.links, 12)) * 0.6
    }

    @ViewBuilder
    private func canvas(_ graph: NoteGraph, size: CGSize) -> some View {
        let view = viewport(graph, size: size)
        let showLabels = graph.nodes.count <= 40 || view.scale >= 0.9
        ZStack {
            Canvas { context, _ in
                // The edges at 70 %, so the nodes over them stay the stronger shapes.
                var edges = context
                edges.opacity = 0.7
                for edge in graph.edges {
                    guard edge.from < graph.nodes.count, edge.to < graph.nodes.count else { continue }
                    let a = graph.nodes[edge.from], b = graph.nodes[edge.to]
                    let central = a.depth == 0 || b.depth == 0
                    let color = central ? colors.accent : colors.outlineStrong
                    drawEdge(
                        in: edges, from: view.point(a.position), to: view.point(b.position),
                        radii: (radius(a), radius(b)), both: edge.both, color: color,
                        // Lumen: the centre's links stronger, a link to a note not made yet dashed (board `kg-e`).
                        width: lumen ? (central ? 1.8 : 1.3) : 1.2,
                        dashed: lumen && (a.kind == .missing || b.kind == .missing)
                    )
                }
            }
            .allowsHitTesting(false)
            // Only nodes in the panel: one outside would still take taps.
            let visible = CGRect(origin: .zero, size: size).insetBy(dx: -8, dy: -8)
            if graph.nodes.count <= 1 {
                // A lone node has no edges to align to. Give its title the panel width
                // and let the whole stack scroll if large type needs more height.
                ViewThatFits(in: .vertical) {
                    emptyGraph(graph).fixedSize(horizontal: false, vertical: true)
                    ScrollView { emptyGraph(graph) }
                }
            } else {
                ForEach(graph.nodes.filter { visible.contains(view.point($0.position)) }) { node in
                    nodeButton(node, showLabel: showLabels || node.depth <= 1)
                        .position(view.point(node.position))
                }
            }
        }
        .contentShape(Rectangle())
        .gesture(
            MagnifyGesture()
                .updating($pinch) { value, state, _ in
                    state = (value.magnification, value.startLocation)
                }
                .onEnded { value in
                    let base = GraphViewport(size: size, nodes: graph.nodes, zoom: zoom, pan: pan)
                    let next = base.zoomed(by: value.magnification, at: value.startLocation)
                    zoom = next.zoom
                    pan = next.pan
                }
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 8)
                .updating($drag) { value, state, _ in state = value.translation }
                .onEnded { value in
                    pan.width += value.translation.width
                    pan.height += value.translation.height
                }
        )
        .onTapGesture(count: 2) {
            withInkAnimation(Tokens.Motion.crossfade) {
                zoom = 1
                pan = .zero
            }
        }
    }

    /// A line between two nodes, ending at their edges, with an arrowhead at
    /// the linked node (both ends when they link to each other).
    private func drawEdge(
        in context: GraphicsContext, from p: CGPoint, to q: CGPoint, radii: (CGFloat, CGFloat), both: Bool, color: Color,
        width: CGFloat = 1.2, dashed: Bool = false
    ) {
        let dx = q.x - p.x, dy = q.y - p.y
        let length = (dx * dx + dy * dy).squareRoot()
        guard length > radii.0 + radii.1 + 2 else { return }
        let ux = dx / length, uy = dy / length
        let start = CGPoint(x: p.x + ux * (radii.0 + 1), y: p.y + uy * (radii.0 + 1))
        let end = CGPoint(x: q.x - ux * (radii.1 + 1), y: q.y - uy * (radii.1 + 1))
        var line = Path()
        line.move(to: start)
        line.addLine(to: end)
        context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: width, dash: dashed ? [3, 4] : []))
        func head(at tip: CGPoint, dirX: CGFloat, dirY: CGFloat) {
            let size: CGFloat = 7
            var arrow = Path()
            arrow.move(to: tip)
            arrow.addLine(to: CGPoint(x: tip.x - dirX * size - dirY * size * 0.5, y: tip.y - dirY * size + dirX * size * 0.5))
            arrow.addLine(to: CGPoint(x: tip.x - dirX * size + dirY * size * 0.5, y: tip.y - dirY * size - dirX * size * 0.5))
            arrow.closeSubpath()
            context.fill(arrow, with: .color(color))
        }
        head(at: end, dirX: ux, dirY: uy)
        if both { head(at: start, dirX: -ux, dirY: -uy) }
    }

    private func emptyGraph(_ graph: NoteGraph) -> some View {
        VStack(spacing: Tokens.Spacing.s4) {
            if let node = graph.nodes.first { nodeButton(node, showLabel: true, isolated: typeSize.isAccessibilitySize) }
            Text("No links yet")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityIdentifier("graph.empty")
        }
        .multilineTextAlignment(.center)
        .padding(Tokens.Spacing.s3)
        .frame(maxWidth: .infinity)
    }

    private func nodeButton(_ node: NoteGraphNode, showLabel: Bool, isolated: Bool = false) -> some View {
        let r = radius(node)
        return InkTapArea {
            onOpen(node)
        } label: {
            VStack(spacing: isolated ? Tokens.Spacing.s3 : 2) {
                if lumen {
                    LumenGraphMark(kind: node.kind, isCentre: node.depth == 0, encrypted: node.encrypted)
                        .frame(width: max(2 * r, Tokens.Size.hitTarget * 0.7), height: max(2 * r, Tokens.Size.hitTarget * 0.7))
                } else {
                    nodeShape(node, radius: r)
                        .frame(width: max(2 * r, Tokens.Size.hitTarget * 0.7), height: max(2 * r, Tokens.Size.hitTarget * 0.7))
                }
                if showLabel, isolated {
                    Text(verbatim: node.shownTitle)
                        .font(lumen ? .footnote.bold() : .caption.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                } else if showLabel, lumen {
                    // Lumen: 12 medium on a card-coloured tag, the centre 13 bold, a note not made yet in italics.
                    Text(verbatim: node.shownTitle)
                        .font(node.depth == 0 ? .footnote.weight(.bold) : .caption.weight(.medium))
                        .italic(node.kind == .missing)
                        .foregroundStyle(node.kind == .missing ? colors.onSurfaceMuted : colors.onSurface)
                        .lineLimit(wrappingAtLargeSizes: 2)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 108)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(colors.surfaceRaised))
                        .fixedSize(horizontal: false, vertical: true)
                } else if showLabel {
                    Text(verbatim: node.shownTitle)
                        .font(node.depth == 0 ? .caption.weight(.semibold) : .caption2)
                        .foregroundStyle(node.kind == .missing ? colors.onSurfaceMuted : colors.onSurface)
                        .lineLimit(wrappingAtLargeSizes: 1)
                        .frame(maxWidth: 140)
                        .fixedSize()
                }
            }
            // Keep the circle on the node's point; the label hangs below.
            .offset(y: showLabel && !isolated ? 8 : 0)
        }
        .contextMenu {
            Text(verbatim: node.shownTitle)
            Text(node.links == 1 ? "1 link" : "\(node.links) links")
            InkMenuItemButton {
                onOpen(node)
            } label: {
                Label(node.kind == .missing ? "Create note" : "Open", systemImage: node.kind == .missing ? "plus" : "arrow.up.forward")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: node.shownTitle))
        .accessibilityValue(accessibilityValue(node))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(node.depth == 0 ? "graph.center" : "graph.node")
    }

    private func accessibilityValue(_ node: NoteGraphNode) -> Text {
        let links = node.links == 1 ? L10n.tr("1 link") : L10n.tr("\(node.links) links")
        switch node.kind {
        case .missing: return Text("Doesn't exist yet") + Text(verbatim: ", " + links)
        case _ where node.locked: return Text("Locked") + Text(verbatim: ", " + links)
        default: return Text(verbatim: links)
        }
    }

    @ViewBuilder
    private func nodeShape(_ node: NoteGraphNode, radius r: CGFloat) -> some View {
        ZStack {
            switch node.kind {
            case .missing:
                Circle()
                    .strokeBorder(colors.onSurfaceMuted, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                    .background(Circle().fill(colors.surface))
            case .notebook, .file:
                Circle().fill(colors.surfaceRaised)
                Circle().strokeBorder(colors.outlineStrong, lineWidth: 1.5)
                Image(systemName: node.kind == .notebook ? "book.closed.fill" : "doc.fill")
                    .font(.system(size: max(r * 0.9, 9)))
                    .foregroundStyle(colors.onSurfaceMuted)
            case .note:
                Circle().fill(node.depth == 0 ? colors.accent : colors.outlineStrong)
                if node.encrypted {
                    Image(systemName: "lock.fill")
                        .font(.system(size: max(r * 0.9, 9)))
                        .foregroundStyle(node.depth == 0 ? colors.onAccent : colors.surface)
                }
            }
        }
        .frame(width: 2 * r, height: 2 * r)
    }
}
