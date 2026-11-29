import SwiftUI

struct WorkspaceRightDock: View {
    @Bindable var store: EditorStore
    @Bindable var session: CreativeAssistantSession
    @Binding var selection: String
    let width: CGFloat

    private var panel: WorkspaceRightPanel {
        WorkspaceRightPanel(rawValue: selection) ?? .inspector
    }

    var body: some View {
        Group {
            switch panel {
            case .hidden:
                EmptyView()
            case .inspector:
                InspectorPanel(store: store)
            case .assistant:
                CreativeAssistantPanel(store: store, session: session) {
                    selection = WorkspaceRightPanel.hidden.rawValue
                }
            }
        }
        .frame(width: width)
        .frame(maxHeight: .infinity)
    }
}
