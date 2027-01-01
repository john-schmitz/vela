import CoreGraphics
import Foundation

public enum ConfigAnnouncement: Equatable, Sendable {
    case silent
    case saved
    case reloaded
}

public enum VelaEvent: Equatable, Sendable {
    case hotkeyPressed(FocusProbe)
    /// Focused-window read that was deferred so the panel could paint first.
    case targetCaptured(FocusProbe)
    case urlOpened(URL, probe: FocusProbe)
    case queryChanged(String)
    case argumentChanged(String)
    case highlight(ResultID)
    case moveSelection(SelectionMove)
    case submit
    case escape
    case launcherLostFocus
    case accessibilityRechecked(granted: Bool)
    case operationFinished(OperationResult)
    case configReplaced(Config, warnings: [ConfigWarning], announce: ConfigAnnouncement)
    case configRejected(String)
    case hotkeyRegistered(HotkeyPreset)
    case hotkeyRegistrationFailed(HotkeyPreset, message: String)
    case applicationsUpdated([ApplicationItem])
    case settingsPanesUpdated([SystemSettingItem])
    case fileResultsUpdated(query: String, items: [FileItem])
}

public enum Effect: Equatable, Sendable {
    case presentLauncher(LauncherView)
    case dismissLauncher(refocus: pid_t?)
    case run(WindowOperation, id: OperationID, refocus: pid_t?)
    case showHUD(HUD)
    case openAccessibilitySettings
    case openApplication(ApplicationItem)
    case openSetting(SystemSettingItem)
    case openFile(FileItem)
    case runSystemAction(SystemAction)
    case copyToClipboard(String)
    case openURL(URL)
}

public struct VelaState: Sendable {
    public private(set) var config: Config
    public private(set) var catalog: CommandCatalog
    public private(set) var activeHotkey: HotkeyPreset?
    public private(set) var launcher: LauncherSession?
    public private(set) var history: FrameHistory
    public private(set) var repeatState: RepeatSequence?
    public private(set) var recents: [CommandID]
    public private(set) var configWarnings: [ConfigWarning]

    private var pending: PendingOperation?
    private var nextOperationID: UInt64
    private var sessionLayout: DisplayLayout
    private var sessionPointer: CGPoint
    private var applications: [ApplicationItem]
    private var settingsPanes: [SystemSettingItem]

    public init(load: ConfigLoad = ConfigLoad(config: .default, warnings: [])) {
        config = load.config
        catalog = CommandCatalog(custom: load.config.customCommands)
        activeHotkey = nil
        launcher = nil
        history = FrameHistory()
        repeatState = nil
        recents = []
        configWarnings = load.warnings
        pending = nil
        nextOperationID = 1
        sessionLayout = DisplayLayout([])
        sessionPointer = .zero
        applications = []
        settingsPanes = []
    }

    public var launcherView: LauncherView? {
        guard let session = launcher else { return nil }
        return view(for: session)
    }

    public mutating func handle(_ event: VelaEvent, now: ContinuousClock.Instant) -> [Effect] {
        switch event {
        case .hotkeyPressed(let probe):
            return handleHotkey(probe)
        case .targetCaptured(let probe):
            return handleTargetCaptured(probe)
        case .urlOpened(let url, let probe):
            return handleURL(url, probe: probe, now: now)
        case .queryChanged(let query):
            return handleQueryChanged(query)
        case .argumentChanged(let text):
            return handleArgumentChanged(text)
        case .highlight(let id):
            return handleHighlight(id)
        case .moveSelection(let move):
            return handleMoveSelection(move)
        case .submit:
            return handleSubmit(now: now)
        case .escape:
            return handleEscape()
        case .launcherLostFocus:
            return handleLauncherLostFocus()
        case .accessibilityRechecked(let granted):
            return handleAccessibilityRechecked(granted)
        case .operationFinished(let result):
            return handleOperationFinished(result, now: now)
        case .configReplaced(let config, let warnings, let announce):
            return handleConfigReplaced(config, warnings: warnings, announce: announce)
        case .configRejected(let message):
            return [.showHUD(HUD(text: message, tone: .error, display: launcher?.display))]
        case .hotkeyRegistered(let preset):
            activeHotkey = preset
            return []
        case .hotkeyRegistrationFailed(_, let message):
            return [.showHUD(HUD(text: message, tone: .error, display: launcher?.display))]
        case .applicationsUpdated(let items):
            return handleApplicationsUpdated(items)
        case .settingsPanesUpdated(let items):
            return handleSettingsPanesUpdated(items)
        case .fileResultsUpdated(let query, let items):
            return handleFileResultsUpdated(query: query, items: items)
        }
    }

    // MARK: - Launcher construction and views

