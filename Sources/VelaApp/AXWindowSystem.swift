import AppKit
import ApplicationServices
import CoreGraphics
import VelaCore

/// Thin Accessibility boundary: focused-window capture and attribute helpers shared by the performer.
@MainActor
enum AXWindowSystem {
    static let messagingTimeout: Float = 0.25
    private static let fullScreenAttribute = "AXFullScreen" as CFString

    private typealias GetWindowFunction = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError

    private static let getWindowFunction: GetWindowFunction? = {
        let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
        var symbol = dlsym(rtldDefault, "_AXUIElementGetWindow")
        if symbol == nil,
           let handle = dlopen(
               "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices",
               RTLD_LAZY
           ) {
            symbol = dlsym(handle, "_AXUIElementGetWindow")
        }
        guard let symbol else { return nil }
        return unsafeBitCast(symbol, to: GetWindowFunction.self)
    }()

    static func windowID(of element: AXUIElement) -> CGWindowID? {
        guard let getWindowFunction else { return nil }
        var windowID: CGWindowID = 0
        let error = getWindowFunction(element, &windowID)
        guard error == .success, windowID != 0 else { return nil }
        return windowID
    }

    static func windowKey(pid: pid_t, element: AXUIElement) -> WindowKey {
        if let id = windowID(of: element) {
            return WindowKey(pid: pid, token: .windowID(id))
        }
        return WindowKey(pid: pid, token: .elementHash(UInt(CFHash(element))))
    }

    static func captureFocusedWindow(pid: pid_t) -> CapturedWindow? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, messagingTimeout)

        var window = copyElement(app, kAXFocusedWindowAttribute)
        if window == nil {
            window = copyElement(app, kAXMainWindowAttribute)
        }
        guard let window else { return nil }
        AXUIElementSetMessagingTimeout(window, messagingTimeout)
        guard let frame = frame(of: window) else { return nil }

        let key = windowKey(pid: pid, element: window)
        return CapturedWindow(snapshot: TargetSnapshot(window: key, frame: frame), element: window)
    }

    static func copyElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value,
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeBitCast(value, to: AXUIElement.self)
    }

    static func copyElements(_ element: AXUIElement, _ attribute: String) -> [AXUIElement]? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value else { return nil }
        if let elements = value as? [AXUIElement] {
            return elements
        }
        return nil
    }

    static func copyBool(_ element: AXUIElement, _ attribute: CFString) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success,
              let value,
              CFGetTypeID(value) == CFBooleanGetTypeID(),
              let number = value as? NSNumber else { return nil }
        return number.boolValue
    }

    static func frame(of window: AXUIElement) -> AXFrame? {
        var positionValue: CFTypeRef?
        var sizeValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &positionValue) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue) == .success,
              let positionValue,
              let sizeValue,
              CFGetTypeID(positionValue) == AXValueGetTypeID(),
              CFGetTypeID(sizeValue) == AXValueGetTypeID() else { return nil }

        var point = CGPoint.zero
        var size = CGSize.zero
        let position = unsafeBitCast(positionValue, to: AXValue.self)
        let extent = unsafeBitCast(sizeValue, to: AXValue.self)
        guard AXValueGetValue(position, .cgPoint, &point),
              AXValueGetValue(extent, .cgSize, &size) else { return nil }
        return AXFrame(x: point.x, y: point.y, width: size.width, height: size.height)
    }

    static func readFullScreen(_ window: AXUIElement) -> Bool? {
        copyBool(window, fullScreenAttribute)
    }

    static func writeFullScreen(_ isFullScreen: Bool, to window: AXUIElement) -> AXError {
        AXUIElementSetAttributeValue(window, fullScreenAttribute, isFullScreen ? kCFBooleanTrue : kCFBooleanFalse)
    }

    static func failure(_ action: String, _ error: AXError) -> String {
        if error == .apiDisabled {
            return "Accessibility permission isn't active yet. Toggle Vela off and on in System Settings, or relaunch Vela."
        }
        return "Couldn't \(action) (\(detail(for: error)))."
    }

    static func detail(for error: AXError) -> String {
        switch error {
        case .cannotComplete:
            return "the app didn't respond"
        case .invalidUIElement, .invalidUIElementObserver:
            return "the window is no longer available"
        case .attributeUnsupported, .illegalArgument:
            return "this window doesn't allow that change"
        case .notImplemented:
            return "this app doesn't support that action"
        default:
            return "Accessibility error \(error.rawValue)"
        }
    }
}

@MainActor
final class WindowPerformer {
    private let missingWindowMessage = "The captured window is no longer available. Focus it again and retry."

    func perform(_ operation: WindowOperation, elements: [WindowKey: AXUIElement]) -> OperationOutcome {
        switch operation {
        case .setFrame(let key, let frame):
            guard let element = elements[key] else { return .failed(missingWindowMessage) }
            return setFrame(frame, on: element)

        case .toggleFullScreen(let key):
            guard let element = elements[key] else { return .failed(missingWindowMessage) }
            return toggleFullScreen(of: element)

        case .cycleAppWindow(let key, let step):
            guard let element = elements[key] else { return .failed(missingWindowMessage) }
            return cycleAppWindow(key, step: step, element: element)

        case .minimizeDisplay(let displayID):
            return minimizeDisplay(displayID)

        case .desktopKey(let step):
            return sendDesktopKey(step)
        }
    }

