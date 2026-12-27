import SwiftUI
import VelaCore
import VelaLauncherUI

struct OverridesWorkspaceView: View {
    @ObservedObject var model: DesignerModel
    @State private var arbitraryOverrideID = ""
    @State private var arbitraryOverrideIssue: String?

    var body: some View {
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
}
