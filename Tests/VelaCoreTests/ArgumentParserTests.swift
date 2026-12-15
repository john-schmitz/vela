import CoreGraphics
import Foundation
import Testing
import VelaCore

@Suite("Argument parser")
struct ArgumentParserTests {
    private let sizeShape = "Enter width and height, for example 1920x1080."
    private let sizePositive = "Width and height must be positive whole numbers."
    private let sizeLimit = "Width and height must be at most 100000."
    private let positionShape = "Enter x and y, for example 100,100."
    private let positionRange = "x and y must be between -100000 and 100000."

    private func parseSize(_ text: String) -> Result<ArgumentValue, ArgumentError> {
        ArgumentParser.parse(text, as: .size)
    }

    private func parsePosition(_ text: String) -> Result<ArgumentValue, ArgumentError> {
        ArgumentParser.parse(text, as: .position)
    }

    private func expectSuccess(_ result: Result<ArgumentValue, ArgumentError>, _ expected: ArgumentValue) {
        switch result {
        case .success(let value):
            #expect(value == expected)
        case .failure(let error):
            Issue.record("Expected success, got failure: \(error.message)")
        }
    }

    private func expectFailure(_ result: Result<ArgumentValue, ArgumentError>, _ message: String) {
        switch result {
        case .success(let value):
            Issue.record("Expected failure '\(message)', got success: \(value)")
        case .failure(let error):
            #expect(error.message == message)
        }
    }

    @Test func sizeParsesEverySeparatorAndWhitespaceRun() {
        expectSuccess(parseSize("1920x1080"), .size(width: 1920, height: 1080))
        expectSuccess(parseSize("1920X1080"), .size(width: 1920, height: 1080))
        expectSuccess(parseSize("1920×1080"), .size(width: 1920, height: 1080))
        expectSuccess(parseSize("1920,1080"), .size(width: 1920, height: 1080))
        expectSuccess(parseSize("1920 1080"), .size(width: 1920, height: 1080))
        expectSuccess(parseSize("  1920 x 1080  "), .size(width: 1920, height: 1080))
        expectSuccess(parseSize("1920   1080"), .size(width: 1920, height: 1080))
        expectSuccess(parseSize("\t1440\n900 "), .size(width: 1440, height: 900))
        expectSuccess(parseSize("1920x 1080"), .size(width: 1920, height: 1080))
        expectSuccess(parseSize("1920 , 1080"), .size(width: 1920, height: 1080))
    }

    @Test func sizeParsesLeadingZerosAndLimits() {
        expectSuccess(parseSize("0010x0020"), .size(width: 10, height: 20))
        expectSuccess(parseSize("1x1"), .size(width: 1, height: 1))
        expectSuccess(parseSize("100000x100000"), .size(width: 100000, height: 100000))
        expectSuccess(parseSize("0000000001x100000"), .size(width: 1, height: 100000))
    }

    @Test func sizeRejectsWrongCountOrNonDigitTokens() {
        for text in ["", "   ", "1920", "1920x", "x1080", "1920x1080x1", "1 2 3", "19.5x10", "-100x200", "+100x200", "abc", "1920xabc", "1,920x1,080", "1e3x500"] {
            expectFailure(parseSize(text), sizeShape)
        }
    }

    @Test func sizeRejectsZeroBeforeCheckingTheLimit() {
        expectFailure(parseSize("0x1080"), sizePositive)
        expectFailure(parseSize("1920x0"), sizePositive)
        expectFailure(parseSize("0x0"), sizePositive)
        expectFailure(parseSize("0x200000"), sizePositive)
        expectFailure(parseSize("000000x5"), sizePositive)
    }

    @Test func sizeRejectsValuesAboveLimitAndHugeDigitsWithoutOverflow() {
        expectFailure(parseSize("100001x10"), sizeLimit)
        expectFailure(parseSize("10x100001"), sizeLimit)
        expectFailure(parseSize("999999999999999999999999x10"), sizeLimit)
        expectFailure(parseSize("10x999999999999999999999999999"), sizeLimit)
        expectFailure(parseSize("000100001x10"), sizeLimit)
    }

    @Test func positionParsesSignedTokensSeparatorsAndLimits() {
        expectSuccess(parsePosition("100,100"), .position(x: 100, y: 100))
        expectSuccess(parsePosition("100 100"), .position(x: 100, y: 100))
        expectSuccess(parsePosition("-100,-50"), .position(x: -100, y: -50))
        expectSuccess(parsePosition("+10, +20"), .position(x: 10, y: 20))
        expectSuccess(parsePosition("  -100 , 50 "), .position(x: -100, y: 50))
        expectSuccess(parsePosition("-0,0"), .position(x: 0, y: 0))
        expectSuccess(parsePosition("-100000,100000"), .position(x: -100000, y: 100000))
        expectSuccess(parsePosition("100000  -100000"), .position(x: 100000, y: -100000))
        expectSuccess(parsePosition("007, -008"), .position(x: 7, y: -8))
    }

    @Test func positionRejectsWrongCountOrMalformedTokens() {
        for text in ["", "   ", "100", "100,", ",100", "100,100,100", "1.5,2", "abc,def", "- 5,10", "-,10", "+,5", "+-5,10", "100;100", "1e2,50", "100 100 100"] {
            expectFailure(parsePosition(text), positionShape)
        }
    }

    @Test func positionRejectsOutOfRangeAndHugeValuesWithoutOverflow() {
        expectFailure(parsePosition("100001,0"), positionRange)
        expectFailure(parsePosition("0,-100001"), positionRange)
        expectFailure(parsePosition("-100001,5"), positionRange)
        expectFailure(parsePosition("999999999999999999999999,0"), positionRange)
        expectFailure(parsePosition("0,-99999999999999999999999999"), positionRange)
    }

    @Test func argumentValuesExposeRulesAndPreviews() {
        let size = ArgumentValue.size(width: 1920, height: 1080)
        #expect(size.rule == .size(width: 1920, height: 1080))
        #expect(size.preview == "1920 × 1080")

        let position = ArgumentValue.position(x: 100, y: 100)
        #expect(position.rule == .position(x: 100, y: 100))
        #expect(position.preview == "100, 100")

        #expect(ArgumentValue.position(x: -100, y: -50).preview == "-100, -50")
        #expect(ArgumentValue.size(width: 1, height: 100000).preview == "1 × 100000")
    }

    @Test func feedbackMapsEmptyValidAndInvalid() {
        #expect(ArgumentParser.feedback("", as: .size) == .empty)
        #expect(ArgumentParser.feedback("   \n", as: .position) == .empty)
        #expect(ArgumentParser.feedback("1920x1080", as: .size) == .valid(preview: "1920 × 1080"))
        #expect(ArgumentParser.feedback("100 100", as: .position) == .valid(preview: "100, 100"))
        #expect(ArgumentParser.feedback("0x1080", as: .size) == .invalid(sizePositive))
        #expect(ArgumentParser.feedback("abc", as: .position) == .invalid(positionShape))
        #expect(ArgumentParser.feedback("100001,0", as: .position) == .invalid(positionRange))
    }
}
