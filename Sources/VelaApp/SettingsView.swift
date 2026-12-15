import SwiftUI
import VelaCore

enum FrameSummary {
    static func describe(_ frame: CustomFrame) -> String {
        "x \(component(frame.x)) · y \(component(frame.y)) · \(component(frame.width)) × \(component(frame.height))"
    }

    private static func component(_ component: FrameComponent) -> String {
        switch component {
        case .pixels(let points):
            return "\(number(points)) pt"
        case .fraction(let fraction, let offset):
            let percent = number(fraction * 100) + "%"
            guard offset != 0 else { return percent }
            let sign = offset > 0 ? "+" : "-"
            return "\(percent) \(sign) \(number(abs(offset))) pt"
        }
    }

    static func number(_ value: CGFloat) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded(), abs(rounded) < 1e12 {
            return String(Int(rounded))
        }
        var text = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), Double(rounded))
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    @State private var editorRequest: CustomCommandEditorRequest?

    var body: some View {
        Form {
            if let notice = model.notice {
                noticeSection(notice)
            }
            generalSection
            accessibilitySection
            customCommandsSection
            configSection
            if !model.snapshot.warnings.isEmpty {
                warningsSection
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 600, idealWidth: 640, minHeight: 560, idealHeight: 700)
        .sheet(item: $editorRequest) { request in
            CustomCommandEditor(model: model, original: request.original)
        }
    }

    // MARK: - General

    private var generalSection: some View {
        Section("General") {
            Picker(
                "Launch shortcut",
                selection: Binding(
                    get: { model.snapshot.config.hotkey },
                    set: { model.setHotkey($0) }
                )
            ) {
                ForEach(HotkeyPreset.allCases, id: \.self) { preset in
                    Text(preset.displayName).tag(preset)
                }
            }
            if model.snapshot.activeHotkey != model.snapshot.config.hotkey {
                Label(
                    "The configured shortcut isn't active. Pick another shortcut, or restart Vela.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.system(size: 12))
                .foregroundStyle(.orange)
            }
            Picker(
                "Repeated half press",
                selection: Binding(
                    get: { model.snapshot.config.halfRepeat },
                    set: { model.setHalfRepeat($0) }
                )
            ) {
                ForEach(HalfRepeatMode.allCases, id: \.self) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            Text("Snap always uses half the display. Cycle sizes steps through 50%, two-thirds, and one-third. Next display moves the half to the next display.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Accessibility

    private var accessibilitySection: some View {
        let trusted = model.snapshot.accessibilityTrusted
        return Section("Accessibility") {
            HStack(spacing: 8) {
                Image(systemName: trusted ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(trusted ? Color.green : Color.orange)
                Text(trusted ? "Accessibility permission is on." : "Accessibility permission is off.")
                    .font(.system(size: 13, weight: .medium))
            }
            Text("Vela uses Accessibility access to read the focused window and change its size or position. Allow Vela in System Settings › Privacy & Security › Accessibility.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("Open System Settings") {
                    model.openAccessibilitySettings()
                }
                Button("Recheck") {
                    model.recheckAccessibility()
                }
            }
        }
    }

    // MARK: - Custom commands

    private var customCommandsSection: some View {
        let commands = model.snapshot.config.customCommands
        return Section("Custom Commands") {
            if commands.isEmpty {
                Text("No custom commands yet. Add one to save a window frame you use often.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(commands, id: \.id) { command in
                    customCommandRow(command)
                }
            }
            Button {
                editorRequest = CustomCommandEditorRequest(original: nil)
            } label: {
                Label("Add Command…", systemImage: "plus")
            }
        }
    }

    private func customCommandRow(_ command: CustomCommand) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(command.title)
                    .font(.system(size: 13, weight: .semibold))
                HStack(spacing: 6) {
                    Text(command.id.rawValue)
                        .font(.system(size: 11, design: .monospaced))
                    Text("·")
                    Text(FrameSummary.describe(command.frame))
                        .font(.system(size: 11))
                }
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button("Edit") {
                editorRequest = CustomCommandEditorRequest(original: command)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            Button("Delete") {
                model.deleteCustom(command.id)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(.red)
        }
        .padding(.vertical, 2)
    }

    // MARK: - Config

    private var configSection: some View {
        Section("Config") {
            HStack(spacing: 10) {
                Button("Reload Config") {
                    model.reloadConfig()
                }
                Button("Reveal Config File") {
                    model.revealConfig()
                }
            }
            Text(model.snapshot.configPath)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
                .help(model.snapshot.configPath)
        }
    }

    // MARK: - Notice and warnings

    private func noticeSection(_ notice: SettingsNotice) -> some View {
        let tint: Color
        let symbol: String
        switch notice.tone {
        case .success:
            tint = Color.green
            symbol = "checkmark.circle.fill"
        case .warning:
            tint = Color.orange
            symbol = "exclamationmark.triangle.fill"
        case .error:
            tint = Color.red
            symbol = "exclamationmark.triangle.fill"
        }
        return Section {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(notice.text)
                        .font(.system(size: 13, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(notice.details.enumerated()), id: \.offset) { _, detail in
                        Text(detail)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(tint.opacity(0.28), lineWidth: 1)
            )
        }
    }

    private var warningsSection: some View {
        Section("Config Warnings") {
            ForEach(Array(model.snapshot.warnings.enumerated()), id: \.offset) { _, warning in
                VStack(alignment: .leading, spacing: 2) {
                    Text(warning.path.isEmpty ? "config.json" : warning.path)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.orange)
                    Text(warning.message)
                        .font(.system(size: 12.5))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 2)
            }
        }
    }
}
