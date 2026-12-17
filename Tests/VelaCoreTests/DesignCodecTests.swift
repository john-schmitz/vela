import CoreGraphics
import Foundation
import Testing
import VelaCore

private func decodeConfig(_ json: String) -> ConfigDecodeResult {
    ConfigCodec.decode(Data(json.utf8))
}

private func decodedConfig(_ json: String) throws -> Config {
    let result = decodeConfig(json)
    let config = try #require(result.config)
    return config
}

private func encodedObject(_ config: Config) throws -> [String: Any] {
    let data = ConfigCodec.encode(config)
    #expect(data.last == 0x0A)
    return try #require(
        try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? [String: Any]
    )
}

private func numberValue(_ value: Any?) -> Double? {
    (value as? NSNumber)?.doubleValue
}

private func colorIs(
    _ color: DesignColor,
    _ red: Double,
    _ green: Double,
    _ blue: Double,
    _ alpha: Double,
    tolerance: Double = 0.000_000_001
) -> Bool {
    abs(color.red - red) <= tolerance
        && abs(color.green - green) <= tolerance
        && abs(color.blue - blue) <= tolerance
        && abs(color.alpha - alpha) <= tolerance
}

@Suite("Design codec")
struct DesignCodecTests {
    @Test func defaultDesignEncodesNoDesignKeyAndPreservesOldConfigBytes() throws {
        let empty = decodeConfig("{}")
        #expect(empty.config == Config.default)
        #expect(empty.warnings.isEmpty)

        let defaultData = ConfigCodec.encode(Config.default)
        let defaultText = String(decoding: defaultData, as: UTF8.self)
        #expect(defaultText.hasSuffix("}\n"))
        #expect(!defaultText.contains("\"design\""))

        let oldJSON = #"{"hotkey":"option-space","halfRepeat":"snap","customCommands":[]}"#
        let old = decodeConfig(oldJSON)
        #expect(old.warnings.isEmpty)
        #expect(old.config == Config.default)
        let oldConfig = try #require(old.config)
        #expect(ConfigCodec.encode(oldConfig) == defaultData)

        let explicitDefault = decodeConfig(#"{"design":{}}"#)
        #expect(explicitDefault.warnings.isEmpty)
        #expect(explicitDefault.config == Config.default)
        let explicitConfig = try #require(explicitDefault.config)
        #expect(ConfigCodec.encode(explicitConfig) == defaultData)
    }

    @Test func designWarningsFollowExistingWarningsAndPrecedeUnknownTopLevelKeys() {
        let json = #"""
        {
          "zeta": 1,
          "alpha": 2,
          "design": {"panel": {"width": -1, "height": -2}},
          "customCommands": "bad",
          "halfRepeat": "flip",
          "hotkey": "hyper"
        }
        """#
        let result = decodeConfig(json)
        #expect(result.config != nil)
        #expect(result.warnings.map(\.path) == [
            "hotkey",
            "halfRepeat",
            "customCommands",
            "design.panel.width",
            "design.panel.height",
            "alpha",
            "zeta",
        ])
        #expect(result.warnings[3].message == "Width must be between 320 and 2400. Using 680.")
        #expect(result.warnings[4].message == "Height must be between 200 and 1600. Using 420.")
        #expect(result.warnings[5].message == "Unknown setting 'alpha' was ignored.")
        #expect(result.warnings[6].message == "Unknown setting 'zeta' was ignored.")
    }

    @Test func partialDecodeMergesNestedGroupsAndSparseEncodesOnlyDifferences() throws {
        let json = #"""
        {
          "design": {
            "panel": {
              "width": 720,
              "border": {"color": "#00000080"},
              "placement": {"anchor": "right"}
            },
            "palette": {"primaryText": [0.1, 0.2, 0.3, 0.4]},
            "input": {"style": {"size": 21}},
            "results": {
              "row": {"height": 46, "titleStyle": {"weight": "bold"}},
              "sectionHeader": {"style": {"size": 10.5}}
            },
            "onboarding": {
              "iconGradient": {"start": "#FF7A59", "end": "#E5484D"},
              "primaryBorder": {"width": 2},
              "buttonShape": "rounded"
            },
            "icons": {
              "shadow": {"radius": 5},
              "gradientFrom": {"x": 0.25}
            },
            "commands": {
              "categories": {"halves": {"color": "#22D3EE"}},
              "calculator": {"symbol": "function"},
              "overrides": {
                "left-half": {"symbol": "rectangle.lefthalf.inset.filled"},
                "resize-window": {"color": [0.1, 0.2, 0.3, 1]}
              }
            }
          }
        }
        """#
        let result = decodeConfig(json)
        #expect(result.warnings.isEmpty)
        let config = try #require(result.config)
        let design = config.design

        #expect(design.panel.width == 720)
        #expect(design.panel.height == 420)
        #expect(design.panel.cornerRadius == 18)
        #expect(design.panel.material == .hud)
        #expect(colorIs(design.panel.border.color, 0, 0, 0, 128.0 / 255.0))
        #expect(design.panel.border.width == 1)
        #expect(design.panel.placement.anchor == .right)
        #expect(design.panel.placement.offsetX == 0)
        #expect(design.panel.placement.topFraction == 0.16)

        #expect(colorIs(design.palette.primaryText, 0.1, 0.2, 0.3, 0.4))
        #expect(colorIs(design.palette.secondaryText, 1, 1, 1, 0.58))
        #expect(colorIs(design.palette.warning, 1.0, 0.6235, 0.0392, 0.90))

        #expect(design.input.height == 30)
        #expect(design.input.style.size == 21)
        #expect(design.input.style.weight == .medium)

        #expect(design.results.row.height == 46)
        #expect(design.results.row.cornerRadius == 10)
        #expect(design.results.row.titleStyle.size == 15)
        #expect(design.results.row.titleStyle.weight == .bold)
        #expect(design.results.row.subtitleStyle.size == 11.5)
        #expect(design.results.row.subtitleStyle.weight == .regular)
        #expect(design.results.sectionHeader.style.size == 10.5)
        #expect(design.results.sectionHeader.style.weight == .semibold)
        #expect(design.results.sectionHeader.tracking == 0.9)

        #expect(colorIs(design.onboarding.iconGradient.start, 1, 122.0 / 255.0, 89.0 / 255.0, 1))
        #expect(colorIs(design.onboarding.iconGradient.end, 229.0 / 255.0, 72.0 / 255.0, 77.0 / 255.0, 1))
        #expect(design.onboarding.iconGradient.from.x == 0)
        #expect(design.onboarding.iconGradient.from.y == 0)
        #expect(design.onboarding.iconGradient.to.x == 1)
        #expect(design.onboarding.iconGradient.to.y == 1)
        #expect(colorIs(design.onboarding.primaryBorder.color, 1, 1, 1, 0.20))
        #expect(design.onboarding.primaryBorder.width == 2)
        #expect(design.onboarding.buttonShape == .rounded)

        #expect(design.icons.shadow.radius == 5)
        #expect(colorIs(design.icons.shadow.color, 0, 0, 0, 0.22))
        #expect(design.icons.shadow.offsetY == 1)
        #expect(design.icons.gradientFrom.x == 0.25)
        #expect(design.icons.gradientFrom.y == 0)
        #expect(design.icons.gradientTo.x == 1)
        #expect(design.icons.gradientTo.y == 1)

        let halves = design.commands.categories.halves
        #expect(halves.symbol == "rectangle.split.2x1")
        #expect(colorIs(halves.color, 34.0 / 255.0, 211.0 / 255.0, 238.0 / 255.0, 1))
        let window = design.commands.categories.window
        #expect(window.symbol == "macwindow")
        #expect(colorIs(window.color, 0.30, 0.62, 1.0, 1))
        #expect(design.commands.calculator.symbol == "function")
        #expect(colorIs(design.commands.calculator.color, 0.13, 0.68, 0.62, 1))

        let leftHalf = try #require(design.commands.overrides[.leftHalf])
        #expect(leftHalf.symbol == "rectangle.lefthalf.inset.filled")
        #expect(leftHalf.color == nil)
        let resize = try #require(design.commands.overrides[.resizeWindow])
        #expect(resize.symbol == "arrow.up.left.and.arrow.down.right")
        let resizeColor = try #require(resize.color)
        #expect(colorIs(resizeColor, 0.1, 0.2, 0.3, 1))
        let moveUp = try #require(design.commands.overrides[.moveUp])
        #expect(moveUp.symbol == "arrow.up.to.line")
        let moveUpColor = try #require(moveUp.color)
        #expect(colorIs(moveUpColor, 0.20, 0.72, 0.78, 1))

        let encoded = ConfigCodec.encode(config)
        #expect(encoded.last == 0x0A)
        #expect(ConfigCodec.encode(config) == encoded)
        let object = try #require(
            try JSONSerialization.jsonObject(with: encoded, options: [.fragmentsAllowed]) as? [String: Any]
        )
        let designObject = try #require(object["design"] as? [String: Any])
        #expect(Set(designObject.keys) == [
            "panel", "palette", "input", "results", "onboarding", "icons", "commands",
        ])

        let panelObject = try #require(designObject["panel"] as? [String: Any])
        #expect(Set(panelObject.keys) == ["width", "border", "placement"])
        #expect(numberValue(panelObject["width"]) == 720)
        let borderObject = try #require(panelObject["border"] as? [String: Any])
        #expect(Set(borderObject.keys) == ["color"])
        let borderColor = try #require(borderObject["color"] as? [Any])
        #expect(borderColor.count == 4)
        #expect(numberValue(borderColor[3]) == 128.0 / 255.0)
        let placementObject = try #require(panelObject["placement"] as? [String: Any])
        #expect(Set(placementObject.keys) == ["anchor"])
        #expect(placementObject["anchor"] as? String == "right")

        let paletteObject = try #require(designObject["palette"] as? [String: Any])
        #expect(Set(paletteObject.keys) == ["primaryText"])
        let primaryText = try #require(paletteObject["primaryText"] as? [Any])
        #expect(primaryText.count == 4)
        #expect(numberValue(primaryText[0]) == 0.1)

        let inputObject = try #require(designObject["input"] as? [String: Any])
        #expect(Set(inputObject.keys) == ["style"])
        let inputStyle = try #require(inputObject["style"] as? [String: Any])
        #expect(Set(inputStyle.keys) == ["size"])
        #expect(numberValue(inputStyle["size"]) == 21)

        let resultsObject = try #require(designObject["results"] as? [String: Any])
        #expect(Set(resultsObject.keys) == ["row", "sectionHeader"])
        let rowObject = try #require(resultsObject["row"] as? [String: Any])
        #expect(Set(rowObject.keys) == ["height", "titleStyle"])
        let titleStyle = try #require(rowObject["titleStyle"] as? [String: Any])
        #expect(Set(titleStyle.keys) == ["weight"])
        #expect(titleStyle["weight"] as? String == "bold")
        let sectionHeader = try #require(resultsObject["sectionHeader"] as? [String: Any])
        #expect(Set(sectionHeader.keys) == ["style"])
        let headerStyle = try #require(sectionHeader["style"] as? [String: Any])
        #expect(Set(headerStyle.keys) == ["size"])
        #expect(numberValue(headerStyle["size"]) == 10.5)

        let onboardingObject = try #require(designObject["onboarding"] as? [String: Any])
        #expect(Set(onboardingObject.keys) == ["iconGradient", "primaryBorder", "buttonShape"])
        let gradient = try #require(onboardingObject["iconGradient"] as? [String: Any])
        #expect(Set(gradient.keys) == ["start", "end"])
        let onboardingBorder = try #require(onboardingObject["primaryBorder"] as? [String: Any])
        #expect(Set(onboardingBorder.keys) == ["width"])
        #expect(numberValue(onboardingBorder["width"]) == 2)

        let iconsObject = try #require(designObject["icons"] as? [String: Any])
        #expect(Set(iconsObject.keys) == ["shadow", "gradientFrom"])
        let shadowObject = try #require(iconsObject["shadow"] as? [String: Any])
        #expect(Set(shadowObject.keys) == ["radius"])
        let gradientFrom = try #require(iconsObject["gradientFrom"] as? [String: Any])
        #expect(Set(gradientFrom.keys) == ["x"])

        let commandsObject = try #require(designObject["commands"] as? [String: Any])
        #expect(Set(commandsObject.keys) == ["categories", "calculator", "overrides"])
        let categoriesObject = try #require(commandsObject["categories"] as? [String: Any])
        #expect(Set(categoriesObject.keys) == ["halves"])
        let halvesObject = try #require(categoriesObject["halves"] as? [String: Any])
        #expect(Set(halvesObject.keys) == ["color"])
        let calculatorObject = try #require(commandsObject["calculator"] as? [String: Any])
        #expect(Set(calculatorObject.keys) == ["symbol"])
        let overridesObject = try #require(commandsObject["overrides"] as? [String: Any])
        #expect(Set(overridesObject.keys) == ["left-half", "resize-window"])
        let encodedLeftHalf = try #require(overridesObject["left-half"] as? [String: Any])
        #expect(Set(encodedLeftHalf.keys) == ["symbol"])
        let encodedResize = try #require(overridesObject["resize-window"] as? [String: Any])
        #expect(Set(encodedResize.keys) == ["color"])

        let roundTrip = ConfigCodec.decode(encoded)
        #expect(roundTrip.warnings.isEmpty)
        #expect(roundTrip.config == config)
    }

    @Test func panelValidValuesIncludingShadowFalseApply() throws {
        let design = try decodedConfig(#"""
        {
          "design": {
            "panel": {
              "width": 600,
              "height": 400,
              "cornerRadius": 24,
              "material": "popover",
              "fill": [0.02, 0.03, 0.06, 0.35],
              "shadow": false,
              "border": {"color": "#FFFFFF33", "width": 2},
              "placement": {"anchor": "left", "offsetX": 12, "topFraction": 0.1}
            }
          }
        }
        """#).design

        #expect(design.panel.width == 600)
        #expect(design.panel.height == 400)
        #expect(design.panel.cornerRadius == 24)
        #expect(design.panel.material == .popover)
        #expect(colorIs(design.panel.fill, 0.02, 0.03, 0.06, 0.35))
        #expect(!design.panel.shadow)
        #expect(colorIs(design.panel.border.color, 1, 1, 1, 0x33 / 255.0))
        #expect(design.panel.border.width == 2)
        #expect(design.panel.placement.anchor == .left)
        #expect(design.panel.placement.offsetX == 12)
        #expect(design.panel.placement.topFraction == 0.1)

        let config = try decodedConfig(#"""
        {"design":{"panel":{"shadow":false}}}
        """#)
        let object = try encodedObject(config)
        let designObject = try #require(object["design"] as? [String: Any])
        let panelObject = try #require(designObject["panel"] as? [String: Any])
        #expect(Set(panelObject.keys) == ["shadow"])
        #expect(panelObject["shadow"] as? Bool == false)
    }

    @Test func panelLeafValidationFallsBackWithExactPathsAndMessages() throws {
        let result = decodeConfig(#"""
        {
          "design": {
            "panel": {
              "width": -1,
              "height": 500,
              "cornerRadius": 161,
              "material": "glass",
              "fill": "#GGGGGG",
              "shadow": 1,
              "border": {"color": [1, 1, 1, 2], "width": 9},
              "placement": {"anchor": "top", "offsetX": 10001, "topFraction": 1.5}
            }
          }
        }
        """#)
        let config = try #require(result.config)
        let panel = config.design.panel
        #expect(panel.width == 680)
        #expect(panel.height == 500)
        #expect(panel.cornerRadius == 18)
        #expect(panel.material == .hud)
        #expect(colorIs(panel.fill, 0, 0, 0, 0.18))
        #expect(panel.shadow)
        #expect(colorIs(panel.border.color, 1, 1, 1, 0.15))
        #expect(panel.border.width == 1)
        #expect(panel.placement.anchor == .center)
        #expect(panel.placement.offsetX == 0)
        #expect(panel.placement.topFraction == 0.16)

        #expect(result.warnings.map(\.path) == [
            "design.panel.width",
            "design.panel.cornerRadius",
            "design.panel.material",
            "design.panel.fill",
            "design.panel.shadow",
            "design.panel.border.color",
            "design.panel.border.width",
            "design.panel.placement.anchor",
            "design.panel.placement.offsetX",
            "design.panel.placement.topFraction",
        ])
        #expect(result.warnings.map(\.message) == [
            "Width must be between 320 and 2400. Using 680.",
            "Corner radius must be between 0 and 160. Using 18.",
            "Unknown material 'glass'. Using hud.",
            "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [0, 0, 0, 0.18].",
            "Shadow must be true or false. Using true.",
            "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [1, 1, 1, 0.15].",
            "Border width must be between 0 and 8. Using 1.",
            "Unknown anchor 'top'. Using center.",
            "Horizontal offset must be between -10000 and 10000. Using 0.",
            "Top fraction must be between 0 and 1. Using 0.16.",
        ])

        let booleanNumber = decodeConfig(#"{"design":{"panel":{"width":true,"height":"tall"}}}"#)
        #expect(booleanNumber.config?.design.panel.width == 680)
        #expect(booleanNumber.config?.design.panel.height == 420)
        #expect(booleanNumber.warnings.map(\.path) == [
            "design.panel.width",
            "design.panel.height",
        ])
        #expect(booleanNumber.warnings.map(\.message) == [
            "Width must be between 320 and 2400. Using 680.",
            "Height must be between 200 and 1600. Using 420.",
        ])
    }

    @Test func shadowBooleanAndChoiceTypeValidation() throws {
        for raw in ["\"yes\"", "0", "null", "[]"] {
            let result = decodeConfig("{\"design\":{\"panel\":{\"shadow\":\(raw)}}}")
            #expect(result.config?.design.panel.shadow == true)
            #expect(result.warnings.map(\.path) == ["design.panel.shadow"])
            #expect(result.warnings.first?.message == "Shadow must be true or false. Using true.")
        }

        let wrongChoiceType = decodeConfig(#"{"design":{"panel":{"material":5}}}"#)
        #expect(wrongChoiceType.config?.design.panel.material == .hud)
        #expect(wrongChoiceType.warnings.map(\.path) == ["design.panel.material"])
        #expect(wrongChoiceType.warnings.first?.message == "Material must be a string. Using hud.")

        let nestedWeight = decodeConfig(
            #"{"design":{"results":{"row":{"titleStyle":{"weight":"heavy","size":16}}}}}"#
        )
        let row = try #require(nestedWeight.config?.design.results.row)
        #expect(row.titleStyle.size == 16)
        #expect(row.titleStyle.weight == .medium)
        #expect(nestedWeight.warnings.map(\.path) == ["design.results.row.titleStyle.weight"])
        #expect(nestedWeight.warnings.first?.message == "Unknown font weight 'heavy'. Using medium.")

        let fontSize = decodeConfig(#"{"design":{"results":{"row":{"titleStyle":{"size":200}}}}}"#)
        #expect(fontSize.config?.design.results.row.titleStyle.size == 15)
        #expect(fontSize.warnings.map(\.path) == ["design.results.row.titleStyle.size"])
        #expect(fontSize.warnings.first?.message == "Font size must be between 6 and 96. Using 15.")
    }

    @Test func symbolTrimmingAndValidation() throws {
        let trimmed = decodeConfig(#"{"design":{"search":{"iconSymbol":"  sparkles  "}}}"#)
        #expect(trimmed.warnings.isEmpty)
        let trimmedConfig = try #require(trimmed.config)
        #expect(trimmedConfig.design.search.iconSymbol == "sparkles")
        let object = try encodedObject(trimmedConfig)
        let designObject = try #require(object["design"] as? [String: Any])
        let searchObject = try #require(designObject["search"] as? [String: Any])
        #expect(searchObject["iconSymbol"] as? String == "sparkles")

        let blank = decodeConfig(#"{"design":{"search":{"iconSymbol":"   "}}}"#)
        #expect(blank.config?.design.search.iconSymbol == "magnifyingglass")
        #expect(blank.warnings.map(\.path) == ["design.search.iconSymbol"])
        #expect(blank.warnings.first?.message == "Symbol must be a non-empty string of at most 64 characters. Using magnifyingglass.")

        let tooLong = String(repeating: "a", count: 65)
        let invalid = decodeConfig(#"""
        {
          "design": {
            "search": {"iconSymbol": "  "},
            "argument": {"feedback": {"infoSymbol": 42}},
            "onboarding": {"footnoteSymbol": "\#(tooLong)"}
          }
        }
        """#)
        #expect(invalid.warnings.map(\.path) == [
            "design.search.iconSymbol",
            "design.argument.feedback.infoSymbol",
            "design.onboarding.footnoteSymbol",
        ])
        #expect(invalid.warnings.map(\.message) == [
            "Symbol must be a non-empty string of at most 64 characters. Using magnifyingglass.",
            "Symbol must be a non-empty string of at most 64 characters. Using info.circle.",
            "Symbol must be a non-empty string of at most 64 characters. Using info.circle.fill.",
        ])
    }

    @Test func colorParsingAcceptsHexAndArraysAndCanonicalizesEncoding() throws {
        let config = try decodedConfig(#"""
        {
          "design": {
            "palette": {
              "primaryText": "#FF0000",
              "secondaryText": "#11223344",
              "tertiaryText": "#aabbcc",
              "rowTitle": [0.1, 0.2, 0.3, 0.4]
            }
          }
        }
        """#)
        let palette = config.design.palette
        #expect(colorIs(palette.primaryText, 1, 0, 0, 1))
        #expect(colorIs(palette.secondaryText, 0x11 / 255.0, 0x22 / 255.0, 0x33 / 255.0, 0x44 / 255.0))
        #expect(colorIs(palette.tertiaryText, 0xAA / 255.0, 0xBB / 255.0, 0xCC / 255.0, 1))
        #expect(colorIs(palette.rowTitle, 0.1, 0.2, 0.3, 0.4))

        let object = try encodedObject(config)
        let designObject = try #require(object["design"] as? [String: Any])
        let paletteObject = try #require(designObject["palette"] as? [String: Any])
        #expect(Set(paletteObject.keys) == ["primaryText", "secondaryText", "tertiaryText", "rowTitle"])
        for key in ["primaryText", "secondaryText", "tertiaryText", "rowTitle"] {
            let array = try #require(paletteObject[key] as? [Any], "\(key) should encode as array")
            #expect(array.count == 4)
            #expect(array.allSatisfy { numberValue($0) != nil })
        }
        let primary = try #require(paletteObject["primaryText"] as? [Any])
        #expect(numberValue(primary[0]) == 1)
        #expect(numberValue(primary[1]) == 0)
        #expect(numberValue(primary[2]) == 0)
        #expect(numberValue(primary[3]) == 1)

        let roundTrip = ConfigCodec.decode(ConfigCodec.encode(config))
        #expect(roundTrip.warnings.isEmpty)
        #expect(roundTrip.config == config)
    }

    @Test func invalidColorsWarnWithFallbackValues() {
        let cases: [(json: String, path: String, message: String)] = [
            (
                #"{"design":{"palette":{"hairline":[1,1,1,2]}}}"#,
                "design.palette.hairline",
                "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [1, 1, 1, 0.08]."
            ),
            (
                ##"{"design":{"palette":{"secondaryText":"#FFF"}}}"##,
                "design.palette.secondaryText",
                "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [1, 1, 1, 0.58]."
            ),
            (
                #"{"design":{"palette":{"tertiaryText":"red"}}}"#,
                "design.palette.tertiaryText",
                "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [1, 1, 1, 0.4]."
            ),
            (
                #"{"design":{"palette":{"primaryText":5}}}"#,
                "design.palette.primaryText",
                "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [1, 1, 1, 0.96]."
            ),
            (
                #"{"design":{"palette":{"primaryText":[1,1,1,true]}}}"#,
                "design.palette.primaryText",
                "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [1, 1, 1, 0.96]."
            ),
            (
                #"{"design":{"palette":{"primaryText":[0.1,0.2,0.3]}}}"#,
                "design.palette.primaryText",
                "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [1, 1, 1, 0.96]."
            ),
            (
                #"{"design":{"palette":{"primaryText":[0.1,0.2,0.3,0.4,0.5]}}}"#,
                "design.palette.primaryText",
                "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [1, 1, 1, 0.96]."
            ),
            (
                ##"{"design":{"palette":{"primaryText":"#12345"}}}"##,
                "design.palette.primaryText",
                "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [1, 1, 1, 0.96]."
            ),
            (
                ##"{"design":{"palette":{"primaryText":"#GGGGGG"}}}"##,
                "design.palette.primaryText",
                "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [1, 1, 1, 0.96]."
            ),
            (
                #"{"design":{"panel":{"fill":[0,0,0,-0.1]}}}"#,
                "design.panel.fill",
                "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [0, 0, 0, 0.18]."
            ),
        ]
        for testCase in cases {
            let result = decodeConfig(testCase.json)
            #expect(result.config != nil)
            #expect(result.warnings.map(\.path) == [testCase.path])
            #expect(result.warnings.first?.message == testCase.message)
        }
    }

    @Test func nonObjectDesignAndGroupsWarnOnceAndUseDefaults() throws {
        let cases: [(json: String, path: String, message: String)] = [
            (
                #"{"design":null}"#,
                "design",
                "Design must be an object. Using defaults."
            ),
            (
                #"{"design":[]}"#,
                "design",
                "Design must be an object. Using defaults."
            ),
            (
                #"{"design":"compact"}"#,
                "design",
                "Design must be an object. Using defaults."
            ),
            (
                #"{"design":{"panel":[]}}"#,
                "design.panel",
                "Panel must be an object. Using defaults."
            ),
            (
                #"{"design":{"panel":{"border":"white"}}}"#,
                "design.panel.border",
                "Border must be an object. Using defaults."
            ),
            (
                #"{"design":{"panel":{"placement":5}}}"#,
                "design.panel.placement",
                "Placement must be an object. Using defaults."
            ),
            (
                #"{"design":{"results":{"row":"x"}}}"#,
                "design.results.row",
                "Row must be an object. Using defaults."
            ),
            (
                #"{"design":{"results":{"row":{"titleStyle":"bold","height":46}}}}"#,
                "design.results.row.titleStyle",
                "Row title style must be an object. Using defaults."
            ),
            (
                #"{"design":{"onboarding":{"iconGradient":[]}}}"#,
                "design.onboarding.iconGradient",
                "Icon gradient must be an object. Using defaults."
            ),
            (
                #"{"design":{"icons":{"shadow":5}}}"#,
                "design.icons.shadow",
                "Icon shadow must be an object. Using defaults."
            ),
            (
                #"{"design":{"commands":{"overrides":[]}}}"#,
                "design.commands.overrides",
                "Overrides must be an object. Using defaults."
            ),
            (
                #"{"design":{"commands":{"categories":{"halves":5}}}}"#,
                "design.commands.categories.halves",
                "Halves accent must be an object. Using defaults."
            ),
        ]
        for testCase in cases {
            let result = decodeConfig(testCase.json)
            let config = try #require(result.config)
            #expect(result.warnings.count == 1, "\(testCase.json): \(result.warnings)")
            #expect(result.warnings.first?.path == testCase.path)
            #expect(result.warnings.first?.message == testCase.message)
            if testCase.path == "design" || testCase.path.hasSuffix("panel") {
                #expect(config.design == LauncherDesign.default)
            }
            if testCase.path == "design.results.row.titleStyle" {
                #expect(config.design.results.row.height == 46)
                #expect(config.design.results.row.titleStyle.size == 15)
                #expect(config.design.results.row.titleStyle.weight == .medium)
            }
            if testCase.path == "design.commands.overrides" {
                #expect(config.design.commands.overrides.count == 6)
            }
            if testCase.path == "design.commands.categories.halves" {
                #expect(config.design.commands.categories.halves.symbol == "rectangle.split.2x1")
                #expect(config.design.commands.categories.halves.color.red == 0.45)
            }
        }

        let sibling = decodeConfig(#"""
        {
          "design": {
            "panel": {
              "width": 600,
              "border": "not-an-object",
              "placement": {"anchor": "right", "offsetX": 12}
            }
          }
        }
        """#)
        let config = try #require(sibling.config)
        #expect(config.design.panel.width == 600)
        #expect(config.design.panel.placement.anchor == .right)
        #expect(config.design.panel.placement.offsetX == 12)
        #expect(config.design.panel.border.width == 1)
        #expect(sibling.warnings.map(\.path) == ["design.panel.border"])
    }

    @Test func unknownKeysWarnInDeterministicSortedOrderAtEveryLevel() throws {
        let json = #"""
        {
          "design": {
            "zebra": 1,
            "panel": {
              "width": 600,
              "yankee": true,
              "alpha": 2,
              "placement": {"offsetX": 10, "echo": 1, "bravo": 2}
            },
            "commands": {
              "zzz": 0,
              "aaa": 0,
              "categories": {"nope": {}, "also-nope": {}}
            },
            "aardvark": 3
          }
        }
        """#
        let first = decodeConfig(json)
        let second = decodeConfig(json)
        let expectedPaths = [
            "design.panel.placement.bravo",
            "design.panel.placement.echo",
            "design.panel.alpha",
            "design.panel.yankee",
            "design.commands.categories.also-nope",
            "design.commands.categories.nope",
            "design.commands.aaa",
            "design.commands.zzz",
            "design.aardvark",
            "design.zebra",
        ]
        #expect(first.warnings.map(\.path) == expectedPaths)
        #expect(second.warnings == first.warnings)
        #expect(first.warnings.map(\.message) == [
            "Unknown design setting 'bravo' was ignored.",
            "Unknown design setting 'echo' was ignored.",
            "Unknown design setting 'alpha' was ignored.",
            "Unknown design setting 'yankee' was ignored.",
            "Unknown design setting 'also-nope' was ignored.",
            "Unknown design setting 'nope' was ignored.",
            "Unknown design setting 'aaa' was ignored.",
            "Unknown design setting 'zzz' was ignored.",
            "Unknown design setting 'aardvark' was ignored.",
            "Unknown design setting 'zebra' was ignored.",
        ])
        let config = try #require(first.config)
        #expect(config.design.panel.width == 600)
        #expect(config.design.panel.placement.offsetX == 10)
    }

    @Test func commandsCategoriesSpecialAndOverridesValidation() throws {
        let result = decodeConfig(#"""
        {
          "design": {
            "commands": {
              "categories": {
                "halves": {"color": "#22D3EE"},
                "window": {"symbol": "  macwindow.badge  "},
                "edges": {"color": "nope", "extra": 1}
              },
              "calculator": {"symbol": ""},
              "web": [],
              "setting": {"color": "#11223344"},
              "overrides": {
                "move-up": {"color": "#01020304", "zeta": 1, "alpha": 2},
                "resize-window": {"symbol": "  rectangle.dashed  "},
                "left-half": {"symbol": "rectangle.lefthalf.inset.filled"},
                "Bad ID": {},
                "my-command": 5,
                "my-empty": {},
                "other-command": {"symbol": 42, "color": "bad", "beta": true, "alpha": false}
              }
            }
          }
        }
        """#)
        let commands = try #require(result.config?.design.commands)
        #expect(commands.categories.window.symbol == "macwindow.badge")
        #expect(colorIs(commands.categories.window.color, 0.30, 0.62, 1.0, 1))
        #expect(commands.categories.halves.symbol == "rectangle.split.2x1")
        #expect(colorIs(commands.categories.halves.color, 34.0 / 255.0, 211.0 / 255.0, 238.0 / 255.0, 1))
        #expect(commands.categories.edges.symbol == "arrow.up.to.line")
        #expect(colorIs(commands.categories.edges.color, 0.20, 0.72, 0.78, 1))
        #expect(commands.calculator.symbol == "plus.forwardslash.minus")
        #expect(colorIs(commands.calculator.color, 0.13, 0.68, 0.62, 1))
        #expect(commands.web.symbol == "globe")
        #expect(colorIs(commands.web.color, 0.26, 0.55, 0.98, 1))
        #expect(commands.setting.symbol == "gearshape.fill")
        #expect(colorIs(commands.setting.color, 0x11 / 255.0, 0x22 / 255.0, 0x33 / 255.0, 0x44 / 255.0))
        #expect(commands.system.symbol == "power")
        #expect(colorIs(commands.system.color, 0.90, 0.38, 0.32, 1))

        let leftHalf = try #require(commands.overrides[.leftHalf])
        #expect(leftHalf.symbol == "rectangle.lefthalf.inset.filled")
        #expect(leftHalf.color == nil)
        let moveUp = try #require(commands.overrides[.moveUp])
        #expect(moveUp.symbol == "arrow.up.to.line")
        let moveUpColor = try #require(moveUp.color)
        #expect(colorIs(moveUpColor, 1.0 / 255.0, 2.0 / 255.0, 3.0 / 255.0, 4.0 / 255.0))
        let resize = try #require(commands.overrides[.resizeWindow])
        #expect(resize.symbol == "rectangle.dashed")
        let resizeColor = try #require(resize.color)
        #expect(colorIs(resizeColor, 0.30, 0.60, 1.0, 1))

        let myCommand = try #require(CommandID("my-command"))
        #expect(commands.overrides[myCommand] == nil)
        let myEmpty = try #require(CommandID("my-empty"))
        let emptyOverride = try #require(commands.overrides[myEmpty])
        #expect(emptyOverride.symbol == nil)
        #expect(emptyOverride.color == nil)
        let other = try #require(CommandID("other-command"))
        let otherOverride = try #require(commands.overrides[other])
        #expect(otherOverride.symbol == nil)
        #expect(otherOverride.color == nil)

        #expect(result.warnings.map(\.path) == [
            "design.commands.categories.edges.color",
            "design.commands.categories.edges.extra",
            "design.commands.calculator.symbol",
            "design.commands.web",
            "design.commands.overrides.Bad ID",
            "design.commands.overrides.move-up.alpha",
            "design.commands.overrides.move-up.zeta",
            "design.commands.overrides.my-command",
            "design.commands.overrides.other-command.symbol",
            "design.commands.overrides.other-command.color",
            "design.commands.overrides.other-command.alpha",
            "design.commands.overrides.other-command.beta",
        ])
        #expect(result.warnings.map(\.message) == [
            "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [0.2, 0.72, 0.78, 1].",
            "Unknown design setting 'extra' was ignored.",
            "Symbol must be a non-empty string of at most 64 characters. Using plus.forwardslash.minus.",
            "Web accent must be an object. Using defaults.",
            "'Bad ID' isn't a valid command ID; the override was ignored.",
            "Unknown design setting 'alpha' was ignored.",
            "Unknown design setting 'zeta' was ignored.",
            "Override must be an object. Using defaults.",
            "Symbol must be a non-empty string of at most 64 characters. Using the category symbol.",
            "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using the category color.",
            "Unknown design setting 'alpha' was ignored.",
            "Unknown design setting 'beta' was ignored.",
        ])

        let moveAccent = commands.accent(for: .moveUp, category: .edges)
        #expect(moveAccent.symbol == "arrow.up.to.line")
        #expect(colorIs(moveAccent.color, 1.0 / 255.0, 2.0 / 255.0, 3.0 / 255.0, 4.0 / 255.0))
        let leftAccent = commands.accent(for: .leftHalf, category: .halves)
        #expect(leftAccent.symbol == "rectangle.lefthalf.inset.filled")
        #expect(colorIs(leftAccent.color, 34.0 / 255.0, 211.0 / 255.0, 238.0 / 255.0, 1))
    }

    @Test func overrideSparseEncodingAndRoundTrip() throws {
        let config = try decodedConfig(#"""
        {
          "design": {
            "commands": {
              "categories": {"halves": {"color": "#22D3EE"}},
              "overrides": {
                "move-up": {"color": "#01020304"},
                "left-half": {"symbol": "rectangle.lefthalf.inset.filled"},
                "my-empty": {},
                "resize-window": {"symbol": "rectangle.dashed"}
              }
            }
          }
        }
        """#)
        let object = try encodedObject(config)
        let designObject = try #require(object["design"] as? [String: Any])
        let commandsObject = try #require(designObject["commands"] as? [String: Any])
        let categoriesObject = try #require(commandsObject["categories"] as? [String: Any])
        #expect(Set(categoriesObject.keys) == ["halves"])
        let halvesObject = try #require(categoriesObject["halves"] as? [String: Any])
        #expect(Set(halvesObject.keys) == ["color"])

        let overridesObject = try #require(commandsObject["overrides"] as? [String: Any])
        #expect(Set(overridesObject.keys) == [
            "left-half", "move-up", "my-empty", "resize-window",
        ])
        let encodedMoveUp = try #require(overridesObject["move-up"] as? [String: Any])
        #expect(Set(encodedMoveUp.keys) == ["color"])
        let encodedResize = try #require(overridesObject["resize-window"] as? [String: Any])
        #expect(Set(encodedResize.keys) == ["symbol"])
        let encodedLeft = try #require(overridesObject["left-half"] as? [String: Any])
        #expect(Set(encodedLeft.keys) == ["symbol"])
        let encodedEmpty = try #require(overridesObject["my-empty"] as? [String: Any])
        #expect(encodedEmpty.isEmpty)

        let roundTrip = ConfigCodec.decode(ConfigCodec.encode(config))
        #expect(roundTrip.warnings.isEmpty)
        #expect(roundTrip.config == config)
        let roundTripConfig = try #require(roundTrip.config)
        #expect(ConfigCodec.encode(roundTripConfig) == ConfigCodec.encode(config))
    }

    @Test func exhaustiveNonDefaultDesignRoundTripsWithoutWarnings() throws {
        let json = #"""
        {
          "design": {
            "panel": {
              "width": 640,
              "height": 380,
              "cornerRadius": 24,
              "material": "popover",
              "fill": [0.02, 0.03, 0.06, 0.35],
              "shadow": false,
              "border": {"color": "#FFFFFF33", "width": 2},
              "placement": {"anchor": "left", "offsetX": 12, "topFraction": 0.1}
            },
            "palette": {
              "primaryText": [0.11, 0.22, 0.33, 0.44],
              "secondaryText": [0.11, 0.22, 0.33, 0.44],
              "tertiaryText": [0.11, 0.22, 0.33, 0.44],
              "rowTitle": [0.11, 0.22, 0.33, 0.44],
              "rowTitleSelected": [0.11, 0.22, 0.33, 0.44],
              "rowSubtitle": [0.11, 0.22, 0.33, 0.44],
              "rowSubtitleSelected": [0.11, 0.22, 0.33, 0.44],
              "rowMeta": [0.11, 0.22, 0.33, 0.44],
              "rowMetaSelected": [0.11, 0.22, 0.33, 0.44],
              "selectionFill": [0.11, 0.22, 0.33, 0.44],
              "selectionStroke": [0.11, 0.22, 0.33, 0.44],
              "hairline": [0.11, 0.22, 0.33, 0.44],
              "hairlineThickness": 2,
              "searchIcon": [0.11, 0.22, 0.33, 0.44],
              "emptyIcon": [0.11, 0.22, 0.33, 0.44],
              "emptyTitle": [0.11, 0.22, 0.33, 0.44],
              "inputText": [0.11, 0.22, 0.33, 0.44],
              "inputPlaceholder": [0.11, 0.22, 0.33, 0.44],
              "inputCaret": [0.11, 0.22, 0.33, 0.44],
              "inputSelectionFill": [0.11, 0.22, 0.33, 0.44],
              "inputSelectionText": [0.11, 0.22, 0.33, 0.44],
              "hintKey": [0.11, 0.22, 0.33, 0.44],
              "hintText": [0.11, 0.22, 0.33, 0.44],
              "hintKeyFill": [0.11, 0.22, 0.33, 0.44],
              "warning": [0.11, 0.22, 0.33, 0.44]
            },
            "input": {"height": 34, "style": {"size": 21, "weight": "regular"}},
            "search": {
              "headerHeight": 70,
              "horizontalPadding": 24,
              "spacing": 14,
              "iconSymbol": "magnifyingglass.circle",
              "iconStyle": {"size": 22, "weight": "bold"}
            },
            "results": {
              "list": {"horizontalPadding": 12, "topPadding": 8, "bottomPadding": 10},
              "sectionHeader": {
                "style": {"size": 12, "weight": "bold"},
                "tracking": 1.2,
                "leadingPadding": 14,
                "firstTopPadding": 6,
                "topPadding": 14,
                "bottomPadding": 6
              },
              "row": {
                "height": 46,
                "cornerRadius": 12,
                "horizontalPadding": 12,
                "spacing": 14,
                "textSpacing": 2,
                "titleStyle": {"size": 16, "weight": "semibold"},
                "subtitleStyle": {"size": 12, "weight": "medium"},
                "metaStyle": {"size": 12, "weight": "bold"},
                "selectionStrokeWidth": 2
              },
              "empty": {
                "spacing": 10,
                "horizontalPadding": 26,
                "iconSymbol": "questionmark.circle",
                "iconStyle": {"size": 28, "weight": "bold"},
                "titleStyle": {"size": 16, "weight": "semibold"},
                "hintStyle": {"size": 13, "weight": "medium"}
              }
            },
            "footer": {
              "height": 40,
              "horizontalPadding": 20,
              "spacing": 16,
              "minimumSpacer": 10,
              "badge": {
                "spacing": 6,
                "keyStyle": {"size": 12, "weight": "bold"},
                "keyHorizontalPadding": 6,
                "keyVerticalPadding": 2,
                "keyCornerRadius": 5,
                "textStyle": {"size": 12, "weight": "regular"}
              },
              "warning": {
                "iconSymbol": "exclamationmark.triangle",
                "iconStyle": {"size": 11, "weight": "bold"},
                "textStyle": {"size": 12, "weight": "regular"},
                "spacing": 6
              }
            },
            "argument": {
              "headerHeight": 70,
              "headerHorizontalPadding": 24,
              "headerSpacing": 14,
              "bodyHorizontalPadding": 28,
              "bodyTopPadding": 24,
              "bodyBottomPadding": 22,
              "titleStyle": {"size": 28, "weight": "semibold"},
              "promptStyle": {"size": 15, "weight": "medium"},
              "promptTopPadding": 8,
              "spacerMinLength": 18,
              "feedback": {
                "infoSymbol": "info.circle.fill",
                "infoStyle": {"size": 14, "weight": "semibold"},
                "infoTextStyle": {"size": 14, "weight": "semibold"},
                "infoSpacing": 10,
                "infoVerticalPadding": 6,
                "cardIconStyle": {"size": 15, "weight": "bold"},
                "cardTextStyle": {"size": 16, "weight": "medium"},
                "cardTrailingStyle": {"size": 12, "weight": "regular"},
                "cardSpacing": 12,
                "cardTrailingSpacing": 10,
                "cardHorizontalPadding": 16,
                "cardVerticalPadding": 14,
                "cardCornerRadius": 14,
                "cardFillOpacity": 0.2,
                "cardStrokeOpacity": 0.4,
                "cardStrokeWidth": 2,
                "validSymbol": "checkmark.circle",
                "invalidSymbol": "xmark.circle",
                "validColor": "#33CC88FF",
                "invalidColor": "#FF6655FF",
                "textColor": [0.9, 0.9, 0.9, 1],
                "trailingColor": [0.5, 0.5, 0.5, 1]
              }
            },
            "onboarding": {
              "horizontalPadding": 36,
              "iconSize": 72,
              "iconCornerRadius": 20,
              "iconSymbol": "rectangle.split.2x1.fill",
              "iconSymbolStyle": {"size": 32, "weight": "bold"},
              "iconGradient": {
                "start": "#FF7A59",
                "end": "#E5484D",
                "from": {"x": 0.2, "y": 0.1},
                "to": {"x": 0.8, "y": 0.9}
              },
              "iconBorder": {"color": "#FFFFFF44", "width": 2},
              "iconShadow": {"color": "#00000088", "radius": 12, "offsetY": 5},
              "titleStyle": {"size": 26, "weight": "semibold"},
              "titleTopPadding": 20,
              "messageStyle": {"size": 15, "weight": "medium"},
              "messageColor": "#CCCCCCFF",
              "messageTopPadding": 10,
              "messageLineSpacing": 3,
              "messageMaxWidth": 480,
              "buttonsTopPadding": 24,
              "buttonSpacing": 14,
              "buttonStyle": {"size": 15, "weight": "bold"},
              "buttonShape": "rounded",
              "buttonCornerRadius": 20,
              "buttonHorizontalPadding": 22,
              "buttonVerticalPadding": 12,
              "primaryButtonTextColor": "#FFFFFFFF",
              "primaryGradient": {
                "start": "#123456",
                "end": "#654321",
                "from": {"x": 0.4, "y": 0},
                "to": {"x": 0.6, "y": 1}
              },
              "primaryBorder": {"color": "#FFFFFF44", "width": 2},
              "primaryShadow": {"color": "#00000066", "radius": 6, "offsetY": 3},
              "secondaryButtonTextColor": "#EEEEEEFF",
              "secondaryButtonFill": "#FFFFFF22",
              "secondaryBorder": {"color": "#FFFFFF33", "width": 2},
              "footnoteTopPadding": 18,
              "footnoteSpacing": 8,
              "footnoteSymbol": "info.circle",
              "footnoteIconStyle": {"size": 12, "weight": "bold"},
              "footnoteTextStyle": {"size": 13, "weight": "regular"},
              "footnoteIconColor": "#FFB340FF",
              "footnoteTextColor": "#DDDDDDFF",
              "footnoteMaxWidth": 480
            },
            "icons": {
              "size": 32,
              "cornerRadiusRatio": 0.3,
              "gradientStartOpacity": 0.9,
              "gradientEndOpacity": 0.6,
              "gradientFrom": {"x": 0.1, "y": 0.2},
              "gradientTo": {"x": 0.9, "y": 0.8},
              "borderColor": "#FFFFFF44",
              "borderWidth": 1.5,
              "symbolScale": 0.5,
              "symbolWeight": "bold",
              "symbolColor": "#FFFFFFFF",
              "shadow": {"color": "#00000055", "radius": 3, "offsetY": 2}
            },
            "commands": {
              "categories": {
                "window": {"symbol": "window.circle", "color": "#11223344"},
                "halves": {"symbol": "rectangle.lefthalf.filled", "color": "#11223344"},
                "edges": {"symbol": "arrow.up", "color": "#11223344"},
                "thirds": {"symbol": "rectangle.split.3x1.fill", "color": "#11223344"},
                "fourths": {"symbol": "square.split.2x1.fill", "color": "#11223344"},
                "quarters": {"symbol": "square.grid.2x2.fill", "color": "#11223344"},
                "sixths": {"symbol": "square.grid.3x2.fill", "color": "#11223344"},
                "displays": {"symbol": "desktopcomputer", "color": "#11223344"},
                "windows": {"symbol": "rectangle.on.rectangle", "color": "#11223344"},
                "spaces": {"symbol": "square.stack.3d.up.fill", "color": "#11223344"},
                "custom": {"symbol": "wand.and.stars.inverse", "color": "#11223344"}
              },
              "calculator": {"symbol": "function", "color": "#123456FF"},
              "web": {"symbol": "network", "color": "#234567FF"},
              "setting": {"symbol": "gear", "color": "#345678FF"},
              "system": {"symbol": "power.circle", "color": "#456789FF"},
              "overrides": {
                "resize-window": {"symbol": "rectangle.dashed", "color": "#010203FF"},
                "move-window": {"symbol": "arrow.up.and.down", "color": "#020304FF"},
                "move-up": {"symbol": "arrow.up", "color": "#030405FF"},
                "move-down": {"symbol": "arrow.down", "color": "#040506FF"},
                "move-left": {"symbol": "arrow.left", "color": "#050607FF"},
                "move-right": {"symbol": "arrow.right", "color": "#060708FF"},
                "left-half": {"symbol": "rectangle.lefthalf.inset.filled", "color": "#070809FF"},
                "my-command": {"symbol": "star", "color": "#08090AFF"}
              }
            }
          }
        }
        """#
        let first = decodeConfig(json)
        #expect(first.warnings.isEmpty, "unexpected warnings: \(first.warnings)")
        let config = try #require(first.config)

        let encoded = ConfigCodec.encode(config)
        #expect(encoded.last == 0x0A)
        #expect(ConfigCodec.encode(config) == encoded)
        let object = try #require(
            try JSONSerialization.jsonObject(with: encoded, options: [.fragmentsAllowed]) as? [String: Any]
        )
        #expect(object["design"] != nil)

        let decoded = ConfigCodec.decode(encoded)
        #expect(decoded.warnings.isEmpty, "unexpected round-trip warnings: \(decoded.warnings)")
        #expect(decoded.config == config)
        let roundTripped = try #require(decoded.config)
        #expect(ConfigCodec.encode(roundTripped) == encoded)

        let design = config.design
        #expect(design.panel.width == 640)
        #expect(!design.panel.shadow)
        #expect(design.onboarding.buttonShape == .rounded)
        #expect(design.results.row.textSpacing == 2)
        #expect(design.commands.system.symbol == "power.circle")
        #expect(colorIs(design.commands.system.color, 0x45 / 255.0, 0x67 / 255.0, 0x89 / 255.0, 1))
        #expect(design.commands.overrides.count == 8)
    }

    @Test func configEditingAndCopiesPreserveDesignValueSemantics() throws {
        let originalConfig = try decodedConfig(#"""
        {
          "design": {
            "panel": {"width": 600, "shadow": false},
            "palette": {"warning": "#FF0000"},
            "commands": {"categories": {"halves": {"color": "#22D3EE"}}}
          }
        }
        """#)
        let originalDesign = originalConfig.design
        #expect(originalConfig.design.panel.width == 600)
        #expect(!originalConfig.design.panel.shadow)

        let notes = Fixture.custom("notes-corner", title: "Notes Corner")
        let hotkeyResult = try #require(
            try? ConfigEditing.apply(.setHotkey(.optionShiftSpace), to: originalConfig).get()
        )
        #expect(hotkeyResult.hotkey == .optionShiftSpace)
        #expect(hotkeyResult.design == originalDesign)

        let halfResult = try #require(
            try? ConfigEditing.apply(.setHalfRepeat(.cycle), to: originalConfig).get()
        )
        #expect(halfResult.halfRepeat == .cycle)
        #expect(halfResult.design == originalDesign)

        let upsertResult = try #require(
            try? ConfigEditing.apply(
                .upsertCustomCommand(notes, replacing: nil),
                to: originalConfig
            ).get()
        )
        #expect(upsertResult.customCommands == [notes])
        #expect(upsertResult.design == originalDesign)

        let deleteResult = try #require(
            try? ConfigEditing.apply(.deleteCustomCommand(notes.id), to: upsertResult).get()
        )
        #expect(deleteResult.customCommands.isEmpty)
        #expect(deleteResult.design == originalDesign)

        let otherDesign = try decodedConfig(#"""
        {"design":{"panel":{"width":700}}}
        """#).design
        let first = originalConfig
        var second = first
        second.design = otherDesign
        #expect(first.design == originalDesign)
        #expect(second.design == otherDesign)
        #expect(second.design != first.design)

        var third = first
        third.hotkey = .controlSpace
        #expect(third.design == originalDesign)
        #expect(first.hotkey == originalConfig.hotkey)
        #expect(third.hotkey == .controlSpace)
    }
}
