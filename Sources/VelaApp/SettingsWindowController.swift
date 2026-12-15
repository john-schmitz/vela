import AppKit
import SwiftUI
import VelaCore

struct SettingsSnapshot: Equatable {
    var config: Config
    var activeHotkey: HotkeyPreset?
    var warnings: [ConfigWarning]
    var accessibilityTrusted: Bool
    var configPath: String
}

struct SettingsNotice: Equatable {
    enum Tone: Equatable {
        case success
        case warning
        case error
    }

    let tone: Tone
    let text: String
    let details: [String]
}

enum CustomCommandSaveOutcome: Equatable {
    case saved
    case invalid([ConfigWarning])
    case failed(String)
}

/// Presentation model for the Settings window. It mirrors a `SettingsSnapshot` pushed after every
/// dispatch and turns user actions into controller calls; it never owns config policy.
@MainActor
final class SettingsModel: ObservableObject {
    @Published private(set) var snapshot: SettingsSnapshot
    @Published var notice: SettingsNotice?

    private let applyEditHandler: @MainActor (ConfigEdit) -> ConfigEditResult
    private let reloadHandler: @MainActor () -> ConfigApplyError?
    private let recheckHandler: @MainActor () -> Bool
    private let openSettingsHandler: @MainActor () -> Void
    private let revealHandler: @MainActor () -> Void

    init(
        snapshot: SettingsSnapshot,
        applyEdit: @escaping @MainActor (ConfigEdit) -> ConfigEditResult,
        reload: @escaping @MainActor () -> ConfigApplyError?,
        recheck: @escaping @MainActor () -> Bool,
        openSettings: @escaping @MainActor () -> Void,
        reveal: @escaping @MainActor () -> Void
    ) {
        self.snapshot = snapshot
        self.applyEditHandler = applyEdit
        self.reloadHandler = reload
        self.recheckHandler = recheck
        self.openSettingsHandler = openSettings
        self.revealHandler = reveal
    }

    func sync(_ snapshot: SettingsSnapshot) {
        if snapshot != self.snapshot {
            self.snapshot = snapshot
        }
    }

    func setHotkey(_ preset: HotkeyPreset) {
        guard preset != snapshot.config.hotkey else { return }
        apply(.setHotkey(preset))
    }

    func setHalfRepeat(_ mode: HalfRepeatMode) {
        guard mode != snapshot.config.halfRepeat else { return }
        apply(.setHalfRepeat(mode))
    }

    func saveCustom(_ draft: CustomCommandDraft, replacing: CommandID?) -> CustomCommandSaveOutcome {
        switch CustomCommandRules.makeCommand(draft, against: snapshot.config, replacing: replacing) {
        case .failure(let warnings):
            notice = SettingsNotice(
                tone: .error,
                text: "The custom command wasn't saved.",
                details: Self.details(for: warnings)
            )
            return .invalid(warnings)
        case .success(let command):
            let result = applyEditHandler(.upsertCustomCommand(command, replacing: replacing))
            if let error = result.error {
                show(error: error, failurePrefix: "The custom command wasn't saved.")
                switch error {
                case .validation(let warnings):
                    return .invalid(warnings)
                case .hotkeyUnavailable, .writeFailed:
                    return .failed(error.message)
                }
            }
            if let warning = result.warningNotice {
                notice = SettingsNotice(tone: .warning, text: warning, details: [])
            } else {
                notice = SettingsNotice(tone: .success, text: "Config saved.", details: [])
            }
            return .saved
        }
    }

    func deleteCustom(_ id: CommandID) {
        apply(.deleteCustomCommand(id))
    }

    func reloadConfig() {
        showReloadResult(reloadHandler())
    }

    func showReloadResult(_ error: ConfigApplyError?) {
        if let error {
            show(error: error, failurePrefix: "The config file couldn't be loaded.")
            return
        }
        let warnings = snapshot.warnings
        let text = ConfigLoad(config: snapshot.config, warnings: warnings).summary
        notice = SettingsNotice(
            tone: warnings.isEmpty ? .success : .warning,
            text: text,
            details: Self.details(for: warnings)
        )
    }

    func recheckAccessibility() {
        if recheckHandler() {
            notice = SettingsNotice(tone: .success, text: "Accessibility is on.", details: [])
        } else {
            notice = SettingsNotice(
                tone: .error,
                text: "Accessibility is still off. Turn Vela on in System Settings › Privacy & Security › Accessibility, then click Recheck.",
                details: []
            )
        }
    }

    func openAccessibilitySettings() {
        openSettingsHandler()
    }

    func revealConfig() {
        revealHandler()
    }

    private func apply(_ edit: ConfigEdit) {
        let result = applyEditHandler(edit)
        if let error = result.error {
            show(error: error, failurePrefix: "The config wasn't saved.")
        } else if let warning = result.warningNotice {
            notice = SettingsNotice(tone: .warning, text: warning, details: [])
        } else {
            notice = SettingsNotice(tone: .success, text: "Config saved.", details: [])
        }
    }

    private func show(error: ConfigApplyError, failurePrefix: String) {
        switch error {
        case .validation(let warnings):
            notice = SettingsNotice(tone: .error, text: failurePrefix, details: Self.details(for: warnings))
        case .hotkeyUnavailable, .writeFailed:
            notice = SettingsNotice(tone: .error, text: error.message, details: [])
        }
    }

    static func details(for warnings: [ConfigWarning]) -> [String] {
        warnings.map { warning in
            warning.path.isEmpty ? warning.message : "\(warning.path): \(warning.message)"
        }
    }
}

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    let model: SettingsModel
    private let onClose: @MainActor () -> Void
    private var window: NSWindow?

    init(controller: AppController) {
        model = SettingsModel(
            snapshot: controller.settingsSnapshot,
            applyEdit: { @MainActor [weak controller] edit in
                controller?.applyConfigEdit(edit) ?? .failure(.writeFailed("Vela is shutting down."))
            },
            reload: { @MainActor [weak controller] in controller?.reloadConfigFromDisk() },
            recheck: { @MainActor [weak controller] in controller?.recheckAccessibilityFromSettings() ?? false },
            openSettings: { @MainActor [weak controller] in controller?.openAccessibilitySettings() },
            reveal: { @MainActor [weak controller] in controller?.revealConfigFile() }
        )
        onClose = { @MainActor [weak controller] in controller?.settingsWindowWillClose() }
        super.init()
    }

    func windowWillClose(_ notification: Notification) {
        onClose()
    }

    func sync(_ snapshot: SettingsSnapshot) {
        model.sync(snapshot)
    }

    func showReloadResult(_ error: ConfigApplyError?) {
        model.showReloadResult(error)
    }

    func show() {
        let window = self.window ?? makeWindow()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Vela Settings"
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.minSize = NSSize(width: 600, height: 560)
        window.contentView = NSHostingView(rootView: SettingsView(model: model))
        window.delegate = self
        window.center()
        self.window = window
        return window
    }
}
