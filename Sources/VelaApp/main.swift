import AppKit
import Darwin

if let status = LoginItemCommand.runIfRequested() {
    exit(status)
}

MainActor.assumeIsolated {
    let application = NSApplication.shared
    let delegate = AppDelegate()
    let options = LaunchOptions.parse(CommandLine.arguments)
    let isDesigner = options.designerMode || Bundle.main.bundleIdentifier == "dev.john.vela.designer"
    application.delegate = delegate
    application.setActivationPolicy(isDesigner ? .regular : .accessory)
    application.run()
}
