// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

/// The import sheet of flow 1: choose the app, then its export, then the
/// shelf fills up while the import runs, and the summary at the end.
struct ImportSheet: View {
    let request: ImportSheetRequest
    var inDetail = false

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The steps after "choose the app", in a navigation stack: the
    /// system's Back and the swipe from the edge go back.
    @State private var path: [ImportApp] = []
    @State private var query = ""
    @State private var showSearch = false
    @State private var moreApps = false
    @State private var direct: LumenImportSource?
    @State private var exchange = ExchangeController()
    var controlContrast = LumenControlContrast()
    @State private var appleNotes = false
    @State private var sheetWidth: CGFloat = 0
    @State private var selectionGeneration = 0
    @State private var pickerGeneration = 0
    private var wide: Bool {
        inDetail && LumenImport.usesColumns(width: sheetWidth, pad: UIDevice.current.userInterfaceIdiom == .pad,
                                                   accessibilitySize: typeSize.isAccessibilitySize)
    }

    @State private var gridWidth: CGFloat = 0
    @State private var picking = false
    @State private var fileChoice = ImportFileChoice.export
    @State private var picked: [URL] = []
    @State private var pickedMeta = ""
    /// Choosing a backup on a WebDAV server, while its sheet is open.
    @State private var server: ServerImport?
    /// The copy from the server among `picked`; removed once it is not needed.
    @State private var serverCopy: URL?
    @State private var choices = ImportChoices()
    @State private var showHowTo = false
    // OneNote through a Microsoft account.
    @State private var oneNote: OneNoteSession?
    @State private var oneNoteBooks: [OneNoteNotebookInfo] = []
    @State private var chosenBooks: Set<String> = []
    @State private var signingIn = false
    @State private var signInError: String?
    @State private var oneNoteFile = false
    @State private var signIn = CloudSignIn()

    private var run: ImportRun? { store.importRun }

    var body: some View {
        Group {
            if let run {
                if let summary = run.summary {
                    ImportReportView(summary: summary) { close() }
                } else {
                    NavigationStack {
                        Group {
                            if let pdf = run.pdfRequest {
                                PDFImportPrompt(name: pdf.name, recoverable: pdf.recoverable, choose: run.resolvePDF)
                            } else {
                                ImportProgressView(run: run) { close() }
                            }
                        }
                        .background(colors.surfaceRaised)
                        .importTitle(Text("Importing"))
                        .navigationBarBackButtonHidden(true)
                    }
                }
            } else {
                // Keep the iPad detail at the root. A pushed source covers that
                // root and stops it observing the sidebar giving its width back.
                NavigationStack(path: inDetail ? .constant([]) : $path) {
                    sourceLayout
                        .background(colors.surfaceRaised)
                        .importTitle(inlineSource.map { Text(verbatim: sourceName($0)) } ?? (LumenImport.isOn ? Text(verbatim: "") : Text("Import notes")))
                        .toolbar {
                            closeItem
                            if inlineSource != nil || (LumenImport.isOn && wide && !path.isEmpty) {
                                ToolbarItem(placement: .navigation) {
                                    InkBarButton {
                                        if wide { selectionGeneration += 1 }
                                        path = []
                                    } label: {
                                        Label("Back", systemImage: "chevron.backward")
                                    }
                                    .disabled(wide && (signingIn || picking))
                                    .accessibilityIdentifier("import.sources.back")
                                }
                            } else if LumenImport.isOn {
                                ToolbarItem(placement: .primaryAction) {
                                    InkBarButton {
                                        showSearch.toggle()
                                        if !showSearch { query = "" }
                                    } label: { Image(systemName: "magnifyingglass") }
                                    .accessibilityLabel(Text("Search apps and file types"))
                                    .accessibilityIdentifier("import.toggleSearch")
                                }
                            }
                        }
                        // Lumen: a solid header, so the scrolled cards never show through the title.
                        .modifier(LumenImportHeader())
                        .navigationDestination(for: ImportApp.self) { app in
                            sourceStep(app)
                                .background(colors.surfaceRaised)
                                .importTitle(Text(verbatim: sourceName(app)))
                                .toolbar { closeItem }
                                .modifier(LumenImportHeader())
                        }
                }
                .onChange(of: path) { old, new in
                    // Back: the export picked for that app is forgotten.
                    if new.count < old.count {
                        picked = []
                        oneNoteFile = false
                    }
                }
            }
        }
        .background(colors.surfaceRaised)
        .frame(minWidth: 0, idealWidth: LumenImport.isOn && UIDevice.current.userInterfaceIdiom == .pad ? 900 : 640,
               maxWidth: .infinity, minHeight: 0, idealHeight: 720, maxHeight: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { sheetWidth = $0 }
        .modifier(ImportPresentation())
        .background { if LumenImport.isOn { ExchangeHost(controller: exchange) } }
        .interactiveDismissDisabled(exchange.busy != nil || (run != nil && run?.isFinished == false))
        .fileImporter(
            isPresented: $picking,
            allowedContentTypes: pickerTypes,
            allowsMultipleSelection: direct == .archive ? false : direct == .office || fileChoice.allowsMultiple(for: currentApp)
        ) { result in
            guard pickerGeneration == selectionGeneration else { return }
            if case .failure(let error) = result, wide, (error as? CocoaError)?.code != .userCancelled {
                store.errorMessage = error.userMessage
            }
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            if direct == .archive, let url = urls.first {
                exchange.pick(.archive, into: request.folder)
                exchange.picking = nil
                exchange.picked(url, store: store)
            } else if direct == .office {
                start(.other, files: urls)
            } else if let app = fileChoice.directImporter {
                oneNote?.signOut()
                oneNote = nil
                start(app, files: urls)
            } else {
                picked = urls
                pickedMeta = Self.meta(for: urls)
            }
        }
        .onChange(of: AppLockController.shared.allowsSensitiveUI) { if !AppLockController.shared.allowsSensitiveUI { leavePDFImport() } }
        .onChange(of: store.encryption.isUnlocked) { leavePDFImport() }
        .onChange(of: store.backend.map(ObjectIdentifier.init)) { leavePDFImport() }
        .onDisappear {
            closeServer()
            dropServerCopy()
            // Moving between presenters is not a dismissal, even at a foreground PDF prompt.
            if LumenImport.isOn, store.importSheet?.id == request.id, store.importRun != nil { return }
            leavePDFImport(dismissing: true)
            // A finished run is forgotten once its report closes; one still
            // running keeps going and says so in a toast.
            if let run = store.importRun, run.isFinished { store.importRun = nil }
            // An account that was not used for an import is signed out.
            if store.importRun == nil { oneNote?.signOut() }
        }
        // Anything else picked, or nothing: the copy from the server goes.
        .onChange(of: picked) { _, now in
            if let copy = serverCopy, !now.contains(copy) { dropServerCopy() }
        }
        .sheet(isPresented: Binding(get: { server != nil }, set: { if !$0 { closeServer() } })) {
            if let server {
                ServerImportView(server: server, onCancel: closeServer)
                    .inkThemed()
                    .presentationSizing(.form)
                    .interactiveDismissDisabled(server.work != nil || server.partial != nil)
            }
        }
        .sheet(isPresented: $showHowTo) {
            HowToExportView(onPDFOnly: {
                showHowTo = false
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    pickFiles(.pdfOnly)
                }
            }).inkThemed()
        }
        .sheet(item: Binding(
            get: { store.importRun?.passwordRequest },
            set: { if $0 == nil, !LumenImport.isOn { store.importRun?.cancelPassword() } }
        )) { request in
            EncryptedArchivePasswordSheet(fileName: request.fileName, initialError: request.error) { password in
                store.importRun?.submitPassword(password)
                return nil
            } onCancel: {
                store.importRun?.cancelPassword()
            } onSkip: {
                store.importRun?.skipPassword()
            }
            .inkThemed()
            .interactiveDismissDisabled(LumenImport.isOn)
            .presentationSizing(.form)
        }
        .sheet(item: Binding(
            get: { store.importRun?.duplicateRequest },
            set: { if $0 == nil, !LumenImport.isOn { store.importRun?.resolveDuplicate(.skip, applyToRemaining: false) } }
        )) { request in
            ImportDuplicateSheet(request: request) { choice, applyToRemaining in
                store.importRun?.resolveDuplicate(choice, applyToRemaining: applyToRemaining)
            }
            .inkThemed()
            .presentationSizing(.form)
        }
        // An error while the sheet is up shows on it, not under it.
        .storeErrorAlert(store)
    }

