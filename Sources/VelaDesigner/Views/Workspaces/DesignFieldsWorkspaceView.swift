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
        let compoundPreview = DesignerCompoundGroupKind.resolve(
            fields: group.fields,
            design: model.config.design
        )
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
                    if let compoundPreview {
                        DesignerCompoundGroupChip(kind: compoundPreview)
                            .padding(.top, 1)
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

// MARK: - Compound group previews

enum DesignerCompoundGroupKind: Equatable {
    case textStyle(size: Double, weight: String)
    case gradient(start: DesignColor, end: DesignColor)
    case stroke(color: DesignColor, width: Double)
    case shadow(color: DesignColor, radius: Double, offsetY: Double)

    static func resolve(fields: [DesignEditField], design: LauncherDesign) -> DesignerCompoundGroupKind? {
        var byLeaf: [String: DesignEditField] = [:]
        for field in fields {
            guard let leaf = field.path.split(separator: ".").last else { continue }
            byLeaf[String(leaf)] = field
        }

        if let color = colorValue(byLeaf["color"], in: design),
           let radius = numberValue(byLeaf["radius"], in: design),
           let offsetY = numberValue(byLeaf["offsetY"], in: design) {
            return .shadow(color: color, radius: radius, offsetY: offsetY)
        }

        if let color = colorValue(byLeaf["color"], in: design),
           let width = numberValue(byLeaf["width"], in: design) {
            return .stroke(color: color, width: width)
        }

        if let start = colorValue(byLeaf["start"], in: design),
           let end = colorValue(byLeaf["end"], in: design) {
            return .gradient(start: start, end: end)
        }

        if let size = numberValue(byLeaf["size"], in: design),
           let weight = choiceValue(byLeaf["weight"], in: design),
           DesignWeight(rawValue: weight) != nil {
            return .textStyle(size: size, weight: weight)
        }

        return nil
    }

    private static func colorValue(_ field: DesignEditField?, in design: LauncherDesign) -> DesignColor? {
        guard let field, case .color(let color) = field.value(in: design) else { return nil }
        return color
    }

    private static func numberValue(_ field: DesignEditField?, in design: LauncherDesign) -> Double? {
        guard let field, case .number(let number) = field.value(in: design) else { return nil }
        return number
    }

    private static func choiceValue(_ field: DesignEditField?, in design: LauncherDesign) -> String? {
        guard let field, case .choice(let selection) = field.value(in: design) else { return nil }
        return selection
    }
}

struct DesignerCompoundGroupChip: View {
    let kind: DesignerCompoundGroupKind

    var body: some View {
        switch kind {
        case .textStyle(let size, let weight):
            Text("Aa \(DesignerText.number(size))pt \(DesignerText.title(weight))")
                .font(.system(size: min(max(CGFloat(size), 9), 15), weight: fontWeight(for: weight)))
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .fixedSize()
                .help("Live preview of this text style")

        case .gradient(let start, let end):
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [start.swiftUIColor, end.swiftUIColor],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 52, height: 18)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                )
                .help("Live preview of this gradient")

        case .stroke(let color, let width):
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(color.swiftUIColor, lineWidth: min(max(CGFloat(width), 0.75), 4))
            }
            .frame(width: 38, height: 18)
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
            )
            .help("Live preview of this stroke")

        case .shadow(let color, let radius, let offsetY):
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.primary.opacity(0.9))
                    .frame(width: 20, height: 10)
                    .shadow(
                        color: color.swiftUIColor,
                        radius: min(max(CGFloat(radius), 0), 8),
                        x: 0,
                        y: min(max(CGFloat(offsetY), -8), 8)
                    )
            }
            .frame(width: 38, height: 18)
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
            )
            .help("Live preview of this shadow")
        }
    }

    private func fontWeight(for raw: String) -> Font.Weight {
        switch DesignWeight(rawValue: raw) {
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case nil: return .regular
        }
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
