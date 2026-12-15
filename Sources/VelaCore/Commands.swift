import CoreGraphics
import Foundation

public struct CommandID: Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String

    /// Lowercase ASCII alphanumeric segments separated by single hyphens, 1...48 characters.
    public init?(_ rawValue: String) {
        let bytes = Array(rawValue.utf8)
        guard (1...48).contains(bytes.count) else { return nil }
        var previousWasHyphen = true
        for byte in bytes {
            switch byte {
            case 97...122, 48...57:
                previousWasHyphen = false
            case 45:
                if previousWasHyphen { return nil }
                previousWasHyphen = true
            default:
                return nil
            }
        }
        guard !previousWasHyphen else { return nil }
        self.rawValue = rawValue
    }

    public var description: String { rawValue }

    private static func literal(_ raw: String) -> CommandID {
        guard let id = CommandID(raw) else { preconditionFailure("Invalid built-in command ID: \(raw)") }
        return id
    }

    public static let toggleFullscreen = literal("toggle-fullscreen")
    public static let maximize = literal("maximize")
    public static let almostMaximize = literal("almost-maximize")
    public static let maximizeHeight = literal("maximize-height")
    public static let maximizeWidth = literal("maximize-width")
    public static let center = literal("center")
    public static let reasonableSize = literal("reasonable-size")
    public static let makeLarger = literal("make-larger")
    public static let makeSmaller = literal("make-smaller")
    public static let restore = literal("restore")
    public static let resizeWindow = literal("resize-window")
    public static let moveWindow = literal("move-window")
    public static let leftHalf = literal("left-half")
    public static let rightHalf = literal("right-half")
    public static let topHalf = literal("top-half")
    public static let bottomHalf = literal("bottom-half")
    public static let moveUp = literal("move-up")
    public static let moveDown = literal("move-down")
    public static let moveLeft = literal("move-left")
    public static let moveRight = literal("move-right")
    public static let firstThird = literal("first-third")
    public static let centerThird = literal("center-third")
    public static let lastThird = literal("last-third")
    public static let firstTwoThirds = literal("first-two-thirds")
    public static let centerTwoThirds = literal("center-two-thirds")
    public static let lastTwoThirds = literal("last-two-thirds")
    public static let topThird = literal("top-third")
    public static let middleThird = literal("middle-third")
    public static let bottomThird = literal("bottom-third")
    public static let firstFourth = literal("first-fourth")
    public static let secondFourth = literal("second-fourth")
    public static let thirdFourth = literal("third-fourth")
    public static let lastFourth = literal("last-fourth")
    public static let firstThreeFourths = literal("first-three-fourths")
    public static let centerThreeFourths = literal("center-three-fourths")
    public static let lastThreeFourths = literal("last-three-fourths")
    public static let topLeftQuarter = literal("top-left-quarter")
    public static let topRightQuarter = literal("top-right-quarter")
    public static let bottomLeftQuarter = literal("bottom-left-quarter")
    public static let bottomRightQuarter = literal("bottom-right-quarter")
    public static let topLeftSixth = literal("top-left-sixth")
    public static let topCenterSixth = literal("top-center-sixth")
    public static let topRightSixth = literal("top-right-sixth")
    public static let bottomLeftSixth = literal("bottom-left-sixth")
    public static let bottomCenterSixth = literal("bottom-center-sixth")
    public static let bottomRightSixth = literal("bottom-right-sixth")
    public static let nextDisplay = literal("next-display")
    public static let previousDisplay = literal("previous-display")
    public static let nextAppWindow = literal("next-app-window")
    public static let previousAppWindow = literal("previous-app-window")
    public static let minimizeDisplay = literal("minimize-display")
    public static let nextDesktop = literal("next-desktop")
    public static let previousDesktop = literal("previous-desktop")
}

public enum ArgumentKind: Equatable, Sendable {
    case size
    case position

    public var prompt: String {
        switch self {
        case .size: return "Size — width and height, e.g. 1920x1080"
        case .position: return "Position — x, y, e.g. 100,100"
        }
    }

    public var placeholder: String {
        switch self {
        case .size: return "1920x1080"
        case .position: return "100,100"
        }
    }
}

public enum CommandAction: Equatable, Sendable {
    case frame(FrameRule)
    case half(Half)
    case argument(ArgumentKind)
    case restore
    case toggleFullscreen
    case moveDisplay(Step)
    case cycleAppWindow(Step)
    case minimizeDisplay
    case desktop(Step)
}

