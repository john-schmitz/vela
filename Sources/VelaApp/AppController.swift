import AppKit
import VelaCore
import VelaLauncherUI

struct ConfigEditResult {
    let error: ConfigApplyError?
    let warningNotice: String?

    static func failure(_ error: ConfigApplyError) -> ConfigEditResult {
        ConfigEditResult(error: error, warningNotice: nil)
    }

    static func success(warningNotice: String? = nil) -> ConfigEditResult {
        ConfigEditResult(error: nil, warningNotice: warningNotice)
    }
}

/// The single owner of `VelaState`. Every callback turns into an event, and every effect is
/// interpreted here, synchronously, on the main actor.
@MainActor
final class AppController: NSObject {
    private static let elementCacheLimit = 64
    private static let desktopActivationTimeout: Duration = .milliseconds(450)
    private static let appCatalogMaxAge: Duration = .seconds(60)
    private static let fileSearchDebounce: TimeInterval = 0.12

    private var state: VelaState
    private let clock = ContinuousClock()
    private let probes: FocusProbeService
    private let performer = WindowPerformer()
    private let store: ConfigStore
    private let hotkeys = CarbonHotkeys()
    private let hud = HUDController()
    private let fileSearch: FileSearchService
    private var currentRegistration: HotkeyRegistration?
    private var pendingActivation: pid_t?
    private var elements: [WindowKey: AXUIElement] = [:]
    private var elementOrder: [WindowKey] = []
    private var lastAppCatalogLoad: ContinuousClock.Instant?
    private var pendingFileSearch: DispatchWorkItem?
    private var activeFileQuery: String?
    private var captureTicket: UInt64 = 0
    private var capturePending = false
    private var catalogRefreshInFlight = false

    private lazy var panel: LauncherPanelController = LauncherPanelController(
        send: { [weak self] event in self?.send(event) },
        recheck: { [weak self] in
            guard let self else { return }
            self.send(.accessibilityRechecked(granted: self.probes.isTrusted))
        }
    )

    private lazy var settingsWindow: SettingsWindowController = SettingsWindowController(controller: self)

    private lazy var statusBar: StatusBarController = StatusBarController(controller: self)

    init(arguments: [String] = CommandLine.arguments) {
        let options = LaunchOptions.parse(arguments)
        let configStore = ConfigStore(fileURL: options.configFile)
        store = configStore
        probes = FocusProbeService(previewMode: options.uiTestPreview)
        fileSearch = FileSearchService(requestFolderAccess: !options.uiTestPreview)
        let existing = configStore.loadOrCreateDefault()
        state = VelaState(load: existing.load)
        super.init()

        reloadApplications()
        hotkeys.install { [weak self] in self?.hotkeyPressed() }
        if !options.uiTestPreview {
            registerStartupHotkey()
        }
        if let warningHUD = existing.load.startupHUD {
            hud.show(warningHUD)
        }
        _ = statusBar
        refreshSettings()
        warmLauncherPanel(preview: options.uiTestPreview)

        if existing.created && !probes.isTrusted && !options.uiTestPreview {
            hotkeyPressed()
        } else if options.uiTestPreview, let rawID = options.uiTestArgument {
            seedPreviewArgument(rawID)
        } else if options.uiTestPreview, let query = options.uiTestFile {
            seedPreviewFileSearch(query)
        }
    }

    // MARK: - External input

    func hotkeyPressed() {
        if panel.isVisible && !panel.isKeyWindow {
            panel.bringToFront()
            return
        }
        scheduleApplicationRefreshIfStale()
        let opening = state.launcher == nil
        send(.hotkeyPressed(probes.probeForSummon().probe))
        if opening, state.launcher?.targetAbsence == .pendingCapture {
            scheduleTargetCapture()
        }
    }

    func open(_ url: URL) {
        if case .success(.launcher(_)) = DeeplinkParser.parse(url) {
            scheduleApplicationRefreshIfStale()
        }
        send(.urlOpened(url, probe: capture(probes.probeForURL())))
    }

    func send(_ event: VelaEvent) {
        if case .submit = event {
            flushTargetCapture()
        }
        dispatch(event)
    }

