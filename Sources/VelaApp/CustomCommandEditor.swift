import SwiftUI
import VelaCore

struct CustomCommandEditorRequest: Identifiable {
    let id = UUID()
    let original: CustomCommand?
}

struct ComponentEditorState: Equatable {
    enum Unit: String, CaseIterable, Identifiable {
        case fraction = "Fraction"
        case pixels = "Pixels"

        var id: String { rawValue }
    }

    enum Parsed {
        case value(FrameComponent)
        case error(String)
    }

    var unit: Unit
    var valueText: String
    var offsetText: String

    init(component: FrameComponent) {
        switch component {
        case .fraction(let fraction, let offset):
            unit = .fraction
            valueText = Self.format(fraction)
            offsetText = Self.format(offset)
        case .pixels(let points):
            unit = .pixels
            valueText = Self.format(points)
            offsetText = "0"
        }
    }

    func parsed(label: String) -> Parsed {
        let trimmedValue = valueText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Self.parseNumber(trimmedValue) else {
            return .error("\(label) value must be a number.")
        }
        switch unit {
        case .pixels:
            return .value(.pixels(CGFloat(value)))
        case .fraction:
            let trimmedOffset = offsetText.trimmingCharacters(in: .whitespacesAndNewlines)
            let offset: Double
            if trimmedOffset.isEmpty {
                offset = 0
            } else if let parsed = Self.parseNumber(trimmedOffset) {
                offset = parsed
            } else {
                return .error("\(label) offset must be a number.")
            }
            return .value(.fraction(CGFloat(value), offset: CGFloat(offset)))
        }
    }

    static func parseNumber(_ text: String) -> Double? {
        guard !text.isEmpty, let value = Double(text), value.isFinite else { return nil }
        return value
    }

    static func format(_ value: CGFloat) -> String {
        guard value.isFinite else { return "" }
        let double = Double(value)
        if double == double.rounded(), abs(double) < 1e15 {
            return String(Int(double))
        }
        return String(double)
    }
}

struct CustomCommandEditor: View {
    @ObservedObject var model: SettingsModel
    let original: CustomCommand?
    @Environment(\.dismiss) private var dismiss

    @State private var idText: String
    @State private var titleText: String
    @State private var keywordsText: String
    @State private var xRow: ComponentEditorState
    @State private var yRow: ComponentEditorState
    @State private var widthRow: ComponentEditorState
    @State private var heightRow: ComponentEditorState
    @State private var saveIssues: [String] = []

    init(model: SettingsModel, original: CustomCommand?) {
        self.model = model
        self.original = original
        _idText = State(initialValue: original?.id.rawValue ?? "")
        _titleText = State(initialValue: original?.title ?? "")
        _keywordsText = State(initialValue: original?.keywords.joined(separator: ", ") ?? "")
        let frame = original?.frame ?? CustomFrame(
            x: .fraction(0.25, offset: 0),
            y: .fraction(0.25, offset: 0),
            width: .fraction(0.5, offset: 0),
            height: .fraction(0.5, offset: 0)
        )
        _xRow = State(initialValue: ComponentEditorState(component: frame.x))
        _yRow = State(initialValue: ComponentEditorState(component: frame.y))
        _widthRow = State(initialValue: ComponentEditorState(component: frame.width))
        _heightRow = State(initialValue: ComponentEditorState(component: frame.height))
    }

    var body: some View {
        let evaluation = evaluate()
        let issues = evaluation.issues + saveIssues
        let canSave = evaluation.draft != nil && evaluation.issues.isEmpty
        VStack(alignment: .leading, spacing: 16) {
            Text(original == nil ? "Add Custom Command" : "Edit Custom Command")
                .font(.system(size: 17, weight: .semibold))
            identityFields
            frameEditor
            if !issues.isEmpty {
                issueList(issues)
            }
            HStack(spacing: 10) {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button {
                    if let draft = evaluation.draft {
                        save(draft)
                    }
                } label: {
                    saveLabel(isEnabled: canSave)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
        }
        .padding(24)
        .frame(width: 600)
        .onChange(of: inputSignature) { _, _ in
            saveIssues = []
        }
    }

    private var inputSignature: String {
        [
            idText, titleText, keywordsText,
            xRow.unit.rawValue, xRow.valueText, xRow.offsetText,
            yRow.unit.rawValue, yRow.valueText, yRow.offsetText,
            widthRow.unit.rawValue, widthRow.valueText, widthRow.offsetText,
            heightRow.unit.rawValue, heightRow.valueText, heightRow.offsetText,
        ].joined(separator: "\u{1F}")
    }

    private func saveLabel(isEnabled: Bool) -> some View {
        Text("Save")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.white.opacity(isEnabled ? 1.0 : 0.5))
            .padding(.horizontal, 18)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isEnabled
                                ? [
                                    Color(red: 0.28, green: 0.54, blue: 1.0),
                                    Color(red: 0.34, green: 0.42, blue: 0.96)
                                ]
                                : [Color.white.opacity(0.14), Color.white.opacity(0.12)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.white.opacity(isEnabled ? 0.20 : 0.08), lineWidth: 1)
            )
    }

