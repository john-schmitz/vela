import AppKit
import Carbon
import VelaCore

struct HotkeyRegistration {
    fileprivate let hotKeyRef: EventHotKeyRef
    fileprivate let identifier: UInt32
}

/// Owns the Carbon hotkey event handler and however many registrations are live at once.
/// `register` never touches existing registrations, so a config transaction can keep the old
/// chord working until the new one is committed.
@MainActor
final class CarbonHotkeys {
    private var eventHandler: EventHandlerRef?
    private var onPress: (@MainActor () -> Void)?
    private var activeIdentifiers: Set<UInt32> = []
    private var nextIdentifier: UInt32 = 0

    func install(onPress: @escaping @MainActor () -> Void) {
        self.onPress = onPress
        guard eventHandler == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        var handler: EventHandlerRef?
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            carbonHotkeyHandler,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &handler
        )
        if status == noErr {
            eventHandler = handler
        }
    }

    func uninstall() {
        if let eventHandler {
            RemoveEventHandler(eventHandler)
            self.eventHandler = nil
        }
        onPress = nil
    }

    func register(_ preset: HotkeyPreset) -> HotkeyRegistration? {
        guard eventHandler != nil else { return nil }
        nextIdentifier += 1
        let identifier = nextIdentifier
        let chord = Self.chord(for: preset)
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: velaHotkeySignature, id: identifier)
        let status = RegisterEventHotKey(
            chord.keyCode,
            chord.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        guard status == noErr, let ref else { return nil }
        activeIdentifiers.insert(identifier)
        return HotkeyRegistration(hotKeyRef: ref, identifier: identifier)
    }

    func unregister(_ registration: HotkeyRegistration) {
        activeIdentifiers.remove(registration.identifier)
        UnregisterEventHotKey(registration.hotKeyRef)
    }

    fileprivate func handlePress(identifier: UInt32) {
        guard activeIdentifiers.contains(identifier) else { return }
        onPress?()
    }

    private static func chord(for preset: HotkeyPreset) -> (keyCode: UInt32, modifiers: UInt32) {
        let space = UInt32(kVK_Space)
        let option = UInt32(optionKey)
        let control = UInt32(controlKey)
        let shift = UInt32(shiftKey)
        let command = UInt32(cmdKey)
        switch preset {
        case .optionSpace:
            return (space, option)
        case .controlSpace:
            return (space, control)
        case .controlOptionSpace:
            return (space, control | option)
        case .optionShiftSpace:
            return (space, option | shift)
        case .optionCommandSpace:
            return (space, option | command)
        case .commandSpace:
            return (space, command)
        }
    }
}

private let velaHotkeySignature: OSType = 0x5645_4C41

private let carbonHotkeyHandler: EventHandlerUPP = { _, event, userData in
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }
    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr, hotKeyID.signature == velaHotkeySignature else { return status }
    let hotkeys = Unmanaged<CarbonHotkeys>.fromOpaque(userData).takeUnretainedValue()
    MainActor.assumeIsolated {
        hotkeys.handlePress(identifier: hotKeyID.id)
    }
    return noErr
}
