import CoreGraphics
import Foundation

indirect enum JSONValue: Equatable, Encodable {
    case object([String: JSONValue])
    case array([JSONValue])
    case number(Double)
    case string(String)
    case bool(Bool)

    func encode(to encoder: Encoder) throws {
        switch self {
        case .object(let object):
            var container = encoder.container(keyedBy: JSONKey.self)
            for (key, value) in object {
                try container.encode(value, forKey: JSONKey(key))
            }
        case .array(let array):
            var container = encoder.unkeyedContainer()
            for value in array {
                try container.encode(value)
            }
        case .number(let number):
            var container = encoder.singleValueContainer()
            try container.encode(number)
        case .string(let string):
            var container = encoder.singleValueContainer()
            try container.encode(string)
        case .bool(let bool):
            var container = encoder.singleValueContainer()
            try container.encode(bool)
        }
    }
}

private struct JSONKey: CodingKey {
    let stringValue: String
    let intValue: Int?

    init(_ string: String) {
        self.stringValue = string
        self.intValue = nil
    }

    init?(stringValue: String) {
        self.init(stringValue)
    }

    init?(intValue: Int) {
        return nil
    }
}

/// Exact-number JSON parse for design tokens. `JSONSerialization` rounds some decimal doubles.
enum RawJSON: Decodable {
    case object([String: RawJSON])
    case array([RawJSON])
    case number(Double)
    case string(String)
    case bool(Bool)
    case null

    init(from decoder: Decoder) throws {
        if let keyed = try? decoder.container(keyedBy: JSONKey.self) {
            var object: [String: RawJSON] = [:]
            for key in keyed.allKeys {
                object[key.stringValue] = try keyed.decode(RawJSON.self, forKey: key)
            }
            self = .object(object)
            return
        }
        if var unkeyed = try? decoder.unkeyedContainer() {
            var array: [RawJSON] = []
            while !unkeyed.isAtEnd {
                array.append(try unkeyed.decode(RawJSON.self))
            }
            self = .array(array)
            return
        }
        let single = try decoder.singleValueContainer()
        if single.decodeNil() {
            self = .null
        } else if let value = try? single.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? single.decode(Double.self) {
            self = .number(value)
        } else if let value = try? single.decode(String.self) {
            self = .string(value)
        } else {
            throw DecodingError.dataCorruptedError(
                in: single,
                debugDescription: "Unsupported JSON value."
            )
        }
    }

    var foundationValue: Any {
        switch self {
        case .object(let object):
            var result: [String: Any] = [:]
            result.reserveCapacity(object.count)
            for (key, value) in object {
                result[key] = value.foundationValue
            }
            return result
        case .array(let array):
            return array.map(\.foundationValue)
        case .number(let number):
            return NSNumber(value: number)
        case .string(let string):
            return string
        case .bool(let bool):
            return NSNumber(value: bool)
        case .null:
            return NSNull()
        }
    }

    static func parse(_ data: Data) -> RawJSON? {
        try? JSONDecoder().decode(RawJSON.self, from: data)
    }
}

enum JSONSupport {
    static func number(_ raw: Any) -> Double? {
        guard let value = raw as? NSNumber else { return nil }
        if CFGetTypeID(value) == CFBooleanGetTypeID() { return nil }
        let double = value.doubleValue
        return double.isFinite ? double : nil
    }

    static func bool(_ raw: Any) -> Bool? {
        guard let value = raw as? NSNumber else { return nil }
        guard CFGetTypeID(value) == CFBooleanGetTypeID() else { return nil }
        return value.boolValue
    }

    static func parseSymbol(_ raw: Any) -> String? {
        guard let string = raw as? String else { return nil }
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 64 else { return nil }
        return trimmed
    }

    static func join(_ path: String, _ key: String) -> String {
        path.isEmpty ? key : "\(path).\(key)"
    }

    static func formatNumber(_ value: Double) -> String {
        if value.isFinite, value == value.rounded(), abs(value) < 1e15 {
            return String(Int64(value))
        }
        return String(value)
    }

    static func formatColor(_ color: DesignColor) -> String {
        "[\(formatNumber(color.red)), \(formatNumber(color.green)), \(formatNumber(color.blue)), \(formatNumber(color.alpha))]"
    }

