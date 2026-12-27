import AppKit
import SwiftUI
import VelaCore
import VelaLauncherUI

private enum DesignerCategory: String, CaseIterable, Identifiable {
    case general
    case customCommands
    case disabledCommands
    case panel
    case palette
    case input
    case search
    case results
    case footer
    case argument
    case onboarding
    case icons
    case commandStyles
    case overrides

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .customCommands: return "Custom Commands"
        case .disabledCommands: return "Disabled Commands"
        case .panel: return "Panel"
        case .palette: return "Palette"
        case .input: return "Input"
        case .search: return "Search"
        case .results: return "Results"
        case .footer: return "Footer"
        case .argument: return "Argument"
        case .onboarding: return "Onboarding"
        case .icons: return "Icons"
        case .commandStyles: return "Command Styles"
        case .overrides: return "Overrides"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .customCommands: return "rectangle.inset.filled.and.person.filled"
        case .disabledCommands: return "slash.circle"
        case .panel: return "macwindow"
        case .palette: return "paintpalette"
        case .input: return "text.cursor"
        case .search: return "magnifyingglass"
        case .results: return "list.bullet.rectangle"
        case .footer: return "rectangle.bottomthird.inset.filled"
        case .argument: return "textformat.123"
        case .onboarding: return "hand.wave"
        case .icons: return "square.grid.2x2"
        case .commandStyles: return "command.square"
        case .overrides: return "slider.horizontal.2.square"
        }
    }

    var designRoot: String? {
        switch self {
        case .panel: return "panel"
        case .palette: return "palette"
        case .input: return "input"
        case .search: return "search"
        case .results: return "results"
        case .footer: return "footer"
        case .argument: return "argument"
        case .onboarding: return "onboarding"
        case .icons: return "icons"
        case .commandStyles: return "commands"
        case .general, .customCommands, .disabledCommands, .overrides: return nil
        }
    }
}

private struct DesignerFieldGroup: Identifiable {
    let path: String
    let fields: [DesignEditField]
    var id: String { path }
}

struct DesignerView: View {
    @ObservedObject var model: DesignerModel
    @State private var category: DesignerCategory = .general
    @State private var editorRequest: DesignerCustomCommandEditorRequest?
    @State private var confirmReload = false
    @State private var warningsExpanded = false
    @State private var arbitraryOverrideID = ""
    @State private var arbitraryOverrideIssue: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if !model.warnings.isEmpty {
                warningsBanner
                Divider()
            }
            if let error = model.errorMessage {
                DesignerMessageBanner(text: error, tint: .red, symbol: "exclamationmark.triangle.fill")
                Divider()
            }
            HStack(spacing: 0) {
                sidebar
                    .frame(width: 202)
                Divider()
                workspace
                    .frame(width: 410)
                Divider()
                DesignerLivePreview(model: model)
                    .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            footer
        }
        .frame(minWidth: 1100, minHeight: 700)
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(item: $editorRequest) { request in
            DesignerCustomCommandEditor(model: model, original: request.original)
        }
        .confirmationDialog(
            "Discard unsaved changes and reload?",
            isPresented: $confirmReload,
            titleVisibility: .visible
        ) {
            Button("Reload and Discard", role: .destructive) { model.reload() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The designer will replace its in-memory edits with the current config file.")
        }
    }

    // MARK: - Window chrome

