import CoreGraphics
import Foundation
import Testing
import VelaCore

@MainActor
private final class FakeConfigPersisting: ConfigPersisting {
    let directoryURL: URL
    let fileURL: URL
    let backupURL: URL
    var storedData: Data?
    var didWrite = false

    init(data: Data?) {
        fileURL = URL(fileURLWithPath: "/tmp/vela-fake/config.json")
        directoryURL = fileURL.deletingLastPathComponent()
        backupURL = directoryURL.appendingPathComponent("config.json.bak")
        storedData = data
    }

    var displayPath: String { fileURL.path }

    func loadOrCreateDefault() -> (load: ConfigLoad, created: Bool) {
        (ConfigLoad(config: .default, warnings: []), false)
    }

    func read() -> Data? { storedData }

    func backupBeforeSanitizedWrite() -> ConfigApplyError? { nil }

    func write(_ config: Config) -> ConfigApplyError? {
        didWrite = true
        return nil
    }
}

@MainActor
@Suite("Config editing")
struct ConfigEditingTests {
    @Test func applySetCommandDisabledInsertsRemovesAndIsIdempotent() throws {
        let notes = Fixture.custom("notes-corner", title: "Notes Corner")
        let original = Config(hotkey: .controlSpace, customCommands: [notes], disabledCommands: [.leftHalf])

        let inserted = try #require(
            try? ConfigEditing.apply(.setCommandDisabled(.firstThird, true), to: original).get()
        )
        #expect(inserted.disabledCommands == [.leftHalf, .firstThird])
        #expect(inserted.hotkey == .controlSpace)
        #expect(inserted.customCommands == [notes])
        #expect(original.disabledCommands == [.leftHalf])

        let insertedAgain = try #require(
            try? ConfigEditing.apply(.setCommandDisabled(.firstThird, true), to: inserted).get()
        )
        #expect(insertedAgain.disabledCommands == [.leftHalf, .firstThird])

        let customDisabled = try #require(
            try? ConfigEditing.apply(.setCommandDisabled(notes.id, true), to: inserted).get()
        )
        #expect(customDisabled.disabledCommands == [.leftHalf, .firstThird, notes.id])

        let removed = try #require(
            try? ConfigEditing.apply(.setCommandDisabled(.firstThird, false), to: customDisabled).get()
        )
        #expect(removed.disabledCommands == [.leftHalf, notes.id])

        let removedAgain = try #require(
            try? ConfigEditing.apply(.setCommandDisabled(.firstThird, false), to: removed).get()
        )
        #expect(removedAgain.disabledCommands == [.leftHalf, notes.id])
    }

    @Test func applySetDesignReplacesDesignWithoutMutatingOriginal() throws {
        let decoded = ConfigCodec.decode(Data(#"{"design":{"panel":{"width":900}}}"#.utf8))
        #expect(decoded.warnings.isEmpty)
        let design = try #require(decoded.config?.design)
        #expect(design != LauncherDesign.default)

        let original = Config(
            hotkey: .optionShiftSpace,
            halfRepeat: .cycle,
            customCommands: [Fixture.custom("notes-corner", title: "Notes Corner")],
            disabledCommands: [.leftHalf]
        )
        let updated = try #require(try? ConfigEditing.apply(.setDesign(design), to: original).get())
        #expect(updated.design == design)
        #expect(updated.hotkey == original.hotkey)
        #expect(updated.halfRepeat == original.halfRepeat)
        #expect(updated.customCommands == original.customCommands)
        #expect(updated.disabledCommands == original.disabledCommands)
        #expect(original.design == LauncherDesign.default)
    }

    @Test func configWarningFormattedDetailAndDetails() {
        let bare = ConfigWarning(path: "", message: "Config isn't valid JSON.")
        let scoped = ConfigWarning(path: "hotkey", message: "Unknown hotkey 'hyper-space'. Using ⌥Space.")

        #expect(bare.formattedDetail == "Config isn't valid JSON.")
        #expect(scoped.formattedDetail == "hotkey: Unknown hotkey 'hyper-space'. Using ⌥Space.")

        let warnings = [bare, scoped]
        #expect(warnings.formattedDetails == [bare.formattedDetail, scoped.formattedDetail])
        #expect([ConfigWarning]().formattedDetails.isEmpty)
    }

    @Test func customFrameFormattedSummaryCoversPixelsFractionsAndOffsets() {
        let pixels = CustomFrame(
            x: .pixels(-12.5),
            y: .pixels(48),
            width: .pixels(400),
            height: .pixels(600)
        )
        #expect(pixels.formattedSummary == "x -12.5 pt · y 48 pt · 400 pt × 600 pt")

        let fractions = CustomFrame(
            x: .fraction(0, offset: 0),
            y: .fraction(0.5, offset: 0),
            width: .fraction(1, offset: 0),
            height: .fraction(1.0 / 3.0, offset: 0)
        )
        #expect(fractions.formattedSummary == "x 0% · y 50% · 100% × 33.33%")

        let offsets = CustomFrame(
            x: .fraction(0.25, offset: 10),
            y: .fraction(0.5, offset: -20),
            width: .fraction(0.6667, offset: 12.5),
            height: .fraction(1, offset: 0)
        )
        #expect(offsets.formattedSummary == "x 25% + 10 pt · y 50% - 20 pt · 66.67% + 12.5 pt × 100%")

        let decimals = CustomFrame(
            x: .pixels(12.3456),
            y: .pixels(12.344),
            width: .pixels(400.5),
            height: .pixels(1000.0)
        )
        #expect(decimals.formattedSummary == "x 12.35 pt · y 12.34 pt · 400.5 pt × 1000 pt")
    }

    @Test func configPersistingDecodeExistingOnRealStore() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("vela-config-editing-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let fileURL = directory.appendingPathComponent("config.json")
        let store = ConfigStore(fileURL: fileURL)

        let missing = store.decodeExisting()
        #expect(missing.config == nil)
        #expect(missing.warnings == [ConfigWarning(path: "", message: "Couldn't read config.json.")])
        #expect(!FileManager.default.fileExists(atPath: fileURL.path))

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let saved = Config(
            hotkey: .controlSpace,
            halfRepeat: .nextDisplay,
            customCommands: [Fixture.custom("notes-corner", title: "Notes Corner")],
            disabledCommands: [.firstThird]
        )
        try ConfigCodec.encode(saved).write(to: fileURL, options: .atomic)

        let valid = store.decodeExisting()
        #expect(valid.config == saved)
        #expect(valid.warnings.isEmpty)

        try Data("{".utf8).write(to: fileURL, options: .atomic)
        let malformed = store.decodeExisting()
        #expect(malformed.config == nil)
        #expect(malformed.warnings == [ConfigWarning(path: "", message: "Config isn't valid JSON.")])
    }

    @Test func configPersistingDecodeExistingUsesInjectedStorageWithoutWriting() throws {
        let saved = Config(hotkey: .controlOptionSpace)
        let fake = FakeConfigPersisting(data: ConfigCodec.encode(saved))
        let decoded = fake.decodeExisting()
        #expect(decoded.config == saved)
        #expect(decoded.warnings.isEmpty)
        #expect(!fake.didWrite)

        let missing = FakeConfigPersisting(data: nil)
        let missingResult = missing.decodeExisting()
        #expect(missingResult.config == nil)
        #expect(missingResult.warnings == [ConfigWarning(path: "", message: "Couldn't read config.json.")])
        #expect(!missing.didWrite)
    }
}
