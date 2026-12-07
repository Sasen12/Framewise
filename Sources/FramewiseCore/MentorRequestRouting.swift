import Foundation

/// Routes a single natural-language composer into a read-only answer or a
/// reviewable edit proposal. It never applies edits itself.
public enum MentorRequestRouting {
    public enum Context: Equatable, Sendable {
        case project
        case selectedClip
    }

    public enum Route: Equatable, Sendable {
        case advice(Context)
        case edit(Context)
        case selectClipFirst
        case clarifyScope
    }

    private static let editVerbs = #"(?:set|adjust|reduce|lower|decrease|increase|raise|add|remove|delete|trim|split|crop|move|replace|change|apply|make|mute|unmute|fade|create|build)"#
    private static let projectPhrases = [
        "the project", "this project", "project-wide", "whole project", "entire project",
        "the timeline", "this timeline", "whole timeline", "all clips", "every clip",
        "entire video", "the documentary", "the montage", "from these clips"
    ]
    private static let clipPhrases = [
        "selected clip", "this clip", "that clip", "selected audio", "this audio",
        "selected shot", "this shot", "selected item", "this item"
    ]

    public static func route(_ request: String, hasSelectedClip: Bool) -> Route {
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .advice(.project) }

        let lower = text.lowercased()
        // Users often state scope before the command: "In this project,
        // create a rough cut…". Recognize the command after that short scope
        // preamble without changing the original text used for scope checks.
        let commandText = lower.replacingOccurrences(
            of: #"^(?:(?:in|for|within)\s+(?:(?:this|the|current)\s+)?project[,;:]\s*)+"#,
            with: "",
            options: .regularExpression
        )
        let isDirectCommand = [
            #"^(?:please\s+)?"# + editVerbs + #"\b"#,
            #"^(?:can|could|would)\s+you\s+(?:please\s+)?"# + editVerbs + #"\b"#
        ].contains { commandText.range(of: $0, options: .regularExpression) != nil }
        let isQuestion = lower.hasSuffix("?") || lower.hasPrefix("what ") || lower.hasPrefix("why ")
            || lower.hasPrefix("how ") || lower.hasPrefix("should ") || lower.hasPrefix("does ")
            || lower.hasPrefix("is ") || lower.hasPrefix("can i ") || lower.hasPrefix("could i ")

        let namesProject = projectPhrases.contains(where: lower.contains)
        let namesClip = clipPhrases.contains(where: lower.contains)

        if isDirectCommand && !isQuestion {
            if namesProject && namesClip { return .clarifyScope }
            if namesProject { return .edit(.project) }
            if namesClip { return hasSelectedClip ? .edit(.selectedClip) : .selectClipFirst }
            // A bare supported command uses the selected clip only when the
            // selection is unambiguous. With no selection, ask rather than
            // silently escalating it to a project-wide edit.
            if hasSelectedClip { return .edit(.selectedClip) }
            return .clarifyScope
        }

        // Questions and advice language remain read-only, even when a user
        // discusses a possible operation such as lowering gain.
        if namesProject { return .advice(.project) }
        if namesClip { return hasSelectedClip ? .advice(.selectedClip) : .selectClipFirst }
        // With a selected item, unqualified questions are about the visible
        // selection unless the user explicitly names the project. This keeps
        // a single-composer workflow contextual without making questions edits.
        if hasSelectedClip { return .advice(.selectedClip) }
        return .advice(.project)
    }

}
