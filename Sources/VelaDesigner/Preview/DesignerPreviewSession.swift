import Combine
import CoreGraphics
import Foundation
import VelaCore

/// A simulated side effect recorded by the designer preview sandbox.
struct SimulatedPreviewAction: Equatable, Identifiable, Sendable {
    let id: UUID
    let summary: String
    let tone: HUD.Tone

    init(id: UUID = UUID(), summary: String, tone: HUD.Tone) {
        self.id = id
        self.summary = summary
        self.tone = tone
    }
}

/// Extra rich states available to the designer preview without changing the four
/// persisted `DesignerScene` cases used by the existing preview picker.
enum DesignerPreviewPreset: String, CaseIterable, Equatable, Sendable {
    case defaultLauncher = "default"
    case search
    case argument
    case onboarding
    case empty
    case argumentInvalid = "argument-invalid"
    case fileSearch = "file-search"
    case onboardingFootnote = "onboarding-footnote"
    case calculator

    init(scene: DesignerScene) {
        switch scene {
        case .defaultLauncher: self = .defaultLauncher
        case .search: self = .search
        case .argument: self = .argument
        case .onboarding: self = .onboarding
        }
    }

    var baseScene: DesignerScene {
        switch self {
        case .defaultLauncher: return .defaultLauncher
        case .search, .empty, .fileSearch, .calculator: return .search
        case .argument, .argumentInvalid: return .argument
        case .onboarding, .onboardingFootnote: return .onboarding
        }
    }

    var grantsAccessibility: Bool {
        switch self {
        case .onboarding, .onboardingFootnote: return false
        default: return true
        }
    }
}

/// A persistent, purely in-memory launcher session for the designer preview.
///
/// It drives a real `VelaState` with deterministic fixtures and handles every emitted
/// `Effect` inside the sandbox. It never registers hotkeys, opens apps/files/URLs,
/// touches the pasteboard, opens System Settings, or manipulates real windows.
@MainActor
final class DesignerPreviewSession: ObservableObject {
    static let maxActionLogCount = 20

    @Published private(set) var currentView: LauncherView
    @Published private(set) var scene: DesignerScene
    @Published private(set) var preset: DesignerPreviewPreset
    @Published private(set) var isAccessibilityGranted: Bool
    @Published private(set) var lastAction: SimulatedPreviewAction?
    @Published private(set) var simulatedHUD: HUD?
    @Published private(set) var actionLog: [SimulatedPreviewAction] = []

    private struct CommandInvocation {
        let title: String
        let argument: String?
    }

    private var config: Config
    private var warnings: [ConfigWarning]
    private var state: VelaState
    private var didRecordActionThisDispatch = false

    init(
        config: Config = .default,
        warnings: [ConfigWarning] = [],
        scene: DesignerScene = .defaultLauncher
    ) {
        self.config = config
        self.warnings = warnings
        self.scene = scene
        self.preset = DesignerPreviewPreset(scene: scene)
        self.isAccessibilityGranted = scene != .onboarding
        self.state = Self.makeState(config: config, warnings: warnings)
        self.currentView = DesignerScenes.view(for: scene, config: config)
        loadScene(scene)
    }

    /// Replaces the live config without resetting the current query, selection, or mode.
    func applyConfig(_ config: Config, warnings: [ConfigWarning] = []) {
        self.config = config
        self.warnings = warnings
        let now = ContinuousClock.now
        _ = state.handle(.hotkeyRegistered(config.hotkey), now: now)
        dispatch(
            .configReplaced(config, warnings: warnings, announce: .silent),
            now: now,
            reopenIfDismissed: false,
            refreshFileResults: false
        )
    }

    /// Resets the live session cleanly into one of the four persisted scene presets.
    func loadScene(_ scene: DesignerScene) {
        loadPreset(DesignerPreviewPreset(scene: scene))
    }

    /// Resets the live session cleanly into an extended preview preset.
    func loadPreset(_ preset: DesignerPreviewPreset) {
        self.preset = preset
        scene = preset.baseScene
        isAccessibilityGranted = preset.grantsAccessibility
        state = Self.makeState(config: config, warnings: warnings)
        simulatedHUD = nil
        lastAction = nil
        actionLog = []
        didRecordActionThisDispatch = false
        let now = ContinuousClock.now
        for event in Self.events(for: preset) {
            dispatch(
                event,
                now: now,
                reopenIfDismissed: true,
                refreshFileResults: Self.refreshesFileResults(for: event)
            )
        }
        if let view = state.launcherView {
            currentView = view
        }
    }

