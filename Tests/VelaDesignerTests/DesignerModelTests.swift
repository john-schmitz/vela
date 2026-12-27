import Foundation
import Testing
import VelaCore
@testable import VelaDesigner

@MainActor
private final class FakeConfigStore: ConfigPersisting {
    let directoryURL: URL
    let fileURL: URL
    let backupURL: URL

    var loadResult: (load: ConfigLoad, created: Bool)
    var rawBytes: Data?
    var backupError: ConfigApplyError?
    var writeError: ConfigApplyError?

    private(set) var loadCalls = 0
    private(set) var writes: [Config] = []
    private(set) var writeAttempts = 0
    private(set) var backupCalls = 0
    private(set) var events: [String] = []

    init(
        fileURL: URL,
        loadResult: (load: ConfigLoad, created: Bool),
        rawBytes: Data? = nil,
        backupError: ConfigApplyError? = nil,
        writeError: ConfigApplyError? = nil
    ) {
        self.fileURL = fileURL
        directoryURL = fileURL.deletingLastPathComponent()
        backupURL = directoryURL.appendingPathComponent(
            fileURL.lastPathComponent + ".bak",
            isDirectory: false
        )
        self.loadResult = loadResult
        self.rawBytes = rawBytes
        self.backupError = backupError
        self.writeError = writeError
    }

    var displayPath: String { fileURL.path }

    func loadOrCreateDefault() -> (load: ConfigLoad, created: Bool) {
        loadCalls += 1
        return loadResult
    }

    func read() -> Data? {
        rawBytes
    }

    func backupBeforeSanitizedWrite() -> ConfigApplyError? {
        backupCalls += 1
        events.append("backup")
        return backupError
    }

    func write(_ config: Config) -> ConfigApplyError? {
        writeAttempts += 1
        events.append("write")
        if let writeError {
            return writeError
        }
        writes.append(config)
        return nil
    }
}

