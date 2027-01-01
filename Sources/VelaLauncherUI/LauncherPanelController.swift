import AppKit
import SwiftUI
import VelaCore

final class LauncherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

public final class ClearHostingView<Content: View>: NSHostingView<Content> {
    public override var isOpaque: Bool { false }
}

/// Local event monitors always run on the main thread, so the event can cross into
/// `MainActor.assumeIsolated` without hopping queues. `event == nil` means the event was swallowed.
private final class EventBox: @unchecked Sendable {
    let event: NSEvent?

    init(_ event: NSEvent?) {
        self.event = event
    }
}

/// Owns the floating launcher panel. It only renders `LauncherView` snapshots and forwards input.
@MainActor
public final class LauncherPanelController: NSObject, NSWindowDelegate {
    private let panel: LauncherPanel
    private let container: NSView
    private let effectView: NSVisualEffectView
    private var hostingView: ClearHostingView<LauncherPanelView>?
    private let send: (VelaEvent) -> Void
    private let recheck: () -> Void
    private var keyMonitor: Any?
    private var isDismissingProgrammatically = false
    private var warmGeneration = 0
    private var ignoreResignUntil = Date.distantPast

    public init(send: @escaping (VelaEvent) -> Void, recheck: @escaping () -> Void) {
        self.send = send
        self.recheck = recheck
        let panelDesign = LauncherDesign.default.panel
        let frame = NSRect(
            origin: .zero,
            size: CGSize(width: panelDesign.width, height: panelDesign.height)
        )
        panel = LauncherPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        container = NSView(frame: frame)
        effectView = NSVisualEffectView(frame: frame)
        super.init()
        configurePanel()
    }

    public var isVisible: Bool { panel.isVisible }
    public var isKeyWindow: Bool { panel.isKeyWindow }
    public var windowNumber: Int { panel.windowNumber }

    public func present(_ view: LauncherView, warningCount: Int, design: LauncherDesign) {
        let wasVisible = panel.isVisible
        applyPanelChrome(design.panel)
        installHostingView(view, warningCount: warningCount, design: design)
        positionPanel(for: view.display, panelDesign: design.panel)

        if !wasVisible || !panel.isKeyWindow {
            showWithoutActivating()
        }
    }

    /// Installs the hosting view without ordering the panel front, so the first real summon is a show.
    public func prepare(_ view: LauncherView, warningCount: Int, design: LauncherDesign) {
        applyPanelChrome(design.panel)
        installHostingView(view, warningCount: warningCount, design: design)
    }

    /// Orders the panel on screen at alpha 0 so the vibrancy backdrop is warm, then hides it.
    /// A later `present` cancels the hide.
    public func warmBackdrop() {
        let generation = warmGeneration
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.warmGeneration == generation else { return }
                self.panel.orderOut(nil)
                self.panel.alphaValue = 1
            }
        }
    }

    /// Raises a panel that stayed visible while another app was active, such as onboarding while
    /// System Settings is frontmost. Search and argument sessions dismiss on resign-key and never
    /// reach this state.
    public func bringToFront() {
        guard panel.isVisible else { return }
        showWithoutActivating()
    }

    public func dismiss() {
        removeKeyMonitor()
        guard panel.isVisible else { return }
        isDismissingProgrammatically = true
        panel.orderOut(nil)
        isDismissingProgrammatically = false
    }

    // MARK: - NSWindowDelegate

    public func windowDidResignKey(_ notification: Notification) {
        guard !isDismissingProgrammatically else { return }
        guard let window = notification.object as? NSWindow, window === panel else { return }
        guard panel.isVisible else { return }
        // A non-activating panel can report resign while it is still becoming key.
        guard Date() >= ignoreResignUntil else { return }
        send(.launcherLostFocus)
    }

    // MARK: - Panel setup

    private func configurePanel() {
        panel.level = .floating
        panel.acceptsMouseMovedEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.isMovableByWindowBackground = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.animationBehavior = .none
        panel.delegate = self

        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor

        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.appearance = NSAppearance(named: .darkAqua)
        effectView.autoresizingMask = [.width, .height]
        container.addSubview(effectView)

        panel.contentView = container
    }

    private func applyPanelChrome(_ panelDesign: PanelDesign) {
        container.layer?.cornerRadius = panelDesign.cornerRadius
        container.layer?.cornerCurve = .continuous
        container.layer?.masksToBounds = true

        if let material = panelDesign.material.nsMaterial {
            effectView.material = material
            effectView.isHidden = false
        } else {
            effectView.isHidden = true
        }

        if panel.hasShadow != panelDesign.shadow {
            panel.hasShadow = panelDesign.shadow
            panel.invalidateShadow()
        }
    }

    private func positionPanel(for display: DisplayID, panelDesign: PanelDesign) {
        guard let screen = ScreenGeometry.screen(for: display)
            ?? ScreenGeometry.screenForPointer()
            ?? NSScreen.screens.first else { return }
        let size = CGSize(width: panelDesign.width, height: panelDesign.height)
        let frame = NSRect(
            origin: PanelGeometry.origin(of: panelDesign, in: screen.visibleFrame),
            size: size
        )
        if panel.frame != frame {
            panel.setFrame(frame, display: true)
        }
        hostingView?.frame = container.bounds
    }

    // MARK: - Keyboard

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let box = EventBox(event)
            let result = MainActor.assumeIsolated { () -> EventBox in
                guard let self, let original = box.event else { return EventBox(nil) }
                return EventBox(self.intercept(original))
            }
            return result.event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func intercept(_ event: NSEvent) -> NSEvent? {
        guard panel.isVisible, panel.isKeyWindow else { return event }
        if let editor = panel.firstResponder as? NSTextView, editor.hasMarkedText() {
            return event
        }
        let blocked = event.modifierFlags.intersection([.command, .control, .option])
        guard blocked.isEmpty else { return event }

        let mapped: VelaEvent
        switch event.keyCode {
        case 126:
            mapped = .moveSelection(.up)
        case 125:
            mapped = .moveSelection(.down)
        case 36, 76:
            mapped = .submit
        case 53:
            mapped = .escape
        default:
            return event
        }
        send(mapped)
        return nil
    }

    private func showWithoutActivating() {
        warmGeneration += 1
        panel.alphaValue = 1
        installKeyMonitor()
        ignoreResignUntil = Date().addingTimeInterval(0.2)
        panel.orderFrontRegardless()
        panel.makeKeyAndOrderFront(nil)
        focusTextField()
    }

    private func installHostingView(_ view: LauncherView, warningCount: Int, design: LauncherDesign) {
        let root = LauncherPanelView(
            view: view,
            warningCount: warningCount,
            design: design,
            send: send,
            recheck: recheck
        )
        if let hostingView {
            hostingView.rootView = root
        } else {
            let host = ClearHostingView(rootView: root)
            host.frame = container.bounds
            host.autoresizingMask = [.width, .height]
            host.wantsLayer = true
            host.layer?.backgroundColor = NSColor.clear.cgColor
            container.addSubview(host)
            hostingView = host
        }
    }

    private func focusTextField() {
        guard let field = Self.firstTextField(in: container) else { return }
        if panel.firstResponder !== field && panel.firstResponder !== field.currentEditor() {
            panel.makeFirstResponder(field)
        }
        field.currentEditor()?.inputContext?.activate()
    }

    private static func firstTextField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField { return field }
        for subview in view.subviews {
            if let found = firstTextField(in: subview) { return found }
        }
        return nil
    }
}
