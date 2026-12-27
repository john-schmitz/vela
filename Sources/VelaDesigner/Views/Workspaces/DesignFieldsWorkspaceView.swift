import SwiftUI
import VelaCore
import VelaLauncherUI

struct DesignerFieldGroup: Identifiable {
    let path: String
    let fields: [DesignEditField]
    var id: String { path }
}

struct DesignFieldsWorkspaceView: View {
    let title: String
    let subtitle: String
    let fields: [DesignEditField]
    @ObservedObject var model: DesignerModel

    var body: some View {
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

struct DesignerInspectionWorkspaceView: View {
    let selection: LauncherDesignInspectionTarget
    @ObservedObject var model: DesignerModel

    var body: some View {
        let fields = LauncherDesignInspection.matchingFields(for: selection.paths, in: model.designFields)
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
                subtitle: "\(fields.count) matching setting\(fields.count == 1 ? "" : "s") · \(selection.paths.joined(separator: " · "))",
                fields: fields,
                model: model
            )
        }
    }
}