    private func setFrame(_ frame: AXFrame, on window: AXUIElement) -> OperationOutcome {
        AXUIElementSetMessagingTimeout(window, AXWindowSystem.messagingTimeout)
        var point = CGPoint(x: frame.x, y: frame.y)
        var size = CGSize(width: frame.width, height: frame.height)
        guard let positionValue = AXValueCreate(.cgPoint, &point),
              let sizeValue = AXValueCreate(.cgSize, &size) else {
            return .failed("Couldn't move this window (the frame couldn't be encoded).")
        }

        var error = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, positionValue)
        if error != .success { return .failed(AXWindowSystem.failure("move this window", error)) }
        error = AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
        if error != .success { return .failed(AXWindowSystem.failure("resize this window", error)) }
        error = AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, positionValue)
        if error != .success { return .failed(AXWindowSystem.failure("move this window", error)) }
        return .succeeded(.applied)
    }

    private func toggleFullScreen(of window: AXUIElement) -> OperationOutcome {
        AXUIElementSetMessagingTimeout(window, AXWindowSystem.messagingTimeout)
        guard let isFullScreen = AXWindowSystem.readFullScreen(window) else {
            return .failed("This window doesn't support full screen.")
        }
        let error = AXWindowSystem.writeFullScreen(!isFullScreen, to: window)
        guard error == .success else {
            return .failed("Couldn't toggle full screen for this window.")
        }
        return .succeeded(.applied)
    }

    private func cycleAppWindow(_ key: WindowKey, step: Step, element: AXUIElement) -> OperationOutcome {
        let app = AXUIElementCreateApplication(key.pid)
        AXUIElementSetMessagingTimeout(app, AXWindowSystem.messagingTimeout)
        guard let windows = AXWindowSystem.copyElements(app, kAXWindowsAttribute) else {
            return .failed("Couldn't switch this app's windows.")
        }
        guard windows.count >= 2 else {
            return .failed("This app has only one window.")
        }
        let targetWindowID: CGWindowID?
        if case .windowID(let id) = key.token {
            targetWindowID = id
        } else {
            targetWindowID = AXWindowSystem.windowID(of: element)
        }
        let index = windows.firstIndex(where: { CFEqual($0, element) })
            ?? targetWindowID.flatMap { id in
                windows.firstIndex(where: { AXWindowSystem.windowID(of: $0) == id })
            }
        guard let index else {
            return .failed("Couldn't switch this app's windows.")
        }
        let count = windows.count
        let nextIndex = step == .next ? (index + 1) % count : (index - 1 + count) % count
        let selected = windows[nextIndex]
        AXUIElementSetMessagingTimeout(selected, AXWindowSystem.messagingTimeout)

        _ = AXUIElementSetAttributeValue(selected, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        let raiseError = AXUIElementPerformAction(selected, kAXRaiseAction as CFString)
        let mainError = AXUIElementSetAttributeValue(selected, kAXMainAttribute as CFString, kCFBooleanTrue)
        let focusError = AXUIElementSetAttributeValue(selected, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        if let running = NSRunningApplication(processIdentifier: key.pid) {
            _ = running.activate(options: [.activateAllWindows])
        }
        guard raiseError == .success, mainError == .success, focusError == .success else {
            return .failed("Couldn't switch this app's windows.")
        }
        return .succeeded(.applied)
    }

    private func minimizeDisplay(_ displayID: DisplayID) -> OperationOutcome {
        let layout = ScreenGeometry.displayLayout()
        let selfPID = ProcessInfo.processInfo.processIdentifier
        let apps = NSWorkspace.shared.runningApplications.filter { app in
            app.activationPolicy == .regular && app.processIdentifier != selfPID && !app.isTerminated
        }

        var minimizedCount = 0
        var sawFailure = false

        for app in apps {
            let appElement = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(appElement, AXWindowSystem.messagingTimeout)
            guard let windows = AXWindowSystem.copyElements(appElement, kAXWindowsAttribute) else {
                continue
            }
            for window in windows {
                AXUIElementSetMessagingTimeout(window, AXWindowSystem.messagingTimeout)
                if AXWindowSystem.copyBool(window, kAXMinimizedAttribute as CFString) == true {
                    continue
                }
                guard let frame = AXWindowSystem.frame(of: window) else {
                    sawFailure = true
                    continue
                }
                guard layout.display(forWindow: frame)?.id == displayID else { continue }
                let error = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
                if error == .success {
                    minimizedCount += 1
                } else {
                    sawFailure = true
                }
            }
        }

        if minimizedCount == 0 && sawFailure {
            return .failed("Couldn't minimize the windows on this display.")
        }
        return .succeeded(.minimized(count: minimizedCount))
    }

    private func sendDesktopKey(_ step: Step) -> OperationOutcome {
        guard CGPreflightPostEventAccess() else {
            return .failed(
                "Vela needs permission to send keyboard shortcuts. Turn Vela on in System Settings › Privacy & Security › Accessibility."
            )
        }
        let keyCode = CGKeyCode(step == .next ? 124 : 123)
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: false) else {
            return .failed("Couldn't send the Mission Control shortcut.")
        }
        down.flags = .maskControl
        up.flags = .maskControl
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return .succeeded(.applied)
    }
}
