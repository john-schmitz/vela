import AppKit
import VelaCore

public enum LauncherKeyEventMapper {
    public static func map(
        keyCode: UInt16,
        modifiers: NSEvent.ModifierFlags,
        hasMarkedText: Bool
    ) -> VelaEvent? {
        guard !hasMarkedText else { return nil }
        let blocked = modifiers.intersection([.command, .control, .option])
        guard blocked.isEmpty else { return nil }
        switch keyCode {
        case 126:
            return .moveSelection(.up)
        case 125:
            return .moveSelection(.down)
        case 36, 76:
            return .submit
        case 53:
            return .escape
        default:
            return nil
        }
    }

    public static func map(_ event: NSEvent, hasMarkedText: Bool) -> VelaEvent? {
        map(keyCode: event.keyCode, modifiers: event.modifierFlags, hasMarkedText: hasMarkedText)
    }
}