    private func leavePDFImport(dismissing: Bool = false) {
        if selectionGeneration > 0, run == nil {
            selectionGeneration += 1
            picking = false
            picked = []
            if !dismissing { close() }
        }
        guard let run, run.requiresForeground, !run.isFinished else { return }
        run.leavePDFImport()
        store.importRun = nil
    }

    private var pickerTypes: [UTType] {
        switch direct {
        case .archive: ExchangeController.contentTypes(.archive)
        case .office: ["docx", "pptx", "xlsx"].compactMap { UTType(filenameExtension: $0) }
        default: fileChoice.contentTypes(for: currentApp)
        }
    }

    private var currentApp: ImportApp? { path.last }

    private func close() {
        if inDetail { store.importSheet = nil } else { dismiss() }
    }

    private var closeItem: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            SheetCloseButton { close() }
                .accessibilityIdentifier("import.close")
        }
    }

    // MARK: Step 1, choose the app

    private var inlineSource: ImportApp? { inDetail && !wide ? currentApp : nil }

    @ViewBuilder private var sourceLayout: some View {
        if wide, !LumenImport.isOn || !path.isEmpty {
            HStack(spacing: 0) {
                pickStep
                    .frame(width: min(360, sheetWidth * 0.41))
                    .disabled(signingIn || picking)
                    .accessibilityIdentifier("import.sources")
                Divider()
                if let app = currentApp {
                    sourceStep(app)
                        .id(app)
                        .id(selectedSource)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("import.detail")
                }
            }
            .onAppear {
                if !LumenImport.isOn && path.isEmpty { choose(.other, apple: true) }
            }
        } else if let inlineSource {
            sourceStep(inlineSource)
        } else {
            pickStep
        }
    }

    private var selectedSource: LumenImportSource? {
        guard let app = currentApp else { return nil }
        if appleNotes { return .appleNotes }
        if app == .noteful || app == .starnote { return .pdfs }
        return app == .goodnotes || app == .notability ? .notebooks : .app(app)
    }

    private var pickStep: some View {
        let groups = ImportApp.groups(matching: query)
        return ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                if LumenImport.isOn {
                    if showSearch { searchField } else { bannerText }
                    lumenSources
                    if query.isEmpty {
                        InkTapArea { moreApps.toggle() } label: {
                            HStack {
                                Text(verbatim: LumenImportStrings.tr("More apps"))
                                Spacer()
                                Image(systemName: moreApps ? "chevron.up" : "chevron.down")
                            }.font(.subheadline.weight(.medium)).foregroundStyle(colors.onSurfaceMuted)
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("import.moreApps")
                        if moreApps { sourceGrid(LumenImportSource.additional) }
                    }
                    earlierImports
                } else {
                    banner
                    searchField
                }
                if LumenImport.isOn ? LumenImportSource.matching(query).isEmpty : groups.isEmpty {
                    Text("No app with that name yet. Export your notes as PDF or Markdown and choose Other files.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .padding(.vertical, Tokens.Spacing.s3)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("import.noMatch")
                }
                ForEach(LumenImport.isOn ? [] : groups, id: \.group) { entry in
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        Text(verbatim: entry.group.title.uppercased(with: AppSettings.shared.locale))
                            .font(.footnote.weight(.semibold))
                            .tracking(0.4)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .padding(.top, Tokens.Spacing.s1)
                            .accessibilityAddTraits(.isHeader)
                        AppGrid(apps: entry.apps) { app in
                            choose(app)
                        }
                    }
                }
                InkTapArea { showHowTo = true } label: {
                    Label("How to export from each app", systemImage: "info.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.accent)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("import.howTo")
            }
            .padding(EdgeInsets(top: 20, leading: 24, bottom: 24, trailing: 24))
        }
        .background(LumenImport.isOn ? colors.surfaceGrouped : colors.surfaceRaised)
        .scrollDismissesKeyboard(.interactively)
    }

    private func sourceName(_ app: ImportApp) -> String {
        appleNotes && app == .other ? LumenImportStrings.tr("Apple Notes") : app.name
    }

    private func choose(_ app: ImportApp, apple: Bool = false) {
        if wide {
            guard currentApp != app || appleNotes != apple else { return }
            selectionGeneration += 1
            oneNoteFile = false
            signInError = nil
            pickedMeta = ""
        }
        appleNotes = apple
        picked = []
        choices = ImportChoices()
        path = [app]
    }

    private var lumenSources: some View {
        let sources = query.isEmpty ? LumenImportSource.ordered : LumenImportSource.matching(query)
        return sourceGrid(sources.filter { $0 != .archive || store.backend is ExchangeBackend })
    }

    private func sourceGrid(_ sources: [LumenImportSource]) -> some View {
        let standing = gridWidth >= 520 && !typeSize.isAccessibilitySize
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: standing ? 3 : 1)
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(sources, id: \.self) { source in
                let selected = wide && selectedSource == source
                if source == .archive || source == .office {
                    InkTapArea {
                        direct = source
                        pickerGeneration = selectionGeneration
                        picking = true
                    } label: { LumenImportSourceCard(app: .other, standing: standing, source: source) }
                    .accessibilityIdentifier(source == .archive ? "import.app.archive" : "import.app.office")
                } else if source == .notebooks || source == .pdfs {
                    InkMenuButton {
                        ForEach(source.routes) { app in
                            InkMenuItemButton { choose(app) } label: { Text(verbatim: app.name) }
                                .accessibilityIdentifier("import.app.\(app.id)")
                        }
                    } label: {
                        LumenImportSourceCard(app: source == .pdfs ? .noteful : .goodnotes, standing: standing, source: source, selected: selected)
                    }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier(source == .pdfs ? "import.app.pdfs" : "import.app.notebooks")
                } else if let app = source.routes.first {
                    InkTapArea { choose(app, apple: source == .appleNotes) } label: {
                        LumenImportSourceCard(app: app, standing: standing, source: source, selected: selected)
                    }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier(source == .appleNotes ? "import.app.appleNotes" : "import.app.\(app.id)")
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
    }

    @ViewBuilder private var earlierImports: some View {
        #if canImport(InksteadCore)
        if query.isEmpty, let backend = store.backend as? CoreLibraryBackend {
            ImportHistoryView(library: backend.library, revision: store.revision)
                .id(ObjectIdentifier(backend))
        }
        #endif
    }

    /// The tiles and the mark beside the words where there is room (iPad),
    /// above them on a phone; the words keep the full width there. At the
    /// accessibility text sizes only the words.
    @ViewBuilder
    private var banner: some View {
        Group {
            if typeSize.isAccessibilitySize {
                bannerText
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 20) {
                        bannerArt
                        bannerText.frame(minWidth: 260, maxWidth: .infinity, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                        bannerArt
                        bannerText.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .background(colors.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var bannerArt: some View {
        if LumenImport.isOn {
            LumenImportBannerArt()
        } else {
            classicBannerArt
        }
    }

    private var classicBannerArt: some View {
        HStack(spacing: 20) {
            ZStack(alignment: .topLeading) {
                appTile("N").rotationEffect(.degrees(-8)).offset(x: 0, y: 14)
                appTile("O").offset(x: 16, y: 4)
                appTile("G", strong: true).rotationEffect(.degrees(6)).offset(x: 34, y: 18)
            }
            .frame(width: 88, height: 64, alignment: .topLeading)
            .environment(\.layoutDirection, .leftToRight)
            Image(systemName: "arrow.forward")
                .font(.body.weight(.semibold))
                .foregroundStyle(colors.outlineStrong)
            BrandMark()
                .frame(height: 56)
        }
        .accessibilityHidden(true)
    }

    private var bannerText: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Bring your notes along")
                .font(LumenImport.isOn ? .largeTitle.bold() : .title3.bold())
                .accessibilityAddTraits(.isHeader)
                .foregroundStyle(colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
            Text("Ink stays editable where the source allows it. Your originals are never changed.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// A letter tile of the banner's picture; the picture keeps its size (it is decoration).
    private func appTile(_ letter: String, strong: Bool = false) -> some View {
        Text(verbatim: letter)
            .font(.system(.callout, weight: .bold))
            .dynamicTypeSize(.large)
            .foregroundStyle(strong ? colors.onSurface : colors.onSurfaceMuted)
            .frame(width: 40, height: 40)
            .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(colors.outline))
    }

    private var searchField: some View {
        InkSearchField(Text("Search apps and file types"), text: $query, cancelLabel: Text("Cancel"), fieldIdentifier: "import.search", softFill: LumenImport.isOn && !controlContrast.needsEdge)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }

    // MARK: Step 2, choose the export

    private func sourceStep(_ app: ImportApp) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle(L10n.tr("1. Get your notes out of \(sourceName(app))"))
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(steps(app).enumerated()), id: \.offset) { index, line in
                            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                                // Lumen: a dot, as the section above already has the number (no "1." under "1.").
                                Text(verbatim: LumenImport.isOn ? "•" : L10n.number(index + 1) + ".")
                                    .monospacedDigit()
                                Text(verbatim: line)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurface)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    if app != .other {
                        InkButton("I only have PDFs", variant: .quiet) { pickFiles(.pdfOnly) }
                            .accessibilityIdentifier("import.pdfOnly")
                    }
                }
                if usesAccount(app) {
                    accountStep
                } else {
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle(L10n.tr("2. Choose the export"))
                    if picked.isEmpty {
                        InkTapArea { pickFiles() } label: {
                            VStack(spacing: 6) {
                                Image(systemName: "folder")
                                    .font(.title3)
                                    .foregroundStyle(colors.accent)
                                Text("Choose in Files")
                                    .font(.callout.weight(.semibold))
                                    .foregroundStyle(colors.onSurface)
                                Text(verbatim: app.accepts)
                                    .font(.footnote)
                                    .foregroundStyle(colors.onSurfaceMuted)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(Tokens.Spacing.s4)
                            .frame(maxWidth: .infinity, minHeight: 108)
                            .background(colors.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(colors.outlineStrong, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("import.choose")
                        // Goodnotes can back up to a WebDAV server.
                        if app == .goodnotes, CoreBridge.serverFiles != nil {
                            InkButton(variant: .quiet, action: chooseServer) {
                                Text(verbatim: ServerImportStrings.tr("Choose on a WebDAV server"))
                            }
                            .accessibilityIdentifier("import.chooseServer")
                        }
                    } else {
                        pickedRow
                    }
                    if app.signsIn {
                        InkTapArea {
                            withInkAnimation(Tokens.Motion.crossfade) { oneNoteFile = false }
                        } label: {
                            Text("Sign in with Microsoft instead")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(colors.accent)
                                .frame(minHeight: Tokens.Size.hitTarget)
                        }
                        .accessibilityIdentifier("import.onenote.useAccount")
                    }
                }
                }
                if !app.options.isEmpty {
                    optionsStep(app)
                }
                let ready = canStart(app)
                InkTapArea { start(app) } label: {
                    Text("Start import")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(ready ? colors.onAccent : colors.onSurfaceMuted)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(ready ? colors.accent : colors.outline)
                        )
                }
                .disabled(!ready)
                .accessibilityIdentifier("import.start")
            }
            .padding(EdgeInsets(top: 20, leading: 24, bottom: 24, trailing: 24))
        }
    }

    private var pickedRow: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: picked.count == 1 && picked[0].hasDirectoryPath ? "folder" : "doc")
                .font(.title3)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: picked.count == 1 ? picked[0].lastPathComponent : L10n.tr("\(picked.count) files"))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(wrappingAtLargeSizes: 2)
                if !pickedMeta.isEmpty {
                    Text(verbatim: pickedMeta).font(.footnote)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            InkTapArea { if serverCopy != nil { chooseServer() } else { pickFiles() } } label: {
                Text("Change")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 10)
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("import.change")
        }
        .foregroundStyle(colors.onAccentContainer)
        .padding(.horizontal, 14)
        .padding(.vertical, Tokens.Spacing.s2)
        .background(colors.accentContainer, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("import.picked")
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(verbatim: text.uppercased(with: AppSettings.shared.locale))
            .font(.footnote.weight(.semibold))
            .tracking(0.4)
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityAddTraits(.isHeader)
    }

    private func chooseServer() {
        guard let files = CoreBridge.serverFiles else { return }
        closeServer()
        let generation = selectionGeneration
        server = ServerImport(files: files, extensions: ["goodnotes"]) { copy in
            closeServer()
            guard generation == selectionGeneration, run == nil else { return ServerImport.remove(copy) }
            dropServerCopy()
            picked = [copy]
            serverCopy = copy
            pickedMeta = Self.meta(for: picked)
        }
    }

    private func dropServerCopy() {
        if let copy = serverCopy { ServerImport.remove(copy) }
        serverCopy = nil
    }

    private func closeServer() {
        server?.close()
        server = nil
    }

    private func pickFiles(_ choice: ImportFileChoice = .export) {
        direct = nil
        #if DEBUG
        // Supply a local document in place of the system picker. The regular importer handles it.
        if LumenImport.isOn, TestSwitches.has("-import.localPDF") {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Lecture.pdf")
            do {
                try StubPDF.blankDocument().write(to: url)
                picked = [url]
                pickedMeta = Self.meta(for: picked)
            } catch { assertionFailure("Could not prepare the PDF") }
            return
        }
        if LumenImport.isOn, TestSwitches.has("-import.localDocument") {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Field journal.md")
            do {
                try "# Field journal".write(to: url, atomically: true, encoding: .utf8)
                picked = [url]
                pickedMeta = Self.meta(for: picked)
            } catch { assertionFailure("Could not prepare the import document") }
            return
        }
        #endif
        pickerGeneration = selectionGeneration
        fileChoice = choice
        picking = true
    }

    private func start(_ app: ImportApp, files: [URL]? = nil) {
        guard files.map({ !$0.isEmpty }) ?? canStart(app), store.backend != nil else { return }
        let run = ImportRun(app: app, parent: request.folder, choices: files == nil ? choices : ImportChoices())
        let folder = request.folder
        store.importRun = run
        let done: (ImportSummary) -> Void = { [weak store] summary in
            guard let store else { return }
            // Closed while it ran: a toast says it is done.
            if store.importSheet == nil { store.importFinishedInBackground(summary, folder: folder) }
        }
        if usesAccount(app), let oneNote {
            // In the account's order.
            let ids = oneNoteBooks.map(\.id).filter { chosenBooks.contains($0) }
            run.startOneNote(oneNote, notebooks: ids, store: store, onFinish: done)
        } else {
            if files == nil, let copy = serverCopy {
                // The run removes it when it is done; it may outlive this sheet.
                run.serverCopy = copy
                serverCopy = nil
            }
            run.start(files ?? picked, store: store, lumenPDF: LumenImport.isOn, onFinish: done)
        }
    }

    private func canStart(_ app: ImportApp) -> Bool {
        usesAccount(app) ? oneNote != nil && !chosenBooks.isEmpty : !picked.isEmpty
    }

    /// OneNote is read from the account unless the person chose a file.
    private func usesAccount(_ app: ImportApp) -> Bool { app.signsIn && !oneNoteFile }

    private func steps(_ app: ImportApp) -> [String] {
        if appleNotes, app == .other {
            return [LumenImportStrings.tr("Export your notes from Apple Notes and save them in Files."),
                    LumenImportStrings.tr("Choose the exported files or folder.")]
        }
        return usesAccount(app) ? app.signInSteps : app.steps
    }

    // MARK: Step 3, options

    private func optionsStep(_ app: ImportApp) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            sectionTitle(L10n.tr("3. Options"))
            ForEach(app.options) { option in
                InkToggle(isOn: Binding(
                    get: { option.isOn(choices) },
                    set: { _ in choices = option.toggled(choices) }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: option.label)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                        Text(verbatim: option.meta)
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tint(colors.accent)
                .frame(minHeight: Tokens.Size.hitTarget)
                .padding(.vertical, 4)
                .accessibilityIdentifier("import.option.\(option.rawValue)")
            }
        }
    }

    // MARK: Step 2 for OneNote, the Microsoft account

    @ViewBuilder
    private var accountStep: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(L10n.tr("2. Connect your account"))
            if let error = signInError {
                Text(verbatim: error)
                    .font(.footnote)
                    .foregroundStyle(colors.danger)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("import.onenote.error")
            }
            if oneNote == nil {
                let configured = OneNoteConfig.isConfigured()
                InkTapArea { Task { await signInToMicrosoft() } } label: {
                    HStack(spacing: Tokens.Spacing.s2) {
                        if signingIn {
                            ProgressView().tint(colors.onAccent)
                        } else {
                            Image(systemName: "lock")
                        }
                        Text("Sign in with Microsoft")
                    }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(configured ? colors.onAccent : colors.onSurfaceMuted)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(configured ? colors.accent : colors.outline)
                    )
                }
                .disabled(!configured || signingIn)
                .accessibilityIdentifier("import.onenote.signIn")
                if !configured {
                    Text("Not configured in this build")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .accessibilityIdentifier("import.onenote.notConfigured")
                }
                Text("Read-only: Inkstead reads your notebooks once and forgets the sign-in afterwards.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                notebookList
            }
            InkTapArea {
                withInkAnimation(Tokens.Motion.crossfade) { oneNoteFile = true }
            } label: {
                Text("Or choose a OneNote file (.one, .onepkg, .mht)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .frame(minHeight: Tokens.Size.hitTarget)
            }
            .accessibilityIdentifier("import.onenote.useFile")
        }
    }

    private var notebookList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label("Signed in to Microsoft", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                Spacer()
                InkButton("Sign out", variant: .quiet) {
                    oneNote?.signOut()
                    withInkAnimation(Tokens.Motion.crossfade) {
                        oneNote = nil
                        oneNoteBooks = []
                        chosenBooks = []
                    }
                }
                .accessibilityIdentifier("import.onenote.signOut")
            }
            .padding(.horizontal, 14)
            if oneNoteBooks.isEmpty {
                Text("This account has no notebooks.")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(14)
            }
            ForEach(oneNoteBooks) { book in
                let on = chosenBooks.contains(book.id)
                InkTapArea {
                    if on { chosenBooks.remove(book.id) } else { chosenBooks.insert(book.id) }
                } label: {
                    HStack(spacing: Tokens.Spacing.s3) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(verbatim: book.name)
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(colors.onSurface)
                            Text(verbatim: book.sectionsText)
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // iOS marks the chosen rows of a list with a check.
                        Image(systemName: "checkmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(colors.accent)
                            .opacity(on ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .overlay(alignment: .top) { Rectangle().fill(colors.outline).frame(height: 1) }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("import.onenote.notebook.\(book.id)")
            }
        }
        .padding(.vertical, 6)
        .background(colors.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colors.outline))
    }

    /// Opens Microsoft's sign-in in a system browser sheet, then lists the
    /// notebooks. Every notebook starts chosen.
    private func signInToMicrosoft() async {
        let generation = selectionGeneration
        signingIn = true
        signInError = nil
        defer { signingIn = false }
        let service = OneNoteConfig.service
        let stub = TestSwitches.has("-onenote.stub")
        let redirectURI = stub ? "msauth.org.inkstead.app://auth" : OneNoteConfig.redirectURI()
        do {
            let request = try service.signInStart(clientID: OneNoteConfig.clientID(), redirectURI: redirectURI)
            let redirect: URL
            if stub {
                redirect = URL(string: "\(redirectURI)?code=stub&state=\(request.state)") ?? request.url
            } else {
                redirect = try await signIn.run(url: request.url, redirectURI: redirectURI)
            }
            let box = UncheckedSendable(service)
            let session = try await Task.detached(priority: .userInitiated) {
                UncheckedSendable(try box.value.signInFinish(redirect: redirect))
            }.value.value
            let sessionBox = UncheckedSendable(session)
            let books = try await Task.detached(priority: .userInitiated) {
                try sessionBox.value.notebooks()
            }.value
            guard generation == selectionGeneration else {
                session.signOut()
                return
            }
            withInkAnimation(Tokens.Motion.crossfade) {
                oneNote = session
                oneNoteBooks = books
                chosenBooks = Set(books.map(\.id))
            }
        } catch CloudSignInError.cancelled {
            // Closed by the person: nothing to say.
        } catch {
            guard generation == selectionGeneration else { return }
            signInError = error.localizedDescription
        }
    }

    /// "214 KB" for a file, "3 files, 12 MB" for several, "Folder" for a folder.
    static func meta(for urls: [URL]) -> String {
        if urls.count == 1, urls[0].hasDirectoryPath { return L10n.tr("Folder") }
        var bytes: Int64 = 0
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            bytes += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        let size = bytes > 0 ? bytes.formatted(.byteCount(style: .file).locale(AppSettings.shared.locale)) : ""
        return size
    }
}

