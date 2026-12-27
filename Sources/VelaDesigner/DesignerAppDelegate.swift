import AppKit

@MainActor
final class DesignerAppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private let options: DesignerLaunchOptions
    private var designerController: DesignerController?

    init(options: DesignerLaunchOptions) {
        self.options = options
        super.init()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        if let other = otherRunningInstance() {
            _ = other.activate(options: [.activateAllWindows])
            exit(0)
        }
        let designer = DesignerController(configFile: options.configFile)
        designerController = designer
        installMainMenu()
        designer.show()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        designerController != nil
    }

    func applicationWillTerminate(_ notification: Notification) {
        designerController?.shutdown()
    }

    @objc func performDesignerUndo(_ sender: Any?) {
        if let textUndoManager = activeTextUndoManager(), textUndoManager.canUndo {
            textUndoManager.undo()
            return
        }
        designerController?.model.undo()
    }

    @objc func performDesignerRedo(_ sender: Any?) {
        if let textUndoManager = activeTextUndoManager(), textUndoManager.canRedo {
            textUndoManager.redo()
            return
        }
        designerController?.model.redo()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(performDesignerUndo(_:)):
            if let textUndoManager = activeTextUndoManager(), textUndoManager.canUndo {
                return true
            }
            return designerController?.model.canUndo ?? false
        case #selector(performDesignerRedo(_:)):
            if let textUndoManager = activeTextUndoManager(), textUndoManager.canRedo {
                return true
            }
            return designerController?.model.canRedo ?? false
        default:
            return true
        }
    }

    private func activeTextUndoManager() -> UndoManager? {
        guard let textView = NSApp.keyWindow?.firstResponder as? NSTextView else { return nil }
        return textView.undoManager
    }

    private func otherRunningInstance() -> NSRunningApplication? {
        let current = ProcessInfo.processInfo.processIdentifier
        let bundleID = Bundle.main.bundleIdentifier ?? "dev.john.vela.designer"
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .first { $0.processIdentifier != current && !$0.isTerminated }
    }

    private func installMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu(title: "Vela Designer")
        appMenu.addItem(
            NSMenuItem(
                title: "Quit Vela Designer",
                action: #selector(NSApplication.terminate(_:)),
                keyEquivalent: "q"
            )
        )
        appItem.submenu = appMenu

        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: "Edit")
        let undo = NSMenuItem(
            title: "Undo",
            action: #selector(performDesignerUndo(_:)),
            keyEquivalent: "z"
        )
        undo.target = self
        editMenu.addItem(undo)
        let redo = NSMenuItem(
            title: "Redo",
            action: #selector(performDesignerRedo(_:)),
            keyEquivalent: "z"
        )
        redo.target = self
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redo)
        editMenu.addItem(.separator())
        editMenu.addItem(NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        editMenu.addItem(NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        editMenu.addItem(NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        editMenu.addItem(NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = editMenu

        NSApp.mainMenu = mainMenu
    }
}
