import CoreGraphics
import Foundation

public enum HotkeyPreset: String, CaseIterable, Equatable, Sendable {
    case optionSpace = "option-space"
    case controlSpace = "control-space"
    case controlOptionSpace = "control-option-space"
    case optionShiftSpace = "option-shift-space"
    case optionCommandSpace = "option-command-space"
    case commandSpace = "command-space"

    public var displayName: String {
        switch self {
        case .optionSpace: return "⌥Space"
        case .controlSpace: return "⌃Space"
        case .controlOptionSpace: return "⌃⌥Space"
        case .optionShiftSpace: return "⇧⌥Space"
        case .optionCommandSpace: return "⌥⌘Space"
        case .commandSpace: return "⌘Space"
        }
    }
}

public enum HalfRepeatMode: String, CaseIterable, Equatable, Sendable {
    case snap
    case cycle
    case nextDisplay

    public var displayName: String {
        switch self {
        case .snap: return "Snap"
        case .cycle: return "Cycle sizes"
        case .nextDisplay: return "Next display"
        }
    }
}

/// Copy-on-write storage keeps `Config` copies cheap; the full design tree is large enough
/// to overflow debug test stacks when copied inline by `ConfigEditing`.
private final class DesignStorage: @unchecked Sendable {
    var design: LauncherDesign

    init(_ design: LauncherDesign) {
        self.design = design
    }
}

public struct Config: Equatable, Sendable {
    public var hotkey: HotkeyPreset
    public var halfRepeat: HalfRepeatMode
    public var customCommands: [CustomCommand]
    public var disabledCommands: Set<CommandID>
    private var designStorage: DesignStorage

    public var design: LauncherDesign {
        get { designStorage.design }
        set {
            if isKnownUniquelyReferenced(&designStorage) {
                designStorage.design = newValue
            } else {
                designStorage = DesignStorage(newValue)
            }
        }
    }

    public static let `default` = Config()

    public init(
        hotkey: HotkeyPreset = .optionSpace,
        halfRepeat: HalfRepeatMode = .snap,
        customCommands: [CustomCommand] = [],
        disabledCommands: Set<CommandID> = [],
        design: LauncherDesign = .default
    ) {
        self.hotkey = hotkey
        self.halfRepeat = halfRepeat
        self.customCommands = customCommands
        self.disabledCommands = disabledCommands
        self.designStorage = DesignStorage(design)
    }

    public static func == (lhs: Config, rhs: Config) -> Bool {
        lhs.hotkey == rhs.hotkey
            && lhs.halfRepeat == rhs.halfRepeat
            && lhs.customCommands == rhs.customCommands
            && lhs.disabledCommands == rhs.disabledCommands
            && lhs.design == rhs.design
    }
}

public struct ConfigWarning: Equatable, Sendable {
    public let path: String
    public let message: String

    public init(path: String, message: String) {
        self.path = path
        self.message = message
    }

    public var formattedDetail: String {
        path.isEmpty ? message : "\(path): \(message)"
    }
}

public extension Sequence where Element == ConfigWarning {
    var formattedDetails: [String] {
        map(\.formattedDetail)
    }
}

public extension CustomFrame {
    /// Compact human-readable summary, e.g. `x 10% + 8 pt · y 0% · 400 pt × 300 pt`.
    var formattedSummary: String {
        "x \(Self.formatComponent(x)) · y \(Self.formatComponent(y)) · \(Self.formatComponent(width)) × \(Self.formatComponent(height))"
    }

    private static func formatComponent(_ component: FrameComponent) -> String {
        switch component {
        case .pixels(let points):
            return "\(formatNumber(points)) pt"
        case .fraction(let fraction, let offset):
            let percent = formatNumber(fraction * 100) + "%"
            guard offset != 0 else { return percent }
            let sign = offset > 0 ? "+" : "-"
            return "\(percent) \(sign) \(formatNumber(abs(offset))) pt"
        }
    }