    static func capitalizeFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    /// Turns camelCase keys and lowercase schema labels into display-friendly titles,
    /// e.g. `offsetX` -> "Offset X" and "font weight" -> "Font Weight".
    static func humanizeLabel(_ text: String) -> String {
        let characters = Array(text)
        var words: [String] = []
        var current = ""
        for (index, character) in characters.enumerated() {
            if character == "_" || character == "-" || character == " " {
                if !current.isEmpty {
                    words.append(current)
                    current = ""
                }
                continue
            }
            if character.isUppercase, !current.isEmpty {
                let previous = characters[index - 1]
                let nextIsLowercase = index + 1 < characters.count && characters[index + 1].isLowercase
                if !previous.isUppercase || nextIsLowercase {
                    words.append(current)
                    current = ""
                }
            }
            current.append(character)
        }
        if !current.isEmpty {
            words.append(current)
        }
        return words.map { word in
            guard let first = word.first else { return word }
            let rest = word.dropFirst()
            if rest.contains(where: \.isUppercase) {
                return String(first).uppercased() + rest
            }
            return String(first).uppercased() + rest.lowercased()
        }.joined(separator: " ")
    }
}

extension DesignColor {
    static func parse(_ raw: Any) -> DesignColor? {
        if let string = raw as? String {
            return parse(hex: string)
        }
        guard let array = raw as? [Any], array.count == 4 else { return nil }
        var components: [Double] = []
        components.reserveCapacity(4)
        for item in array {
            guard let component = JSONSupport.number(item), (0...1).contains(component) else {
                return nil
            }
            components.append(component)
        }
        return DesignColor(
            red: components[0],
            green: components[1],
            blue: components[2],
            alpha: components[3]
        )
    }

    static func parse(hex raw: String) -> DesignColor? {
        guard raw.hasPrefix("#") else { return nil }
        let bytes = Array(raw.utf8)
        guard bytes.count == 7 || bytes.count == 9 else { return nil }
        guard bytes.dropFirst().allSatisfy(isHexDigit) else { return nil }
        let digits = Array(bytes.dropFirst())
        func byte(at offset: Int) -> Double {
            let high = hexValue(digits[offset])
            let low = hexValue(digits[offset + 1])
            return Double((high << 4) | low) / 255.0
        }
        let alpha = digits.count == 8 ? byte(at: 6) : 1
        return DesignColor(
            red: byte(at: 0),
            green: byte(at: 2),
            blue: byte(at: 4),
            alpha: alpha
        )
    }

    var jsonValue: JSONValue {
        .array([.number(red), .number(green), .number(blue), .number(alpha)])
    }

    private static func isHexDigit(_ byte: UInt8) -> Bool {
        switch byte {
        case 48...57, 65...70, 97...102: return true
        default: return false
        }
    }

    private static func hexValue(_ byte: UInt8) -> UInt8 {
        switch byte {
        case 48...57: return byte - 48
        case 65...70: return byte - 65 + 10
        case 97...102: return byte - 97 + 10
        default: return 0
        }
    }
}

struct DesignEditDescriptor<Root> {
    let path: String
    let kind: DesignEditKind
    let presentation: DesignFieldPresentation
    let value: (Root) -> DesignEditValue
    let apply: (inout Root, DesignEditValue) -> Bool
}

struct DesignFieldEditor<Root> {
    let kind: DesignEditKind
    let presentation: DesignFieldPresentation
    let value: (Root) -> DesignEditValue
    let apply: (inout Root, DesignEditValue) -> Bool
}

struct DesignSchema<Root> {
    let fields: [DesignField<Root>]
    let groups: [DesignGroup<Root>]
    let maps: [DesignMapField<Root>]

    init(
        fields: [DesignField<Root>] = [],
        groups: [DesignGroup<Root>] = [],
        maps: [DesignMapField<Root>] = []
    ) {
        self.fields = fields
        self.groups = groups
        self.maps = maps
    }

