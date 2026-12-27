import AppKit
import SwiftUI
import VelaCore
import VelaLauncherUI

/// Hosts the interactive preview inside a dedicated AppKit container and installs a local key
/// monitor that only intercepts launcher keys (`↑`, `↓`, `↵`, `esc`) while:
/// - the preview is in Interact mode (`isEnabled`),
/// - the containing window is key, and
/// - the window's first responder lives inside this preview container.
///
/// Focus outside the preview (inspector controls, save buttons, etc.) and shortcuts such as
/// `⌘S`, `⌘Z`, `⇧⌘Z` pass straight through to AppKit.
struct PreviewKeyboardHost<Content: View>: NSViewRepresentable {
    var isEnabled: Bool
    var onEvent: (VelaEvent) -> Void
    var content: () -> Content

    init(
        isEnabled: Bool,
        onEvent: @escaping (VelaEvent) -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.isEnabled = isEnabled
        self.onEvent = onEvent
        self.content = content
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        let host = ClearHostingView(rootView: content())
        host.frame = container.bounds
        host.autoresizingMask = [.width, .height]
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.clear.cgColor
        container.addSubview(host)

        context.coordinator.container = container
        context.coordinator.hostingView = host
        context.coordinator.isEnabled = isEnabled
        context.coordinator.onEvent = onEvent
        if isEnabled {
            context.coordinator.installMonitorIfNeeded()
        }
        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        let coordinator = context.coordinator
        coordinator.container = nsView
        coordinator.hostingView?.rootView = content()
        coordinator.onEvent = onEvent
        coordinator.isEnabled = isEnabled
        if isEnabled {
            coordinator.installMonitorIfNeeded()
        } else {
            coordinator.removeMonitor()
        }
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        nsView: NSView,
        context: Context
    ) -> CGSize? {
        let fallback = nsView.fittingSize
        return CGSize(
            width: proposal.width ?? fallback.width,
            height: proposal.height ?? fallback.height
        )
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.removeMonitor()
    }

    @MainActor
    final class Coordinator {
        weak var container: NSView?
        var hostingView: ClearHostingView<Content>?
        var isEnabled = false
        var onEvent: ((VelaEvent) -> Void)?
        private var monitor: Any?

        func installMonitorIfNeeded() {
            guard isEnabled, monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let box = EventBox(event)
                let result = MainActor.assumeIsolated { () -> EventBox in
                    guard let self, let original = box.event else { return EventBox(nil) }
                    return EventBox(self.intercept(original))
                }
                return result.event
            }
        }

        func removeMonitor() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }

        private func intercept(_ event: NSEvent) -> NSEvent? {
            guard isEnabled,
                  let container,
                  let window = container.window,
                  window.isKeyWindow else { return event }

            let responder = window.firstResponder
            guard Self.responder(responder, isInside: container) else { return event }

            let hasMarkedText = (responder as? NSTextView)?.hasMarkedText() ?? false
            guard let mapped = LauncherKeyEventMapper.map(event, hasMarkedText: hasMarkedText) else {
                return event
            }
            onEvent?(mapped)
            return nil
        }

        private static func responder(_ responder: NSResponder?, isInside container: NSView) -> Bool {
            guard let view = responder as? NSView else { return false }
            if view.isDescendant(of: container) { return true }
            // The shared field editor is sometimes parented beside the text field rather than
            // inside it; its delegate still points back at the field hosted in the preview.
            if let editor = view as? NSTextView,
               let delegateView = editor.delegate as? NSView,
               delegateView.isDescendant(of: container) {
                return true
            }
            return false
        }

        deinit {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
        }
    }
}

/// Local event monitors run on the main thread; this lets the event hop into
/// `MainActor.assumeIsolated` without sending an `NSEvent` across actors.
private final class EventBox: @unchecked Sendable {
    let event: NSEvent?

    init(_ event: NSEvent?) {
        self.event = event
    }
}