@MainActor
@Suite("Designer model")
struct DesignerModelTests {
    private func makeStore(
        config: Config = .default,
        warnings: [ConfigWarning] = [],
        created: Bool = false,
        fileExists: Bool = false,
        rawBytes: Data? = nil,
        backupError: ConfigApplyError? = nil,
        writeError: ConfigApplyError? = nil
    ) -> FakeConfigStore {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("vela-designer-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileURL = directory.appendingPathComponent("config.json")
        if fileExists {
            FileManager.default.createFile(atPath: fileURL.path, contents: Data())
        }
        return FakeConfigStore(
            fileURL: fileURL,
            loadResult: (ConfigLoad(config: config, warnings: warnings), created),
            rawBytes: rawBytes,
            backupError: backupError,
            writeError: writeError
        )
    }

    private func makeModel(store: FakeConfigStore) -> DesignerModel {
        DesignerModel(store: store)
    }

    private func field(_ path: String, in model: DesignerModel) throws -> DesignEditField {
        try #require(model.designFields.first { $0.path == path })
    }

    private func customDraft(id: String = "notes-corner", title: String = "Notes Corner") -> CustomCommandDraft {
        CustomCommandDraft(
            id: id,
            title: title,
            frame: CustomFrame(
                x: .fraction(0, offset: 0),
                y: .fraction(0, offset: 0),
                width: .pixels(400),
                height: .pixels(300)
            )
        )
    }

    // MARK: - Init messages

    @Test func initCreatedDefaultMessage() {
        let store = makeStore(created: true)
        let model = makeModel(store: store)

        #expect(model.config == .default)
        #expect(model.statusMessage == "Created a new config with Vela's defaults.")
        #expect(model.errorMessage == nil)
        #expect(model.warnings.isEmpty)
        #expect(!model.isDirty)
        #expect(!model.canUndo)
        #expect(!model.canRedo)
    }

    @Test func initCleanLoadMessage() {
        let loaded = Config(hotkey: .controlSpace, halfRepeat: .cycle)
        let store = makeStore(config: loaded)
        let model = makeModel(store: store)

        #expect(model.config == loaded)
        #expect(model.statusMessage == "Config loaded.")
        #expect(model.errorMessage == nil)
        #expect(model.warnings.isEmpty)
        #expect(!model.isDirty)
    }

    @Test func initWithWarningsMessage() {
        let single = [ConfigWarning(path: "hotkey", message: "Unknown hotkey.")]
        let oneModel = makeModel(store: makeStore(warnings: single))
        #expect(oneModel.statusMessage == "Loaded with 1 warning. Saving will preserve a backup first.")
        #expect(oneModel.warnings == single)
        #expect(oneModel.errorMessage == nil)
        #expect(!oneModel.isDirty)

        let two = single + [ConfigWarning(path: "design", message: "Ignored value.")]
        let twoModel = makeModel(store: makeStore(warnings: two))
        #expect(twoModel.statusMessage == "Loaded with 2 warnings. Saving will preserve a backup first.")
        #expect(twoModel.warnings == two)
    }

    @Test func revealUsesInjectedHandler() {
        let store = makeStore()
        var reveals = 0
        let model = DesignerModel(store: store, reveal: { reveals += 1 })

        model.revealConfig()

        #expect(reveals == 1)
    }

    // MARK: - Unified mutations and dirty tracking

    @Test func mutationsUpdateConfigAndDirtyState() throws {
        let model = makeModel(store: makeStore())
        #expect(!model.isDirty)

        model.setHotkey(.controlSpace)
        #expect(model.config.hotkey == .controlSpace)
        #expect(model.isDirty)
        #expect(model.canUndo)

        model.setHalfRepeat(.nextDisplay)
        #expect(model.config.halfRepeat == .nextDisplay)

        let widthField = try field("design.panel.width", in: model)
        #expect(model.apply(.number(480), to: widthField))
        #expect(model.config.design.panel.width == 480)
        #expect(!model.apply(.number(10), to: widthField))
        #expect(model.config.design.panel.width == 480)

        model.setCommand(.leftHalf, disabled: true)
        #expect(model.config.disabledCommands.contains(.leftHalf))
        model.setCommand(.leftHalf, disabled: false)
        #expect(!model.config.disabledCommands.contains(.leftHalf))

        let warnings = model.upsertCustomCommand(customDraft(), replacing: nil)
        #expect(warnings.isEmpty)
        let notes = try #require(model.config.customCommands.first { $0.id.rawValue == "notes-corner" })
        #expect(notes.title == "Notes Corner")

        model.deleteCustomCommand(notes.id)
        #expect(model.config.customCommands.isEmpty)

        model.addOverride(for: .leftHalf)
        #expect(model.config.design.commands.overrides[.leftHalf] != nil)
        #expect(model.setOverrideSymbol("star", for: .leftHalf))
        #expect(model.config.design.commands.overrides[.leftHalf]?.symbol == "star")
        model.setOverrideColor(DesignColor(red: 0.2, green: 0.3, blue: 0.4, alpha: 1), for: .leftHalf)
        #expect(model.config.design.commands.overrides[.leftHalf]?.color == DesignColor(red: 0.2, green: 0.3, blue: 0.4, alpha: 1))
        model.resetOverride(for: .leftHalf)
        #expect(model.config.design.commands.overrides[.leftHalf] == nil)
    }

    @Test func invalidCustomCommandDoesNotMutateOrRecordUndo() {
        let model = makeModel(store: makeStore())
        let warnings = model.upsertCustomCommand(customDraft(id: "", title: ""), replacing: nil)

        #expect(!warnings.isEmpty)
        #expect(model.config == .default)
        #expect(!model.isDirty)
        #expect(!model.canUndo)
    }

    @Test func noOpMutationsDoNotRecordUndo() {
        let model = makeModel(store: makeStore())

        model.setHotkey(.optionSpace)
        model.setHalfRepeat(.snap)
        model.setCommand(.leftHalf, disabled: false)
        model.deleteCustomCommand(.leftHalf)
        model.resetOverride(for: .leftHalf)

        #expect(!model.isDirty)
        #expect(!model.canUndo)
    }

    // MARK: - Undo / redo

    @Test func undoAndRedoAcrossEveryMutationType() throws {
        let model = makeModel(store: makeStore())
        var snapshots = [model.config]

        model.setHotkey(.commandSpace)
        snapshots.append(model.config)
        model.setHalfRepeat(.cycle)
        snapshots.append(model.config)
        let widthField = try field("design.panel.width", in: model)
        #expect(model.apply(.number(500), to: widthField))
        snapshots.append(model.config)
        model.setCommand(.leftHalf, disabled: true)
        snapshots.append(model.config)
        #expect(model.upsertCustomCommand(customDraft(), replacing: nil).isEmpty)
        snapshots.append(model.config)
        let notesID = try #require(CommandID("notes-corner"))
        model.deleteCustomCommand(notesID)
        snapshots.append(model.config)
        model.addOverride(for: .leftHalf)
        snapshots.append(model.config)
        #expect(model.setOverrideSymbol("star", for: .leftHalf))
        snapshots.append(model.config)
        model.setOverrideColor(DesignColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 1), for: .leftHalf)
        snapshots.append(model.config)
        model.resetOverride(for: .leftHalf)
        snapshots.append(model.config)

        #expect(snapshots.count > 2)
        for index in stride(from: 1, to: snapshots.count, by: 1) {
            #expect(snapshots[index] != snapshots[index - 1])
        }

        for index in stride(from: snapshots.count - 2, through: 0, by: -1) {
            #expect(model.canUndo)
            model.undo()
            #expect(model.config == snapshots[index])
            #expect(model.statusMessage == "Undid last change.")
        }
        #expect(!model.canUndo)
        #expect(model.canRedo)

        for index in 1..<snapshots.count {
            #expect(model.canRedo)
            model.redo()
            #expect(model.config == snapshots[index])
            #expect(model.statusMessage == "Redid change.")
        }
        #expect(!model.canRedo)
        #expect(model.canUndo)
    }