    private func makeSession(probe: FocusProbe, query: String?) -> LauncherSession {
        let layout = probe.displays
        let pointerDisplay = layout.display(at: probe.pointer)?.id ?? layout.displays.first?.id ?? DisplayID(0)
        if probe.accessibility == .denied {
            return LauncherSession(
                target: nil,
                targetAbsence: .accessibilityDenied,
                previousApp: probe.previousApp,
                display: pointerDisplay,
                mode: .onboarding(OnboardingState())
            )
        }
        let initialQuery = query ?? ""
        let initialSelection = SearchResults.firstRowID(
            catalog: catalog,
            recents: recents,
            query: initialQuery,
            applications: applications,
            settings: settingsPanes,
            disabledCommands: config.disabledCommands
        )
        switch probe.frontmost {
        case .window(let target):
            let display = layout.preferred(forWindow: target.frame, pointer: probe.pointer)?.id ?? pointerDisplay
            return LauncherSession(
                target: target,
                targetAbsence: nil,
                previousApp: probe.previousApp,
                display: display,
                mode: .search(SearchState(query: initialQuery, selected: initialSelection))
            )
        case .noWindow(let pid):
            return LauncherSession(
                target: nil,
                targetAbsence: .noWindow,
                previousApp: pid,
                display: pointerDisplay,
                mode: .search(SearchState(query: initialQuery, selected: initialSelection))
            )
        case .selfApp:
            return LauncherSession(
                target: nil,
                targetAbsence: .selfApp,
                previousApp: nil,
                display: pointerDisplay,
                mode: .search(SearchState(query: initialQuery, selected: initialSelection))
            )
        case .pending(let pid):
            return LauncherSession(
                target: nil,
                targetAbsence: .pendingCapture,
                previousApp: pid,
                display: pointerDisplay,
                mode: .search(SearchState(query: initialQuery, selected: initialSelection))
            )
        }
    }

    /// Fills in the focused window after the panel is already up. Query, selection, and mode stay.
    private mutating func handleTargetCaptured(_ probe: FocusProbe) -> [Effect] {
        guard let session = launcher else { return [] }
        if case .onboarding = session.mode { return [] }
        let updated = sessionApplyingCapture(probe, keeping: session)
        let displayChanged = updated.display != session.display
        launcher = updated
        sessionLayout = probe.displays
        sessionPointer = probe.pointer
        if displayChanged {
            return [.presentLauncher(view(for: updated))]
        }
        return []
    }

    private func sessionApplyingCapture(_ probe: FocusProbe, keeping session: LauncherSession) -> LauncherSession {
        let pointerDisplay = probe.displays.display(at: probe.pointer)?.id
            ?? probe.displays.displays.first?.id
            ?? session.display
        if probe.accessibility == .denied {
            return LauncherSession(
                target: nil,
                targetAbsence: .accessibilityDenied,
                previousApp: probe.previousApp,
                display: pointerDisplay,
                mode: session.mode
            )
        }
        switch probe.frontmost {
        case .window(let target):
            let display = probe.displays.preferred(forWindow: target.frame, pointer: probe.pointer)?.id ?? pointerDisplay
            return LauncherSession(
                target: target,
                targetAbsence: nil,
                previousApp: probe.previousApp ?? target.window.pid,
                display: display,
                mode: session.mode
            )
        case .noWindow(let pid):
            return LauncherSession(
                target: nil,
                targetAbsence: .noWindow,
                previousApp: pid,
                display: pointerDisplay,
                mode: session.mode
            )
        case .selfApp:
            return LauncherSession(
                target: nil,
                targetAbsence: .selfApp,
                previousApp: nil,
                display: pointerDisplay,
                mode: session.mode
            )
        case .pending:
            return session
        }
    }

    private func view(for session: LauncherSession) -> LauncherView {
        LauncherView(display: session.display, content: content(for: session))
    }

    private func content(for session: LauncherSession) -> LauncherView.Content {
        switch session.mode {
        case .onboarding(let state):
            return .onboarding(onboardingView(state))
        case .search(let state):
            return .search(searchView(state))
        case .fileSearch(let state):
            return .search(fileSearchView(state))
        case .argument(let state):
            guard let command = catalog[state.command], case .argument(let kind) = command.action else {
                return .search(searchView(SearchState(query: state.returnQuery, selected: .command(state.command))))
            }
            return .argument(
                ArgumentView(
                    command: state.command,
                    title: command.title,
                    prompt: kind.prompt,
                    placeholder: kind.placeholder,
                    text: state.text,
                    feedback: ArgumentParser.feedback(state.text, as: kind),
                    hints: ["↵ Apply", "esc Back"]
                )
            )
        }
    }

    private func searchView(_ state: SearchState) -> SearchView {
        let sections = sections(for: state.query)
        let rows = sections.flatMap(\.rows)
        let selected: ResultID?
        if let stored = state.selected, rows.contains(where: { $0.id == stored }) {
            selected = stored
        } else {
            selected = rows.first?.id
        }
        let emptyMessage = rows.isEmpty ? "No results for \"\(state.query)\"." : nil
        return SearchView(
            query: state.query,
            sections: sections,
            selected: selected,
            emptyMessage: emptyMessage,
            emptyHint: "Try \"safari\", \"left\", or \"2+2\".",
            placeholder: "Search apps, files, and commands",
            hints: ["↑↓ Navigate", "↵ Run", "esc Close"]
        )
    }

