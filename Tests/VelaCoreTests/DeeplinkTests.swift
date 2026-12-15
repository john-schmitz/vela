import CoreGraphics
import Foundation
import Testing
import VelaCore

@Suite("Deeplinks")
struct DeeplinkTests {
    private let malformedMessage = "Malformed Vela link. Try vela://launcher, vela://run, vela://resize, or vela://move."

    private func parse(_ string: String) -> Result<Deeplink, DeeplinkError> {
        DeeplinkParser.parse(Fixture.url(string))
    }

    private func expectSuccess(_ string: String, _ expected: Deeplink) {
        switch parse(string) {
        case .success(let deeplink):
            #expect(deeplink == expected, "url \(string)")
        case .failure(let error):
            Issue.record("Expected \(expected), got error '\(error.message)' for \(string)")
        }
    }

    private func expectFailure(_ string: String, _ message: String) {
        switch parse(string) {
        case .success(let deeplink):
            Issue.record("Expected failure '\(message)', got \(deeplink) for \(string)")
        case .failure(let error):
            #expect(error.message == message, "url \(string)")
        }
    }

    @Test func launcherAcceptsOptionalQueryAndCaseInsensitiveSchemeAndHost() {
        expectSuccess("vela://launcher", .launcher(query: nil))
        expectSuccess("vela://launcher/", .launcher(query: nil))
        expectSuccess("vela://launcher?query=left", .launcher(query: "left"))
        expectSuccess("vela://launcher?query=left%20half", .launcher(query: "left half"))
        expectSuccess("vela://launcher?query=", .launcher(query: ""))
        expectSuccess("VELA://LAUNCHER?query=x", .launcher(query: "x"))
        expectSuccess("Vela://Launcher", .launcher(query: nil))
    }

    @Test func runParsesCommandAndOptionalArgumentPresence() {
        expectSuccess("vela://run?command=left-half", .run(command: .leftHalf, argument: nil))
        expectSuccess("vela://run?command=resize-window&arg=1920x1080", .run(command: .resizeWindow, argument: "1920x1080"))
        expectSuccess("vela://run?command=resize-window&arg=1920%20x%201080", .run(command: .resizeWindow, argument: "1920 x 1080"))
        expectSuccess("vela://run?command=left-half&arg=", .run(command: .leftHalf, argument: ""))
        expectSuccess("vela://run?command=left-half&arg", .run(command: .leftHalf, argument: ""))
        expectSuccess("vela://run?command=notes-corner", .run(command: Fixture.id("notes-corner"), argument: nil))
        expectSuccess("vela://RUN?command=left-half", .run(command: .leftHalf, argument: nil))
        expectSuccess("vela://run?command=left-half&arg=100%2C100", .run(command: .leftHalf, argument: "100,100"))
    }

    @Test func resizeAndMoveNormalizeIntoRunInvocations() {
        expectSuccess("vela://resize?width=1920&height=1080", .run(command: .resizeWindow, argument: "1920x1080"))
        expectSuccess("vela://resize?height=1080&width=1920", .run(command: .resizeWindow, argument: "1920x1080"))
        expectSuccess("vela://resize?width=1&height=100000", .run(command: .resizeWindow, argument: "1x100000"))
        expectSuccess("vela://resize?width=0010&height=0020", .run(command: .resizeWindow, argument: "10x20"))

        expectSuccess("vela://move?x=-100&y=50", .run(command: .moveWindow, argument: "-100,50"))
        expectSuccess("vela://move?x=100&y=100", .run(command: .moveWindow, argument: "100,100"))
        expectSuccess("vela://move?y=50&x=-100", .run(command: .moveWindow, argument: "-100,50"))
        expectSuccess("vela://move?x=%2B10&y=0", .run(command: .moveWindow, argument: "10,0"))
        expectSuccess("vela://move?x=-0&y=0", .run(command: .moveWindow, argument: "0,0"))
        expectSuccess("vela://move?x=100000&y=-100000", .run(command: .moveWindow, argument: "100000,-100000"))
    }

    @Test func unsupportedSchemesReportLowercasedScheme() {
        expectFailure(
            "https://example.com",
            "Unsupported URL scheme 'https'. Vela links start with vela://."
        )
        expectFailure(
            "HTTPS://example.com",
            "Unsupported URL scheme 'https'. Vela links start with vela://."
        )
        expectFailure(
            "ftp://vela/launcher",
            "Unsupported URL scheme 'ftp'. Vela links start with vela://."
        )
    }

    @Test func unknownHostsReportFullGuidance() {
        expectFailure(
            "vela://foo",
            "Unknown Vela link 'vela://foo'. Try vela://launcher, vela://run, vela://resize, or vela://move."
        )
        expectFailure(
            "vela://FOO/",
            "Unknown Vela link 'vela://foo'. Try vela://launcher, vela://run, vela://resize, or vela://move."
        )
        expectFailure(
            "vela://maximize",
            "Unknown Vela link 'vela://maximize'. Try vela://launcher, vela://run, vela://resize, or vela://move."
        )
        expectFailure(
            "vela://run?command=left-half&extra=1",
            "Unknown link parameter 'extra'."
        )
    }