    private static func formatNumber(_ value: CGFloat) -> String {
        guard value.isFinite else { return "" }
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

extension Array: @retroactive Error where Element == ConfigWarning {}

public struct ConfigLoad: Equatable, Sendable {
    public let config: Config
    public let warnings: [ConfigWarning]

    public init(config: Config, warnings: [ConfigWarning]) {
        self.config = config
        self.warnings = warnings
    }

    public var summary: String {
        let count = warnings.count
        if count == 0 { return "Config reloaded." }
        return "Config reloaded with \(count) warning\(count == 1 ? "" : "s"). See Settings."
    }

    public var startupSummary: String {
        let count = warnings.count
        return "Config has \(count) warning\(count == 1 ? "" : "s"). Open Settings for details."
    }

    public var startupHUD: HUD? {
        warnings.isEmpty ? nil : HUD(text: startupSummary, tone: .error, display: nil)
    }
}

public struct ConfigDecodeResult: Equatable, Sendable {
    public let config: Config?
    public let warnings: [ConfigWarning]

    public init(config: Config?, warnings: [ConfigWarning]) {
        self.config = config
        self.warnings = warnings
    }
}

public struct CustomCommandDraft: Equatable, Sendable {
    public var id: String
    public var title: String
    public var keywords: [String]
    public var frame: CustomFrame

    public init(id: String, title: String, keywords: [String] = [], frame: CustomFrame) {
        self.id = id
        self.title = title
        self.keywords = keywords
        self.frame = frame
    }
}

public enum CustomCommandRules {
    public static func makeCommand(
        _ draft: CustomCommandDraft,
        against config: Config,
        replacing: CommandID? = nil
    ) -> Result<CustomCommand, [ConfigWarning]> {
        validate(draft, against: config, replacing: replacing, pathPrefix: "")
    }

    static func validate(
        _ draft: CustomCommandDraft,
        against config: Config,
        replacing: CommandID?,
        pathPrefix: String
    ) -> Result<CustomCommand, [ConfigWarning]> {
        var warnings: [ConfigWarning] = []

        let trimmedID = draft.id.trimmingCharacters(in: .whitespacesAndNewlines)
        var validatedID: CommandID?
        if trimmedID.isEmpty {
            warnings.append(ConfigWarning(path: join(pathPrefix, "id"), message: "Enter an ID."))
        } else if let id = CommandID(trimmedID) {
            if BuiltinCommands.ids.contains(id) {
                warnings.append(
                    ConfigWarning(
                        path: join(pathPrefix, "id"),
                        message: "ID '\(id.rawValue)' is reserved for a built-in command."
                    )
                )
            } else if config.customCommands.contains(where: { $0.id == id && $0.id != replacing }) {
                warnings.append(
                    ConfigWarning(
                        path: join(pathPrefix, "id"),
                        message: "A custom command with ID '\(id.rawValue)' already exists."
                    )
                )
            } else {
                validatedID = id
            }
        } else {
            warnings.append(
                ConfigWarning(
                    path: join(pathPrefix, "id"),
                    message: "ID must be lowercase letters, digits, and single hyphens, up to 48 characters."
                )
            )
        }

        let trimmedTitle = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        var validatedTitle: String?
        if trimmedTitle.isEmpty {
            warnings.append(ConfigWarning(path: join(pathPrefix, "title"), message: "Title can't be empty."))
        } else if trimmedTitle.count > 80 {
            warnings.append(ConfigWarning(path: join(pathPrefix, "title"), message: "Title must be 80 characters or fewer."))
        } else {
            validatedTitle = trimmedTitle
        }

        var validatedKeywords: [String]?
        switch normalizeKeywords(draft.keywords, pathPrefix: pathPrefix) {
        case .success(let keywords):
            validatedKeywords = keywords
        case .failure(let keywordWarnings):
            warnings.append(contentsOf: keywordWarnings)
        }

        warnings.append(contentsOf: validateFrame(draft.frame, pathPrefix: pathPrefix))

        guard warnings.isEmpty, let id = validatedID, let title = validatedTitle, let keywords = validatedKeywords else {
            return .failure(warnings)
        }
        return .success(CustomCommand(id: id, title: title, keywords: keywords, frame: draft.frame))
    }

    static func normalizeKeywords(_ raw: [String], pathPrefix: String) -> Result<[String], [ConfigWarning]> {
        var seen = Set<String>()
        var normalized: [String] = []
        var hasLongKeyword = false
        for candidate in raw {
            let keyword = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !keyword.isEmpty else { continue }
            guard seen.insert(keyword.lowercased()).inserted else { continue }
            if keyword.count > 32 { hasLongKeyword = true }
            normalized.append(keyword)
        }
        var warnings: [ConfigWarning] = []
        if hasLongKeyword {
            warnings.append(
                ConfigWarning(path: join(pathPrefix, "keywords"), message: "Keywords must be 32 characters or fewer.")
            )
        }
        if normalized.count > 8 {
            warnings.append(ConfigWarning(path: join(pathPrefix, "keywords"), message: "Use at most 8 keywords."))
        }
        return warnings.isEmpty ? .success(normalized) : .failure(warnings)
    }

    static func validateFrame(_ frame: CustomFrame, pathPrefix: String) -> [ConfigWarning] {
        var warnings: [ConfigWarning] = []
        warnings.append(contentsOf: validateComponent(frame.x, axis: "x", isExtent: false, pathPrefix: pathPrefix))
        warnings.append(contentsOf: validateComponent(frame.y, axis: "y", isExtent: false, pathPrefix: pathPrefix))
        warnings.append(contentsOf: validateComponent(frame.width, axis: "width", isExtent: true, pathPrefix: pathPrefix))
        warnings.append(contentsOf: validateComponent(frame.height, axis: "height", isExtent: true, pathPrefix: pathPrefix))
        return warnings
    }

    static func validateComponent(
        _ component: FrameComponent,
        axis: String,
        isExtent: Bool,
        pathPrefix: String
    ) -> [ConfigWarning] {
        let axisPath = join(join(pathPrefix, "frame"), axis)
        let extentName = axis == "width" ? "Width" : "Height"
        switch component {
        case .fraction(let fraction, let offset):
            var warnings: [ConfigWarning] = []
            if !(fraction.isFinite && fraction >= 0 && fraction <= 1) {
                warnings.append(ConfigWarning(path: "\(axisPath).fraction", message: "Fraction must be between 0 and 1."))
            }
            if !(offset.isFinite && abs(offset) <= 1_000_000) {
                warnings.append(ConfigWarning(path: "\(axisPath).offset", message: "Offset must be between -1000000 and 1000000."))
            }
            if isExtent, warnings.isEmpty, !(fraction > 0 || offset > 0) {
                warnings.append(ConfigWarning(path: axisPath, message: "\(extentName) must be positive."))
            }
            return warnings
        case .pixels(let points):
            if !(points.isFinite && abs(points) <= 1_000_000) {
                return [ConfigWarning(path: "\(axisPath).pixels", message: "Pixels must be between -1000000 and 1000000.")]
            }
            if isExtent, points <= 0 {
                return [ConfigWarning(path: axisPath, message: "\(extentName) must be positive.")]
            }
            return []
        }
    }

    static func join(_ prefix: String, _ key: String) -> String {
        prefix.isEmpty ? key : "\(prefix).\(key)"
    }
}

public enum ConfigCodec {
    public static func decode(_ data: Data) -> ConfigDecodeResult {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            return ConfigDecodeResult(
                config: nil,
                warnings: [ConfigWarning(path: "", message: "Config isn't valid JSON.")]
            )
        }
        guard let root = object as? [String: Any] else {
            return ConfigDecodeResult(
                config: nil,
                warnings: [ConfigWarning(path: "", message: "Config must be a JSON object.")]
            )
        }

        var warnings: [ConfigWarning] = []

        var hotkey = HotkeyPreset.optionSpace
        if let rawHotkey = root["hotkey"] {
            if let string = rawHotkey as? String {
                if let preset = HotkeyPreset(rawValue: string) {
                    hotkey = preset
                } else {
                    warnings.append(
                        ConfigWarning(
                            path: "hotkey",
                            message: "Unknown hotkey '\(string)'. Using \(hotkey.displayName)."
                        )
                    )
                }
            } else {
                warnings.append(
                    ConfigWarning(
                        path: "hotkey",
                        message: "Hotkey must be a string. Using \(hotkey.displayName)."
                    )
                )
            }
        }

        var halfRepeat = HalfRepeatMode.snap
        if let rawHalfRepeat = root["halfRepeat"] {
            if let string = rawHalfRepeat as? String {
                if let mode = HalfRepeatMode(rawValue: string) {
                    halfRepeat = mode
                } else {
                    warnings.append(
                        ConfigWarning(
                            path: "halfRepeat",
                            message: "Unknown half repeat mode '\(string)'. Using \(halfRepeat.displayName)."
                        )
                    )
                }
            } else {
                warnings.append(
                    ConfigWarning(
                        path: "halfRepeat",
                        message: "Half repeat must be a string. Using \(halfRepeat.displayName)."
                    )
                )
            }
        }

        var customCommands: [CustomCommand] = []
        if let rawCommands = root["customCommands"] {
            if let entries = rawCommands as? [Any] {
                for (index, entry) in entries.enumerated() {
                    let decoded = decodeCustomCommand(
                        entry,
                        index: index,
                        kept: customCommands,
                        hotkey: hotkey,
                        halfRepeat: halfRepeat
                    )
                    if let command = decoded.command {
                        customCommands.append(command)
                    } else {
                        warnings.append(contentsOf: decoded.warnings)
                    }
                }
            } else {
                warnings.append(
                    ConfigWarning(path: "customCommands", message: "Custom commands must be an array.")
                )
            }
        }

        var disabledCommands = Set<CommandID>()
        if let rawDisabled = root["disabledCommands"] {
            if let entries = rawDisabled as? [Any] {
                let customIDs = Set(customCommands.map(\.id))
                for (index, entry) in entries.enumerated() {
                    let path = "disabledCommands[\(index)]"
                    guard let string = entry as? String else {
                        warnings.append(
                            ConfigWarning(path: path, message: "Disabled command ID must be a string.")
                        )
                        continue
                    }
                    let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard let id = CommandID(trimmed) else {
                        warnings.append(
                            ConfigWarning(
                                path: path,
                                message: "ID must be lowercase letters, digits, and single hyphens, up to 48 characters."
                            )
                        )
                        continue
                    }
                    guard BuiltinCommands.ids.contains(id) || customIDs.contains(id) else {
                        warnings.append(
                            ConfigWarning(
                                path: path,
                                message: "Unknown command '\(id.rawValue)' was ignored."
                            )
                        )
                        continue
                    }
                    disabledCommands.insert(id)
                }
            } else {
                warnings.append(
                    ConfigWarning(path: "disabledCommands", message: "Disabled commands must be an array.")
                )
            }
        }

        var design = LauncherDesign.default
        if let rawDesign = root["design"] {
            let designRaw: Any
            if let exact = RawJSON.parse(data),
               case .object(let exactRoot) = exact,
               let exactDesign = exactRoot["design"] {
                designRaw = exactDesign.foundationValue
            } else {
                designRaw = rawDesign
            }
            design = LauncherDesignSchema.decode(designRaw, path: "design", into: &warnings)
        }

        let knownTopLevel: Set<String> = ["hotkey", "halfRepeat", "customCommands", "disabledCommands", "design"]
        for key in root.keys.filter({ !knownTopLevel.contains($0) }).sorted() {
            warnings.append(ConfigWarning(path: key, message: "Unknown setting '\(key)' was ignored."))
        }

        let config = Config(
            hotkey: hotkey,
            halfRepeat: halfRepeat,
            customCommands: customCommands,
            disabledCommands: disabledCommands,
            design: design
        )
        return ConfigDecodeResult(config: config, warnings: warnings)
    }

    public static func encode(_ config: Config) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(EncodedConfig(config)) else {
            return Data()
        }
        var output = data
        output.append(0x0A)
        return output
    }

