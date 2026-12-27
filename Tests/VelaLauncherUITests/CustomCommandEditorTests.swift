import CoreGraphics
import Testing
import VelaCore
@testable import VelaLauncherUI

@Suite("Custom command frame component editing")
struct CustomCommandEditorTests {
    // MARK: - Initialization

    @Test func initializesFractionComponent() {
        let state = ComponentEditorState(component: .fraction(0.25, offset: -12.5))

        #expect(state.unit == .fraction)
        #expect(state.valueText == "0.25")
        #expect(state.offsetText == "-12.5")
    }

    @Test func initializesFractionComponentWithIntegerFormatting() {
        let state = ComponentEditorState(component: .fraction(0.5, offset: 8))

        #expect(state.unit == .fraction)
        #expect(state.valueText == "0.5")
        #expect(state.offsetText == "8")
    }

    @Test func initializesPixelsComponent() {
        let state = ComponentEditorState(component: .pixels(400))

        #expect(state.unit == .pixels)
        #expect(state.valueText == "400")
        #expect(state.offsetText == "0")
    }

    // MARK: - Valid parsing

    @Test func parsesPixelValue() {
        var state = ComponentEditorState(component: .pixels(0))
        state.valueText = "640.5"

        #expect(state.parsed(label: "Width") == .value(.pixels(640.5)))
    }

    @Test func parsesFractionWithEmptyOffsetAsZero() {
        var state = ComponentEditorState(component: .fraction(0.5, offset: 10))
        state.valueText = "0.5"
        state.offsetText = ""

        #expect(state.parsed(label: "X") == .value(.fraction(0.5, offset: 0)))
    }

    @Test func parsesFractionWithWhitespaceOnlyOffsetAsZero() {
        var state = ComponentEditorState(component: .fraction(0.5, offset: 10))
        state.valueText = " 0.25 "
        state.offsetText = "   "

        #expect(state.parsed(label: "Y") == .value(.fraction(0.25, offset: 0)))
    }

    @Test func parsesFractionWithNegativeOffset() {
        var state = ComponentEditorState(component: .fraction(0, offset: 0))
        state.valueText = "0.75"
        state.offsetText = "-20"

        #expect(state.parsed(label: "X") == .value(.fraction(0.75, offset: -20)))
    }

    @Test func parsesFractionWithPositiveOffset() {
        var state = ComponentEditorState(component: .fraction(0, offset: 0))
        state.valueText = "0.5"
        state.offsetText = "12.5"

        #expect(state.parsed(label: "Height") == .value(.fraction(0.5, offset: 12.5)))
    }

    @Test func parsesFractionalPixelAndOffsetValues() {
        var state = ComponentEditorState(component: .pixels(0))
        state.unit = .pixels
        state.valueText = "-12.5"

        #expect(state.parsed(label: "X") == .value(.pixels(-12.5)))

        state.unit = .fraction
        state.valueText = "0.333"
        state.offsetText = "-4.25"

        #expect(state.parsed(label: "Width") == .value(.fraction(0.333, offset: -4.25)))
    }

    // MARK: - Invalid input

    @Test func rejectsNonNumericValue() {
        var state = ComponentEditorState(component: .fraction(0.5, offset: 0))
        state.valueText = "abc"

        #expect(state.parsed(label: "X") == .error("X value must be a finite number."))
    }

    @Test func rejectsEmptyValue() {
        var state = ComponentEditorState(component: .pixels(100))
        state.valueText = "   "

        #expect(state.parsed(label: "Height") == .error("Height value must be a finite number."))
    }

    @Test func rejectsNaNValue() {
        var state = ComponentEditorState(component: .pixels(100))
        state.valueText = "nan"

        #expect(state.parsed(label: "Width") == .error("Width value must be a finite number."))
    }

    @Test func rejectsInfiniteValue() {
        var state = ComponentEditorState(component: .fraction(0.5, offset: 0))
        state.valueText = "inf"

        #expect(state.parsed(label: "Y") == .error("Y value must be a finite number."))
    }

    @Test func rejectsNegativeInfinityValue() {
        var state = ComponentEditorState(component: .pixels(100))
        state.valueText = "-infinity"

        #expect(state.parsed(label: "X") == .error("X value must be a finite number."))
    }

    @Test func rejectsNonNumericOffset() {
        var state = ComponentEditorState(component: .fraction(0.5, offset: 0))
        state.valueText = "0.5"
        state.offsetText = "two"

        #expect(state.parsed(label: "X") == .error("X offset must be a finite number."))
    }

    @Test func rejectsNonFiniteOffset() {
        var state = ComponentEditorState(component: .fraction(0.5, offset: 0))
        state.valueText = "0.5"
        state.offsetText = "nan"

        #expect(state.parsed(label: "Y") == .error("Y offset must be a finite number."))
    }

    @Test func pixelModeIgnoresOffsetText() {
        var state = ComponentEditorState(component: .pixels(100))
        state.valueText = "250"
        state.offsetText = "not a number"

        #expect(state.parsed(label: "Width") == .value(.pixels(250)))
    }

    // MARK: - Helpers

    @Test func parseNumberAcceptsFiniteNumbersOnly() {
        #expect(ComponentEditorState.parseNumber("42") == 42)
        #expect(ComponentEditorState.parseNumber("-12.5") == -12.5)
        #expect(ComponentEditorState.parseNumber("") == nil)
        #expect(ComponentEditorState.parseNumber("nan") == nil)
        #expect(ComponentEditorState.parseNumber("inf") == nil)
        #expect(ComponentEditorState.parseNumber("1e999") == nil)
        #expect(ComponentEditorState.parseNumber("abc") == nil)
    }

    @Test func formatTrimsIntegersAndHandlesNonFiniteValues() {
        #expect(ComponentEditorState.format(400) == "400")
        #expect(ComponentEditorState.format(-20) == "-20")
        #expect(ComponentEditorState.format(0.25) == "0.25")
        #expect(ComponentEditorState.format(.infinity) == "")
        #expect(ComponentEditorState.format(.nan) == "")
    }

    @Test func requestGeneratesUniqueIdentifiers() {
        let first = CustomCommandEditorRequest(original: nil)
        let second = CustomCommandEditorRequest(original: nil)

        #expect(first.id != second.id)
        #expect(first.original == nil)
        #expect(second.original == nil)
    }
}
