import SwiftUI
import VelaCore

public struct CustomCommandEditorRequest: Identifiable {
    public let id = UUID()
    public let original: CustomCommand?

    public init(original: CustomCommand?) {
        self.original = original
    }
}

public struct ComponentEditorState: Equatable, Sendable {
    public enum Unit: String, CaseIterable, Identifiable, Sendable {
        case fraction = "Fraction"
        case pixels = "Pixels"

        public var id: String { rawValue }
    }

    public enum Parsed: Equatable, Sendable {
        case value(FrameComponent)
        case error(String)
    }

    public var unit: Unit
    public var valueText: String
    public var offsetText: String

    public init(component: FrameComponent) {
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

    public func parsed(label: String) -> Parsed {
        let trimmedValue = valueText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Self.parseNumber(trimmedValue) else {
            return .error("\(label) value must be a finite number.")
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
                return .error("\(label) offset must be a finite number.")
            }
            return .value(.fraction(CGFloat(value), offset: CGFloat(offset)))
        }
    }

    public static func parseNumber(_ text: String) -> Double? {
        guard !text.isEmpty, let value = Double(text), value.isFinite else { return nil }
        return value
    }

    public static func format(_ value: CGFloat) -> String {
        guard value.isFinite else { return "" }
        let double = Double(value)
        if double == double.rounded(), abs(double) < 1e15 {
            return String(Int(double))
        }
        return String(double)
    }
}

public struct CustomCommandEditorView: View {
    private let config: Config
    private let original: CustomCommand?
    private let subtitle: String?
    private let createButtonTitle: String
    private let saveButtonTitle: String
    private let onCommit: (CustomCommandDraft, CommandID?) -> [String]

    @Environment(\.dismiss) private var dismiss

    @State private var idText: String
    @State private var titleText: String
    @State private var keywordsText: String
    @State private var xRow: ComponentEditorState
    @State private var yRow: ComponentEditorState
    @State private var widthRow: ComponentEditorState
    @State private var heightRow: ComponentEditorState
    @State private var commitIssues: [String] = []

    public init(
        config: Config,
        original: CustomCommand?,
        subtitle: String? = nil,
        createButtonTitle: String = "Add",
        saveButtonTitle: String = "Save",
        onCommit: @escaping (CustomCommandDraft, CommandID?) -> [String]
    ) {
        self.config = config
        self.original = original
        self.subtitle = subtitle
        self.createButtonTitle = createButtonTitle
        self.saveButtonTitle = saveButtonTitle
        self.onCommit = onCommit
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

    public var body: some View {
        let evaluation = evaluate()
        let issues = evaluation.issues + commitIssues
        let canCommit = evaluation.draft != nil && evaluation.issues.isEmpty
        VStack(alignment: .leading, spacing: 16) {
            header
            identityFields
            frameEditor(summary: evaluation.draft?.frame.formattedSummary)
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
                        commit(draft)
                    }
                } label: {
                    primaryButtonLabel(title: primaryButtonTitle, isEnabled: canCommit)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
                .disabled(!canCommit)
            }
        }
        .padding(24)
        .frame(width: 620)
        .onChange(of: inputSignature) { _, _ in
            commitIssues = []
        }
    }

    private var primaryButtonTitle: String {
        original == nil ? createButtonTitle : saveButtonTitle
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "rectangle.inset.filled.and.person.filled")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 3) {
                Text(original == nil ? "Add Custom Command" : "Edit Custom Command")
                    .font(.system(size: 17, weight: .semibold))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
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

    private func primaryButtonLabel(title: String, isEnabled: Bool) -> some View {
        Text(title)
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

    private func frameEditor(summary: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Frame")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 74, alignment: .trailing)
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

            if let summary {
                Text(summary)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 86)
                    .padding(.top, 2)
                    .accessibilityLabel("Frame summary")
            }

            Text("Fractions are a share of the visible frame (0 to 1). Pixels are points from its top-left corner. Width and height take a fraction, pixels, or both with an offset.")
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
        .frame(maxWidth: .infinity, alignment: .leading)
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
        switch CustomCommandRules.makeCommand(draft, against: config, replacing: original?.id) {
        case .success:
            return Evaluation(draft: draft, issues: [])
        case .failure(let warnings):
            return Evaluation(draft: draft, issues: warnings.formattedDetails)
        }
    }

    private func commit(_ draft: CustomCommandDraft) {
        commitIssues = []
        let issues = onCommit(draft, original?.id)
        if issues.isEmpty {
            dismiss()
        } else {
            commitIssues = issues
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
