import AppKit
import ApplicationServices
import CoreGraphics
import VelaCore
import VelaLauncherUI

struct CapturedWindow {
    let snapshot: TargetSnapshot
    let element: AXUIElement
}

struct ProbeResult {
    let probe: FocusProbe
    let captured: CapturedWindow?
}

/// Samples focus, displays, and the pointer before Vela takes focus. Never captures Vela's own process.
///
/// Vela can be active without a visible window: LaunchServices activates it before delivering a
/// `vela://` URL, and closing Settings can briefly leave it frontmost with nothing on screen. In that
/// state the service targets the last external application that was active. A visible Vela window
/// (the launcher, onboarding, or Settings) keeps the strict "Vela was frontmost" answer, so Vela never
/// silently acts on a background app while its own window is in front.
@MainActor
final class FocusProbeService {
    private let previewMode: Bool
    private var lastExternalPID: pid_t?

    init(previewMode: Bool) {
        self.previewMode = previewMode
        let selfPID = ProcessInfo.processInfo.processIdentifier
        if let frontmost = NSWorkspace.shared.frontmostApplication, frontmost.processIdentifier != selfPID {
            lastExternalPID = frontmost.processIdentifier
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            let pid = app.processIdentifier
            guard pid != selfPID else { return }
            MainActor.assumeIsolated {
                self?.lastExternalPID = pid
            }
        }
    }

    var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    func probeForHotkey() -> ProbeResult {
        probe()
    }

    /// Layout, trust, and the previous app, without reading the focused window.
    /// The shell shows the panel from this and fills the window in on the next turn.
    func probeForSummon() -> ProbeResult {
        let layout = ScreenGeometry.displayLayout()
        let pointer = ScreenGeometry.pointerAX()
        let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let selfPID = ProcessInfo.processInfo.processIdentifier

        if previewMode && !isTrusted {
            return previewProbe(layout: layout, pointer: pointer)
        }

        let fallbackPID = externalFallbackTarget(frontmost: frontmostPID, selfPID: selfPID)
        let restoreAfterActivation = fallbackPID != nil

        guard isTrusted else {
            return untrustedProbe(
                layout: layout,
                pointer: pointer,
                frontmostPID: frontmostPID,
                selfPID: selfPID,
                fallbackPID: fallbackPID,
                restoreAfterActivation: restoreAfterActivation
            )
        }

        let targetPID: pid_t?
        if let fallbackPID {
            targetPID = fallbackPID
        } else if frontmostPID == selfPID || frontmostPID == nil {
            targetPID = nil
        } else {
            targetPID = frontmostPID
        }

        guard let targetPID, targetPID != selfPID else {
            return ProbeResult(
                probe: FocusProbe(
                    accessibility: .granted,
                    frontmost: .selfApp,
                    displays: layout,
                    pointer: pointer,
                    previousApp: nil
                ),
                captured: nil
            )
        }

        return ProbeResult(
            probe: FocusProbe(
                accessibility: .granted,
                frontmost: .pending(pid: targetPID),
                displays: layout,
                pointer: pointer,
                previousApp: targetPID,
                restoreFocusAfterURL: restoreAfterActivation
            ),
            captured: nil
        )
    }

    func probeForURL() -> ProbeResult {
        probe()
    }