    public static func validate(_ customCommands: [CustomCommand]) -> [ConfigWarning] {
        var warnings: [ConfigWarning] = []
        var kept: [CustomCommand] = []
        for (index, command) in customCommands.enumerated() {
            let draft = CustomCommandDraft(
                id: command.id.rawValue,
                title: command.title,
                keywords: command.keywords,
                frame: command.frame
            )
            let existing = Config(customCommands: kept)
            switch CustomCommandRules.validate(
                draft,
                against: existing,
                replacing: nil,
                pathPrefix: "customCommands[\(index)]"
            ) {
            case .success(let normalized):
                kept.append(normalized)
            case .failure(let entryWarnings):
                warnings.append(contentsOf: entryWarnings)
            }
        }
        return warnings
    }

    private static func decodeCustomCommand(
        _ raw: Any,
        index: Int,
        kept: [CustomCommand],
        hotkey: HotkeyPreset,
        halfRepeat: HalfRepeatMode
    ) -> (command: CustomCommand?, warnings: [ConfigWarning]) {
        let prefix = "customCommands[\(index)]"
        func fail(_ path: String, _ message: String) -> (command: CustomCommand?, warnings: [ConfigWarning]) {
            (nil, [ConfigWarning(path: path, message: message)])
        }

        guard let entry = raw as? [String: Any] else {
            return fail(prefix, "Custom command must be an object.")
        }
        let allowedEntryKeys: Set<String> = ["id", "title", "keywords", "frame"]
        if let unknown = entry.keys.filter({ !allowedEntryKeys.contains($0) }).sorted().first {
            return fail("\(prefix).\(unknown)", "Unknown key '\(unknown)' in custom command.")
        }
        guard let rawID = entry["id"], let idString = rawID as? String else {
            return fail("\(prefix).id", "ID must be a string.")
        }
        guard let rawTitle = entry["title"], let titleString = rawTitle as? String else {
            return fail("\(prefix).title", "Title must be a string.")
        }

        var keywordStrings: [String] = []
        if let rawKeywords = entry["keywords"] {
            guard let array = rawKeywords as? [Any] else {
                return fail("\(prefix).keywords", "Keywords must be an array of strings.")
            }
            for (keywordIndex, item) in array.enumerated() {
                guard let keyword = item as? String else {
                    return fail("\(prefix).keywords[\(keywordIndex)]", "Keywords must be strings.")
                }
                keywordStrings.append(keyword)
            }
        }

        guard let rawFrame = entry["frame"], let frameObject = rawFrame as? [String: Any] else {
            return fail("\(prefix).frame", "Frame must be an object with x, y, width, and height.")
        }
        let frameKeys: Set<String> = ["x", "y", "width", "height"]
        if let unknown = frameObject.keys.filter({ !frameKeys.contains($0) }).sorted().first {
            return fail("\(prefix).frame.\(unknown)", "Unknown key '\(unknown)' in frame.")
        }
        let axes = ["x", "y", "width", "height"]
        guard axes.allSatisfy({ frameObject[$0] != nil }) else {
            return fail("\(prefix).frame", "Frame must have exactly x, y, width, and height.")
        }

        var components: [String: FrameComponent] = [:]
        let allowedComponentKeys: Set<String> = ["fraction", "offset", "pixels"]
        for axis in axes {
            let axisPath = "\(prefix).frame.\(axis)"
            guard let rawComponent = frameObject[axis], let componentObject = rawComponent as? [String: Any] else {
                return fail(axisPath, "Frame component must be an object.")
            }
            if let unknown = componentObject.keys.filter({ !allowedComponentKeys.contains($0) }).sorted().first {
                return fail("\(axisPath).\(unknown)", "Unknown key '\(unknown)' in frame component.")
            }
            let keys = Set(componentObject.keys)
            if keys.contains("pixels") {
                guard keys == ["pixels"] else {
                    return fail(axisPath, "Use either pixels or fraction with optional offset.")
                }
                guard let rawPixels = componentObject["pixels"], let number = jsonNumber(rawPixels) else {
                    return fail("\(axisPath).pixels", "Pixels must be a number.")
                }
                let value = CGFloat(number.doubleValue)
                guard value.isFinite else {
                    return fail("\(axisPath).pixels", "Pixels must be a finite number.")
                }
                components[axis] = .pixels(value)
            } else if keys.contains("fraction") {
                guard let rawFraction = componentObject["fraction"], let fractionNumber = jsonNumber(rawFraction) else {
                    return fail("\(axisPath).fraction", "Fraction must be a number.")
                }
                let fraction = CGFloat(fractionNumber.doubleValue)
                guard fraction.isFinite else {
                    return fail("\(axisPath).fraction", "Fraction must be a finite number.")
                }
                var offset: CGFloat = 0
                if let rawOffset = componentObject["offset"] {
                    guard let offsetNumber = jsonNumber(rawOffset) else {
                        return fail("\(axisPath).offset", "Offset must be a number.")
                    }
                    offset = CGFloat(offsetNumber.doubleValue)
                    guard offset.isFinite else {
                        return fail("\(axisPath).offset", "Offset must be a finite number.")
                    }
                }
                components[axis] = .fraction(fraction, offset: offset)
            } else {
                return fail(axisPath, "Use either pixels or fraction with optional offset.")
            }
        }

        guard let x = components["x"], let y = components["y"],
              let width = components["width"], let height = components["height"] else {
            return fail("\(prefix).frame", "Frame must have exactly x, y, width, and height.")
        }
        let frame = CustomFrame(x: x, y: y, width: width, height: height)
        let draft = CustomCommandDraft(id: idString, title: titleString, keywords: keywordStrings, frame: frame)
        let existing = Config(hotkey: hotkey, halfRepeat: halfRepeat, customCommands: kept)
        switch CustomCommandRules.validate(draft, against: existing, replacing: nil, pathPrefix: prefix) {
        case .success(let command):
            return (command, [])
        case .failure(let warnings):
            return (nil, warnings)
        }
    }