    func decode(
        _ raw: Any,
        into value: inout Root,
        default fallback: Root,
        path: String,
        label: String,
        warnings: inout [ConfigWarning]
    ) {
        guard let object = raw as? [String: Any] else {
            warnings.append(
                ConfigWarning(path: path, message: "\(label) must be an object. Using defaults.")
            )
            return
        }
        for field in fields {
            guard let rawValue = object[field.key] else { continue }
            field.decode(&value, rawValue, JSONSupport.join(path, field.key), fallback, &warnings)
        }
        for group in groups {
            guard let rawValue = object[group.key] else { continue }
            group.decode(&value, rawValue, JSONSupport.join(path, group.key), fallback, &warnings)
        }
        for map in maps {
            guard let rawValue = object[map.key] else { continue }
            map.decode(&value, rawValue, JSONSupport.join(path, map.key), fallback, &warnings)
        }
        let known = Set(fields.map(\.key))
            .union(groups.map(\.key))
            .union(maps.map(\.key))
        for key in object.keys.sorted() where !known.contains(key) {
            warnings.append(
                ConfigWarning(
                    path: JSONSupport.join(path, key),
                    message: "Unknown design setting '\(key)' was ignored."
                )
            )
        }
    }

    func encodeOverrides(_ value: Root, relativeTo fallback: Root) -> JSONValue? {
        var object: [String: JSONValue] = [:]
        for field in fields {
            if let encoded = field.encode(value, fallback) {
                object[field.key] = encoded
            }
        }
        for group in groups {
            if let encoded = group.encode(value, fallback) {
                object[group.key] = encoded
            }
        }
        for map in maps {
            if let encoded = map.encode(value, fallback) {
                object[map.key] = encoded
            }
        }
        return object.isEmpty ? nil : .object(object)
    }

    func editDescriptors(path: String) -> [DesignEditDescriptor<Root>] {
        fields.map { field in
            DesignEditDescriptor(
                path: JSONSupport.join(path, field.key),
                kind: field.editor.kind,
                presentation: field.editor.presentation,
                value: field.editor.value,
                apply: field.editor.apply
            )
        } + groups.flatMap { group in
            group.editDescriptors(path)
        }
    }

    func sections(path: String) -> [DesignSection] {
        groups.compactMap { group in
            guard let symbol = group.symbol else { return nil }
            return DesignSection(
                key: group.key,
                title: group.sectionTitle ?? group.label,
                symbol: symbol,
                path: JSONSupport.join(path, group.key)
            )
        }
    }
}

struct DesignField<Root> {
    let key: String
    let decode: (inout Root, Any, String, Root, inout [ConfigWarning]) -> Void
    let encode: (Root, Root) -> JSONValue?
    let editor: DesignFieldEditor<Root>
}

extension DesignField {
    static func number(
        _ key: String,
        _ keyPath: WritableKeyPath<Root, CGFloat>,
        in range: ClosedRange<Double>,
        label: String? = nil,
        unit: DesignNumberUnit = .points,
        step: Double? = nil,
        prefersSlider: Bool = false
    ) -> DesignField<Root> {
        let warningLabel = label ?? JSONSupport.humanizeLabel(key)
        let resolvedStep = step ?? defaultStep(for: range, unit: unit)
        let safeStep = resolvedStep.flatMap { value in
            value.isFinite && value > 0 ? value : nil
        }
        let supportsSlider = prefersSlider
            && range.lowerBound.isFinite
            && range.upperBound.isFinite
            && range.lowerBound < range.upperBound
        let presentation = DesignFieldPresentation(
            label: JSONSupport.humanizeLabel(label ?? key),
            unit: unit,
            step: safeStep,
            prefersSlider: supportsSlider
        )
        return DesignField<Root>(
            key: key,
            decode: { value, raw, path, fallback, warnings in
                let defaultValue = fallback[keyPath: keyPath]
                guard let number = JSONSupport.number(raw), range.contains(number) else {
                    warnings.append(
                        ConfigWarning(
                            path: path,
                            message: "\(warningLabel) must be between \(JSONSupport.formatNumber(range.lowerBound)) and \(JSONSupport.formatNumber(range.upperBound)). Using \(JSONSupport.formatNumber(Double(defaultValue)))."
                        )
                    )
                    return
                }
                value[keyPath: keyPath] = CGFloat(number)
            },
            encode: { value, fallback in
                let current = value[keyPath: keyPath]
                let defaultValue = fallback[keyPath: keyPath]
                return current != defaultValue ? .number(Double(current)) : nil
            },
            editor: DesignFieldEditor(
                kind: .number(range),
                presentation: presentation,
                value: { .number(Double($0[keyPath: keyPath])) },
                apply: { value, edit in
                    guard case .number(let number) = edit,
                          number.isFinite,
                          range.contains(number) else { return false }
                    value[keyPath: keyPath] = CGFloat(number)
                    return true
                }
            )
        )
    }