/// The app rows of one group, two side by side where there is room.
private struct AppGrid: View {
    let apps: [ImportApp]
    let onPick: (ImportApp) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .callout) private var tile: CGFloat = 40
    @State private var width: CGFloat = 600

    var body: some View {
        let count = typeSize.isAccessibilitySize || width < 440 ? 1 : 2
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: count),
                  spacing: 10) {
            ForEach(apps) { app in
                InkTapArea { onPick(app) } label: {
                    HStack(spacing: Tokens.Spacing.s3) {
                        Text(verbatim: app.initial)
                            .font(.callout.weight(.bold))
                            .foregroundStyle(colors.onSurface)
                            .frame(width: tile, height: tile)
                            .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: app.name)
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(colors.onSurface)
                            Text(verbatim: app.what)
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(colors.outlineStrong)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
                    .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colors.outline))
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("import.app.\(app.rawValue)")
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

// MARK: - Importing

/// "Bringing your notebooks over": the progress, the shelf that fills with
/// what came in, and the counts.
private struct ImportProgressView: View {
    let run: ImportRun
    let onBackground: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let slots = 7

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Loader, words and percent in one row where there is room;
                // on a phone or at large text the loader goes above and the
                // percent under the bar.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 18) {
                        InkLoader(size: 72)
                            .accessibilityHidden(true)
                        progressTitle
                            .frame(minWidth: 240, maxWidth: .infinity, alignment: .leading)
                        percent
                    }
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                        HStack {
                            InkLoader(size: 56)
                                .accessibilityHidden(true)
                            Spacer(minLength: Tokens.Spacing.s2)
                            percent
                        }
                        progressTitle
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                ProgressBar(fraction: Double(run.percent) / 100)
                    .accessibilityElement()
                    .accessibilityLabel(Text("Import progress"))
                    .accessibilityValue(Text(verbatim: L10n.number(run.percent) + "%"))
                shelf
                tiles
                if run.requiresForeground {
                    if run.canStop {
                        InkButton("Stop import", variant: .secondary) { run.stop() }
                            .disabled(run.isStopping)
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 14) {
                            backgroundNote
                                .frame(minWidth: 200, maxWidth: .infinity, alignment: .leading)
                            backgroundButtons
                        }
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                            backgroundNote
                            backgroundButtons
                        }
                    }
                }
            }
            .padding(EdgeInsets(top: 24, leading: 28, bottom: 26, trailing: 28))
        }
        .inkAnimation(Tokens.Motion.crossfade, value: run.done)
    }

    private var backgroundNote: some View {
        Text("You can close this and keep writing. We tell you when it is done.")
            .font(.footnote)
            .foregroundStyle(colors.onSurfaceMuted)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Stop (after the file it is on) where the run has several, and
    /// Continue in background.
    private var backgroundButtons: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            if run.canStop {
                InkButton(variant: .secondary, role: .cancel) { run.stop() } label: {
                    Text(run.isStopping ? LocalizedStringKey("Stopping…") : LocalizedStringKey("Stop import"))
                        .lineLimit(wrappingAtLargeSizes: 1)
                }
                .disabled(run.isStopping)
                .fixedSize()
                .accessibilityHint(Text("What came over so far stays in your library."))
                .accessibilityIdentifier("import.stop")
            }
            InkTapArea(action: onBackground) {
                Text("Continue in background")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 48)
                    .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outlineStrong))
            }
            .fixedSize()
            .accessibilityIdentifier("import.background")
        }
    }

    private var progressTitle: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(run.app.importer == .notebooks ? "Bringing your notebooks over" : "Bringing your notes over")
                .font(.title2.weight(.bold))
                .foregroundStyle(colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: run.progressText)
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .contentTransition(.numericText())
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("import.progressText")
                Spacer(minLength: Tokens.Spacing.s2)
            }
        }
    }

    private var percent: some View {
        Text(verbatim: L10n.number(run.percent) + "%")
            .font(.title.weight(.bold).monospacedDigit())
            .foregroundStyle(colors.accent)
            .contentTransition(.numericText())
            .fixedSize()
            .accessibilityHidden(true)
    }

    private var shelf: some View {
        let shown = Array(run.arrived.prefix(Self.slots))
        let more = run.arrived.count - shown.count
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(alignment: .firstTextBaseline) {
                Text("Just arrived")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                Spacer()
                if more > 0 {
                    Text(verbatim: L10n.tr("+\(more) more"))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            HStack(alignment: .bottom, spacing: 10) {
                ForEach(0..<Self.slots, id: \.self) { index in
                    if index < shown.count {
                        MiniCover(entry: shown[index])
                            .frame(width: 60, height: 80)
                            .transition(.inkPop(anchor: .bottom))
                    } else {
                        coverShape
                            .strokeBorder(colors.outline, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            .frame(width: 60, height: 80)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .clipped()
            .background(colors.surface, in: UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14, style: .continuous))
            .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 4) }
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Just imported"))
            .accessibilityValue(Text(verbatim: run.arrived.map(\.shownName).joined(separator: ", ")))
            Text(verbatim: run.arrived.last.map { L10n.tr("\($0.shownName) just arrived") } ?? L10n.tr("Reading the export"))
                .font(.footnote)
                .foregroundStyle(colors.onSurface)
                .lineLimit(wrappingAtLargeSizes: 1)
        }
    }

    @ViewBuilder
    private var tiles: some View {
        let unit: String = run.app.importer == .notebooks
            ? L10n.tr("of \(run.total) notebooks")
            : L10n.tr("of \(run.total) files")
        let columns = typeSize.isAccessibilitySize ? 1 : 3
        if run.app.importer != .folder {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: columns), alignment: .leading, spacing: 10) {
                ImportCountTile(value: run.done, label: unit)
                if run.app.importer == .notebooks {
                    ImportCountTile(value: run.pages, label: L10n.tr("pages as ink"))
                }
            }
        }
    }
}

