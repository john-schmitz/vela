import Foundation

public enum DesignEditValue: Equatable, Sendable {
    case number(Double)
    case flag(Bool)
    case choice(String)
    case color(DesignColor)
    case symbol(String)
}

public enum DesignEditKind: Equatable, Sendable {
    case number(ClosedRange<Double>)
    case flag
    case choice(options: [String])
    case color
    case symbol
}

public enum DesignNumberUnit: String, Equatable, Sendable {
    case none
    case points
    case fraction
    case opacity
    case tracking
}

public struct DesignFieldPresentation: Equatable, Sendable {
    public let label: String
    public let unit: DesignNumberUnit
    public let step: Double?
    public let prefersSlider: Bool

    public init(
        label: String,
        unit: DesignNumberUnit = .none,
        step: Double? = nil,
        prefersSlider: Bool = false
    ) {
        self.label = label
        self.unit = unit
        self.step = step
        self.prefersSlider = prefersSlider
    }
}

public struct DesignSection: Identifiable, Equatable, Sendable {
    public let key: String
    public let title: String
    public let symbol: String
    public let path: String

    public var id: String { key }

    public init(key: String, title: String, symbol: String, path: String) {
        self.key = key
        self.title = title
        self.symbol = symbol
        self.path = path
    }
}

public struct DesignEditField: Identifiable {
    public let path: String
    public let kind: DesignEditKind
    public let presentation: DesignFieldPresentation

    private let read: (LauncherDesign) -> DesignEditValue
    private let write: (inout LauncherDesign, DesignEditValue) -> Bool

    public var id: String { path }

    init(_ descriptor: DesignEditDescriptor<LauncherDesign>) {
        path = descriptor.path
        kind = descriptor.kind
        presentation = descriptor.presentation
        read = descriptor.value
        write = descriptor.apply
    }

    public func value(in design: LauncherDesign) -> DesignEditValue {
        read(design)
    }

    @discardableResult
    public func apply(_ value: DesignEditValue, to design: inout LauncherDesign) -> Bool {
        write(&design, value)
    }
}

public struct DesignJSONDecodeResult: Equatable, Sendable {
    public let design: LauncherDesign?
    public let warnings: [ConfigWarning]

    public init(design: LauncherDesign?, warnings: [ConfigWarning]) {
        self.design = design
        self.warnings = warnings
    }
}

public enum LauncherDesignEditing {
    public static var fields: [DesignEditField] {
        LauncherDesignSchema.root.editDescriptors(path: "design").map(DesignEditField.init)
    }

    public static var sections: [DesignSection] {
        LauncherDesignSchema.root.sections(path: "design")
    }

    public static func fields(in section: DesignSection) -> [DesignEditField] {
        fields.filter { matches($0.path, prefix: section.path) }
    }

