import AppKit
import SwiftUI
import VelaCore

// MARK: - Window chrome

struct DesignerHeaderBar: View {
    @ObservedObject var model: DesignerModel
    @Binding var confirmReload: Bool

    var body: some View {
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

            HStack(spacing: 4) {
                Button {
                    model.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                }
                .disabled(!model.canUndo)
                .help("Undo (⌘Z)")
                .accessibilityLabel("Undo")

                Button {
                    model.redo()
                } label: {
                    Image(systemName: "arrow.uturn.forward")
                }
                .disabled(!model.canRedo)
                .help("Redo (⇧⌘Z)")
                .accessibilityLabel("Redo")
            }
            .controlSize(.small)

            Menu {
                Button("Copy Design JSON") {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    pasteboard.setString(model.copyDesignJSON(), forType: .string)
                }
                Button("Paste Design JSON") {
                    let text = NSPasteboard.general.string(forType: .string) ?? ""
                    _ = model.importDesignJSON(text)
                }
            } label: {
                Image(systemName: "curlybraces")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Copy or paste design-only JSON overrides")
            .accessibilityLabel("Design JSON")

            Divider()
                .frame(height: 18)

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
}

struct DesignerFooterBar: View {
    @ObservedObject var model: DesignerModel

    var body: some View {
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
}

struct DesignerWarningsBanner: View {
    @ObservedObject var model: DesignerModel
    @Binding var isExpanded: Bool

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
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
}

struct DesignerMessageBanner: View {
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