    private func fileSearchView(_ state: FileSearchState) -> SearchView {
        let trimmed = state.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let rows: [SearchRow]
        let emptyMessage: String?
        if !FileSearch.isSearchable(state.query) {
            rows = []
            emptyMessage = "Type at least 2 characters to search files."
        } else if case .loading = state.results {
            rows = []
            emptyMessage = "Searching files…"
        } else {
            rows = fileRows(for: state)
            emptyMessage = rows.isEmpty ? "No files for \"\(trimmed)\"." : nil
        }
        let sections = rows.isEmpty ? [] : [ResultSection(id: "files", title: nil, rows: rows)]
        let selected: ResultID?
        if let stored = state.selected, rows.contains(where: { $0.id == stored }) {
            selected = stored
        } else {
            selected = rows.first?.id
        }
        return SearchView(
            query: state.query,
            sections: sections,
            selected: selected,
            emptyMessage: emptyMessage,
            emptyHint: nil,
            placeholder: "Search files",
            hints: ["↑↓ Navigate", "↵ Open", "esc Back"]
        )
    }

    private func fileRows(for state: FileSearchState) -> [SearchRow] {
        guard FileSearch.isSearchable(state.query), case .loaded(let items) = state.results else {
            return []
        }
        return SearchResults.fileSearchRows(query: state.query, files: items)
    }

    private func sections(for query: String) -> [ResultSection] {
        SearchResults.sections(
            catalog: catalog,
            recents: recents,
            query: query,
            applications: applications,
            settings: settingsPanes,
            disabledCommands: config.disabledCommands
        )
    }

    private func rows(for query: String) -> [SearchRow] {
        sections(for: query).flatMap(\.rows)
    }

    private func onboardingView(_ state: OnboardingState) -> OnboardingView {
        let footnote: String?
        if state.recheckWhileDenied {
            footnote = "Accessibility is still off. Turn Vela on in System Settings, then click Recheck."
        } else if state.openedSettings {
            footnote = "Turn Vela on in System Settings, then click Recheck."
        } else {
            footnote = nil
        }
        return OnboardingView(
            title: "Let Vela move your windows",
            message: "Vela needs Accessibility access to move windows. Open System Settings › Privacy & Security › Accessibility and turn on Vela.",
            primaryButton: "Open System Settings",
            recheckButton: "Recheck",
            footnote: footnote,
            hints: ["↵ Open System Settings", "esc Close"]
        )
    }

    // MARK: - Events

    private mutating func handleHotkey(_ probe: FocusProbe) -> [Effect] {
        if let session = launcher {
            launcher = nil
            return [.dismissLauncher(refocus: session.previousApp)]
        }
        let session = makeSession(probe: probe, query: nil)
        launcher = session
        sessionLayout = probe.displays
        sessionPointer = probe.pointer
        return [.presentLauncher(view(for: session))]
    }

    private mutating func handleURL(_ url: URL, probe: FocusProbe, now: ContinuousClock.Instant) -> [Effect] {
        switch DeeplinkParser.parse(url) {
        case .failure(let error):
            let display = probe.displays.display(at: probe.pointer)?.id
            let hud = HUD(text: error.message, tone: .error, display: display)
            if probe.restoreFocusAfterURL, let refocus = probe.previousApp {
                return [.dismissLauncher(refocus: refocus), .showHUD(hud)]
            }
            return [.showHUD(hud)]

        case .success(.launcher(let query)):
            if let session = launcher {
                return [.presentLauncher(view(for: session))]
            }
            let session = makeSession(probe: probe, query: query)
            launcher = session
            sessionLayout = probe.displays
            sessionPointer = probe.pointer
            return [.presentLauncher(view(for: session))]

        case .success(.run(let command, let argument)):
            let target: TargetSnapshot?
            let absence: TargetAbsence?
            if probe.accessibility == .granted, case .window(let windowTarget) = probe.frontmost {
                target = windowTarget
                absence = nil
            } else if let sessionTarget = launcher?.target {
                target = sessionTarget
                absence = nil
            } else {
                target = nil
                if probe.accessibility == .denied {
                    absence = .accessibilityDenied
                } else if case .selfApp = probe.frontmost {
                    absence = .selfApp
                } else {
                    absence = .noWindow
                }
            }
            let deeplinkRefocus = launcher == nil && probe.restoreFocusAfterURL ? probe.previousApp : nil
            return invoke(
                commandID: command,
                rawArgument: argument,
                target: target,
                absence: absence,
                origin: .deeplink,
                session: launcher,
                layout: probe.displays,
                pointer: probe.pointer,
                now: now,
                deeplinkRefocus: deeplinkRefocus
            )
        }
    }

    private mutating func handleQueryChanged(_ query: String) -> [Effect] {
        guard var session = launcher else { return [] }
        switch session.mode {
        case .search(var state):
            state.query = query
            state.selected = nil
            session.mode = .search(state)
            launcher = session
            let presented = view(for: session)
            if case .search(let search) = presented.content, case .search(var stored) = session.mode {
                stored.selected = search.selected
                session.mode = .search(stored)
                launcher = session
            }
            return [.presentLauncher(presented)]
        case .fileSearch(var state):
            guard query != state.query else { return [] }
            state.query = query
            state.selected = nil
            state.results = FileSearch.isSearchable(query) ? .loading : .loaded([])
            session.mode = .fileSearch(state)
        case .onboarding, .argument:
            return []
        }
        launcher = session
        return [.presentLauncher(view(for: session))]
    }

