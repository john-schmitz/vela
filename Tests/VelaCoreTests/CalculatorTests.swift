import Foundation
import Testing
import VelaCore

@Suite("Calculator")
struct CalculatorTests {
    @Test func evaluatesPrecedenceParenthesesAndUnary() {
        #expect(Calculator.evaluate("2+3*4") == "14")
        #expect(Calculator.evaluate("2*3+4") == "10")
        #expect(Calculator.evaluate("2+8/2") == "6")
        #expect(Calculator.evaluate("(2+3)*4") == "20")
        #expect(Calculator.evaluate("2*(3+(4-1))") == "12")
        #expect(Calculator.evaluate("-3+5") == "2")
        #expect(Calculator.evaluate("2*-3") == "-6")
        #expect(Calculator.evaluate("3--2") == "5")
        #expect(Calculator.evaluate("-(2+3)") == "-5")
        #expect(Calculator.evaluate("--5+1") == "6")
        #expect(Calculator.evaluate("+5-2") == "3")
        #expect(Calculator.evaluate("  2 + 2  ") == "4")
    }

    @Test func powerIsRightAssociativeAndUnaryBindsLooserThanPower() {
        #expect(Calculator.evaluate("2^3^2") == "512")
        #expect(Calculator.evaluate("-2^2") == "-4")
        #expect(Calculator.evaluate("2^-2") == "0.25")
        #expect(Calculator.evaluate("2^-3^2") == "0.001953125")
        #expect(Calculator.evaluate("(2^3)^2") == "64")
        #expect(Calculator.evaluate("4^0.5") == "2")
    }

    @Test func percentIsPostfixAndDecimalsAreAccepted() {
        #expect(Calculator.evaluate("50%") == "0.5")
        #expect(Calculator.evaluate("100%") == "1")
        #expect(Calculator.evaluate("200*10%") == "20")
        #expect(Calculator.evaluate("50%%") == "0.005")
        #expect(Calculator.evaluate(".5*4") == "2")
        #expect(Calculator.evaluate("5.*2") == "10")
        #expect(Calculator.evaluate("12.5/2") == "6.25")
        #expect(Calculator.evaluate("= .5 + .25") == "0.75")
    }

    @Test func leadingEqualsForcesCalculationMode() {
        #expect(Calculator.evaluate("=42") == "42")
        #expect(Calculator.evaluate("= -5") == "-5")
        #expect(Calculator.evaluate(" = 2+2 ") == "4")
        #expect(Calculator.evaluate("=1/2") == "0.5")
        #expect(Calculator.evaluate("=") == nil)
        #expect(Calculator.evaluate("=   ") == nil)
        #expect(Calculator.evaluate("==5") == nil)
        #expect(Calculator.evaluate("=hello") == nil)
    }

    @Test func rejectsNonCalculationsAndMalformedInput() {
        #expect(Calculator.evaluate("") == nil)
        #expect(Calculator.evaluate("   ") == nil)
        #expect(Calculator.evaluate("42") == nil)
        #expect(Calculator.evaluate("-5") == nil)
        #expect(Calculator.evaluate("5.") == nil)
        #expect(Calculator.evaluate(".5") == nil)
        #expect(Calculator.evaluate("hello") == nil)
        #expect(Calculator.evaluate("2+2 abc") == nil)
        #expect(Calculator.evaluate("1,000+1") == nil)
        #expect(Calculator.evaluate("1e3+1") == nil)
        #expect(Calculator.evaluate("2+") == nil)
        #expect(Calculator.evaluate("*2") == nil)
        #expect(Calculator.evaluate("()") == nil)
        #expect(Calculator.evaluate("(2+3") == nil)
        #expect(Calculator.evaluate("2+3)") == nil)
        #expect(Calculator.evaluate("2 3") == nil)
        #expect(Calculator.evaluate("2(3)") == nil)
        #expect(Calculator.evaluate("2..3+1") == nil)
        #expect(Calculator.evaluate(".+1") == nil)
        #expect(Calculator.evaluate("2+3=") == nil)
    }

    @Test func rejectsDivisionByZeroAndNonFiniteResults() {
        #expect(Calculator.evaluate("1/0") == nil)
        #expect(Calculator.evaluate("0/0") == nil)
        #expect(Calculator.evaluate("1/(2-2)") == nil)
        #expect(Calculator.evaluate("0^-1") == nil)
        #expect(Calculator.evaluate("10^400") == nil)
        #expect(Calculator.evaluate("(-1)^0.5") == nil)
        #expect(Calculator.evaluate("(10^200)*(10^200)") == nil)
    }

    @Test func rejectsDeeplyNestedOrOversizedExpressionsWithoutCrashing() {
        let nested = String(repeating: "(", count: 6000) + "1" + String(repeating: ")", count: 6000)
        #expect(Calculator.evaluate(nested) == nil)
        let moderateNesting = String(repeating: "(", count: 40) + "1" + String(repeating: ")", count: 40)
        #expect(Calculator.evaluate(moderateNesting) == nil)
        let allowedNesting = String(repeating: "(", count: 20) + "1" + String(repeating: ")", count: 20)
        #expect(Calculator.evaluate(allowedNesting) == "1")
        let unaryChain = "=" + String(repeating: "-", count: 500) + "5"
        #expect(Calculator.evaluate(unaryChain) == nil)
        let longSum = (1...300).map(String.init).joined(separator: "+")
        #expect(Calculator.evaluate(longSum) == nil)
    }

    @Test func formatsResultsWithPOSIXLocaleAndRoundingRules() {
        #expect(Calculator.evaluate("1/3") == "0.3333333333")
        #expect(Calculator.evaluate("2/3") == "0.6666666667")
        #expect(Calculator.evaluate("0.1+0.2") == "0.3")
        #expect(Calculator.evaluate("2^10") == "1024")
        #expect(Calculator.evaluate("1-1") == "0")
        #expect(Calculator.evaluate("0-0") == "0")
        #expect(Calculator.evaluate("0*5") == "0")
        #expect(Calculator.evaluate("=1.0000000001") == "1")
        #expect(Calculator.evaluate("=1.00000001") == "1.00000001")
        #expect(Calculator.evaluate("=0.0000000001") == "0")
        #expect(Calculator.evaluate("=999999999999999") == "999999999999999")
        #expect(Calculator.evaluate("=999999999999999.5") == "999999999999999.5")
        #expect(Calculator.evaluate("1-1.0000000005") == "0")
        #expect(Calculator.evaluate("=5.10") == "5.1")
    }
}
