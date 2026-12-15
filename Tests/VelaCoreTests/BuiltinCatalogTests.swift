import CoreGraphics
import Foundation
import Testing
import VelaCore

@Suite("Built-in catalog")
struct BuiltinCatalogTests {
    private func fractional(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CommandAction {
        .frame(.fractional(FractionalFrame(x: x, y: y, width: width, height: height)))
    }

    private func expectedCommands() -> [(id: CommandID, title: String, category: CommandCategory, action: CommandAction)] {
        [
            (.toggleFullscreen, "Toggle Fullscreen", .window, .toggleFullscreen),
            (.maximize, "Maximize", .window, fractional(0, 0, 1, 1)),
            (.almostMaximize, "Almost Maximize", .window, .frame(.inset(24))),
            (.maximizeHeight, "Maximize Height", .window, .frame(.maximizeHeight)),
            (.maximizeWidth, "Maximize Width", .window, .frame(.maximizeWidth)),
            (.center, "Center", .window, .frame(.centered(.current))),
            (.reasonableSize, "Reasonable Size", .window, .frame(.centered(.fraction(width: 0.6, height: 0.6, capWidth: 1025, capHeight: 900)))),
            (.makeLarger, "Make Larger", .window, .frame(.grow(fraction: 0.1))),
            (.makeSmaller, "Make Smaller", .window, .frame(.grow(fraction: -0.1))),
            (.restore, "Restore", .window, .restore),
            (.resizeWindow, "Resize Window…", .window, .argument(.size)),
            (.moveWindow, "Move Window…", .window, .argument(.position)),

            (.leftHalf, "Left Half", .halves, .half(.left)),
            (.rightHalf, "Right Half", .halves, .half(.right)),
            (.topHalf, "Top Half", .halves, .half(.top)),
            (.bottomHalf, "Bottom Half", .halves, .half(.bottom)),

            (.moveUp, "Move Up", .edges, .frame(.push(.top))),
            (.moveDown, "Move Down", .edges, .frame(.push(.bottom))),
            (.moveLeft, "Move Left", .edges, .frame(.push(.left))),
            (.moveRight, "Move Right", .edges, .frame(.push(.right))),

            (.firstThird, "First Third", .thirds, fractional(0, 0, 1.0 / 3.0, 1)),
            (.centerThird, "Center Third", .thirds, fractional(1.0 / 3.0, 0, 1.0 / 3.0, 1)),
            (.lastThird, "Last Third", .thirds, fractional(2.0 / 3.0, 0, 1.0 / 3.0, 1)),
            (.firstTwoThirds, "First Two Thirds", .thirds, fractional(0, 0, 2.0 / 3.0, 1)),
            (.centerTwoThirds, "Center Two Thirds", .thirds, fractional(1.0 / 6.0, 0, 2.0 / 3.0, 1)),
            (.lastTwoThirds, "Last Two Thirds", .thirds, fractional(1.0 / 3.0, 0, 2.0 / 3.0, 1)),
            (.topThird, "Top Third", .thirds, fractional(0, 0, 1, 1.0 / 3.0)),
            (.middleThird, "Middle Third", .thirds, fractional(0, 1.0 / 3.0, 1, 1.0 / 3.0)),
            (.bottomThird, "Bottom Third", .thirds, fractional(0, 2.0 / 3.0, 1, 1.0 / 3.0)),

            (.firstFourth, "First Fourth", .fourths, fractional(0, 0, 1.0 / 4.0, 1)),
            (.secondFourth, "Second Fourth", .fourths, fractional(1.0 / 4.0, 0, 1.0 / 4.0, 1)),
            (.thirdFourth, "Third Fourth", .fourths, fractional(1.0 / 2.0, 0, 1.0 / 4.0, 1)),
            (.lastFourth, "Last Fourth", .fourths, fractional(3.0 / 4.0, 0, 1.0 / 4.0, 1)),
            (.firstThreeFourths, "First Three Fourths", .fourths, fractional(0, 0, 3.0 / 4.0, 1)),
            (.centerThreeFourths, "Center Three Fourths", .fourths, fractional(1.0 / 8.0, 0, 3.0 / 4.0, 1)),
            (.lastThreeFourths, "Last Three Fourths", .fourths, fractional(1.0 / 4.0, 0, 3.0 / 4.0, 1)),

            (.topLeftQuarter, "Top Left Quarter", .quarters, fractional(0, 0, 1.0 / 2.0, 1.0 / 2.0)),
            (.topRightQuarter, "Top Right Quarter", .quarters, fractional(1.0 / 2.0, 0, 1.0 / 2.0, 1.0 / 2.0)),
            (.bottomLeftQuarter, "Bottom Left Quarter", .quarters, fractional(0, 1.0 / 2.0, 1.0 / 2.0, 1.0 / 2.0)),
            (.bottomRightQuarter, "Bottom Right Quarter", .quarters, fractional(1.0 / 2.0, 1.0 / 2.0, 1.0 / 2.0, 1.0 / 2.0)),

            (.topLeftSixth, "Top Left Sixth", .sixths, fractional(0, 0, 1.0 / 3.0, 1.0 / 2.0)),
            (.topCenterSixth, "Top Center Sixth", .sixths, fractional(1.0 / 3.0, 0, 1.0 / 3.0, 1.0 / 2.0)),
            (.topRightSixth, "Top Right Sixth", .sixths, fractional(2.0 / 3.0, 0, 1.0 / 3.0, 1.0 / 2.0)),
            (.bottomLeftSixth, "Bottom Left Sixth", .sixths, fractional(0, 1.0 / 2.0, 1.0 / 3.0, 1.0 / 2.0)),
            (.bottomCenterSixth, "Bottom Center Sixth", .sixths, fractional(1.0 / 3.0, 1.0 / 2.0, 1.0 / 3.0, 1.0 / 2.0)),
            (.bottomRightSixth, "Bottom Right Sixth", .sixths, fractional(2.0 / 3.0, 1.0 / 2.0, 1.0 / 3.0, 1.0 / 2.0)),

            (.nextDisplay, "Next Display", .displays, .moveDisplay(.next)),
            (.previousDisplay, "Previous Display", .displays, .moveDisplay(.previous)),

            (.nextAppWindow, "Next App Window", .windows, .cycleAppWindow(.next)),
            (.previousAppWindow, "Previous App Window", .windows, .cycleAppWindow(.previous)),
            (.minimizeDisplay, "Minimize Windows on This Display", .windows, .minimizeDisplay),

            (.nextDesktop, "Next Desktop", .spaces, .desktop(.next)),
            (.previousDesktop, "Previous Desktop", .spaces, .desktop(.previous))
        ]
    }

    @Test func catalogHasExactly53BuiltinsInTableOrder() {
        let catalog = CommandCatalog(custom: [])
        let expected = expectedCommands()
        #expect(expected.count == 53)
        #expect(catalog.commands.count == 53)
        #expect(Set(catalog.commands.map(\.id)).count == 53)
        for (index, expectedCommand) in expected.enumerated() {
            let command = catalog.commands[index]
            #expect(command.id == expectedCommand.id)
            #expect(command.title == expectedCommand.title)
            #expect(command.category == expectedCommand.category)
            #expect(command.action == expectedCommand.action)
            #expect(command.origin == .builtin)
            #expect(catalog[command.id] == command)
        }
    }

    @Test func builtinKeywordsIncludeEveryTitleWord() {
        for command in CommandCatalog().commands {
            let words = command.title.lowercased()
                .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                .map(String.init)
            for word in words {
                #expect(command.keywords.contains(word))
            }
            #expect(Set(command.keywords).count == command.keywords.count)
        }
        let catalog = CommandCatalog()
        #expect(catalog[.leftHalf]?.keywords.contains("snap") == true)
        #expect(catalog[.reasonableSize]?.keywords.contains("default") == true)
        #expect(catalog[.nextDesktop]?.keywords.contains("mission control") == true)
    }

    @Test func categoryOrderAndTitlesAreExact() {
        let titles = CommandCategory.allCases.map(\.title)
        #expect(titles == ["Window", "Halves", "Edges", "Thirds", "Fourths", "Quarters", "Sixths", "Displays", "Windows", "Spaces", "Custom"])
        #expect(CommandCategory.allCases.count == 11)
        #expect(CommandCategory.allCases == [.window, .halves, .edges, .thirds, .fourths, .quarters, .sixths, .displays, .windows, .spaces, .custom])
        #expect(CommandCategory.allCases.map(\.rawValue) == ["window", "halves", "edges", "thirds", "fourths", "quarters", "sixths", "displays", "windows", "spaces", "custom"])
    }

    @Test func categoryCountsAndCatalogCategoriesWithoutCustom() {
        let catalog = CommandCatalog()
        let counts = Dictionary(grouping: catalog.commands, by: \.category).mapValues(\.count)
        #expect(counts[.window] == 12)
        #expect(counts[.halves] == 4)
        #expect(counts[.edges] == 4)
        #expect(counts[.thirds] == 9)
        #expect(counts[.fourths] == 7)
        #expect(counts[.quarters] == 4)
        #expect(counts[.sixths] == 6)
        #expect(counts[.displays] == 2)
        #expect(counts[.windows] == 3)
        #expect(counts[.spaces] == 2)
        #expect(counts[.custom] == nil)
        #expect(catalog.categories == [.window, .halves, .edges, .thirds, .fourths, .quarters, .sixths, .displays, .windows, .spaces])
    }

    @Test func takesArgumentAndRequiresTargetFlags() {
        let catalog = CommandCatalog()
        let argumentCommands = catalog.commands.filter(\.takesArgument).map(\.id)
        #expect(argumentCommands == [.resizeWindow, .moveWindow])
        let targetFree = catalog.commands.filter { !$0.requiresTarget }.map(\.id)
        #expect(targetFree == [.nextDesktop, .previousDesktop])
        for command in catalog.commands where !argumentCommands.contains(command.id) {
            #expect(!command.takesArgument)
        }
    }

    @Test func commandIDValidationAcceptsAndRejects() {
        let valid = [
            "a", "0", "left-half", "a-b-c", "notes2", "a1-b2",
            String(repeating: "a", count: 48),
            "123-456"
        ]
        for raw in valid {
            #expect(CommandID(raw)?.rawValue == raw)
            #expect(CommandID(raw)?.description == raw)
        }
        let invalid = [
            "", "Left", "left half", "left_half", "-left", "left-", "left--half",
            "left.half", "café", "left-half!", String(repeating: "a", count: 49),
            "a/b", " left", "left "
        ]
        for raw in invalid {
            #expect(CommandID(raw) == nil)
        }
        #expect(CommandID.leftHalf.rawValue == "left-half")
        #expect(CommandID.minimizeDisplay.rawValue == "minimize-display")
    }

    @Test func catalogMergesCustomInOrderAndDropsCollisionsAndDuplicates() throws {
        let notes = Fixture.custom("notes-corner", title: "Notes Corner", keywords: ["scratch"])
        let collision = Fixture.custom("left-half", title: "Fake Left")
        let duplicate = Fixture.custom("notes-corner", title: "Duplicate Notes")
        let calc = Fixture.custom("calc", title: "Calculator", keywords: ["math"])
        let catalog = CommandCatalog(custom: [notes, collision, duplicate, calc])

        #expect(catalog.commands.count == 55)
        #expect(catalog.commands[53].id == notes.id)
        #expect(catalog.commands[53].title == "Notes Corner")
        #expect(catalog.commands[53].category == .custom)
        #expect(catalog.commands[53].keywords == ["scratch"])
        #expect(catalog.commands[53].action == .frame(.custom(notes.frame)))
        #expect(catalog.commands[53].origin == .custom)
        #expect(catalog.commands[54].id == calc.id)
        #expect(catalog[.leftHalf]?.title == "Left Half")
        #expect(catalog[.leftHalf]?.origin == .builtin)
        #expect(catalog.categories.last == .custom)
        #expect(catalog.categories.count == 11)

        let customID = try #require(CommandID("calc"))
        #expect(catalog[customID]?.title == "Calculator")
        #expect(catalog[customID]?.takesArgument == false)
        #expect(catalog[customID]?.requiresTarget == true)
        #expect(catalog[.restore]?.title == "Restore")
    }

    @Test func catalogWithoutCustomOmitsCustomCategoryAndSubscriptReturnsNilForUnknown() throws {
        let catalog = CommandCatalog()
        #expect(!catalog.categories.contains(.custom))
        #expect(catalog[try #require(CommandID("does-not-exist"))] == nil)
    }

    @Test func rankedEmptyAndWhitespaceQueriesReturnCatalogOrder() {
        let custom = Fixture.custom("notes-corner", title: "Notes Corner")
        let catalog = CommandCatalog(custom: [custom])
        #expect(catalog.ranked(matching: "") == catalog.commands.map(\.id))
        #expect(catalog.ranked(matching: "   \t\n ") == catalog.commands.map(\.id))
        #expect(catalog.ranked(matching: "").count == 54)
    }

    @Test func argumentKindPromptsAndPlaceholders() {
        #expect(ArgumentKind.size.prompt == "Size — width and height, e.g. 1920x1080")
        #expect(ArgumentKind.position.prompt == "Position — x, y, e.g. 100,100")
        #expect(ArgumentKind.size.placeholder == "1920x1080")
        #expect(ArgumentKind.position.placeholder == "100,100")
    }
}