    private mutating func handleApplicationsUpdated(_ items: [ApplicationItem]) -> [Effect] {
        guard items != applications else { return [] }
        let previous = applications
        applications = items
        guard var session = launcher, case .search(var state) = session.mode else { return [] }
        let oldRows = SearchResults.flatRows(
            catalog: catalog,
            recents: recents,
            query: state.query,
            applications: previous,
            settings: settingsPanes,
            disabledCommands: config.disabledCommands
        )
        let newRows = SearchResults.flatRows(
            catalog: catalog,
            recents: recents,
            query: state.query,
            applications: applications,
            settings: settingsPanes,
            disabledCommands: config.disabledCommands
        )
        guard newRows != oldRows else { return [] }
        state.selected = Self.updatedSelection(current: state.selected, oldRows: oldRows, newRows: newRows)
        session.mode = .search(state)
        launcher = session
        return [.presentLauncher(view(for: session))]
    }

    private mutating func handleSettingsPanesUpdated(_ items: [SystemSettingItem]) -> [Effect] {
        guard items != settingsPanes else { return [] }
        let previous = settingsPanes
        settingsPanes = items
        guard var session = launcher, case .search(var state) = session.mode else { return [] }
        let oldRows = SearchResults.flatRows(
            catalog: catalog,
            recents: recents,
            query: state.query,
            applications: applications,
            settings: previous,
            disabledCommands: config.disabledCommands
        )
        let newRows = SearchResults.flatRows(
            catalog: catalog,
            recents: recents,
            query: state.query,
            applications: applications,
            settings: settingsPanes,
            disabledCommands: config.disabledCommands
        )
        guard newRows != oldRows else { return [] }
        state.selected = Self.updatedSelection(current: state.selected, oldRows: oldRows, newRows: newRows)
        session.mode = .search(state)
        launcher = session
        return [.presentLauncher(view(for: session))]
    }

    private mutating func handleFileResultsUpdated(query: String, items: [FileItem]) -> [Effect] {
        guard var session = launcher,
              case .fileSearch(var state) = session.mode,
              state.query == query,
              state.results != .loaded(items) else {
            return []
        }
        let oldRows = fileRows(for: state)
        state.results = .loaded(items)
        let newRows = fileRows(for: state)
        state.selected = Self.updatedSelection(current: state.selected, oldRows: oldRows, newRows: newRows)
        session.mode = .fileSearch(state)
        launcher = session
        return [.presentLauncher(view(for: session))]
    }

    private static func updatedSelection(
        current: ResultID?,
        oldRows: [SearchRow],
        newRows: [SearchRow]
    ) -> ResultID? {
        if current == nil || current == oldRows.first?.id {
            return newRows.first?.id
        }
        if let current, newRows.contains(where: { $0.id == current }) {
            return current
        }
        return newRows.first?.id
    }

    private mutating func handleArgumentChanged(_ text: String) -> [Effect] {
        guard var session = launcher, case .argument(var state) = session.mode else { return [] }
        state.text = text
        session.mode = .argument(state)
        launcher = session
        return [.presentLauncher(view(for: session))]
    }

    private mutating func handleHighlight(_ id: ResultID) -> [Effect] {
        guard var session = launcher else { return [] }
        switch session.mode {
        case .search(var state):
            let rows = rows(for: state.query)
            guard rows.contains(where: { $0.id == id }) else { return [] }
            state.selected = id
            session.mode = .search(state)
        case .fileSearch(var state):
            let rows = fileRows(for: state)
            guard rows.contains(where: { $0.id == id }) else { return [] }
            state.selected = id
            session.mode = .fileSearch(state)
        case .onboarding, .argument:
            return []
        }
        launcher = session
        return [.presentLauncher(view(for: session))]
    }

    private mutating func handleMoveSelection(_ move: SelectionMove) -> [Effect] {
        guard var session = launcher else { return [] }
        switch session.mode {
        case .search(var state):
            let rows = rows(for: state.query)
            guard let next = Self.movedSelection(move, current: state.selected, rows: rows) else { return [] }
            state.selected = next
            session.mode = .search(state)
        case .fileSearch(var state):
            let rows = fileRows(for: state)
            guard let next = Self.movedSelection(move, current: state.selected, rows: rows) else { return [] }
            state.selected = next
            session.mode = .fileSearch(state)
        case .onboarding, .argument:
            return []
        }
        launcher = session
        return [.presentLauncher(view(for: session))]
    }

    private static func movedSelection(_ move: SelectionMove, current: ResultID?, rows: [SearchRow]) -> ResultID? {
        guard !rows.isEmpty else { return nil }
        let currentIndex = current.flatMap { id in rows.firstIndex(where: { $0.id == id }) } ?? 0
        let count = rows.count
        let nextIndex: Int
        switch move {
        case .down:
            nextIndex = (currentIndex + 1) % count
        case .up:
            nextIndex = (currentIndex - 1 + count) % count
        }
        return rows[nextIndex].id
    }

