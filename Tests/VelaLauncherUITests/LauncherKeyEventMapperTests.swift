import AppKit
import Testing
import VelaCore
@testable import VelaLauncherUI

@Suite("Launcher key event mapping")
struct LauncherKeyEventMapperTests {
    @Test func mapsArrowAndCommitKeys() {
        #expect(
            LauncherKeyEventMapper.map(keyCode: 126, modifiers: [], hasMarkedText: false)
                == .moveSelection(.up)
        )
        #expect(
            LauncherKeyEventMapper.map(keyCode: 125, modifiers: [], hasMarkedText: false)
                == .moveSelection(.down)
        )
        #expect(
            LauncherKeyEventMapper.map(keyCode: 36, modifiers: [], hasMarkedText: false)
                == .submit
        )
        #expect(
            LauncherKeyEventMapper.map(keyCode: 76, modifiers: [], hasMarkedText: false)
                == .submit
        )
        #expect(
            LauncherKeyEventMapper.map(keyCode: 53, modifiers: [], hasMarkedText: false)
                == .escape
        )
    }

    @Test func allowsModifiersOtherThanCommandControlAndOption() {
        #expect(
            LauncherKeyEventMapper.map(keyCode: 126, modifiers: [.shift], hasMarkedText: false)
                == .moveSelection(.up)
        )
        #expect(
            LauncherKeyEventMapper.map(keyCode: 125, modifiers: [.shift], hasMarkedText: false)
                == .moveSelection(.down)
        )
        #expect(
            LauncherKeyEventMapper.map(
                keyCode: 36,
                modifiers: [.shift, .function, .capsLock],
                hasMarkedText: false
            ) == .submit
        )
    }

    @Test func rejectsCommandControlAndOptionModifiers() {
        for modifier: NSEvent.ModifierFlags in [.command, .control, .option] {
            #expect(
                LauncherKeyEventMapper.map(keyCode: 126, modifiers: modifier, hasMarkedText: false)
                    == nil
            )
            #expect(
                LauncherKeyEventMapper.map(keyCode: 125, modifiers: modifier, hasMarkedText: false)
                    == nil
            )
            #expect(
                LauncherKeyEventMapper.map(keyCode: 36, modifiers: modifier, hasMarkedText: false)
                    == nil
            )
            #expect(
                LauncherKeyEventMapper.map(keyCode: 76, modifiers: modifier, hasMarkedText: false)
                    == nil
            )
            #expect(
                LauncherKeyEventMapper.map(keyCode: 53, modifiers: modifier, hasMarkedText: false)
                    == nil
            )
        }
    }

    @Test func rejectsMappedKeysWhileInputHasMarkedText() {
        for keyCode: UInt16 in [126, 125, 36, 76, 53] {
            #expect(
                LauncherKeyEventMapper.map(keyCode: keyCode, modifiers: [], hasMarkedText: true)
                    == nil
            )
        }
    }

    @Test func rejectsUnmappedKeyCodes() {
        for keyCode: UInt16 in [0, 8, 12, 13, 49, 51, 123, 124] {
            #expect(
                LauncherKeyEventMapper.map(keyCode: keyCode, modifiers: [], hasMarkedText: false)
                    == nil
            )
        }
    }

    @Test func mapsNSEventUsingItsKeyCodeAndModifiers() throws {
        let returnEvent = try #require(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: [],
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                characters: "\r",
                charactersIgnoringModifiers: "\r",
                isARepeat: false,
                keyCode: 36
            )
        )
        #expect(LauncherKeyEventMapper.map(returnEvent, hasMarkedText: false) == .submit)
        #expect(LauncherKeyEventMapper.map(returnEvent, hasMarkedText: true) == nil)

        let commandUpEvent = try #require(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: [.command],
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                characters: "",
                charactersIgnoringModifiers: "",
                isARepeat: false,
                keyCode: 126
            )
        )
        #expect(LauncherKeyEventMapper.map(commandUpEvent, hasMarkedText: false) == nil)
    }
}
