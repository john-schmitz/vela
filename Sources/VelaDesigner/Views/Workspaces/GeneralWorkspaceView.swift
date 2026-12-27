import SwiftUI
import VelaCore

struct GeneralWorkspaceView: View {
    @ObservedObject var model: DesignerModel
    @Binding var confirmReload: Bool

    var body: some View {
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
}