    func openAccessibilitySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else { return }
        NSWorkspace.shared.open(url)
    }

    @discardableResult
    func activateLastExternalApp() -> Bool {
        guard let pid = lastExternalPID,
              pid != ProcessInfo.processInfo.processIdentifier,
              let app = NSRunningApplication(processIdentifier: pid),
              !app.isTerminated else { return false }
        return app.activate(options: [.activateAllWindows])
    }

    private func probe() -> ProbeResult {
        let layout = ScreenGeometry.displayLayout()
        let pointer = ScreenGeometry.pointerAX()
        let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let selfPID = ProcessInfo.processInfo.processIdentifier

        if previewMode && !isTrusted {
            return previewProbe(layout: layout, pointer: pointer)
        }

        let fallbackPID = externalFallbackTarget(frontmost: frontmostPID, selfPID: selfPID)
        let restoreAfterActivation = fallbackPID != nil

        guard isTrusted else {
            return untrustedProbe(
                layout: layout,
                pointer: pointer,
                frontmostPID: frontmostPID,
                selfPID: selfPID,
                fallbackPID: fallbackPID,
                restoreAfterActivation: restoreAfterActivation
            )
        }

        let targetPID: pid_t?
        if let fallbackPID {
            targetPID = fallbackPID
        } else if frontmostPID == selfPID || frontmostPID == nil {
            targetPID = nil
        } else {
            targetPID = frontmostPID
        }

        guard let targetPID, targetPID != selfPID else {
            let probe = FocusProbe(
                accessibility: .granted,
                frontmost: .selfApp,
                displays: layout,
                pointer: pointer,
                previousApp: nil
            )
            return ProbeResult(probe: probe, captured: nil)
        }

        if let captured = AXWindowSystem.captureFocusedWindow(pid: targetPID) {
            let probe = FocusProbe(
                accessibility: .granted,
                frontmost: .window(captured.snapshot),
                displays: layout,
                pointer: pointer,
                previousApp: targetPID,
                restoreFocusAfterURL: restoreAfterActivation
            )
            return ProbeResult(probe: probe, captured: captured)
        }

        let probe = FocusProbe(
            accessibility: .granted,
            frontmost: .noWindow(pid: targetPID),
            displays: layout,
            pointer: pointer,
            previousApp: targetPID,
            restoreFocusAfterURL: restoreAfterActivation
        )
        return ProbeResult(probe: probe, captured: nil)
    }

    private func untrustedProbe(
        layout: DisplayLayout,
        pointer: CGPoint,
        frontmostPID: pid_t?,
        selfPID: pid_t,
        fallbackPID: pid_t?,
        restoreAfterActivation: Bool
    ) -> ProbeResult {
        if frontmostPID == selfPID {
            let probe = FocusProbe(
                accessibility: .denied,
                frontmost: .selfApp,
                displays: layout,
                pointer: pointer,
                previousApp: fallbackPID,
                restoreFocusAfterURL: restoreAfterActivation
            )
            return ProbeResult(probe: probe, captured: nil)
        }
        let probe = FocusProbe(
            accessibility: .denied,
            frontmost: .noWindow(pid: frontmostPID ?? 0),
            displays: layout,
            pointer: pointer,
            previousApp: frontmostPID
        )
        return ProbeResult(probe: probe, captured: nil)
    }

    /// The external app to fall back to when Vela is active with no window of its own on screen.
    private func externalFallbackTarget(frontmost: pid_t?, selfPID: pid_t) -> pid_t? {
        let hasVisibleVelaWindow = NSApp.windows.contains { $0.isVisible && $0.canBecomeKey }
        guard let pid = FocusFallbackPolicy.fallbackPID(
            frontmost: frontmost,
            selfPID: selfPID,
            lastExternal: lastExternalPID,
            hasVisibleOwnWindow: hasVisibleVelaWindow
        ) else { return nil }
        guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return nil }
        return pid
    }

    /// `--ui-test` only: pretend a window on the main display is focused so the search UI renders
    /// without Accessibility permission. No AX element is captured, so commands still fail cleanly.
    private func previewProbe(layout: DisplayLayout, pointer: CGPoint) -> ProbeResult {
        let mainID = ScreenGeometry.mainDisplayID()
        let display = mainID.flatMap { layout.display(id: $0) } ?? layout.displays.first
        let visible = display?.visible ?? AXFrame(x: 0, y: 0, width: 1440, height: 900)
        let frame = AXFrame(
            x: visible.minX + (visible.width * 0.18).rounded(.toNearestOrAwayFromZero),
            y: visible.minY + (visible.height * 0.16).rounded(.toNearestOrAwayFromZero),
            width: (visible.width * 0.64).rounded(.toNearestOrAwayFromZero),
            height: (visible.height * 0.72).rounded(.toNearestOrAwayFromZero)
        )
        let target = TargetSnapshot(
            window: WindowKey(pid: 0, token: .windowID(0)),
            frame: frame
        )
        let probe = FocusProbe(
            accessibility: .granted,
            frontmost: .window(target),
            displays: layout,
            pointer: pointer,
            previousApp: nil
        )
        return ProbeResult(probe: probe, captured: nil)
    }
}
