import AppKit
import SwiftUI
import VelaCore

// MARK: - Generic field controls

struct DesignerFieldRow: View {
    let field: DesignEditField
    @ObservedObject var model: DesignerModel

    var body: some View {
        let value = model.value(for: field)
        let defaultValue = field.value(in: .default)
        let modified = LauncherDesignEditing.isModified(field, in: model.config.design)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(field.presentation.label)
                            .font(.system(size: 12, weight: .medium))
                        if modified {
                            Circle()
                                .fill(Color.orange)
                                .frame(width: 5, height: 5)
                                .help("Modified from the built-in default")
                                .accessibilityLabel("Modified")
                        }
                    }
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
            DesignerNumberField(
                value: number,
                range: range,
                presentation: field.presentation,
                onValid: { value, isSlider in
                    _ = model.apply(
                        .number(value),
                        to: field,
                        coalesceKey: isSlider ? field.path : nil
                    )
                },
                onDragStateChange: { isDragging in
                    if isDragging {
                        model.beginCoalescingUndo(key: field.path)
                    } else {
                        model.endCoalescingUndo()
                    }
                }
            )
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
            DesignerColorField(
                color: color,
                onPickerChange: { converted in
                    _ = model.apply(.color(converted), to: field, coalesceKey: "\(field.path)#picker")
                },
                onHexCommit: { converted in
                    model.endCoalescingUndo()
                    _ = model.apply(.color(converted), to: field)
                }
            )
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
}

struct DesignerNumberField: View {
    let value: Double
    let range: ClosedRange<Double>
    let presentation: DesignFieldPresentation
    let onValid: (Double, Bool) -> Void
    let onDragStateChange: ((Bool) -> Void)?
    @State private var text: String
    @State private var isDragging = false

    init(
        value: Double,
        range: ClosedRange<Double>,
        presentation: DesignFieldPresentation = DesignFieldPresentation(label: "Number"),
        onValid: @escaping (Double, Bool) -> Void,
        onDragStateChange: ((Bool) -> Void)? = nil
    ) {
        self.value = value
        self.range = range
        self.presentation = presentation
        self.onValid = onValid
        self.onDragStateChange = onDragStateChange
        _text = State(initialValue: DesignerText.number(value))
    }

