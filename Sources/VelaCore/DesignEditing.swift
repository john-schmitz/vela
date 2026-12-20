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

public struct DesignEditField: Identifiable {
    public let path: String
    public let kind: DesignEditKind

    private let read: (LauncherDesign) -> DesignEditValue
    private let write: (inout LauncherDesign, DesignEditValue) -> Bool

    public var id: String { path }

    init(_ descriptor: DesignEditDescriptor<LauncherDesign>) {
        path = descriptor.path
        kind = descriptor.kind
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

public enum LauncherDesignEditing {
    public static var fields: [DesignEditField] {
        LauncherDesignSchema.root.editDescriptors(path: "design").map(DesignEditField.init)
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