    private mutating func handleSubmit(now: ContinuousClock.Instant) -> [Effect] {
        guard let session = launcher else { return [] }
        switch session.mode {
        case .onboarding(var state):
            state.openedSettings = true
            var updated = session
            updated.mode = .onboarding(state)
            launcher = updated
            return [.openAccessibilitySettings, .presentLauncher(view(for: updated))]

        case .search(let state):
            let rows = rows(for: state.query)
            let selected: ResultID?
            if let stored = state.selected, rows.contains(where: { $0.id == stored }) {
                selected = stored
            } else {
                selected = rows.first?.id
            }
            guard let selected, let row = rows.first(where: { $0.id == selected }) else { return [] }
            switch row.kind {
            case .command(let commandID, _):
                guard let command = catalog[commandID] else { return [] }
                if command.takesArgument {
                    if command.requiresTarget, session.target == nil {
                        repeatState = nil
                        return earlyFailure(
                            message: absenceMessage(session.targetAbsence ?? .noWindow),
                            target: nil,
                            session: session,
                            origin: .launcher,
                            layout: sessionLayout,
                            pointer: sessionPointer
                        )
                    }
                    var updated = session
                    updated.mode = .argument(
                        ArgumentState(command: commandID, returnQuery: state.query, text: "")
                    )
                    launcher = updated
                    return [.presentLauncher(view(for: updated))]
                }
                return invoke(
                    commandID: commandID,
                    rawArgument: nil,
                    target: session.target,
                    absence: session.targetAbsence,
                    origin: .launcher,
                    session: session,
                    layout: sessionLayout,
                    pointer: sessionPointer,
                    now: now
                )

            case .application(let item):
                finishNonCommand()
                return [.dismissLauncher(refocus: nil), .openApplication(item)]

            case .setting(let item):
                finishNonCommand()
                return [.dismissLauncher(refocus: nil), .openSetting(item)]

            case .systemAction(let action):
                finishNonCommand()
                return [.dismissLauncher(refocus: nil), .runSystemAction(action)]

            case .file(let item):
                finishNonCommand()
                return [.dismissLauncher(refocus: nil), .openFile(item)]

            case .fileSearch(let query):
                let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                var updated = session
                updated.mode = .fileSearch(FileSearchState(
                    returnQuery: state.query,
                    query: trimmed,
                    selected: nil,
                    results: .loading
                ))
                launcher = updated
                return [.presentLauncher(view(for: updated))]

            case .calculator(_, let result):
                finishNonCommand()
                return [
                    .dismissLauncher(refocus: session.previousApp),
                    .copyToClipboard(result),
                    .showHUD(HUD(text: "Copied \(result)", tone: .success, display: session.display))
                ]

            case .webSearch(let query):
                finishNonCommand()
                guard let url = WebSearch.url(for: query) else {
                    return [
                        .dismissLauncher(refocus: session.previousApp),
                        .showHUD(HUD(text: "Couldn't open the web search.", tone: .error, display: session.display))
                    ]
                }
                return [.dismissLauncher(refocus: nil), .openURL(url)]
            }

        case .fileSearch(let state):
            let rows = fileRows(for: state)
            let selected: ResultID?
            if let stored = state.selected, rows.contains(where: { $0.id == stored }) {
                selected = stored
            } else {
                selected = rows.first?.id
            }
            guard let selected, let row = rows.first(where: { $0.id == selected }),
                  case .file(let item) = row.kind else { return [] }
            finishNonCommand()
            return [.dismissLauncher(refocus: nil), .openFile(item)]

        case .argument(let state):
            guard let command = catalog[state.command], case .argument(let kind) = command.action else {
                var updated = session
                updated.mode = .search(SearchState(query: state.returnQuery, selected: .command(state.command)))
                launcher = updated
                return [.presentLauncher(view(for: updated))]
            }
            if case .valid = ArgumentParser.feedback(state.text, as: kind) {
                return invoke(
                    commandID: state.command,
                    rawArgument: state.text,
                    target: session.target,
                    absence: session.targetAbsence,
                    origin: .launcher,
                    session: session,
                    layout: sessionLayout,
                    pointer: sessionPointer,
                    now: now
                )
            }
            return []
        }
    }

    private mutating func handleEscape() -> [Effect] {
        guard var session = launcher else { return [] }
        switch session.mode {
        case .onboarding, .search:
            launcher = nil
            return [.dismissLauncher(refocus: session.previousApp)]
        case .fileSearch(let state):
            session.mode = .search(SearchState(query: state.returnQuery, selected: .fileSearch))
            launcher = session
            return [.presentLauncher(view(for: session))]
        case .argument(let state):
            session.mode = .search(SearchState(query: state.returnQuery, selected: .command(state.command)))
            launcher = session
            return [.presentLauncher(view(for: session))]
        }
    }

    private mutating func finishNonCommand() {
        launcher = nil
        repeatState = nil
    }

    private mutating func handleLauncherLostFocus() -> [Effect] {
        guard let session = launcher else { return [] }
        switch session.mode {
        case .onboarding:
            return []
        case .search, .fileSearch, .argument:
            launcher = nil
            return [.dismissLauncher(refocus: nil)]
        }
    }

    private mutating func handleAccessibilityRechecked(_ granted: Bool) -> [Effect] {
        guard var session = launcher, case .onboarding(var state) = session.mode else { return [] }
        if granted {
            launcher = nil
            let hud: HUD
            if let active = activeHotkey {
                hud = HUD(
                    text: "Accessibility is on. Press \(active.displayName) to launch.",
                    tone: .success,
                    display: session.display
                )
            } else {
                hud = HUD(
                    text: "Accessibility is on. \(config.hotkey.displayName) isn't active. Pick another shortcut in Settings.",
                    tone: .info,
                    display: session.display
                )
            }
            return [.dismissLauncher(refocus: session.previousApp), .showHUD(hud)]
        }
        state.recheckWhileDenied = true
        session.mode = .onboarding(state)
        launcher = session
        return [.presentLauncher(view(for: session))]
    }