    private func parseNumber(_ raw: String) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let value = Double(trimmed), value.isFinite, range.contains(value) else {
            return nil
        }
        return value
    }

    private var parsedValue: Double? {
        parseNumber(text)
    }

    private var clampedValue: Double {
        guard value.isFinite else { return range.lowerBound }
        return min(max(value, range.lowerBound), range.upperBound)
    }

    private var sliderStep: Double? {
        guard let step = presentation.step, step.isFinite, step > 0 else { return nil }
        return step
    }

    private var usesSlider: Bool {
        presentation.prefersSlider
            && range.lowerBound.isFinite
            && range.upperBound.isFinite
            && range.lowerBound < range.upperBound
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if usesSlider {
                HStack(spacing: 8) {
                    slider
                    numericField(expands: false)
                        .frame(width: 100)
                }
            } else {
                numericField(expands: true)
            }

            footer
        }
    }

    private var slider: some View {
        let binding = Binding<Double>(
            get: { clampedValue },
            set: { newValue in
                let snapped = DesignerText.snap(newValue, step: sliderStep, in: range)
                text = DesignerText.number(snapped)
                onValid(snapped, true)
            }
        )
        // Use a continuous AppKit slider track (avoiding dense tick-mark bars on wide ranges)
        // while snapping committed values to `sliderStep` in the binding setter.
        return Slider(value: binding, in: range, onEditingChanged: handleDragState)
            .controlSize(.small)
    }

    private func numericField(expands: Bool) -> some View {
        HStack(spacing: 4) {
            TextField(
                presentation.label,
                text: Binding(
                    get: { text },
                    set: { newText in
                        text = newText
                        if let parsed = parseNumber(newText) {
                            onValid(parsed, false)
                        }
                    }
                )
            )
            .textFieldStyle(.plain)
            .font(.system(size: 12, design: .monospaced))
            .multilineTextAlignment(expands ? .leading : .trailing)
            .frame(maxWidth: expands ? .infinity : nil)
            .onChange(of: value) { _, newValue in
                if parsedValue != newValue {
                    text = DesignerText.number(newValue)
                }
            }

            if let suffix = DesignerText.unitSuffix(for: presentation.unit) {
                Text(suffix)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(Color.primary.opacity(0.07))
                    )
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, expands ? 9 : 7)
        .frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(parsedValue == nil ? Color.red : Color.primary.opacity(0.10), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var footer: some View {
        if parsedValue == nil {
            Text("Enter a finite number from \(DesignerText.number(range.lowerBound)) to \(DesignerText.number(range.upperBound)).")
                .font(.system(size: 10))
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(rangeSummary)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
    }

    private var rangeSummary: String {
        var summary = "Range \(DesignerText.number(range.lowerBound)) … \(DesignerText.number(range.upperBound))"
        if presentation.unit == .opacity || presentation.unit == .fraction {
            summary += " · \(DesignerText.formattedPercent(clampedValue))"
        }
        return summary
    }

    private func handleDragState(_ editing: Bool) {
        guard isDragging != editing else { return }
        isDragging = editing
        onDragStateChange?(editing)
    }
}

struct DesignerColorField: View {
    let color: DesignColor
    let onPickerChange: (DesignColor) -> Void
    let onHexCommit: (DesignColor) -> Void
    @State private var hexText: String

    init(
        color: DesignColor,
        onPickerChange: @escaping (DesignColor) -> Void,
        onHexCommit: ((DesignColor) -> Void)? = nil
    ) {
        self.color = color
        self.onPickerChange = onPickerChange
        self.onHexCommit = onHexCommit ?? onPickerChange
        _hexText = State(initialValue: DesignerColorConversion.hexString(for: color))
    }

    private var parsedColor: DesignColor? {
        DesignerColorConversion.designColor(fromHex: hexText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                ColorPicker(
                    "Color (sRGB + opacity)",
                    selection: Binding(
                        get: { color.swiftUIColor },
                        set: { newColor in
                            if let converted = DesignerColorConversion.designColor(from: newColor) {
                                hexText = DesignerColorConversion.hexString(for: converted)
                                onPickerChange(converted)
                            }
                        }
                    ),
                    supportsOpacity: true
                )
                .labelsHidden()
                .fixedSize()

                TextField(
                    "#RRGGBB or #RRGGBBAA",
                    text: Binding(
                        get: { hexText },
                        set: { newText in
                            hexText = newText
                            if let parsed = DesignerColorConversion.designColor(fromHex: newText),
                               parsed != color {
                                onHexCommit(parsed)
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
                        .strokeBorder(parsedColor == nil ? Color.red : Color.primary.opacity(0.10), lineWidth: 1)
                )
                .onChange(of: color) { _, newColor in
                    if let parsedColor, parsedColor == newColor { return }
                    hexText = DesignerColorConversion.hexString(for: newColor)
                }
            }

            if parsedColor == nil {
                Text("Use #RRGGBB or #RRGGBBAA hex.")
                    .font(.system(size: 10))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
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
        let symbolName = trimmed
        let symbolExists = isValid && NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) != nil
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                previewBox(for: symbolName, exists: symbolExists)

                TextField(
                    "SF Symbol name",
                    text: Binding(
                        get: { text },
                        set: { newText in
                            text = newText
                            let candidate = newText.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !candidate.isEmpty, candidate.count <= 64 {
                                onValid(candidate)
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
            }

            Text(hint(symbolName: symbolName, exists: symbolExists))
                .font(.system(size: 10))
                .foregroundStyle(isValid ? (symbolExists ? Color.secondary : Color.orange) : Color.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func previewBox(for symbol: String, exists: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.045))
            if exists {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.primary)
            } else {
                Image(systemName: "questionmark.square.dashed")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(symbol.isEmpty ? Color.secondary : Color.orange)
            }
        }
        .frame(width: 28, height: 28)
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(
                    symbol.isEmpty || exists ? Color.primary.opacity(0.10) : Color.orange.opacity(0.55),
                    lineWidth: 1
                )
        )
        .accessibilityHidden(true)
        .help(previewHelp(for: symbol, exists: exists))
    }

    private func previewHelp(for symbol: String, exists: Bool) -> String {
        if symbol.isEmpty {
            return "Enter an SF Symbol name to preview it."
        }
        if exists {
            return "Resolved SF Symbol '\(symbol)'."
        }
        return "No SF Symbol named '\(symbol)' on this macOS."
    }

    private func hint(symbolName: String, exists: Bool) -> String {
        guard isValid else {
            return "Enter a non-empty symbol name of at most 64 characters."
        }
        if exists {
            return "Resolved SF Symbol '\(symbolName)'."
        }
        return "Unknown SF symbols fall back to Vela's built-in symbol."
    }
}