    func resetCurrentScene() {
        loadPreset(preset)
    }

    /// Feeds a real `VelaEvent` through `VelaState` and interprets every effect in the sandbox.
    func send(_ event: VelaEvent) {
        dispatch(
            event,
            now: ContinuousClock.now,
            reopenIfDismissed: true,
            refreshFileResults: Self.refreshesFileResults(for: event)
        )
    }

    /// Re-runs the onboarding accessibility check against the simulated grant state.
    func recheckAccessibility() {
        dispatch(
            .accessibilityRechecked(granted: isAccessibilityGranted),
            now: ContinuousClock.now,
            reopenIfDismissed: true,
            refreshFileResults: false
        )
    }

    /// Toggles the simulated Accessibility grant and immediately probes the onboarding flow.
    func setAccessibilityGranted(_ granted: Bool) {
        isAccessibilityGranted = granted
        recheckAccessibility()
    }

    func clearSimulationBanner() {
        lastAction = nil
        simulatedHUD = nil
    }

    // MARK: - State setup

    private var currentProbe: FocusProbe {
        isAccessibilityGranted
            ? DesignerPreviewFixtures.grantedProbe
            : DesignerPreviewFixtures.deniedProbe
    }

    private static func makeState(config: Config, warnings: [ConfigWarning]) -> VelaState {
        var state = VelaState(load: ConfigLoad(config: config, warnings: warnings))
        let now = ContinuousClock.now
        _ = state.handle(.applicationsUpdated(DesignerPreviewFixtures.applications), now: now)
        _ = state.handle(.settingsPanesUpdated(DesignerPreviewFixtures.settingsPanes), now: now)
        _ = state.handle(.hotkeyRegistered(config.hotkey), now: now)
        return state
    }

    private static func events(for preset: DesignerPreviewPreset) -> [VelaEvent] {
        switch preset {
        case .defaultLauncher:
            return [.hotkeyPressed(DesignerPreviewFixtures.grantedProbe)]
        case .search:
            return [
                .hotkeyPressed(DesignerPreviewFixtures.grantedProbe),
                .queryChanged("left"),
            ]
        case .argument:
            return [
                .hotkeyPressed(DesignerPreviewFixtures.grantedProbe),
                .queryChanged("resize-window"),
                .highlight(.command(.resizeWindow)),
                .submit,
                .argumentChanged("1920x1080"),
            ]
        case .onboarding:
            return [.hotkeyPressed(DesignerPreviewFixtures.deniedProbe)]
        case .empty:
            return [
                .hotkeyPressed(DesignerPreviewFixtures.grantedProbe),
                .queryChanged("?"),
            ]
        case .argumentInvalid:
            return [
                .hotkeyPressed(DesignerPreviewFixtures.grantedProbe),
                .queryChanged("resize-window"),
                .highlight(.command(.resizeWindow)),
                .submit,
                .argumentChanged("bad"),
            ]
        case .fileSearch:
            return [
                .hotkeyPressed(DesignerPreviewFixtures.grantedProbe),
                .queryChanged("vela"),
                .highlight(.fileSearch),
                .submit,
            ]
        case .onboardingFootnote:
            return [
                .hotkeyPressed(DesignerPreviewFixtures.deniedProbe),
                .accessibilityRechecked(granted: false),
            ]
        case .calculator:
            return [
                .hotkeyPressed(DesignerPreviewFixtures.grantedProbe),
                .queryChanged("2+2"),
            ]
        }
    }

    private static func refreshesFileResults(for event: VelaEvent) -> Bool {
        switch event {
        case .queryChanged(_), .submit:
            return true
        default:
            return false
        }
    }

    // MARK: - Event dispatch and sandbox effects

    private func dispatch(
        _ event: VelaEvent,
        now: ContinuousClock.Instant,
        reopenIfDismissed: Bool,
        refreshFileResults: Bool
    ) {
        let invocation = invocationForSubmit(event)
        didRecordActionThisDispatch = false
        let effects = state.handle(event, now: now)
        process(effects, invocation: invocation, now: now)

        if refreshFileResults {
            refreshFileResultsIfNeeded(now: now)
        }

        if reopenIfDismissed, state.launcher == nil {
            let recordedBeforeReopen = didRecordActionThisDispatch
            let reopenEffects = state.handle(.hotkeyPressed(currentProbe), now: now)
            process(reopenEffects, invocation: nil, now: now)
            if !recordedBeforeReopen {
                recordAction("Simulated: Dismissed launcher (reopened in preview)", tone: .info)
            }
        }

        if let view = state.launcherView {
            currentView = view
        }
    }