/// A number over its label, on the sunken surface.
struct ImportCountTile: View {
    let value: Int
    let label: String
    var large = false
    var history = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value, format: .number.locale(AppSettings.shared.locale))
                .font((large ? Font.title : Font.title2).weight(.bold).monospacedDigit())
                .foregroundStyle(colors.onSurface)
                .contentTransition(.numericText())
            Text(verbatim: label)
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Tokens.Spacing.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(history && scheme == .light ? colors.surfaceSunken : colors.surface, in: RoundedRectangle(cornerRadius: large ? 14 : 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// A small cover for the shelf: a notebook's color, a paper card otherwise.
private struct MiniCover: View {
    let entry: LibraryEntry

    @Environment(\.inkColors) private var colors

    var body: some View {
        if entry.kind == .notebook {
            coverShape
                .fill(CoverColor.color(for: entry.notebookID ?? entry.path))
                .overlay(alignment: .leading) {
                    Rectangle().fill(.black.opacity(0.14)).frame(width: 7)
                }
                .clipShape(coverShape)
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(colors.page)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(colors.outline))
                .overlay(
                    Image(systemName: entry.kind.systemImage)
                        .foregroundStyle(colors.onSurfaceMuted)
                )
        }
    }
}

// MARK: - Report

/// The summary at the end of an import (Report A2).
struct ImportReportView: View {
    let summary: ImportSummary
    let onClose: () -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .largeTitle) private var badge: CGFloat = 68
    @ScaledMetric(relativeTo: .body) private var issueIcon: CGFloat = 36
    /// The report as a text file, written when the report shows, for Save full report.
    @State private var reportURL: URL?
    @State private var unlockHelp: String?

    var body: some View {
        // Done stays in the bar while the findings scroll.
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(spacing: 0) {
                        top
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                            let columns = typeSize.isAccessibilitySize ? 1 : (summary.copiedPDFPages ? min(3, summary.tiles.count) : 3)
                            if LumenImport.isOn {
                                let counts = summary.tiles.filter { $0.value > 0 }
                                if !counts.isEmpty {
                                    VStack(spacing: 0) {
                                        ForEach(counts) { tile in
                                            LabeledContent(tile.label, value: L10n.number(tile.value))
                                                .frame(minHeight: 44)
                                        }
                                    }.lumenCard(radius: 22)
                                }
                            } else {
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: columns), alignment: .leading, spacing: 10) {
                                    ForEach(summary.tiles) { tile in
                                        ImportCountTile(value: tile.value, label: tile.label, large: true, history: false)
                                    }
                                }
                            }
                            issues
                        }
                        .padding(EdgeInsets(top: 18, leading: 24, bottom: 18, trailing: 24))
                    }
                }
                actions
            }
            .background(colors.surfaceRaised)
            .navigationTitle(Text("Import report"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Done", action: onClose)
                        .accessibilityIdentifier("report.close")
                }
            }
        }
        .task { writeReport() }
        .storeErrorAlert(store)
        .inkAlert(
            Text("How to unlock"),
            isPresented: Binding(get: { unlockHelp != nil }, set: { if !$0 { unlockHelp = nil } }),
            message: Text(verbatim: unlockHelp ?? ""),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
    }

    private func perform(_ action: ImportSummary.Action) {
        switch action {
        case .open(let path):
            onClose()
            // After the sheet is gone, so the item opens over the library.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                store.open(path: path, from: "import")
            }
        case .howToUnlock(let app):
            unlockHelp = ImportSummary.unlockSteps(appName: app)
        }
    }

    private var top: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(colors.onAccent)
                .frame(width: badge, height: badge)
                .background(Circle().fill(colors.accent))
                .accessibilityHidden(true)
            Text(verbatim: summary.headline)
                .font(.title.weight(.bold))
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("report.title")
            Text(verbatim: summary.subtitle)
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(EdgeInsets(top: 30, leading: 28, bottom: 22, trailing: 28))
        .frame(maxWidth: .infinity)
        .background { DottedPaper(dot: colors.outline, spacing: 22) }
        .overlay(alignment: .bottom) { Rectangle().fill(colors.surfaceSunken).frame(height: 1) }
    }

    @ViewBuilder
    private var issues: some View {
        if let notice = summary.copyNotice {
            Label(notice, systemImage: "doc.on.doc")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
        }
        if summary.issues.isEmpty && !summary.copiedPDFPages {
            Label("Everything came over. Nothing needs a look.", systemImage: "checkmark.circle")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
        } else if !summary.issues.isEmpty {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Text(verbatim: summary.issuesTitle)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(Array(summary.issues.enumerated()), id: \.element.id) { index, issue in
                        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                            Image(systemName: issue.icon)
                                .font(.body.weight(.medium))
                                .foregroundStyle(colors.warning)
                                .frame(width: issueIcon, height: issueIcon)
                                .background(colors.warningContainer, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                issue.title
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(colors.onSurface)
                                issue.detail
                                    .font(.footnote)
                                    .foregroundStyle(colors.onSurfaceMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .combine)
                            if let action = issue.action, let title = issue.actionTitle {
                                InkTapArea { perform(action) } label: {
                                    Text(verbatim: title)
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(colors.onSurface)
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: Tokens.Size.hitTarget)
                                        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(colors.outlineStrong))
                                }
                                .fixedSize()
                                .accessibilityIdentifier("report.finding.action.\(issue.id)")
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, Tokens.Spacing.s3)
                        .overlay(alignment: .top) {
                            if index > 0 { Rectangle().fill(colors.warningContainer).frame(height: 1) }
                        }
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("report.finding.\(issue.id)")
                    }
                }
                .background(colors.warningContainer, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colors.warningContainer))
            }
        }
    }

    private var actions: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Tokens.Spacing.s3))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
        return layout {
            // The system's share sheet, from this button (a popover on iPad).
            Group {
                if let reportURL {
                    ShareLink(item: reportURL) { saveLabel }
                } else {
                    saveLabel.opacity(0.5)
                }
            }
            .accessibilityIdentifier("report.save")
            InkTapArea {
                store.folderRequest = summary.folder
                onClose()
            } label: {
                Text("Show in library")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(colors.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(colors.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .accessibilityIdentifier("report.show")
        }
        .padding(EdgeInsets(top: 4, leading: 24, bottom: 22, trailing: 24))
        .background(colors.surfaceRaised)
    }

    private var saveLabel: some View {
        Text("Save full report")
            .font(.callout.weight(.semibold))
            .foregroundStyle(colors.onSurface)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outline))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// The report as a text file, every issue with its entries.
    private func writeReport() {
        guard reportURL == nil else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(L10n.tr("Import report") + " " + summary.folderName + ".txt")
        do {
            try Data(summary.reportText.utf8).write(to: url)
            reportURL = url
        } catch {
            store.errorMessage = error.localizedDescription
        }
    }
}

