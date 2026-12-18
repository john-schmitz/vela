import CoreGraphics
import Foundation
import Testing
import VelaCore

enum Fixture {
    static let mainDisplay = DisplaySnapshot(
        id: DisplayID(1),
        bounds: AXFrame(x: 0, y: 0, width: 1512, height: 982),
        visible: AXFrame(x: 0, y: 25, width: 1512, height: 932)
    )

    static let leftDisplay = DisplaySnapshot(
        id: DisplayID(2),
        bounds: AXFrame(x: -1680, y: 0, width: 1680, height: 1050),
        visible: AXFrame(x: -1680, y: 25, width: 1680, height: 1025)
    )

    static let rightDisplay = DisplaySnapshot(
        id: DisplayID(3),
        bounds: AXFrame(x: 1512, y: 0, width: 1920, height: 1080),
        visible: AXFrame(x: 1512, y: 25, width: 1920, height: 1055)
    )

    static let layout = DisplayLayout([mainDisplay])
    static let twoDisplayLayout = DisplayLayout([mainDisplay, rightDisplay])
    static let threeDisplayLayout = DisplayLayout([mainDisplay, leftDisplay, rightDisplay])

    static let windowKey = WindowKey(pid: 501, token: .windowID(9001))
    static let secondWindowKey = WindowKey(pid: 502, token: .windowID(9002))
    static let defaultWindowFrame = AXFrame(x: 100, y: 100, width: 800, height: 600)
    static let mainVisible = mainDisplay.visible
    static let leftHalfFrame = AXFrame(x: 0, y: 25, width: 756, height: 932)

    static func target(
        frame: AXFrame = defaultWindowFrame,
        key: WindowKey = Fixture.windowKey
    ) -> TargetSnapshot {
        TargetSnapshot(window: key, frame: frame)
    }

    static func probe(
        accessibility: Accessibility = .granted,
        frontmost: FrontmostFocus? = nil,
        displays: DisplayLayout = Fixture.layout,
        pointer: CGPoint = CGPoint(x: 700, y: 500),
        previousApp: pid_t? = 501
    ) -> FocusProbe {
        FocusProbe(
            accessibility: accessibility,
            frontmost: frontmost ?? .window(target()),
            displays: displays,
            pointer: pointer,
            previousApp: previousApp
        )
    }

    static func hotkeyProbe(
        _ target: TargetSnapshot,
        displays: DisplayLayout = Fixture.layout,
        pointer: CGPoint = CGPoint(x: 700, y: 500),
        previousApp: pid_t? = nil
    ) -> FocusProbe {
        FocusProbe(
            accessibility: .granted,
            frontmost: .window(target),
            displays: displays,
            pointer: pointer,
            previousApp: previousApp ?? target.window.pid
        )
    }

    static func url(_ string: String) -> URL {
        URL(string: string) ?? URL(fileURLWithPath: "/invalid-fixture-url")
    }

    static let defaultCustomFrame = CustomFrame(
        x: .fraction(0, offset: 0),
        y: .fraction(0, offset: 0),
        width: .pixels(400),
        height: .pixels(300)
    )

    static func id(_ raw: String) -> CommandID {
        guard let commandID = CommandID(raw) else {
            preconditionFailure("Invalid fixture command ID: \(raw)")
        }
        return commandID
    }

    static func custom(
        _ id: String,
        title: String,
        keywords: [String] = [],
        frame: CustomFrame = Fixture.defaultCustomFrame
    ) -> CustomCommand {
        CustomCommand(id: Fixture.id(id), title: title, keywords: keywords, frame: frame)
    }

    static func app(
        _ name: String,
        id: String? = nil,
        bundleID: String? = nil
    ) -> ApplicationItem {
        let path = "/Applications/\(name).app"
        return ApplicationItem(id: id ?? bundleID ?? path, name: name, path: path, bundleID: bundleID)
    }

    static func setting(
        _ name: String,
        id: String? = nil,
        keywords: [String] = []
    ) -> SystemSettingItem {
        SystemSettingItem(
            id: id ?? "setting-\(name.lowercased())",
            name: name,
            keywords: keywords
        )
    }

    static func fileItem(
        _ name: String,
        in directory: String = "~/Documents",
        isDirectory: Bool = false
    ) -> FileItem {
        FileItem(
            path: "\(directory)/\(name)",
            name: name,
            directory: directory,
            isDirectory: isDirectory
        )
    }

    static func state(
        hotkey: HalfRepeatMode = .snap,
        custom: [CustomCommand] = [],
        disabled: Set<CommandID> = [],
        warnings: [ConfigWarning] = []
    ) -> VelaState {
        VelaState(
            load: ConfigLoad(
                config: Config(
                    hotkey: .optionSpace,
                    halfRepeat: hotkey,
                    customCommands: custom,
                    disabledCommands: disabled
                ),
                warnings: warnings
            )
        )
    }

