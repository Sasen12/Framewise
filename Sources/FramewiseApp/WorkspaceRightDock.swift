import SwiftUI

struct WorkspaceRightDock: View {
    @Bindable var store: EditorStore
    @Bindable var session: CreativeAssistantSession
    @Binding var showInspector: Bool
    @Binding var showAssistant: Bool
    let inspectorWidth: CGFloat
    let assistantWidth: CGFloat
    let onResizeInspector: (CGFloat) -> Void
    let onResizeAssistant: (CGFloat) -> Void

    var body: some View {
        HStack(spacing: 0) {
            if showInspector {
                WorkspaceResizeHandle(axis: .horizontal, initialValue: inspectorWidth, onResize: onResizeInspector)
                InspectorPanel(store: store)
                    .frame(width: inspectorWidth)
                    .frame(maxHeight: .infinity)
            }

            if showAssistant {
                WorkspaceResizeHandle(axis: .horizontal, initialValue: assistantWidth, onResize: onResizeAssistant)
                CreativeAssistantPanel(store: store, session: session) {
                    showAssistant = false
                }
                .frame(width: assistantWidth)
                .frame(maxHeight: .infinity)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .frame(maxHeight: .infinity)
    }
}
