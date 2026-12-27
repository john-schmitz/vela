import SwiftUI
import VelaCore

struct DisabledCommandsWorkspaceView: View {
    @ObservedObject var model: DesignerModel

    var body: some View {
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
}