extension View {
    /// A step's title in the import sheet's bar. The title keeps its
    /// identifier (`import.title`) for the UI tests.
    fileprivate func importTitle(_ title: Text) -> some View {
        navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    title
                        .font(.headline)
                        .lineLimit(1)
                        // One line in the bar: a long press shows it large (Large Content Viewer).
                        .largeToolbarLabel(title)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("import.title")
                }
            }
    }

    /// The import sheet of flow 1, over the shell.
    func importSheet(_ store: LibraryStore, inDetail: Bool) -> some View {
        modifier(ImportSheetModifier(store: store, inDetail: inDetail))
    }
}

private struct ImportSheetModifier: ViewModifier {
    @Bindable var store: LibraryStore
    let inDetail: Bool

    func body(content: Content) -> some View {
        content.sheet(item: inDetail ? .constant(nil) : $store.importSheet) { request in
            ImportSheet(request: request)
                .environment(store)
                .inkThemed()
        }
    }
}

/// "How to export from each app": every app of the sheet with its steps.
struct HowToExportView: View {
    var onPDFOnly: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            List {
                if let onPDFOnly {
                    Section {
                        InkButton("I only have PDFs", variant: .secondary, action: onPDFOnly)
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("howTo.pdfOnly")
                    }
                }
                ForEach(ImportApp.allCases) { app in
                    Section {
                        ForEach(Array(app.steps.enumerated()), id: \.offset) { index, line in
                            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                                Text(verbatim: L10n.number(index + 1) + ".").monospacedDigit()
                                Text(verbatim: line).fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.subheadline)
                            .accessibilityElement(children: .combine)
                        }
                        if app.signsIn {
                            Text("Or sign in with Microsoft in the import sheet and pick the notebooks.")
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                        Text(verbatim: L10n.tr("Inkstead takes: \(app.accepts)"))
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                    } header: {
                        Text(verbatim: app.name)
                    }
                }
            }
            .navigationTitle(Text("How to export from each app"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Done") { dismiss() }
                        .accessibilityIdentifier("howTo.done")
                }
            }
        }
        .accessibilityIdentifier("import.howToSheet")
    }
}

