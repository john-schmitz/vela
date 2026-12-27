import AppKit
import SwiftUI

/// Hosts the standalone designer in a regular, resizable application window.
@MainActor
final class DesignerController: NSObject, NSWindowDelegate {
    let model: DesignerModel
    private var window: NSWindow?

    init(configFile: URL?) {
        model = DesignerModel(configFile: configFile)
        super.init()
    }

    func show() {
        let window = self.window ?? makeWindow()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func shutdown() {
        window?.delegate = nil
        window?.close()
        window = nil
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard model.isDirty else { return true }
        let alert = NSAlert()
        alert.messageText = "You have unsaved changes to your Vela config."
        alert.informativeText = "Save your changes before closing?"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Discard Changes")
        alert.addButton(withTitle: "Cancel")
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            model.save()
            return !model.isDirty
        case .alertSecondButtonReturn:
            return true
        default:
            return false
        }
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1440, height: 900),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Vela Designer"
        window.minSize = NSSize(width: 1100, height: 700)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.tabbingMode = .disallowed
        window.delegate = self
        window.contentView = NSHostingView(rootView: DesignerView(model: model))
        window.center()
        self.window = window
        return window
    }
}