public struct Command: Equatable, Sendable {
    public let id: CommandID
    public let title: String
    public let keywords: [String]
    public let category: CommandCategory
    public let action: CommandAction
    public let origin: Origin

    public enum Origin: Equatable, Sendable {
        case builtin
        case custom
    }

    public init(
        id: CommandID,
        title: String,
        keywords: [String],
        category: CommandCategory,
        action: CommandAction,
        origin: Origin = .builtin
    ) {
        self.id = id
        self.title = title
        self.keywords = keywords
        self.category = category
        self.action = action
        self.origin = origin
    }

    public var takesArgument: Bool {
        if case .argument = action { return true }
        return false
    }

    public var requiresTarget: Bool {
        if case .desktop = action { return false }
        return true
    }
}

public struct CustomCommand: Equatable, Sendable {
    public let id: CommandID
    public let title: String
    public let keywords: [String]
    public let frame: CustomFrame

    public init(id: CommandID, title: String, keywords: [String] = [], frame: CustomFrame) {
        self.id = id
        self.title = title
        self.keywords = keywords
        self.frame = frame
    }
}

public enum CommandCategory: String, CaseIterable, Equatable, Sendable {
    case window
    case halves
    case edges
    case thirds
    case fourths
    case quarters
    case sixths
    case displays
    case windows
    case spaces
    case custom

    public var title: String {
        switch self {
        case .window: return "Window"
        case .halves: return "Halves"
        case .edges: return "Edges"
        case .thirds: return "Thirds"
        case .fourths: return "Fourths"
        case .quarters: return "Quarters"
        case .sixths: return "Sixths"
        case .displays: return "Displays"
        case .windows: return "Windows"
        case .spaces: return "Spaces"
        case .custom: return "Custom"
        }
    }
}

public struct CommandCatalog: Equatable, Sendable {
    public let commands: [Command]
    public let categories: [CommandCategory]

    public init(custom: [CustomCommand] = []) {
        var merged = BuiltinCommands.all
        var seen = Set(merged.map(\.id))
        for item in custom {
            guard !seen.contains(item.id) else { continue }
            seen.insert(item.id)
            merged.append(
                Command(
                    id: item.id,
                    title: item.title,
                    keywords: item.keywords,
                    category: .custom,
                    action: .frame(.custom(item.frame)),
                    origin: .custom
                )
            )
        }
        self.commands = merged
        self.categories = CommandCategory.allCases.filter { category in
            category != .custom || merged.contains { $0.category == .custom }
        }
    }

    public subscript(id: CommandID) -> Command? {
        commands.first { $0.id == id }
    }
}