    private var header: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.25, green: 0.50, blue: 0.98), Color(red: 0.42, green: 0.34, blue: 0.91)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text("Vela Designer")
                    .font(.system(size: 16, weight: .semibold))
                HStack(spacing: 5) {
                    Circle()
                        .fill(model.isDirty ? Color.orange : Color.green)
                        .frame(width: 6, height: 6)
                    Text(model.isDirty ? "Unsaved changes" : "Matches saved config")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 16)

            HStack(spacing: 8) {
                Button("Revert") { model.revertUnsavedChanges() }
                    .disabled(!model.isDirty)
                Button("Reload") {
                    if model.isDirty {
                        confirmReload = true
                    } else {
                        model.reload()
                    }
                }
                Button("Reveal") { model.revealConfig() }
                Button("Save") { model.save() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut("s", modifiers: .command)
                    .disabled(!model.isDirty)
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 18)
        .frame(height: 62)
        .background(.bar)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if let status = model.statusMessage {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(.secondary)
                Text(status)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text("Edits are live in memory; Save writes config.json.")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 12)
            Image(systemName: "doc.text")
                .foregroundStyle(.tertiary)
            Text(model.configPath)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .help(model.configPath)
                .frame(maxWidth: 360, alignment: .trailing)
        }
        .font(.system(size: 10.5))
        .padding(.horizontal, 16)
        .frame(height: 30)
        .background(.bar)
    }

    private var warningsBanner: some View {
        DisclosureGroup(isExpanded: $warningsExpanded) {
            ScrollView {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(Array(model.warnings.enumerated()), id: \.offset) { _, warning in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(warning.path.isEmpty ? "config.json" : warning.path)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(.orange)
                            Text(warning.message)
                                .font(.system(size: 11.5))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.top, 8)
            }
            .frame(maxHeight: 130)
        } label: {
            Label(
                "\(model.warnings.count) config warning\(model.warnings.count == 1 ? "" : "s") — Save makes a backup before writing sanitized values.",
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(.orange)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 9)
        .background(Color.orange.opacity(0.07))
    }

    // MARK: - Navigation and workspace

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Filter design fields", text: $model.fieldFilter)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !model.fieldFilter.isEmpty {
                    Button {
                        model.fieldFilter = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.055))
            )
            .padding(12)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 3) {
                    ForEach(DesignerCategory.allCases) { item in
                        Button {
                            category = item
                        } label: {
                            HStack(spacing: 9) {
                                Image(systemName: item.symbol)
                                    .font(.system(size: 12, weight: .medium))
                                    .frame(width: 17)
                                Text(item.title)
                                    .font(.system(size: 12.5, weight: category == item ? .semibold : .regular))
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                if let count = fieldCount(for: item) {
                                    Text("\(count)")
                                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .foregroundStyle(category == item ? Color.white : Color.primary)
                            .padding(.horizontal, 9)
                            .frame(height: 31)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(category == item ? Color.accentColor : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
            }

            VStack(alignment: .leading, spacing: 5) {
                Label("Real-renderer preview", systemImage: "eye")
                    .font(.system(size: 11, weight: .semibold))
                Text("The preview uses the same LauncherPanelView and design values as Vela.")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.025))
        }
        .background(Color(nsColor: .controlBackgroundColor))
    }

    @ViewBuilder
    private var workspace: some View {
        let filter = model.fieldFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let selection = model.inspectionSelection {
                    inspectionWorkspace(selection)
                } else if !filter.isEmpty {
                    fieldWorkspace(
                        title: "Matching Design Fields",
                        subtitle: "\(filteredFields(model.designFields, filter: filter).count) descriptor\(filteredFields(model.designFields, filter: filter).count == 1 ? "" : "s") across the complete design schema.",
                        fields: filteredFields(model.designFields, filter: filter)
                    )
                } else {
                    switch category {
                    case .general:
                        generalWorkspace
                    case .customCommands:
                        customCommandsWorkspace
                    case .disabledCommands:
                        disabledCommandsWorkspace
                    case .overrides:
                        overridesWorkspace
                    default:
                        let fields = fields(for: category)
                        fieldWorkspace(
                            title: category.title,
                            subtitle: "All values are read from and applied through VelaCore's design editing schema.",
                            fields: fields
                        )
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func fieldCount(for category: DesignerCategory) -> Int? {
        guard category.designRoot != nil else { return nil }
        return fields(for: category).count
    }

    private func fields(for category: DesignerCategory) -> [DesignEditField] {
        guard let root = category.designRoot else { return [] }
        return model.designFields.filter { field in
            let path = normalizedDesignPath(field.path)
            return path == root || path.hasPrefix(root + ".")
        }
    }

    private func filteredFields(_ fields: [DesignEditField], filter: String) -> [DesignEditField] {
        fields.filter { field in
            let searchable = "\(field.path) \(DesignerText.title(field.path)) \(DesignerText.humanReadablePath(field.path))"
            return searchable.localizedCaseInsensitiveContains(filter)
        }
    }

    private func inspectionWorkspace(_ selection: LauncherDesignInspectionTarget) -> some View {
        let fields = model.designFields.filter { field in
            selection.paths.contains { path in
                field.path == path || field.path.hasPrefix(path + ".")
            }
        }
        return Group {
            DesignerCard {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: "cursorarrow.rays")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Inspecting \(selection.title)")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("Showing config values that affect the clicked preview element.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Clear") { model.clearInspection() }
                        .controlSize(.small)
                }
            }
            fieldWorkspace(
                title: selection.title,
                subtitle: "\(fields.count) matching setting\(fields.count == 1 ? "" : "s") · \(selection.paths.joined(separator: " · "))",
                fields: fields
            )
        }
    }

    // MARK: - General

    private var generalWorkspace: some View {
        Group {
            DesignerWorkspaceHeader(
                title: "General",
                subtitle: "Launcher behavior and file operations. Changes remain unsaved until you click Save."
            )
            DesignerCard {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Behavior")
                        .font(.system(size: 12, weight: .semibold))
                    Picker(
                        "Launch shortcut",
                        selection: Binding(get: { model.config.hotkey }, set: model.setHotkey)
                    ) {
                        ForEach(HotkeyPreset.allCases, id: \.self) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }
                    Picker(
                        "Repeated half press",
                        selection: Binding(get: { model.config.halfRepeat }, set: model.setHalfRepeat)
                    ) {
                        ForEach(HalfRepeatMode.allCases, id: \.self) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    Text("Half-repeat behavior applies to the next press of a half-window command.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            DesignerCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Config File")
                        .font(.system(size: 12, weight: .semibold))
                    Text(model.configPath)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Reveal in Finder") { model.revealConfig() }
                        Button("Reload from Disk") {
                            if model.isDirty { confirmReload = true } else { model.reload() }
                        }
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    // MARK: - Custom commands

    private var customCommandsWorkspace: some View {
        Group {
            DesignerWorkspaceHeader(
                title: "Custom Commands",
                subtitle: "Reusable window frames appear in the real command catalog and preview."
            )
            Button {
                editorRequest = DesignerCustomCommandEditorRequest(original: nil)
            } label: {
                Label("Add Custom Command", systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            if model.config.customCommands.isEmpty {
                DesignerEmptyState(
                    symbol: "rectangle.inset.filled.and.person.filled",
                    title: "No custom commands",
                    message: "Add a command to define its title, search keywords, and exact frame units."
                )
            } else {
                ForEach(model.config.customCommands, id: \.id) { command in
                    DesignerCard {
                        VStack(alignment: .leading, spacing: 9) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(command.title)
                                        .font(.system(size: 13, weight: .semibold))
                                    Text(command.id.rawValue)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("Edit") {
                                    editorRequest = DesignerCustomCommandEditorRequest(original: command)
                                }
                                .controlSize(.small)
                                Button("Delete") { model.deleteCustomCommand(command.id) }
                                    .controlSize(.small)
                                    .tint(.red)
                            }
                            Text(DesignerFrameSummary.describe(command.frame))
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if !command.keywords.isEmpty {
                                Text(command.keywords.joined(separator: ", "))
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(2)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Disabled commands

    private var disabledCommandsWorkspace: some View {
        Group {
            DesignerWorkspaceHeader(
                title: "Disabled Commands",
                subtitle: "Every built-in and custom catalog command is listed. Turn a command off to hide it from search."
            )
            ForEach(model.catalog.categories, id: \.rawValue) { commandCategory in
                let commands = model.catalog.commands.filter { $0.category == commandCategory }
                if !commands.isEmpty {
                    DesignerCard {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(commandCategory.title)
                                .font(.system(size: 12, weight: .semibold))
                                .padding(.bottom, 5)
                            ForEach(commands, id: \.id) { command in
                                Toggle(
                                    isOn: Binding(
                                        get: { !model.config.disabledCommands.contains(command.id) },
                                        set: { model.setCommand(command.id, disabled: !$0) }
                                    )
                                ) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(command.title)
                                            .font(.system(size: 12))
                                        Text(command.id.rawValue)
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .toggleStyle(.switch)
                                .padding(.vertical, 4)
                                if command.id != commands.last?.id {
                                    Divider()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Command overrides

    private var overridesWorkspace: some View {
        Group {
            DesignerWorkspaceHeader(
                title: "Command Overrides",
                subtitle: "Customize symbols and colors. Built-in overrides can be reset; custom overrides can also inherit the category accent."
            )

            DesignerCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Add Override")
                        .font(.system(size: 12, weight: .semibold))
                    let available = model.catalog.commands.filter { model.config.design.commands.overrides[$0.id] == nil }
                    Menu {
                        ForEach(available, id: \.id) { command in
                            Button("\(command.title) — \(command.id.rawValue)") {
                                model.addOverride(for: command.id)
                            }
                        }
                    } label: {
                        Label("Choose Catalog Command…", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(available.isEmpty)

                    HStack(spacing: 8) {
                        TextField("or any valid-command-id", text: $arbitraryOverrideID)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11, design: .monospaced))
                            .onSubmit(addArbitraryOverride)
                        Button("Add", action: addArbitraryOverride)
                            .disabled(arbitraryOverrideID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    if let arbitraryOverrideIssue {
                        Text(arbitraryOverrideIssue)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Arbitrary IDs are allowed by the config codec, including commands not in the current catalog.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            let ids = model.config.design.commands.overrides.keys.sorted { $0.rawValue < $1.rawValue }
            if ids.isEmpty {
                DesignerEmptyState(symbol: "slider.horizontal.2.square", title: "No overrides", message: "Add a catalog command or enter any valid command ID above.")
            } else {
                ForEach(ids, id: \.self) { id in
                    if let override = model.config.design.commands.overrides[id] {
                        overrideCard(id: id, override: override)
                    }
                }
            }
        }
    }

    private func addArbitraryOverride() {
        let raw = arbitraryOverrideID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let id = CommandID(raw) else {
            arbitraryOverrideIssue = "Use lowercase letters, digits, and single hyphens, up to 48 characters."
            return
        }
        guard model.config.design.commands.overrides[id] == nil else {
            arbitraryOverrideIssue = "An override for '\(raw)' already exists."
            return
        }
        model.addOverride(for: id)
        arbitraryOverrideID = ""
        arbitraryOverrideIssue = nil
    }

    private func overrideCard(id: CommandID, override: CommandAccentOverride) -> some View {
        let command = model.catalog[id]
        let accent = model.config.design.commands.accent(for: id, category: command?.category)
        let isDefaultOverride = LauncherDesign.default.commands.overrides[id] != nil
        return DesignerCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(accent.color.swiftUIColor)
                        Image(systemName: Symbols.resolve(accent.symbol, fallback: "questionmark.square"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .frame(width: 28, height: 28)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(command?.title ?? "Unlisted Command")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(id.rawValue)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(isDefaultOverride ? "Reset" : "Remove") { model.resetOverride(for: id) }
                        .controlSize(.small)
                        .help(isDefaultOverride ? "Restore Vela's built-in override." : "Remove this override from the config.")
                }

                if isDefaultOverride {
                    DesignerSymbolTextField(value: override.symbol ?? accent.symbol) { value in
                        _ = model.setOverrideSymbol(value, for: id)
                    }
                    overrideColorPicker(id: id, color: override.color ?? accent.color)
                    Text("This is a built-in override. Reset restores both built-in values.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                } else {
                    Toggle(
                        "Custom symbol",
                        isOn: Binding(
                            get: { override.symbol != nil },
                            set: { enabled in
                                _ = model.setOverrideSymbol(enabled ? accent.symbol : nil, for: id)
                            }
                        )
                    )
                    .font(.system(size: 11.5))
                    if let symbol = override.symbol {
                        DesignerSymbolTextField(value: symbol) { value in
                            _ = model.setOverrideSymbol(value, for: id)
                        }
                    }

                    Toggle(
                        "Custom color",
                        isOn: Binding(
                            get: { override.color != nil },
                            set: { enabled in
                                model.setOverrideColor(enabled ? accent.color : nil, for: id)
                            }
                        )
                    )
                    .font(.system(size: 11.5))
                    if let color = override.color {
                        overrideColorPicker(id: id, color: color)
                    }
                }
            }
        }
    }

    private func overrideColorPicker(id: CommandID, color: DesignColor) -> some View {
        ColorPicker(
            "Override color (sRGB + opacity)",
            selection: Binding(
                get: { color.swiftUIColor },
                set: { newColor in
                    if let converted = DesignerColorConversion.designColor(from: newColor) {
                        model.setOverrideColor(converted, for: id)
                    }
                }
            ),
            supportsOpacity: true
        )
        .font(.system(size: 11.5))
    }

    // MARK: - Schema-driven design fields

    private func fieldWorkspace(title: String, subtitle: String, fields: [DesignEditField]) -> some View {
        Group {
            DesignerWorkspaceHeader(title: title, subtitle: subtitle)
            if fields.isEmpty {
                DesignerEmptyState(
                    symbol: "magnifyingglass",
                    title: "No matching fields",
                    message: "Try a path, property name, or a different design category."
                )
            } else {
                let groups = Dictionary(grouping: fields) { field in
                    normalizedDesignPath(field.path).split(separator: ".").dropLast().joined(separator: ".")
                }
                ForEach(groups.keys.sorted().map { DesignerFieldGroup(path: $0, fields: groups[$0] ?? []) }) { group in
                    DesignerCard {
                        VStack(alignment: .leading, spacing: 0) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(group.path.isEmpty ? "Design" : DesignerText.title(group.path))
                                    .font(.system(size: 12, weight: .semibold))
                                if !group.path.isEmpty {
                                    Text(group.path)
                                        .font(.system(size: 9.5, design: .monospaced))
                                        .foregroundStyle(.tertiary)
                                        .textSelection(.enabled)
                                }
                            }
                            .padding(.bottom, 8)

                            ForEach(Array(group.fields.enumerated()), id: \.offset) { index, field in
                                DesignerFieldRow(field: field, model: model)
                                if index < group.fields.count - 1 {
                                    Divider()
                                        .padding(.vertical, 11)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func normalizedDesignPath(_ path: String) -> String {
        path.hasPrefix("design.") ? String(path.dropFirst("design.".count)) : path
    }
}

// MARK: - Generic field controls

private struct DesignerFieldRow: View {
    let field: DesignEditField
    @ObservedObject var model: DesignerModel

    var body: some View {
        let value = model.value(for: field)
        let defaultValue = field.value(in: .default)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(DesignerText.title(leaf(of: field.path)))
                        .font(.system(size: 12, weight: .medium))
                    Text(field.path)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .lineLimit(2)
                }
                Spacer(minLength: 6)
                Button {
                    model.reset(field)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
                .disabled(DesignerEditValues.equal(value, defaultValue))
                .help("Reset \(field.path) to its built-in default")
            }
            control(for: value)
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func control(for value: DesignEditValue) -> some View {
        switch (field.kind, value) {
        case (.number(let range), .number(let number)):
            DesignerNumberField(value: number, range: range) { value in
                _ = model.apply(.number(value), to: field)
            }
        case (.flag, .flag(let enabled)):
            Toggle("Enabled", isOn: Binding(get: { enabled }, set: { model.apply(.flag($0), to: field) }))
                .toggleStyle(.switch)
                .font(.system(size: 11.5))
        case (.choice(let options), .choice(let selection)):
            Picker(
                "Value",
                selection: Binding(get: { selection }, set: { model.apply(.choice($0), to: field) })
            ) {
                ForEach(options, id: \.self) { option in
                    Text(DesignerText.title(option)).tag(option)
                }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
        case (.color, .color(let color)):
            ColorPicker(
                "Color (sRGB + opacity)",
                selection: Binding(
                    get: { color.swiftUIColor },
                    set: { newColor in
                        if let converted = DesignerColorConversion.designColor(from: newColor) {
                            _ = model.apply(.color(converted), to: field)
                        }
                    }
                ),
                supportsOpacity: true
            )
            .font(.system(size: 11.5))
        case (.symbol, .symbol(let symbol)):
            DesignerSymbolTextField(value: symbol) { value in
                _ = model.apply(.symbol(value), to: field)
            }
        default:
            Label("The descriptor's value and editor kind don't match.", systemImage: "exclamationmark.triangle")
                .font(.system(size: 11))
                .foregroundStyle(.orange)
        }
    }

    private func leaf(of path: String) -> String {
        path.split(separator: ".").last.map(String.init) ?? path
    }
}

private struct DesignerNumberField: View {
    let value: Double
    let range: ClosedRange<Double>
    let onValid: (Double) -> Void
    @State private var text: String

    init(value: Double, range: ClosedRange<Double>, onValid: @escaping (Double) -> Void) {
        self.value = value
        self.range = range
        self.onValid = onValid
        _text = State(initialValue: DesignerText.number(value))
    }

    private var parsedValue: Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = Double(trimmed), value.isFinite, range.contains(value) else {
            return nil
        }
        return value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            TextField(
                "Number",
                text: Binding(
                    get: { text },
                    set: { newText in
                        text = newText
                        if let parsedValue {
                            onValid(parsedValue)
                        }
                    }
                )
            )
            .textFieldStyle(.plain)
            .font(.system(size: 12, design: .monospaced))
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(parsedValue == nil ? Color.red : Color.primary.opacity(0.10), lineWidth: 1)
            )
            .onChange(of: value) { _, newValue in
                if parsedValue != newValue {
                    text = DesignerText.number(newValue)
                }
            }

            if parsedValue == nil {
                Text("Enter a finite number from \(DesignerText.number(range.lowerBound)) to \(DesignerText.number(range.upperBound)).")
                    .font(.system(size: 10))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Range \(DesignerText.number(range.lowerBound)) … \(DesignerText.number(range.upperBound))")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct DesignerSymbolTextField: View {
    let value: String
    let onValid: (String) -> Void
    @State private var text: String

    init(value: String, onValid: @escaping (String) -> Void) {
        self.value = value
        self.onValid = onValid
        _text = State(initialValue: value)
    }

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isValid: Bool {
        !trimmed.isEmpty && trimmed.count <= 64
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            TextField(
                "SF Symbol name",
                text: Binding(
                    get: { text },
                    set: { newText in
                        text = newText
                        if isValid {
                            onValid(trimmed)
                        }
                    }
                )
            )
            .textFieldStyle(.plain)
            .font(.system(size: 11.5, design: .monospaced))
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(isValid ? Color.primary.opacity(0.10) : Color.red, lineWidth: 1)
            )
            .onChange(of: value) { _, newValue in
                if trimmed != newValue {
                    text = newValue
                }
            }
            Text(isValid ? "Unknown symbols fall back to Vela's built-in symbol." : "Enter a non-empty symbol name of at most 64 characters.")
                .font(.system(size: 10))
                .foregroundStyle(isValid ? Color.secondary : Color.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Live real-renderer preview

private struct DesignerLivePreview: View {
    @ObservedObject var model: DesignerModel
    @State private var isInspecting = false
    @State private var targets: [LauncherDesignInspectionTarget] = []
    @State private var hoveredTargetID: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Live Preview")
                        .font(.system(size: 13, weight: .semibold))
                    Text(isInspecting ? "Click a text or layout element" : "Real renderer · no autosave")
                        .font(.system(size: 10))
                        .foregroundStyle(isInspecting ? Color.cyan : Color.secondary)
                }
                Spacer()
                Button {
                    isInspecting.toggle()
                    hoveredTargetID = nil
                } label: {
                    Label("Inspect", systemImage: "cursorarrow.rays")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isInspecting ? Color.white : Color.secondary)
                        .frame(width: 66, height: 25)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isInspecting ? Color.accentColor : Color.primary.opacity(0.07))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isInspecting ? "Turn off Inspect mode" : "Inspect preview elements")
                .help(isInspecting ? "Turn off Inspect mode" : "Click preview elements to find their config values")
                Picker("Scene", selection: $model.scene) {
                    ForEach(DesignerScene.allCases, id: \.self) { scene in
                        Text(DesignerText.title(scene.rawValue)).tag(scene)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 300)
            }
            .padding(.horizontal, 18)
            .frame(height: 54)
            .background(.bar)

            GeometryReader { proxy in
                let panel = model.config.design.panel
                let horizontalInset: CGFloat = 44
                let verticalInset: CGFloat = 72
                let scale = min(
                    1,
                    max(0.05, (proxy.size.width - horizontalInset) / max(1, panel.width)),
                    max(0.05, (proxy.size.height - verticalInset) / max(1, panel.height))
                )
                ZStack {
                    DesignerDesktopBackdrop()
                    ZStack {
                        launcherPanel
                        if isInspecting {
                            inspectionOverlay
                            inspectionInputOverlay
                        }
                    }
                    .frame(width: panel.width, height: panel.height)
                    .scaleEffect(scale)
                    .frame(width: panel.width * scale, height: panel.height * scale)
                    .allowsHitTesting(isInspecting)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    HStack(spacing: 7) {
                        Image(systemName: isInspecting ? "cursorarrow.rays" : "rectangle.and.arrow.up.right.and.arrow.down.left")
                        Text(isInspecting ? "Click an element to show its config" : "\(DesignerText.number(Double(panel.width))) × \(DesignerText.number(Double(panel.height))) pt")
                        if !isInspecting {
                            Text("·")
                            Text("\(Int((scale * 100).rounded()))%")
                        }
                    }
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.78))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.36)))
                    .padding(.bottom, 15)
                    .allowsHitTesting(false)
                }
            }
            .clipped()
        }
        .background(Color(nsColor: .underPageBackgroundColor))
        .onPreferenceChange(LauncherDesignInspectionPreferenceKey.self) { targets = $0 }
        .onChange(of: model.scene) { _, _ in hoveredTargetID = nil }
    }

    private var inspectionOverlay: some View {
        let design = model.config.design
        let visibleTargets = targets
            .filter { $0.frame.width > 1 && $0.frame.height > 1 }
            .sorted { lhs, rhs in
                lhs.frame.width * lhs.frame.height > rhs.frame.width * rhs.frame.height
            }
        return ZStack {
            ForEach(visibleTargets) { target in
                let isSelected = model.inspectionSelection?.id == target.id
                let isHovered = hoveredTargetID == target.id
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.cyan.opacity(isSelected ? 0.22 : isHovered ? 0.14 : 0.025))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(
                                isSelected ? Color.white : Color.cyan.opacity(isHovered ? 0.95 : 0.32),
                                lineWidth: isSelected ? 2 : isHovered ? 1.5 : 0.75
                            )
                    )
                    .frame(width: target.frame.width, height: target.frame.height)
                    .position(x: target.frame.midX, y: target.frame.midY)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: design.panel.width, height: design.panel.height)
        .clipShape(RoundedRectangle(cornerRadius: design.panel.cornerRadius, style: .continuous))
    }

    /// Intercepts gestures above the real renderer while Inspect mode is active. Without this
    /// layer, launcher rows and text fields consume clicks before the inspector can resolve them.
    private var inspectionInputOverlay: some View {
        Color.clear
            .frame(width: model.config.design.panel.width, height: model.config.design.panel.height)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { point in
                if let target = LauncherDesignInspection.target(at: point, targets: targets) {
                    model.inspect(target)
                }
            }
            .onContinuousHover(coordinateSpace: .local) { phase in
                switch phase {
                case .active(let point):
                    hoveredTargetID = LauncherDesignInspection.target(at: point, targets: targets)?.id
                case .ended:
                    hoveredTargetID = nil
                }
            }
            .help(hoveredTarget.map { "\($0.title)\n\($0.paths.joined(separator: "\n"))" } ?? "Click a preview element to show its config values")
    }

    private var hoveredTarget: LauncherDesignInspectionTarget? {
        targets.first { $0.id == hoveredTargetID }
    }

    private var launcherPanel: some View {
        let design = model.config.design
        return ZStack {
            if let material = design.panel.material.nsMaterial {
                VisualEffectView(material: material, blending: .withinWindow, state: .active)
            }
            LauncherPanelView(
                view: model.launcherView,
                warningCount: model.warnings.count,
                design: design,
                send: { _ in },
                recheck: {}
            )
            .environment(\.launcherAutoFocusInput, false)
            .environment(\.launcherDesignInspectionEnabled, isInspecting)
        }
        .frame(width: design.panel.width, height: design.panel.height)
        .clipShape(RoundedRectangle(cornerRadius: design.panel.cornerRadius, style: .continuous))
        .shadow(
            color: design.panel.shadow ? Color.black.opacity(0.48) : .clear,
            radius: design.panel.shadow ? 28 : 0,
            x: 0,
            y: design.panel.shadow ? 18 : 0
        )
    }
}

private struct DesignerDesktopBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.15, blue: 0.23),
                    Color(red: 0.055, green: 0.065, blue: 0.105),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Circle()
                .fill(Color.blue.opacity(0.18))
                .frame(width: 360, height: 360)
                .blur(radius: 90)
                .offset(x: -160, y: -190)
            Circle()
                .fill(Color.purple.opacity(0.13))
                .frame(width: 420, height: 420)
                .blur(radius: 110)
                .offset(x: 220, y: 170)
            VStack(alignment: .leading, spacing: 12) {
                RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.055)).frame(width: 180, height: 11)
                RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.035)).frame(width: 240, height: 8)
                RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.035)).frame(width: 205, height: 8)
            }
            .offset(x: -180, y: -150)
            VStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(Color.white.opacity(0.045), lineWidth: 1)
                        .frame(width: 250, height: 42)
                }
            }
            .offset(x: 170, y: 130)
        }
    }
}

// MARK: - Shared presentation helpers

private struct DesignerWorkspaceHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 2)
    }
}

private struct DesignerCard<Content: View>: View {
    @ViewBuilder let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.075), lineWidth: 1)
            )
    }
}

private struct DesignerEmptyState: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 25, weight: .medium))
                .foregroundStyle(.tertiary)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            Text(message)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 24)
    }
}

