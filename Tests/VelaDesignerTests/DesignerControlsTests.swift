import Foundation
import Testing
import VelaCore
@testable import VelaDesigner

@MainActor
private final class DesignerControlsTestStore: ConfigPersisting {
    let directoryURL: URL
    let fileURL: URL
    let backupURL: URL
    private let config: Config

    init(config: Config = .default) {
        let directory = URL(fileURLWithPath: "/tmp/vela-designer-controls-tests", isDirectory: true)
        directoryURL = directory
        fileURL = directory.appendingPathComponent("config.json", isDirectory: false)
        backupURL = directory.appendingPathComponent("config.json.bak", isDirectory: false)
        self.config = config
    }

    var displayPath: String { fileURL.path }

    func loadOrCreateDefault() -> (load: ConfigLoad, created: Bool) {
        (ConfigLoad(config: config, warnings: []), false)
    }

    func read() -> Data? { nil }

    func backupBeforeSanitizedWrite() -> ConfigApplyError? { nil }

    func write(_ config: Config) -> ConfigApplyError? { nil }
}

@Suite("Designer color conversion")
struct DesignerColorConversionTests {
    @Test func hexStringFormatsOpaqueColorWithoutAlpha() {
        let color = DesignColor(red: 1, green: 0.5, blue: 0, alpha: 1)

        #expect(DesignerColorConversion.hexString(for: color) == "#FF8000")
    }

    @Test func hexStringFormatsTranslucentColorWithAlpha() {
        let color = DesignColor(red: 0, green: 0.5, blue: 1, alpha: 0.5)

        #expect(DesignerColorConversion.hexString(for: color) == "#0080FF80")
    }

    @Test func hexStringTreatsNearOpaqueAlphaAsOpaque() {
        let color = DesignColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 0.9995)

        #expect(DesignerColorConversion.hexString(for: color) == "#336699")
    }

    @Test func designColorParsesOpaqueAndTranslucentHex() throws {
        let opaque = try #require(DesignerColorConversion.designColor(fromHex: "#FF8000"))
        #expect(abs(opaque.red - 1) <= 1.0 / 255.0)
        #expect(abs(opaque.green - 128.0 / 255.0) <= 1.0 / 255.0)
        #expect(abs(opaque.blue - 0) <= 1.0 / 255.0)
        #expect(opaque.alpha == 1)

        let translucent = try #require(DesignerColorConversion.designColor(fromHex: "#0080FF80"))
        #expect(abs(translucent.red - 0) <= 1.0 / 255.0)
        #expect(abs(translucent.green - 128.0 / 255.0) <= 1.0 / 255.0)
        #expect(abs(translucent.blue - 1) <= 1.0 / 255.0)
        #expect(abs(translucent.alpha - 128.0 / 255.0) <= 1.0 / 255.0)
    }

    @Test func designColorAcceptsLowercaseAndSurroundingWhitespace() throws {
        let parsed = try #require(DesignerColorConversion.designColor(fromHex: "  #ff8000cc\n"))

        #expect(abs(parsed.red - 1) <= 1.0 / 255.0)
        #expect(abs(parsed.green - 128.0 / 255.0) <= 1.0 / 255.0)
        #expect(abs(parsed.blue - 0) <= 1.0 / 255.0)
        #expect(abs(parsed.alpha - 204.0 / 255.0) <= 1.0 / 255.0)
    }

    @Test func designColorRejectsInvalidHexStrings() {
        let invalid = [
            "",
            "   ",
            "FF8000",
            "#",
            "#FF",
            "#FF800",
            "#FF80000",
            "#FF8000000",
            "#GG8000",
            "#FF80 0",
            " #FF8000 #FF8000",
        ]

        for raw in invalid {
            #expect(DesignerColorConversion.designColor(fromHex: raw) == nil, "Expected \(raw) to be rejected")
        }
    }

    @Test func hexRoundTripsWithinOneByte() throws {
        let colors = [
            DesignColor(red: 0, green: 0, blue: 0, alpha: 1),
            DesignColor(red: 1, green: 1, blue: 1, alpha: 1),
            DesignColor(red: 0.2, green: 0.4, blue: 0.6, alpha: 1),
            DesignColor(red: 1, green: 0.6235, blue: 0.0392, alpha: 0.9),
        ]

        for color in colors {
            let hex = DesignerColorConversion.hexString(for: color)
            let parsed = try #require(DesignerColorConversion.designColor(fromHex: hex))
            #expect(abs(parsed.red - color.red) <= 1.0 / 255.0)
            #expect(abs(parsed.green - color.green) <= 1.0 / 255.0)
            #expect(abs(parsed.blue - color.blue) <= 1.0 / 255.0)
            #expect(abs(parsed.alpha - color.alpha) <= 1.0 / 255.0)
        }
    }
}

@Suite("Designer presentation text helpers")
struct DesignerTextPresentationTests {
    @Test func unitSuffixCoversEveryUnit() {
        #expect(DesignerText.unitSuffix(for: .none) == nil)
        #expect(DesignerText.unitSuffix(for: .points) == "pt")
        #expect(DesignerText.unitSuffix(for: .fraction) == "×")
        #expect(DesignerText.unitSuffix(for: .opacity) == "α")
        #expect(DesignerText.unitSuffix(for: .tracking) == "pt")
    }

    @Test func formattedPercentFormatsWholeAndFractionalPercents() {
        #expect(DesignerText.formattedPercent(0) == "0%")
        #expect(DesignerText.formattedPercent(0.5) == "50%")
        #expect(DesignerText.formattedPercent(1) == "100%")
        #expect(DesignerText.formattedPercent(0.125) == "12.5%")
        #expect(DesignerText.formattedPercent(.nan) == "")
    }