/// Flow 1: asks whether to skip or keep a copy when an imported item matches
/// one already in the folder, with an option to apply the choice to remaining duplicates.
private struct ImportDuplicateSheet: View {
    let request: ImportRun.DuplicateRequest
    let onDecide: (ImportDuplicateChoice, Bool) -> Void

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .title2) private var badge: CGFloat = 56
    @State private var applyToRemaining = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: Tokens.Spacing.s3) {
                        Image(systemName: "doc.on.doc")
                            .font(.title2)
                            .foregroundStyle(colors.accent)
                            .frame(width: badge, height: badge)
                            .background(Circle().fill(colors.accentContainer))
                            .accessibilityHidden(true)
                        Text("“\(request.itemName)” is already here")
                            .font(.headline)
                            .multilineTextAlignment(.center)
                        Text("A copy is already in “\(request.folderName)”. You can skip it or import a copy anyway.")
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Tokens.Spacing.s2)
                }
                if request.remainingDuplicates > 0 {
                    Section {
                        InkToggle(isOn: $applyToRemaining) {
                            Text("Do the same for the other \(request.remainingDuplicates)")
                                .font(.body)
                                .foregroundStyle(colors.onSurface)
                        }
                        .tint(colors.accent)
                        .accessibilityIdentifier("import.duplicate.applyAll")
                    }
                }
                Section {
                    VStack(spacing: Tokens.Spacing.s2) {
                        InkButton("Import anyway", variant: .primary) {
                            onDecide(.importAnyway, applyToRemaining)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("import.duplicate.importAnyway")

                        InkButton("Skip", variant: .secondary) {
                            onDecide(.skip, applyToRemaining)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("import.duplicate.skip")
                    }
                    .padding(.vertical, Tokens.Spacing.s1)
                }
            }
            .navigationTitle(Text("Duplicate item"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Skip") {
                        onDecide(.skip, applyToRemaining)
                    }
                    .accessibilityIdentifier("import.duplicate.cancel")
                }
            }
        }
        .interactiveDismissDisabled(true)
    }
}

private struct ImportPresentation: ViewModifier {
    func body(content: Content) -> some View {
        if LumenImport.isOn { content }
        else { content.presentationSizing(.form) }
    }
}

/// The import sheet's header in Lumen (LumenFlags.importer): the shared Lumen sheet header (`lumenSolidHeader`) and, on
/// every iOS, the bar on the sheet's raised surface. On iOS 26 the hard scroll edge alone still showed the top row
/// through the bar behind Close (design review 2, import must-fix 3). As before otherwise.
private struct LumenImportHeader: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if LumenImport.isOn {
            content
                .lumenSolidHeader(true, background: colors.surfaceRaised)
                .toolbarBackground(colors.surfaceRaised, for: .navigationBar)
                .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        } else {
            content
        }
    }
}
