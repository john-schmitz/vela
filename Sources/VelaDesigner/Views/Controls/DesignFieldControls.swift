import SwiftUI
import VelaCore

// MARK: - Generic field controls

struct DesignerFieldRow: View {
    let field: DesignEditField
    @ObservedObject var model: DesignerModel

    var body: some View {
        let value = model.value(for: field)
        let defaultValue = field.value(in: .default)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(DesignerText.title(leaf(of: field.path)))
                        .font(.system(size: 12, weight: .medium))
                    Text(field.path)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .lineLimit(2)
                }
                Spacer(minLength: 6)
                Button {
                    model.reset(field)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
                .disabled(DesignerEditValues.equal(value, defaultValue))
                .help("Reset \(field.path) to its built-in default")
            }
            control(for: value)
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func control(for value: DesignEditValue) -> some View {
        switch (field.kind, value) {
        case (.number(let range), .number(let number)):
            DesignerNumberField(value: number, range: range) { value in
                _ = model.apply(.number(value), to: field)
            }
        case (.flag, .flag(let enabled)):
            Toggle("Enabled", isOn: Binding(get: { enabled }, set: { model.apply(.flag($0), to: field) }))
                .toggleStyle(.switch)
                .font(.system(size: 11.5))
        case (.choice(let options), .choice(let selection)):
            Picker(
                "Value",
                selection: Binding(get: { selection }, set: { model.apply(.choice($0), to: field) })
            ) {
                ForEach(options, id: \.self) { option in
                    Text(DesignerText.title(option)).tag(option)
                }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
        case (.color, .color(let color)):
            ColorPicker(
                "Color (sRGB + opacity)",
                selection: Binding(
                    get: { color.swiftUIColor },
                    set: { newColor in
                        if let converted = DesignerColorConversion.designColor(from: newColor) {
                            _ = model.apply(.color(converted), to: field)
                        }
                    }
                ),
                supportsOpacity: true
            )
            .font(.system(size: 11.5))
        case (.symbol, .symbol(let symbol)):
            DesignerSymbolTextField(value: symbol) { value in
                _ = model.apply(.symbol(value), to: field)
            }
        default:
            Label("The descriptor's value and editor kind don't match.", systemImage: "exclamationmark.triangle")
                .font(.system(size: 11))
                .foregroundStyle(.orange)
        }
    }

    private func leaf(of path: String) -> String {
        path.split(separator: ".").last.map(String.init) ?? path
    }
}

struct DesignerNumberField: View {
    let value: Double
    let range: ClosedRange<Double>
    let onValid: (Double) -> Void
    @State private var text: String

    init(value: Double, range: ClosedRange<Double>, onValid: @escaping (Double) -> Void) {
        self.value = value
        self.range = range
        self.onValid = onValid
        _text = State(initialValue: DesignerText.number(value))
    }

    private var parsedValue: Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = Double(trimmed), value.isFinite, range.contains(value) else {
            return nil
        }
        return value
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            TextField(
                "Number",
                text: Binding(
                    get: { text },
                    set: { newText in
                        text = newText
                        if let parsedValue {
                            onValid(parsedValue)
                        }
                    }
                )
            )
            .textFieldStyle(.plain)
            .font(.system(size: 12, design: .monospaced))
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(parsedValue == nil ? Color.red : Color.primary.opacity(0.10), lineWidth: 1)
            )
            .onChange(of: value) { _, newValue in
                if parsedValue != newValue {
                    text = DesignerText.number(newValue)
                }
            }

            if parsedValue == nil {
                Text("Enter a finite number from \(DesignerText.number(range.lowerBound)) to \(DesignerText.number(range.upperBound)).")
                    .font(.system(size: 10))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Range \(DesignerText.number(range.lowerBound)) … \(DesignerText.number(range.upperBound))")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct DesignerSymbolTextField: View {
    let value: String
    let onValid: (String) -> Void
    @State private var text: String

    init(value: String, onValid: @escaping (String) -> Void) {
        self.value = value
        self.onValid = onValid
        _text = State(initialValue: value)
    }

    private var trimmed: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isValid: Bool {
        !trimmed.isEmpty && trimmed.count <= 64
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            TextField(
                "SF Symbol name",
                text: Binding(
                    get: { text },
                    set: { newText in
                        text = newText
                        if isValid {
                            onValid(trimmed)
                        }
                    }
                )
            )
            .textFieldStyle(.plain)
            .font(.system(size: 11.5, design: .monospaced))
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(isValid ? Color.primary.opacity(0.10) : Color.red, lineWidth: 1)
            )
            .onChange(of: value) { _, newValue in
                if trimmed != newValue {
                    text = newValue
                }
            }
            Text(isValid ? "Unknown symbols fall back to Vela's built-in symbol." : "Enter a non-empty symbol name of at most 64 characters.")
                .font(.system(size: 10))
                .foregroundStyle(isValid ? Color.secondary : Color.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