    private mutating func handleConfigReplaced(
        _ newConfig: Config,
        warnings: [ConfigWarning],
        announce: ConfigAnnouncement
    ) -> [Effect] {
        config = newConfig
        catalog = CommandCatalog(custom: newConfig.customCommands)
        configWarnings = warnings
        repeatState = nil

        var effects: [Effect] = []
        if let session = launcher {
            let normalized = normalizedSession(session)
            launcher = normalized
            effects.append(.presentLauncher(view(for: normalized)))
        }
        let display = launcher?.display
        switch announce {
        case .silent:
            break
        case .saved:
            effects.append(.showHUD(HUD(text: "Config saved.", tone: .success, display: display)))
        case .reloaded:
            let summary = ConfigLoad(config: config, warnings: warnings).summary
            effects.append(.showHUD(HUD(text: summary, tone: .info, display: display)))
        }
        return effects
    }

    private func normalizedSession(_ session: LauncherSession) -> LauncherSession {
        guard case .argument(let state) = session.mode else { return session }
        guard !config.disabledCommands.contains(state.command),
              let command = catalog[state.command],
              case .argument = command.action else {
            var updated = session
            updated.mode = .search(SearchState(query: state.returnQuery, selected: .command(state.command)))
            return updated
        }
        return session
    }

    private mutating func handleOperationFinished(_ result: OperationResult, now: ContinuousClock.Instant) -> [Effect] {
        guard let pending, pending.id == result.id else { return [] }
        self.pending = nil

        switch result.outcome {
        case .failed(let message):
            repeatState = nil
            return [.showHUD(HUD(text: message, tone: .error, display: pending.hudDisplay))]

        case .succeeded(let detail):
            let hud: HUD
            switch pending.commit {
            case .frame(let window, let old, let new, let historyAction, let repeatAfter):
                switch historyAction {
                case .pushOld:
                    history.push(old, for: window)
                case .pop:
                    _ = history.pop(for: window)
                case .none:
                    break
                }
                switch repeatAfter {
                case .half(let step):
                    repeatState = RepeatSequence(
                        command: pending.command,
                        window: window,
                        step: step,
                        target: new,
                        appliedAt: now
                    )
                case .clear:
                    repeatState = nil
                }
                let text = historyAction == .pop ? "Restored" : pending.title
                hud = HUD(text: text, tone: .success, display: pending.hudDisplay)

            case .sideEffect(let effect):
                repeatState = nil
                switch effect {
                case .minimize:
                    if case .minimized(let count) = detail {
                        if count > 0 {
                            hud = HUD(text: "Minimized \(count) windows", tone: .success, display: pending.hudDisplay)
                        } else {
                            hud = HUD(text: "No windows to minimize.", tone: .info, display: pending.hudDisplay)
                        }
                    } else {
                        hud = HUD(text: pending.title, tone: .success, display: pending.hudDisplay)
                    }
                case .fullScreen, .appWindow, .desktop:
                    hud = HUD(text: pending.title, tone: .success, display: pending.hudDisplay)
                }
            }
            if pending.origin == .launcher {
                recents.removeAll { $0 == pending.command }
                recents.insert(pending.command, at: 0)
                if recents.count > 5 {
                    recents.removeLast(recents.count - 5)
                }
            }
            return [.showHUD(hud)]
        }
    }

    // MARK: - Invocation

    private enum Planned {
        case success(WindowOperation, SuccessCommit)
        case failure(String)
        case notice(String)
    }

    private mutating func invoke(
        commandID: CommandID,
        rawArgument: String?,
        target: TargetSnapshot?,
        absence: TargetAbsence?,
        origin: InvocationOrigin,
        session: LauncherSession?,
        layout: DisplayLayout,
        pointer: CGPoint,
        now: ContinuousClock.Instant,
        deeplinkRefocus: pid_t? = nil
    ) -> [Effect] {
        let displayForHUD = hudDisplay(for: target, session: session, layout: layout, pointer: pointer)
        let continuation = repeatState
        repeatState = nil

        guard let command = catalog[commandID] else {
            return earlyFailure(
                message: "Unknown command '\(commandID.rawValue)'.",
                target: target,
                session: session,
                origin: origin,
                layout: layout,
                pointer: pointer,
                deeplinkRefocus: deeplinkRefocus
            )
        }

        var argumentValue: ArgumentValue?
        switch command.action {
        case .argument(let kind):
            let text = rawArgument ?? ""
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let requirement = kind == .size
                    ? "a size, for example 1920x1080"
                    : "a position, for example 100,100"
                let name = command.title.hasSuffix("…")
                    ? String(command.title.dropLast())
                    : command.title
                return earlyFailure(
                    message: "\(name) needs \(requirement).",
                    target: target,
                    session: session,
                    origin: origin,
                    layout: layout,
                    pointer: pointer,
                    deeplinkRefocus: deeplinkRefocus
                )
            }
            switch ArgumentParser.parse(text, as: kind) {
            case .success(let value):
                argumentValue = value
            case .failure(let error):
                return earlyFailure(
                    message: error.message,
                    target: target,
                    session: session,
                    origin: origin,
                    layout: layout,
                    pointer: pointer,
                    deeplinkRefocus: deeplinkRefocus
                )
            }
        default:
            if rawArgument != nil {
                return earlyFailure(
                    message: "\(command.title) doesn't take an argument.",
                    target: target,
                    session: session,
                    origin: origin,
                    layout: layout,
                    pointer: pointer,
                    deeplinkRefocus: deeplinkRefocus
                )
            }
        }

