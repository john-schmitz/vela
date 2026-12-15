import CoreGraphics
import Foundation
import Testing
import VelaCore

@Suite("Ambient search updates")
struct AmbientSearchTests {
    @Test func applicationsUpdatedStoresItemsAndAvoidsViewChurn() throws {
        var driver = LauncherDriver()
        let zapp = Fixture.app("Zapp", id: "app-zapp")
        let notes = Fixture.app("Notes", id: "app-notes")

        #expect(driver.send(.applicationsUpdated([zapp])).isEmpty)
        #expect(driver.send(.applicationsUpdated([zapp])).isEmpty)

        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let before = try #require(driver.state.launcherView)
        #expect(driver.send(.applicationsUpdated([zapp, notes])).isEmpty)
        #expect(driver.state.launcherView == before)
        let search = try #require(Fixture.searchView(before))
        #expect(search.sections.flatMap(\.rows).allSatisfy {
            if case .command = $0.kind { return true }
            return false
        })

        let view = try Fixture.firstPresentedView(driver.send(.queryChanged("zapp")))
        let result = try #require(Fixture.searchView(view))
        #expect(result.sections.first?.rows.map(\.id) == [.application(zapp.id)])
        #expect(result.selected == .application(zapp.id))
    }

    @Test func applicationsArrivingReplaceWebFallbackAndSelectTopHit() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let webView = try Fixture.firstPresentedView(driver.send(.queryChanged("zapp")))
        let web = try #require(Fixture.searchView(webView))
        #expect(web.sections.first?.rows.map(\.id) == [.webSearch])
        #expect(web.selected == .webSearch)

        let zapp = Fixture.app("Zapp", id: "app-zapp")
        let effects = driver.send(.applicationsUpdated([zapp]))
        let view = try Fixture.firstPresentedView(effects)
        let search = try #require(Fixture.searchView(view))
        #expect(search.sections.first?.rows.map(\.id) == [.application(zapp.id)])
        #expect(search.selected == .application(zapp.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zapp", selected: .application(zapp.id))))
        #expect(Fixture.huds(effects).isEmpty)
    }

    @Test func applicationsUpdatedRefreshesSearchAndUpdatesSelection() throws {
        var driver = LauncherDriver()
        let beta = Fixture.app("Zapp Beta", id: "app-beta")
        let alpha = Fixture.app("Zapp Alpha", id: "app-alpha")
        let gamma = Fixture.app("Zapp Gamma", id: "app-gamma")

        _ = driver.send(.applicationsUpdated([beta]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let initialView = try Fixture.firstPresentedView(driver.send(.queryChanged("zapp")))
        let initial = try #require(Fixture.searchView(initialView))
        #expect(initial.sections.first?.rows.map(\.id) == [.application(beta.id)])
        #expect(initial.selected == .application(beta.id))

        let topHitEffects = driver.send(.applicationsUpdated([beta, alpha]))
        let topHitView = try Fixture.firstPresentedView(topHitEffects)
        let topHit = try #require(Fixture.searchView(topHitView))
        #expect(topHit.sections.first?.rows.map(\.id) == [.application(alpha.id), .application(beta.id)])
        #expect(topHit.selected == .application(alpha.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zapp", selected: .application(alpha.id))))
        #expect(Fixture.huds(topHitEffects).isEmpty)

        _ = driver.send(.moveSelection(.down))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zapp", selected: .application(beta.id))))

        let preservedEffects = driver.send(.applicationsUpdated([beta, alpha, gamma]))
        let preservedView = try Fixture.firstPresentedView(preservedEffects)
        let preserved = try #require(Fixture.searchView(preservedView))
        #expect(preserved.sections.first?.rows.map(\.id) == [
            .application(alpha.id),
            .application(beta.id),
            .application(gamma.id)
        ])
        #expect(preserved.selected == .application(beta.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zapp", selected: .application(beta.id))))
        #expect(Fixture.huds(preservedEffects).isEmpty)

        let removedEffects = driver.send(.applicationsUpdated([alpha, gamma]))
        let removedView = try Fixture.firstPresentedView(removedEffects)
        let removed = try #require(Fixture.searchView(removedView))
        #expect(removed.sections.first?.rows.map(\.id) == [.application(alpha.id), .application(gamma.id)])
        #expect(removed.selected == .application(alpha.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zapp", selected: .application(alpha.id))))

        #expect(driver.send(.applicationsUpdated([alpha, gamma])).isEmpty)
        #expect(driver.send(.applicationsUpdated([alpha, gamma, Fixture.app("Other", id: "app-other")])).isEmpty)
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zapp", selected: .application(alpha.id))))
    }

    @Test func ambientUpdatesIgnoreNonSearchModes() {
        var driver = LauncherDriver()
        let zapp = Fixture.app("Zapp", id: "app-zapp")
        _ = driver.send(.applicationsUpdated([zapp]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("resize"))
        _ = driver.send(.submit)
        let argumentMode = driver.state.launcher?.mode
        #expect(driver.send(.applicationsUpdated([Fixture.app("Other", id: "app-other")])).isEmpty)
        #expect(driver.send(.fileResultsUpdated(query: "resize", items: [Fixture.fileItem("resize.txt")])).isEmpty)
        #expect(driver.state.launcher?.mode == argumentMode)

        var onboarding = LauncherDriver()
        let denied = FocusProbe(
            accessibility: .denied,
            frontmost: .noWindow(pid: 42),
            displays: Fixture.layout,
            pointer: CGPoint(x: 700, y: 500),
            previousApp: 42
        )
        _ = onboarding.send(.hotkeyPressed(denied))
        #expect(onboarding.send(.applicationsUpdated([zapp])).isEmpty)
        #expect(onboarding.send(.fileResultsUpdated(query: "zapp", items: [])).isEmpty)
        #expect(onboarding.state.launcher?.mode == .onboarding(OnboardingState()))
    }

    @Test func fileResultsUpdatedDropsStaleAndIdenticalResults() throws {
        var driver = LauncherDriver()
        let file = Fixture.fileItem("zfile.txt")

        #expect(driver.send(.fileResultsUpdated(query: "zfile", items: [file])).isEmpty)

        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let initialView = try Fixture.firstPresentedView(driver.send(.queryChanged("zfile")))
        let initial = try #require(Fixture.searchView(initialView))
        #expect(initial.sections.first?.rows.map(\.id) == [.webSearch])
        #expect(initial.selected == .webSearch)

        let beforeStale = try #require(driver.state.launcherView)
        #expect(driver.send(.fileResultsUpdated(query: "zother", items: [file])).isEmpty)
        #expect(driver.state.launcherView == beforeStale)

        let validEffects = driver.send(.fileResultsUpdated(query: "zfile", items: [file]))
        let validView = try Fixture.firstPresentedView(validEffects)
        let valid = try #require(Fixture.searchView(validView))
        #expect(valid.sections.first?.rows.map(\.id) == [.file(file.path)])
        #expect(valid.selected == .file(file.path))
        #expect(Fixture.huds(validEffects).isEmpty)
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "zfile", selected: .file(file.path))))

        #expect(driver.send(.fileResultsUpdated(query: "zfile", items: [file])).isEmpty)

        let otherView = try Fixture.firstPresentedView(driver.send(.queryChanged("zother")))
        let other = try #require(Fixture.searchView(otherView))
        #expect(other.sections.first?.rows.map(\.id) == [.webSearch])
        #expect(other.selected == .webSearch)
        #expect(driver.send(.fileResultsUpdated(query: "zfile", items: [file])).isEmpty)

        let backView = try Fixture.firstPresentedView(driver.send(.queryChanged("zfile")))
        let back = try #require(Fixture.searchView(backView))
        #expect(back.sections.first?.rows.map(\.id) == [.file(file.path)])
        #expect(back.selected == .file(file.path))
        #expect(driver.send(.fileResultsUpdated(query: "zfile", items: [file])).isEmpty)
    }

    @Test func fileResultsAdvanceDefaultSelectionAndPreserveExplicitSelection() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let initialView = try Fixture.firstPresentedView(driver.send(.queryChanged("znotes")))
        let initial = try #require(Fixture.searchView(initialView))
        #expect(initial.sections.first?.rows.map(\.id) == [.webSearch])
        #expect(initial.selected == .webSearch)

        let fileZ = Fixture.fileItem("znotes-z.txt")
        let fileA = Fixture.fileItem("znotes-a.txt")
        let fileM = Fixture.fileItem("znotes-m.txt")

        let firstEffects = driver.send(.fileResultsUpdated(query: "znotes", items: [fileZ]))
        let firstView = try Fixture.firstPresentedView(firstEffects)
        let first = try #require(Fixture.searchView(firstView))
        #expect(first.sections.first?.rows.map(\.id) == [.file(fileZ.path)])
        #expect(first.selected == .file(fileZ.path))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "znotes", selected: .file(fileZ.path))))
        #expect(Fixture.huds(firstEffects).isEmpty)

        let secondEffects = driver.send(.fileResultsUpdated(query: "znotes", items: [fileZ, fileA]))
        let secondView = try Fixture.firstPresentedView(secondEffects)
        let second = try #require(Fixture.searchView(secondView))
        #expect(second.sections.first?.rows.map(\.id) == [.file(fileA.path), .file(fileZ.path)])
        #expect(second.selected == .file(fileA.path))
        #expect(Fixture.huds(secondEffects).isEmpty)

        let highlightedView = try Fixture.firstPresentedView(driver.send(.highlight(.file(fileZ.path))))
        #expect(try #require(Fixture.searchView(highlightedView)).selected == .file(fileZ.path))

        let thirdEffects = driver.send(.fileResultsUpdated(query: "znotes", items: [fileZ, fileA, fileM]))
        let thirdView = try Fixture.firstPresentedView(thirdEffects)
        let third = try #require(Fixture.searchView(thirdView))
        #expect(third.sections.first?.rows.map(\.id) == [
            .file(fileA.path),
            .file(fileM.path),
            .file(fileZ.path)
        ])
        #expect(third.selected == .file(fileZ.path))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "znotes", selected: .file(fileZ.path))))
        #expect(Fixture.huds(thirdEffects).isEmpty)

        let fourthEffects = driver.send(.fileResultsUpdated(query: "znotes", items: [fileA, fileM]))
        let fourthView = try Fixture.firstPresentedView(fourthEffects)
        let fourth = try #require(Fixture.searchView(fourthView))
        #expect(fourth.sections.first?.rows.map(\.id) == [.file(fileA.path), .file(fileM.path)])
        #expect(fourth.selected == .file(fileA.path))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "znotes", selected: .file(fileA.path))))
    }

    @Test func queryChangesResetSelectionUsingMatchingAppsAndStoredFiles() throws {
        var driver = LauncherDriver()
        let zapp = Fixture.app("Zapp", id: "app-zapp")
        let file = Fixture.fileItem("zfile.txt")
        _ = driver.send(.applicationsUpdated([zapp]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))

        let initialView = try #require(driver.state.launcherView)
        let initial = try #require(Fixture.searchView(initialView))
        #expect(initial.selected == .command(.toggleFullscreen))

        let zappView = try Fixture.firstPresentedView(driver.send(.queryChanged("zapp")))
        let zappSearch = try #require(Fixture.searchView(zappView))
        #expect(zappSearch.sections.first?.rows.map(\.id) == [.application(zapp.id)])
        #expect(zappSearch.selected == .application(zapp.id))

        let resizeView = try Fixture.firstPresentedView(driver.send(.queryChanged("resize")))
        #expect(try #require(Fixture.searchView(resizeView)).selected == .command(.resizeWindow))

        let zfileView = try Fixture.firstPresentedView(driver.send(.queryChanged("zfile")))
        #expect(try #require(Fixture.searchView(zfileView)).selected == .webSearch)

        let withFileView = try Fixture.firstPresentedView(driver.send(.fileResultsUpdated(query: "zfile", items: [file])))
        #expect(try #require(Fixture.searchView(withFileView)).selected == .file(file.path))

        _ = driver.send(.queryChanged("zapp"))
        let backView = try Fixture.firstPresentedView(driver.send(.queryChanged("zfile")))
        let back = try #require(Fixture.searchView(backView))
        #expect(back.sections.first?.rows.map(\.id) == [.file(file.path)])
        #expect(back.selected == .file(file.path))
    }

    @Test func highlightAndMovementWalkUnifiedRows() throws {
        let custom = Fixture.custom("calc-command", title: "2+2")
        let app = Fixture.app("2+2 App", id: "app-2plus2")
        let file = Fixture.fileItem("2+2.txt")
        var driver = LauncherDriver(state: Fixture.state(custom: [custom]))
        _ = driver.send(.applicationsUpdated([app]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("2+2"))
        let updatedView = try Fixture.firstPresentedView(driver.send(.fileResultsUpdated(query: "2+2", items: [file])))
        let search = try #require(Fixture.searchView(updatedView))
        let expectedIDs: [ResultID] = [
            .calculator,
            .command(custom.id),
            .application(app.id),
            .file(file.path)
        ]
        #expect(search.sections.first?.rows.map(\.id) == expectedIDs)
        #expect(search.selected == .calculator)

        let down1 = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(down1)).selected == .command(custom.id))
        let down2 = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(down2)).selected == .application(app.id))
        let down3 = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(down3)).selected == .file(file.path))
        let wrapped = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(wrapped)).selected == .calculator)

        let hoveredApp = try Fixture.firstPresentedView(driver.send(.highlight(.application(app.id))))
        #expect(try #require(Fixture.searchView(hoveredApp)).selected == .application(app.id))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "2+2", selected: .application(app.id))))

        let hoveredCalc = try Fixture.firstPresentedView(driver.send(.highlight(.calculator)))
        #expect(try #require(Fixture.searchView(hoveredCalc)).selected == .calculator)

        #expect(driver.send(.highlight(.application("missing"))).isEmpty)
        #expect(driver.send(.highlight(.file("missing"))).isEmpty)
        #expect(driver.send(.highlight(.command(.leftHalf))).isEmpty)
    }
}