    @Test func editingAfterUndoClearsRedoStack() {
        let model = makeModel(store: makeStore())
        model.setHotkey(.controlSpace)
        model.setHalfRepeat(.nextDisplay)
        #expect(model.canRedo == false)

        model.undo()
        #expect(model.config.halfRepeat == .snap)
        #expect(model.canRedo)

        model.setCommand(.leftHalf, disabled: true)
        #expect(!model.canRedo)
        #expect(model.config.disabledCommands.contains(.leftHalf))

        model.redo()
        #expect(model.config.disabledCommands.contains(.leftHalf))
        #expect(model.config.halfRepeat == .snap)
    }

    @Test func undoAndRedoAreNoOpsWhenStacksAreEmpty() {
        let model = makeModel(store: makeStore())
        model.undo()
        model.redo()
        #expect(model.config == .default)
        #expect(model.statusMessage == "Config loaded.")
        #expect(!model.canUndo)
        #expect(!model.canRedo)
    }

    @Test func undoClearsTransientErrorMessage() {
        let store = makeStore(writeError: .writeFailed("Disk full."))
        let model = makeModel(store: store)
        model.setHotkey(.controlSpace)
        model.save()
        #expect(model.errorMessage == ConfigApplyError.writeFailed("Disk full.").message)
        #expect(model.isDirty)

        model.undo()
        #expect(model.config.hotkey == .optionSpace)
        #expect(model.errorMessage == nil)
        #expect(model.statusMessage == "Undid last change.")
    }

    @Test func coalescedApplyCollapsesConsecutiveEditsIntoOneUndoStep() throws {
        let model = makeModel(store: makeStore())
        let widthField = try field("design.panel.width", in: model)
        let initial = model.config

        #expect(model.apply(.number(700), to: widthField, coalesceKey: "width-drag"))
        #expect(model.apply(.number(720), to: widthField, coalesceKey: "width-drag"))
        #expect(model.apply(.number(760), to: widthField, coalesceKey: "width-drag"))

        #expect(model.config.design.panel.width == 760)
        model.undo()
        #expect(model.config == initial)
        #expect(!model.canUndo)
        #expect(model.canRedo)

        model.redo()
        #expect(model.config.design.panel.width == 760)
    }

    @Test func beginAndEndCoalescingUndoGroupsSliderDrag() throws {
        let model = makeModel(store: makeStore())
        let widthField = try field("design.panel.width", in: model)
        let initial = model.config

        model.beginCoalescingUndo(key: "width-drag")
        #expect(model.apply(.number(700), to: widthField))
        #expect(model.apply(.number(740), to: widthField))
        #expect(model.apply(.number(780), to: widthField))
        model.endCoalescingUndo()

        #expect(model.config.design.panel.width == 780)
        model.undo()
        #expect(model.config == initial)
        #expect(!model.canUndo)

        // A new drag with the same key records a fresh snapshot.
        model.beginCoalescingUndo(key: "width-drag")
        #expect(model.apply(.number(820), to: widthField))
        #expect(model.apply(.number(860), to: widthField))
        model.endCoalescingUndo()
        #expect(model.canUndo)
        model.undo()
        #expect(model.config == initial)
        #expect(!model.canUndo)
    }