    private static func jsonNumber(_ value: Any?) -> NSNumber? {
        guard let value, let number = value as? NSNumber else { return nil }
        if CFGetTypeID(number) == CFBooleanGetTypeID() { return nil }
        return number
    }

    private struct EncodedConfig: Encodable {
        let hotkey: String
        let halfRepeat: String
        let customCommands: [EncodedCommand]
        let disabledCommands: [String]
        let design: JSONValue?

        init(_ config: Config) {
            hotkey = config.hotkey.rawValue
            halfRepeat = config.halfRepeat.rawValue
            customCommands = config.customCommands.map(EncodedCommand.init)
            disabledCommands = config.disabledCommands.map(\.rawValue).sorted()
            design = LauncherDesignSchema.encodeOverrides(config.design, relativeTo: .default)
        }
    }

    private struct EncodedCommand: Encodable {
        let id: String
        let title: String
        let keywords: [String]
        let frame: EncodedFrame

        init(_ command: CustomCommand) {
            id = command.id.rawValue
            title = command.title
            keywords = command.keywords
            frame = EncodedFrame(command.frame)
        }
    }

    private struct EncodedFrame: Encodable {
        let x: EncodedComponent
        let y: EncodedComponent
        let width: EncodedComponent
        let height: EncodedComponent

