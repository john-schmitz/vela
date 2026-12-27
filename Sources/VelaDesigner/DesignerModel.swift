import Combine
import Foundation
import VelaCore
import VelaLauncherUI

/// Owns the designer's in-memory config. Editing never writes to disk; `save()` is the only
/// operation that replaces the config file.
@MainActor
final class DesignerModel: ObservableObject {
    @Published private(set) var config: Config {
        didSet { syncPreviewConfig() }
    }
    @Published var scene: DesignerScene = .defaultLauncher {
        didSet {
            inspectionSelection = nil
            guard !isSyncingScene, oldValue != scene else { return }
            previewSession.loadScene(scene)
        }
    }
    @Published var fieldFilter = ""
    @Published private(set) var inspectionSelection: LauncherDesignInspectionTarget?

    let previewSession: DesignerPreviewSession

    @Published private(set) var warnings: [ConfigWarning] {
        didSet { syncPreviewConfig() }
    }
    @Published private(set) var statusMessage: String?
    @Published private(set) var errorMessage: String?

    private static let maxUndoEntries = 100

    private let store: any ConfigPersisting
    private let revealHandler: () -> Void
    private var lastSavedConfig: Config
    private var loadedConfigHadWarnings: Bool

    private var undoStack: [Config] = []
    private var redoStack: [Config] = []
    private var activeCoalesceKey: String?
    private var lastCoalesceKey: String?
    private var isSyncingScene = false

    init(store: any ConfigPersisting, reveal: @escaping () -> Void = {}) {
        let result = store.loadOrCreateDefault()
        self.store = store
        self.revealHandler = reveal
        config = result.load.config
        lastSavedConfig = result.load.config
        warnings = result.load.warnings
        previewSession = DesignerPreviewSession(
            config: result.load.config,
            warnings: result.load.warnings,
            scene: .defaultLauncher
        )
        loadedConfigHadWarnings = !result.load.warnings.isEmpty
        if result.created {
            statusMessage = "Created a new config with Vela's defaults."
        } else if result.load.warnings.isEmpty {
            statusMessage = "Config loaded."
        } else {
            statusMessage = "Loaded with \(result.load.warnings.count) warning\(result.load.warnings.count == 1 ? "" : "s"). Saving will preserve a backup first."
        }
    }

    convenience init(configFile: URL? = nil) {
        let store = ConfigStore(fileURL: configFile)
        self.init(store: store, reveal: { store.reveal() })
    }

    var isDirty: Bool { config != lastSavedConfig }
    var configPath: String { store.displayPath }
    var configFileURL: URL { store.fileURL }
    var designFields: [DesignEditField] { LauncherDesignEditing.fields }
    var designSections: [DesignSection] { LauncherDesignEditing.sections }
    var catalog: CommandCatalog { CommandCatalog(custom: config.customCommands) }

    /// The live preview snapshot, including the current custom and disabled commands.
    var launcherView: LauncherView {
        previewSession.currentView
    }