enum BuiltinCommands {
    static let all: [Command] = [
        // Window
        command(.toggleFullscreen, "Toggle Fullscreen", .window, .toggleFullscreen, ["full screen", "toggle full screen"]),
        command(.maximize, "Maximize", .window, .frame(.fractional(FractionalFrame(x: 0, y: 0, width: 1, height: 1))), ["fill", "full", "max", "expand", "largest"]),
        command(.almostMaximize, "Almost Maximize", .window, .frame(.inset(Geometry.almostMaximizeGap)), ["near", "nearly", "almost full", "gap", "margin"]),
        command(.maximizeHeight, "Maximize Height", .window, .frame(.maximizeHeight), ["tall", "vertical", "full height", "top to bottom"]),
        command(.maximizeWidth, "Maximize Width", .window, .frame(.maximizeWidth), ["wide", "horizontal", "full width", "left to right"]),
        command(.center, "Center", .window, .frame(.centered(.current)), ["centre", "middle", "centered"]),
        command(.reasonableSize, "Reasonable Size", .window, .frame(.centered(.fraction(width: 0.6, height: 0.6, capWidth: 1025, capHeight: 900))), ["default", "default size", "medium", "normal", "fit", "comfortable"]),
        command(.makeLarger, "Make Larger", .window, .frame(.grow(fraction: Geometry.growStep)), ["grow", "bigger", "increase", "expand", "larger"]),
        command(.makeSmaller, "Make Smaller", .window, .frame(.grow(fraction: -Geometry.growStep)), ["shrink", "smaller", "decrease", "reduce", "contract"]),
        command(.restore, "Restore", .window, .restore, ["undo", "back", "revert", "return", "previous"]),
        command(.resizeWindow, "Resize Window…", .window, .argument(.size), ["size", "dimensions", "set size", "width", "height"]),
        command(.moveWindow, "Move Window…", .window, .argument(.position), ["position", "location", "place", "coordinates", "set position"]),

        // Halves
        command(.leftHalf, "Left Half", .halves, .half(.left), ["side", "snap", "tile", "snap left", "tile left", "left side"]),
        command(.rightHalf, "Right Half", .halves, .half(.right), ["side", "snap", "tile", "snap right", "tile right", "right side"]),
        command(.topHalf, "Top Half", .halves, .half(.top), ["upper", "snap", "tile", "snap top", "tile top", "top side"]),
        command(.bottomHalf, "Bottom Half", .halves, .half(.bottom), ["lower", "snap", "tile", "snap bottom", "tile bottom", "bottom side"]),

        // Edges
        command(.moveUp, "Move Up", .edges, .frame(.push(.top)), ["top", "upper", "push up", "edge"]),
        command(.moveDown, "Move Down", .edges, .frame(.push(.bottom)), ["bottom", "lower", "push down", "edge"]),
        command(.moveLeft, "Move Left", .edges, .frame(.push(.left)), ["left edge", "push left", "edge"]),
        command(.moveRight, "Move Right", .edges, .frame(.push(.right)), ["right edge", "push right", "edge"]),

        // Thirds
        command(.firstThird, "First Third", .thirds, fractional(x: 0, y: 0, width: 1.0 / 3.0, height: 1), ["left", "one third", "1/3", "thirds"]),
        command(.centerThird, "Center Third", .thirds, fractional(x: 1.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 1), ["middle", "center", "one third", "1/3", "thirds"]),
        command(.lastThird, "Last Third", .thirds, fractional(x: 2.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 1), ["right", "one third", "1/3", "thirds"]),
        command(.firstTwoThirds, "First Two Thirds", .thirds, fractional(x: 0, y: 0, width: 2.0 / 3.0, height: 1), ["left", "two thirds", "2/3", "thirds"]),
        command(.centerTwoThirds, "Center Two Thirds", .thirds, fractional(x: 1.0 / 6.0, y: 0, width: 2.0 / 3.0, height: 1), ["middle", "center", "two thirds", "2/3", "thirds"]),
        command(.lastTwoThirds, "Last Two Thirds", .thirds, fractional(x: 1.0 / 3.0, y: 0, width: 2.0 / 3.0, height: 1), ["right", "two thirds", "2/3", "thirds"]),
        command(.topThird, "Top Third", .thirds, fractional(x: 0, y: 0, width: 1, height: 1.0 / 3.0), ["top", "upper", "one third", "1/3", "thirds"]),
        command(.middleThird, "Middle Third", .thirds, fractional(x: 0, y: 1.0 / 3.0, width: 1, height: 1.0 / 3.0), ["middle", "center", "one third", "1/3", "thirds"]),
        command(.bottomThird, "Bottom Third", .thirds, fractional(x: 0, y: 2.0 / 3.0, width: 1, height: 1.0 / 3.0), ["bottom", "lower", "one third", "1/3", "thirds"]),

        // Fourths
        command(.firstFourth, "First Fourth", .fourths, fractional(x: 0, y: 0, width: 1.0 / 4.0, height: 1), ["left", "one fourth", "quarter", "1/4", "fourths"]),
        command(.secondFourth, "Second Fourth", .fourths, fractional(x: 1.0 / 4.0, y: 0, width: 1.0 / 4.0, height: 1), ["left center", "one fourth", "1/4", "fourths"]),
        command(.thirdFourth, "Third Fourth", .fourths, fractional(x: 1.0 / 2.0, y: 0, width: 1.0 / 4.0, height: 1), ["right center", "one fourth", "1/4", "fourths"]),
        command(.lastFourth, "Last Fourth", .fourths, fractional(x: 3.0 / 4.0, y: 0, width: 1.0 / 4.0, height: 1), ["right", "one fourth", "1/4", "fourths"]),
        command(.firstThreeFourths, "First Three Fourths", .fourths, fractional(x: 0, y: 0, width: 3.0 / 4.0, height: 1), ["left", "three fourths", "three quarters", "3/4", "fourths"]),
        command(.centerThreeFourths, "Center Three Fourths", .fourths, fractional(x: 1.0 / 8.0, y: 0, width: 3.0 / 4.0, height: 1), ["middle", "center", "three fourths", "three quarters", "3/4", "fourths"]),
        command(.lastThreeFourths, "Last Three Fourths", .fourths, fractional(x: 1.0 / 4.0, y: 0, width: 3.0 / 4.0, height: 1), ["right", "three fourths", "three quarters", "3/4", "fourths"]),

        // Quarters
        command(.topLeftQuarter, "Top Left Quarter", .quarters, fractional(x: 0, y: 0, width: 0.5, height: 0.5), ["corner", "1/4", "quarter"]),
        command(.topRightQuarter, "Top Right Quarter", .quarters, fractional(x: 0.5, y: 0, width: 0.5, height: 0.5), ["corner", "1/4", "quarter"]),
        command(.bottomLeftQuarter, "Bottom Left Quarter", .quarters, fractional(x: 0, y: 0.5, width: 0.5, height: 0.5), ["corner", "1/4", "quarter"]),
        command(.bottomRightQuarter, "Bottom Right Quarter", .quarters, fractional(x: 0.5, y: 0.5, width: 0.5, height: 0.5), ["corner", "1/4", "quarter"]),

        // Sixths
        command(.topLeftSixth, "Top Left Sixth", .sixths, fractional(x: 0, y: 0, width: 1.0 / 3.0, height: 0.5), ["sixth", "grid", "corner", "1/6"]),
        command(.topCenterSixth, "Top Center Sixth", .sixths, fractional(x: 1.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 0.5), ["sixth", "grid", "top middle", "top center", "1/6"]),
        command(.topRightSixth, "Top Right Sixth", .sixths, fractional(x: 2.0 / 3.0, y: 0, width: 1.0 / 3.0, height: 0.5), ["sixth", "grid", "corner", "1/6"]),
        command(.bottomLeftSixth, "Bottom Left Sixth", .sixths, fractional(x: 0, y: 0.5, width: 1.0 / 3.0, height: 0.5), ["sixth", "grid", "corner", "1/6"]),
        command(.bottomCenterSixth, "Bottom Center Sixth", .sixths, fractional(x: 1.0 / 3.0, y: 0.5, width: 1.0 / 3.0, height: 0.5), ["sixth", "grid", "bottom middle", "bottom center", "1/6"]),
        command(.bottomRightSixth, "Bottom Right Sixth", .sixths, fractional(x: 2.0 / 3.0, y: 0.5, width: 1.0 / 3.0, height: 0.5), ["sixth", "grid", "corner", "1/6"]),

        // Displays
        command(.nextDisplay, "Next Display", .displays, .moveDisplay(.next), ["monitor", "screen", "move display", "other display"]),
        command(.previousDisplay, "Previous Display", .displays, .moveDisplay(.previous), ["monitor", "screen", "move display", "other display", "back", "prev"]),

        // Windows
        command(.nextAppWindow, "Next App Window", .windows, .cycleAppWindow(.next), ["cycle", "switch", "switch window", "other window", "next window"]),
        command(.previousAppWindow, "Previous App Window", .windows, .cycleAppWindow(.previous), ["cycle", "switch", "switch window", "other window", "previous window", "back"]),
        command(.minimizeDisplay, "Minimize Windows on This Display", .windows, .minimizeDisplay, ["hide", "hide all", "minimize all", "minimise", "hide windows", "screen"]),

        // Spaces
        command(.nextDesktop, "Next Desktop", .spaces, .desktop(.next), ["space", "workspace", "mission control", "desk", "next space"]),
        command(.previousDesktop, "Previous Desktop", .spaces, .desktop(.previous), ["space", "workspace", "mission control", "desk", "previous space", "back", "prev"]),
    ]

    static let ids: Set<CommandID> = Set(all.map(\.id))

    private static func fractional(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) -> CommandAction {
        .frame(.fractional(FractionalFrame(x: x, y: y, width: width, height: height)))
    }

    private static func command(_ id: CommandID, _ title: String, _ category: CommandCategory, _ action: CommandAction, _ aliases: [String]) -> Command {
        Command(id: id, title: title, keywords: keywords(for: title, aliases: aliases), category: category, action: action)
    }

    private static func keywords(for title: String, aliases: [String]) -> [String] {
        let words = title.lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
        var seen = Set<String>()
        var result: [String] = []
        for keyword in words + aliases {
            if seen.insert(keyword).inserted {
                result.append(keyword)
            }
        }
        return result
    }
}