    private var identityFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            labeledField("ID", text: $idText, prompt: "notes-corner", mono: true)
            labeledField("Title", text: $titleText, prompt: "Notes Corner", mono: false)
            labeledField("Keywords", text: $keywordsText, prompt: "scratch, side", mono: false)
            Text("Optional keywords are separated by commas. IDs use lowercase letters, digits, and single hyphens.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 468, alignment: .leading)
                .padding(.leading, 84)
        }
    }

    private func labeledField(
        _ label: String,
        text: Binding<String>,
        prompt: String,
        mono: Bool
    ) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .trailing)
            TextField(prompt, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 13, design: mono ? .monospaced : .default))
                .frame(width: 468)
        }
    }

    private var frameEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Frame")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 72, alignment: .trailing)
                Text("Unit")
                    .frame(width: 150, alignment: .leading)
                Text("Value")
                    .frame(width: 100, alignment: .leading)
                Text("Offset (pt)")
                    .frame(width: 100, alignment: .leading)
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.tertiary)

            ComponentRow(label: "X", state: $xRow)
            ComponentRow(label: "Y", state: $yRow)
            ComponentRow(label: "Width", state: $widthRow)
            ComponentRow(label: "Height", state: $heightRow)

            Text("Fractions are a share of the visible frame (0 to 1). Pixels are points from its top-left corner. Width and height take a fraction, pixels, or both with an offset.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 468, alignment: .leading)
                .padding(.leading, 84)
                .padding(.top, 2)
        }
    }

    private func issueList(_ issues: [String]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(issues.enumerated()), id: \.offset) { _, issue in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                    Text(issue)
                        .font(.system(size: 12))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Color(red: 1.0, green: 0.48, blue: 0.44))
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .frame(width: 552, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.red.opacity(0.10)))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.red.opacity(0.25), lineWidth: 1)
        )
    }

    private struct Evaluation {
        let draft: CustomCommandDraft?
        let issues: [String]
    }

    private func evaluate() -> Evaluation {
        var parseIssues: [String] = []
        func component(_ parsed: ComponentEditorState.Parsed, into list: inout [String]) -> FrameComponent? {
            switch parsed {
            case .value(let component):
                return component
            case .error(let message):
                list.append(message)
                return nil
            }
        }
        let x = component(xRow.parsed(label: "X"), into: &parseIssues)
        let y = component(yRow.parsed(label: "Y"), into: &parseIssues)
        let width = component(widthRow.parsed(label: "Width"), into: &parseIssues)
        let height = component(heightRow.parsed(label: "Height"), into: &parseIssues)
        guard let x, let y, let width, let height else {
            return Evaluation(draft: nil, issues: parseIssues)
        }

        let keywords = keywordsText
            .split(separator: ",", omittingEmptySubsequences: true)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let draft = CustomCommandDraft(
            id: idText,
            title: titleText,
            keywords: keywords,
            frame: CustomFrame(x: x, y: y, width: width, height: height)
        )
        switch CustomCommandRules.makeCommand(draft, against: model.snapshot.config, replacing: original?.id) {
        case .success:
            return Evaluation(draft: draft, issues: [])
        case .failure(let warnings):
            return Evaluation(draft: draft, issues: SettingsModel.details(for: warnings))
        }
    }

    private func save(_ draft: CustomCommandDraft) {
        saveIssues = []
        switch model.saveCustom(draft, replacing: original?.id) {
        case .saved:
            dismiss()
        case .invalid(let warnings):
            saveIssues = SettingsModel.details(for: warnings)
        case .failed(let message):
            saveIssues = [message]
        }
    }
}

private struct ComponentRow: View {
    let label: String
    @Binding var state: ComponentEditorState

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .trailing)
            Picker(
                "Unit",
                selection: Binding(
                    get: { state.unit },
                    set: { newUnit in
                        guard newUnit != state.unit else { return }
                        state.unit = newUnit
                        state.valueText = ""
                        state.offsetText = "0"
                    }
                )
            ) {
                ForEach(ComponentEditorState.Unit.allCases) { unit in
                    Text(unit.rawValue).tag(unit)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 150)
            TextField(state.unit == .fraction ? "0 to 1" : "Points", text: $state.valueText)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12.5, design: .monospaced))
                .frame(width: 100)
            if state.unit == .fraction {
                TextField("0", text: $state.offsetText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12.5, design: .monospaced))
                    .frame(width: 100)
            } else {
                Text("—")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.tertiary)
                    .frame(width: 100, alignment: .leading)
            }
        }
    }
}
