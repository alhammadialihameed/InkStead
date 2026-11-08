// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

/// The import sheet of flow 1: choose the app, then its export, then the
/// shelf fills up while the import runs, and the summary at the end.
struct ImportSheet: View {
    let request: ImportSheetRequest

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    private enum Step: Equatable {
        case pick
        case source(ImportApp)
    }

    @State private var step = Step.pick
    @State private var query = ""
    @State private var picking = false
    @State private var picked: [URL] = []
    @State private var pickedMeta = ""
    @State private var goingBack = false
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
        VStack(spacing: 0) {
            if let run {
                if let summary = run.summary {
                    ImportReportView(summary: summary) { close() }
                } else {
                    header(title: Text("Importing"), canBack: false, canClose: false)
                    ImportProgressView(run: run) { dismiss() }
                }
            } else {
                switch step {
                case .pick:
                    header(title: Text("Import notes"), canBack: false, canClose: true)
                    pickStep
                        .transition(.inkSlide(goingBack ? .leading : .trailing, Tokens.Motion.crossfade))
                case .source(let app):
                    header(title: Text(verbatim: app.name), canBack: true, canClose: true)
                    sourceStep(app)
                        .transition(.inkSlide(.trailing, Tokens.Motion.crossfade))
                }
            }
        }
        .background(colors.surfaceRaised)
        .frame(minWidth: 0, idealWidth: 640, maxWidth: .infinity, minHeight: 0, idealHeight: 720, maxHeight: .infinity)
        .presentationSizing(ImportSheetSizing())
        .interactiveDismissDisabled(run != nil && run?.isFinished == false)
        .fileImporter(
            isPresented: $picking,
            allowedContentTypes: currentApp?.contentTypes ?? [],
            allowsMultipleSelection: currentApp?.allowsMultiple ?? false
        ) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            picked = urls
            pickedMeta = Self.meta(for: urls)
        }
        .onDisappear {
            // A finished run is forgotten once its report closes; one still
            // running keeps going and says so in a toast.
            if let run = store.importRun, run.isFinished { store.importRun = nil }
            // An account that was not used for an import is signed out.
            if store.importRun == nil { oneNote?.signOut() }
        }
        .sheet(isPresented: $showHowTo) {
            HowToExportView().inkThemed()
        }
    }

    private var currentApp: ImportApp? {
        if case .source(let app) = step { return app }
        return nil
    }

    private func close() {
        dismiss()
    }

    // MARK: Header

    private func header(title: Text, canBack: Bool, canClose: Bool) -> some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Group {
                if canBack {
                    Button {
                        goingBack = true
                        withInkAnimation(Tokens.Motion.crossfade) {
                            step = .pick
                            picked = []
                            oneNoteFile = false
                        }
                    } label: {
                        HStack(spacing: 2) {
                            Image(systemName: "chevron.backward").font(.body.weight(.semibold))
                            Text("Back")
                        }
                        .font(.callout.weight(.medium))
                        .foregroundStyle(colors.accent)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .padding(.horizontal, Tokens.Spacing.s2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("import.back")
                }
            }
            .frame(width: 100, alignment: .leading)
            title
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("import.title")
            Group {
                if canClose {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Close"))
                    .accessibilityIdentifier("import.close")
                }
            }
            .frame(width: 100, alignment: .trailing)
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: 64)
        .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }
    }

    // MARK: Step 1, choose the app

    private var pickStep: some View {
        let groups = ImportApp.groups(matching: query)
        return ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                banner
                searchField
                if groups.isEmpty {
                    Text("No app with that name yet. Export your notes as PDF or Markdown and choose Other files.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .padding(.vertical, Tokens.Spacing.s3)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("import.noMatch")
                }
                ForEach(groups, id: \.group) { entry in
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        Text(verbatim: entry.group.title.uppercased(with: AppSettings.shared.locale))
                            .font(.footnote.weight(.semibold))
                            .tracking(0.4)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .padding(.top, Tokens.Spacing.s1)
                            .accessibilityAddTraits(.isHeader)
                        AppGrid(apps: entry.apps) { app in
                            goingBack = false
                            withInkAnimation(Tokens.Motion.crossfade) {
                                picked = []
                                choices = ImportChoices()
                                step = .source(app)
                            }
                        }
                    }
                }
                Button { showHowTo = true } label: {
                    Label("How to export from each app", systemImage: "info.circle")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.accent)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("import.howTo")
            }
            .padding(EdgeInsets(top: 20, leading: 24, bottom: 24, trailing: 24))
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var banner: some View {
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
            VStack(alignment: .leading, spacing: 4) {
                Text("Bring your notes along")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(colors.onSurface)
                Text("Ink stays editable where the source allows it. Your originals are never changed.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .background(colors.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func appTile(_ letter: String, strong: Bool = false) -> some View {
        Text(verbatim: letter)
            .font(.callout.weight(.bold))
            .foregroundStyle(strong ? colors.onSurface : colors.onSurfaceMuted)
            .frame(width: 40, height: 40)
            .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(colors.outline))
    }

    private var searchField: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
            TextField(text: $query) { Text("Search apps and file types") }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityLabel(Text("Search apps"))
                .accessibilityIdentifier("import.search")
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(minHeight: Tokens.Size.hitTarget)
        .background(colors.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outline))
    }

    // MARK: Step 2, choose the export

    private func sourceStep(_ app: ImportApp) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle(L10n.tr("1. Get your notes out of \(app.name)"))
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(steps(app).enumerated()), id: \.offset) { index, line in
                            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                                Text(verbatim: L10n.number(index + 1) + ".")
                                    .monospacedDigit()
                                Text(verbatim: line)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurface)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                if usesAccount(app) {
                    accountStep
                } else {
                VStack(alignment: .leading, spacing: 10) {
                    sectionTitle(L10n.tr("2. Choose the export"))
                    if picked.isEmpty {
                        Button { picking = true } label: {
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
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("import.choose")
                    } else {
                        pickedRow
                    }
                    if app.signsIn {
                        Button {
                            withInkAnimation(Tokens.Motion.crossfade) { oneNoteFile = false }
                        } label: {
                            Text("Sign in with Microsoft instead")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(colors.accent)
                                .frame(minHeight: Tokens.Size.hitTarget)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("import.onenote.useAccount")
                    }
                }
                }
                if !app.options.isEmpty {
                    optionsStep(app)
                }
                let ready = canStart(app)
                Button { start(app) } label: {
                    Text("Start import")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(ready ? colors.onAccent : colors.onSurfaceMuted)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(ready ? colors.accent : colors.outline)
                        )
                }
                .buttonStyle(.plain)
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
                    .lineLimit(2)
                if !pickedMeta.isEmpty {
                    Text(verbatim: pickedMeta).font(.footnote)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { picking = true } label: {
                Text("Change")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 10)
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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

    private func start(_ app: ImportApp) {
        guard canStart(app), store.backend != nil else { return }
        let run = ImportRun(app: app, parent: request.folder, choices: choices)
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
            run.start(picked, store: store, onFinish: done)
        }
    }

    private func canStart(_ app: ImportApp) -> Bool {
        usesAccount(app) ? oneNote != nil && !chosenBooks.isEmpty : !picked.isEmpty
    }

    /// OneNote is read from the account unless the person chose a file.
    private func usesAccount(_ app: ImportApp) -> Bool { app.signsIn && !oneNoteFile }

    private func steps(_ app: ImportApp) -> [String] {
        usesAccount(app) ? app.signInSteps : app.steps
    }

    // MARK: Step 3, options

    private func optionsStep(_ app: ImportApp) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            sectionTitle(L10n.tr("3. Options"))
            ForEach(app.options) { option in
                Toggle(isOn: Binding(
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
                Button { Task { await signInToMicrosoft() } } label: {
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
                .buttonStyle(.plain)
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
            Button {
                withInkAnimation(Tokens.Motion.crossfade) { oneNoteFile = true }
            } label: {
                Text("Or choose a OneNote file (.one, .onepkg, .mht)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .frame(minHeight: Tokens.Size.hitTarget)
            }
            .buttonStyle(.plain)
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
                Button("Sign out") {
                    oneNote?.signOut()
                    withInkAnimation(Tokens.Motion.crossfade) {
                        oneNote = nil
                        oneNoteBooks = []
                        chosenBooks = []
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.accent)
                .frame(minHeight: Tokens.Size.hitTarget)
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
                Button {
                    if on { chosenBooks.remove(book.id) } else { chosenBooks.insert(book.id) }
                } label: {
                    HStack(spacing: Tokens.Spacing.s3) {
                        Image(systemName: on ? "checkmark.square.fill" : "square")
                            .font(.title3)
                            .foregroundStyle(on ? colors.accent : colors.outlineStrong)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(verbatim: book.name)
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(colors.onSurface)
                            Text(verbatim: book.sectionsText)
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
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
        signingIn = true
        signInError = nil
        defer { signingIn = false }
        let service = OneNoteConfig.service
        let stub = ProcessInfo.processInfo.arguments.contains("-onenote.stub")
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
            withInkAnimation(Tokens.Motion.crossfade) {
                oneNote = session
                oneNoteBooks = books
                chosenBooks = Set(books.map(\.id))
            }
        } catch CloudSignInError.cancelled {
            // Closed by the person: nothing to say.
        } catch {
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
    @State private var width: CGFloat = 600

    var body: some View {
        let count = typeSize.isAccessibilitySize || width < 440 ? 1 : 2
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: count), spacing: 10) {
            ForEach(apps) { app in
                Button { onPick(app) } label: {
                    HStack(spacing: Tokens.Spacing.s3) {
                        Text(verbatim: app.initial)
                            .font(.callout.weight(.bold))
                            .foregroundStyle(colors.onSurface)
                            .frame(width: 40, height: 40)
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
                .buttonStyle(.plain)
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
                HStack(spacing: 18) {
                    InkLoader(size: 72)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(run.app.importer == .notebooks ? "Bringing your notebooks over" : "Bringing your notes over")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(colors.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: run.progressText)
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .contentTransition(.numericText())
                            .accessibilityIdentifier("import.progressText")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: L10n.number(run.percent) + "%")
                        .font(.system(size: 30, weight: .bold).monospacedDigit())
                        .foregroundStyle(colors.accent)
                        .contentTransition(.numericText())
                        .accessibilityHidden(true)
                }
                ProgressBar(fraction: Double(run.percent) / 100)
                    .accessibilityElement()
                    .accessibilityLabel(Text("Import progress"))
                    .accessibilityValue(Text(verbatim: L10n.number(run.percent) + "%"))
                shelf
                tiles
                HStack(spacing: 14) {
                    Text("You can close this and keep writing. We tell you when it is done.")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(action: onBackground) {
                        Text("Continue in background")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                            .padding(.horizontal, 20)
                            .frame(minHeight: 48)
                            .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outline))
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .accessibilityIdentifier("import.background")
                }
            }
            .padding(EdgeInsets(top: 24, leading: 28, bottom: 26, trailing: 28))
        }
        .inkAnimation(Tokens.Motion.crossfade, value: run.done)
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
                .lineLimit(1)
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
                CountTile(value: run.done, label: unit)
                if run.app.importer == .notebooks {
                    CountTile(value: run.pages, label: L10n.tr("pages as ink"))
                }
            }
        }
    }
}

/// A number over its label, on the sunken surface.
private struct CountTile: View {
    let value: Int
    let label: String
    var large = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value, format: .number.locale(AppSettings.shared.locale))
                .font(.system(size: large ? 26 : 24, weight: .bold).monospacedDigit())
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
        .background(colors.surface, in: RoundedRectangle(cornerRadius: large ? 14 : 12, style: .continuous))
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
    @State private var savedReport: SharedFiles?
    @State private var unlockHelp: String?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    top
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                        let columns = typeSize.isAccessibilitySize ? 1 : 3
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: columns), alignment: .leading, spacing: 10) {
                            ForEach(summary.tiles) { tile in
                                CountTile(value: tile.value, label: tile.label, large: true)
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
        .sheet(item: $savedReport) { shared in
            ShareSheet(items: shared.urls).ignoresSafeArea()
        }
        .alert(
            Text("How to unlock"),
            isPresented: Binding(get: { unlockHelp != nil }, set: { if !$0 { unlockHelp = nil } })
        ) {
            Button("OK", role: .cancel) { unlockHelp = nil }
        } message: {
            Text(verbatim: unlockHelp ?? "")
        }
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
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(colors.onAccent)
                .frame(width: 68, height: 68)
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
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .background(Circle().fill(colors.surfaceRaised))
                    .overlay(Circle().strokeBorder(colors.surfaceSunken))
            }
            .buttonStyle(.plain)
            .padding(14)
            .accessibilityLabel(Text("Close"))
            .accessibilityIdentifier("report.close")
        }
    }

    @ViewBuilder
    private var issues: some View {
        if summary.issues.isEmpty {
            Label("Everything came over. Nothing needs a look.", systemImage: "checkmark.circle")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
        } else {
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
                                .frame(width: 36, height: 36)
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
                                Button { perform(action) } label: {
                                    Text(verbatim: title)
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(colors.onSurface)
                                        .padding(.horizontal, 12)
                                        .frame(minHeight: Tokens.Size.hitTarget)
                                        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(colors.outline))
                                }
                                .buttonStyle(.plain)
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
                .background(colors.warningContainer.opacity(0.35), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colors.warningContainer))
            }
        }
    }

    private var actions: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Tokens.Spacing.s3))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
        return layout {
            Button(action: saveReport) {
                Text("Save full report")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(colors.outline))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("report.save")
            Button {
                store.folderRequest = summary.folder
                onClose()
            } label: {
                Text("Show in library")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(colors.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(colors.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("report.show")
        }
        .padding(EdgeInsets(top: 4, leading: 24, bottom: 22, trailing: 24))
        .background(colors.surfaceRaised)
    }

    /// The report as a text file, every issue with its entries.
    private func saveReport() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(L10n.tr("Import report") + " " + summary.folderName + ".txt")
        do {
            try Data(summary.reportText.utf8).write(to: url)
            savedReport = SharedFiles(urls: [url])
        } catch {
            store.errorMessage = error.localizedDescription
        }
    }
}

extension View {
    /// The import sheet of flow 1, over the shell.
    func importSheet(_ store: LibraryStore) -> some View {
        modifier(ImportSheetModifier(store: store))
    }
}

private struct ImportSheetModifier: ViewModifier {
    @Bindable var store: LibraryStore

    func body(content: Content) -> some View {
        content.sheet(item: $store.importSheet) { request in
            ImportSheet(request: request)
                .environment(store)
                .inkThemed()
        }
    }
}

/// The sheet's size in the design: 640 by 720 points where there is room
/// (a page sheet on iPad), the usual sheet on iPhone.
struct ImportSheetSizing: PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        ProposedViewSize(width: 640, height: 720)
    }
}

/// "How to export from each app": every app of the sheet with its steps.
struct HowToExportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            List {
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
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("howTo.done")
                }
            }
        }
        .accessibilityIdentifier("import.howToSheet")
    }
}
