import CoreGraphics
import Foundation

public enum SelectionMove: Equatable, Sendable {
    case up
    case down
}

public enum InvocationOrigin: Equatable, Sendable {
    case launcher
    case deeplink
}

public struct OnboardingView: Equatable, Sendable {
    public let title: String
    public let message: String
    public let primaryButton: String
    public let recheckButton: String
    public let footnote: String?
    public let hints: [String]

    public init(
        title: String,
        message: String,
        primaryButton: String,
        recheckButton: String,
        footnote: String?,
        hints: [String]
    ) {
        self.title = title
        self.message = message
        self.primaryButton = primaryButton
        self.recheckButton = recheckButton
        self.footnote = footnote
        self.hints = hints
    }
}

public struct SearchRow: Equatable, Sendable {
    public let command: CommandID
    public let title: String
    public let category: CommandCategory
    public let takesArgument: Bool

    public init(command: CommandID, title: String, category: CommandCategory, takesArgument: Bool) {
        self.command = command
        self.title = title
        self.category = category
        self.takesArgument = takesArgument
    }
}

public struct ResultSection: Equatable, Sendable {
    public let title: String?
    public let rows: [SearchRow]

    public init(title: String?, rows: [SearchRow]) {
        self.title = title
        self.rows = rows
    }
}

public struct SearchView: Equatable, Sendable {
    public let query: String
    public let sections: [ResultSection]
    public let selected: CommandID?
    public let emptyMessage: String?
    public let hints: [String]

    public init(
        query: String,
        sections: [ResultSection],
        selected: CommandID?,
        emptyMessage: String?,
        hints: [String]
    ) {
        self.query = query
        self.sections = sections
        self.selected = selected
        self.emptyMessage = emptyMessage
        self.hints = hints
    }
}

public enum ArgumentFeedback: Equatable, Sendable {
    case empty
    case valid(preview: String)
    case invalid(String)
}

public struct ArgumentView: Equatable, Sendable {
    public let command: CommandID
    public let title: String
    public let prompt: String
    public let placeholder: String
    public let text: String
    public let feedback: ArgumentFeedback
    public let hints: [String]

    public init(
        command: CommandID,
        title: String,
        prompt: String,
        placeholder: String,
        text: String,
        feedback: ArgumentFeedback,
        hints: [String]
    ) {
        self.command = command
        self.title = title
        self.prompt = prompt
        self.placeholder = placeholder
        self.text = text
        self.feedback = feedback
        self.hints = hints
    }
}

public struct LauncherView: Equatable, Sendable {
    public let display: DisplayID
    public let content: Content

    public enum Content: Equatable, Sendable {
        case onboarding(OnboardingView)
        case search(SearchView)
        case argument(ArgumentView)
    }

    public init(display: DisplayID, content: Content) {
        self.display = display
        self.content = content
    }
}

public enum TargetAbsence: Equatable, Sendable {
    case noWindow
    case selfApp
    case accessibilityDenied
}

public struct OnboardingState: Equatable, Sendable {
    public var openedSettings: Bool
    public var recheckWhileDenied: Bool

    public init(openedSettings: Bool = false, recheckWhileDenied: Bool = false) {
        self.openedSettings = openedSettings
        self.recheckWhileDenied = recheckWhileDenied
    }
}

public struct SearchState: Equatable, Sendable {
    public var query: String
    public var selected: CommandID?

    public init(query: String, selected: CommandID? = nil) {
        self.query = query
        self.selected = selected
    }
}

public struct ArgumentState: Equatable, Sendable {
    public let command: CommandID
    public let returnQuery: String
    public var text: String

    public init(command: CommandID, returnQuery: String, text: String) {
        self.command = command
        self.returnQuery = returnQuery
        self.text = text
    }
}

public enum LauncherMode: Equatable, Sendable {
    case onboarding(OnboardingState)
    case search(SearchState)
    case argument(ArgumentState)
}

public struct LauncherSession: Equatable, Sendable {
    public let target: TargetSnapshot?
    public let targetAbsence: TargetAbsence?
    public let previousApp: pid_t?
    public let display: DisplayID
    public var mode: LauncherMode

    public init(
        target: TargetSnapshot?,
        targetAbsence: TargetAbsence?,
        previousApp: pid_t?,
        display: DisplayID,
        mode: LauncherMode
    ) {
        self.target = target
        self.targetAbsence = targetAbsence
        self.previousApp = previousApp
        self.display = display
        self.mode = mode
    }
}
