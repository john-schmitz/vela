import CoreGraphics
import Foundation
import Testing
import VelaCore

private func frameJSON(
    x: String = #"{"fraction":0}"#,
    y: String = #"{"fraction":0}"#,
    width: String = #"{"fraction":0.5}"#,
    height: String = #"{"fraction":0.5}"#
) -> String {
    "{\"x\":\(x),\"y\":\(y),\"width\":\(width),\"height\":\(height)}"
}

private let validFrameJSON = frameJSON()

private func entryJSON(
    id: String = #""notes-corner""#,
    title: String = #""Notes Corner""#,
    keywords: String? = nil,
    frame: String? = validFrameJSON,
    extra: String? = nil
) -> String {
    var parts: [String] = []
    if !id.isEmpty { parts.append("\"id\":\(id)") }
    if !title.isEmpty { parts.append("\"title\":\(title)") }
    if let keywords { parts.append("\"keywords\":\(keywords)") }
    if let frame { parts.append("\"frame\":\(frame)") }
    if let extra { parts.append(extra) }
    return "{\(parts.joined(separator: ","))}"
}

private func documentJSON(_ entries: String, extra: String? = nil) -> String {
    if let extra {
        return "{\"customCommands\":[\(entries)],\(extra)}"
    }
    return "{\"customCommands\":[\(entries)]}"
}

private func decodeJSON(_ json: String) -> ConfigDecodeResult {
    ConfigCodec.decode(Data(json.utf8))
}

@Suite("Config codec")
struct ConfigCodecTests {
    private func expectSkippedEntry(_ json: String, path: String, message: String) {
        let result = decodeJSON(json)
        #expect(result.config != nil)
        #expect(result.config?.customCommands.isEmpty == true)
        #expect(result.warnings.count == 1, "expected one warning for \(path), got \(result.warnings)")
        #expect(result.warnings.first?.path == path)
        #expect(result.warnings.first?.message == message)
    }

    @Test func presetRawValuesDisplayNamesAndDefaults() {
        #expect(HotkeyPreset.allCases == [.optionSpace, .controlSpace, .controlOptionSpace, .optionShiftSpace, .optionCommandSpace, .commandSpace])
        #expect(HotkeyPreset.allCases.map(\.rawValue) == ["option-space", "control-space", "control-option-space", "option-shift-space", "option-command-space", "command-space"])
        #expect(HotkeyPreset.allCases.map(\.displayName) == ["⌥Space", "⌃Space", "⌃⌥Space", "⇧⌥Space", "⌥⌘Space", "⌘Space"])

        #expect(HalfRepeatMode.allCases == [.snap, .cycle, .nextDisplay])
        #expect(HalfRepeatMode.allCases.map(\.rawValue) == ["snap", "cycle", "nextDisplay"])
        #expect(HalfRepeatMode.allCases.map(\.displayName) == ["Snap", "Cycle sizes", "Next display"])

        #expect(Config.default.hotkey == .optionSpace)
        #expect(Config.default.halfRepeat == .snap)
        #expect(Config.default.customCommands.isEmpty)
        #expect(Config().hotkey == .optionSpace)
    }

    @Test func decodeEmptyObjectUsesDefaultsWithoutWarnings() {
        let result = decodeJSON("{}")
        #expect(result.config == Config.default)
        #expect(result.warnings.isEmpty)
    }