    private static func defaultStep(
        for range: ClosedRange<Double>,
        unit: DesignNumberUnit
    ) -> Double? {
        guard range.lowerBound.isFinite, range.upperBound.isFinite else { return nil }
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return nil }
        switch unit {
        case .opacity, .fraction:
            return 0.01
        case .tracking:
            return 0.1
        case .none, .points:
            if span <= 1 { return 0.01 }
            if span <= 8 { return 0.5 }
            return 1
        }
    }

    static func flag(
        _ key: String,
        _ keyPath: WritableKeyPath<Root, Bool>,
        label: String? = nil
    ) -> DesignField<Root> {
        let warningLabel = label ?? JSONSupport.humanizeLabel(key)
        let presentation = DesignFieldPresentation(
            label: JSONSupport.humanizeLabel(label ?? key)
        )
        return DesignField<Root>(
            key: key,
            decode: { value, raw, path, fallback, warnings in
                let defaultValue = fallback[keyPath: keyPath]
                guard let bool = JSONSupport.bool(raw) else {
                    warnings.append(
                        ConfigWarning(
                            path: path,
                            message: "\(warningLabel) must be true or false. Using \(defaultValue ? "true" : "false")."
                        )
                    )
                    return
                }
                value[keyPath: keyPath] = bool
            },
            encode: { value, fallback in
                let current = value[keyPath: keyPath]
                let defaultValue = fallback[keyPath: keyPath]
                return current != defaultValue ? .bool(current) : nil
            },
            editor: DesignFieldEditor(
                kind: .flag,
                presentation: presentation,
                value: { .flag($0[keyPath: keyPath]) },
                apply: { value, edit in
                    guard case .flag(let flag) = edit else { return false }
                    value[keyPath: keyPath] = flag
                    return true
                }
            )
        )
    }

    static func choice<Value: RawRepresentable & Equatable & CaseIterable>(
        _ key: String,
        _ keyPath: WritableKeyPath<Root, Value>,
        label: String? = nil
    ) -> DesignField<Root> where Value.RawValue == String {
        let warningLabel = label ?? JSONSupport.humanizeLabel(key)
        let presentation = DesignFieldPresentation(
            label: JSONSupport.humanizeLabel(label ?? key)
        )
        let options = Value.allCases.map(\.rawValue)
        return DesignField<Root>(
            key: key,
            decode: { value, raw, path, fallback, warnings in
                let defaultValue = fallback[keyPath: keyPath]
                guard let string = raw as? String else {
                    warnings.append(
                        ConfigWarning(
                            path: path,
                            message: "\(JSONSupport.capitalizeFirst(warningLabel)) must be a string. Using \(defaultValue.rawValue)."
                        )
                    )
                    return
                }
                guard let parsed = Value(rawValue: string) else {
                    warnings.append(
                        ConfigWarning(
                            path: path,
                            message: "Unknown \(warningLabel) '\(string)'. Using \(defaultValue.rawValue)."
                        )
                    )
                    return
                }
                value[keyPath: keyPath] = parsed
            },
            encode: { value, fallback in
                let current = value[keyPath: keyPath]
                let defaultValue = fallback[keyPath: keyPath]
                return current != defaultValue ? .string(current.rawValue) : nil
            },
            editor: DesignFieldEditor(
                kind: .choice(options: options),
                presentation: presentation,
                value: { .choice($0[keyPath: keyPath].rawValue) },
                apply: { value, edit in
                    guard case .choice(let rawValue) = edit,
                          options.contains(rawValue),
                          let parsed = Value(rawValue: rawValue) else { return false }
                    value[keyPath: keyPath] = parsed
                    return true
                }
            )
        )
    }

    static func color(
        _ key: String,
        _ keyPath: WritableKeyPath<Root, DesignColor>,
        label: String? = nil
    ) -> DesignField<Root> {
        let presentation = DesignFieldPresentation(
            label: JSONSupport.humanizeLabel(label ?? key)
        )
        return DesignField<Root>(
            key: key,
            decode: { value, raw, path, fallback, warnings in
                let defaultValue = fallback[keyPath: keyPath]
                guard let parsed = DesignColor.parse(raw) else {
                    warnings.append(
                        ConfigWarning(
                            path: path,
                            message: "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using \(JSONSupport.formatColor(defaultValue))."
                        )
                    )
                    return
                }
                value[keyPath: keyPath] = parsed
            },
            encode: { value, fallback in
                let current = value[keyPath: keyPath]
                let defaultValue = fallback[keyPath: keyPath]
                return current != defaultValue ? current.jsonValue : nil
            },
            editor: DesignFieldEditor(
                kind: .color,
                presentation: presentation,
                value: { .color($0[keyPath: keyPath]) },
                apply: { value, edit in
                    guard case .color(let color) = edit,
                          DesignColor.isValidForEditing(color) else { return false }
                    value[keyPath: keyPath] = color
                    return true
                }
            )
        )
    }

    static func symbol(
        _ key: String,
        _ keyPath: WritableKeyPath<Root, String>,
        label: String? = nil
    ) -> DesignField<Root> {
        let presentation = DesignFieldPresentation(
            label: JSONSupport.humanizeLabel(label ?? key)
        )
        return DesignField<Root>(
            key: key,
            decode: { value, raw, path, fallback, warnings in
                let defaultValue = fallback[keyPath: keyPath]
                guard let parsed = JSONSupport.parseSymbol(raw) else {
                    warnings.append(
                        ConfigWarning(
                            path: path,
                            message: "Symbol must be a non-empty string of at most 64 characters. Using \(defaultValue)."
                        )
                    )
                    return
                }
                value[keyPath: keyPath] = parsed
            },
            encode: { value, fallback in
                let current = value[keyPath: keyPath]
                let defaultValue = fallback[keyPath: keyPath]
                return current != defaultValue ? .string(current) : nil
            },
            editor: DesignFieldEditor(
                kind: .symbol,
                presentation: presentation,
                value: { .symbol($0[keyPath: keyPath]) },
                apply: { value, edit in
                    guard case .symbol(let symbol) = edit,
                          let parsed = JSONSupport.parseSymbol(symbol) else { return false }
                    value[keyPath: keyPath] = parsed
                    return true
                }
            )
        )
    }
}

