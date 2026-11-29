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
                        Text(canvas: "Layers belong to the whole notebook; hiding one here hides it on this page only.")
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
                                InkButton(CanvasL10n.tr("Restore"), variant: .quiet) { model.restoreLayer(layer.id) }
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
                InkTapArea {
                    model.addLayer()
                } label: {
                    Label { Text(canvas: "Add layer") } icon: { Image(systemName: "plus") }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
                        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1))
                }
                .disabled(!model.canAddLayer)
                .padding(Tokens.Spacing.s3)
                // Opaque down to the screen edge, so a long list (64 layers)
                // does not show through under the button.
                .background(colors.surface.ignoresSafeArea(edges: .bottom))
                .accessibilityIdentifier("layers.add")
            }
            .inkAlert(
                Text(canvas: "Rename layer"),
                isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
                message: Text(canvas: newName.trimmingCharacters(in: .whitespaces).isEmpty
                              ? "A layer needs a name."
                              : "The new name is used on every page of this notebook."),
                actions: [
                    InkAlertAction(Text(canvas: "Cancel"), role: .cancel) { renaming = nil },
                    // Save is off while the name is empty (e2-layer-rename-empty).
                    // The layer is taken when the dialog is built: closing it clears `renaming` first.
                    InkAlertAction(Text(canvas: "Save"), isEnabled: !newName.trimmingCharacters(in: .whitespaces).isEmpty) { [layer = renaming] in
                        if var layer, !newName.trimmingCharacters(in: .whitespaces).isEmpty {
                            layer.name = newName
                            model.updateLayer(layer)
                        }
                        renaming = nil
                    },
                ],
                field: AnyView(InkTextField(Text(canvas: "Layer name"), text: $newName))
            )
        }
    }

    private func row(_ layer: InkLayer) -> some View {
        let active = layer.id == model.activeLayerID
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s2) {
                InkIconButton(layer.visible ? CanvasL10n.tr("Hide layer") : CanvasL10n.tr("Show layer"),
                              systemImage: layer.visible ? "eye" : "eye.slash") {
                    model.setLayer(layer.id, shown: !layer.visible)
                }

                InkTapArea(inList: true) {
                    model.setActiveLayer(layer.id)
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        // "Photo of the setup · hidden" (e2-panel-layers).
                        Text(verbatim: layer.hiddenOnPage ? CanvasL10n.format("%@ · hidden", layer.displayName) : layer.displayName)
                            .font(.body.weight(active ? .semibold : .regular))
                            .foregroundStyle(active ? colors.accent : colors.onSurface)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(active ? .isSelected : [])

                InkIconButton(layer.locked ? CanvasL10n.tr("Unlock layer") : CanvasL10n.tr("Lock layer"),
                              systemImage: layer.locked ? "lock.fill" : "lock.open") {
                    var next = layer
                    next.locked.toggle()
                    model.updateLayer(next)
                }

                InkMenuButton {
                    InkMenuItemButton(CanvasL10n.tr("Rename"), systemImage: "pencil") {
                        newName = layer.name
                        renaming = layer
                    }
                    InkMenuItemButton(layer.hiddenOnPage ? CanvasL10n.tr("Show on this page") : CanvasL10n.tr("Hide on this page"),
                           systemImage: "doc.badge.ellipsis") {
                        model.setLayerHiddenOnPage(layer.id, hidden: !layer.hiddenOnPage)
                    }
                    InkMenuItemButton(CanvasL10n.tr("Duplicate"), systemImage: "plus.square.on.square") { model.duplicateLayer(layer.id) }
                    if layer.order > (live.last?.order ?? 0) {
                        InkMenuItemButton(CanvasL10n.tr("Merge down"), systemImage: "arrow.down.to.line") { model.mergeLayerDown(layer.id) }
                    }
                    Divider()
                    InkMenuItemButton(CanvasL10n.tr("Delete layer"), systemImage: "trash", role: .destructive) { model.deleteLayer(layer.id) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(CanvasL10n.tr("Layer menu"))
            }
            if active {
                InkSlider(Text(verbatim: CanvasL10n.format("Opacity of %@", layer.displayName)), value: Binding(
                    get: { Double(layer.opacity) },
                    set: { value in
                        var next = layer
                        next.opacity = Float(value)
                        model.updateLayer(next)
                    }
                ), in: 0.1...1, valueText: Text(verbatim: "\(Int((layer.opacity * 100).rounded())) %"))
                .font(.caption)
            }
        }
        // The active layer as a selected list row: fill and accent edge (InkListRowBackground), not the fill alone.
        .listRowBackground(colors.surfaceRaised.overlay(InkListRowBackground(isSelected: active)))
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
