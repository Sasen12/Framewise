import AppKit
import FramewiseCore
import SwiftUI
import UniformTypeIdentifiers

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
                    } else {
                        LazyVStack(spacing: 4) {
                            ForEach(visibleProjects) { entry in projectRow(entry) }
                            if visibleProjects.isEmpty { emptyLibraryMessage }
                        }
                    }
                }
                .frame(maxWidth: 1_180, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.horizontal, 28)
                .padding(.vertical, 28)
            }

            Divider()
            footer
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .task { await library.refresh() }
        .onAppear(perform: presentRequestedNewProject)
        .onChange(of: newProjectRequested) { _, requested in
            if requested { presentRequestedNewProject() }
        }
        .sheet(isPresented: $showsNewProject) {
            NewProjectSheet(library: library) { url in
                store.openProject(at: url)
            }
        }
    }

    @ViewBuilder
    private var projectGrid: some View {
        if visibleProjects.isEmpty {
            VStack(spacing: 20) {
                newProjectTile.frame(width: 360)
                emptyLibraryMessage
            }
            .frame(maxWidth: .infinity)
        } else if visibleProjects.count <= 2 {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 22) {
                    newProjectTile.frame(width: 360)
                    ForEach(visibleProjects) { entry in
                        projectTile(entry).frame(width: 360)
                    }
                }
                adaptiveProjectGrid
            }
            .frame(maxWidth: .infinity, alignment: .center)
        } else {
            adaptiveProjectGrid
        }
    }

    private var adaptiveProjectGrid: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 278, maximum: 360), spacing: 22, alignment: .topLeading)],
            alignment: .center,
            spacing: 26
        ) {
            newProjectTile
            ForEach(visibleProjects) { entry in projectTile(entry) }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Projects")
                    .font(.system(size: 20, weight: .semibold))
                Text("Local project library")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.tertiary)
                TextField("Search projects", text: $searchText)
                    .textFieldStyle(.plain)
                    .frame(width: 210)
                    .accessibilityLabel("Search projects")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(.quaternary.opacity(0.42), in: RoundedRectangle(cornerRadius: 7))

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
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 15)
    }

    private var libraryToolbar: some View {
        HStack(spacing: 9) {
            Label("On This Mac", systemImage: "internaldrive")
                .font(.system(size: 12, weight: .semibold))
            Text("\(visibleProjects.count) of \(library.projects.count) projects")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
            if let folder = library.defaultProjectFolderURL {
                Text(folder.abbreviatedPath)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.24))
    }

    private var newProjectTile: some View {
        Button { showsNewProject = true } label: {
            VStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(nsColor: .controlBackgroundColor).opacity(0.6))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(.quaternary, style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                        Image(systemName: "plus")
                            .font(.system(size: 29, weight: .light))
                            .foregroundStyle(Color.accentColor)
                    }
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                Text("New Project")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
        .padding(.vertical, 28)
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield").foregroundStyle(.secondary)
            Text("Projects and source media stay on this Mac.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Button("Choose Project Folder…", action: chooseDefaultFolder)
                .buttonStyle(.borderless)
                .font(.system(size: 10, weight: .medium))
            Spacer()
            Button("New Project…") { showsNewProject = true }
                .buttonStyle(.bordered)
            Button("Open Project…", action: importProject)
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
        store.openProject(at: entry.url)
    }

    private func presentRequestedNewProject() {
        guard newProjectRequested else { return }
        newProjectRequested = false
        showsNewProject = true
    }

    private func importProject() {
        let panel = NSOpenPanel()
        panel.title = "Open Framewise Project"
        panel.allowedContentTypes = [.framewiseProject]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = library.defaultProjectFolderURL
        panel.message = "Choose a Framewise project to open"
        if panel.runModal() == .OK, let url = panel.url { store.openProject(at: url) }
    }

    private func chooseDefaultFolder() {
        let panel = NSOpenPanel()
        panel.title = "Default Project Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = library.defaultProjectFolderURL
        panel.message = "Choose where Framewise should save new projects by default"
        if panel.runModal() == .OK, let url = panel.url { library.setDefaultProjectFolder(url) }
    }
}

private struct NewProjectSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var library: RecentProjectsLibrary
    let onOpen: (URL) -> Void

    @State private var projectName = "Untitled Project"
    @State private var frameRate = FrameRate.fps25
    @State private var folderURL: URL
    @State private var errorMessage: String?

    init(library: RecentProjectsLibrary, onOpen: @escaping (URL) -> Void) {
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
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("New Project")
                    .font(.system(size: 20, weight: .semibold))
                Text("Choose a name, sequence frame rate and save location.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Form {
                TextField("Project name", text: $projectName)
                    .accessibilityLabel("Project name")
                Picker("Frame rate", selection: $frameRate) {
                    Text("24 fps · Film").tag(FrameRate.fps24)
                    Text("25 fps · PAL").tag(FrameRate.fps25)
                    Text("29.97 fps · NTSC").tag(FrameRate.fps2997)
                    Text("30 fps").tag(FrameRate.fps30)
                }
                LabeledContent("Location") {
                    HStack(spacing: 8) {
                        Text(folderURL.abbreviatedPath)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button("Choose…", action: chooseFolder)
                    }
                }
            }
            .formStyle(.grouped)

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Text("Original media stays in its current location.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Create Project", action: createProject)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 560)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.title = "Project Save Location"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = folderURL
        panel.message = "Choose where to save this project"
        if panel.runModal() == .OK, let url = panel.url { folderURL = url }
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
            onOpen(destination)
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
