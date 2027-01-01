import CoreGraphics
import Foundation

public enum WindowToken: Hashable, Sendable {
    case windowID(UInt32)
    case elementHash(UInt)
}

public struct WindowKey: Hashable, Sendable {
    public let pid: pid_t
    public let token: WindowToken

    public init(pid: pid_t, token: WindowToken) {
        self.pid = pid
        self.token = token
    }
}

public struct TargetSnapshot: Equatable, Sendable {
    public let window: WindowKey
    public let frame: AXFrame

    public init(window: WindowKey, frame: AXFrame) {
        self.window = window
        self.frame = frame
    }
}

public enum Accessibility: Equatable, Sendable {
    case granted
    case denied
}

public enum FrontmostFocus: Equatable, Sendable {
    case window(TargetSnapshot)
    case noWindow(pid: pid_t)
    case selfApp
    /// Summon opened before the focused window was read. The shell fills this in after the panel is up.
    case pending(pid: pid_t)
}

public struct FocusProbe: Equatable, Sendable {
    public let accessibility: Accessibility
    public let frontmost: FrontmostFocus
    public let displays: DisplayLayout
    public let pointer: CGPoint
    public let previousApp: pid_t?
    /// True when LaunchServices activated Vela to deliver a URL and the probe fell back to the
    /// previously active external app. A command link then returns focus after acting.
    public let restoreFocusAfterURL: Bool

    public init(
        accessibility: Accessibility,
        frontmost: FrontmostFocus,
        displays: DisplayLayout,
        pointer: CGPoint,
        previousApp: pid_t?,
        restoreFocusAfterURL: Bool = false
    ) {
        self.accessibility = accessibility
        self.frontmost = frontmost
        self.displays = displays
        self.pointer = pointer
        self.previousApp = previousApp
        self.restoreFocusAfterURL = restoreFocusAfterURL
    }
}

public struct OperationID: Hashable, Sendable {
    public let rawValue: UInt64

    public init(_ rawValue: UInt64) {
        self.rawValue = rawValue
    }
}

public enum SucceededDetail: Equatable, Sendable {
    case applied
    case minimized(count: Int)
}

public enum OperationOutcome: Equatable, Sendable {
    case succeeded(SucceededDetail)
    case failed(String)
}

public struct OperationResult: Equatable, Sendable {
    public let id: OperationID
    public let outcome: OperationOutcome

    public init(id: OperationID, outcome: OperationOutcome) {
        self.id = id
        self.outcome = outcome
    }
}

public enum WindowOperation: Equatable, Sendable {
    case setFrame(WindowKey, AXFrame)
    case toggleFullScreen(WindowKey)
    case cycleAppWindow(WindowKey, step: Step)
    case minimizeDisplay(DisplayID)
    case desktopKey(Step)
}

public struct HUD: Equatable, Sendable {
    public let text: String
    public let tone: Tone
    public let display: DisplayID?

    public enum Tone: Equatable, Sendable {
        case success
        case info
        case error
    }

    public init(text: String, tone: Tone, display: DisplayID?) {
        self.text = text
        self.tone = tone
        self.display = display
    }
}

public struct FrameHistory: Equatable, Sendable {
    public static let limit = 20
    public static let windowLimit = 64
    private var storage: [WindowKey: [AXFrame]] = [:]
    private var order: [WindowKey] = []

    public init() {}

    public mutating func push(_ frame: AXFrame, for window: WindowKey) {
        if storage[window] == nil {
            order.append(window)
            while order.count > Self.windowLimit {
                storage.removeValue(forKey: order.removeFirst())
            }
        }
        var frames = storage[window] ?? []
        frames.append(frame)
        if frames.count > Self.limit {
            frames.removeFirst(frames.count - Self.limit)
        }
        storage[window] = frames
    }

    public func last(for window: WindowKey) -> AXFrame? {
        storage[window]?.last
    }

    public mutating func pop(for window: WindowKey) -> AXFrame? {
        guard var frames = storage[window], let frame = frames.popLast() else { return nil }
        storage[window] = frames.isEmpty ? nil : frames
        if frames.isEmpty {
            order.removeAll { $0 == window }
        }
        return frame
    }

    public func frames(for window: WindowKey) -> [AXFrame] {
        storage[window] ?? []
    }
}

public struct RepeatSequence: Equatable, Sendable {
    public let command: CommandID
    public let window: WindowKey
    public let step: Int
    public let target: AXFrame
    public let appliedAt: ContinuousClock.Instant

    public init(
        command: CommandID,
        window: WindowKey,
        step: Int,
        target: AXFrame,
        appliedAt: ContinuousClock.Instant
    ) {
        self.command = command
        self.window = window
        self.step = step
        self.target = target
        self.appliedAt = appliedAt
    }
}

public enum RepeatPolicy {
    public static let interval: Duration = .seconds(2)
    public static let frameTolerance: CGFloat = 2
    public static let cycleFractions: [CGFloat] = [1.0 / 2.0, 2.0 / 3.0, 1.0 / 3.0]

    public static func continuedStep(
        _ last: RepeatSequence?,
        command: CommandID,
        window: WindowKey,
        frame: AXFrame,
        now: ContinuousClock.Instant
    ) -> Int? {
        guard let last,
              last.command == command,
              last.window == window,
              last.target.matches(frame, tolerance: frameTolerance) else { return nil }
        let elapsed = last.appliedAt.duration(to: now)
        guard elapsed >= .zero, elapsed <= interval else { return nil }
        return last.step
    }
}

struct PendingOperation: Equatable, Sendable {
    let id: OperationID
    let command: CommandID
    let title: String
    let origin: InvocationOrigin
    let hudDisplay: DisplayID?
    let commit: SuccessCommit
}

enum SuccessCommit: Equatable, Sendable {
    case frame(window: WindowKey, old: AXFrame, new: AXFrame, history: HistoryAction, repeatAfter: RepeatAction)
    case sideEffect(SideEffect)
}

enum HistoryAction: Equatable, Sendable {
    case pushOld
    case pop
    case none
}

enum RepeatAction: Equatable, Sendable {
    case clear
    case half(step: Int)
}

enum SideEffect: Equatable, Sendable {
    case fullScreen
    case appWindow
    case minimize
    case desktop
}