    func shutdown() {
        if let currentRegistration {
            hotkeys.unregister(currentRegistration)
            self.currentRegistration = nil
        }
        hotkeys.uninstall()
    }

    // MARK: - Dispatch loop

    private func capture(_ result: ProbeResult) -> FocusProbe {
        if let captured = result.captured {
            let key = captured.snapshot.window
            if elements.updateValue(captured.element, forKey: key) == nil {
                elementOrder.append(key)
                if elementOrder.count > Self.elementCacheLimit {
                    let evicted = elementOrder.removeFirst()
                    elements.removeValue(forKey: evicted)
                }
            }
        }
        return result.probe
    }

    private func dispatch(_ event: VelaEvent, refresh: Bool = true) {
        var queue: [VelaEvent] = [event]
        while !queue.isEmpty {
            let next = queue.removeFirst()
            let effects = state.handle(next, now: clock.now)
            var followUps: [VelaEvent] = []
            for effect in effects {
                perform(effect, followUps: &followUps)
            }
            queue.append(contentsOf: followUps)
        }
        syncFileSearch()
        if refresh {
            refreshSettings()
        }
    }

    private func reloadApplications() {
        let apps = AppCatalog.load()
        lastAppCatalogLoad = clock.now
        LauncherIconCache.prefetch(apps.map(\.path))
        dispatch(.applicationsUpdated(apps), refresh: false)
        dispatch(.settingsPanesUpdated(SettingsCatalog.load()), refresh: false)
    }