        if case .desktop(let step) = command.action {
            return emitSuccess(
                command: command,
                operation: .desktopKey(step),
                commit: .sideEffect(.desktop),
                hudDisplay: displayForHUD,
                target: target,
                origin: origin,
                session: session,
                deeplinkRefocus: deeplinkRefocus
            )
        }

        guard let target else {
            return earlyFailure(
                message: absenceMessage(absence ?? .noWindow),
                target: nil,
                session: session,
                origin: origin,
                layout: layout,
                pointer: pointer,
                deeplinkRefocus: deeplinkRefocus
            )
        }

        let planned = plan(
            command: command,
            target: target,
            argumentValue: argumentValue,
            continuation: continuation,
            layout: layout,
            pointer: pointer,
            now: now
        )

        switch planned {
        case .failure(let message):
            return earlyFailure(
                message: message,
                target: target,
                session: session,
                origin: origin,
                layout: layout,
                pointer: pointer,
                deeplinkRefocus: deeplinkRefocus
            )
        case .notice(let message):
            return noticeEarly(
                message: message,
                target: target,
                session: session,
                origin: origin,
                layout: layout,
                pointer: pointer,
                deeplinkRefocus: deeplinkRefocus
            )
        case .success(let operation, let commit):
            return emitSuccess(
                command: command,
                operation: operation,
                commit: commit,
                hudDisplay: displayForHUD,
                target: target,
                origin: origin,
                session: session,
                deeplinkRefocus: deeplinkRefocus
            )
        }
    }

    private func plan(
        command: Command,
        target: TargetSnapshot,
        argumentValue: ArgumentValue?,
        continuation: RepeatSequence?,
        layout: DisplayLayout,
        pointer: CGPoint,
        now: ContinuousClock.Instant
    ) -> Planned {
        switch command.action {
        case .argument:
            guard let rule = argumentValue?.rule else {
                return .failure("Invalid argument.")
            }
            return planFrame(rule: rule, command: command, target: target, layout: layout, pointer: pointer)

        case .frame(let rule):
            return planFrame(rule: rule, command: command, target: target, layout: layout, pointer: pointer)

        case .half(let half):
            guard let source = layout.preferred(forWindow: target.frame, pointer: pointer) else {
                return .failure("No display is available.")
            }
            let mode = config.halfRepeat
            let continued: Int? = mode == .snap
                ? nil
                : RepeatPolicy.continuedStep(
                    continuation,
                    command: command.id,
                    window: target.window,
                    frame: target.frame,
                    now: now
                )
            let frame: AXFrame
            let repeatAfter: RepeatAction
            switch mode {
            case .snap:
                frame = Geometry.half(half, fraction: 0.5, in: source.visible)
                repeatAfter = .clear
            case .cycle:
                let step = continued.map { ($0 + 1) % RepeatPolicy.cycleFractions.count } ?? 0
                frame = Geometry.half(half, fraction: RepeatPolicy.cycleFractions[step], in: source.visible)
                repeatAfter = .half(step: step)
            case .nextDisplay:
                let destination = continued != nil
                    ? (layout.neighbor(of: source.id, step: .next) ?? source)
                    : source
                let step = continued.map { $0 + 1 } ?? 0
                frame = Geometry.half(half, fraction: 0.5, in: destination.visible)
                repeatAfter = .half(step: step)
            }
            let historyAction: HistoryAction = frame.matches(target.frame, tolerance: Geometry.sameFrameTolerance)
                ? .none
                : .pushOld
            return .success(
                .setFrame(target.window, frame),
                .frame(window: target.window, old: target.frame, new: frame, history: historyAction, repeatAfter: repeatAfter)
            )

        case .restore:
            guard let restored = history.last(for: target.window) else {
                return .failure("Nothing to restore for this window.")
            }
            return .success(
                .setFrame(target.window, restored),
                .frame(window: target.window, old: target.frame, new: restored, history: .pop, repeatAfter: .clear)
            )

        case .toggleFullscreen:
            return .success(.toggleFullScreen(target.window), .sideEffect(.fullScreen))

        case .moveDisplay(let step):
            guard let source = layout.display(forWindow: target.frame)
                ?? layout.preferred(forWindow: target.frame, pointer: pointer) else {
                return .failure("No display is available.")
            }
            guard let destination = layout.neighbor(of: source.id, step: step) else {
                return .notice("Only one display is connected.")
            }
            let frame = Geometry.transfer(target.frame, source: source.visible, target: destination.visible)
            let historyAction: HistoryAction = frame.matches(target.frame, tolerance: Geometry.sameFrameTolerance)
                ? .none
                : .pushOld
            return .success(
                .setFrame(target.window, frame),
                .frame(window: target.window, old: target.frame, new: frame, history: historyAction, repeatAfter: .clear)
            )

        case .cycleAppWindow(let step):
            return .success(.cycleAppWindow(target.window, step: step), .sideEffect(.appWindow))

        case .minimizeDisplay:
            guard let display = layout.display(forWindow: target.frame)
                ?? layout.preferred(forWindow: target.frame, pointer: pointer) else {
                return .failure("No display is available.")
            }
            return .success(.minimizeDisplay(display.id), .sideEffect(.minimize))

        case .desktop(let step):
            return .success(.desktopKey(step), .sideEffect(.desktop))
        }
    }

    private func planFrame(
        rule: FrameRule,
        command: Command,
        target: TargetSnapshot,
        layout: DisplayLayout,
        pointer: CGPoint
    ) -> Planned {
        guard let display = layout.preferred(forWindow: target.frame, pointer: pointer) else {
            return .failure("No display is available.")
        }
        guard let frame = Geometry.resolve(rule, current: target.frame, visible: display.visible) else {
            return .failure("\(command.title) has no area on this display. Edit its frame in Settings.")
        }
        let historyAction: HistoryAction = frame.matches(target.frame, tolerance: Geometry.sameFrameTolerance)
            ? .none
            : .pushOld
        return .success(
            .setFrame(target.window, frame),
            .frame(window: target.window, old: target.frame, new: frame, history: historyAction, repeatAfter: .clear)
        )
    }

    private mutating func emitSuccess(
        command: Command,
        operation: WindowOperation,
        commit: SuccessCommit,
        hudDisplay: DisplayID?,
        target: TargetSnapshot?,
        origin: InvocationOrigin,
        session: LauncherSession?,
        deeplinkRefocus: pid_t? = nil
    ) -> [Effect] {
        let launcherWasOpen = session != nil
        if launcherWasOpen { launcher = nil }
        let id = OperationID(nextOperationID)
        nextOperationID += 1
        pending = PendingOperation(
            id: id,
            command: command.id,
            title: command.title,
            origin: origin,
            hudDisplay: hudDisplay,
            commit: commit
        )
        if case .desktop = command.action {
            if launcherWasOpen {
                return [
                    .dismissLauncher(refocus: target?.window.pid ?? session?.previousApp),
                    .run(operation, id: id, refocus: nil)
                ]
            }
            if let deeplinkRefocus {
                return [
                    .dismissLauncher(refocus: deeplinkRefocus),
                    .run(operation, id: id, refocus: nil)
                ]
            }
            return [.run(operation, id: id, refocus: nil)]
        }
        if launcherWasOpen {
            return [
                .dismissLauncher(refocus: nil),
                .run(operation, id: id, refocus: target?.window.pid)
            ]
        }
        return [.run(operation, id: id, refocus: deeplinkRefocus)]
    }

    private mutating func earlyFailure(
        message: String,
        target: TargetSnapshot?,
        session: LauncherSession?,
        origin: InvocationOrigin,
        layout: DisplayLayout,
        pointer: CGPoint,
        deeplinkRefocus: pid_t? = nil
    ) -> [Effect] {
        let display = hudDisplay(for: target, session: session, layout: layout, pointer: pointer)
        let hud = HUD(text: message, tone: .error, display: display)
        switch origin {
        case .launcher:
            launcher = nil
            return [.dismissLauncher(refocus: session?.previousApp), .showHUD(hud)]
        case .deeplink:
            if let deeplinkRefocus {
                return [.dismissLauncher(refocus: deeplinkRefocus), .showHUD(hud)]
            }
            return [.showHUD(hud)]
        }
    }

    private mutating func noticeEarly(
        message: String,
        target: TargetSnapshot,
        session: LauncherSession?,
        origin: InvocationOrigin,
        layout: DisplayLayout,
        pointer: CGPoint,
        deeplinkRefocus: pid_t? = nil
    ) -> [Effect] {
        let display = hudDisplay(for: target, session: session, layout: layout, pointer: pointer)
        let hud = HUD(text: message, tone: .info, display: display)
        switch origin {
        case .launcher:
            launcher = nil
            return [.dismissLauncher(refocus: session?.previousApp ?? target.window.pid), .showHUD(hud)]
        case .deeplink:
            if let deeplinkRefocus {
                return [.dismissLauncher(refocus: deeplinkRefocus), .showHUD(hud)]
            }
            return [.showHUD(hud)]
        }
    }

    private func hudDisplay(
        for target: TargetSnapshot?,
        session: LauncherSession?,
        layout: DisplayLayout,
        pointer: CGPoint
    ) -> DisplayID? {
        if let target, let display = layout.preferred(forWindow: target.frame, pointer: pointer) {
            return display.id
        }
        if let session { return session.display }
        if let display = layout.display(at: pointer) { return display.id }
        return nil
    }

    private func absenceMessage(_ absence: TargetAbsence) -> String {
        switch absence {
        case .accessibilityDenied:
            return "Accessibility permission is required. Open System Settings › Privacy & Security › Accessibility and turn on Vela."
        case .noWindow:
            return "No focused window."
        case .selfApp:
            return "Vela can't use its own window. Focus another app's window, then press the hotkey."
        case .pendingCapture:
            return "Still reading the focused window."
        }
    }
}