struct DesignGroup<Root> {
    let key: String
    let label: String
    let symbol: String?
    let sectionTitle: String?
    let decode: (inout Root, Any, String, Root, inout [ConfigWarning]) -> Void
    let encode: (Root, Root) -> JSONValue?
    let editDescriptors: (String) -> [DesignEditDescriptor<Root>]
}

extension DesignGroup {
    static func group<Child: Equatable>(
        _ key: String,
        _ keyPath: WritableKeyPath<Root, Child>,
        _ schema: DesignSchema<Child>,
        label: String,
        symbol: String? = nil,
        sectionTitle: String? = nil
    ) -> DesignGroup<Root> {
        DesignGroup<Root>(
            key: key,
            label: label,
            symbol: symbol,
            sectionTitle: sectionTitle,
            decode: { value, raw, path, fallback, warnings in
                var child = fallback[keyPath: keyPath]
                schema.decode(
                    raw,
                    into: &child,
                    default: fallback[keyPath: keyPath],
                    path: path,
                    label: label,
                    warnings: &warnings
                )
                value[keyPath: keyPath] = child
            },
            encode: { value, fallback in
                let child = value[keyPath: keyPath]
                let defaultChild = fallback[keyPath: keyPath]
                guard child != defaultChild else { return nil }
                return schema.encodeOverrides(child, relativeTo: defaultChild)
            },
            editDescriptors: { path in
                schema.editDescriptors(path: JSONSupport.join(path, key)).map { descriptor in
                    DesignEditDescriptor<Root>(
                        path: descriptor.path,
                        kind: descriptor.kind,
                        presentation: descriptor.presentation,
                        value: { descriptor.value($0[keyPath: keyPath]) },
                        apply: { value, edit in
                            var child = value[keyPath: keyPath]
                            guard descriptor.apply(&child, edit) else { return false }
                            value[keyPath: keyPath] = child
                            return true
                        }
                    )
                }
            }
        )
    }
}

