import Combine
import Foundation
import VelaCore
import VelaLauncherUI

/// Owns the designer's in-memory config. Editing never writes to disk; `save()` is the only
/// operation that replaces the config file.
@MainActor
final class DesignerModel: ObservableObject {
    @Published private(set) var config: Config
    @Published var scene: DesignLabScene = .defaultLauncher {
        didSet { inspectionSelection = nil }
    }
    @Published var fieldFilter = ""
    @Published private(set) var inspectionSelection: LauncherDesignInspectionTarget?

    @Published private(set) var warnings: [ConfigWarning]
    @Published private(set) var statusMessage: String?
    @Published private(set) var errorMessage: String?

    private let store: ConfigStore
    private var lastSavedConfig: Config
    private var loadedConfigHadWarnings: Bool

    init(configFile: URL? = nil) {
        let store = ConfigStore(fileURL: configFile)
        let result = store.loadOrCreateDefault()
        self.store = store
        config = result.load.config
        lastSavedConfig = result.load.config
        warnings = result.load.warnings
        loadedConfigHadWarnings = !result.load.warnings.isEmpty
        if result.created {
            statusMessage = "Created a new config with Vela's defaults."
        } else if result.load.warnings.isEmpty {
            statusMessage = "Config loaded."
        } else {
            statusMessage = "Loaded with \(result.load.warnings.count) warning\(result.load.warnings.count == 1 ? "" : "s"). Saving will preserve a backup first."
        }
    }

    var isDirty: Bool { config != lastSavedConfig }
    var configPath: String { store.displayPath }
    var configFileURL: URL { store.fileURL }
    var designFields: [DesignEditField] { LauncherDesignEditing.fields }
    var catalog: CommandCatalog { CommandCatalog(custom: config.customCommands) }

    /// A real launcher snapshot, including the current custom and disabled commands.
    var launcherView: LauncherView {
        DesignLabScenes.view(for: scene, config: config)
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
    func apply(_ value: DesignEditValue, to field: DesignEditField) -> Bool {
        var design = config.design
        guard field.apply(value, to: &design) else { return false }
        config.design = design
        clearErrorForEdit()
        return true
    }

    func reset(_ field: DesignEditField) {
        _ = apply(field.value(in: .default), to: field)
    }

    func setCommand(_ id: CommandID, disabled: Bool) {
        guard config.disabledCommands.contains(id) != disabled else { return }
        if disabled {
            config.disabledCommands.insert(id)
        } else {
            config.disabledCommands.remove(id)
        }
        clearErrorForEdit()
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
                config = updated
                clearErrorForEdit()
                return []
            }
        }
    }

    func deleteCustomCommand(_ id: CommandID) {
        switch ConfigEditing.apply(.deleteCustomCommand(id), to: config) {
        case .failure(let warnings):
            errorMessage = Self.details(for: warnings).joined(separator: "\n")
        case .success(let updated):
            config = updated
            clearErrorForEdit()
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
        if let symbol {
            let trimmed = symbol.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count <= 64 else { return false }
            var design = config.design
            LauncherDesignEditing.setOverrideSymbol(trimmed, for: id, in: &design)
            config.design = design
        } else {
            var design = config.design
            LauncherDesignEditing.setOverrideSymbol(nil, for: id, in: &design)
            config.design = design
        }
        clearErrorForEdit()
        return true
    }

    func setOverrideColor(_ color: DesignColor?, for id: CommandID) {
        var design = config.design
        LauncherDesignEditing.setOverrideColor(color, for: id, in: &design)
        config.design = design
        clearErrorForEdit()
    }

    func resetOverride(for id: CommandID) {
        var design = config.design
        LauncherDesignEditing.resetOverride(for: id, in: &design)
        config.design = design
        clearErrorForEdit()
    }

    /// Restores the last successfully loaded or saved in-memory snapshot.
    func revertUnsavedChanges() {
        guard isDirty else { return }
        config = lastSavedConfig
        errorMessage = nil
        statusMessage = "Reverted unsaved changes."
    }

    /// Reloads the real file and establishes a new dirty-state baseline.
    func reload() {
        let result = store.loadOrCreateDefault()
        config = result.load.config
        lastSavedConfig = result.load.config
        warnings = result.load.warnings
        loadedConfigHadWarnings = !result.load.warnings.isEmpty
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
        store.reveal()
    }

    func clearMessages() {
        statusMessage = nil
        errorMessage = nil
    }

    static func details(for warnings: [ConfigWarning]) -> [String] {
        warnings.map { warning in
            warning.path.isEmpty ? warning.message : "\(warning.path): \(warning.message)"
        }
    }

    private func applyConfigEdit(_ edit: ConfigEdit) {
        switch ConfigEditing.apply(edit, to: config) {
        case .failure(let warnings):
            errorMessage = Self.details(for: warnings).joined(separator: " ")
            statusMessage = nil
        case .success(let updated):
            config = updated
            clearErrorForEdit()
        }
    }

    private func clearErrorForEdit() {
        errorMessage = nil
        if statusMessage == "Config saved." || statusMessage == "No unsaved changes." {
            statusMessage = nil
        }
    }
}
