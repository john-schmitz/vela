import Foundation
import Testing
import VelaCore

@Suite("Non-command submissions")
struct NonCommandSubmitTests {
    @Test func submittingApplicationRowEmitsOpenApplicationAndClearsState() throws {
        let safari = Fixture.app("Safari", id: "app-safari", bundleID: "com.apple.Safari")
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        _ = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(driver.state.repeatState?.step == 0)
        let historyBefore = driver.state.history
        let recentsBefore = driver.state.recents

        _ = driver.send(.applicationsUpdated([safari]))
        _ = driver.send(.hotkeyPressed(Fixture.probe(previousApp: 777)))
        let view = try Fixture.firstPresentedView(driver.send(.queryChanged("safari")))
        let search = try #require(Fixture.searchView(view))
        #expect(search.selected == .application(safari.id))

        let submit = driver.send(.submit)
        #expect(submit == [
            .dismissLauncher(refocus: nil),
            .openApplication(safari)
        ])
        #expect(driver.state.launcher == nil)
        #expect(driver.state.launcherView == nil)
        #expect(driver.state.repeatState == nil)
        #expect(driver.state.history == historyBefore)
        #expect(driver.state.recents == recentsBefore)
        #expect(driver.state.recents == [.leftHalf])
        #expect(driver.send(.operationFinished(OperationResult(id: OperationID(2), outcome: .succeeded(.applied)))).isEmpty)
        #expect(driver.state.history == historyBefore)
        #expect(driver.state.recents == [.leftHalf])
    }

    @Test func submittingFileAndFolderRowsEmitsOpenFileAndClearsState() throws {
        let cases: [(FileItem, String)] = [
            (Fixture.fileItem("Zfolder", in: "~/Documents", isDirectory: true), "zfolder"),
            (Fixture.fileItem("zfile.txt", in: "~/Documents"), "zfile")
        ]
        for (item, query) in cases {
            var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
            _ = driver.invokeLauncher(query: "left", target: Fixture.target())
            #expect(driver.state.repeatState != nil)
            let historyBefore = driver.state.history
            let recentsBefore = driver.state.recents

            _ = driver.send(.hotkeyPressed(Fixture.probe(previousApp: 888)))
            _ = driver.send(.queryChanged(query))
            let enteredView = try Fixture.firstPresentedView(driver.send(.submit))
            let entered = try #require(Fixture.searchView(enteredView))
            #expect(entered.emptyMessage == "Searching files…")
            #expect(driver.state.repeatState != nil)
            let view = try Fixture.firstPresentedView(driver.send(.fileResultsUpdated(query: query, items: [item])))
            let search = try #require(Fixture.searchView(view))
            #expect(search.selected == .file(item.path))

            let submit = driver.send(.submit)
            #expect(submit == [
                .dismissLauncher(refocus: nil),
                .openFile(item)
            ])
            #expect(driver.state.launcher == nil)
            #expect(driver.state.repeatState == nil)
            #expect(driver.state.history == historyBefore)
            #expect(driver.state.recents == recentsBefore)
            #expect(driver.send(.operationFinished(OperationResult(id: OperationID(2), outcome: .succeeded(.applied)))).isEmpty)
            #expect(driver.state.history == historyBefore)
            #expect(driver.state.recents == recentsBefore)
        }
    }

    @Test func submittingCalculatorCopiesResultRestoresPreviousAppAndShowsCopiedHUD() throws {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        _ = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(driver.state.repeatState != nil)
        let historyBefore = driver.state.history
        let recentsBefore = driver.state.recents

        _ = driver.send(.hotkeyPressed(Fixture.probe(previousApp: 777)))
        let view = try Fixture.firstPresentedView(driver.send(.queryChanged("2+2")))
        let search = try #require(Fixture.searchView(view))
        #expect(search.selected == .calculator)

        let submit = driver.send(.submit)
        #expect(submit == [
            .dismissLauncher(refocus: 777),
            .copyToClipboard("4"),
            .showHUD(HUD(text: "Copied 4", tone: .success, display: DisplayID(1)))
        ])
        #expect(driver.state.launcher == nil)
        #expect(driver.state.repeatState == nil)
        #expect(driver.state.history == historyBefore)
        #expect(driver.state.recents == recentsBefore)
        #expect(driver.send(.operationFinished(OperationResult(id: OperationID(2), outcome: .succeeded(.applied)))).isEmpty)

        var decimal = LauncherDriver()
        _ = decimal.send(.hotkeyPressed(Fixture.probe(previousApp: 555)))
        let decimalView = try Fixture.firstPresentedView(decimal.send(.queryChanged("= 1/3")))
        let decimalSearch = try #require(Fixture.searchView(decimalView))
        #expect(decimalSearch.selected == .calculator)
        #expect(decimal.send(.submit) == [
            .dismissLauncher(refocus: 555),
            .copyToClipboard("0.3333333333"),
            .showHUD(HUD(text: "Copied 0.3333333333", tone: .success, display: DisplayID(1)))
        ])
        #expect(decimal.state.launcher == nil)
        #expect(decimal.state.history.frames(for: Fixture.windowKey).isEmpty)
        #expect(decimal.state.recents.isEmpty)
        #expect(decimal.send(.operationFinished(OperationResult(id: OperationID(1), outcome: .succeeded(.applied)))).isEmpty)
    }

    @Test func submittingWebRowEmitsOpenURLAndClearsState() throws {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        _ = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(driver.state.repeatState != nil)
        let historyBefore = driver.state.history
        let recentsBefore = driver.state.recents

        _ = driver.send(.hotkeyPressed(Fixture.probe(previousApp: 777)))
        let queryView = try Fixture.firstPresentedView(driver.send(.queryChanged("  zzzz qqqq  ")))
        let querySearch = try #require(Fixture.searchView(queryView))
        #expect(querySearch.selected == .fileSearch)
        let webView = try Fixture.firstPresentedView(driver.send(.highlight(.webSearch)))
        let search = try #require(Fixture.searchView(webView))
        #expect(search.selected == .webSearch)
        let expectedURL = try #require(WebSearch.url(for: "zzzz qqqq"))
        #expect(expectedURL.absoluteString == "https://www.google.com/search?q=zzzz%20qqqq")

        let submit = driver.send(.submit)
        #expect(submit == [
            .dismissLauncher(refocus: nil),
            .openURL(expectedURL)
        ])
        #expect(driver.state.launcher == nil)
        #expect(driver.state.launcherView == nil)
        #expect(driver.state.repeatState == nil)
        #expect(driver.state.history == historyBefore)
        #expect(driver.state.recents == recentsBefore)
        #expect(driver.send(.operationFinished(OperationResult(id: OperationID(2), outcome: .succeeded(.applied)))).isEmpty)
        #expect(driver.state.history == historyBefore)
        #expect(driver.state.recents == recentsBefore)
    }

    @Test func nonCommandSubmitDoesNotRecordPendingOperation() throws {
        let safari = Fixture.app("Safari", id: "app-safari", bundleID: "com.apple.Safari")
        var driver = LauncherDriver()
        _ = driver.send(.applicationsUpdated([safari]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("safari"))
        let submit = driver.send(.submit)
        #expect(submit == [
            .dismissLauncher(refocus: nil),
            .openApplication(safari)
        ])
        #expect(driver.send(.operationFinished(OperationResult(id: OperationID(1), outcome: .succeeded(.applied)))).isEmpty)
        #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)
        #expect(driver.state.recents.isEmpty)
        #expect(driver.state.launcher == nil)
    }
}
