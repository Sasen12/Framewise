import SwiftUI

struct WorkspaceRightDock: View {
    private enum CompactPanel: String, CaseIterable, Identifiable {
        case inspector
        case assistant

        var id: String { rawValue }
        var title: String { self == .inspector ? "Inspector" : "Mentor" }
    }

    @Bindable var store: EditorStore
    @Bindable var session: CreativeAssistantSession
    let workspacePage: EditorWorkspacePage
    @Binding var showInspector: Bool
    @Binding var showAssistant: Bool
    let usesCompactTabs: Bool
    let inspectorWidth: CGFloat
    let assistantWidth: CGFloat
    let onResizeCompact: (CGFloat) -> Void
    let onResizeInspector: (CGFloat) -> Void
    let onResizeAssistant: (CGFloat) -> Void
    @AppStorage("Framewise.Workspace.compactRightPanel") private var compactPanelRawValue = ""

    private var compactPanel: CompactPanel {
        CompactPanel(rawValue: compactPanelRawValue) ?? (showAssistant ? .assistant : .inspector)
    }

    var body: some View {
        Group {
            if usesCompactTabs {
                HStack(spacing: 0) {
                    WorkspaceResizeHandle(axis: .horizontal, initialValue: inspectorWidth, onResize: onResizeCompact)
                    VStack(spacing: 0) {
                        Picker("Right Panel", selection: $compactPanelRawValue) {
                            ForEach(CompactPanel.allCases) { panel in
                                Text(panel.title).tag(panel.rawValue)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .controlSize(.small)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)

                        Divider()

                        selectedCompactPanel
                    }
                    .frame(width: inspectorWidth)
                }
            } else {
                HStack(spacing: 0) {
                    if showInspector {
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: inspectorWidth, onResize: onResizeInspector)
                        InspectorPanel(store: store)
                            .frame(width: inspectorWidth)
                            .frame(maxHeight: .infinity)
                    }

                    if showAssistant {
                        WorkspaceResizeHandle(axis: .horizontal, initialValue: assistantWidth, onResize: onResizeAssistant)
                        assistantPanel
                            .frame(width: assistantWidth)
                            .frame(maxHeight: .infinity)
                    }
                }
            }
        }
        .background(FramewiseStudioPalette.panel)
        .frame(maxHeight: .infinity)
        .onChange(of: showInspector) { _, isVisible in
            guard usesCompactTabs else { return }
            if isVisible {
                compactPanelRawValue = CompactPanel.inspector.rawValue
            } else if compactPanel == .inspector && showAssistant {
                compactPanelRawValue = CompactPanel.assistant.rawValue
            }
        }
        .onChange(of: showAssistant) { _, isVisible in
            guard usesCompactTabs else { return }
            if isVisible {
                compactPanelRawValue = CompactPanel.assistant.rawValue
            } else if compactPanel == .assistant && showInspector {
                compactPanelRawValue = CompactPanel.inspector.rawValue
            }
        }
    }

    @ViewBuilder
    private var selectedCompactPanel: some View {
        if compactPanel == .assistant {
            assistantPanel
        } else {
            InspectorPanel(store: store)
        }
    }

    private var assistantPanel: some View {
        CreativeAssistantPanel(store: store, session: session, workspacePage: workspacePage) {
            showAssistant = false
        }
        .frame(maxHeight: .infinity)
    }
}
