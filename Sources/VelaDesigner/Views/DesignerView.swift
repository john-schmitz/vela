import AppKit
import SwiftUI
import VelaCore
import VelaLauncherUI

enum DesignerCategory: Hashable, Identifiable {
    case general
    case customCommands
    case disabledCommands
    case overrides
    case designSection(String)

    static let configurationCategories: [DesignerCategory] = [
        .general,
        .customCommands,
        .disabledCommands,
        .overrides,
    ]

    init(section: DesignSection) {
        self = .designSection(section.key)
    }

    var id: String {
        switch self {
        case .general: return "general"
        case .customCommands: return "customCommands"
        case .disabledCommands: return "disabledCommands"
        case .overrides: return "overrides"
        case .designSection(let key): return "design.\(key)"
        }
    }

    var title: String {
        switch self {
        case .general: return "General"
        case .customCommands: return "Custom Commands"
        case .disabledCommands: return "Disabled Commands"
        case .overrides: return "Overrides"
        case .designSection(let key): return DesignerText.title(key)
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .customCommands: return "rectangle.inset.filled.and.person.filled"
        case .disabledCommands: return "slash.circle"
        case .overrides: return "slider.horizontal.2.square"
        case .designSection: return "paintbrush"
        }
    }

    func section(in sections: [DesignSection]) -> DesignSection? {
        guard case .designSection(let key) = self else { return nil }
        return sections.first { $0.key == key }
    }
}

struct DesignerView: View {
    @ObservedObject var model: DesignerModel
    @State private var category: DesignerCategory = .general
    @State private var showModifiedOnly = false
    @State private var editorRequest: CustomCommandEditorRequest?
    @State private var confirmReload = false
    @State private var warningsExpanded = false

    var body: some View {
        VStack(spacing: 0) {
            DesignerHeaderBar(model: model, confirmReload: $confirmReload)
            Divider()
            if !model.warnings.isEmpty {
                DesignerWarningsBanner(model: model, isExpanded: $warningsExpanded)
                Divider()
            }
            if let error = model.errorMessage {
                DesignerMessageBanner(text: error, tint: .red, symbol: "exclamationmark.triangle.fill")
                Divider()
            }
            HStack(spacing: 0) {
                DesignerSidebar(
                    model: model,
                    category: $category,
                    showModifiedOnly: $showModifiedOnly
                )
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
            DesignerFooterBar(model: model)
        }
        .frame(minWidth: 1100, minHeight: 700)
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(item: $editorRequest) { request in
            CustomCommandEditorView(
                config: model.config,
                original: request.original,
                subtitle: "Changes update the preview now and are written only when you save the config.",
                createButtonTitle: "Add",
                saveButtonTitle: "Apply"
            ) { draft, replacing in
                model.upsertCustomCommand(draft, replacing: replacing).formattedDetails
            }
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

    // MARK: - Navigation and workspace

    private var currentSection: DesignSection? {
        category.section(in: model.designSections)
    }

    @ViewBuilder
    private var workspace: some View {
        let filter = model.fieldFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let selection = model.inspectionSelection {
                    DesignerInspectionWorkspaceView(
                        selection: selection,
                        model: model,
                        showModifiedOnly: showModifiedOnly
                    )
                } else if !filter.isEmpty {
                    let matches = filteredFields(
                        showModifiedOnly
                            ? modifiedFields(model.designFields)
                            : model.designFields,
                        filter: filter
                    )
                    DesignFieldsWorkspaceView(
                        title: showModifiedOnly ? "Modified Matching Design Fields" : "Matching Design Fields",
                        subtitle: showModifiedOnly
                            ? "\(matches.count) modified descriptor\(matches.count == 1 ? "" : "s") matching \u{201C}\(filter)\u{201D}."
                            : "\(matches.count) descriptor\(matches.count == 1 ? "" : "s") across the complete design schema.",
                        fields: matches,
                        model: model,
                        emptyTitle: showModifiedOnly
                            ? "No modified fields match \u{201C}\(filter)\u{201D}"
                            : "No matching fields",
                        emptyMessage: showModifiedOnly
                            ? "Modified design fields will appear here once you change a value."
                            : "Try a path, property name, label, or a different design category."
                    )
                } else if let section = currentSection {
                    let allFields = LauncherDesignEditing.fields(in: section)
                    let displayed = showModifiedOnly ? modifiedFields(allFields) : allFields
                    DesignFieldsWorkspaceView(
                        title: section.title,
                        subtitle: showModifiedOnly
                            ? "\(displayed.count) modified field\(displayed.count == 1 ? "" : "s") in \(section.title)."
                            : "All values are read from and applied through VelaCore's design editing schema.",
                        fields: displayed,
                        model: model,
                        section: section,
                        emptyTitle: showModifiedOnly
                            ? "No modified fields in \(section.title)"
                            : "No matching fields",
                        emptyMessage: showModifiedOnly
                            ? "Edit a field in \(section.title) to see it listed here."
                            : "Try a path, property name, label, or a different design category."
                    )
                } else if showModifiedOnly {
                    let modified = modifiedFields(model.designFields)
                    DesignFieldsWorkspaceView(
                        title: "Modified Design Fields",
                        subtitle: "\(modified.count) modified field\(modified.count == 1 ? "" : "s") across the complete design schema.",
                        fields: modified,
                        model: model,
                        emptyTitle: "No modified fields",
                        emptyMessage: "Change a design value to see it listed here."
                    )
                } else {
                    switch category {
                    case .general:
                        GeneralWorkspaceView(model: model, confirmReload: $confirmReload)
                    case .customCommands:
                        CustomCommandsWorkspaceView(model: model, editorRequest: $editorRequest)
                    case .disabledCommands:
                        DisabledCommandsWorkspaceView(model: model)
                    case .overrides:
                        OverridesWorkspaceView(model: model)
                    case .designSection:
                        DesignerEmptyState(
                            symbol: "rectangle.dashed",
                            title: "Design section unavailable",
                            message: "This design section is not present in the current schema."
                        )
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func modifiedFields(_ fields: [DesignEditField]) -> [DesignEditField] {
        fields.filter { LauncherDesignEditing.isModified($0, in: model.config.design) }
    }

    private func filteredFields(_ fields: [DesignEditField], filter: String) -> [DesignEditField] {
        fields.filter { field in
            let searchable = [
                field.path,
                field.presentation.label,
                DesignerText.title(field.path),
                DesignerText.humanReadablePath(field.path),
            ].joined(separator: " ")
            return searchable.localizedCaseInsensitiveContains(filter)
        }
    }
}
