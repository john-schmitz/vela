import AppKit
import SwiftUI
import VelaCore
import VelaLauncherUI

enum DesignerCategory: String, CaseIterable, Identifiable {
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

    func fields(in allFields: [DesignEditField]) -> [DesignEditField] {
        guard let root = designRoot else { return [] }
        return allFields.filter { field in
            let path = field.path.hasPrefix("design.") ? String(field.path.dropFirst("design.".count)) : field.path
            return path == root || path.hasPrefix(root + ".")
        }
    }
}

struct DesignerView: View {
    @ObservedObject var model: DesignerModel
    @State private var category: DesignerCategory = .general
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
                DesignerSidebar(model: model, category: $category)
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

    @ViewBuilder
    private var workspace: some View {
        let filter = model.fieldFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let selection = model.inspectionSelection {
                    DesignerInspectionWorkspaceView(selection: selection, model: model)
                } else if !filter.isEmpty {
                    let matches = filteredFields(model.designFields, filter: filter)
                    DesignFieldsWorkspaceView(
                        title: "Matching Design Fields",
                        subtitle: "\(matches.count) descriptor\(matches.count == 1 ? "" : "s") across the complete design schema.",
                        fields: matches,
                        model: model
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
                    default:
                        DesignFieldsWorkspaceView(
                            title: category.title,
                            subtitle: "All values are read from and applied through VelaCore's design editing schema.",
                            fields: category.fields(in: model.designFields),
                            model: model
                        )
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func filteredFields(_ fields: [DesignEditField], filter: String) -> [DesignEditField] {
        fields.filter { field in
            let searchable = "\(field.path) \(DesignerText.title(field.path)) \(DesignerText.humanReadablePath(field.path))"
            return searchable.localizedCaseInsensitiveContains(filter)
        }
    }
}