    @Test func differentCoalesceKeysEachRecordUndo() throws {
        let model = makeModel(store: makeStore())
        let widthField = try field("design.panel.width", in: model)
        let initial = model.config

        #expect(model.apply(.number(700), to: widthField, coalesceKey: "width"))
        #expect(model.apply(.number(720), to: widthField, coalesceKey: "width"))
        #expect(model.apply(.number(24), to: try field("design.panel.cornerRadius", in: model), coalesceKey: "radius"))

        model.undo()
        #expect(model.config.design.panel.width == 720)
        #expect(model.config.design.panel.cornerRadius == 18)
        model.undo()
        #expect(model.config == initial)
        #expect(!model.canUndo)
    }

    // MARK: - Section and prefix resets

    @Test func resetSectionAndModifiedCountsAndUndo() throws {
        let model = makeModel(store: makeStore())
        let panel = try #require(model.designSections.first { $0.key == "panel" })
        let widthField = try field("design.panel.width", in: model)
        let radiusField = try field("design.panel.cornerRadius", in: model)
        let borderWidthField = try field("design.panel.border.width", in: model)

        #expect(model.modifiedDesignFieldCount == 0)
        #expect(model.modifiedFieldCount(in: panel) == 0)

        #expect(model.apply(.number(480), to: widthField))
        #expect(model.apply(.number(40), to: radiusField))
        #expect(model.apply(.number(3), to: borderWidthField))
        #expect(model.modifiedFieldCount(in: panel) == 3)
        #expect(model.modifiedDesignFieldCount == 3)
        let customized = model.config

        model.resetSection(panel)
        #expect(model.config.design.panel.width == 680)
        #expect(model.config.design.panel.cornerRadius == 18)
        #expect(model.config.design.panel.border.width == 1)
        #expect(model.modifiedFieldCount(in: panel) == 0)
        #expect(model.modifiedDesignFieldCount == 0)

        model.undo()
        #expect(model.config == customized)
        #expect(model.config.design.panel.width == 480)
        #expect(model.config.design.panel.cornerRadius == 40)
        #expect(model.config.design.panel.border.width == 3)
        #expect(model.modifiedFieldCount(in: panel) == 3)
    }

    @Test func resetSectionWithoutChangesDoesNotRecordUndo() throws {
        let model = makeModel(store: makeStore())
        let panel = try #require(model.designSections.first { $0.key == "panel" })

        model.resetSection(panel)
        model.resetPrefix(panel.path)

        #expect(model.config == .default)
        #expect(!model.canUndo)
        #expect(!model.isDirty)
    }

    @Test func resetPrefixResetsOnlyMatchingFieldsAndIsUndoable() throws {
        let model = makeModel(store: makeStore())
        let widthField = try field("design.panel.width", in: model)
        let borderWidthField = try field("design.panel.border.width", in: model)
        let paletteField = try field("design.palette.primaryText", in: model)
        let customColor = DesignColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1)

        #expect(model.apply(.number(520), to: widthField))
        #expect(model.apply(.number(4), to: borderWidthField))
        #expect(model.apply(.color(customColor), to: paletteField))
        let customized = model.config

        model.resetPrefix("design.panel.border")
        #expect(model.config.design.panel.border.width == 1)
        #expect(model.config.design.panel.width == 520)
        #expect(model.config.design.palette.primaryText == customColor)
        #expect(model.modifiedDesignFieldCount == 2)

        model.undo()
        #expect(model.config == customized)
        #expect(model.config.design.panel.border.width == 4)

