import SwiftUI
import VelaCore
import VelaLauncherUI

struct CustomCommandsWorkspaceView: View {
    @ObservedObject var model: DesignerModel
    @Binding var editorRequest: CustomCommandEditorRequest?

    var body: some View {
        Group {
            DesignerWorkspaceHeader(
                title: "Custom Commands",
                subtitle: "Reusable window frames appear in the real command catalog and preview."
            )
            Button {
                editorRequest = CustomCommandEditorRequest(original: nil)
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
                                    editorRequest = CustomCommandEditorRequest(original: command)
                                }
                                .controlSize(.small)
                                Button("Delete") { model.deleteCustomCommand(command.id) }
                                    .controlSize(.small)
                                    .tint(.red)
                            }
                            Text(command.frame.formattedSummary)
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
}
