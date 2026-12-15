import AppKit
import VelaCore

struct LaunchOptions: Equatable {
    var uiTestPreview = false
    var uiTestArgument: String?

    static func parse(_ arguments: [String]) -> LaunchOptions {
        var options = LaunchOptions()
        let args = Array(arguments.dropFirst())
        var index = 0
        while index < args.count {
            let argument = args[index]
            if argument == "--ui-test" {
                options.uiTestPreview = true
            } else if argument == "--ui-test-argument" {
                if index + 1 < args.count {
                    options.uiTestArgument = args[index + 1]
                    index += 1
                }
            }
            index += 1
        }
        if !options.uiTestPreview {
            options.uiTestArgument = nil
        }
        return options
    }
}

/// The single owner of `VelaState`. Every callback turns into an event, and every effect is
/// interpreted here, synchronously, on the main actor.
@MainActor
final class AppController: NSObject {
    private let options: LaunchOptions
    private var state: VelaState
    private let clock = ContinuousClock()
    private let probes: FocusProbeService
    private let performer = WindowPerformer()
    private let store = ConfigStore()
    private let hotkeys = CarbonHotkeys()
    private let hud = HUDController()
    private var currentRegistration: HotkeyRegistration?
    private var elements: [WindowKey: AXUIElement] = [:]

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
        self.options = options
        probes = FocusProbeService(previewMode: options.uiTestPreview)
        let existing = store.loadOrCreateDefault()
        state = VelaState(load: existing.load)
        super.init()

        hotkeys.install { [weak self] in self?.hotkeyPressed() }
        registerStartupHotkey()
        if let warningHUD = existing.load.startupHUD {
            hud.show(warningHUD)
        }
        _ = statusBar
        refreshSettings()

        if existing.created && !probes.isTrusted && !options.uiTestPreview {
            hotkeyPressed()
        } else if options.uiTestPreview, let rawID = options.uiTestArgument {
            seedPreviewArgument(rawID)
        }
    }

    // MARK: - External input

    func hotkeyPressed() {
        send(.hotkeyPressed(capture(probes.probeForHotkey())))
    }

    func open(_ url: URL) {
        send(.urlOpened(url, probe: capture(probes.probeForURL())))
    }

    func send(_ event: VelaEvent) {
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
            elements[captured.snapshot.window] = captured.element
        }
        return result.probe
    }

    private func dispatch(_ event: VelaEvent) {
        var queue: [VelaEvent] = [event]
        while !queue.isEmpty {
            let next = queue.removeFirst()
            let effects = state.handle(next, now: clock.now)
            var followUps: [VelaEvent] = []
            for effect in effects {
                perform(effect, followUps: &followUps)
            }
            queue.append(contentsOf: followUps)
            refreshSettings()
        }
    }

    private func perform(_ effect: Effect, followUps: inout [VelaEvent]) {
        switch effect {
        case .presentLauncher(let view):
            panel.present(view, warningCount: state.configWarnings.count)

        case .dismissLauncher(let refocus):
            panel.dismiss()
            if let refocus {
                activate(pid: refocus)
            }

        case .run(let operation, let id, let refocus):
            let outcome = performer.perform(operation, elements: elements)
            if let refocus {
                activate(pid: refocus)
            }
            followUps.append(.operationFinished(OperationResult(id: id, outcome: outcome)))

        case .showHUD(let spec):
            hud.show(spec)

        case .openAccessibilitySettings:
            probes.openAccessibilitySettings()
        }
    }

    private func activate(pid: pid_t) {
        guard pid > 0, pid != ProcessInfo.processInfo.processIdentifier else { return }
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        if !app.activate(options: [.activateAllWindows]) {
            _ = app.activate(options: [.activateAllWindows, .activateIgnoringOtherApps])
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
    func applyConfigEdit(_ edit: ConfigEdit) -> ConfigApplyError? {
        let candidate: Config
        switch ConfigEditing.apply(edit, to: state.config) {
        case .failure(let warnings):
            return .validation(warnings)
        case .success(let updated):
            candidate = updated
        }

        var pendingRegistration: HotkeyRegistration?
        if candidate.hotkey != state.activeHotkey {
            if let registration = hotkeys.register(candidate.hotkey) {
                pendingRegistration = registration
            } else if candidate.hotkey != state.config.hotkey {
                return .hotkeyUnavailable(candidate.hotkey, "")
            }
        }

        if let writeError = store.write(candidate) {
            if let pendingRegistration {
                hotkeys.unregister(pendingRegistration)
            }
            return writeError
        }

        if let pendingRegistration {
            let previous = currentRegistration
            currentRegistration = pendingRegistration
            dispatch(.hotkeyRegistered(candidate.hotkey))
            if let previous {
                hotkeys.unregister(previous)
            }
        }

        dispatch(.configReplaced(candidate, warnings: [], announce: .saved))
        return nil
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
                warnings: [ConfigWarning(path: "", message: "Couldn't read config.json.")]
            )
        }

        guard let candidate = decoded.config else {
            let error = ConfigApplyError.validation(decoded.warnings)
            dispatch(.configRejected(error.message))
            return error
        }

        var pendingRegistration: HotkeyRegistration?
        if candidate.hotkey != state.activeHotkey {
            if let registration = hotkeys.register(candidate.hotkey) {
                pendingRegistration = registration
            } else if candidate.hotkey != state.config.hotkey {
                let error = ConfigApplyError.hotkeyUnavailable(candidate.hotkey, "")
                dispatch(.configRejected(error.message))
                return error
            }
        }

        if let pendingRegistration {
            let previous = currentRegistration
            currentRegistration = pendingRegistration
            dispatch(.hotkeyRegistered(candidate.hotkey))
            if let previous {
                hotkeys.unregister(previous)
            }
        }

        dispatch(.configReplaced(candidate, warnings: decoded.warnings, announce: .reloaded))
        return nil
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
        send(.highlight(id))
        send(.submit)
    }
}
