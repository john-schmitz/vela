import SwiftUI
import VelaCore
import VelaLauncherUI

struct DesignerFieldGroup: Identifiable {
    let path: String
    let fields: [DesignEditField]
    var id: String { path }

    /// Raw schema prefix (including the `design.` root) for `LauncherDesignEditing.reset(prefix:in:)`.
    var resetPrefix: String {
        path.isEmpty ? "design" : "design.\(path)"
    }
}

struct DesignFieldsWorkspaceView: View {
    let title: String
    let subtitle: String
    let fields: [DesignEditField]
    @ObservedObject var model: DesignerModel
    var section: DesignSection? = nil
    var emptyTitle: String = "No matching fields"
    var emptyMessage: String = "Try a path, property name, or a different design category."

    var body: some View {
        Group {
            header
            if fields.isEmpty {
                DesignerEmptyState(
                    symbol: "magnifyingglass",
                    title: emptyTitle,
                    message: emptyMessage
                )
            } else {
                let groups = Dictionary(grouping: fields) { field in
                    normalizedDesignPath(field.path).split(separator: ".").dropLast().joined(separator: ".")
                }
                ForEach(groups.keys.sorted().map { DesignerFieldGroup(path: $0, fields: groups[$0] ?? []) }) { group in
                    groupCard(group)
                }
            }
        }
    }

    @ViewBuilder
    private var header: some View {
        if let section {
            let modifiedCount = model.modifiedFieldCount(in: section)
            HStack(alignment: .top, spacing: 12) {
                DesignerWorkspaceHeader(title: title, subtitle: subtitle)
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 5) {
                    Button("Reset Section") {
                        model.resetSection(section)
                    }
                    .controlSize(.small)
                    .disabled(modifiedCount == 0)
                    .help("Reset every design value in \(section.title) to its built-in default")
                    if modifiedCount > 0 {
                        Text("\(modifiedCount) modified")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.orange)
                    }
                }
                .fixedSize()
            }
        } else {
            DesignerWorkspaceHeader(title: title, subtitle: subtitle)
        }
    }

    @ViewBuilder
    private func groupCard(_ group: DesignerFieldGroup) -> some View {
        let modifiedCount = group.fields.filter {
            LauncherDesignEditing.isModified($0, in: model.config.design)
        }.count
        DesignerCard {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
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
                    Spacer(minLength: 6)
                    VStack(alignment: .trailing, spacing: 3) {
                        Button("Reset Group") {
                            model.resetPrefix(group.resetPrefix)
                        }
                        .controlSize(.small)
                        .disabled(modifiedCount == 0)
                        .help("Reset \(group.path.isEmpty ? "design" : group.path) fields to their built-in defaults")
                        if modifiedCount > 0 {
                            Text("\(modifiedCount) modified")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.orange)
                        }
                    }
                    .fixedSize()
                }
                .padding(.bottom, 8)

                ForEach(Array(group.fields.enumerated()), id: \.element.id) { index, field in
                    DesignerFieldRow(field: field, model: model)
                    if index < group.fields.count - 1 {
                        Divider()
                            .padding(.vertical, 11)
                    }
                }
            }
        }
    }

    private func normalizedDesignPath(_ path: String) -> String {
        path.hasPrefix("design.") ? String(path.dropFirst("design.".count)) : path
    }
}

struct DesignerInspectionWorkspaceView: View {
    let selection: LauncherDesignInspectionTarget
    @ObservedObject var model: DesignerModel
    var showModifiedOnly: Bool = false

    var body: some View {
        let allFields = LauncherDesignInspection.matchingFields(for: selection.paths, in: model.designFields)
        let fields = showModifiedOnly
            ? allFields.filter { LauncherDesignEditing.isModified($0, in: model.config.design) }
            : allFields
        Group {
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
            DesignFieldsWorkspaceView(
                title: selection.title,
                subtitle: "\(fields.count) matching setting\(fields.count == 1 ? "" : "s") · \(selection.paths.joined(separator: " · "))\(showModifiedOnly ? " · Modified only" : "")",
                fields: fields,
                model: model,
                emptyTitle: showModifiedOnly ? "No modified fields in this selection" : "No matching fields",
                emptyMessage: showModifiedOnly
                    ? "Edit a field that affects \(selection.title) to see it listed here."
                    : "Try a path, property name, or a different design category."
            )
        }
    }
}