    @Test func malformedPathsAndMissingHostsAreRejected() {
        expectFailure("vela://run/extra?command=left-half", malformedMessage)
        expectFailure("vela://launcher/extra", malformedMessage)
        expectFailure("vela:launcher", malformedMessage)
        expectFailure("vela:///run?command=left-half", malformedMessage)
        expectFailure("vela://", malformedMessage)
    }

    @Test func unknownAndDuplicateParametersAreRejected() {
        expectFailure("vela://launcher?foo=1", "Unknown link parameter 'foo'.")
        expectFailure("vela://launcher?query=a&query=b", "Link parameter 'query' appears more than once.")
        expectFailure("vela://launcher?foo=1&foo=2", "Unknown link parameter 'foo'.")
        expectFailure("vela://run?command=left-half&query=x", "Unknown link parameter 'query'.")
        expectFailure("vela://run?command=a&command=b", "Link parameter 'command' appears more than once.")
        expectFailure("vela://run?command=left-half&arg=a&arg=b", "Link parameter 'arg' appears more than once.")
        expectFailure("vela://resize?width=100&height=200&foo=1", "Unknown link parameter 'foo'.")
        expectFailure("vela://resize?width=100&width=200&height=300", "Link parameter 'width' appears more than once.")
        expectFailure("vela://resize?width=100&height=200&arg=10x10", "Unknown link parameter 'arg'.")
        expectFailure("vela://move?x=1&y=2&foo=3", "Unknown link parameter 'foo'.")
        expectFailure("vela://move?x=1&x=2&y=3", "Link parameter 'x' appears more than once.")
    }

    @Test func runRequiresNonBlankCommandAndValidSyntax() {
        let missing = "vela://run needs a command, for example vela://run?command=left-half."
        expectFailure("vela://run", missing)
        expectFailure("vela://run?arg=10x10", missing)
        expectFailure("vela://run?command=", missing)
        expectFailure("vela://run?command=%20%20", missing)
        expectFailure("vela://run?command=Left%20Half", "Invalid command id 'Left Half'.")
        expectFailure("vela://run?command=left_half", "Invalid command id 'left_half'.")
        expectFailure("vela://run?command=-left", "Invalid command id '-left'.")
        expectFailure("vela://run?command=left-", "Invalid command id 'left-'.")
        expectSuccess("vela://run?command=does-not-exist", .run(command: Fixture.id("does-not-exist"), argument: nil))
    }

    @Test func resizeValidationMessagesAndPrecedence() {
        let missing = "vela://resize needs width and height, for example vela://resize?width=1920&height=1080."
        let widthMessage = "Width must be a positive whole number of points."
        let heightMessage = "Height must be a positive whole number of points."
        expectFailure("vela://resize", missing)
        expectFailure("vela://resize?width=100", missing)
        expectFailure("vela://resize?height=100", missing)
        expectFailure("vela://resize?width=0&height=100", widthMessage)
        expectFailure("vela://resize?width=-5&height=100", widthMessage)
        expectFailure("vela://resize?width=abc&height=100", widthMessage)
        expectFailure("vela://resize?width=19.5&height=100", widthMessage)
        expectFailure("vela://resize?width=100001&height=100", widthMessage)
        expectFailure("vela://resize?width=999999999999999999999&height=100", widthMessage)
        expectFailure("vela://resize?width=&height=100", widthMessage)
        expectFailure("vela://resize?width=%2B100&height=100", widthMessage)
        expectFailure("vela://resize?width=100&height=0", heightMessage)
        expectFailure("vela://resize?width=100&height=abc", heightMessage)
        expectFailure("vela://resize?width=100&height=100001", heightMessage)
        expectFailure("vela://resize?width=0&height=0", widthMessage)
        expectFailure("vela://resize?width=abc&height=0", widthMessage)
    }

    @Test func moveValidationMessagesAndPrecedence() {
        let missing = "vela://move needs x and y, for example vela://move?x=100&y=100."
        let xMessage = "x must be a whole number (negative values are allowed)."
        let yMessage = "y must be a whole number (negative values are allowed)."
        expectFailure("vela://move", missing)
        expectFailure("vela://move?x=100", missing)
        expectFailure("vela://move?y=100", missing)
        expectFailure("vela://move?x=1.5&y=0", xMessage)
        expectFailure("vela://move?x=abc&y=0", xMessage)
        expectFailure("vela://move?x=0x10&y=0", xMessage)
        expectFailure("vela://move?x=100001&y=0", xMessage)
        expectFailure("vela://move?x=-100001&y=0", xMessage)
        expectFailure("vela://move?x=999999999999999999999&y=0", xMessage)
        expectFailure("vela://move?x=&y=0", xMessage)
        expectFailure("vela://move?x=0&y=1.5", yMessage)
        expectFailure("vela://move?x=0&y=abc", yMessage)
        expectFailure("vela://move?x=0&y=100001", yMessage)
        expectFailure("vela://move?x=0&y=-100001", yMessage)
        expectFailure("vela://move?x=0&y=", yMessage)
    }
}