    /// Encodes only the fields that differ from `fallback`, as pretty-printed, sorted JSON.
    public static func encodeOverridesJSON(
        _ design: LauncherDesign,
        relativeTo fallback: LauncherDesign = .default
    ) -> Data {
        let value = LauncherDesignSchema.encodeOverrides(design, relativeTo: fallback) ?? .object([:])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? encoder.encode(value)) ?? Data()
    }

    /// Decodes design overrides onto `base`. Accepts either a bare design object or a wrapper
    /// object containing a top-level `design` key. Returns `design == nil` for invalid JSON
    /// or non-object roots.
    public static func decodeOverridesJSON(
        _ data: Data,
        onto base: LauncherDesign = .default
    ) -> DesignJSONDecodeResult {
        guard let parsed = RawJSON.parse(data) else {
            return DesignJSONDecodeResult(
                design: nil,
                warnings: [ConfigWarning(path: "design", message: "Design JSON isn't valid JSON.")]
            )
        }
        guard case .object(let object) = parsed else {
            return DesignJSONDecodeResult(
                design: nil,
                warnings: [ConfigWarning(path: "design", message: "Design JSON must be a JSON object.")]
            )
        }

        let rawDesign = (object["design"] ?? parsed).foundationValue
        var warnings: [ConfigWarning] = []
        var result = base
        LauncherDesignSchema.root.decode(
            rawDesign,
            into: &result,
            default: base,
            path: "design",
            label: "Design",
            warnings: &warnings
        )
        return DesignJSONDecodeResult(design: result, warnings: warnings)
    }

    public static func isModified(_ field: DesignEditField, in design: LauncherDesign) -> Bool {
        field.value(in: design) != field.value(in: .default)
    }

    public static func modifiedFields(in design: LauncherDesign) -> [DesignEditField] {
        fields.filter { isModified($0, in: design) }
    }

    @discardableResult
    public static func reset(prefix: String, in design: inout LauncherDesign) -> Bool {
        let normalized = prefix.hasSuffix(".") ? String(prefix.dropLast()) : prefix
        var changed = false
        for field in fields where matches(field.path, prefix: normalized) {
            let defaultValue = field.value(in: .default)
            guard field.value(in: design) != defaultValue else { continue }
            if field.apply(defaultValue, to: &design) {
                changed = true
            }
        }
        if matches("design.commands.overrides", prefix: normalized),
           design.commands.overrides != LauncherDesign.default.commands.overrides {
            design.commands.overrides = LauncherDesign.default.commands.overrides
            changed = true
        }
        return changed
    }

    @discardableResult
    public static func reset(section: DesignSection, in design: inout LauncherDesign) -> Bool {
        reset(prefix: section.path, in: &design)
    }

    private static func matches(_ path: String, prefix: String) -> Bool {
        path == prefix || path.hasPrefix(prefix + ".")
    }

    @discardableResult
    public static func setOverrideSymbol(
        _ symbol: String?,
        for command: CommandID,
        in design: inout LauncherDesign
    ) -> Bool {
        let parsed: String?
        if let symbol {
            guard let validated = JSONSupport.parseSymbol(symbol) else { return false }
            parsed = validated
        } else {
            parsed = LauncherDesign.default.commands.overrides[command]?.symbol
        }
        var override = design.commands.overrides[command] ?? CommandAccentOverride()
        override.symbol = parsed
        design.commands.overrides[command] = override
        return true
    }

    @discardableResult
    public static func setOverrideColor(
        _ color: DesignColor?,
        for command: CommandID,
        in design: inout LauncherDesign
    ) -> Bool {
        if let color, !DesignColor.isValidForEditing(color) { return false }
        let parsed = color ?? LauncherDesign.default.commands.overrides[command]?.color
        var override = design.commands.overrides[command] ?? CommandAccentOverride()
        override.color = parsed
        design.commands.overrides[command] = override
        return true
    }

    public static func resetOverride(for command: CommandID, in design: inout LauncherDesign) {
        if let defaultOverride = LauncherDesign.default.commands.overrides[command] {
            design.commands.overrides[command] = defaultOverride
        } else {
            design.commands.overrides.removeValue(forKey: command)
        }
    }
}

extension DesignColor {
    /// Creates an sRGB color. Every component must be finite and in `0...1`.
    /// Callers accepting unrestricted input should clamp or reject it before initializing.
    public init<Component: BinaryFloatingPoint>(
        red: Component,
        green: Component,
        blue: Component,
        alpha: Component
    ) {
        let components = [red, green, blue, alpha]
        precondition(
            components.allSatisfy { $0.isFinite && (0...1).contains($0) },
            "DesignColor components must be finite and between 0 and 1."
        )
        self.red = Double(red)
        self.green = Double(green)
        self.blue = Double(blue)
        self.alpha = Double(alpha)
    }

    static func isValidForEditing(_ color: DesignColor) -> Bool {
        [color.red, color.green, color.blue, color.alpha].allSatisfy {
            $0.isFinite && (0...1).contains($0)
        }
    }
}
