import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: AppController?
    private var designerController: DesignerController?
    private var designLabController: DesignLabController?

    func applicationWillFinishLaunching(_ notification: Notification) {
        if let other = otherRunningInstance() {
            _ = other.activate(options: [.activateAllWindows])
            exit(0)
        }
        let options = LaunchOptions.parse(CommandLine.arguments)
        if options.designerMode || Bundle.main.bundleIdentifier == "dev.john.vela.designer" {
            let designer = DesignerController(configFile: options.configFile)
            designerController = designer
            installDesignerMainMenu()
            designer.show()
            return
        }
        if let labError = options.designLabError {
            print("design-lab: \(labError)")
            exit(2)
        }
        if let lab = options.designLab {
            let labController = DesignLabController(
                inputURL: lab.inputURL,
                workURL: lab.workURL,
                outputURL: lab.outputURL
            )
            designLabController = labController
            Task { @MainActor in
                let code = await labController.run()
                exit(code)
            }
            return
        }
        let controller = AppController()
        self.controller = controller
        installMainMenu(controller: controller)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let controller else { return }
        for url in urls {
            controller.open(url)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        designerController != nil
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.shutdown()
        designerController?.shutdown()
    }

    private func otherRunningInstance() -> NSRunningApplication? {
        let current = ProcessInfo.processInfo.processIdentifier
        let bundleID = Bundle.main.bundleIdentifier ?? "dev.john.vela"
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .first { $0.processIdentifier != current && !$0.isTerminated }
    }

    private func installDesignerMainMenu() {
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

    /// Accessory apps do not show a menu bar, but key equivalents such as ⌘, ⌘Q and the text-editing
    /// shortcuts only dispatch through a main menu.
    private func installMainMenu(controller: AppController) {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu(title: "Vela")
        let settings = NSMenuItem(
            title: "Settings…",
            action: #selector(AppController.showSettingsFromMenu(_:)),
            keyEquivalent: ","
        )
        settings.target = controller
        appMenu.addItem(settings)
        appMenu.addItem(.separator())
        let quit = NSMenuItem(
            title: "Quit Vela",
            action: #selector(AppController.quitFromMenu(_:)),
            keyEquivalent: "q"
        )
        quit.target = controller
        appMenu.addItem(quit)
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