private struct DesignerMessageBanner: View {
    let text: String
    let tint: Color
    let symbol: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(tint)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.opacity(0.075))
    }
}

private enum DesignerEditValues {
    static func equal(_ lhs: DesignEditValue, _ rhs: DesignEditValue) -> Bool {
        switch (lhs, rhs) {
        case (.number(let lhs), .number(let rhs)): return lhs == rhs
        case (.flag(let lhs), .flag(let rhs)): return lhs == rhs
        case (.choice(let lhs), .choice(let rhs)): return lhs == rhs
        case (.color(let lhs), .color(let rhs)): return lhs == rhs
        case (.symbol(let lhs), .symbol(let rhs)): return lhs == rhs
        default: return false
        }
    }
}

private enum DesignerColorConversion {
    static func designColor(from color: Color) -> DesignColor? {
        guard let converted = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        return DesignColor(
            red: converted.redComponent,
            green: converted.greenComponent,
            blue: converted.blueComponent,
            alpha: converted.alphaComponent
        )
    }
}

private enum DesignerText {
    static func title(_ raw: String) -> String {
        let last = raw.split(separator: ".").last.map(String.init) ?? raw
        var output = ""
        for character in last {
            if character == "_" || character == "-" {
                if !output.hasSuffix(" ") { output.append(" ") }
            } else if character.isUppercase, let previous = output.last, previous != " ", !previous.isUppercase {
                output.append(" ")
                output.append(character)
            } else {
                output.append(character)
            }
        }
        let words = output.split(separator: " ").map { word -> String in
            guard let first = word.first else { return "" }
            return first.uppercased() + word.dropFirst()
        }
        return words.joined(separator: " ")
    }

    static func humanReadablePath(_ path: String) -> String {
        path.split(separator: ".").map { title(String($0)) }.joined(separator: " ")
    }

    static func number(_ value: Double) -> String {
        guard value.isFinite else { return "" }
        if value == value.rounded(), abs(value) < 1e15 {
            return String(Int64(value))
        }
        return String(value)
    }
}

private enum DesignerFrameSummary {
    static func describe(_ frame: CustomFrame) -> String {
        "x \(component(frame.x)) · y \(component(frame.y)) · \(component(frame.width)) × \(component(frame.height))"
    }

    private static func component(_ component: FrameComponent) -> String {
        switch component {
        case .pixels(let points):
            return "\(DesignerText.number(Double(points))) pt"
        case .fraction(let fraction, let offset):
            let percent = DesignerText.number(Double(fraction * 100)) + "%"
            guard offset != 0 else { return percent }
            let sign = offset > 0 ? "+" : "−"
            return "\(percent) \(sign) \(DesignerText.number(Double(abs(offset)))) pt"
        }
    }
}
