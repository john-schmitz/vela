import AppKit

@MainActor
final class DesignerAppDelegate: NSObject, NSApplicationDelegate {
    private let options: DesignerLaunchOptions
    private var designerController: DesignerController?
    private var designLabController: DesignLabController?

    init(options: DesignerLaunchOptions) {
        self.options = options
        super.init()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        if options.isDesignLab {
            runDesignLab()
            return
        }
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

    private func runDesignLab() {
        if let error = options.designLabError {
            print("design-lab: \(error)")
            exit(2)
        }
        guard let lab = options.designLab else { return }
        let controller = DesignLabController(
            inputURL: lab.inputURL,
            workURL: lab.workURL,
            outputURL: lab.outputURL
        )
        designLabController = controller
        Task { @MainActor in
            let code = await controller.run()
            exit(code)
        }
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
        editMenu.addItem(NSMenuItem(title: "Undo", action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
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
