import AppKit
import VelaCore
import VelaLauncherUI

struct StatusMenuState {
    let activeHotkey: HotkeyPreset?
    let accessibilityTrusted: Bool
}

/// Menu-bar item. The menu is rebuilt on every open so it always reflects the current hotkey and
/// permission state. There is no clickable "Open Launcher" item: opening a menu activates Vela and
/// would make capturing the previously focused window unreliable.
@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private weak var controller: AppController?

    init(controller: AppController) {
        self.controller = controller
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = statusItem.button {
            let name = Symbols.resolve("rectangle.split.2x1", fallback: "rectangle.split.1x2")
            let image = NSImage(systemSymbolName: name, accessibilityDescription: "Vela")
            image?.isTemplate = true
            button.image = image
            button.imagePosition = .imageOnly
            button.toolTip = "Vela"
        }

        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let controller else { return }
        let state = controller.statusMenuState()

        let hint = state.activeHotkey.map { "Open Vela  \($0.displayName)" } ?? "Shortcut unavailable"
        menu.addItem(disabledItem(hint))

        menu.addItem(actionItem(
            "Settings…",
            action: #selector(AppController.showSettingsFromMenu(_:)),
            key: ",",
            controller: controller
        ))
        menu.addItem(actionItem(
            "Reload Config",
            action: #selector(AppController.reloadConfigFromMenu(_:)),
            key: "",
            controller: controller
        ))
        menu.addItem(actionItem(
            "Reveal Config File",
            action: #selector(AppController.revealConfigFromMenu(_:)),
            key: "",
            controller: controller
        ))
        menu.addItem(.separator())

        menu.addItem(disabledItem(state.accessibilityTrusted ? "Accessibility: On" : "Accessibility: Off"))
        if !state.accessibilityTrusted {
            menu.addItem(actionItem(
                "Open System Settings…",
                action: #selector(AppController.openAccessibilityFromMenu(_:)),
                key: "",
                controller: controller
            ))
        }
        menu.addItem(.separator())
        menu.addItem(actionItem(
            "Quit Vela",
            action: #selector(AppController.quitFromMenu(_:)),
            key: "q",
            controller: controller
        ))
    }

    private func disabledItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func actionItem(_ title: String, action: Selector, key: String, controller: AppController) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = controller
        item.isEnabled = true
        return item
    }
}
