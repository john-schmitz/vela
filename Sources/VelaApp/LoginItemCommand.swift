import Foundation
import ServiceManagement

/// Command-line login-item management for the install flow. It runs before AppKit starts so
/// `make install` can update Login Items without opening the menu-bar app or colliding with a
/// running instance.
enum LoginItemCommand {
    static func runIfRequested(_ arguments: [String] = CommandLine.arguments) -> Int32? {
        if arguments.contains("--register-login-item") {
            return register()
        }
        if arguments.contains("--unregister-login-item") {
            return unregister()
        }
        return nil
    }

    private static func register() -> Int32 {
        let service = SMAppService.mainApp
        switch service.status {
        case .enabled:
            print("Vela already opens at login.")
            return 0
        case .requiresApproval:
            print("Vela is listed in Login Items but is turned off. Turn it on in System Settings > General > Login Items & Extensions.")
            return 0
        case .notRegistered, .notFound:
            break
        @unknown default:
            fail("Unknown Login Items status.")
            return 1
        }

        do {
            try service.register()
            print("Vela will open at login.")
            return 0
        } catch {
            fail("Couldn't add Vela as a login item: \(error.localizedDescription)")
            return 1
        }
    }

    private static func unregister() -> Int32 {
        let service = SMAppService.mainApp
        switch service.status {
        case .notRegistered, .notFound:
            print("Vela isn't a login item.")
            return 0
        case .enabled, .requiresApproval:
            break
        @unknown default:
            fail("Unknown Login Items status.")
            return 1
        }

        do {
            try service.unregister()
            print("Vela will no longer open at login.")
            return 0
        } catch {
            fail("Couldn't remove Vela from login items: \(error.localizedDescription)")
            return 1
        }
    }

    private static func fail(_ message: String) {
        FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    }
}
