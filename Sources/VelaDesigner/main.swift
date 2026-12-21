import AppKit

MainActor.assumeIsolated {
    let application = NSApplication.shared
    let options = DesignerLaunchOptions.parse(CommandLine.arguments)
    let delegate = DesignerAppDelegate(options: options)
    application.delegate = delegate
    application.setActivationPolicy(options.isDesignLab ? .accessory : .regular)
    application.run()
}