    @Test func snapEliminatesSliderFloatingPointNoise() {
        let opacity = DesignerText.snap(0.30000000000000004, step: 0.01, in: 0...1)
        #expect(opacity == 0.3)
        #expect(DesignerText.number(opacity) == "0.3")

        let fraction = DesignerText.snap(0.15000000000000002, step: 0.05, in: -2...2)
        #expect(fraction == 0.15)
        #expect(DesignerText.number(fraction) == "0.15")

        let negativeZero = DesignerText.snap(-0.00000001, step: 0.5, in: -64...64)
        #expect(negativeZero == 0)
        #expect(DesignerText.number(negativeZero) == "0")

        #expect(DesignerText.snap(999, step: 1, in: 0...160) == 160)
        #expect(DesignerText.snap(-50, step: 1, in: 0...160) == 0)
    }
}

@MainActor
@Suite("Designer slider coalescing")
struct DesignerSliderCoalescingTests {
    @Test func sliderDragCoalescesIntoOneUndoStep() throws {
        let model = DesignerModel(store: DesignerControlsTestStore())
        let sizeField = try #require(model.designFields.first { $0.path == "design.input.style.size" })
        #expect(sizeField.presentation.prefersSlider)
        #expect(sizeField.presentation.unit == .points)

        let initial = model.config
        #expect(model.config.design.input.style.size == 22)

        model.beginCoalescingUndo(key: sizeField.path)
        for value in stride(from: 24.0, through: 40.0, by: 4.0) {
            #expect(model.apply(.number(value), to: sizeField))
        }
        model.endCoalescingUndo()

        #expect(model.config.design.input.style.size == 40)
        #expect(model.canUndo)

        model.undo()
        #expect(model.config == initial)
        #expect(model.config.design.input.style.size == 22)
        #expect(!model.canUndo)
        #expect(model.canRedo)

        model.redo()
        #expect(model.config.design.input.style.size == 40)
    }

    @Test func separateSliderDragsRecordSeparateUndoSteps() throws {
        let model = DesignerModel(store: DesignerControlsTestStore())
        let radiusField = try #require(model.designFields.first { $0.path == "design.panel.cornerRadius" })
        let initial = model.config

        model.beginCoalescingUndo(key: radiusField.path)
        #expect(model.apply(.number(24), to: radiusField))
        #expect(model.apply(.number(32), to: radiusField))
        model.endCoalescingUndo()

        model.beginCoalescingUndo(key: radiusField.path)
        #expect(model.apply(.number(40), to: radiusField))
        #expect(model.apply(.number(48), to: radiusField))
        model.endCoalescingUndo()

        model.undo()
        #expect(model.config.design.panel.cornerRadius == 32)
        model.undo()
        #expect(model.config == initial)
        #expect(!model.canUndo)
    }
}

@MainActor
@Suite("Designer compound group previews")
struct DesignerCompoundGroupTests {
    private func fields(inGroup path: String, model: DesignerModel) -> [DesignEditField] {
        model.designFields.filter { field in
            let normalized = field.path.hasPrefix("design.")
                ? String(field.path.dropFirst("design.".count))
                : field.path
            return normalized.split(separator: ".").dropLast().joined(separator: ".") == path
        }
    }

    @Test func resolvesKnownCompoundGroupsFromSchemaFields() throws {
        let model = DesignerModel(store: DesignerControlsTestStore())

        let style = try #require(DesignerCompoundGroupKind.resolve(
            fields: fields(inGroup: "input.style", model: model),
            design: model.config.design
        ))
        #expect(style == .textStyle(size: 22, weight: "medium"))

        let border = try #require(DesignerCompoundGroupKind.resolve(
            fields: fields(inGroup: "panel.border", model: model),
            design: model.config.design
        ))
        let borderWidth = try #require(model.designFields.first { $0.path == "design.panel.border.width" })
        guard case .number(let width) = borderWidth.value(in: model.config.design) else {
            Issue.record("Expected numeric border width")
            return
        }
        if case .stroke(_, let resolvedWidth) = border {
            #expect(resolvedWidth == width)
        } else {
            Issue.record("Expected stroke preview")
        }

        let gradient = try #require(DesignerCompoundGroupKind.resolve(
            fields: fields(inGroup: "onboarding.iconGradient", model: model),
            design: model.config.design
        ))
        let startField = try #require(model.designFields.first { $0.path == "design.onboarding.iconGradient.start" })
        guard case .color(let start) = startField.value(in: model.config.design) else {
            Issue.record("Expected gradient start color")
            return
        }
        if case .gradient(let resolvedStart, _) = gradient {
            #expect(resolvedStart == start)
        } else {
            Issue.record("Expected gradient preview")
        }

        let shadow = try #require(DesignerCompoundGroupKind.resolve(
            fields: fields(inGroup: "onboarding.iconShadow", model: model),
            design: model.config.design
        ))
        let radiusField = try #require(model.designFields.first { $0.path == "design.onboarding.iconShadow.radius" })
        guard case .number(let radius) = radiusField.value(in: model.config.design) else {
            Issue.record("Expected shadow radius")
            return
        }
        if case .shadow(_, let resolvedRadius, _) = shadow {
            #expect(resolvedRadius == radius)
        } else {
            Issue.record("Expected shadow preview")
        }
    }

    @Test func unrelatedFlatGroupHasNoCompoundPreview() {
        let model = DesignerModel(store: DesignerControlsTestStore())

        let preview = DesignerCompoundGroupKind.resolve(
            fields: fields(inGroup: "palette", model: model),
            design: model.config.design
        )

        #expect(preview == nil)
    }
}