        init(_ frame: CustomFrame) {
            x = EncodedComponent(frame.x)
            y = EncodedComponent(frame.y)
            width = EncodedComponent(frame.width)
            height = EncodedComponent(frame.height)
        }
    }

    private struct EncodedComponent: Encodable {
        let component: FrameComponent

        init(_ component: FrameComponent) {
            self.component = component
        }

        private enum CodingKeys: String, CodingKey {
            case fraction
            case offset
            case pixels
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch component {
            case .pixels(let points):
                try container.encode(Double(points), forKey: .pixels)
            case .fraction(let fraction, let offset):
                try container.encode(Double(fraction), forKey: .fraction)
                if offset != 0 {
                    try container.encode(Double(offset), forKey: .offset)
                }
            }
        }
    }
}

public enum ConfigEdit: Equatable, Sendable {
    case setHotkey(HotkeyPreset)
    case setHalfRepeat(HalfRepeatMode)
    case setCommandDisabled(CommandID, Bool)
    case setDesign(LauncherDesign)
    case upsertCustomCommand(CustomCommand, replacing: CommandID?)
    case deleteCustomCommand(CommandID)
}

public enum ConfigEditing {
    public static func apply(_ edit: ConfigEdit, to config: Config) -> Result<Config, [ConfigWarning]> {
        switch edit {
        case .setHotkey(let preset):
            var updated = config
            updated.hotkey = preset
            return .success(updated)
        case .setHalfRepeat(let mode):
            var updated = config
            updated.halfRepeat = mode
            return .success(updated)
        case .setCommandDisabled(let id, let disabled):
            var updated = config
            if disabled {
                updated.disabledCommands.insert(id)
            } else {
                updated.disabledCommands.remove(id)
            }
            return .success(updated)
        case .setDesign(let design):
            var updated = config
            updated.design = design
            return .success(updated)
        case .upsertCustomCommand(let command, let replacing):
            let draft = CustomCommandDraft(
                id: command.id.rawValue,
                title: command.title,
                keywords: command.keywords,
                frame: command.frame
            )
            switch CustomCommandRules.makeCommand(draft, against: config, replacing: replacing) {
            case .failure(let warnings):
                return .failure(warnings)
            case .success(let normalized):
                var updated = config
                if let replacing, let index = updated.customCommands.firstIndex(where: { $0.id == replacing }) {
                    updated.customCommands[index] = normalized
                    if replacing != normalized.id, updated.disabledCommands.remove(replacing) != nil {
                        updated.disabledCommands.insert(normalized.id)
                    }
                } else {
                    updated.customCommands.append(normalized)
                }
                return .success(updated)
            }
        case .deleteCustomCommand(let id):
            var updated = config
            let removedCustom = updated.customCommands.contains { $0.id == id }
            updated.customCommands.removeAll { $0.id == id }
            if removedCustom {
                updated.disabledCommands.remove(id)
            }
            return .success(updated)
        }
    }
}

public enum ConfigApplyError: Error, Equatable, Sendable {
    case validation([ConfigWarning])
    case hotkeyUnavailable(HotkeyPreset, String)
    case writeFailed(String)

    public var message: String {
        switch self {
        case .validation(let warnings):
            let details = warnings.map(\.message)
            return details.isEmpty ? "The config wasn't saved." : details.joined(separator: " ")
        case .hotkeyUnavailable(let preset, let detail):
            let base = "Couldn't register \(preset.displayName)."
            if detail.isEmpty {
                return "\(base) Another app or system shortcut may be using it. Pick another shortcut in Settings."
            }
            return "\(base) \(detail)"
        case .writeFailed(let detail):
            return detail.isEmpty ? "Couldn't write the config file." : "Couldn't write the config file. \(detail)"
        }
    }
}
