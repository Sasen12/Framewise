import AppKit
import FramewiseCore
import SwiftUI
import UniformTypeIdentifiers

extension NSSavePanel {
    @MainActor
    func beginFramewiseSheet(completionHandler: @escaping (NSApplication.ModalResponse) -> Void) {
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            beginSheetModal(for: window, completionHandler: completionHandler)
        } else {
            begin(completionHandler: completionHandler)
        }
    }
}

struct ProjectLibraryView: View {
    private enum Layout: String, CaseIterable { case grid, list }
    private enum SortOrder: String, CaseIterable { case recent, name }

    @Bindable var store: EditorStore
    @Bindable var library: RecentProjectsLibrary

    @State private var selectedPath: String?
    @State private var searchText = ""
    @State private var layout = Layout.grid
    @State private var sortOrder = SortOrder.recent
    @State private var showsNewProject = false
    @AppStorage("Framewise.Library.thumbnailSize") private var thumbnailSize = 300.0
    @AppStorage("Framewise.Library.newProjectRequested") private var newProjectRequested = false

    private var visibleProjects: [RecentProjectEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = library.projects.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        switch sortOrder {
        case .recent:
            return filtered.sorted { $0.activityDate > $1.activityDate }
        case .name:
            return filtered.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            libraryToolbar
            Divider()

            ScrollView {
                Group {
                    if layout == .grid {
                        projectGrid
                        if visibleProjects.isEmpty { emptyLibraryMessage }
                    } else {
                        LazyVStack(spacing: 4) {
                            ForEach(visibleProjects) { entry in projectRow(entry) }
                            if visibleProjects.isEmpty { emptyLibraryMessage }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
            }

            Divider()
            footer
        }
        .background(FramewiseStudioPalette.canvas)
        .task { await library.refresh() }
        .onAppear(perform: presentRequestedNewProject)
        .onChange(of: newProjectRequested) { _, requested in
            if requested { presentRequestedNewProject() }
        }
        .sheet(isPresented: $showsNewProject) {
            NewProjectSheet(library: library) { url, startingMedia in
                store.openProject(at: url)
                guard !startingMedia.isEmpty else { return }
                Task { await store.importMedia(startingMedia) }
            }
        }
    }

    private var projectGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: CGFloat(thumbnailSize), maximum: CGFloat(thumbnailSize)), spacing: 22, alignment: .topLeading)],
            alignment: .leading,
            spacing: 24
        ) {
            newProjectTile
            ForEach(visibleProjects) { entry in
                projectTile(entry).frame(width: CGFloat(thumbnailSize))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Label("Local", systemImage: "internaldrive")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(FramewiseStudioPalette.accent)
                .padding(.horizontal, 13)
                .frame(height: 58, alignment: .center)
                .overlay(alignment: .bottom) { FramewiseStudioPalette.accent.frame(height: 2) }
                .accessibilityLabel("Local projects")

            Spacer(minLength: 12)
        }
        .overlay {
            Text("Framewise")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary.opacity(0.88))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 24)
        .frame(height: 58)
        .background(FramewiseStudioPalette.chrome)
    }

    private var libraryToolbar: some View {
        HStack(spacing: 9) {
            Text("Projects")
                .font(.system(size: 13, weight: .semibold))
            Text("\(visibleProjects.count) of \(library.projects.count)")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
            Image(systemName: "minus.magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Slider(value: $thumbnailSize, in: 210...390, step: 15)
                .frame(width: 90)
                .help("Project thumbnail size")
                .accessibilityLabel("Project thumbnail size")
            Image(systemName: "plus.magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Divider().frame(height: 18).padding(.horizontal, 3)
            Menu {
                Button("Most Recent") { sortOrder = .recent }
                Button("Name") { sortOrder = .name }
            } label: {
                Label(sortOrder == .recent ? "Recent" : "Name", systemImage: "arrow.up.arrow.down")
            }
            .menuStyle(.borderlessButton)
            .help("Sort projects")

            Picker("Project view", selection: $layout) {
                Image(systemName: "square.grid.2x2").tag(Layout.grid)
                Image(systemName: "list.bullet").tag(Layout.list)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 72)
            .accessibilityLabel("Project view")

            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(.tertiary)
                TextField("Search projects", text: $searchText)
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Search projects")
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .frame(minWidth: 140, maxWidth: 205)
            .background(.quaternary.opacity(0.42), in: RoundedRectangle(cornerRadius: 6))
        }
        .padding(.horizontal, 24)
        .frame(height: 46)
        .background(FramewiseStudioPalette.chrome)
        .overlay(alignment: .top) { FramewiseStudioPalette.separator.frame(height: 1) }
        .overlay(alignment: .bottom) { FramewiseStudioPalette.separator.frame(height: 1) }
    }

    private var newProjectTile: some View {
        Button { showsNewProject = true } label: {
            VStack(alignment: .leading, spacing: 9) {
                RoundedRectangle(cornerRadius: 7)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.5))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7)
                            .strokeBorder(Color.primary.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                        VStack(spacing: 8) {
                            Image(systemName: "plus.square.on.square")
                                .font(.system(size: 32, weight: .light))
                                .foregroundStyle(Color.accentColor)
                            Text("CREATE PROJECT")
                                .font(.system(size: 9, weight: .bold))
                                .tracking(1.2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                VStack(alignment: .leading, spacing: 3) {
                    Text("New Project")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text("Set a sequence and bring in footage")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Set up a new Framewise project")
        .accessibilityLabel("New Project")
    }

    private func projectThumbnail(_ entry: RecentProjectEntry, aspectRatio: CGFloat = 16.0 / 9.0) -> some View {
        Group {
            if let data = library.thumbnails[entry.id], let image = NSImage(data: data) {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Rectangle()
                    .fill(LinearGradient(colors: [Color.accentColor.opacity(0.3), Color(nsColor: .controlBackgroundColor)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay {
                        Image(systemName: "film")
                            .font(.system(size: 30, weight: .light))
                            .foregroundStyle(.white.opacity(0.7))
                    }
            }
        }
        .aspectRatio(aspectRatio, contentMode: .fit)
        .clipped()
        .task(id: entry.path) {
            guard library.thumbnails[entry.id] == nil else { return }
            library.cacheThumbnail(await ProjectThumbnailRenderer.render(for: entry.url), for: entry)
        }
    }

    private func projectTile(_ entry: RecentProjectEntry) -> some View {
        let isSelected = selectedPath == entry.path
        return Button { selectedPath = entry.path } label: {
            VStack(alignment: .leading, spacing: 9) {
                projectThumbnail(entry)
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7)
                            .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: isSelected ? 2 : 1)
                    }
                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.name)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(entry.activityDescription)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if let editingDetails = entry.editingDetails {
                        Text(editingDetails)
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture(count: 2).onEnded { open(entry) })
        .contextMenu { projectContextMenu(for: entry) }
        .help("Select \(entry.name); double-click or choose Open to continue")
        .accessibilityLabel("\(entry.name), \(entry.activityDescription)")
        .accessibilityAction(named: Text("Open Project")) { open(entry) }
    }

    private func projectRow(_ entry: RecentProjectEntry) -> some View {
        let isSelected = selectedPath == entry.path
        return Button { selectedPath = entry.path } label: {
            HStack(spacing: 12) {
                projectThumbnail(entry, aspectRatio: 16.0 / 9.0)
                    .frame(width: 112, height: 63)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.name)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                    Text(entry.activityDescription)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    if let editingDetails = entry.editingDetails {
                        Text(editingDetails)
                            .font(.system(size: 9, design: .monospaced))
                            .foregroundStyle(.tertiary)
                    }
                }
                Spacer()
                Text(entry.url.deletingLastPathComponent().abbreviatedPath)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 350, alignment: .trailing)
            }
            .padding(7)
            .background(isSelected ? Color.accentColor.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture(count: 2).onEnded { open(entry) })
        .contextMenu { projectContextMenu(for: entry) }
        .accessibilityLabel("\(entry.name), \(entry.activityDescription)")
        .accessibilityAction(named: Text("Open Project")) { open(entry) }
    }

    @ViewBuilder
    private func projectContextMenu(for entry: RecentProjectEntry) -> some View {
        Button("Open Project") { open(entry) }
        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([entry.url]) }
        Divider()
        Button("Remove from Recent Projects", role: .destructive) { library.remove(entry) }
    }

    private var emptyLibraryMessage: some View {
        VStack(spacing: 8) {
            Image(systemName: "film.stack")
                .font(.system(size: 25, weight: .light))
                .foregroundStyle(.secondary)
            Text(searchText.isEmpty ? "No saved projects yet" : "No projects match this search")
                .font(.system(size: 13, weight: .medium))
            Text(searchText.isEmpty ? "Create a project or open one saved on this Mac." : "Try another project name.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield").foregroundStyle(.secondary)
            Text("Projects and source media stay on this Mac.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            if let folder = library.defaultProjectFolderURL {
                Button(action: chooseDefaultFolder) {
                    Label(folder.abbreviatedPath, systemImage: "folder")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .buttonStyle(.borderless)
                .help("Change the default project folder")
                .accessibilityLabel("Default project folder, \(folder.abbreviatedPath)")
            } else {
                Button("Choose Project Folder…", action: chooseDefaultFolder)
                    .buttonStyle(.borderless)
                    .font(.system(size: 10, weight: .medium))
            }
            Spacer()
            Button("New Project…") { showsNewProject = true }
                .buttonStyle(.bordered)
            Button("Open Project…") { importProject() }
                .buttonStyle(.bordered)
                .keyboardShortcut("o", modifiers: .command)
            Button("Open") {
                if let entry = library.projects.first(where: { $0.path == selectedPath }) { open(entry) }
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedPath == nil)
            .help("Open the selected recent project")
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 11)
        .background(.bar)
    }

    private func open(_ entry: RecentProjectEntry) {
        if let bookmark = entry.projectBookmark {
            store.openProject(at: entry.url, bookmark: bookmark)
        } else {
            // Old recents without a saved grant must be selected through the
            // system panel before Framewise reads the project file.
            importProject(startingAt: entry.url.deletingLastPathComponent())
        }
    }

    private func presentRequestedNewProject() {
        guard newProjectRequested else { return }
        newProjectRequested = false
        showsNewProject = true
    }

    private func importProject(startingAt directory: URL? = nil) {
        let panel = NSOpenPanel()
        panel.title = "Open Framewise Project"
        panel.allowedContentTypes = [.framewiseProject]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = directory ?? library.defaultProjectFolderURL
        panel.message = "Choose a Framewise project to open"
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url { store.openProject(at: url) }
        }
    }

    private func chooseDefaultFolder() {
        let panel = NSOpenPanel()
        panel.title = "Default Project Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = library.defaultProjectFolderURL
        panel.message = "Choose where Framewise should save new projects by default"
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url { library.setDefaultProjectFolder(url) }
        }
    }
}

private struct NewProjectSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var library: RecentProjectsLibrary
    let onOpen: (URL, [URL]) -> Void

    @State private var projectName = "Untitled Project"
    @State private var frameRate = FrameRate.fps25
    @State private var folderURL: URL
    @State private var startingMedia: [URL] = []
    @State private var errorMessage: String?
    @State private var isMediaDropTargeted = false

    init(library: RecentProjectsLibrary, onOpen: @escaping (URL, [URL]) -> Void) {
        self.library = library
        self.onOpen = onOpen
        let defaultFolder = library.defaultProjectFolderURL
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Movies/Framewise Projects", isDirectory: true)
        _folderURL = State(initialValue: defaultFolder)
        let preferredRate = UserDefaults.standard.string(forKey: "Framewise.Project.defaultFrameRate") ?? "25"
        let initialRate: FrameRate = switch preferredRate {
        case "24": .fps24
        case "29.97": .fps2997
        case "30": .fps30
        default: .fps25
        }
        _frameRate = State(initialValue: initialRate)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                Image(systemName: "film.stack")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(FramewiseStudioPalette.accent)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text("New Project")
                        .font(.system(size: 15, weight: .semibold))
                    Text("Set the sequence, choose a save location, and bring in footage.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Label(startingMedia.isEmpty ? "No media selected" : "\(startingMedia.count) source item\(startingMedia.count == 1 ? "" : "s")", systemImage: "film")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 22)
            .frame(height: 64)
            .background(FramewiseStudioPalette.chrome)

            Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1)

            HStack(spacing: 0) {
                projectSettingsPane
                    .frame(width: 310)
                    .frame(maxHeight: .infinity, alignment: .topLeading)
                    .background(FramewiseStudioPalette.panel)

                Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1)

                startingMediaPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(20)
                    .onDrop(of: [UTType.fileURL], isTargeted: $isMediaDropTargeted, perform: acceptDroppedMedia)
            }

            Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1)

            HStack(spacing: 10) {
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.orange)
                        .lineLimit(2)
                        .frame(maxWidth: 460, alignment: .leading)
                } else {
                    Label("Original files stay in place", systemImage: "lock.shield")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                Text("\(Int(frameRate.framesPerSecond.rounded())) fps")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                Rectangle().fill(FramewiseStudioPalette.separator).frame(width: 1, height: 20)
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create Project", action: createProject)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .frame(height: 58)
            .background(FramewiseStudioPalette.chrome)
        }
        .frame(width: 900, height: 590)
        .preferredColorScheme(.dark)
        .background(FramewiseStudioPalette.canvas)
    }

    private var projectSettingsPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 9) {
                projectSetupSection("PROJECT", systemImage: "doc.text") {
                    TextField("Project name", text: $projectName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 9)
                        .frame(height: 32)
                        .background(FramewiseStudioPalette.raisedPanel, in: RoundedRectangle(cornerRadius: 4))
                        .accessibilityLabel("Project name")
                }

                Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1).padding(.vertical, 5)

                projectSetupSection("SEQUENCE", systemImage: "timeline.selection") {
                    Picker("Sequence frame rate", selection: $frameRate) {
                        Text("24 fps · Film").tag(FrameRate.fps24)
                        Text("25 fps · PAL").tag(FrameRate.fps25)
                        Text("29.97 fps · NTSC").tag(FrameRate.fps2997)
                        Text("30 fps").tag(FrameRate.fps30)
                    }
                    .controlSize(.small)
                    .accessibilityLabel("Sequence frame rate")
                }

                Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1).padding(.vertical, 5)

                projectSetupSection("SAVE LOCATION", systemImage: "folder") {
                    Text(folderURL.abbreviatedPath)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .accessibilityLabel("Project save location, \(folderURL.abbreviatedPath)")
                    Button("Choose Folder…", action: chooseFolder)
                        .controlSize(.small)
                }
            }
            .padding(18)

            Spacer(minLength: 16)

            VStack(alignment: .leading, spacing: 5) {
                Label("Local project", systemImage: "internaldrive")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(FramewiseStudioPalette.accent)
                Text("The project file is saved here. Source footage is referenced in place.")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FramewiseStudioPalette.raisedPanel)
            .overlay(alignment: .top) { FramewiseStudioPalette.separator.frame(height: 1) }
        }
    }

    private var startingMediaPane: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("MEDIA POOL")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Add Footage…", action: chooseStartingMedia)
                    .controlSize(.small)
            }

            Text("Starting media")
                .font(.system(size: 16, weight: .semibold))
                .padding(.top, 7)
            Text("Video and audio appear in the Media Pool after the project opens.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .padding(.top, 3)

            if startingMedia.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: isMediaDropTargeted ? "arrow.down.circle.fill" : "tray.and.arrow.down")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(isMediaDropTargeted ? FramewiseStudioPalette.accent : Color.secondary)
                    Text(isMediaDropTargeted ? "Release to add footage" : "Drop video or audio here")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isMediaDropTargeted ? FramewiseStudioPalette.accent : Color.primary)
                    Text("or choose Add Footage above · original files stay in place")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 230, maxHeight: .infinity)
                .background(isMediaDropTargeted ? FramewiseStudioPalette.accent.opacity(0.08) : FramewiseStudioPalette.raisedPanel)
                .overlay {
                    Rectangle()
                        .strokeBorder(
                            isMediaDropTargeted ? FramewiseStudioPalette.accent.opacity(0.85) : Color.primary.opacity(0.16),
                            style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                        )
                }
                .padding(.top, 18)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Drop video or audio files here, or choose Add Footage")
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(startingMedia, id: \.standardizedFileURL.path) { url in
                            HStack(spacing: 9) {
                                Image(systemName: mediaSymbol(for: url))
                                    .font(.system(size: 14))
                                    .foregroundStyle(FramewiseStudioPalette.accent)
                                    .frame(width: 26, height: 26)
                                    .background(FramewiseStudioPalette.raisedPanel, in: RoundedRectangle(cornerRadius: 4))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(url.lastPathComponent)
                                        .font(.system(size: 11, weight: .medium))
                                        .lineLimit(1)
                                    Text(url.deletingLastPathComponent().lastPathComponent)
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                Button {
                                    startingMedia.removeAll { $0.standardizedFileURL == url.standardizedFileURL }
                                } label: {
                                    Image(systemName: "minus.circle")
                                }
                                .buttonStyle(.borderless)
                                .help("Remove \(url.lastPathComponent)")
                                .accessibilityLabel("Remove \(url.lastPathComponent)")
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            Rectangle().fill(FramewiseStudioPalette.separator).frame(height: 1)
                        }
                    }
                }
                .padding(5)
                .background(FramewiseStudioPalette.raisedPanel)
                .overlay { Rectangle().strokeBorder(FramewiseStudioPalette.separator, lineWidth: 1) }
                .padding(.top, 16)
                .frame(maxHeight: .infinity)
            }
        }
    }

    private func mediaSymbol(for url: URL) -> String {
        let type = UTType(filenameExtension: url.pathExtension)
        return type?.conforms(to: .audio) == true ? "waveform" : "film"
    }

    private func projectSetupSection<Content: View>(
        _ title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 9, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "Project Save Location"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = folderURL
        panel.message = "Choose where to save this project"
        panel.beginFramewiseSheet { response in
            if response == .OK, let url = panel.url { folderURL = url }
        }
    }

    private func chooseStartingMedia() {
        let panel = NSOpenPanel()
        panel.title = "Add Starting Footage"
        panel.allowedContentTypes = [.movie, .audio]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.directoryURL = folderURL
        panel.message = "Select video or audio to add to the new project's Media Pool"
        panel.beginFramewiseSheet { response in
            if response == .OK { addStartingMedia(panel.urls) }
        }
    }

    private func acceptDroppedMedia(_ providers: [NSItemProvider]) -> Bool {
        let fileURLType = UTType.fileURL.identifier
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(fileURLType) }
        guard !fileProviders.isEmpty else { return false }

        for provider in fileProviders {
            provider.loadItem(forTypeIdentifier: fileURLType, options: nil) { item, _ in
                let url: URL? = {
                    if let url = item as? URL { return url }
                    if let data = item as? Data { return URL(dataRepresentation: data, relativeTo: nil) }
                    if let value = item as? String { return URL(string: value) }
                    return nil
                }()
                guard let url else { return }
                Task { @MainActor in addStartingMedia([url]) }
            }
        }
        return true
    }

    private func addStartingMedia(_ urls: [URL]) {
        var seen = Set(startingMedia.map { $0.standardizedFileURL.path })
        var acceptedAny = false
        for url in urls {
            guard let type = UTType(filenameExtension: url.pathExtension),
                  type.conforms(to: .movie) || type.conforms(to: .audio) else { continue }
            guard seen.insert(url.standardizedFileURL.path).inserted else { continue }
            startingMedia.append(url)
            acceptedAny = true
        }
        if acceptedAny {
            errorMessage = nil
        } else if !urls.isEmpty {
            errorMessage = "Choose video or audio files."
        }
    }

    private func createProject() {
        let name = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            errorMessage = "Enter a project name to continue."
            return
        }
        guard !name.contains("/") && !name.contains(":") else {
            errorMessage = "Project names cannot contain a slash or colon."
            return
        }
        let destination = folderURL.appendingPathComponent(name).appendingPathExtension("frameproj")
        guard !FileManager.default.fileExists(atPath: destination.path) else {
            errorMessage = "A project with that name already exists in this folder."
            return
        }
        do {
            try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
            try ProjectRepository.save(ProjectDocument(name: name, frameRate: frameRate), to: destination)
            library.setDefaultProjectFolder(folderURL)
            dismiss()
            onOpen(destination, startingMedia)
        } catch {
            errorMessage = "Framewise couldn't create this project: \(error.localizedDescription)"
        }
    }
}

extension URL {
    var abbreviatedPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix(home) ? path.replacingOccurrences(of: home, with: "~") : path
    }
}
