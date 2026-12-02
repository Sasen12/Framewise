import SwiftUI

enum FramewiseStudioPalette {
    /// A graphite editing surface with a sea-glass focus color unique to Framewise.
    /// Resolve's density and separation guide the hierarchy; its red identity is not copied.
    static let canvas = Color(red: 0.075, green: 0.078, blue: 0.082)
    static let chrome = Color(red: 0.105, green: 0.110, blue: 0.116)
    static let panel = Color(red: 0.090, green: 0.094, blue: 0.099)
    static let raisedPanel = Color(red: 0.145, green: 0.151, blue: 0.158)
    static let control = Color(red: 0.185, green: 0.192, blue: 0.200)
    static let accent = Color(red: 0.30, green: 0.76, blue: 0.69)
    static let separator = Color.white.opacity(0.085)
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

    var shortcutNumber: Int {
        switch self {
        case .media: 1
        case .cut: 2
        case .edit: 3
        case .color: 4
        case .audio: 5
        case .deliver: 6
        }
    }

    var shortcutLabel: String { "0\(shortcutNumber)" }

    var subtitle: String {
        switch self {
        case .media: "Import, browse and inspect footage"
        case .cut: "Build a fast first assembly"
        case .edit: "Arrange and refine the full sequence"
        case .color: "Adjust the selected picture"
        case .audio: "Balance tracks and dialogue"
        case .deliver: "Review and export the finished edit"
        }
    }
}

enum TimelineDisplayFocus {
    case all
    case picture
    case audio
}