    /// Loads an extended preview preset and keeps `scene` in sync without reloading it twice.
    func loadPreviewPreset(_ preset: DesignerPreviewPreset) {
        previewSession.loadPreset(preset)
        if scene != previewSession.scene {
            isSyncingScene = true
            scene = previewSession.scene
            isSyncingScene = false
        }
        inspectionSelection = nil
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var modifiedDesignFieldCount: Int {
        LauncherDesignEditing.modifiedFields(in: config.design).count
    }

    func modifiedFieldCount(in section: DesignSection) -> Int {
        LauncherDesignEditing.fields(in: section).filter {
            LauncherDesignEditing.isModified($0, in: config.design)
        }.count
    }

    func setHotkey(_ preset: HotkeyPreset) {
        applyConfigEdit(.setHotkey(preset))
    }

    func setHalfRepeat(_ mode: HalfRepeatMode) {
        applyConfigEdit(.setHalfRepeat(mode))
    }

    func value(for field: DesignEditField) -> DesignEditValue {
        field.value(in: config.design)
    }

    func inspect(_ target: LauncherDesignInspectionTarget) {
        fieldFilter = ""
        inspectionSelection = target
    }

    func clearInspection() {
        inspectionSelection = nil
    }

    /// Applies a descriptor value only when the core editor accepts it. Invalid intermediate text
    /// stays in the control and never reaches the config or preview.
    @discardableResult
    func apply(
        _ value: DesignEditValue,
        to field: DesignEditField,
        coalesceKey: String? = nil
    ) -> Bool {
        var design = config.design
        guard field.apply(value, to: &design) else { return false }
        commitDesign(design, coalesceKey: coalesceKey)
        clearErrorForEdit()
        return true
    }

    func reset(_ field: DesignEditField) {
        _ = apply(field.value(in: .default), to: field)
    }

    func resetSection(_ section: DesignSection) {
        var design = config.design
        guard LauncherDesignEditing.reset(section: section, in: &design) else { return }
        commitDesign(design)
    }

    func resetPrefix(_ prefix: String) {
        var design = config.design
        guard LauncherDesignEditing.reset(prefix: prefix, in: &design) else { return }
        commitDesign(design)
    }

    /// Design-only override JSON, suitable for sharing a theme without hotkeys or commands.
    func exportDesignJSON() -> String {
        String(decoding: LauncherDesignEditing.encodeOverridesJSON(config.design), as: UTF8.self)
    }

    /// Applies design-only JSON onto the current design as a single undoable edit. Malformed
    /// input never mutates the config and reports the decode warning in `errorMessage`.
    @discardableResult
    func importDesignJSON(_ text: String) -> Bool {
        let result = LauncherDesignEditing.decodeOverridesJSON(Data(text.utf8))
        guard let design = result.design else {
            errorMessage = result.warnings.formattedDetails.joined(separator: " ")
            statusMessage = nil
            return false
        }
        commitDesign(design)
        errorMessage = nil
        let warningCount = result.warnings.count
        if warningCount == 0 {
            statusMessage = "Imported design JSON."
        } else {
            statusMessage = "Imported design JSON with \(warningCount) warning\(warningCount == 1 ? "" : "s")."
        }
        return true
    }

    /// Returns the export payload while recording a concise status notice for a clipboard copy.
    @discardableResult
    func copyDesignJSON() -> String {
        let json = exportDesignJSON()
        errorMessage = nil
        statusMessage = "Copied design JSON."
        return json
    }

    func beginCoalescingUndo(key: String) {
        activeCoalesceKey = key
        lastCoalesceKey = nil
    }

    func endCoalescingUndo() {
        activeCoalesceKey = nil
        lastCoalesceKey = nil
    }

    func setCommand(_ id: CommandID, disabled: Bool) {
        applyConfigEdit(.setCommandDisabled(id, disabled))
    }

    /// Validates and stages a custom command. An empty result means success; no file I/O occurs.
    @discardableResult
    func upsertCustomCommand(
        _ draft: CustomCommandDraft,
        replacing originalID: CommandID?
    ) -> [ConfigWarning] {
        switch CustomCommandRules.makeCommand(draft, against: config, replacing: originalID) {
        case .failure(let warnings):
            return warnings
        case .success(let command):
            switch ConfigEditing.apply(
                .upsertCustomCommand(command, replacing: originalID),
                to: config
            ) {
            case .failure(let warnings):
                return warnings
            case .success(let updated):
                commitMutation(updated)
                return []
            }
        }
    }

    func deleteCustomCommand(_ id: CommandID) {
        switch ConfigEditing.apply(.deleteCustomCommand(id), to: config) {
        case .failure(let warnings):
            errorMessage = warnings.formattedDetails.joined(separator: "\n")
            statusMessage = nil
        case .success(let updated):
            commitMutation(updated)
        }
    }

    func addOverride(for id: CommandID) {
        guard config.design.commands.overrides[id] == nil else { return }
        let category = catalog[id]?.category
        let symbol = config.design.commands.accent(for: id, category: category).symbol
        setOverrideSymbol(symbol, for: id)
    }

    @discardableResult
    func setOverrideSymbol(_ symbol: String?, for id: CommandID) -> Bool {
        var design = config.design
        if let symbol {
            let trimmed = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count <= 64 else { return false }
            guard LauncherDesignEditing.setOverrideSymbol(trimmed, for: id, in: &design) else {
                return false
            }
        } else {
            LauncherDesignEditing.setOverrideSymbol(nil, for: id, in: &design)
        }
        commitDesign(design)
        return true
    }

    func setOverrideColor(_ color: DesignColor?, for id: CommandID) {
        var design = config.design
        guard LauncherDesignEditing.setOverrideColor(color, for: id, in: &design) else { return }
        commitDesign(design)
    }

    func resetOverride(for id: CommandID) {
        var design = config.design
        LauncherDesignEditing.resetOverride(for: id, in: &design)
        commitDesign(design)
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(config)
        config = previous
        activeCoalesceKey = nil
        lastCoalesceKey = nil
        errorMessage = nil
        statusMessage = "Undid last change."
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(config)
        if undoStack.count > Self.maxUndoEntries {
            undoStack.removeFirst(undoStack.count - Self.maxUndoEntries)
        }
        config = next
        activeCoalesceKey = nil
        lastCoalesceKey = nil
        errorMessage = nil
        statusMessage = "Redid change."
    }

    /// Restores the last successfully loaded or saved in-memory snapshot.
    func revertUnsavedChanges() {
        guard isDirty else { return }
        commitMutation(lastSavedConfig)
        errorMessage = nil
        statusMessage = "Reverted unsaved changes."
    }

    /// Reloads the real file and establishes a new dirty-state baseline. A corrupt or unreadable
    /// file is reported without discarding the current in-memory draft.
    func reload() {
        if FileManager.default.fileExists(atPath: store.fileURL.path) {
            let decoded = store.decodeExisting()
            guard let candidate = decoded.config else {
                let details = decoded.warnings.formattedDetails
                errorMessage = details.isEmpty
                    ? ConfigApplyError.validation(decoded.warnings).message
                    : details.joined(separator: "\n")
                statusMessage = nil
                return
            }
            config = candidate
            lastSavedConfig = candidate
            warnings = decoded.warnings
            loadedConfigHadWarnings = !decoded.warnings.isEmpty
            resetHistory()
            errorMessage = nil
            statusMessage = ConfigLoad(config: candidate, warnings: decoded.warnings).summary
            return
        }

        let result = store.loadOrCreateDefault()
        config = result.load.config
        lastSavedConfig = result.load.config
        warnings = result.load.warnings
        loadedConfigHadWarnings = !result.load.warnings.isEmpty
        resetHistory()
        errorMessage = nil
        if result.created {
            statusMessage = "The missing config was recreated with Vela's defaults."
        } else {
            statusMessage = result.load.summary
        }
    }

    /// Backs up a warning-producing source file before the sanitized config replaces it.
    func save() {
        guard isDirty else {
            statusMessage = "No unsaved changes."
            errorMessage = nil
            return
        }
        if loadedConfigHadWarnings, let error = store.backupBeforeSanitizedWrite() {
            errorMessage = error.message
            statusMessage = nil
            return
        }
        if let error = store.write(config) {
            errorMessage = error.message
            statusMessage = nil
            return
        }
        let madeBackup = loadedConfigHadWarnings
        lastSavedConfig = config
        loadedConfigHadWarnings = false
        warnings = []
        errorMessage = nil
        statusMessage = madeBackup
            ? "Config saved. The previous file was backed up before sanitized values were written."
            : "Config saved."
    }

    func revealConfig() {
        revealHandler()
    }

    func clearMessages() {
        statusMessage = nil
        errorMessage = nil
    }

    static func details(for warnings: [ConfigWarning]) -> [String] {
        warnings.formattedDetails
    }

    private func applyConfigEdit(_ edit: ConfigEdit, coalesceKey: String? = nil) {
        switch ConfigEditing.apply(edit, to: config) {
        case .failure(let warnings):
            errorMessage = warnings.formattedDetails.joined(separator: " ")
            statusMessage = nil
        case .success(let updated):
            commitMutation(updated, coalesceKey: coalesceKey)
        }
    }

    private func commitDesign(_ design: LauncherDesign, coalesceKey: String? = nil) {
        applyConfigEdit(.setDesign(design), coalesceKey: coalesceKey)
    }

    /// Single funnel for every in-memory config mutation. No-ops when the value is unchanged,
    /// records an undo snapshot unless coalesced, clears redo, and clears transient errors.
    private func commitMutation(_ updated: Config, coalesceKey: String? = nil) {
        guard updated != config else { return }
        let key = coalesceKey ?? activeCoalesceKey
        if key == nil || key != lastCoalesceKey {
            undoStack.append(config)
            if undoStack.count > Self.maxUndoEntries {
                undoStack.removeFirst(undoStack.count - Self.maxUndoEntries)
            }
        }
        lastCoalesceKey = key
        redoStack.removeAll()
        config = updated
        clearErrorForEdit()
    }

    private func resetHistory() {
        undoStack.removeAll()
        redoStack.removeAll()
        activeCoalesceKey = nil
        lastCoalesceKey = nil
    }

    private func syncPreviewConfig() {
        previewSession.applyConfig(config, warnings: warnings)
    }

    private func clearErrorForEdit() {
        errorMessage = nil
        if statusMessage == "Config saved." || statusMessage == "No unsaved changes."
            || statusMessage == "Undid last change." || statusMessage == "Redid change." {
            statusMessage = nil
        }
    }
}
