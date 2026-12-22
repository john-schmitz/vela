import SwiftUI
import VelaCore

struct DesignerCustomCommandEditorRequest: Identifiable {
    let id = UUID()
    let original: CustomCommand?
}

private struct DesignerComponentEditorState: Equatable {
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
        let valueString = valueText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Self.parseNumber(valueString) else {
            return .error("\(label) value must be a finite number.")
        }
        switch unit {
        case .pixels:
            return .value(.pixels(CGFloat(value)))
        case .fraction:
            let offsetString = offsetText.trimmingCharacters(in: .whitespacesAndNewlines)
            let offset: Double
            if offsetString.isEmpty {
                offset = 0
            } else if let parsed = Self.parseNumber(offsetString) {
                offset = parsed
            } else {
                return .error("\(label) offset must be a finite number.")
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

struct DesignerCustomCommandEditor: View {
    @ObservedObject var model: DesignerModel
    let original: CustomCommand?
    @Environment(\.dismiss) private var dismiss

    @State private var idText: String
    @State private var titleText: String
    @State private var keywordsText: String
    @State private var xRow: DesignerComponentEditorState
    @State private var yRow: DesignerComponentEditorState
    @State private var widthRow: DesignerComponentEditorState
    @State private var heightRow: DesignerComponentEditorState
    @State private var applyIssues: [String] = []

    init(model: DesignerModel, original: CustomCommand?) {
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
        _xRow = State(initialValue: DesignerComponentEditorState(component: frame.x))
        _yRow = State(initialValue: DesignerComponentEditorState(component: frame.y))
        _widthRow = State(initialValue: DesignerComponentEditorState(component: frame.width))
        _heightRow = State(initialValue: DesignerComponentEditorState(component: frame.height))
    }

    var body: some View {
        let evaluation = evaluate()
        let issues = evaluation.issues + applyIssues
        let canApply = evaluation.draft != nil && evaluation.issues.isEmpty

        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "rectangle.inset.filled.and.person.filled")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.blue)
                VStack(alignment: .leading, spacing: 3) {
                    Text(original == nil ? "Add Custom Command" : "Edit Custom Command")
                        .font(.system(size: 18, weight: .semibold))
                    Text("Changes update the preview now and are written only when you save the config.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }

            identityFields
            frameEditor

            if !issues.isEmpty {
                issueList(issues)
            }

            HStack(spacing: 10) {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(original == nil ? "Add Command" : "Apply Changes") {
                    guard let draft = evaluation.draft else { return }
                    let warnings = model.upsertCustomCommand(draft, replacing: original?.id)
                    if warnings.isEmpty {
                        dismiss()
                    } else {
                        applyIssues = DesignerModel.details(for: warnings)
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!canApply)
            }
        }
        .padding(24)
        .frame(width: 640)
        .onChange(of: inputSignature) { _, _ in
            applyIssues = []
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

    private var identityFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            labeledField("ID", text: $idText, prompt: "notes-corner", mono: true)
            labeledField("Title", text: $titleText, prompt: "Notes Corner", mono: false)
            labeledField("Keywords", text: $keywordsText, prompt: "scratch, side", mono: false)
            Text("Optional keywords are comma-separated (at most 8). IDs use lowercase letters, digits, and single hyphens.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 86)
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
                .frame(width: 74, alignment: .trailing)
            TextField(prompt, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 13, design: mono ? .monospaced : .default))
        }
    }

    private var frameEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Frame")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 74, alignment: .trailing)
                Text("Unit").frame(width: 150, alignment: .leading)
                Text("Value").frame(width: 104, alignment: .leading)
                Text("Offset (pt)").frame(width: 104, alignment: .leading)
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.tertiary)

            DesignerComponentRow(label: "X", state: $xRow)
            DesignerComponentRow(label: "Y", state: $yRow)
            DesignerComponentRow(label: "Width", state: $widthRow)
            DesignerComponentRow(label: "Height", state: $heightRow)

            Text("Fractions range from 0 to 1 and are relative to the visible display. Pixel values and offsets are points. Width and height must resolve to a positive size.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 86)
                .padding(.top, 2)
        }
    }

    private func issueList(_ issues: [String]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(issues.enumerated()), id: \.offset) { _, issue in
                Label(issue, systemImage: "exclamationmark.circle.fill")
                    .font(.system(size: 11.5))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.red)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.red.opacity(0.09)))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.red.opacity(0.24), lineWidth: 1)
        )
    }

    private struct Evaluation {
        let draft: CustomCommandDraft?
        let issues: [String]
    }

    private func evaluate() -> Evaluation {
        var parseIssues: [String] = []
        func component(_ parsed: DesignerComponentEditorState.Parsed) -> FrameComponent? {
            switch parsed {
            case .value(let component): return component
            case .error(let message):
                parseIssues.append(message)
                return nil
            }
        }
        let x = component(xRow.parsed(label: "X"))
        let y = component(yRow.parsed(label: "Y"))
        let width = component(widthRow.parsed(label: "Width"))
        let height = component(heightRow.parsed(label: "Height"))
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
        switch CustomCommandRules.makeCommand(draft, against: model.config, replacing: original?.id) {
        case .success:
            return Evaluation(draft: draft, issues: [])
        case .failure(let warnings):
            return Evaluation(draft: draft, issues: DesignerModel.details(for: warnings))
        }
    }
}

private struct DesignerComponentRow: View {
    let label: String
    @Binding var state: DesignerComponentEditorState

    var body: some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 74, alignment: .trailing)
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
                ForEach(DesignerComponentEditorState.Unit.allCases) { unit in
                    Text(unit.rawValue).tag(unit)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 150)

            TextField(state.unit == .fraction ? "0 to 1" : "Points", text: $state.valueText)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12.5, design: .monospaced))
                .frame(width: 104)

            if state.unit == .fraction {
                TextField("0", text: $state.offsetText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12.5, design: .monospaced))
                    .frame(width: 104)
            } else {
                Text("—")
                    .foregroundStyle(.tertiary)
                    .frame(width: 104, alignment: .leading)
            }
        }
    }
}