    @Test func decodeValidDocumentPreservesAllFields() {
        let json = """
        {
          "hotkey": "control-space",
          "halfRepeat": "cycle",
          "customCommands": [
            {
              "id": "notes-corner",
              "title": "Notes Corner",
              "keywords": ["scratch", "side"],
              "frame": {
                "x": { "fraction": 1.0, "offset": -424 },
                "y": { "fraction": 0.0, "offset": 24 },
                "width": { "pixels": 400 },
                "height": { "pixels": 600 }
              }
            }
          ]
        }
        """
        let result = decodeJSON(json)
        #expect(result.warnings.isEmpty)
        let config = result.config
        #expect(config?.hotkey == .controlSpace)
        #expect(config?.halfRepeat == .cycle)
        #expect(config?.customCommands.count == 1)
        let command = config?.customCommands.first
        #expect(command?.id == Fixture.id("notes-corner"))
        #expect(command?.title == "Notes Corner")
        #expect(command?.keywords == ["scratch", "side"])
        #expect(command?.frame == CustomFrame(
            x: .fraction(1.0, offset: -424),
            y: .fraction(0.0, offset: 24),
            width: .pixels(400),
            height: .pixels(600)
        ))
    }

    @Test func decodeDisabledCommandsValidatesEntriesAndKeepsKnownIDs() {
        let json = """
        {
          "customCommands": [
            {
              "id": "notes-corner",
              "title": "Notes Corner",
              "frame": {
                "x": { "fraction": 0 },
                "y": { "fraction": 0 },
                "width": { "fraction": 0.5 },
                "height": { "fraction": 0.5 }
              }
            }
          ],
          "disabledCommands": [
            "  first-third  ",
            "notes-corner",
            "first-third",
            "missing-command",
            "Bad ID",
            42
          ]
        }
        """
        let result = decodeJSON(json)
        #expect(result.config?.disabledCommands == [.firstThird, Fixture.id("notes-corner")])
        #expect(result.warnings.map(\.path) == [
            "disabledCommands[3]",
            "disabledCommands[4]",
            "disabledCommands[5]"
        ])
        #expect(result.warnings.map(\.message) == [
            "Unknown command 'missing-command' was ignored.",
            "ID must be lowercase letters, digits, and single hyphens, up to 48 characters.",
            "Disabled command ID must be a string."
        ])

        for json in [
            "{\"disabledCommands\": {\"first-third\": true}}",
            "{\"disabledCommands\": \"first-third\"}",
            "{\"disabledCommands\": null}"
        ] {
            let bad = decodeJSON(json)
            #expect(bad.config?.disabledCommands.isEmpty == true)
            #expect(bad.warnings.count == 1)
            #expect(bad.warnings.first?.path == "disabledCommands")
            #expect(bad.warnings.first?.message == "Disabled commands must be an array.")
        }
    }

    @Test func decodeAcceptsEveryPresetCombination() {
        for preset in HotkeyPreset.allCases {
            let result = decodeJSON("{\"hotkey\": \"\(preset.rawValue)\"}")
            #expect(result.config?.hotkey == preset)
            #expect(result.warnings.isEmpty)
        }
        for mode in HalfRepeatMode.allCases {
            let result = decodeJSON("{\"halfRepeat\": \"\(mode.rawValue)\"}")
            #expect(result.config?.halfRepeat == mode)
            #expect(result.warnings.isEmpty)
        }
    }

    @Test func decodeWarnsOnUnknownTopLevelKeysInSortedOrder() {
        let result = decodeJSON("{\"zeta\": 1, \"alpha\": {\"nested\": true}}")
        #expect(result.config == Config.default)
        #expect(result.warnings.map(\.path) == ["alpha", "zeta"])
        #expect(result.warnings.map(\.message) == [
            "Unknown setting 'alpha' was ignored.",
            "Unknown setting 'zeta' was ignored."
        ])
    }

    @Test func decodeInvalidHotkeyAndHalfRepeatUseDefaultsWithWarnings() {
        let unknown = decodeJSON("{\"hotkey\": \"hyper-space\", \"halfRepeat\": \"flip\"}")
        #expect(unknown.config?.hotkey == .optionSpace)
        #expect(unknown.config?.halfRepeat == .snap)
        #expect(unknown.warnings.map(\.path) == ["hotkey", "halfRepeat"])
        #expect(unknown.warnings.map(\.message) == [
            "Unknown hotkey 'hyper-space'. Using ⌥Space.",
            "Unknown half repeat mode 'flip'. Using Snap."
        ])

        let wrongTypes = decodeJSON("{\"hotkey\": 5, \"halfRepeat\": true}")
        #expect(wrongTypes.config?.hotkey == .optionSpace)
        #expect(wrongTypes.config?.halfRepeat == .snap)
        #expect(wrongTypes.warnings.map(\.path) == ["hotkey", "halfRepeat"])
        #expect(wrongTypes.warnings.map(\.message) == [
            "Hotkey must be a string. Using ⌥Space.",
            "Half repeat must be a string. Using Snap."
        ])

        let nulls = decodeJSON("{\"hotkey\": null, \"halfRepeat\": []}")
        #expect(nulls.warnings.count == 2)
        #expect(nulls.config == Config.default)
    }

    @Test func decodeCustomCommandsNonArrayWarnsAndIsEmpty() {
        for json in ["{\"customCommands\": {\"a\": 1}}", "{\"customCommands\": \"notes\"}", "{\"customCommands\": true}"] {
            let result = decodeJSON(json)
            #expect(result.config?.customCommands.isEmpty == true)
            #expect(result.warnings.count == 1)
            #expect(result.warnings.first?.path == "customCommands")
            #expect(result.warnings.first?.message == "Custom commands must be an array.")
        }
    }

    @Test func decodeEntryShapeAndIdentityRules() {
        let nonObject = decodeJSON(documentJSON("42"))
        #expect(nonObject.config?.customCommands.isEmpty == true)
        #expect(nonObject.warnings.map(\.path) == ["customCommands[0]"])
        #expect(nonObject.warnings.first?.message == "Custom command must be an object.")

        expectSkippedEntry(
            documentJSON(entryJSON(extra: "\"color\":\"red\"")),
            path: "customCommands[0].color",
            message: "Unknown key 'color' in custom command."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(id: "\"Notes Corner\"")),
            path: "customCommands[0].id",
            message: "ID must be lowercase letters, digits, and single hyphens, up to 48 characters."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(id: "\"left-half\"", title: "\"Fake\"")),
            path: "customCommands[0].id",
            message: "ID 'left-half' is reserved for a built-in command."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(id: "42")),
            path: "customCommands[0].id",
            message: "ID must be a string."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(id: "\"\"", title: "\"No ID\"")),
            path: "customCommands[0].id",
            message: "Enter an ID."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(id: "\"  notes  \"", title: "5")),
            path: "customCommands[0].title",
            message: "Title must be a string."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(title: "5")),
            path: "customCommands[0].title",
            message: "Title must be a string."
        )

        let duplicate = decodeJSON(documentJSON(entryJSON() + "," + entryJSON(title: "\"Second\"")))
        #expect(duplicate.config?.customCommands.count == 1)
        #expect(duplicate.config?.customCommands.first?.title == "Notes Corner")
        #expect(duplicate.warnings.count == 1)
        #expect(duplicate.warnings.first?.path == "customCommands[1].id")
        #expect(duplicate.warnings.first?.message == "A custom command with ID 'notes-corner' already exists.")

        let trimmed = decodeJSON(documentJSON(entryJSON(id: "\"  notes-corner  \"", title: "\"  Notes Corner  \"")))
        #expect(trimmed.warnings.isEmpty)
        #expect(trimmed.config?.customCommands.first?.id == Fixture.id("notes-corner"))
        #expect(trimmed.config?.customCommands.first?.title == "Notes Corner")
    }

    @Test func decodeTitleAndKeywordRules() {
        expectSkippedEntry(
            documentJSON(entryJSON(title: "\"   \"")),
            path: "customCommands[0].title",
            message: "Title can't be empty."
        )
        let longTitle = String(repeating: "a", count: 81)
        expectSkippedEntry(
            documentJSON(entryJSON(title: "\"\(longTitle)\"")),
            path: "customCommands[0].title",
            message: "Title must be 80 characters or fewer."
        )
        let maxTitle = String(repeating: "a", count: 80)
        let maxTitleResult = decodeJSON(documentJSON(entryJSON(title: "\"\(maxTitle)\"")))
        #expect(maxTitleResult.warnings.isEmpty)
        #expect(maxTitleResult.config?.customCommands.first?.title == maxTitle)

        let missingKeywords = decodeJSON(documentJSON(entryJSON()))
        #expect(missingKeywords.warnings.isEmpty)
        #expect(missingKeywords.config?.customCommands.first?.keywords == [])

        let cleaned = decodeJSON(documentJSON(entryJSON(keywords: #"[" scratch ", "", "  ", "Scratch", "SCRATCH", "side"]"#)))
        #expect(cleaned.warnings.isEmpty)
        #expect(cleaned.config?.customCommands.first?.keywords == ["scratch", "side"])

        expectSkippedEntry(
            documentJSON(entryJSON(keywords: "\"scratch\"")),
            path: "customCommands[0].keywords",
            message: "Keywords must be an array of strings."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(keywords: #"["ok", 5]"#)),
            path: "customCommands[0].keywords[1]",
            message: "Keywords must be strings."
        )

        let nineKeywords = (1...9).map { "\"kw\($0)\"" }.joined(separator: ",")
        expectSkippedEntry(
            documentJSON(entryJSON(keywords: "[\(nineKeywords)]")),
            path: "customCommands[0].keywords",
            message: "Use at most 8 keywords."
        )
        let eightKeywords = (1...8).map { "\"kw\($0)\"" }.joined(separator: ",")
        let eightResult = decodeJSON(documentJSON(entryJSON(keywords: "[\(eightKeywords)]")))
        #expect(eightResult.warnings.isEmpty)
        #expect(eightResult.config?.customCommands.first?.keywords.count == 8)

        let longKeyword = String(repeating: "k", count: 33)
        expectSkippedEntry(
            documentJSON(entryJSON(keywords: "[\"\(longKeyword)\"]")),
            path: "customCommands[0].keywords",
            message: "Keywords must be 32 characters or fewer."
        )
        let maxKeyword = String(repeating: "k", count: 32)
        let maxKeywordResult = decodeJSON(documentJSON(entryJSON(keywords: "[\"\(maxKeyword)\"]")))
        #expect(maxKeywordResult.warnings.isEmpty)
        #expect(maxKeywordResult.config?.customCommands.first?.keywords == [maxKeyword])
    }

    @Test func decodeFrameShapeAndBooleanNumbers() {
        expectSkippedEntry(
            documentJSON(entryJSON(frame: nil)),
            path: "customCommands[0].frame",
            message: "Frame must be an object with x, y, width, and height."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: "[]")),
            path: "customCommands[0].frame",
            message: "Frame must be an object with x, y, width, and height."
        )
        let withUnknownKey = "{\"x\":{\"fraction\":0},\"y\":{\"fraction\":0},\"width\":{\"fraction\":0.5},\"height\":{\"fraction\":0.5},\"z\":1}"
        expectSkippedEntry(
            documentJSON(entryJSON(frame: withUnknownKey)),
            path: "customCommands[0].frame.z",
            message: "Unknown key 'z' in frame."
        )
        let missingHeight = "{\"x\":{\"fraction\":0},\"y\":{\"fraction\":0},\"width\":{\"fraction\":0.5}}"
        expectSkippedEntry(
            documentJSON(entryJSON(frame: missingHeight)),
            path: "customCommands[0].frame",
            message: "Frame must have exactly x, y, width, and height."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(x: "5"))),
            path: "customCommands[0].frame.x",
            message: "Frame component must be an object."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(x: #"{"fraction":0,"blur":1}"#))),
            path: "customCommands[0].frame.x.blur",
            message: "Unknown key 'blur' in frame component."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(x: #"{"fraction":0,"pixels":5}"#))),
            path: "customCommands[0].frame.x",
            message: "Use either pixels or fraction with optional offset."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(x: #"{"offset":5}"#))),
            path: "customCommands[0].frame.x",
            message: "Use either pixels or fraction with optional offset."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(x: "{}"))),
            path: "customCommands[0].frame.x",
            message: "Use either pixels or fraction with optional offset."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(x: #"{"fraction":true}"#))),
            path: "customCommands[0].frame.x.fraction",
            message: "Fraction must be a number."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(width: #"{"pixels":true}"#))),
            path: "customCommands[0].frame.width.pixels",
            message: "Pixels must be a number."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(x: #"{"fraction":0,"offset":false}"#))),
            path: "customCommands[0].frame.x.offset",
            message: "Offset must be a number."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(x: #"{"fraction":"0.5"}"#))),
            path: "customCommands[0].frame.x.fraction",
            message: "Fraction must be a number."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(width: #"{"pixels":"400"}"#))),
            path: "customCommands[0].frame.width.pixels",
            message: "Pixels must be a number."
        )
    }

    @Test func decodeFrameBoundsAndStaticPositivity() {
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(x: #"{"fraction":1.5}"#))),
            path: "customCommands[0].frame.x.fraction",
            message: "Fraction must be between 0 and 1."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(x: #"{"fraction":-0.1}"#))),
            path: "customCommands[0].frame.x.fraction",
            message: "Fraction must be between 0 and 1."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(y: #"{"fraction":0,"offset":1000001}"#))),
            path: "customCommands[0].frame.y.offset",
            message: "Offset must be between -1000000 and 1000000."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(x: #"{"pixels":-1000001}"#))),
            path: "customCommands[0].frame.x.pixels",
            message: "Pixels must be between -1000000 and 1000000."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(width: #"{"pixels":0}"#))),
            path: "customCommands[0].frame.width",
            message: "Width must be positive."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(width: #"{"pixels":-5}"#))),
            path: "customCommands[0].frame.width",
            message: "Width must be positive."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(height: #"{"pixels":0}"#))),
            path: "customCommands[0].frame.height",
            message: "Height must be positive."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(height: #"{"fraction":0,"offset":0}"#))),
            path: "customCommands[0].frame.height",
            message: "Height must be positive."
        )
        expectSkippedEntry(
            documentJSON(entryJSON(frame: frameJSON(width: #"{"fraction":0}"#))),
            path: "customCommands[0].frame.width",
            message: "Width must be positive."
        )

        let offscreenOrigin = decodeJSON(documentJSON(entryJSON(frame: frameJSON(x: #"{"fraction":0,"offset":-500}"#))))
        #expect(offscreenOrigin.warnings.isEmpty)
        #expect(offscreenOrigin.config?.customCommands.first?.frame.x == .fraction(0, offset: -500))

        let zeroFractionPositiveOffset = decodeJSON(documentJSON(entryJSON(frame: frameJSON(width: #"{"fraction":0,"offset":10}"#))))
        #expect(zeroFractionPositiveOffset.warnings.isEmpty)
        #expect(zeroFractionPositiveOffset.config?.customCommands.first?.frame.width == .fraction(0, offset: 10))

        let fractionWithNegativeOffset = decodeJSON(documentJSON(entryJSON(frame: frameJSON(height: #"{"fraction":0.5,"offset":-100}"#))))
        #expect(fractionWithNegativeOffset.warnings.isEmpty)
        #expect(fractionWithNegativeOffset.config?.customCommands.first?.frame.height == .fraction(0.5, offset: -100))

        let exactLimits = decodeJSON(documentJSON(entryJSON(frame: frameJSON(x: #"{"pixels":-1000000}"#, width: #"{"pixels":1000000}"#))))
        #expect(exactLimits.warnings.isEmpty)
        #expect(exactLimits.config?.customCommands.first?.frame.x == .pixels(-1000000))
        #expect(exactLimits.config?.customCommands.first?.frame.width == .pixels(1000000))
    }

    @Test func decodeKeepsValidEntriesAroundInvalidOnes() {
        let validFirst = entryJSON(id: "\"first\"", title: "\"First\"")
        let invalidMiddle = entryJSON(id: "\"second\"", title: "\"   \"")
        let validLast = entryJSON(id: "\"third\"", title: "\"Third\"")
        let result = decodeJSON(documentJSON([validFirst, invalidMiddle, validLast].joined(separator: ",")))
        #expect(result.config?.customCommands.map(\.id) == [Fixture.id("first"), Fixture.id("third")])
        #expect(result.warnings.count == 1)
        #expect(result.warnings.first?.path == "customCommands[1].title")
    }

    @Test func decodeUnreadableOrNonObjectDataReturnsNilConfig() {
        let malformed = decodeJSON("{")
        #expect(malformed.config == nil)
        #expect(malformed.warnings.count == 1)
        #expect(malformed.warnings.first?.path == "")
        #expect(malformed.warnings.first?.message == "Config isn't valid JSON.")

        let empty = ConfigCodec.decode(Data())
        #expect(empty.config == nil)
        #expect(empty.warnings.first?.message == "Config isn't valid JSON.")

        for json in ["[]", "\"hello\"", "42", "null", "true"] {
            let result = decodeJSON(json)
            #expect(result.config == nil, "json \(json)")
            #expect(result.warnings.count == 1)
            #expect(result.warnings.first?.message == "Config must be a JSON object.")
        }
    }

    @Test func encodeIsDeterministicSortedPrettyWithTrailingNewlineAndRoundTrips() throws {
        let notes = CustomCommand(
            id: Fixture.id("notes-corner"),
            title: "A/B Notes",
            keywords: ["scratch", "side"],
            frame: CustomFrame(
                x: .fraction(1.0, offset: -424),
                y: .fraction(0.0, offset: 24),
                width: .pixels(400),
                height: .pixels(600)
            )
        )
        let third = CustomCommand(
            id: Fixture.id("third-pane"),
            title: "Third Pane",
            keywords: [],
            frame: CustomFrame(
                x: .fraction(1.0 / 3.0, offset: 0),
                y: .fraction(0, offset: 0),
                width: .fraction(1.0 / 3.0, offset: 0),
                height: .fraction(1, offset: 0)
            )
        )
        let config = Config(
            hotkey: .optionCommandSpace,
            halfRepeat: .nextDisplay,
            customCommands: [notes, third],
            disabledCommands: [.firstThird, .topLeftSixth]
        )
        let encoded = ConfigCodec.encode(config)
        let text = String(decoding: encoded, as: UTF8.self)

        #expect(encoded.last == 0x0A)
        #expect(ConfigCodec.encode(config) == encoded)
        #expect(text.contains("A/B Notes"))
        #expect(!text.contains("\\/"))

        let customRange = try #require(text.range(of: "\"customCommands\""))
        let disabledRange = try #require(text.range(of: "\"disabledCommands\""))
        let halfRange = try #require(text.range(of: "\"halfRepeat\""))
        let hotkeyRange = try #require(text.range(of: "\"hotkey\""))
        #expect(customRange.lowerBound < disabledRange.lowerBound)
        #expect(disabledRange.lowerBound < halfRange.lowerBound)
        #expect(halfRange.lowerBound < hotkeyRange.lowerBound)
        let disabledSection = try #require(text.range(of: "\"disabledCommands\""))
        let disabledText = String(text[disabledSection.lowerBound...])
        let firstThirdRange = try #require(disabledText.range(of: "\"first-third\""))
        let sixthRange = try #require(disabledText.range(of: "\"top-left-sixth\""))
        #expect(firstThirdRange.lowerBound < sixthRange.lowerBound)

        let frameKey = try #require(text.range(of: "\"frame\""))
        let idKey = try #require(text.range(of: "\"id\""))
        let keywordsKey = try #require(text.range(of: "\"keywords\""))
        let titleKey = try #require(text.range(of: "\"title\""))
        #expect(frameKey.lowerBound < idKey.lowerBound)
        #expect(idKey.lowerBound < keywordsKey.lowerBound)
        #expect(keywordsKey.lowerBound < titleKey.lowerBound)

        let fractionKey = try #require(text.range(of: "\"fraction\""))
        let offsetKey = try #require(text.range(of: "\"offset\""))
        #expect(fractionKey.lowerBound < offsetKey.lowerBound)

        let decoded = ConfigCodec.decode(encoded)
        #expect(decoded.warnings.isEmpty)
        #expect(decoded.config == config)

        let zeroOffsetConfig = Config(customCommands: [third])
        let zeroOffsetText = String(decoding: ConfigCodec.encode(zeroOffsetConfig), as: UTF8.self)
        #expect(!zeroOffsetText.contains("offset"))

        let empty = String(decoding: ConfigCodec.encode(.default), as: UTF8.self)
        #expect(empty.hasSuffix("\n"))
        #expect(ConfigCodec.decode(Data(empty.utf8)).config == Config.default)
        #expect(ConfigCodec.decode(Data(empty.utf8)).warnings.isEmpty)
    }

    @Test func encodeKeepsReadableDecimalsAndRoundTripsExactBinaryFractions() throws {
        let decimal = CustomCommand(
            id: Fixture.id("decimal-frame"),
            title: "Decimal Frame",
            frame: CustomFrame(
                x: .fraction(0.6667, offset: 0),
                y: .fraction(0.25, offset: -12.5),
                width: .fraction(0.6667, offset: 0),
                height: .fraction(1, offset: 0)
            )
        )
        let third = CustomCommand(
            id: Fixture.id("third-pane"),
            title: "Third Pane",
            frame: CustomFrame(
                x: .fraction(1.0 / 3.0, offset: 0),
                y: .fraction(0, offset: 0),
                width: .fraction(1.0 / 3.0, offset: 0),
                height: .fraction(1, offset: 0)
            )
        )
        let config = Config(customCommands: [decimal, third])
        let text = String(decoding: ConfigCodec.encode(config), as: UTF8.self)

        #expect(text.contains("0.6667"))
        #expect(text.contains("-12.5"))
        #expect(!text.contains("0.66669999999999996"))
        #expect(!text.contains("-12.500000000000002"))

        let decoded = ConfigCodec.decode(ConfigCodec.encode(config))
        #expect(decoded.warnings.isEmpty)
        #expect(decoded.config == config)
    }

    @Test func loadSummaryAndStartupSummaryHelpers() {
        let none = ConfigLoad(config: .default, warnings: [])
        #expect(none.summary == "Config reloaded.")
        #expect(none.startupSummary == "Config has 0 warnings. Open Settings for details.")
        #expect(none.startupHUD == nil)

        let one = ConfigLoad(config: .default, warnings: [ConfigWarning(path: "hotkey", message: "bad")])
        #expect(one.summary == "Config reloaded with 1 warning. See Settings.")
        #expect(one.startupSummary == "Config has 1 warning. Open Settings for details.")
        #expect(one.startupHUD == HUD(text: "Config has 1 warning. Open Settings for details.", tone: .error, display: nil))

        let two = ConfigLoad(config: .default, warnings: [
            ConfigWarning(path: "hotkey", message: "bad"),
            ConfigWarning(path: "customCommands", message: "bad")
        ])
        #expect(two.summary == "Config reloaded with 2 warnings. See Settings.")
        #expect(two.startupSummary == "Config has 2 warnings. Open Settings for details.")
        #expect(two.startupHUD == HUD(text: "Config has 2 warnings. Open Settings for details.", tone: .error, display: nil))
    }

    @Test func configApplyErrorMessages() {
        let warnings = [
            ConfigWarning(path: "id", message: "Enter an ID."),
            ConfigWarning(path: "title", message: "Title can't be empty.")
        ]
        #expect(ConfigApplyError.validation(warnings).message == "Enter an ID. Title can't be empty.")
        #expect(ConfigApplyError.validation([]).message == "The config wasn't saved.")
        #expect(
            ConfigApplyError.hotkeyUnavailable(.optionShiftSpace, "").message
                == "Couldn't register ⇧⌥Space. Another app or system shortcut may be using it. Pick another shortcut in Settings."
        )
        #expect(
            ConfigApplyError.hotkeyUnavailable(.controlSpace, "Try another shortcut.").message
                == "Couldn't register ⌃Space. Try another shortcut."
        )
        #expect(ConfigApplyError.writeFailed("").message == "Couldn't write the config file.")
        #expect(ConfigApplyError.writeFailed("Disk full.").message == "Couldn't write the config file. Disk full.")
    }

    @Test func customCommandRulesNormalizeAndBuild() throws {
        let frame = CustomFrame(
            x: .fraction(0.25, offset: 10),
            y: .pixels(48),
            width: .fraction(0.5, offset: -20),
            height: .pixels(500)
        )
        let draft = CustomCommandDraft(
            id: "  notes-corner  ",
            title: "  Notes Corner  ",
            keywords: [" scratch ", "", "  ", "Scratch", "SCRATCH", "side"],
            frame: frame
        )
        let result = CustomCommandRules.makeCommand(draft, against: .default, replacing: nil)
        let command = try #require(try? result.get())
        #expect(command.id == Fixture.id("notes-corner"))
        #expect(command.title == "Notes Corner")
        #expect(command.keywords == ["scratch", "side"])
        #expect(command.frame == frame)

        let noKeywords = CustomCommandDraft(id: "plain", title: "Plain", frame: frame)
        #expect(noKeywords.keywords == [])
        let plain = try #require(try? CustomCommandRules.makeCommand(noKeywords, against: .default, replacing: nil).get())
        #expect(plain.keywords == [])
    }

    @Test func customCommandRulesReportAllFieldIssues() {
        let nineKeywords = (1...9).map { "kw\($0)" }
        let badFrame = CustomFrame(
            x: .fraction(0, offset: 0),
            y: .fraction(0, offset: 0),
            width: .pixels(0),
            height: .pixels(300)
        )
        let draft = CustomCommandDraft(id: "Bad ID", title: "   ", keywords: nineKeywords, frame: badFrame)
        let result = CustomCommandRules.makeCommand(draft, against: .default, replacing: nil)
        guard case .failure(let warnings) = result else {
            Issue.record("Expected failure")
            return
        }
        #expect(warnings.map(\.path) == ["id", "title", "keywords", "frame.width"])
        #expect(warnings.map(\.message) == [
            "ID must be lowercase letters, digits, and single hyphens, up to 48 characters.",
            "Title can't be empty.",
            "Use at most 8 keywords.",
            "Width must be positive."
        ])
    }

    @Test func customCommandRulesValidateIdentityCollisionsAndReplacing() throws {
        let notes = Fixture.custom("notes-corner", title: "Notes Corner")
        let calc = Fixture.custom("calc", title: "Calculator")
        let config = Config(customCommands: [notes, calc])
        let validFrame = Fixture.defaultCustomFrame

        let reserved = CustomCommandRules.makeCommand(
            CustomCommandDraft(id: "restore", title: "Restore", frame: validFrame),
            against: config,
            replacing: nil
        )
        guard case .failure(let reservedWarnings) = reserved else {
            Issue.record("Expected reserved failure")
            return
        }
        #expect(reservedWarnings == [ConfigWarning(path: "id", message: "ID 'restore' is reserved for a built-in command.")])

        let emptyID = CustomCommandRules.makeCommand(
            CustomCommandDraft(id: "   ", title: "Notes", frame: validFrame),
            against: config,
            replacing: nil
        )
        guard case .failure(let emptyWarnings) = emptyID else {
            Issue.record("Expected empty ID failure")
            return
        }
        #expect(emptyWarnings == [ConfigWarning(path: "id", message: "Enter an ID.")])

        let duplicate = CustomCommandRules.makeCommand(
            CustomCommandDraft(id: "notes-corner", title: "Again", frame: validFrame),
            against: config,
            replacing: nil
        )
        guard case .failure(let duplicateWarnings) = duplicate else {
            Issue.record("Expected duplicate failure")
            return
        }
        #expect(duplicateWarnings == [ConfigWarning(path: "id", message: "A custom command with ID 'notes-corner' already exists.")])

        let sameID = try #require(
            try? CustomCommandRules.makeCommand(
                CustomCommandDraft(id: "notes-corner", title: "Updated", frame: validFrame),
                against: config,
                replacing: notes.id
            ).get()
        )
        #expect(sameID.title == "Updated")

        let renameOntoOther = CustomCommandRules.makeCommand(
            CustomCommandDraft(id: "calc", title: "Notes", frame: validFrame),
            against: config,
            replacing: notes.id
        )
        guard case .failure(let renameWarnings) = renameOntoOther else {
            Issue.record("Expected rename collision failure")
            return
        }
        #expect(renameWarnings == [ConfigWarning(path: "id", message: "A custom command with ID 'calc' already exists.")])

        let longKeyword = String(repeating: "k", count: 33)
        let keywordResult = CustomCommandRules.makeCommand(
            CustomCommandDraft(id: "fresh", title: "Fresh", keywords: [longKeyword], frame: validFrame),
            against: config,
            replacing: nil
        )
        guard case .failure(let keywordWarnings) = keywordResult else {
            Issue.record("Expected keyword failure")
            return
        }
        #expect(keywordWarnings == [ConfigWarning(path: "keywords", message: "Keywords must be 32 characters or fewer.")])

        let longTitle = String(repeating: "t", count: 81)
        let titleResult = CustomCommandRules.makeCommand(
            CustomCommandDraft(id: "fresh", title: longTitle, frame: validFrame),
            against: config,
            replacing: nil
        )
        guard case .failure(let titleWarnings) = titleResult else {
            Issue.record("Expected title failure")
            return
        }
        #expect(titleWarnings == [ConfigWarning(path: "title", message: "Title must be 80 characters or fewer.")])
    }

    @Test func customCommandRulesValidateNonFiniteFrameValues() {
        let nanFrame = CustomFrame(x: .fraction(CGFloat.nan, offset: 0), y: .fraction(0, offset: 0), width: .pixels(400), height: .pixels(300))
        let nanResult = CustomCommandRules.makeCommand(
            CustomCommandDraft(id: "nan-frame", title: "NaN Frame", frame: nanFrame),
            against: .default,
            replacing: nil
        )
        guard case .failure(let nanWarnings) = nanResult else {
            Issue.record("Expected NaN failure")
            return
        }
        #expect(nanWarnings == [ConfigWarning(path: "frame.x.fraction", message: "Fraction must be between 0 and 1.")])

        let infiniteFrame = CustomFrame(x: .fraction(0, offset: 0), y: .fraction(0, offset: 0), width: .pixels(400), height: .pixels(.infinity))
        let infiniteResult = CustomCommandRules.makeCommand(
            CustomCommandDraft(id: "inf-frame", title: "Inf Frame", frame: infiniteFrame),
            against: .default,
            replacing: nil
        )
        guard case .failure(let infiniteWarnings) = infiniteResult else {
            Issue.record("Expected infinity failure")
            return
        }
        #expect(infiniteWarnings == [ConfigWarning(path: "frame.height.pixels", message: "Pixels must be between -1000000 and 1000000.")])
    }

    @Test func configEditingSetsHotkeyAndHalfRepeat() throws {
        let notes = Fixture.custom("notes-corner", title: "Notes Corner")
        let original = Config(
            hotkey: .optionSpace,
            halfRepeat: .snap,
            customCommands: [notes],
            disabledCommands: [.firstThird, notes.id]
        )

        let hotkeyResult = try #require(try? ConfigEditing.apply(.setHotkey(.optionShiftSpace), to: original).get())
        #expect(hotkeyResult.hotkey == .optionShiftSpace)
        #expect(hotkeyResult.halfRepeat == .snap)
        #expect(hotkeyResult.customCommands == [notes])
        #expect(hotkeyResult.disabledCommands == [.firstThird, notes.id])
        #expect(original.hotkey == .optionSpace)

        let repeatResult = try #require(try? ConfigEditing.apply(.setHalfRepeat(.cycle), to: original).get())
        #expect(repeatResult.hotkey == .optionSpace)
        #expect(repeatResult.halfRepeat == .cycle)
        #expect(repeatResult.customCommands == [notes])
        #expect(repeatResult.disabledCommands == [.firstThird, notes.id])
    }

    @Test func configEditingUpsertsAppendReplaceInPlaceAndRejectCollisions() throws {
        let notes = Fixture.custom("notes-corner", title: "Notes Corner")
        let calc = Fixture.custom("calc", title: "Calculator")
        let base = Config(customCommands: [notes, calc])

        let fresh = Fixture.custom("fresh", title: "Fresh")
        let appended = try #require(try? ConfigEditing.apply(.upsertCustomCommand(fresh, replacing: nil), to: base).get())
        #expect(appended.customCommands.map(\.id) == [notes.id, calc.id, fresh.id])

        let updatedNotes = Fixture.custom("notes-corner", title: "Updated Notes", keywords: ["x"])
        let replaced = try #require(try? ConfigEditing.apply(.upsertCustomCommand(updatedNotes, replacing: notes.id), to: base).get())
        #expect(replaced.customCommands.map(\.id) == [notes.id, calc.id])
        #expect(replaced.customCommands.first?.title == "Updated Notes")
        #expect(replaced.customCommands.first?.keywords == ["x"])

        let renamed = Fixture.custom("notes-v2", title: "Notes V2")
        let renamedResult = try #require(try? ConfigEditing.apply(.upsertCustomCommand(renamed, replacing: notes.id), to: base).get())
        #expect(renamedResult.customCommands.map(\.id) == [Fixture.id("notes-v2"), calc.id])

        let conflicting = Fixture.custom("calc", title: "Calc Renamed")
        let conflictResult = ConfigEditing.apply(.upsertCustomCommand(conflicting, replacing: notes.id), to: base)
        guard case .failure(let conflictWarnings) = conflictResult else {
            Issue.record("Expected duplicate failure")
            return
        }
        #expect(conflictWarnings == [ConfigWarning(path: "id", message: "A custom command with ID 'calc' already exists.")])

        let appendedMissingReplacement = try #require(
            try? ConfigEditing.apply(.upsertCustomCommand(fresh, replacing: Fixture.id("missing")), to: base).get()
        )
        #expect(appendedMissingReplacement.customCommands.map(\.id) == [notes.id, calc.id, fresh.id])

        let duplicateWithoutReplacing = ConfigEditing.apply(.upsertCustomCommand(notes, replacing: nil), to: base)
        guard case .failure(let duplicateWarnings) = duplicateWithoutReplacing else {
            Issue.record("Expected duplicate failure")
            return
        }
        #expect(duplicateWarnings.first?.path == "id")

        let invalid = Fixture.custom("fresh", title: "   ")
        let invalidResult = ConfigEditing.apply(.upsertCustomCommand(invalid, replacing: nil), to: base)
        guard case .failure(let invalidWarnings) = invalidResult else {
            Issue.record("Expected invalid failure")
            return
        }
        #expect(invalidWarnings == [ConfigWarning(path: "title", message: "Title can't be empty.")])
    }

    @Test func configEditingDeletesExistingMissingAndBuiltinIDs() throws {
        let notes = Fixture.custom("notes-corner", title: "Notes Corner")
        let calc = Fixture.custom("calc", title: "Calculator")
        let base = Config(customCommands: [notes, calc], disabledCommands: [notes.id, .leftHalf])

        let deleted = try #require(try? ConfigEditing.apply(.deleteCustomCommand(notes.id), to: base).get())
        #expect(deleted.customCommands.map(\.id) == [calc.id])
        #expect(deleted.disabledCommands == [.leftHalf])

        let missing = try #require(try? ConfigEditing.apply(.deleteCustomCommand(Fixture.id("missing")), to: base).get())
        #expect(missing.customCommands == [notes, calc])
        #expect(missing.disabledCommands == [notes.id, .leftHalf])

        let builtin = try #require(try? ConfigEditing.apply(.deleteCustomCommand(.leftHalf), to: base).get())
        #expect(builtin.customCommands == [notes, calc])
        #expect(builtin.disabledCommands == [notes.id, .leftHalf])
    }

    @Test func configEditingRenameKeepsDisabledStateForCustomCommand() throws {
        let notes = Fixture.custom("notes-corner", title: "Notes Corner")
        let calc = Fixture.custom("calc", title: "Calculator")
        let base = Config(customCommands: [notes, calc], disabledCommands: [notes.id, .leftHalf])

        let renamed = Fixture.custom("notes-v2", title: "Notes V2")
        let result = try #require(
            try? ConfigEditing.apply(.upsertCustomCommand(renamed, replacing: notes.id), to: base).get()
        )
        #expect(result.customCommands.map(\.id) == [renamed.id, calc.id])
        #expect(result.disabledCommands == [renamed.id, .leftHalf])

        let enabled = Fixture.custom("notes-v2", title: "Notes V2")
        let enabledBase = Config(customCommands: [notes], disabledCommands: [.leftHalf])
        let enabledResult = try #require(
            try? ConfigEditing.apply(.upsertCustomCommand(enabled, replacing: notes.id), to: enabledBase).get()
        )
        #expect(enabledResult.disabledCommands == [.leftHalf])
    }

    @Test func configCodecValidateListReportsDuplicateCollisionAndFramePaths() {
        let notes = Fixture.custom("notes-corner", title: "Notes Corner")
        let duplicate = Fixture.custom("notes-corner", title: "Dup")
        let builtin = Fixture.custom("left-half", title: "Fake")
        let badFrame = Fixture.custom("bad-frame", title: "Bad Frame", frame: CustomFrame(
            x: .fraction(0, offset: 0),
            y: .fraction(0, offset: 0),
            width: .pixels(0),
            height: .pixels(300)
        ))
        let warnings = ConfigCodec.validate([notes, duplicate, builtin, badFrame])
        #expect(warnings.map(\.path) == [
            "customCommands[1].id",
            "customCommands[2].id",
            "customCommands[3].frame.width"
        ])
        #expect(warnings.map(\.message) == [
            "A custom command with ID 'notes-corner' already exists.",
            "ID 'left-half' is reserved for a built-in command.",
            "Width must be positive."
        ])
        #expect(ConfigCodec.validate([notes]).isEmpty)
    }
}
