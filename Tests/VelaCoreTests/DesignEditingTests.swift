import Foundation
import Testing
import VelaCore

@Suite("Design editing")
struct DesignEditingTests {
    @Test func descriptorPathsAreNonemptyUniqueAndExcludeDynamicOverrides() {
        let fields = LauncherDesignEditing.fields
        #expect(fields.count > 100)
        #expect(fields.allSatisfy { !$0.path.isEmpty && $0.path.hasPrefix("design.") })
        #expect(fields.allSatisfy { $0.id == $0.path })
        #expect(Set(fields.map(\.path)).count == fields.count)
        #expect(fields.allSatisfy { !$0.path.hasPrefix("design.commands.overrides.") })
        #expect(fields.contains { $0.path == "design.panel.width" })
        #expect(fields.contains { $0.path == "design.onboarding.primaryShadow.offsetY" })
        #expect(fields.contains { $0.path == "design.commands.categories.spaces.symbol" })
    }

    @Test func everyDescriptorReadsAppliesAndRoundTripsThroughConfigCodec() throws {
        for field in LauncherDesignEditing.fields {
            var design = LauncherDesign.default
            let original = field.value(in: design)
            let replacement = try replacementValue(for: field, in: design)

            #expect(field.apply(replacement, to: &design), "apply failed for \(field.path)")
            #expect(field.value(in: design) == replacement, "readback failed for \(field.path)")

            let config = Config(design: design)
            let decoded = ConfigCodec.decode(ConfigCodec.encode(config))
            #expect(decoded.warnings.isEmpty, "warnings for \(field.path): \(decoded.warnings)")
            #expect(decoded.config == config, "round-trip failed for \(field.path)")

            #expect(field.apply(original, to: &design), "restore failed for \(field.path)")
            #expect(design == LauncherDesign.default, "restore did not restore \(field.path)")
        }
    }

    @Test func choicesExposeAllOptionsAndRejectUnknownValues() throws {
        let fields = LauncherDesignEditing.fields
        let choiceFields = fields.filter {
            if case .choice = $0.kind { return true }
            return false
        }
        #expect(!choiceFields.isEmpty)

        for field in choiceFields {
            guard case .choice(let options) = field.kind,
                  case .choice(let current) = field.value(in: .default) else {
                Issue.record("choice metadata mismatch for \(field.path)")
                continue
            }
            #expect(!options.isEmpty, "no options for \(field.path)")
            #expect(Set(options).count == options.count, "duplicate options for \(field.path)")
            #expect(options.contains(current), "current value missing from options for \(field.path)")

            var design = LauncherDesign.default
            #expect(!field.apply(.choice("not-a-valid-choice"), to: &design), "\(field.path)")
            #expect(design == LauncherDesign.default, "\(field.path)")
        }
    }

    @Test func invalidEditCasesNumbersAndSymbolsAreRejected() throws {
        for field in LauncherDesignEditing.fields {
            var design = LauncherDesign.default
            let wrongCase: DesignEditValue
            switch field.kind {
            case .number(let range):
                wrongCase = .flag(true)
                for invalid in [range.lowerBound.nextDown, range.upperBound.nextUp, .infinity, -.infinity, .nan] {
                    #expect(!field.apply(.number(invalid), to: &design), "accepted \(invalid) for \(field.path)")
                    #expect(design == LauncherDesign.default, "mutated \(field.path)")
                }
            case .flag:
                wrongCase = .number(1)
            case .choice:
                wrongCase = .flag(true)
            case .color:
                wrongCase = .symbol("#FFFFFF")
            case .symbol:
                wrongCase = .choice("star")
                for invalid in ["", "   \n", String(repeating: "s", count: 65)] {
                    #expect(!field.apply(.symbol(invalid), to: &design), "accepted invalid symbol for \(field.path)")
                    #expect(design == LauncherDesign.default, "mutated \(field.path)")
                }
            }
            #expect(!field.apply(wrongCase, to: &design), "accepted wrong case for \(field.path)")
            #expect(design == LauncherDesign.default, "wrong case mutated \(field.path)")
        }
    }

