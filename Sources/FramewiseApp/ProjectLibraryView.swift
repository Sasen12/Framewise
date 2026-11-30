import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ProjectLibraryView: View {
    @Bindable var store: EditorStore
    @Bindable var library: RecentProjectsLibrary

    @State private var selectedPath: String?
    @State private var searchText = ""

    private let columns = [GridItem(.adaptive(minimum: 238, maximum: 330), spacing: 20, alignment: .topLeading)]

    private var visibleProjects: [RecentProjectEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return library.projects }
        return library.projects.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HStack(spacing: 8) {
                Label("On This Mac", systemImage: "internaldrive")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                Text("\(library.projects.count) projects")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.tertiary)
                TextField("Search projects", text: $searchText)
                    .textFieldStyle(.plain)
                    .frame(width: 190)
                    .accessibilityLabel("Search recent projects")
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)

            Divider()

            ScrollView {
                VStack(spacing: 22) {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 26) {
                        newProjectTile
                        openProjectTile
                        ForEach(visibleProjects) { entry in
                            projectTile(entry)
                        }
                    }

                    if visibleProjects.isEmpty {
                        Label(
                            searchText.isEmpty
                                ? "Projects opened or created on this Mac will appear here."
                                : "No projects match this search.",
                            systemImage: "film.stack"
                        )
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 28)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 28)
                .padding(.vertical, 26)
            }

            Divider()
            footer
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .task { await library.refresh() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "film.stack.fill")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 34, height: 34)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 2) {
                Text("Framewise")
                    .font(.system(size: 15, weight: .semibold))
                Text("Project Library")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: importProject) {
                Label("Open Project…", systemImage: "folder")
            }
            .buttonStyle(.bordered)
            .keyboardShortcut("o", modifiers: .command)
            Button(action: store.newProject) {
                Label("New Project", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut("n", modifiers: .command)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 13)
    }

    private var newProjectTile: some View {
        Button(action: store.newProject) {
            VStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(nsColor: .controlBackgroundColor))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(.quaternary, style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                        }
                    Image(systemName: "plus")
                        .font(.system(size: 30, weight: .light))
                        .foregroundStyle(Color.accentColor)
                }
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                Text("New Project")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Create a new Framewise project")
        .accessibilityLabel("New Project")
    }

    private var openProjectTile: some View {
        Button(action: importProject) {
            VStack(alignment: .leading, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(nsColor: .controlBackgroundColor))
                        .overlay {
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(.quaternary, style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                        }
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 29, weight: .light))
                        .foregroundStyle(.secondary)
                }
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Open Project…")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text("Browse for a saved Framewise project")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Browse for a saved Framewise project")
        .accessibilityLabel("Open an existing Framewise project")
    }

    private func projectTile(_ entry: RecentProjectEntry) -> some View {
        let isSelected = selectedPath == entry.path
        return Button {
            selectedPath = entry.path
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                ZStack(alignment: .bottomTrailing) {
                    Group {
                        if let data = library.thumbnails[entry.id], let image = NSImage(data: data) {
                            Image(nsImage: image)
                                .resizable()
                                .scaledToFill()
                        } else {
                            Rectangle()
                                .fill(LinearGradient(colors: [Color.accentColor.opacity(0.35), Color(nsColor: .controlBackgroundColor)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                .overlay {
                                    Image(systemName: "film")
                                        .font(.system(size: 34, weight: .light))
                                        .foregroundStyle(.white.opacity(0.75))
                                }
                        }
                    }
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    Image(systemName: "film.stack.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(7)
                        .background(.black.opacity(0.52), in: RoundedRectangle(cornerRadius: 5))
                        .padding(8)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.10), lineWidth: isSelected ? 2 : 1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.name)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                        .lineLimit(1)
                        .foregroundStyle(.primary)
                    Text(entry.activityDescription)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(TapGesture(count: 2).onEnded { open(entry) })
        .contextMenu {
            Button("Open Project") { open(entry) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([entry.url]) }
            Divider()
            Button("Remove from Recent Projects", role: .destructive) { library.remove(entry) }
        }
        .help("Select \(entry.name); double-click or choose Open to continue")
        .accessibilityLabel("\(entry.name), \(entry.activityDescription)")
        .accessibilityAction(named: Text("Open Project")) { open(entry) }
        .task(id: entry.path) {
            guard library.thumbnails[entry.id] == nil else { return }
            library.cacheThumbnail(await ProjectThumbnailRenderer.render(for: entry.url), for: entry)
        }
    }

    private var footer: some View {
        HStack(spacing: 9) {
            Image(systemName: "lock.shield")
                .foregroundStyle(.secondary)
            Text("Projects and source media stay on this Mac.")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Spacer()
            if let folder = library.defaultProjectFolderURL {
                Text(folder.abbreviatedPath)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Button("Choose Project Folder…", action: chooseDefaultFolder)
                .buttonStyle(.borderless)
                .font(.system(size: 10, weight: .medium))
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
    }

    private func open(_ entry: RecentProjectEntry) {
        store.openProject(at: entry.url)
    }

    private func importProject() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.framewiseProject]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = library.defaultProjectFolderURL
        panel.message = "Choose a Framewise project to open"
        if panel.runModal() == .OK, let url = panel.url {
            store.openProject(at: url)
        }
    }

    private func chooseDefaultFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = library.defaultProjectFolderURL
        panel.message = "Choose where Framewise should save new projects by default"
        if panel.runModal() == .OK, let url = panel.url { library.setDefaultProjectFolder(url) }
    }
}

extension URL {
    var abbreviatedPath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return path.hasPrefix(home) ? path.replacingOccurrences(of: home, with: "~") : path
    }
}