        model.resetPrefix("design.panel")
        #expect(model.config.design.panel.width == 680)
        #expect(model.config.design.panel.border.width == 1)
        #expect(model.config.design.palette.primaryText == customColor)
        #expect(model.modifiedDesignFieldCount == 1)
    }

    @Test func resetFieldIsUndoable() throws {
        let model = makeModel(store: makeStore())
        let widthField = try field("design.panel.width", in: model)

        #expect(model.apply(.number(520), to: widthField))
        model.reset(widthField)
        #expect(model.config.design.panel.width == 680)

        model.undo()
        #expect(model.config.design.panel.width == 520)
        model.undo()
        #expect(model.config.design.panel.width == 680)
        #expect(!model.canUndo)
    }

    @Test func designerCategoriesCoverEverySchemaSectionDynamically() {
        let model = makeModel(store: makeStore())

        #expect(!model.designSections.isEmpty)
        let designCategories = model.designSections.map(DesignerCategory.init(section:))
        #expect(designCategories.count == model.designSections.count)
        #expect(Set(designCategories).count == designCategories.count)
        #expect(Set(designCategories.map(\.id)).count == designCategories.count)

        for section in model.designSections {
            let category = DesignerCategory(section: section)
            #expect(category.id == "design.\(section.key)")
            let resolved = category.section(in: model.designSections)
            #expect(resolved == section)
            #expect(resolved?.title == section.title)
            #expect(resolved?.symbol == section.symbol)
            #expect(!LauncherDesignEditing.fields(in: section).isEmpty)
        }

        for category in DesignerCategory.configurationCategories {
            #expect(category.section(in: model.designSections) == nil)
        }
        let allCategories = DesignerCategory.configurationCategories + designCategories
        let allIDs = allCategories.map(\.id)
        #expect(Set(allIDs).count == allIDs.count)
    }

    @Test func fieldGroupResetPrefixResetsNestedResultsRowGroupAndIsUndoable() throws {
        let model = makeModel(store: makeStore())
        let rowHeight = try field("design.results.row.height", in: model)
        let rowRadius = try field("design.results.row.cornerRadius", in: model)
        let listPadding = try field("design.results.list.horizontalPadding", in: model)

        let group = DesignerFieldGroup(path: "results.row", fields: [rowHeight, rowRadius])
        #expect(group.resetPrefix == "design.results.row")
        #expect(DesignerFieldGroup(path: "", fields: []).resetPrefix == "design")

        #expect(model.apply(.number(72), to: rowHeight))
        #expect(model.apply(.number(24), to: rowRadius))
        #expect(model.apply(.number(20), to: listPadding))
        let customized = model.config

        model.resetPrefix(group.resetPrefix)
        #expect(model.config.design.results.row.height == 50)
        #expect(model.config.design.results.row.cornerRadius == 10)
        #expect(model.config.design.results.list.horizontalPadding == 20)
        #expect(model.modifiedDesignFieldCount == 1)

        model.undo()
        #expect(model.config == customized)
        #expect(model.modifiedDesignFieldCount == 3)
    }

    // MARK: - Design JSON export / import

    @Test func exportDefaultDesignJSONIsEmptyObject() throws {
        let model = makeModel(store: makeStore())
        let json = model.exportDesignJSON()
        let object = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        #expect(object.isEmpty)
        #expect(json.filter { !$0.isWhitespace } == "{}")
        #expect(!model.isDirty)
    }

    @Test func exportThenImportAppliesDesignOnlyAndIsUndoable() throws {
        let source = makeModel(store: makeStore())
        let widthField = try field("design.panel.width", in: source)
        let warningField = try field("design.palette.warning", in: source)
        #expect(source.apply(.number(760), to: widthField))
        let accent = DesignColor(red: 0.9, green: 0.1, blue: 0.2, alpha: 1)
        #expect(source.apply(.color(accent), to: warningField))
        let exported = source.exportDesignJSON()

        let command = try #require(
            try? CustomCommandRules.makeCommand(customDraft(), against: .default).get()
        )
        let baseConfig = Config(
            hotkey: .controlSpace,
            halfRepeat: .cycle,
            customCommands: [command],
            disabledCommands: [.leftHalf]
        )
        let target = makeModel(store: makeStore(config: baseConfig))
        #expect(!target.isDirty)
        #expect(!target.canUndo)

        #expect(target.importDesignJSON(exported))
        #expect(target.config.design == source.config.design)
        #expect(target.config.hotkey == .controlSpace)
        #expect(target.config.halfRepeat == .cycle)
        #expect(target.config.customCommands == [command])
        #expect(target.config.disabledCommands == [.leftHalf])
        #expect(target.isDirty)
        #expect(target.canUndo)
        #expect(target.statusMessage == "Imported design JSON.")
        #expect(target.errorMessage == nil)

        target.undo()
        #expect(target.config == baseConfig)
        #expect(!target.isDirty)
    }

    @Test func importMalformedDesignJSONLeavesConfigUntouched() {
        let model = makeModel(store: makeStore())
        let before = model.config

        #expect(!model.importDesignJSON("{not valid json"))
        #expect(model.config == before)
        #expect(!model.isDirty)
        #expect(!model.canUndo)
        #expect(model.statusMessage == nil)
        let error = model.errorMessage ?? ""
        #expect(error.contains("Design JSON isn't valid JSON."))
    }

    @Test func importDesignJSONWithPartialWarningsAppliesValidTokens() {
        let model = makeModel(store: makeStore())
        let json = #"{"panel":{"width":760,"height":999999}}"#

        #expect(model.importDesignJSON(json))
        #expect(model.config.design.panel.width == 760)
        #expect(model.config.design.panel.height == LauncherDesign.default.panel.height)
        #expect(model.isDirty)
        #expect(model.canUndo)
        #expect(model.errorMessage == nil)
        let status = model.statusMessage ?? ""
        #expect(status.contains("1 warning"))
    }

    // MARK: - Revert

    @Test func revertRestoresLastSavedConfigAndIsUndoable() {
        let model = makeModel(store: makeStore())
        model.setHotkey(.controlSpace)
        model.setHalfRepeat(.cycle)
        let edited = model.config
        #expect(model.isDirty)
        #expect(model.canUndo)

        model.revertUnsavedChanges()
        #expect(model.config == .default)
        #expect(!model.isDirty)
        #expect(model.statusMessage == "Reverted unsaved changes.")
        #expect(model.errorMessage == nil)
        #expect(model.canUndo)
        #expect(!model.canRedo)

        model.undo()
        #expect(model.config == edited)
        #expect(model.isDirty)
        #expect(model.statusMessage == "Undid last change.")

        model.redo()
        #expect(model.config == .default)
        #expect(!model.isDirty)
    }

    @Test func revertWhenCleanDoesNothing() {
        let model = makeModel(store: makeStore())

        model.revertUnsavedChanges()

        #expect(model.config == .default)
        #expect(!model.canUndo)
        #expect(model.statusMessage == "Config loaded.")
    }

    // MARK: - Save

    @Test func saveWritesConfigAndClearsDirtyState() {
        let store = makeStore()
        let model = makeModel(store: store)
        model.setHotkey(.controlSpace)
        let edited = model.config

        model.save()

        #expect(store.writes == [edited])
        #expect(!model.isDirty)
        #expect(model.warnings.isEmpty)
        #expect(model.errorMessage == nil)
        #expect(model.statusMessage == "Config saved.")
        #expect(store.backupCalls == 0)
    }

    @Test func saveWithoutChangesDoesNotWrite() {
        let store = makeStore()
        let model = makeModel(store: store)

        model.save()

        #expect(store.writes.isEmpty)
        #expect(store.writeAttempts == 0)
        #expect(model.statusMessage == "No unsaved changes.")
        #expect(model.errorMessage == nil)
    }

    @Test func saveAfterLoadingWithWarningsBacksUpBeforeWriting() {
        let warning = ConfigWarning(path: "hotkey", message: "Unknown hotkey.")
        let store = makeStore(warnings: [warning])
        let model = makeModel(store: store)
        model.setHotkey(.controlSpace)
        let edited = model.config

        model.save()

        #expect(store.events == ["backup", "write"])
        #expect(store.backupCalls == 1)
        #expect(store.writes == [edited])
        #expect(!model.isDirty)
        #expect(model.warnings.isEmpty)
        #expect(model.errorMessage == nil)
        #expect(model.statusMessage == "Config saved. The previous file was backed up before sanitized values were written.")
    }

    @Test func saveAbortsWhenBackupFails() {
        let warning = ConfigWarning(path: "hotkey", message: "Unknown hotkey.")
        let store = makeStore(warnings: [warning], backupError: .writeFailed("Backup failed."))
        let model = makeModel(store: store)
        model.setHotkey(.controlSpace)

        model.save()

        #expect(store.backupCalls == 1)
        #expect(store.writeAttempts == 0)
        #expect(store.writes.isEmpty)
        #expect(model.isDirty)
        #expect(model.warnings == [warning])
        #expect(model.errorMessage == ConfigApplyError.writeFailed("Backup failed.").message)
        #expect(model.statusMessage == nil)
    }

    @Test func saveWriteFailureKeepsDirtyStateAndError() {
        let store = makeStore(writeError: .writeFailed("Disk full."))
        let model = makeModel(store: store)
        model.setHotkey(.controlSpace)
        let edited = model.config

        model.save()

        #expect(store.writeAttempts == 1)
        #expect(store.writes.isEmpty)
        #expect(model.isDirty)
        #expect(model.config == edited)
        #expect(model.errorMessage == ConfigApplyError.writeFailed("Disk full.").message)
        #expect(model.statusMessage == nil)
        #expect(model.warnings.isEmpty)
    }

    // MARK: - Reload

    @Test func reloadValidFileUpdatesConfigAndClearsHistory() throws {
        let reloaded = Config(hotkey: .controlSpace, halfRepeat: .cycle)
        let data = ConfigCodec.encode(reloaded)
        let store = makeStore(fileExists: true, rawBytes: data)
        let model = makeModel(store: store)
        model.setHotkey(.commandSpace)
        #expect(model.isDirty)
        #expect(model.canUndo)

        model.reload()

        #expect(model.config == reloaded)
        #expect(model.config.hotkey == .controlSpace)
        #expect(!model.isDirty)
        #expect(model.warnings.isEmpty)
        #expect(model.errorMessage == nil)
        #expect(model.statusMessage == "Config reloaded.")
        #expect(!model.canUndo)
        #expect(!model.canRedo)
        #expect(store.loadCalls == 1)
    }

    @Test func reloadValidFileWithWarningsReportsSummary() {
        let json = Data(#"{"hotkey":"not-a-real-hotkey"}"#.utf8)
        let store = makeStore(fileExists: true, rawBytes: json)
        let model = makeModel(store: store)

        model.reload()

        #expect(model.config == .default)
        #expect(model.warnings.count == 1)
        #expect(model.errorMessage == nil)
        #expect(model.statusMessage == "Config reloaded with 1 warning. See Settings.")
        #expect(!model.isDirty)
    }

    @Test func reloadCorruptJSONKeepsDraftAndReportsError() {
        let store = makeStore(fileExists: true, rawBytes: Data("{not valid json".utf8))
        let model = makeModel(store: store)
        model.setHotkey(.commandSpace)
        let draft = model.config
        #expect(model.isDirty)
        #expect(model.canUndo)

        model.reload()

        #expect(model.config == draft)
        #expect(model.isDirty)
        #expect(model.canUndo)
        #expect(model.errorMessage == "Config isn't valid JSON.")
        #expect(model.statusMessage == nil)
    }

    @Test func reloadNonObjectRootKeepsDraft() {
        let store = makeStore(fileExists: true, rawBytes: Data("[]".utf8))
        let model = makeModel(store: store)
        model.setHotkey(.controlSpace)

        model.reload()

        #expect(model.config.hotkey == .controlSpace)
        #expect(model.isDirty)
        #expect(model.errorMessage == "Config must be a JSON object.")
        #expect(model.statusMessage == nil)
    }

    @Test func reloadUnreadableFileKeepsDraft() {
        let store = makeStore(fileExists: true, rawBytes: nil)
        let model = makeModel(store: store)
        model.setHotkey(.controlSpace)

        model.reload()

        #expect(model.config.hotkey == .controlSpace)
        #expect(model.isDirty)
        #expect(model.errorMessage == "Couldn't read config.json.")
        #expect(model.statusMessage == nil)
    }

    @Test func reloadMissingFileFallsBackToLoadOrCreateDefault() {
        let recreated = Config(hotkey: .controlSpace)
        let store = makeStore(config: recreated, created: true, fileExists: false)
        let model = makeModel(store: store)
        model.setHotkey(.commandSpace)
        model.setHalfRepeat(.cycle)
        #expect(model.isDirty)
        #expect(model.canUndo)

        model.reload()

        #expect(store.loadCalls == 2)
        #expect(model.config == recreated)
        #expect(!model.isDirty)
        #expect(model.errorMessage == nil)
        #expect(model.statusMessage == "The missing config was recreated with Vela's defaults.")
        #expect(!model.canUndo)
        #expect(!model.canRedo)
    }
}
