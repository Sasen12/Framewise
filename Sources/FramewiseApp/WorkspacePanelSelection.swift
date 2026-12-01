import SwiftUI

enum FramewiseStudioPalette {
    /// A quiet sea-glass accent for active tools, selection and focus. This keeps
    /// the dense neutral editing surface distinct from Resolve's red identity.
    static let accent = Color(red: 0.30, green: 0.76, blue: 0.69)
    static let canvas = Color(red: 0.075, green: 0.078, blue: 0.082)
    static let chrome = Color(red: 0.105, green: 0.11, blue: 0.115)
    static let separator = Color.white.opacity(0.09)
}

enum WorkspaceRightPanel: String {
    case hidden
    case inspector
    case assistant
}

enum EditorWorkspacePage: String, CaseIterable, Identifiable {
    case media
    case cut
    case edit
    case color
    case audio
    case deliver

    var id: String { rawValue }

    var title: String {
        switch self {
        case .media: "Media"
        case .cut: "Cut"
        case .edit: "Edit"
        case .color: "Color"
        case .audio: "Audio"
        case .deliver: "Deliver"
        }
    }

    var symbol: String {
        switch self {
        case .media: "square.grid.2x2"
        case .cut: "scissors"
        case .edit: "timeline.selection"
        case .color: "slider.horizontal.3"
        case .audio: "waveform"
        case .deliver: "square.and.arrow.up"
        }
    }
}

enum TimelineDisplayFocus {
    case all
    case picture
    case audio
}
