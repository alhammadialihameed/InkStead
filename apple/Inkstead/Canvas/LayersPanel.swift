// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The layers of the notebook as this page sees them (PEN-20): top layer
/// first, the active one marked, with visibility, lock and opacity, and the
/// deleted layers for 30 days (Q-PEN-6).
struct LayersPanel: View {
    @Bindable var model: NotebookEditorModel

    @State private var renaming: InkLayer?
    @State private var newName = ""
    @State private var showsDeleted = false

    @Environment(\.inkColors) private var colors

    private var live: [InkLayer] {
        model.layers.filter { !$0.isDeleted }.sorted { $0.order > $1.order }
    }

    private var deleted: [InkLayer] {
        model.layers.filter(\.isDeleted)
    }

    var body: some View {
        if !model.hasCanvas {
            ContentUnavailableView {
                Label { Text(canvas: "Layers need a newer core") } icon: { InkIconView(icon: .layers, size: 28) }
            }
            .frame(maxHeight: .infinity)
        } else {
            List {
                Section {
                    ForEach(live) { layer in
                        row(layer)
                    }
                    .onMove(perform: move)
                } footer: {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                        Text(canvas: "Hidden layers are skipped by the eraser and the lasso.")
                        if !model.canAddLayer {
                            Text(canvas: "A notebook has at most 64 layers.")
                        }
                    }
                }

                if !deleted.isEmpty {
                    Section(isExpanded: $showsDeleted) {
                        ForEach(deleted) { layer in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: layer.displayName)
                                    Text(verbatim: CanvasL10n.format("%lld days left", layer.daysLeft()))
                                        .font(.caption)
                                        .foregroundStyle(colors.onSurfaceMuted)
                                }
                                Spacer()
                                Button(CanvasL10n.tr("Restore")) { model.restoreLayer(layer.id) }
                                    .buttonStyle(.borderless)
                            }
                        }
                    } header: {
                        Text(canvas: "Deleted layers")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .safeAreaInset(edge: .bottom) {
                Button {
                    model.addLayer()
                } label: {
                    Label { Text(canvas: "Add layer") } icon: { Image(systemName: "plus") }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
                        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(!model.canAddLayer)
                .padding(Tokens.Spacing.s3)
                // Opaque down to the screen edge, so a long list (64 layers)
                // does not show through under the button.
                .background(colors.surface.ignoresSafeArea(edges: .bottom))
                .accessibilityIdentifier("layers.add")
            }
            .alert(CanvasL10n.tr("Rename layer"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField(CanvasL10n.tr("Name"), text: $newName)
                Button(CanvasL10n.tr("Rename")) {
                    if var layer = renaming, !newName.trimmingCharacters(in: .whitespaces).isEmpty {
                        layer.name = newName
                        model.updateLayer(layer)
                    }
                    renaming = nil
                }
                Button(CanvasL10n.tr("Cancel"), role: .cancel) { renaming = nil }
            }
        }
    }

    private func row(_ layer: InkLayer) -> some View {
        let active = layer.id == model.activeLayerID
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s2) {
                Button {
                    model.setLayer(layer.id, shown: !layer.visible)
                } label: {
                    Image(systemName: layer.visible ? "eye" : "eye.slash")
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(layer.visible ? CanvasL10n.tr("Hide layer") : CanvasL10n.tr("Show layer"))

                Button {
                    model.setActiveLayer(layer.id)
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: layer.displayName)
                            .font(.body.weight(active ? .semibold : .regular))
                            .foregroundStyle(active ? colors.accent : colors.onSurface)
                        if layer.hiddenOnPage {
                            Text(canvas: "Hidden on this page")
                                .font(.caption)
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])

                Button {
                    var next = layer
                    next.locked.toggle()
                    model.updateLayer(next)
                } label: {
                    Image(systemName: layer.locked ? "lock.fill" : "lock.open")
                        .frame(width: 32, height: 32)
                        .foregroundStyle(layer.locked ? colors.onSurface : colors.onSurfaceMuted)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(layer.locked ? CanvasL10n.tr("Unlock layer") : CanvasL10n.tr("Lock layer"))

                Menu {
                    Button(CanvasL10n.tr("Rename"), systemImage: "pencil") {
                        newName = layer.name
                        renaming = layer
                    }
                    Button(layer.hiddenOnPage ? CanvasL10n.tr("Show on this page") : CanvasL10n.tr("Hide on this page"),
                           systemImage: "doc.badge.ellipsis") {
                        model.setLayerHiddenOnPage(layer.id, hidden: !layer.hiddenOnPage)
                    }
                    Button(CanvasL10n.tr("Duplicate"), systemImage: "plus.square.on.square") { model.duplicateLayer(layer.id) }
                    if layer.order > (live.last?.order ?? 0) {
                        Button(CanvasL10n.tr("Merge down"), systemImage: "arrow.down.to.line") { model.mergeLayerDown(layer.id) }
                    }
                    Divider()
                    Button(CanvasL10n.tr("Delete layer"), systemImage: "trash", role: .destructive) { model.deleteLayer(layer.id) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel(CanvasL10n.tr("Layer options"))
            }
            if active {
                HStack {
                    Text(canvas: "Opacity")
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                    Slider(value: Binding(
                        get: { Double(layer.opacity) },
                        set: { value in
                            var next = layer
                            next.opacity = Float(value)
                            model.updateLayer(next)
                        }
                    ), in: 0.1...1)
                    Text(verbatim: "\(Int((layer.opacity * 100).rounded())) %")
                        .font(.caption.monospacedDigit())
                        .frame(width: 44, alignment: .trailing)
                }
            }
        }
        .listRowBackground(active ? colors.accentContainer.opacity(0.35) : colors.surfaceRaised)
        .accessibilityIdentifier("layers.row")
    }

    /// The list shows the top layer first; the core counts from the bottom.
    private func move(from source: IndexSet, to destination: Int) {
        guard let first = source.first, live.indices.contains(first) else { return }
        let id = live[first].id
        var shown = live
        shown.move(fromOffsets: source, toOffset: destination)
        if let index = Array(shown.reversed()).firstIndex(where: { $0.id == id }) {
            model.moveLayer(id, to: index)
        }
    }
}

extension InkLayer {
    /// The name to show. The core names layers "Layer 1", "Layer 2" in English
    /// (a new notebook's first layer); those show in the app's language. The
    /// stored name stays as it is, so other devices keep their own.
    var displayName: String {
        guard name.hasPrefix("Layer "), let number = Int(name.dropFirst(6)) else { return name }
        return CanvasL10n.format("Layer %lld", number)
    }
}