    @Test func overrideSparseEditsValidationAndResetRoundTrip() throws {
        let custom = try #require(CommandID("left-custom-preview"))
        let color = DesignColor(red: 0.11, green: 0.22, blue: 0.33, alpha: 0.44)
        var design = LauncherDesign.default

        #expect(LauncherDesignEditing.setOverrideSymbol("  star  ", for: custom, in: &design))
        #expect(design.commands.overrides[custom]?.symbol == "star")
        #expect(design.commands.overrides[custom]?.color == nil)

        #expect(LauncherDesignEditing.setOverrideColor(color, for: custom, in: &design))
        #expect(design.commands.overrides[custom]?.symbol == "star")
        #expect(design.commands.overrides[custom]?.color == color)
        #expect(LauncherDesignEditing.setOverrideColor(nil, for: custom, in: &design))
        #expect(design.commands.overrides[custom]?.symbol == "star")
        #expect(design.commands.overrides[custom]?.color == nil)

        #expect(LauncherDesignEditing.setOverrideSymbol("sparkles", for: .moveUp, in: &design))
        #expect(design.commands.overrides[.moveUp]?.symbol == "sparkles")
        #expect(design.commands.overrides[.moveUp]?.color == LauncherDesign.default.commands.overrides[.moveUp]?.color)
        #expect(LauncherDesignEditing.setOverrideColor(nil, for: .moveUp, in: &design))
        #expect(design.commands.overrides[.moveUp]?.symbol == "sparkles")
        #expect(design.commands.overrides[.moveUp]?.color == LauncherDesign.default.commands.overrides[.moveUp]?.color)

        let config = Config(design: design)
        let decoded = ConfigCodec.decode(ConfigCodec.encode(config))
        #expect(decoded.warnings.isEmpty)
        #expect(decoded.config == config)

        #expect(LauncherDesignEditing.setOverrideSymbol(nil, for: .moveUp, in: &design))
        #expect(design.commands.overrides[.moveUp] == LauncherDesign.default.commands.overrides[.moveUp])
        #expect(LauncherDesignEditing.setOverrideSymbol(nil, for: custom, in: &design))
        #expect(design.commands.overrides[custom]?.symbol == nil)
        #expect(design.commands.overrides[custom]?.color == nil)
        #expect(design.commands.overrides[custom] != nil)

        let clearedConfig = Config(design: design)
        let clearedDecoded = ConfigCodec.decode(ConfigCodec.encode(clearedConfig))
        #expect(clearedDecoded.warnings.isEmpty)
        #expect(clearedDecoded.config == clearedConfig)

        let beforeInvalidEdit = design
        #expect(!LauncherDesignEditing.setOverrideSymbol("   ", for: custom, in: &design))
        #expect(!LauncherDesignEditing.setOverrideSymbol(String(repeating: "s", count: 65), for: .moveUp, in: &design))
        #expect(design == beforeInvalidEdit)

        LauncherDesignEditing.resetOverride(for: .moveUp, in: &design)
        #expect(design.commands.overrides[.moveUp] == LauncherDesign.default.commands.overrides[.moveUp])
        LauncherDesignEditing.resetOverride(for: custom, in: &design)
        #expect(design.commands.overrides[custom] == nil)
        #expect(design == LauncherDesign.default)
    }

    @Test func publicColorInitializerStoresSRGBComponents() {
        let color = DesignColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 0.4)
        #expect(color.red == 0.1)
        #expect(color.green == 0.2)
        #expect(color.blue == 0.3)
        #expect(color.alpha == 0.4)