struct DesignMapField<Root> {
    let key: String
    let decode: (inout Root, Any, String, Root, inout [ConfigWarning]) -> Void
    let encode: (Root, Root) -> JSONValue?
}

extension DesignMapField {
    static func commandOverrides(
        _ key: String,
        _ keyPath: WritableKeyPath<Root, [CommandID: CommandAccentOverride]>
    ) -> DesignMapField<Root> {
        DesignMapField<Root>(
            key: key,
            decode: { value, raw, path, fallback, warnings in
                guard let object = raw as? [String: Any] else {
                    warnings.append(
                        ConfigWarning(path: path, message: "Overrides must be an object. Using defaults.")
                    )
                    return
                }
                var overrides = fallback[keyPath: keyPath]
                let knownFields: Set<String> = ["symbol", "color"]
                for rawKey in object.keys.sorted() {
                    let entryPath = JSONSupport.join(path, rawKey)
                    guard let id = CommandID(rawKey) else {
                        warnings.append(
                            ConfigWarning(
                                path: entryPath,
                                message: "'\(rawKey)' isn't a valid command ID; the override was ignored."
                            )
                        )
                        continue
                    }
                    guard let entry = object[rawKey] as? [String: Any] else {
                        warnings.append(
                            ConfigWarning(
                                path: entryPath,
                                message: "Override must be an object. Using defaults."
                            )
                        )
                        continue
                    }
                    var override = overrides[id] ?? CommandAccentOverride()
                    if let rawSymbol = entry["symbol"] {
                        if let symbol = JSONSupport.parseSymbol(rawSymbol) {
                            override.symbol = symbol
                        } else {
                            let fallbackSymbol = override.symbol ?? "the category symbol"
                            warnings.append(
                                ConfigWarning(
                                    path: JSONSupport.join(entryPath, "symbol"),
                                    message: "Symbol must be a non-empty string of at most 64 characters. Using \(fallbackSymbol)."
                                )
                            )
                        }
                    }
                    if let rawColor = entry["color"] {
                        if let color = DesignColor.parse(rawColor) {
                            override.color = color
                        } else {
                            let fallbackColor = override.color.map(JSONSupport.formatColor)
                                ?? "the category color"
                            warnings.append(
                                ConfigWarning(
                                    path: JSONSupport.join(entryPath, "color"),
                                    message: "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using \(fallbackColor)."
                                )
                            )
                        }
                    }
                    for unknown in entry.keys.sorted() where !knownFields.contains(unknown) {
                        warnings.append(
                            ConfigWarning(
                                path: JSONSupport.join(entryPath, unknown),
                                message: "Unknown design setting '\(unknown)' was ignored."
                            )
                        )
                    }
                    overrides[id] = override
                }
                value[keyPath: keyPath] = overrides
            },
            encode: { value, fallback in
                let current = value[keyPath: keyPath]
                let defaults = fallback[keyPath: keyPath]
                let ids = Set(current.keys).union(defaults.keys).sorted { $0.rawValue < $1.rawValue }
                var encoded: [String: JSONValue] = [:]
                for id in ids {
                    guard let override = current[id] else { continue }
                    if let defaultOverride = defaults[id] {
                        guard override != defaultOverride else { continue }
                        var entry: [String: JSONValue] = [:]
                        if override.symbol != defaultOverride.symbol, let symbol = override.symbol {
                            entry["symbol"] = .string(symbol)
                        }
                        if override.color != defaultOverride.color, let color = override.color {
                            entry["color"] = color.jsonValue
                        }
                        if !entry.isEmpty {
                            encoded[id.rawValue] = .object(entry)
                        }
                    } else {
                        var entry: [String: JSONValue] = [:]
                        if let symbol = override.symbol {
                            entry["symbol"] = .string(symbol)
                        }
                        if let color = override.color {
                            entry["color"] = color.jsonValue
                        }
                        encoded[id.rawValue] = .object(entry)
                    }
                }
                return encoded.isEmpty ? nil : .object(encoded)
            }
        )
    }
}