    /// Starts a catalog reload if the in-memory one is stale. Never blocks the hotkey.
    private func scheduleApplicationRefreshIfStale() {
        if let lastAppCatalogLoad, lastAppCatalogLoad.duration(to: clock.now) < Self.appCatalogMaxAge {
            return
        }
        guard !catalogRefreshInFlight else { return }
        catalogRefreshInFlight = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let apps = AppCatalog.load()
            let settings = SettingsCatalog.load()
            let paths = apps.map(\.path)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.catalogRefreshInFlight = false
                    self.lastAppCatalogLoad = self.clock.now
                    LauncherIconCache.prefetch(paths)
                    self.dispatch(.applicationsUpdated(apps), refresh: false)
                    self.dispatch(.settingsPanesUpdated(settings), refresh: false)
                }
            }
        }
    }

    private func scheduleTargetCapture() {
        captureTicket += 1
        capturePending = true
        let ticket = captureTicket
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.capturePending, self.captureTicket == ticket else { return }
                self.flushTargetCapture()
            }
        }
    }

    private func flushTargetCapture() {
        guard capturePending else { return }
        capturePending = false
        dispatch(.targetCaptured(capture(probes.probeForHotkey())))
    }

    private func warmLauncherPanel(preview: Bool) {
        let display = DisplayID(CGMainDisplayID())
        let view = LauncherView(
            display: display,
            content: .search(
                SearchView(
                    query: "",
                    sections: [],
                    selected: nil,
                    emptyMessage: nil,
                    emptyHint: nil,
                    placeholder: "Search apps, files, and commands",
                    hints: []
                )
            )
        )
        panel.prepare(view, warningCount: state.configWarnings.count, design: state.config.design)
        let showingOnboarding = state.launcher != nil
        if !preview && !showingOnboarding {
            panel.warmBackdrop()
        }
    }

    private func syncFileSearch() {
        guard let session = state.launcher, case .fileSearch(let search) = session.mode else {
            pendingFileSearch?.cancel()
            pendingFileSearch = nil
            activeFileQuery = nil
            fileSearch.cancel()
            return
        }
        let query = search.query
        guard activeFileQuery != query else { return }
        activeFileQuery = query
        pendingFileSearch?.cancel()
        pendingFileSearch = nil
        fileSearch.cancel()
        guard FileSearch.isSearchable(query) else { return }
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.startFileSearch(for: query)
            }
        }
        pendingFileSearch = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.fileSearchDebounce, execute: work)
    }

    private func startFileSearch(for query: String) {
        guard activeFileQuery == query else { return }
        fileSearch.search(query: query) { [weak self] items in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.send(.fileResultsUpdated(query: query, items: items))
                }
            }
        }
    }

    private func perform(_ effect: Effect, followUps: inout [VelaEvent]) {
        switch effect {
        case .presentLauncher(let view):
            pendingActivation = nil
            panel.present(
                view,
                warningCount: state.configWarnings.count,
                design: state.config.design
            )

        case .dismissLauncher(let refocus):
            capturePending = false
            panel.dismiss()
            // A non-activating summon never took activation, so waking the previous app flashes.
            if let refocus, NSApp.isActive {
                activate(pid: refocus)
            } else {
                pendingActivation = nil
            }

        case .run(let operation, let id, let refocus):
            if case .desktopKey(let step) = operation {
                if let refocus {
                    activate(pid: refocus)
                }
                if let pendingPID = pendingActivation,
                   NSWorkspace.shared.frontmostApplication?.processIdentifier != pendingPID {
                    pendingActivation = nil
                    scheduleDesktopKeyAfterActivation(
                        step: step,
                        id: id,
                        pid: pendingPID,
                        deadline: clock.now.advanced(by: Self.desktopActivationTimeout)
                    )
                } else {
                    pendingActivation = nil
                    let outcome = performer.perform(operation, elements: elements)
                    followUps.append(.operationFinished(OperationResult(id: id, outcome: outcome)))
                }
                return
            }
            pendingActivation = nil
            let outcome = performer.perform(operation, elements: elements)
            if let refocus, shouldActivate(refocus) {
                activate(pid: refocus)
            }
            pendingActivation = nil
            followUps.append(.operationFinished(OperationResult(id: id, outcome: outcome)))

        case .showHUD(let spec):
            hud.show(spec)

        case .openAccessibilitySettings:
            probes.openAccessibilitySettings()

        case .openApplication(let item):
            openPath(item.path, failure: "Couldn't open \(item.name).")

        case .openSetting(let item):
            let opened = URL(string: "x-apple.systempreferences:\(item.id)")
                .map { NSWorkspace.shared.open($0) } ?? false
            if !opened {
                restorePreviousAppFocus()
                hud.show(HUD(text: "Couldn't open \(item.name) in System Settings.", tone: .error, display: nil))
            }

        case .openFile(let item):
            openPath(item.path, failure: "Couldn't open \(item.name).")

        case .runSystemAction(let action):
            if action.requiresConfirmation {
                confirmSystemAction(action)
            } else {
                startSystemAction(action)
            }

        case .copyToClipboard(let text):
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            _ = pasteboard.setString(text, forType: .string)

        case .openURL(let url):
            if !NSWorkspace.shared.open(url) {
                restorePreviousAppFocus()
                hud.show(HUD(text: "Couldn't open the web search.", tone: .error, display: nil))
            }
        }
    }

    private func openPath(_ path: String, failure: String) {
        if !NSWorkspace.shared.open(URL(fileURLWithPath: path)) {
            restorePreviousAppFocus()
            hud.show(HUD(text: failure, tone: .error, display: nil))
        }
    }

    private func confirmSystemAction(_ action: SystemAction) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "\(action.title) This Mac?"
        alert.informativeText = "All apps will close and any unsaved changes may be lost."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: action.title)
        guard alert.runModal() == .alertSecondButtonReturn else {
            restorePreviousAppFocus()
            return
        }
        startSystemAction(action)
    }

    private func startSystemAction(_ action: SystemAction) {
        SystemActionRunner.run(action) { [weak self] outcome in
            MainActor.assumeIsolated {
                self?.finishSystemAction(outcome, action: action)
            }
        }
    }

    private func finishSystemAction(_ outcome: SystemActionRunOutcome, action: SystemAction) {
        guard case .failed(let permissionDenied, _) = outcome else { return }
        restorePreviousAppFocus()
        let failure = "Couldn't \(action.title.lowercased()) this Mac."
        let text = permissionDenied
            ? "\(failure) Allow Vela to control System Events in System Settings › Privacy & Security › Automation."
            : failure
        hud.show(HUD(text: text, tone: .error, display: nil))
    }

    private func restorePreviousAppFocus() {
        if !probes.activateLastExternalApp() {
            NSApp.hide(nil)
        }
    }

    private func shouldActivate(_ pid: pid_t) -> Bool {
        if NSApp.isActive { return true }
        return NSWorkspace.shared.frontmostApplication?.processIdentifier != pid
    }

    private func activate(pid: pid_t) {
        guard pid > 0, pid != ProcessInfo.processInfo.processIdentifier,
              let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else {
            pendingActivation = nil
            return
        }
        _ = app.activate(options: [.activateAllWindows])
        pendingActivation = pid
    }

    /// Activation requests settle on a later run-loop turn. Desktop shortcuts wait briefly for the
    /// target app to become frontmost so restoring focus cannot undo the Space switch.
    private func scheduleDesktopKeyAfterActivation(
        step: Step,
        id: OperationID,
        pid: pid_t,
        deadline: ContinuousClock.Instant
    ) {
        let isReady = NSWorkspace.shared.frontmostApplication?.processIdentifier == pid || clock.now >= deadline
        if isReady {
            let outcome = performer.perform(.desktopKey(step), elements: elements)
            dispatch(.operationFinished(OperationResult(id: id, outcome: outcome)))
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in
            MainActor.assumeIsolated {
                self?.scheduleDesktopKeyAfterActivation(step: step, id: id, pid: pid, deadline: deadline)
            }
        }
    }

    // MARK: - Hotkey and config transactions

    private func registerStartupHotkey() {
        let preset = state.config.hotkey
        if let registration = hotkeys.register(preset) {
            currentRegistration = registration
            dispatch(.hotkeyRegistered(preset))
        } else {
            let message = ConfigApplyError.hotkeyUnavailable(preset, "").message
            dispatch(.hotkeyRegistrationFailed(preset, message: message))
        }
    }

    /// Validates, registers a replacement hotkey while the old one is still live, writes the file
    /// atomically, then commits registration and config. Any failure leaves everything unchanged.
    @discardableResult
    func applyConfigEdit(_ edit: ConfigEdit) -> ConfigEditResult {
        let candidate: Config
        switch ConfigEditing.apply(edit, to: state.config) {
        case .failure(let warnings):
            return .failure(.validation(warnings))
        case .success(let updated):
            candidate = updated
        }

        let hotkeyChange = attemptHotkeyChange(to: candidate)
        if let error = hotkeyChange.error {
            return .failure(error)
        }

        let droppedWarnings = !state.configWarnings.isEmpty
        if droppedWarnings, let backupError = store.backupBeforeSanitizedWrite() {
            if let registration = hotkeyChange.registration {
                hotkeys.unregister(registration)
            }
            return .failure(backupError)
        }

        if let writeError = store.write(candidate) {
            if let registration = hotkeyChange.registration {
                hotkeys.unregister(registration)
            }
            return .failure(writeError)
        }

        commitConfig(candidate, warnings: [], announce: .saved, registration: hotkeyChange.registration)

        var notes: [String] = []
        if droppedWarnings {
            notes.append("Entries skipped earlier were dropped; the original file is saved as \(store.backupURL.lastPathComponent).")
        }
        if state.activeHotkey != candidate.hotkey {
            notes.append("Shortcut \(candidate.hotkey.displayName) is still unavailable; pick another in Settings.")
        }
        return .success(warningNotice: notes.isEmpty ? nil : "Config saved. " + notes.joined(separator: " "))
    }

    /// Reads and validates the file from disk. Never writes it. Failure keeps the active config
    /// and hotkey in place and reports through `.configRejected`.
    @discardableResult
    func reloadConfigFromDisk() -> ConfigApplyError? {
        let decoded: ConfigDecodeResult
        if let data = store.read() {
            decoded = ConfigCodec.decode(data)
        } else {
            decoded = ConfigDecodeResult(
                config: nil,
                warnings: [ConfigWarning(path: "", message: "Couldn't read \(store.fileURL.lastPathComponent).")]
            )
        }

        guard let candidate = decoded.config else {
            let error = ConfigApplyError.validation(decoded.warnings)
            dispatch(.configRejected(error.message))
            return error
        }

        let hotkeyChange = attemptHotkeyChange(to: candidate)
        if let error = hotkeyChange.error {
            dispatch(.configRejected(error.message))
            return error
        }
        commitConfig(candidate, warnings: decoded.warnings, announce: .reloaded, registration: hotkeyChange.registration)
        return nil
    }

    /// Registers a candidate chord alongside the current one without committing it. Failure to
    /// register is fatal only when the candidate asks for a different chord than the stored config;
    /// an already-stored chord that is still unavailable must not block unrelated edits or reloads.
    private func attemptHotkeyChange(
        to candidate: Config
    ) -> (registration: HotkeyRegistration?, error: ConfigApplyError?) {
        guard candidate.hotkey != state.activeHotkey else { return (nil, nil) }
        if let registration = hotkeys.register(candidate.hotkey) {
            return (registration, nil)
        }
        guard candidate.hotkey != state.config.hotkey else { return (nil, nil) }
        return (nil, .hotkeyUnavailable(candidate.hotkey, ""))
    }

    /// Publishes config and active hotkey together before the old registration is removed, so no
    /// observer sees the new config paired with the old shortcut.
    private func commitConfig(
        _ candidate: Config,
        warnings: [ConfigWarning],
        announce: ConfigAnnouncement,
        registration: HotkeyRegistration?
    ) {
        let previous = currentRegistration
        if let registration {
            currentRegistration = registration
        }
        dispatch(.configReplaced(candidate, warnings: warnings, announce: announce), refresh: false)
        if registration != nil {
            dispatch(.hotkeyRegistered(candidate.hotkey), refresh: false)
            if let previous {
                hotkeys.unregister(previous)
            }
        }
        refreshSettings()
    }

    // MARK: - Settings, menu bar, and shell actions

    var settingsSnapshot: SettingsSnapshot {
        SettingsSnapshot(
            config: state.config,
            activeHotkey: state.activeHotkey,
            warnings: state.configWarnings,
            accessibilityTrusted: probes.isTrusted,
            configPath: store.displayPath
        )
    }

    func statusMenuState() -> StatusMenuState {
        StatusMenuState(activeHotkey: state.activeHotkey, accessibilityTrusted: probes.isTrusted)
    }

    private func refreshSettings() {
        settingsWindow.sync(settingsSnapshot)
    }

    func showSettings() {
        refreshSettings()
        settingsWindow.show()
    }

    /// Settings is the only regular Vela window. Closing it must not leave the accessory app active
    /// with nothing on screen, or the next hotkey would have no external target to capture.
    func settingsWindowWillClose() {
        if state.launcher != nil {
            panel.bringToFront()
            return
        }
        if !probes.activateLastExternalApp() {
            NSApp.hide(nil)
        }
    }

    func openAccessibilitySettings() {
        probes.openAccessibilitySettings()
    }

    func revealConfigFile() {
        store.reveal()
    }

    func recheckAccessibilityFromSettings() -> Bool {
        let trusted = probes.isTrusted
        refreshSettings()
        return trusted
    }

    @objc func showSettingsFromMenu(_ sender: Any?) {
        showSettings()
    }

    @objc func reloadConfigFromMenu(_ sender: Any?) {
        let error = reloadConfigFromDisk()
        settingsWindow.showReloadResult(error)
    }

    @objc func revealConfigFromMenu(_ sender: Any?) {
        revealConfigFile()
    }

    @objc func openAccessibilityFromMenu(_ sender: Any?) {
        openAccessibilitySettings()
    }

    @objc func quitFromMenu(_ sender: Any?) {
        NSApp.terminate(nil)
    }

    // MARK: - Development preview

    /// `--ui-test --ui-test-argument <id>`: drives the reducer with the same events a user would
    /// produce so the panel opens straight in argument mode for layout checks.
    private func seedPreviewArgument(_ rawID: String) {
        guard let id = CommandID(rawID),
              let command = state.catalog[id],
              command.takesArgument else { return }
        send(.hotkeyPressed(capture(probes.probeForHotkey())))
        send(.highlight(.command(id)))
        send(.submit)
    }

    /// `--ui-test --ui-test-file <query>`: drives the reducer through the action row into
    /// file-search mode for layout checks.
    private func seedPreviewFileSearch(_ query: String) {
        guard FileSearch.isSearchable(query) else { return }
        send(.hotkeyPressed(capture(probes.probeForHotkey())))
        send(.queryChanged(query))
        send(.highlight(.fileSearch))
        send(.submit)
    }
}