        let floatColor = DesignColor(red: Float(0.5), green: Float(0.6), blue: Float(0.7), alpha: Float(0.8))
        #expect(floatColor.red == Double(Float(0.5)))
        #expect(floatColor.green == Double(Float(0.6)))
        #expect(floatColor.blue == Double(Float(0.7)))
        #expect(floatColor.alpha == Double(Float(0.8)))
    }

    @Test func sectionsAreDerivedFromSchemaAndPartitionEveryField() {
        let sections = LauncherDesignEditing.sections
        #expect(sections.count == 10)
        #expect(sections.map(\.key) == [
            "panel", "palette", "input", "search", "results",
            "footer", "argument", "onboarding", "icons", "commands",
        ])
        #expect(Set(sections.map(\.key)).count == sections.count)
        #expect(Set(sections.map(\.id)).count == sections.count)
        #expect(sections.allSatisfy { section in
            !section.key.isEmpty
                && !section.title.isEmpty
                && !section.symbol.isEmpty
                && section.path == "design.\(section.key)"
                && section.id == section.key
        })
        #expect(sections.first { $0.key == "commands" }?.title == "Command Styles")
        #expect(sections.first { $0.key == "commands" }?.symbol == "command.square")

        let allFields = LauncherDesignEditing.fields
        let fieldsBySection = sections.map { LauncherDesignEditing.fields(in: $0) }
        #expect(fieldsBySection.allSatisfy { !$0.isEmpty })

        for (section, sectionFields) in zip(sections, fieldsBySection) {
            #expect(sectionFields.allSatisfy { field in
                field.path == section.path || field.path.hasPrefix(section.path + ".")
            }, "field escaped section \(section.key)")
        }

        let flattened = fieldsBySection.flatMap { $0 }
        #expect(flattened.count == allFields.count)
        #expect(Set(flattened.map(\.path)) == Set(allFields.map(\.path)))

        for field in allFields {
            let matchingSections = zip(sections, fieldsBySection).filter { _, sectionFields in
                sectionFields.contains { $0.path == field.path }
            }
            #expect(matchingSections.count == 1, "\(field.path) belongs to \(matchingSections.count) sections")
        }
    }

    @Test func presentationMetadataIsValidForEveryField() throws {
        for field in LauncherDesignEditing.fields {
            let presentation = field.presentation
            #expect(
                !presentation.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                "empty label for \(field.path)"
            )
            switch field.kind {
            case .number(let range):
                #expect(range.lowerBound.isFinite && range.upperBound.isFinite)
                #expect(range.lowerBound < range.upperBound, "invalid range for \(field.path)")
                #expect(presentation.unit != .none, "missing unit for \(field.path)")
                if let step = presentation.step {
                    #expect(step.isFinite && step > 0, "invalid step for \(field.path)")
                }
                if presentation.prefersSlider {
                    #expect(
                        range.lowerBound.isFinite
                            && range.upperBound.isFinite
                            && range.lowerBound < range.upperBound,
                        "slider without valid range for \(field.path)"
                    )
                }
            case .flag, .choice, .color, .symbol:
                #expect(presentation.unit == .none, "unexpected unit for \(field.path)")
                #expect(presentation.step == nil, "unexpected step for \(field.path)")
                #expect(!presentation.prefersSlider, "unexpected slider for \(field.path)")
            }
        }

        let byPath = Dictionary(uniqueKeysWithValues: LauncherDesignEditing.fields.map { ($0.path, $0) })

        let width = try #require(byPath["design.panel.width"])
        #expect(width.presentation.label == "Width")
        #expect(width.presentation.unit == .points)
        #expect(width.presentation.step == 1)
        #expect(!width.presentation.prefersSlider)

        let material = try #require(byPath["design.panel.material"])
        #expect(material.presentation.label == "Material")
        #expect(material.presentation.unit == .none)

        let tracking = try #require(byPath["design.results.sectionHeader.tracking"])
        #expect(tracking.presentation.unit == .tracking)
        #expect(tracking.presentation.step == 0.1)

        let opacity = try #require(byPath["design.argument.feedback.cardFillOpacity"])
        #expect(opacity.presentation.unit == .opacity)
        #expect(opacity.presentation.step == 0.01)
        #expect(opacity.presentation.prefersSlider)

        let fraction = try #require(byPath["design.panel.placement.topFraction"])
        #expect(fraction.presentation.unit == .fraction)
        #expect(fraction.presentation.step == 0.01)
        #expect(fraction.presentation.prefersSlider)

        let font = try #require(byPath["design.results.row.titleStyle.size"])
        #expect(font.presentation.label == "Font Size")
        #expect(font.presentation.step == 0.5)
        #expect(font.presentation.prefersSlider)

        let stroke = try #require(byPath["design.panel.border.width"])
        #expect(stroke.presentation.step == 0.5)
        #expect(stroke.presentation.prefersSlider)

        let symbol = try #require(byPath["design.search.iconSymbol"])
        #expect(symbol.presentation.label == "Icon Symbol")
    }

    @Test func modifiedFieldsAndIsModifiedTrackDeviations() throws {
        var design = LauncherDesign.default
        #expect(LauncherDesignEditing.modifiedFields(in: design).isEmpty)
        for field in LauncherDesignEditing.fields {
            #expect(!LauncherDesignEditing.isModified(field, in: design), "\(field.path)")
        }

        let byPath = Dictionary(uniqueKeysWithValues: LauncherDesignEditing.fields.map { ($0.path, $0) })
        let panelWidth = try #require(byPath["design.panel.width"])
        let panelHeight = try #require(byPath["design.panel.height"])
        let panelShadow = try #require(byPath["design.panel.shadow"])
        let paletteWarning = try #require(byPath["design.palette.warning"])
        let searchSymbol = try #require(byPath["design.search.iconSymbol"])

        #expect(panelWidth.apply(.number(720), to: &design))
        #expect(panelShadow.apply(.flag(false), to: &design))
        #expect(paletteWarning.apply(
            .color(DesignColor(red: 0.9, green: 0.1, blue: 0.2, alpha: 1)),
            to: &design
        ))
        #expect(searchSymbol.apply(.symbol("sparkles"), to: &design))

        let modified = LauncherDesignEditing.modifiedFields(in: design)
        #expect(Set(modified.map(\.path)) == Set([
            panelWidth.path, panelShadow.path, paletteWarning.path, searchSymbol.path,
        ]))
        #expect(LauncherDesignEditing.isModified(panelWidth, in: design))
        #expect(!LauncherDesignEditing.isModified(panelHeight, in: design))
    }

    @Test func resetPrefixAndSectionOnlyAffectMatchingFields() throws {
        var design = LauncherDesign.default
        let byPath = Dictionary(uniqueKeysWithValues: LauncherDesignEditing.fields.map { ($0.path, $0) })
        let panelWidth = try #require(byPath["design.panel.width"])
        let panelHeight = try #require(byPath["design.panel.height"])
        let placementTopFraction = try #require(byPath["design.panel.placement.topFraction"])
        let searchSpacing = try #require(byPath["design.search.spacing"])
        let searchSymbol = try #require(byPath["design.search.iconSymbol"])

        #expect(panelWidth.apply(.number(900), to: &design))
        #expect(panelHeight.apply(.number(600), to: &design))
        #expect(placementTopFraction.apply(.number(0.3), to: &design))
        #expect(searchSpacing.apply(.number(14), to: &design))
        #expect(searchSymbol.apply(.symbol("sparkles"), to: &design))

        let panel = try #require(LauncherDesignEditing.sections.first { $0.key == "panel" })
        let search = try #require(LauncherDesignEditing.sections.first { $0.key == "search" })
        let originalSearch = design.search

        #expect(LauncherDesignEditing.reset(section: panel, in: &design))
        #expect(design.panel == LauncherDesign.default.panel)
        #expect(design.search == originalSearch)
        #expect(Set(LauncherDesignEditing.modifiedFields(in: design).map(\.path)) == Set([
            searchSpacing.path, searchSymbol.path,
        ]))
        #expect(!LauncherDesignEditing.reset(section: panel, in: &design))
        #expect(design.search == originalSearch)

        // A nested prefix only resets descendants of that prefix.
        #expect(LauncherDesignEditing.reset(prefix: "design.search.iconSymbol", in: &design))
        #expect(searchSymbol.value(in: design) == searchSymbol.value(in: .default))
        #expect(searchSpacing.value(in: design) != searchSpacing.value(in: .default))
        #expect(!LauncherDesignEditing.reset(prefix: "design.search.iconSymbol", in: &design))

        #expect(LauncherDesignEditing.reset(section: search, in: &design))
        #expect(design.search == LauncherDesign.default.search)
        #expect(LauncherDesignEditing.modifiedFields(in: design).isEmpty)
        #expect(!LauncherDesignEditing.reset(prefix: "design", in: &design))
        #expect(design == LauncherDesign.default)

        // Command accent overrides reset with their owning section/prefix too.
        let custom = try #require(CommandID("left-custom-preview"))
        #expect(LauncherDesignEditing.setOverrideSymbol("star", for: custom, in: &design))
        #expect(LauncherDesignEditing.setOverrideColor(
            DesignColor(red: 0.1, green: 0.2, blue: 0.3, alpha: 0.4),
            for: .moveUp,
            in: &design
        ))
        let commands = try #require(LauncherDesignEditing.sections.first { $0.key == "commands" })
        #expect(LauncherDesignEditing.reset(section: commands, in: &design))
        #expect(design.commands.overrides == LauncherDesign.default.commands.overrides)
        #expect(design == LauncherDesign.default)
        #expect(!LauncherDesignEditing.reset(section: commands, in: &design))

        #expect(LauncherDesignEditing.setOverrideSymbol("star", for: custom, in: &design))
        #expect(LauncherDesignEditing.reset(prefix: "design.commands.overrides", in: &design))
        #expect(design.commands.overrides == LauncherDesign.default.commands.overrides)
        #expect(!LauncherDesignEditing.reset(prefix: "design.commands.overrides", in: &design))
    }

    @Test func encodeOverridesJSONEncodesOnlyChangesFromFallback() throws {
        let defaultData = LauncherDesignEditing.encodeOverridesJSON(.default)
        let defaultRoot = try #require(
            try JSONSerialization.jsonObject(with: defaultData) as? [String: Any]
        )
        #expect(defaultRoot.isEmpty)

        var design = LauncherDesign.default
        let byPath = Dictionary(uniqueKeysWithValues: LauncherDesignEditing.fields.map { ($0.path, $0) })
        let panelWidth = try #require(byPath["design.panel.width"])
        #expect(panelWidth.apply(.number(760), to: &design))

        let data = LauncherDesignEditing.encodeOverridesJSON(design)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(root.keys) == ["panel"])
        let panel = try #require(root["panel"] as? [String: Any])
        #expect(Set(panel.keys) == ["width"])
        #expect((panel["width"] as? NSNumber)?.doubleValue == 760)

        let decoded = LauncherDesignEditing.decodeOverridesJSON(data)
        #expect(decoded.warnings.isEmpty)
        #expect(decoded.design == design)
    }

    @Test func decodeOverridesJSONAcceptsBareAndWrappedDesigns() throws {
        let bare = Data(#"{"panel":{"width":760}}"#.utf8)
        let bareResult = LauncherDesignEditing.decodeOverridesJSON(bare)
        #expect(bareResult.warnings.isEmpty)
        let bareDesign = try #require(bareResult.design)
        #expect(bareDesign.panel.width == 760)
        #expect(bareDesign.panel.height == LauncherDesign.default.panel.height)

        let wrapped = Data(#"{"hotkey":"controlSpace","design":{"panel":{"width":760, "shadow":false}}}"#.utf8)
        let wrappedResult = LauncherDesignEditing.decodeOverridesJSON(wrapped)
        #expect(wrappedResult.warnings.isEmpty)
        let wrappedDesign = try #require(wrappedResult.design)
        #expect(wrappedDesign.panel.width == 760)
        #expect(wrappedDesign.panel.shadow == false)
        #expect(wrappedDesign.panel.height == LauncherDesign.default.panel.height)
    }

    @Test func decodeOverridesJSONWarnsAndPreservesValidFields() throws {
        let data = Data(#"{"panel":{"width":760,"height":999999,"unknownSetting":true}}"#.utf8)
        let result = LauncherDesignEditing.decodeOverridesJSON(data)
        let design = try #require(result.design)

        #expect(design.panel.width == 760)
        #expect(design.panel.height == LauncherDesign.default.panel.height)
        #expect(result.warnings.contains { $0.path == "design.panel.height" })
        #expect(result.warnings.contains { $0.path == "design.panel.unknownSetting" })
        #expect(result.warnings.count == 2)
    }

    @Test func decodeOverridesJSONRejectsInvalidJSONAndNonObjectRoots() {
        let malformed = LauncherDesignEditing.decodeOverridesJSON(Data("{not valid json".utf8))
        #expect(malformed.design == nil)
        #expect(malformed.warnings.count == 1)
        #expect(malformed.warnings.first?.path == "design")

        let array = LauncherDesignEditing.decodeOverridesJSON(Data("[1, 2, 3]".utf8))
        #expect(array.design == nil)
        #expect(array.warnings.count == 1)
        #expect(array.warnings.first?.path == "design")
    }

    private func replacementValue(for field: DesignEditField, in design: LauncherDesign) throws -> DesignEditValue {
        switch (field.kind, field.value(in: design)) {
        case (.number(let range), .number(let current)):
            #expect(range.contains(current), "current number out of range for \(field.path)")
            return .number(current == range.lowerBound ? range.upperBound : range.lowerBound)
        case (.flag, .flag(let current)):
            return .flag(!current)
        case (.choice(let options), .choice(let current)):
            return .choice(try #require(options.first { $0 != current }, "no alternate choice for \(field.path)"))
        case (.color, .color(let current)):
            let replacement = DesignColor(red: 0.11, green: 0.22, blue: 0.33, alpha: 0.44)
            return .color(current == replacement ? DesignColor(red: 0.55, green: 0.66, blue: 0.77, alpha: 0.88) : replacement)
        case (.symbol, .symbol(let current)):
            return .symbol(current == "star" ? "sparkles" : "star")
        default:
            Issue.record("kind/value mismatch for \(field.path)")
            return field.value(in: design)
        }
    }

}
