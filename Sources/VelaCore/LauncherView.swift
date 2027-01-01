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

public struct ApplicationItem: Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let path: String
    public let bundleID: String?

    public init(id: String, name: String, path: String, bundleID: String?) {
        self.id = id
        self.name = name
        self.path = path
        self.bundleID = bundleID
    }
}

public struct FileItem: Equatable, Hashable, Sendable {
    public let path: String
    public let name: String
    public let directory: String
    public let isDirectory: Bool

    public init(path: String, name: String, directory: String, isDirectory: Bool) {
        self.path = path
        self.name = name
        self.directory = directory
        self.isDirectory = isDirectory
    }
}

public struct SystemSettingItem: Equatable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let keywords: [String]

    public init(id: String, name: String, keywords: [String] = []) {
        self.id = id
        self.name = name
        self.keywords = keywords
    }
}

public enum SystemAction: String, CaseIterable, Equatable, Hashable, Sendable {
    case shutDown = "shut-down"
    case restart = "restart"
    case lock = "lock"

    public var title: String {
        switch self {
        case .shutDown: return "Shut Down"
        case .restart: return "Restart"
        case .lock: return "Lock"
        }
    }

    public var keywords: [String] {
        switch self {
        case .shutDown: return ["shutdown", "shut down", "power off", "turn off", "power down"]
        case .restart: return ["restart", "reboot", "restart mac", "reboot mac"]
        case .lock: return ["lock", "lock mac", "lock computer"]
        }
    }

    public var categoryTitle: String { "System" }

    public var symbolOverride: String? {
        switch self {
        case .lock: return "lock.fill"
        case .shutDown, .restart: return nil
        }
    }

    public var requiresConfirmation: Bool {
        switch self {
        case .lock: return false
        case .shutDown, .restart: return true
        }
    }
}

public enum ResultID: Hashable, Sendable {
    case command(CommandID)
    case application(String)
    case setting(String)
    case systemAction(SystemAction)
    case file(String)
    case fileSearch
    case calculator
    case webSearch
}

public enum SearchRowKind: Equatable, Sendable {
    case command(CommandID, CommandCategory)
    case application(ApplicationItem)
    case setting(SystemSettingItem)
    case systemAction(SystemAction)
    case file(FileItem)
    case fileSearch(query: String)
    case calculator(expression: String, result: String)
    case webSearch(query: String)
}

public struct SearchRow: Equatable, Sendable {
    public let id: ResultID
    public let kind: SearchRowKind
    public let title: String
    public let subtitle: String?
    public let categoryTitle: String

    public init(id: ResultID, kind: SearchRowKind, title: String, subtitle: String?, categoryTitle: String) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.categoryTitle = categoryTitle
    }
}

public struct ResultSection: Equatable, Sendable {
    public let id: String
    public let title: String?
    public let rows: [SearchRow]

    public init(id: String, title: String?, rows: [SearchRow]) {
        self.id = id
        self.title = title
        self.rows = rows
    }
}

public struct SearchView: Equatable, Sendable {
    public let query: String
    public let sections: [ResultSection]
    public let selected: ResultID?
    public let emptyMessage: String?
    public let emptyHint: String?
    public let placeholder: String
    public let hints: [String]

    public init(
        query: String,
        sections: [ResultSection],
        selected: ResultID?,
        emptyMessage: String?,
        emptyHint: String?,
        placeholder: String,
        hints: [String]
    ) {
        self.query = query
        self.sections = sections
        self.selected = selected
        self.emptyMessage = emptyMessage
        self.emptyHint = emptyHint
        self.placeholder = placeholder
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
    /// The panel is up, and the focused-window read has not landed yet.
    case pendingCapture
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
    public var selected: ResultID?

    public init(query: String, selected: ResultID? = nil) {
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

public enum FileSearchResults: Equatable, Sendable {
    case loading
    case loaded([FileItem])
}

public struct FileSearchState: Equatable, Sendable {
    public let returnQuery: String
    public var query: String
    public var selected: ResultID?
    public var results: FileSearchResults

    public init(
        returnQuery: String,
        query: String,
        selected: ResultID? = nil,
        results: FileSearchResults = .loading
    ) {
        self.returnQuery = returnQuery
        self.query = query
        self.selected = selected
        self.results = results
    }
}

public enum LauncherMode: Equatable, Sendable {
    case onboarding(OnboardingState)
    case search(SearchState)
    case fileSearch(FileSearchState)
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
