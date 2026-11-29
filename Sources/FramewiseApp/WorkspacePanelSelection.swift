import SwiftUI

enum WorkspaceRightPanel: String {
    case hidden
    case inspector
    case assistant

    func visibility(in selection: Binding<String>) -> Binding<Bool> {
        Binding(
            get: { selection.wrappedValue == rawValue },
            set: { isVisible in
                if isVisible {
                    selection.wrappedValue = rawValue
                } else if selection.wrappedValue == rawValue {
                    selection.wrappedValue = WorkspaceRightPanel.hidden.rawValue
                }
            }
        )
    }
}
