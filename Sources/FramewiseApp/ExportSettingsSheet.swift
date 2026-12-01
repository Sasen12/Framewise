import AppKit
import FramewiseCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct ExportSettingsSheet: View {
    @Bindable var store: EditorStore
    @Environment(\.dismiss) private var dismiss

    @State private var isRendering = false
    @State private var didFinish = false
    @State private var outputURL: URL?

    private var duration: Double {
        Double(store.project.durationFrames) / store.project.frameRate.framesPerSecond
    }

    private var frameRateDescription: String {
        "\(store.project.frameRate.framesPerSecond.formatted(.number.precision(.fractionLength(0...3)))) fps"
    }

    private var primaryVideoAsset: MediaAsset? {
        for track in store.project.tracks where track.kind == .video {
            guard let clip = store.project.clips.first(where: { $0.trackID == track.id }),
                  let asset = store.project.mediaAssets.first(where: { $0.id == clip.assetID }) else { continue }
            return asset
        }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 34, height: 34)
                    .background(.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

                VStack(alignment: .leading, spacing: 3) {
                    Text(didFinish ? "Export complete" : "Export Video")
                        .font(.system(size: 17, weight: .semibold))
                    Text(store.project.name)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 26)
                        .background(.quaternary, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close export window")
                .disabled(isRendering)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    GroupBox("Video") {
                        VStack(spacing: 0) {
                            settingRow("Format", "QuickTime Movie (.mov)")
                            Divider().padding(.leading, 112)
                            settingRow("Quality", "Highest Quality")
                            Divider().padding(.leading, 112)
                            settingRow("Frame rate", frameRateDescription)
                            Divider().padding(.leading, 112)
                            settingRow("Duration", formatTime(duration))
                            if let asset = primaryVideoAsset, asset.width > 0, asset.height > 0 {
                                Divider().padding(.leading, 112)
                                settingRow("Primary source", "\(asset.width) × \(asset.height)")
                            }
                        }
                    }

                    GroupBox("Deliverables") {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Timeline picture and mixed audio", systemImage: "film")
                            if store.project.captions.isEmpty {
                                Label("No caption cues in this timeline", systemImage: "captions.bubble")
                                    .foregroundStyle(.secondary)
                            } else {
                                Label("Captions burned into the movie", systemImage: "captions.bubble")
                                Label("Companion .srt subtitle file", systemImage: "doc.text")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .font(.system(size: 11))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 3)
                    }

                    if isRendering {
                        GroupBox {
                            HStack(spacing: 10) {
                                ProgressView().controlSize(.small)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Rendering timeline…")
                                        .font(.system(size: 12, weight: .semibold))
                                    Text("The movie is being written at highest quality.")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 3)
                        }
                    } else if let error = store.errorMessage {
                        GroupBox {
                            VStack(alignment: .leading, spacing: 6) {
                                Label("Export couldn't finish", systemImage: "exclamationmark.triangle.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.red)
                                Text(error)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 3)
                        }
                    } else if didFinish, let outputURL {
                        GroupBox {
                            VStack(alignment: .leading, spacing: 5) {
                                Label("\(outputURL.lastPathComponent) saved", systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.green)
                                if !store.project.captions.isEmpty {
                                    Text("The SRT subtitle file was saved beside the movie.")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 3)
                        }
                    } else {
                        HStack(spacing: 8) {
                            Image(systemName: "info.circle")
                                .foregroundStyle(.secondary)
                            Text("Choose a file name and save location in the next step. Framewise will use the settings shown here.")
                                .foregroundStyle(.secondary)
                        }
                        .font(.system(size: 10))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 3)
                    }
                }
                .padding(18)
            }

            Divider()

            HStack(spacing: 10) {
                Spacer()
                if isRendering {
                    Button("Close") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Text("Export continues while the movie renders.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if didFinish {
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                } else if store.errorMessage != nil {
                    Button("Close") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Button("Choose New Destination…", action: chooseDestinationAndExport)
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Button("Choose Destination & Export…", action: chooseDestinationAndExport)
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                        .disabled(store.isBusy)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(minWidth: 480, idealWidth: 520, maxWidth: 560, minHeight: 450, idealHeight: 520, maxHeight: 620)
    }

    private func settingRow(_ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .foregroundStyle(.secondary)
                .frame(width: 100, alignment: .leading)
            Text(value)
                .fontWeight(.medium)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
        .font(.system(size: 11))
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chooseDestinationAndExport() {
        guard !store.isBusy else { return }
        let panel = NSSavePanel()
        panel.title = "Choose Export Destination"
        panel.nameFieldStringValue = "\(store.project.name).mov"
        panel.allowedContentTypes = [.quickTimeMovie]
        panel.canCreateDirectories = true
        if let projectURL = store.projectURL {
            panel.directoryURL = projectURL.deletingLastPathComponent()
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }

        outputURL = url
        isRendering = true
        store.errorMessage = nil
        Task {
            await store.export(to: url)
            isRendering = false
            didFinish = store.status == "Exported \(url.lastPathComponent)"
        }
    }
}
