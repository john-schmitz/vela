import AppKit
import ApplicationServices
import CoreGraphics
import VelaCore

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
/// LaunchServices activates a running Vela before it delivers a `vela://` URL, so at URL time the
/// frontmost application is often Vela itself. The service remembers the last external application
/// that was active: when Vela was just activated for a URL, or is active without any window of its
/// own on screen, the probe targets that external application. A visible Vela window (the launcher
/// or Settings) keeps the strict "Vela was frontmost" answer, and hotkey probes never use the fallback.
@MainActor
final class FocusProbeService {
    private let previewMode: Bool
    private let clock = ContinuousClock()
    private var lastExternalPID: pid_t?
    private var selfActivatedAt: ContinuousClock.Instant?
    private static let urlActivationWindow: Duration = .milliseconds(800)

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
            let activatedAt = ContinuousClock.now
            MainActor.assumeIsolated {
                guard let self else { return }
                if pid == selfPID {
                    self.selfActivatedAt = activatedAt
                } else {
                    self.lastExternalPID = pid
                }
            }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            let activatedAt = ContinuousClock.now
            MainActor.assumeIsolated {
                self?.selfActivatedAt = activatedAt
            }
        }
    }

    var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    func probeForHotkey() -> ProbeResult {
        probe(allowPreviousAppFallback: false)
    }

    func probeForURL() -> ProbeResult {
        probe(allowPreviousAppFallback: true)
    }

    func openAccessibilitySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else { return }
        NSWorkspace.shared.open(url)
    }

    private func probe(allowPreviousAppFallback: Bool) -> ProbeResult {
        let layout = ScreenGeometry.displayLayout()
        let pointer = ScreenGeometry.pointerAX()
        let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let selfPID = ProcessInfo.processInfo.processIdentifier

        if previewMode && !isTrusted {
            return previewProbe(layout: layout, pointer: pointer)
        }

        guard isTrusted else {
            if frontmostPID == selfPID {
                let probe = FocusProbe(
                    accessibility: .denied,
                    frontmost: .selfApp,
                    displays: layout,
                    pointer: pointer,
                    previousApp: nil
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

        let targetPID: pid_t?
        if frontmostPID == selfPID || frontmostPID == nil {
            targetPID = allowPreviousAppFallback ? previousExternalAppForURL() : nil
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
                previousApp: targetPID
            )
            return ProbeResult(probe: probe, captured: captured)
        }

        let probe = FocusProbe(
            accessibility: .granted,
            frontmost: .noWindow(pid: targetPID),
            displays: layout,
            pointer: pointer,
            previousApp: targetPID
        )
        return ProbeResult(probe: probe, captured: nil)
    }

    /// The application that was active before LaunchServices activated Vela for a URL.
    private func previousExternalAppForURL() -> pid_t? {
        guard let pid = lastExternalPID else { return nil }
        guard pid != ProcessInfo.processInfo.processIdentifier,
              let app = NSRunningApplication(processIdentifier: pid),
              !app.isTerminated else { return nil }
        if let activatedAt = selfActivatedAt {
            let elapsed = activatedAt.duration(to: clock.now)
            if elapsed >= .zero, elapsed <= Self.urlActivationWindow {
                return pid
            }
        }
        let hasVisibleVelaWindow = NSApp.windows.contains { $0.isVisible && $0.canBecomeKey }
        return hasVisibleVelaWindow ? nil : pid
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