    private func process(
        _ effects: [Effect],
        invocation: CommandInvocation?,
        now: ContinuousClock.Instant
    ) {
        for effect in effects {
            switch effect {
            case .presentLauncher(let view):
                currentView = view

            case .dismissLauncher:
                // The preview re-presents the launcher at the end of dispatch so it never goes blank.
                break

            case .run(let operation, let id, _):
                recordAction(runSummary(operation, invocation: invocation), tone: .success)
                let finished = state.handle(
                    .operationFinished(OperationResult(id: id, outcome: .succeeded(.applied))),
                    now: now
                )
                process(finished, invocation: nil, now: now)

            case .showHUD(let hud):
                simulatedHUD = hud
                recordAction("Simulated: \(hud.text)", tone: hud.tone)

            case .openAccessibilitySettings:
                recordAction("Simulated: Open Accessibility Settings", tone: .info)

            case .openApplication(let app):
                recordAction("Simulated: Open \(app.name)", tone: .success)

            case .openSetting(let setting):
                recordAction("Simulated: Open Setting \(setting.name)", tone: .success)

            case .openFile(let file):
                recordAction("Simulated: Open \(file.name)", tone: .success)

            case .runSystemAction(let action):
                recordAction("Simulated: \(action.title)", tone: .success)

            case .copyToClipboard(let text):
                recordAction("Simulated: Copied \"\(text)\"", tone: .success)

            case .openURL(let url):
                recordAction("Simulated: Open \(url.absoluteString)", tone: .success)
            }
        }
    }

    private func refreshFileResultsIfNeeded(now: ContinuousClock.Instant) {
        guard let session = state.launcher,
              case .fileSearch(let fileState) = session.mode,
              FileSearch.isSearchable(fileState.query) else { return }
        let items = DesignerPreviewFixtures.matchingFiles(for: fileState.query)
        let effects = state.handle(.fileResultsUpdated(query: fileState.query, items: items), now: now)
        process(effects, invocation: nil, now: now)
    }

    private func invocationForSubmit(_ event: VelaEvent) -> CommandInvocation? {
        guard case .submit = event, let session = state.launcher else { return nil }
        let catalog = CommandCatalog(custom: config.customCommands)
        switch session.mode {
        case .search:
            guard let view = state.launcherView,
                  case .search(let searchView) = view.content,
                  let selected = searchView.selected,
                  let row = searchView.sections.flatMap(\.rows).first(where: { $0.id == selected }),
                  case .command(let commandID, _) = row.kind,
                  let command = catalog[commandID] else { return nil }
            return CommandInvocation(title: command.title, argument: nil)

        case .argument(let argumentState):
            guard let command = catalog[argumentState.command] else { return nil }
            return CommandInvocation(title: command.title, argument: argumentState.text)

        case .fileSearch, .onboarding:
            return nil
        }
    }

    private func runSummary(_ operation: WindowOperation, invocation: CommandInvocation?) -> String {
        if let invocation {
            let title = invocation.title.hasSuffix("…")
                ? String(invocation.title.dropLast())
                : invocation.title
            if let argument = invocation.argument?.trimmingCharacters(in: .whitespacesAndNewlines),
               !argument.isEmpty {
                return "Simulated: \(title) \(argument)"
            }
            return "Simulated: \(title)"
        }
        switch operation {
        case .setFrame(_, let frame):
            let width = Int(frame.width.rounded())
            let height = Int(frame.height.rounded())
            let x = Int(frame.x.rounded())
            let y = Int(frame.y.rounded())
            return "Simulated: Set Frame \(width)×\(height) at (\(x), \(y))"
        case .toggleFullScreen:
            return "Simulated: Toggle Fullscreen"
        case .cycleAppWindow(_, let step):
            return step == .next ? "Simulated: Next App Window" : "Simulated: Previous App Window"
        case .minimizeDisplay:
            return "Simulated: Minimize Windows on This Display"
        case .desktopKey(let step):
            return step == .next ? "Simulated: Next Desktop" : "Simulated: Previous Desktop"
        }
    }

    private func recordAction(_ summary: String, tone: HUD.Tone) {
        let action = SimulatedPreviewAction(summary: summary, tone: tone)
        didRecordActionThisDispatch = true
        lastAction = action
        if let last = actionLog.last, last.summary == summary, last.tone == tone {
            actionLog[actionLog.count - 1] = action
            return
        }
        actionLog.append(action)
        if actionLog.count > Self.maxActionLogCount {
            actionLog.removeFirst(actionLog.count - Self.maxActionLogCount)
        }
    }
}
