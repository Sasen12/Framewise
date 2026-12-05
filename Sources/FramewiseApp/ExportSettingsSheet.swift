import AppKit
import FramewiseCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct ExportSettingsSheet: View {
    @Bindable var store: EditorStore
    let onOpenMedia: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var isRendering = false
    @State private var isAnalyzingMix = false
    @State private var didFinish = false
    @State private var outputURL: URL?
    @State private var pendingOutputURL: URL?
    @State private var mixPeakWarning: AudioMixSamplePeakAnalysis?
    @State private var mixScanError: String?
    @State private var showMixScanDecision = false

    private var mixScanDecisionTitle: String {
        mixScanError == nil ? "The Mix Reaches Digital Full Scale" : "Mix Scan Couldn't Finish"
    }

    private var mixScanDecisionMessage: String {
        if let mixScanError { return "No audio setting was changed. You can cancel or export without a completed mix scan. \(mixScanError)" }
        guard let mixPeakWarning else { return "The mix scan needs review before export." }
        return String(
            format: "The full post-fader mix reaches L %.2f dBFS and R %.2f dBFS. This is a sample-peak scan, not true peak. Framewise will not change your mix. Cancel to adjust it, or export this mix anyway.",
            mixPeakWarning.leftPeakDBFS,
            mixPeakWarning.rightPeakDBFS
        )
    }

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
                    .foregroundStyle(FramewiseStudioPalette.accent)
                    .frame(width: 34, height: 34)
                    .background(FramewiseStudioPalette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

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
                .disabled(isRendering || isAnalyzingMix)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ExportInfoSection(title: "Video", symbol: "film") {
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

                    ExportInfoSection(title: "Deliverables", symbol: "checklist") {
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

                    if !store.programPreviewWarnings.isEmpty {
                        ExportInfoSection(title: "Media Needs Attention", symbol: "exclamationmark.triangle.fill") {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Some video layers could not be loaded. Relink the affected sources in Media before exporting.")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Button("Open Media to Relink", action: openMediaForRelinking)
                                    .buttonStyle(.borderless)
                                    .help("Return to the Media Pool and restore unavailable sources")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 3)
                        }
                    }

                    if isAnalyzingMix {
                        ExportInfoSection(title: "Checking Audio Mix", symbol: "waveform.path") {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small)
                                Text("Scanning the full post-fader mix for sample peaks…")
                                    .font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                        }
                    } else if isRendering {
                        ExportInfoSection(title: "Rendering", symbol: "gearshape.2") {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 10) {
                                    if let progress = store.exportProgress {
                                        ProgressView(value: progress).frame(width: 96)
                                    } else {
                                        ProgressView().controlSize(.small)
                                    }
                                    Text(store.status == "Exporting video…" ? "Writing the movie…" : store.status)
                                        .font(.system(size: 12, weight: .semibold))
                                    Spacer(minLength: 0)
                                }
                                Text("Highest quality · QuickTime Movie · \(frameRateDescription)")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 3)
                        }
                    } else if let error = store.errorMessage {
                        ExportInfoSection(title: "Export Error", symbol: "exclamationmark.triangle.fill") {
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
                        ExportInfoSection(title: "Export Complete", symbol: "checkmark.circle.fill") {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("\(outputURL.lastPathComponent) saved", systemImage: "checkmark.circle.fill")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.green)
                                if !store.project.captions.isEmpty {
                                    Text("The SRT subtitle file was saved beside the movie.")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.secondary)
                                }
                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([outputURL])
                                } label: {
                                    Label("Show in Finder", systemImage: "folder")
                                }
                                .buttonStyle(.borderless)
                                .controlSize(.small)
                                .help("Reveal the exported movie in Finder")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 3)
                        }
                    } else {
                        ExportInfoSection(title: "Destination", symbol: "folder") {
                            HStack(spacing: 8) {
                                Image(systemName: "info.circle")
                                    .foregroundStyle(.secondary)
                                Text("Choose a file name and save location in the next step. Framewise will use the settings shown here.")
                                    .foregroundStyle(.secondary)
                            }
                            .font(.system(size: 10))
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(18)
            }

            Divider()

            HStack(spacing: 10) {
                Spacer()
                if isAnalyzingMix {
                    ProgressView().controlSize(.small)
                    Text("Checking the full audio mix before export…")
                        .font(.system(size: 10)).foregroundStyle(.secondary)
                } else if isRendering {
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
                        .disabled(store.isBusy || isAnalyzingMix || !store.programPreviewWarnings.isEmpty)
                        .help(store.programPreviewWarnings.isEmpty
                            ? "Choose a new destination and try exporting again"
                            : "Relink unavailable media before exporting")
                } else {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Button("Choose Destination & Export…", action: chooseDestinationAndExport)
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                        .disabled(store.isBusy || isAnalyzingMix || !store.programPreviewWarnings.isEmpty)
                        .help(store.programPreviewWarnings.isEmpty
                            ? "Choose a destination and export the current timeline"
                            : "Relink unavailable media before exporting")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(minWidth: 480, idealWidth: 520, maxWidth: 560, minHeight: 450, idealHeight: 520, maxHeight: 620)
        .background(FramewiseStudioPalette.canvas)
        .alert(mixScanDecisionTitle, isPresented: $showMixScanDecision) {
            Button("Cancel Export", role: .cancel) {
                pendingOutputURL = nil
                mixPeakWarning = nil
                mixScanError = nil
            }
            Button(mixScanError == nil ? "Export Anyway" : "Export Without Scan", role: .destructive) {
                guard let pendingOutputURL else { return }
                beginExport(to: pendingOutputURL)
            }
        } message: {
            Text(mixScanDecisionMessage)
        }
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
        guard !store.isBusy, store.programPreviewWarnings.isEmpty else { return }
        let panel = NSSavePanel()
        panel.title = "Choose Export Destination"
        panel.nameFieldStringValue = "\(store.project.name).mov"
        panel.allowedContentTypes = [.quickTimeMovie]
        panel.canCreateDirectories = true
        if let projectURL = store.projectURL {
            panel.directoryURL = projectURL.deletingLastPathComponent()
        }
        panel.beginFramewiseSheet { response in
            guard response == .OK, let url = panel.url else { return }
            outputURL = url
            pendingOutputURL = url
            mixScanError = nil
            mixPeakWarning = nil
            isAnalyzingMix = true
            let project = store.project
            Task {
                do {
                    let analysis = try await VideoExporter.analyzeAudioMixSamplePeak(project)
                    isAnalyzingMix = false
                    guard let analysis, analysis.isClipping else {
                        beginExport(to: url)
                        return
                    }
                    mixPeakWarning = analysis
                    showMixScanDecision = true
                } catch {
                    isAnalyzingMix = false
                    mixScanError = error.localizedDescription
                    showMixScanDecision = true
                }
            }
        }
    }

    private func beginExport(to url: URL) {
        isAnalyzingMix = false
        isRendering = true
        store.errorMessage = nil
        Task {
            await store.export(to: url)
            isRendering = false
            didFinish = store.status == "Exported \(url.lastPathComponent)"
            pendingOutputURL = nil
        }
    }

    private func openMediaForRelinking() {
        dismiss()
        onOpenMedia()
    }
}

private struct ExportInfoSection<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let content: Content

    init(title: String, symbol: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.symbol = symbol
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .foregroundStyle(FramewiseStudioPalette.accent)
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.7)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FramewiseStudioPalette.panel, in: RoundedRectangle(cornerRadius: 7))
        .overlay {
            RoundedRectangle(cornerRadius: 7)
                .stroke(FramewiseStudioPalette.separator, lineWidth: 1)
        }
    }
}
