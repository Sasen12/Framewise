import SwiftUI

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
