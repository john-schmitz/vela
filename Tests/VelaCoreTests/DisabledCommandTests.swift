import CoreGraphics
import Foundation
import Testing
@testable import VelaCore

@Suite("Disabled commands")
struct DisabledCommandTests {
    @Test func defaultSectionsFilterDisabledBuiltinsCustomCommandsAndEmptyCategories() throws {
        let notes = Fixture.custom("notes-corner", title: "Notes Corner")
        let catalog = CommandCatalog(custom: [notes])
        var disabled = Set(CommandCategory.thirds.commandIDs)
        disabled.insert(notes.id)

        let sections = SearchResults.defaultSections(
            catalog: catalog,
            recents: [.firstThird, .center],
            disabledCommands: disabled
        )
        #expect(sections.first?.title == "Recent")
        #expect(sections.first?.rows.map(\.id) == [.command(.center)])
        let titles = sections.map(\.title)
        #expect(!titles.contains("Thirds"))
        #expect(!titles.contains("Custom"))
        let rows = sections.flatMap(\.rows)
        #expect(rows.count == 44)
        #expect(rows.allSatisfy { row in
            if case .command(let id, _) = row.kind { return !disabled.contains(id) }
            return true
        })
    }

    @Test func launcherDefaultListAndSearchHideDisabledCommands() throws {
        let notes = Fixture.custom("notes-corner", title: "Notes Corner")
        let disabled: Set<CommandID> = [.firstThird, notes.id]
        var driver = LauncherDriver(state: Fixture.state(custom: [notes], disabled: disabled))

        let view = try Fixture.firstPresentedView(driver.send(.hotkeyPressed(Fixture.probe())))
        let search = try #require(Fixture.searchView(view))
        #expect(!search.sections.map(\.title).contains("Custom"))
        #expect(search.sections.flatMap(\.rows).allSatisfy { row in
            if case .command(let id, _) = row.kind { return !disabled.contains(id) }
            return true
        })

        let thirds = try Fixture.firstPresentedView(driver.send(.queryChanged("third")))
        let thirdsSearch = try #require(Fixture.searchView(thirds))
        #expect(!thirdsSearch.sections.flatMap(\.rows).contains { $0.id == .command(.firstThird) })

        let notesView = try Fixture.firstPresentedView(driver.send(.queryChanged("notes")))
        let notesSearch = try #require(Fixture.searchView(notesView))
        #expect(!notesSearch.sections.flatMap(\.rows).contains { $0.id == .command(notes.id) })

        let noMatchView = try Fixture.firstPresentedView(driver.send(.queryChanged("first third")))
        let noMatchSearch = try #require(Fixture.searchView(noMatchView))
        #expect(!noMatchSearch.sections.flatMap(\.rows).contains { $0.id == .command(.firstThird) })
    }

    @Test func disabledRecentCommandIsHiddenFromLauncherButDeeplinkStillRuns() throws {
        var driver = LauncherDriver()
        let invoke = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(Fixture.operations(invoke.submit) == [.setFrame(Fixture.windowKey, Fixture.leftHalfFrame)])
        #expect(driver.state.recents == [.leftHalf])

        _ = driver.send(.configReplaced(
            Config(disabledCommands: [.leftHalf]),
            warnings: [],
            announce: .silent
        ))

        let link = driver.invokeDeeplink("vela://run?command=left-half", probe: Fixture.probe())
        #expect(Fixture.operations(link.effects) == [.setFrame(Fixture.windowKey, Fixture.leftHalfFrame)])

        let view = try Fixture.firstPresentedView(driver.send(.hotkeyPressed(Fixture.probe())))
        let search = try #require(Fixture.searchView(view))
        #expect(!search.sections.map(\.title).contains("Recent"))
        #expect(!search.sections.flatMap(\.rows).contains { $0.id == .command(.leftHalf) })

        let queryView = try Fixture.firstPresentedView(driver.send(.queryChanged("left half")))
        let querySearch = try #require(Fixture.searchView(queryView))
        #expect(!querySearch.sections.flatMap(\.rows).contains { $0.id == .command(.leftHalf) })
    }

    @Test func disablingCommandDuringArgumentStepReturnsToSearch() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("resize"))
        let entered = driver.send(.submit)
        #expect(driver.state.launcher?.mode == .argument(
            ArgumentState(command: .resizeWindow, returnQuery: "resize", text: "")
        ))
        #expect(Fixture.presentedViews(entered).count == 1)

        let effects = driver.send(.configReplaced(
            Config(disabledCommands: [.resizeWindow]),
            warnings: [],
            announce: .silent
        ))
        let view = try Fixture.firstPresentedView(effects)
        let search = try #require(Fixture.searchView(view))
        #expect(search.selected != .command(.resizeWindow))
        #expect(driver.state.launcher?.mode != .argument(
            ArgumentState(command: .resizeWindow, returnQuery: "resize", text: "")
        ))
    }

    @Test func rankedMatchingHonorsDisabledCommands() {
        let catalog = CommandCatalog()
        #expect(catalog.ranked(matching: "", disabledCommands: [.toggleFullscreen]).first == .maximize)
        #expect(catalog.ranked(matching: "left").contains(.leftHalf))
        #expect(!catalog.ranked(matching: "left", disabledCommands: [.leftHalf]).contains(.leftHalf))
        #expect(catalog.ranked(matching: "left", disabledCommands: [.leftHalf]).contains(.topLeftQuarter))
    }
}

private extension CommandCategory {
    var commandIDs: [CommandID] {
        BuiltinCommands.all.filter { $0.category == self }.map(\.id)
    }
}