    static func runEffects(_ effects: [Effect]) -> [(operation: WindowOperation, id: OperationID, refocus: pid_t?)] {
        effects.compactMap { effect in
            guard case .run(let operation, let id, let refocus) = effect else { return nil }
            return (operation, id, refocus)
        }
    }

    static func operations(_ effects: [Effect]) -> [WindowOperation] {
        runEffects(effects).map(\.operation)
    }

    static func firstRun(_ effects: [Effect]) -> (operation: WindowOperation, id: OperationID, refocus: pid_t?)? {
        runEffects(effects).first
    }

    static func huds(_ effects: [Effect]) -> [HUD] {
        effects.compactMap { effect in
            guard case .showHUD(let hud) = effect else { return nil }
            return hud
        }
    }

    static func firstHUD(_ effects: [Effect]) -> HUD? {
        huds(effects).first
    }

    static func presentedViews(_ effects: [Effect]) -> [LauncherView] {
        effects.compactMap { effect in
            guard case .presentLauncher(let view) = effect else { return nil }
            return view
        }
    }

    static func firstPresentedView(_ effects: [Effect]) throws -> LauncherView {
        try #require(presentedViews(effects).first)
    }

    static func dismissRefocus(_ effects: [Effect]) -> (count: Int, refocus: pid_t?)? {
        var result: (count: Int, refocus: pid_t?)?
        for effect in effects {
            guard case .dismissLauncher(let refocus) = effect else { continue }
            if let existing = result {
                result = (existing.count + 1, refocus)
            } else {
                result = (1, refocus)
            }
        }
        return result
    }

    static func searchView(_ view: LauncherView) -> SearchView? {
        if case .search(let search) = view.content { return search }
        return nil
    }

    static func argumentView(_ view: LauncherView) -> ArgumentView? {
        if case .argument(let argument) = view.content { return argument }
        return nil
    }

    static func onboardingView(_ view: LauncherView) -> OnboardingView? {
        if case .onboarding(let onboarding) = view.content { return onboarding }
        return nil
    }

    static func runIDs(_ effects: [Effect]) -> [OperationID] {
        runEffects(effects).map(\.id)
    }
}

struct LauncherDriver {
    var state: VelaState
    var displays: DisplayLayout
    var pointer: CGPoint
    var now: ContinuousClock.Instant

    init(
        state: VelaState = Fixture.state(),
        displays: DisplayLayout = Fixture.layout,
        pointer: CGPoint = CGPoint(x: 700, y: 500),
        now: ContinuousClock.Instant = ContinuousClock.now
    ) {
        self.state = state
        self.displays = displays
        self.pointer = pointer
        self.now = now
    }

    mutating func advance(_ duration: Duration) {
        now = now.advanced(by: duration)
    }

    mutating func send(_ event: VelaEvent) -> [Effect] {
        state.handle(event, now: now)
    }

    /// Opens the launcher on a target, optionally types a query, submits,
    /// and returns the submit and (when a run effect was emitted) completion effects.
    mutating func invokeLauncher(
        query: String? = nil,
        target: TargetSnapshot,
        outcome: OperationOutcome = .succeeded(.applied),
        previousApp: pid_t? = nil,
        finish: Bool = true
    ) -> (open: [Effect], submit: [Effect], finish: [Effect], id: OperationID?) {
        let probe = Fixture.hotkeyProbe(
            target,
            displays: displays,
            pointer: pointer,
            previousApp: previousApp ?? target.window.pid
        )
        let open = send(.hotkeyPressed(probe))
        if let query {
            _ = send(.queryChanged(query))
        }
        let submit = send(.submit)
        guard let run = Fixture.firstRun(submit), finish else {
            return (open, submit, [], Fixture.firstRun(submit)?.id)
        }
        let done = send(.operationFinished(OperationResult(id: run.id, outcome: outcome)))
        return (open, submit, done, run.id)
    }

    mutating func invokeDeeplink(
        _ string: String,
        probe: FocusProbe,
        outcome: OperationOutcome = .succeeded(.applied),
        finish: Bool = true
    ) -> (effects: [Effect], finish: [Effect], id: OperationID?) {
        let effects = send(.urlOpened(Fixture.url(string), probe: probe))
        guard let run = Fixture.firstRun(effects), finish else {
            return (effects, [], Fixture.firstRun(effects)?.id)
        }
        let done = send(.operationFinished(OperationResult(id: run.id, outcome: outcome)))
        return (effects, done, run.id)
    }
}
