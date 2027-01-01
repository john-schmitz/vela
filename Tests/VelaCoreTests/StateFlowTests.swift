import CoreGraphics
import Foundation
import Testing
import VelaCore

@Suite("State flows")
struct StateFlowTests {
    // MARK: - Opening and closing the launcher

    @Test func hotkeyOpensSearchOnTargetDisplayNotPointerDisplay() throws {
        var driver = LauncherDriver(displays: Fixture.threeDisplayLayout, pointer: CGPoint(x: 2500, y: 500))
        let target = Fixture.target()
        let probe = Fixture.hotkeyProbe(target, displays: Fixture.threeDisplayLayout, pointer: CGPoint(x: 2500, y: 500))
        let effects = driver.send(.hotkeyPressed(probe))
        #expect(effects.count == 1)
        let view = try Fixture.firstPresentedView(effects)
        #expect(view == driver.state.launcherView)
        #expect(view.display == DisplayID(1))
        let search = try #require(Fixture.searchView(view))
        #expect(search.query == "")
        #expect(search.selected == .command(.toggleFullscreen))
        let session = try #require(driver.state.launcher)
        #expect(session == LauncherSession(
            target: target,
            targetAbsence: nil,
            previousApp: 501,
            display: DisplayID(1),
            mode: .search(SearchState(query: "", selected: .command(.toggleFullscreen)))
        ))
    }

    @Test func hotkeyWhileLauncherOpenDismissesAndRefocusesPreviousAppWithoutRecapture() {
        var driver = LauncherDriver(displays: Fixture.threeDisplayLayout)
        let target = Fixture.target()
        _ = driver.send(.hotkeyPressed(Fixture.hotkeyProbe(target, displays: Fixture.threeDisplayLayout, previousApp: 501)))
        _ = driver.send(.queryChanged("left"))
        let otherTarget = Fixture.target(frame: AXFrame(x: 2000, y: 100, width: 500, height: 400), key: Fixture.secondWindowKey)
        let effects = driver.send(.hotkeyPressed(Fixture.hotkeyProbe(otherTarget, displays: Fixture.threeDisplayLayout, previousApp: 502)))
        #expect(effects == [.dismissLauncher(refocus: 501)])
        #expect(driver.state.launcher == nil)
        #expect(driver.state.launcherView == nil)

        let selfProbe = FocusProbe(accessibility: .granted, frontmost: .selfApp, displays: Fixture.threeDisplayLayout, pointer: CGPoint(x: 700, y: 500), previousApp: nil)
        _ = driver.send(.hotkeyPressed(selfProbe))
        #expect(driver.state.launcher?.targetAbsence == .selfApp)
        #expect(driver.send(.hotkeyPressed(Fixture.probe())) == [.dismissLauncher(refocus: nil)])
        #expect(driver.state.launcher == nil)
    }

    @Test func pendingCaptureOpensOnPointerDisplayThenFillsTargetWithoutResettingQuery() throws {
        var driver = LauncherDriver(displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 2500, y: 500))
        let pending = FocusProbe(
            accessibility: .granted,
            frontmost: .pending(pid: 777),
            displays: Fixture.twoDisplayLayout,
            pointer: CGPoint(x: 2500, y: 500),
            previousApp: 777
        )
        let opened = driver.send(.hotkeyPressed(pending))
        let view = try Fixture.firstPresentedView(opened)
        #expect(view.display == DisplayID(3))
        let session = try #require(driver.state.launcher)
        #expect(session.target == nil)
        #expect(session.targetAbsence == .pendingCapture)
        #expect(session.previousApp == 777)

        _ = driver.send(.queryChanged("left"))
        let target = Fixture.target(frame: AXFrame(x: 10, y: 20, width: 400, height: 300))
        let captured = FocusProbe(
            accessibility: .granted,
            frontmost: .window(target),
            displays: Fixture.layout,
            pointer: CGPoint(x: 700, y: 500),
            previousApp: 501
        )
        let effects = driver.send(.targetCaptured(captured))
        #expect(effects.count == 1)
        let moved = try Fixture.firstPresentedView(effects)
        #expect(moved.display == DisplayID(1))
        let search = try #require(Fixture.searchView(moved))
        #expect(search.query == "left")
        let filled = try #require(driver.state.launcher)
        #expect(filled.target == target)
        #expect(filled.targetAbsence == nil)
        #expect(filled.previousApp == 501)
        if case .search(let state) = filled.mode {
            #expect(state.query == "left")
        } else {
            Issue.record("capture replaced the search session")
        }

        _ = driver.send(.escape)
        #expect(driver.send(.targetCaptured(captured)) == [])
        #expect(driver.state.launcher == nil)
    }

    @Test func hotkeyNoWindowSessionUsesPointerDisplayAndAbsenceMessage() throws {
        var driver = LauncherDriver(displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 2500, y: 500))
        let probe = FocusProbe(
            accessibility: .granted,
            frontmost: .noWindow(pid: 777),
            displays: Fixture.twoDisplayLayout,
            pointer: CGPoint(x: 2500, y: 500),
            previousApp: 999
        )
        let effects = driver.send(.hotkeyPressed(probe))
        let view = try Fixture.firstPresentedView(effects)
        #expect(view.display == DisplayID(3))
        let session = try #require(driver.state.launcher)
        #expect(session.target == nil)
        #expect(session.targetAbsence == .noWindow)
        #expect(session.previousApp == 777)
        #expect(session.display == DisplayID(3))

        let submit = driver.send(.submit)
        #expect(submit == [
            .dismissLauncher(refocus: 777),
            .showHUD(HUD(text: "No focused window.", tone: .error, display: DisplayID(3)))
        ])
        #expect(driver.state.launcher == nil)
    }

    @Test func hotkeySelfAppSessionUsesPointerDisplayAndNilPreviousApp() throws {
        var driver = LauncherDriver(displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 2500, y: 500))
        let probe = FocusProbe(
            accessibility: .granted,
            frontmost: .selfApp,
            displays: Fixture.twoDisplayLayout,
            pointer: CGPoint(x: 2500, y: 500),
            previousApp: 888
        )
        _ = driver.send(.hotkeyPressed(probe))
        let session = try #require(driver.state.launcher)
        #expect(session.target == nil)
        #expect(session.targetAbsence == .selfApp)
        #expect(session.previousApp == nil)
        #expect(session.display == DisplayID(3))

        let submit = driver.send(.submit)
        #expect(submit == [
            .dismissLauncher(refocus: nil),
            .showHUD(HUD(
                text: "Vela can't use its own window. Focus another app's window, then press the hotkey.",
                tone: .error,
                display: DisplayID(3)
            ))
        ])
        #expect(driver.state.launcher == nil)

        _ = driver.send(.hotkeyPressed(probe))
        #expect(driver.send(.escape) == [.dismissLauncher(refocus: nil)])
    }

    @Test func hotkeyDeniedShowsOnboardingEvenIfFrontmostHasWindow() throws {
        var driver = LauncherDriver(displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 2500, y: 500))
        let probe = FocusProbe(
            accessibility: .denied,
            frontmost: .window(Fixture.target()),
            displays: Fixture.twoDisplayLayout,
            pointer: CGPoint(x: 2500, y: 500),
            previousApp: 42
        )
        let effects = driver.send(.hotkeyPressed(probe))
        let view = try Fixture.firstPresentedView(effects)
        #expect(view.display == DisplayID(3))
        let onboarding = try #require(Fixture.onboardingView(view))
        #expect(onboarding.title == "Let Vela move your windows")
        #expect(onboarding.primaryButton == "Open System Settings")
        #expect(onboarding.recheckButton == "Recheck")
        #expect(onboarding.footnote == nil)
        #expect(onboarding.hints == ["↵ Open System Settings", "esc Close"])
        #expect(!onboarding.message.isEmpty)
        let session = try #require(driver.state.launcher)
        #expect(session.target == nil)
        #expect(session.targetAbsence == .accessibilityDenied)
        #expect(session.previousApp == 42)
        #expect(session.display == DisplayID(3))
        #expect(session.mode == .onboarding(OnboardingState()))
    }

    @Test func onboardingSubmitOpensSettingsAndAddsFootnote() throws {
        var driver = LauncherDriver()
        let probe = FocusProbe(accessibility: .denied, frontmost: .noWindow(pid: 42), displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: 42)
        _ = driver.send(.hotkeyPressed(probe))
        let effects = driver.send(.submit)
        #expect(effects.count == 2)
        #expect(effects.first == .openAccessibilitySettings)
        let view = try Fixture.firstPresentedView(effects)
        let onboarding = try #require(Fixture.onboardingView(view))
        #expect(onboarding.footnote == "Turn Vela on in System Settings, then click Recheck.")
        #expect(driver.state.launcher?.mode == .onboarding(OnboardingState(openedSettings: true, recheckWhileDenied: false)))
        #expect(driver.state.launcher?.previousApp == 42)
    }

    @Test func onboardingRecheckFalseKeepsPanelOpenWithDeniedFootnote() throws {
        var driver = LauncherDriver()
        let probe = FocusProbe(accessibility: .denied, frontmost: .noWindow(pid: 42), displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: 42)
        _ = driver.send(.hotkeyPressed(probe))
        _ = driver.send(.submit)
        let effects = driver.send(.accessibilityRechecked(granted: false))
        #expect(effects.count == 1)
        let view = try Fixture.firstPresentedView(effects)
        let onboarding = try #require(Fixture.onboardingView(view))
        #expect(onboarding.footnote == "Accessibility is still off. Turn Vela on in System Settings, then click Recheck.")
        #expect(driver.state.launcher?.mode == .onboarding(OnboardingState(openedSettings: true, recheckWhileDenied: true)))
        #expect(driver.state.launcher != nil)
    }

    @Test func onboardingRecheckTrueAnnouncesTheActiveHotkeyAndFlagsAMissingOne() {
        let probe = FocusProbe(accessibility: .denied, frontmost: .noWindow(pid: 42), displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: 42)

        var driver = LauncherDriver(state: VelaState(load: ConfigLoad(config: Config(hotkey: .controlOptionSpace), warnings: [])))
        _ = driver.send(.hotkeyRegistered(.controlOptionSpace))
        _ = driver.send(.hotkeyPressed(probe))
        let effects = driver.send(.accessibilityRechecked(granted: true))
        #expect(effects == [
            .dismissLauncher(refocus: 42),
            .showHUD(HUD(text: "Accessibility is on. Press ⌃⌥Space to launch.", tone: .success, display: DisplayID(1)))
        ])
        #expect(driver.state.launcher == nil)

        var defaultDriver = LauncherDriver()
        _ = defaultDriver.send(.hotkeyRegistered(.optionSpace))
        _ = defaultDriver.send(.hotkeyPressed(probe))
        let defaultEffects = defaultDriver.send(.accessibilityRechecked(granted: true))
        #expect(defaultEffects.last == .showHUD(HUD(text: "Accessibility is on. Press ⌥Space to launch.", tone: .success, display: DisplayID(1))))

        var unavailable = LauncherDriver(state: VelaState(load: ConfigLoad(config: Config(hotkey: .controlOptionSpace), warnings: [])))
        _ = unavailable.send(.hotkeyPressed(probe))
        let unavailableEffects = unavailable.send(.accessibilityRechecked(granted: true))
        #expect(unavailableEffects == [
            .dismissLauncher(refocus: 42),
            .showHUD(HUD(
                text: "Accessibility is on. ⌃⌥Space isn't active. Pick another shortcut in Settings.",
                tone: .info,
                display: DisplayID(1)
            ))
        ])
    }

    @Test func onboardingIgnoresLostFocusAndRecheckOutsideOnboardingIsIgnored() throws {
        var driver = LauncherDriver()
        let deniedProbe = FocusProbe(accessibility: .denied, frontmost: .noWindow(pid: 42), displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: 42)
        _ = driver.send(.hotkeyPressed(deniedProbe))
        #expect(driver.send(.launcherLostFocus).isEmpty)
        #expect(driver.state.launcher != nil)
        #expect(driver.send(.accessibilityRechecked(granted: false)).count == 1)

        #expect(driver.send(.escape) == [.dismissLauncher(refocus: 42)])
        #expect(driver.state.launcher == nil)
        #expect(driver.send(.accessibilityRechecked(granted: false)).isEmpty)
        #expect(driver.send(.accessibilityRechecked(granted: true)).isEmpty)

        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        #expect(driver.send(.accessibilityRechecked(granted: true)).isEmpty)
        #expect(driver.state.launcherView != nil)
    }

    @Test func escapeClosesSearchAndLostFocusDismissesWithoutRefocus() {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe(previousApp: 501)))
        #expect(driver.send(.escape) == [.dismissLauncher(refocus: 501)])
        #expect(driver.state.launcher == nil)
        #expect(driver.send(.escape).isEmpty)

        _ = driver.send(.hotkeyPressed(Fixture.probe(previousApp: 501)))
        #expect(driver.send(.launcherLostFocus) == [.dismissLauncher(refocus: nil)])
        #expect(driver.state.launcher == nil)
        #expect(driver.send(.launcherLostFocus).isEmpty)
    }

    @Test func eventsWithNoLauncherAreIgnored() {
        var state = Fixture.state()
        let now = ContinuousClock.now
        #expect(state.handle(.queryChanged("x"), now: now).isEmpty)
        #expect(state.handle(.argumentChanged("x"), now: now).isEmpty)
        #expect(state.handle(.highlight(.command(.leftHalf)), now: now).isEmpty)
        #expect(state.handle(.moveSelection(.down), now: now).isEmpty)
        #expect(state.handle(.submit, now: now).isEmpty)
        #expect(state.handle(.escape, now: now).isEmpty)
        #expect(state.handle(.launcherLostFocus, now: now).isEmpty)
        #expect(state.handle(.accessibilityRechecked(granted: true), now: now).isEmpty)
        #expect(state.handle(.operationFinished(OperationResult(id: OperationID(1), outcome: .succeeded(.applied))), now: now).isEmpty)
        #expect(state.handle(.fileResultsUpdated(query: "x", items: []), now: now).isEmpty)
    }

    // MARK: - Search interaction

    @Test func searchHighlightAndMoveSelectionWrapThroughFlattenedRows() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("half"))

        let down1 = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(down1)).selected == .command(.rightHalf))
        let down2 = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(down2)).selected == .command(.topHalf))
        let down3 = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(down3)).selected == .command(.bottomHalf))
        let down4 = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(down4)).selected == .fileSearch)
        let downWrap = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(downWrap)).selected == .command(.leftHalf))
        let upWrap = try Fixture.firstPresentedView(driver.send(.moveSelection(.up)))
        #expect(try #require(Fixture.searchView(upWrap)).selected == .fileSearch)
        let upBack = try Fixture.firstPresentedView(driver.send(.moveSelection(.up)))
        #expect(try #require(Fixture.searchView(upBack)).selected == .command(.bottomHalf))

        let hover = try Fixture.firstPresentedView(driver.send(.highlight(.command(.topHalf))))
        #expect(try #require(Fixture.searchView(hover)).selected == .command(.topHalf))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "half", selected: .command(.topHalf))))
        #expect(driver.send(.highlight(.command(.maximize))).isEmpty)

        let downAfterHover = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(downAfterHover)).selected == .command(.bottomHalf))

        let newQuery = try Fixture.firstPresentedView(driver.send(.queryChanged("center")))
        #expect(try #require(Fixture.searchView(newQuery)).selected == .command(.center))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "center", selected: .command(.center))))

        let emptyQuery = try Fixture.firstPresentedView(driver.send(.queryChanged("!")))
        let emptySearch = try #require(Fixture.searchView(emptyQuery))
        #expect(emptySearch.selected == nil)
        #expect(emptySearch.sections.isEmpty)
        #expect(emptySearch.emptyMessage == "No results for \"!\".")
        #expect(driver.send(.moveSelection(.down)).isEmpty)
        #expect(driver.send(.highlight(.command(.center))).isEmpty)
        #expect(driver.send(.submit).isEmpty)
        #expect(driver.state.launcher != nil)

        let resetQuery = try Fixture.firstPresentedView(driver.send(.queryChanged("")))
        #expect(try #require(Fixture.searchView(resetQuery)).selected == .command(.toggleFullscreen))
        #expect(try #require(Fixture.searchView(resetQuery)).sections.first?.title == "Window")
    }

    @Test func launcherLeftHalfFullFlowCommitsHistoryRecentsAndHUD() throws {
        var driver = LauncherDriver()
        let target = Fixture.target()
        let open = driver.send(.hotkeyPressed(Fixture.hotkeyProbe(target, previousApp: 501)))
        #expect(Fixture.presentedViews(open).count == 1)
        let queryView = try Fixture.firstPresentedView(driver.send(.queryChanged("left half")))
        #expect(try #require(Fixture.searchView(queryView)).selected == .command(.leftHalf))

        let submit = driver.send(.submit)
        let expectedFrame = AXFrame(x: 0, y: 25, width: 756, height: 932)
        #expect(submit == [
            .dismissLauncher(refocus: nil),
            .run(.setFrame(Fixture.windowKey, expectedFrame), id: OperationID(1), refocus: 501)
        ])
        #expect(driver.state.launcher == nil)
        #expect(driver.state.repeatState == nil)
        #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)
        #expect(driver.state.recents.isEmpty)

        #expect(driver.send(.operationFinished(OperationResult(id: OperationID(99), outcome: .succeeded(.applied)))).isEmpty)
        #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)

        let finish = driver.send(.operationFinished(OperationResult(id: OperationID(1), outcome: .succeeded(.applied))))
        #expect(finish == [.showHUD(HUD(text: "Left Half", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [target.frame])
        #expect(driver.state.recents == [.leftHalf])
        #expect(driver.state.repeatState == nil)

        #expect(driver.send(.operationFinished(OperationResult(id: OperationID(1), outcome: .succeeded(.applied)))).isEmpty)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [target.frame])
    }

    @Test func searchSubmitArgumentCommandWithNoTargetFailsBeforeArgumentPrompt() {
        var driver = LauncherDriver(displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 2500, y: 500))
        let noWindow = FocusProbe(accessibility: .granted, frontmost: .noWindow(pid: 777), displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 2500, y: 500), previousApp: 777)
        _ = driver.send(.hotkeyPressed(noWindow))
        _ = driver.send(.queryChanged("resize"))
        let effects = driver.send(.submit)
        #expect(effects == [
            .dismissLauncher(refocus: 777),
            .showHUD(HUD(text: "No focused window.", tone: .error, display: DisplayID(3)))
        ])
        #expect(driver.state.launcher == nil)

        let selfApp = FocusProbe(accessibility: .granted, frontmost: .selfApp, displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 2500, y: 500), previousApp: nil)
        _ = driver.send(.hotkeyPressed(selfApp))
        _ = driver.send(.queryChanged("move"))
        let selfEffects = driver.send(.submit)
        #expect(selfEffects == [
            .dismissLauncher(refocus: nil),
            .showHUD(HUD(
                text: "Vela can't use its own window. Focus another app's window, then press the hotkey.",
                tone: .error,
                display: DisplayID(3)
            ))
        ])
        #expect(driver.state.launcher == nil)
    }

    // MARK: - Argument mode

    @Test func argumentFlowResizeValidatesLiveAndRunsWithExactSize() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("resize"))
        let enteredView = try Fixture.firstPresentedView(driver.send(.submit))
        let argument = try #require(Fixture.argumentView(enteredView))
        #expect(argument.command == .resizeWindow)
        #expect(argument.title == "Resize Window…")
        #expect(argument.prompt == ArgumentKind.size.prompt)
        #expect(argument.placeholder == "1920x1080")
        #expect(argument.text == "")
        #expect(argument.feedback == .empty)
        #expect(argument.hints == ["↵ Apply", "esc Back"])
        #expect(driver.state.launcher?.mode == .argument(ArgumentState(command: .resizeWindow, returnQuery: "resize", text: "")))
        #expect(driver.send(.submit).isEmpty)
        #expect(driver.state.launcher != nil)

        let invalidView = try #require(Fixture.argumentView(try Fixture.firstPresentedView(driver.send(.argumentChanged("0 5")))))
        #expect(invalidView.text == "0 5")
        #expect(invalidView.feedback == .invalid("Width and height must be positive whole numbers."))
        #expect(driver.send(.submit).isEmpty)
        #expect(driver.state.launcher?.mode == .argument(ArgumentState(command: .resizeWindow, returnQuery: "resize", text: "0 5")))

        let malformedView = try #require(Fixture.argumentView(try Fixture.firstPresentedView(driver.send(.argumentChanged("abc")))))
        #expect(malformedView.feedback == .invalid("Enter width and height, for example 1920x1080."))

        let validView = try #require(Fixture.argumentView(try Fixture.firstPresentedView(driver.send(.argumentChanged("1920 1080")))))
        #expect(validView.feedback == .valid(preview: "1920 × 1080"))

        let submit = driver.send(.submit)
        let expected = AXFrame(x: 100, y: 100, width: 1920, height: 1080)
        #expect(submit == [
            .dismissLauncher(refocus: nil),
            .run(.setFrame(Fixture.windowKey, expected), id: OperationID(1), refocus: 501)
        ])
        #expect(driver.state.launcher == nil)

        let finish = driver.send(.operationFinished(OperationResult(id: OperationID(1), outcome: .succeeded(.applied))))
        #expect(finish == [.showHUD(HUD(text: "Resize Window…", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [Fixture.defaultWindowFrame])
        #expect(driver.state.recents == [.resizeWindow])
    }

    @Test func argumentFlowMoveWindowAcceptsNegativeCoordinatesWithoutClamping() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("move window"))
        let argument = try #require(Fixture.argumentView(try Fixture.firstPresentedView(driver.send(.submit))))
        #expect(argument.command == .moveWindow)
        #expect(argument.title == "Move Window…")
        #expect(argument.prompt == ArgumentKind.position.prompt)
        #expect(argument.placeholder == "100,100")

        let valid = try #require(Fixture.argumentView(try Fixture.firstPresentedView(driver.send(.argumentChanged("-100,-50")))))
        #expect(valid.feedback == .valid(preview: "-100, -50"))

        let submit = driver.send(.submit)
        #expect(submit == [
            .dismissLauncher(refocus: nil),
            .run(.setFrame(Fixture.windowKey, AXFrame(x: -100, y: -50, width: 800, height: 600)), id: OperationID(1), refocus: 501)
        ])
        let finish = driver.send(.operationFinished(OperationResult(id: OperationID(1), outcome: .succeeded(.applied))))
        #expect(finish == [.showHUD(HUD(text: "Move Window…", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.recents == [.moveWindow])
    }

    @Test func argumentEscapeReturnsToSearchWithOriginalQueryAndCommandSelected() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("resize"))
        _ = driver.send(.submit)
        _ = driver.send(.argumentChanged("100x200"))

        let escaped = driver.send(.escape)
        #expect(escaped.count == 1)
        let view = try Fixture.firstPresentedView(escaped)
        let search = try #require(Fixture.searchView(view))
        #expect(search.query == "resize")
        #expect(search.selected == .command(.resizeWindow))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "resize", selected: .command(.resizeWindow))))

        let reentered = try #require(Fixture.argumentView(try Fixture.firstPresentedView(driver.send(.submit))))
        #expect(reentered.text == "")
        #expect(reentered.feedback == .empty)
    }

    @Test func eventsThatDoNotMatchTheCurrentModeAreIgnored() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        #expect(driver.send(.argumentChanged("x")).isEmpty)
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "", selected: .command(.toggleFullscreen))))

        _ = driver.send(.queryChanged("resize"))
        _ = driver.send(.submit)
        #expect(driver.send(.queryChanged("x")).isEmpty)
        #expect(driver.send(.highlight(.command(.leftHalf))).isEmpty)
        #expect(driver.send(.moveSelection(.down)).isEmpty)
        #expect(driver.state.launcher?.mode == .argument(ArgumentState(command: .resizeWindow, returnQuery: "resize", text: "")))

        let denied = FocusProbe(accessibility: .denied, frontmost: .noWindow(pid: 42), displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: 42)
        var onboarding = LauncherDriver()
        _ = onboarding.send(.hotkeyPressed(denied))
        #expect(onboarding.send(.queryChanged("x")).isEmpty)
        #expect(onboarding.send(.argumentChanged("x")).isEmpty)
        #expect(onboarding.send(.highlight(.command(.leftHalf))).isEmpty)
        #expect(onboarding.send(.moveSelection(.down)).isEmpty)
        #expect(onboarding.state.launcher?.mode == .onboarding(OnboardingState()))
    }

    // MARK: - History, restore, and failures

    @Test func restorePeeksAtPlanTimePopsOnSuccessAndFailsWhenEmpty() throws {
        var driver = LauncherDriver()
        let original = Fixture.defaultWindowFrame
        let leftHalf = Fixture.leftHalfFrame
        let rightHalf = AXFrame(x: 756, y: 25, width: 756, height: 932)

        var result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: original))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, leftHalf)])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original])

        result = driver.invokeLauncher(query: "right", target: Fixture.target(frame: leftHalf))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, rightHalf)])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original, leftHalf])
        #expect(driver.state.recents == [.rightHalf, .leftHalf])

        result = driver.invokeLauncher(query: "restore", target: Fixture.target(frame: rightHalf), finish: false)
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, leftHalf)])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original, leftHalf])
        let restoreID = try #require(result.id)
        let finished = driver.send(.operationFinished(OperationResult(id: restoreID, outcome: .succeeded(.applied))))
        #expect(finished == [.showHUD(HUD(text: "Restored", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original])
        #expect(driver.state.recents == [.restore, .rightHalf, .leftHalf])

        result = driver.invokeLauncher(query: "restore", target: Fixture.target(frame: leftHalf))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, original)])
        #expect(result.finish == [.showHUD(HUD(text: "Restored", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)
        #expect(driver.state.recents == [.restore, .rightHalf, .leftHalf])

        result = driver.invokeLauncher(query: "restore", target: Fixture.target(frame: original))
        #expect(result.submit == [
            .dismissLauncher(refocus: 501),
            .showHUD(HUD(text: "Nothing to restore for this window.", tone: .error, display: DisplayID(1)))
        ])
        #expect(result.id == nil)
        #expect(driver.state.launcher == nil)
        #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)
        #expect(driver.state.recents == [.restore, .rightHalf, .leftHalf])
    }

    @Test func failedRestoreKeepsHistoryAndRecentsAndClearsRepeat() {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        let original = Fixture.defaultWindowFrame
        let leftHalf = Fixture.leftHalfFrame
        var result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: original))
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original])
        #expect(driver.state.repeatState?.step == 0)
        #expect(driver.state.recents == [.leftHalf])

        result = driver.invokeLauncher(
            query: "restore",
            target: Fixture.target(frame: leftHalf),
            outcome: .failed("Couldn't move this window.")
        )
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, original)])
        #expect(result.finish == [.showHUD(HUD(text: "Couldn't move this window.", tone: .error, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original])
        #expect(driver.state.recents == [.leftHalf])
        #expect(driver.state.repeatState == nil)
    }

    @Test func noOpSnapSuppressesHistoryPushWithinHalfPointTolerance() {
        var driver = LauncherDriver()
        let result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: Fixture.leftHalfFrame))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, Fixture.leftHalfFrame)])
        #expect(result.finish == [.showHUD(HUD(text: "Left Half", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)
        #expect(driver.state.recents == [.leftHalf])

        let nearly = AXFrame(x: 0.4, y: 25, width: 755.2, height: 932)
        let nearlyResult = driver.invokeLauncher(query: "left", target: Fixture.target(frame: nearly))
        #expect(Fixture.operations(nearlyResult.submit) == [.setFrame(Fixture.windowKey, Fixture.leftHalfFrame)])
        #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)

        let shifted = AXFrame(x: 1, y: 25, width: 756, height: 932)
        let pushed = driver.invokeLauncher(query: "left", target: Fixture.target(frame: shifted))
        #expect(Fixture.operations(pushed.submit) == [.setFrame(Fixture.windowKey, Fixture.leftHalfFrame)])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [shifted])
    }

    @Test func failedCycleRepeatClearsSequenceAndNextPressStartsFresh() {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        let original = Fixture.defaultWindowFrame
        let leftHalf = Fixture.leftHalfFrame
        var result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: original))
        #expect(driver.state.repeatState?.step == 0)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original])

        result = driver.invokeLauncher(
            query: "left",
            target: Fixture.target(frame: leftHalf),
            outcome: .failed("Couldn't move this window.")
        )
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, AXFrame(x: 0, y: 25, width: 1008, height: 932))])
        #expect(result.finish == [.showHUD(HUD(text: "Couldn't move this window.", tone: .error, display: DisplayID(1)))])
        #expect(driver.state.repeatState == nil)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original])
        #expect(driver.state.recents == [.leftHalf])

        result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: leftHalf))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, leftHalf)])
        #expect(result.finish == [.showHUD(HUD(text: "Left Half", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.repeatState?.step == 0)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original])
    }

    @Test func failedCommandValidationClearsRepeatSequence() {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        _ = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(driver.state.repeatState?.step == 0)

        let badArgument = driver.invokeDeeplink(
            "vela://run?command=resize-window&arg=0x5",
            probe: Fixture.probe()
        )
        #expect(badArgument.effects == [.showHUD(HUD(
            text: "Width and height must be positive whole numbers.",
            tone: .error,
            display: DisplayID(1)
        ))])
        #expect(driver.state.repeatState == nil)

        _ = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(driver.state.repeatState?.step == 0)

        let noWindow = FocusProbe(
            accessibility: .granted,
            frontmost: .noWindow(pid: 777),
            displays: Fixture.layout,
            pointer: CGPoint(x: 700, y: 500),
            previousApp: 777
        )
        _ = driver.send(.hotkeyPressed(noWindow))
        _ = driver.send(.queryChanged("resize"))
        let submit = driver.send(.submit)
        #expect(submit == [
            .dismissLauncher(refocus: 777),
            .showHUD(HUD(text: "No focused window.", tone: .error, display: DisplayID(1)))
        ])
        #expect(driver.state.repeatState == nil)
    }

    @Test func operationIDsIncrementAcrossRunsEvenAfterFailure() {
        var driver = LauncherDriver()
        var result = driver.invokeLauncher(query: "left", target: Fixture.target(), outcome: .failed("Nope"))
        #expect(result.id == OperationID(1))
        #expect(driver.state.repeatState == nil)
        result = driver.invokeLauncher(query: "center", target: Fixture.target())
        #expect(result.id == OperationID(2))
        let pendingThird = driver.invokeLauncher(query: "maximize", target: Fixture.target(), finish: false)
        #expect(pendingThird.id == OperationID(3))
    }

    // MARK: - Side effects

    @Test func minimizeDisplayHUDsRecentsAndDeeplinkBehavior() {
        var driver = LauncherDriver()
        var result = driver.invokeLauncher(query: "minimize", target: Fixture.target(), outcome: .succeeded(.minimized(count: 4)))
        #expect(Fixture.operations(result.submit) == [.minimizeDisplay(DisplayID(1))])
        #expect(Fixture.dismissRefocus(result.submit)?.refocus == nil)
        #expect(Fixture.runEffects(result.submit).first?.refocus == 501)
        #expect(result.finish == [.showHUD(HUD(text: "Minimized 4 windows", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.recents == [.minimizeDisplay])
        #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)

        result = driver.invokeLauncher(query: "minimize", target: Fixture.target(), outcome: .succeeded(.minimized(count: 0)))
        #expect(result.finish == [.showHUD(HUD(text: "No windows to minimize.", tone: .info, display: DisplayID(1)))])
        #expect(driver.state.recents == [.minimizeDisplay])

        result = driver.invokeLauncher(
            query: "minimize",
            target: Fixture.target(),
            outcome: .failed("Couldn't minimize the windows on this display.")
        )
        #expect(result.finish == [.showHUD(HUD(
            text: "Couldn't minimize the windows on this display.",
            tone: .error,
            display: DisplayID(1)
        ))])

        var script = LauncherDriver()
        let viaLink = script.invokeDeeplink(
            "vela://run?command=minimize-display",
            probe: Fixture.probe(),
            outcome: .succeeded(.minimized(count: 2))
        )
        #expect(Fixture.operations(viaLink.effects) == [.minimizeDisplay(DisplayID(1))])
        #expect(viaLink.finish == [.showHUD(HUD(text: "Minimized 2 windows", tone: .success, display: DisplayID(1)))])
        #expect(script.state.recents.isEmpty)
    }

    @Test func minimizeDisplayTargetsTheWindowDisplayNotPointerDisplay() {
        var driver = LauncherDriver(displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 700, y: 500))
        let targetOnRight = Fixture.target(frame: AXFrame(x: 2000, y: 100, width: 500, height: 400))
        let result = driver.invokeLauncher(query: "minimize", target: targetOnRight, outcome: .succeeded(.minimized(count: 1)))
        #expect(Fixture.operations(result.submit) == [.minimizeDisplay(DisplayID(3))])
        #expect(Fixture.runEffects(result.submit).first?.refocus == 501)
        #expect(result.finish == [.showHUD(HUD(text: "Minimized 1 windows", tone: .success, display: DisplayID(3)))])
    }

    @Test func fullscreenAndAppWindowSideEffectsDoNotTouchHistory() {
        var driver = LauncherDriver()
        _ = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [Fixture.defaultWindowFrame])

        var result = driver.invokeLauncher(query: "fullscreen", target: Fixture.target(frame: Fixture.leftHalfFrame))
        #expect(Fixture.operations(result.submit) == [.toggleFullScreen(Fixture.windowKey)])
        #expect(Fixture.dismissRefocus(result.submit)?.refocus == nil)
        #expect(Fixture.runEffects(result.submit).first?.refocus == 501)
        #expect(result.finish == [.showHUD(HUD(text: "Toggle Fullscreen", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [Fixture.defaultWindowFrame])

        result = driver.invokeLauncher(query: "next app window", target: Fixture.target(frame: Fixture.leftHalfFrame))
        #expect(Fixture.operations(result.submit) == [.cycleAppWindow(Fixture.windowKey, step: .next)])
        #expect(result.finish == [.showHUD(HUD(text: "Next App Window", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [Fixture.defaultWindowFrame])
        #expect(driver.state.recents == [.nextAppWindow, .toggleFullscreen, .leftHalf])
    }

    @Test func singleDisplayNoticeFallsBackToTargetPidWhenPreviousAppIsNil() {
        var driver = LauncherDriver()
        let probe = FocusProbe(accessibility: .granted, frontmost: .window(Fixture.target()), displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: nil)
        _ = driver.send(.hotkeyPressed(probe))
        #expect(driver.state.launcher?.previousApp == nil)
        _ = driver.send(.queryChanged("next display"))
        let effects = driver.send(.submit)
        #expect(effects == [
            .dismissLauncher(refocus: 501),
            .showHUD(HUD(text: "Only one display is connected.", tone: .info, display: DisplayID(1)))
        ])
        #expect(driver.state.launcher == nil)
    }

    @Test func moveSelectionWrapsAcrossSectionsOnEmptyQuery() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let up = try Fixture.firstPresentedView(driver.send(.moveSelection(.up)))
        #expect(try #require(Fixture.searchView(up)).selected == .command(.previousDesktop))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "", selected: .command(.previousDesktop))))
        let down = try Fixture.firstPresentedView(driver.send(.moveSelection(.down)))
        #expect(try #require(Fixture.searchView(down)).selected == .command(.toggleFullscreen))
        let hoverLast = try Fixture.firstPresentedView(driver.send(.highlight(.command(.previousDesktop))))
        #expect(try #require(Fixture.searchView(hoverLast)).selected == .command(.previousDesktop))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "", selected: .command(.previousDesktop))))
    }

    @Test func argumentResizeMatchingCurrentFrameIsNoOpAndPushesNoHistory() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("resize"))
        _ = driver.send(.submit)
        _ = driver.send(.argumentChanged("800x600"))
        let submit = driver.send(.submit)
        #expect(submit == [
            .dismissLauncher(refocus: nil),
            .run(.setFrame(Fixture.windowKey, Fixture.defaultWindowFrame), id: OperationID(1), refocus: 501)
        ])
        let finish = driver.send(.operationFinished(OperationResult(id: OperationID(1), outcome: .succeeded(.applied))))
        #expect(finish == [.showHUD(HUD(text: "Resize Window…", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)
        #expect(driver.state.recents == [.resizeWindow])
    }

    @Test func singleDisplayNoticeFromLauncherClosesWithRefocusAndInfoHUD() {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        _ = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(driver.state.repeatState?.step == 0)

        let effects = driver.invokeLauncher(query: "next display", target: Fixture.target(frame: Fixture.leftHalfFrame), finish: false).submit
        #expect(effects == [
            .dismissLauncher(refocus: 501),
            .showHUD(HUD(text: "Only one display is connected.", tone: .info, display: DisplayID(1)))
        ])
        #expect(driver.state.launcher == nil)
        #expect(driver.state.repeatState == nil)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [Fixture.defaultWindowFrame])
        #expect(driver.state.recents == [.leftHalf])
    }

    @Test func singleDisplayNoticeFromDeeplinkOnlyShowsHUDAndLeavesLauncherOpen() {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let before = driver.state.launcherView
        let effects = driver.send(.urlOpened(Fixture.url("vela://run?command=next-display"), probe: Fixture.probe()))
        #expect(effects == [.showHUD(HUD(text: "Only one display is connected.", tone: .info, display: DisplayID(1)))])
        #expect(driver.state.launcher != nil)
        #expect(driver.state.launcherView == before)

        var script = LauncherDriver()
        let scriptEffects = script.send(.urlOpened(Fixture.url("vela://run?command=next-display"), probe: Fixture.probe()))
        #expect(scriptEffects == [.showHUD(HUD(text: "Only one display is connected.", tone: .info, display: DisplayID(1)))])
        #expect(script.state.launcher == nil)
    }

    @Test func nextDisplayTransfersNormalizedFrameToNeighborAndRestoreReturns() {
        let displayA = DisplaySnapshot(id: DisplayID(1), bounds: AXFrame(x: 0, y: 0, width: 1000, height: 1000), visible: AXFrame(x: 0, y: 0, width: 1000, height: 1000))
        let displayB = DisplaySnapshot(id: DisplayID(2), bounds: AXFrame(x: 2000, y: 0, width: 2000, height: 500), visible: AXFrame(x: 2000, y: 0, width: 2000, height: 500))
        let layout = DisplayLayout([displayA, displayB])
        var driver = LauncherDriver(displays: layout, pointer: CGPoint(x: 500, y: 500))
        let windowFrame = AXFrame(x: 250, y: 100, width: 500, height: 400)

        let result = driver.invokeLauncher(query: "next display", target: Fixture.target(frame: windowFrame))
        let movedFrame = AXFrame(x: 2500, y: 50, width: 1000, height: 200)
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, movedFrame)])
        #expect(Fixture.runEffects(result.submit).first?.refocus == 501)
        #expect(result.finish == [.showHUD(HUD(text: "Next Display", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [windowFrame])
        #expect(driver.state.recents == [.nextDisplay])

        let back = driver.invokeLauncher(query: "previous display", target: Fixture.target(frame: movedFrame))
        #expect(Fixture.operations(back.submit) == [.setFrame(Fixture.windowKey, windowFrame)])
        #expect(back.finish == [.showHUD(HUD(text: "Previous Display", tone: .success, display: DisplayID(2)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [windowFrame, movedFrame])

        let restore = driver.invokeLauncher(query: "restore", target: Fixture.target(frame: windowFrame))
        #expect(Fixture.operations(restore.submit) == [.setFrame(Fixture.windowKey, movedFrame)])
        #expect(restore.finish == [.showHUD(HUD(text: "Restored", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [windowFrame])
    }
}
