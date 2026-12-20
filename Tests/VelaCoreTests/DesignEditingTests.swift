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

    @Test func searchSceneUsesCustomAndDisabledCommandsFromConfig() throws {
        let custom = CustomCommand(
            id: try #require(CommandID("left-custom-preview")),
            title: "Left Custom Preview",
            frame: CustomFrame(
                x: .fraction(0, offset: 0),
                y: .fraction(0, offset: 0),
                width: .pixels(400),
                height: .pixels(300)
            )
        )
        let config = Config(customCommands: [custom], disabledCommands: [.leftHalf])

        let defaultView = DesignLabScenes.view(for: .search)
        let configuredView = DesignLabScenes.view(for: .search, config: config)
        let defaultSearch = try searchContent(defaultView)
        let configuredSearch = try searchContent(configuredView)
        let defaultIDs = defaultSearch.sections.flatMap(\.rows).map(\.id)
        let configuredRows = configuredSearch.sections.flatMap(\.rows)
        let configuredIDs = configuredRows.map(\.id)

        #expect(defaultIDs.contains(.command(.leftHalf)))
        #expect(!defaultIDs.contains(.command(custom.id)))
        #expect(!configuredIDs.contains(.command(.leftHalf)))
        #expect(configuredIDs.contains(.command(custom.id)))
        #expect(configuredRows.contains { $0.title == custom.title })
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

    private func searchContent(_ view: LauncherView) throws -> SearchView {
        guard case .search(let search) = view.content else {
            Issue.record("expected search content, got \(view.content)")
            throw SearchContentError()
        }
        return search
    }

    private struct SearchContentError: Error {}
}
