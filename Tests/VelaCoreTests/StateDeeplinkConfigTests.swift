import CoreGraphics
import Foundation
import Testing
import VelaCore

@Suite("Repeat flows, deeplinks, and config events")
struct StateDeeplinkConfigTests {
    // MARK: - Repeat modes

    @Test func repeatCycleAdvancesHalfTwoThirdsOneThirdAndWrapsWithinTwoSeconds() throws {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        let original = Fixture.defaultWindowFrame
        let half = AXFrame(x: 0, y: 25, width: 756, height: 932)
        let twoThirds = AXFrame(x: 0, y: 25, width: 1008, height: 932)
        let oneThird = AXFrame(x: 0, y: 25, width: 504, height: 932)
        let t0 = driver.now

        var result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: original))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, half)])
        #expect(result.finish == [.showHUD(HUD(text: "Left Half", tone: .success, display: DisplayID(1)))])
        let first = try #require(driver.state.repeatState)
        #expect(first.command == .leftHalf)
        #expect(first.window == Fixture.windowKey)
        #expect(first.step == 0)
        #expect(first.target == half)
        #expect(first.appliedAt == t0)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original])

        driver.advance(.seconds(1))
        result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: half))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, twoThirds)])
        let second = try #require(driver.state.repeatState)
        #expect(second.step == 1)
        #expect(second.target == twoThirds)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original, half])

        driver.advance(.seconds(2))
        result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: twoThirds))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, oneThird)])
        let third = try #require(driver.state.repeatState)
        #expect(third.step == 2)
        #expect(third.target == oneThird)

        driver.advance(.milliseconds(500))
        result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: oneThird))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, half)])
        let fourth = try #require(driver.state.repeatState)
        #expect(fourth.step == 0)
        #expect(fourth.target == half)
        #expect(driver.state.recents == [.leftHalf])
    }

    @Test func repeatCycleResetsAfterTimeoutFrameDriftOrWindowChange() throws {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        _ = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(driver.state.repeatState?.step == 0)

        driver.advance(.seconds(2) + .milliseconds(1))
        let expired = driver.invokeLauncher(query: "left", target: Fixture.target(frame: Fixture.leftHalfFrame))
        #expect(Fixture.operations(expired.submit) == [.setFrame(Fixture.windowKey, Fixture.leftHalfFrame)])
        #expect(driver.state.repeatState?.step == 0)
        #expect(driver.state.repeatState?.target == Fixture.leftHalfFrame)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [Fixture.defaultWindowFrame])

        driver.advance(.milliseconds(500))
        let driftedFrame = AXFrame(x: 3, y: 25, width: 753, height: 932)
        let drifted = driver.invokeLauncher(query: "left", target: Fixture.target(frame: driftedFrame))
        #expect(Fixture.operations(drifted.submit) == [.setFrame(Fixture.windowKey, Fixture.leftHalfFrame)])
        #expect(driver.state.repeatState?.step == 0)

        driver.advance(.milliseconds(500))
        let otherWindow = Fixture.target(frame: Fixture.leftHalfFrame, key: Fixture.secondWindowKey)
        let other = driver.invokeLauncher(query: "left", target: otherWindow)
        #expect(Fixture.operations(other.submit) == [.setFrame(Fixture.secondWindowKey, Fixture.leftHalfFrame)])
        #expect(driver.state.repeatState?.window == Fixture.secondWindowKey)
        #expect(driver.state.repeatState?.step == 0)
        #expect(driver.state.history.frames(for: Fixture.secondWindowKey).isEmpty)
    }

    @Test func repeatOtherCommandOrOtherActionClearsOrReplacesSequence() throws {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        _ = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(driver.state.repeatState?.command == .leftHalf)

        driver.advance(.milliseconds(500))
        let rightResult = driver.invokeLauncher(query: "right", target: Fixture.target(frame: Fixture.leftHalfFrame))
        #expect(Fixture.operations(rightResult.submit) == [.setFrame(Fixture.windowKey, AXFrame(x: 756, y: 25, width: 756, height: 932))])
        #expect(driver.state.repeatState?.command == .rightHalf)
        #expect(driver.state.repeatState?.step == 0)

        driver.advance(.milliseconds(500))
        let centerResult = driver.invokeLauncher(
            query: "center",
            target: Fixture.target(frame: AXFrame(x: 756, y: 25, width: 756, height: 932))
        )
        #expect(Fixture.operations(centerResult.submit) == [.setFrame(Fixture.windowKey, AXFrame(x: 378, y: 25, width: 756, height: 932))])
        #expect(driver.state.repeatState == nil)

        driver.advance(.milliseconds(500))
        let fresh = driver.invokeLauncher(
            query: "left",
            target: Fixture.target(frame: AXFrame(x: 378, y: 25, width: 756, height: 932))
        )
        #expect(Fixture.operations(fresh.submit) == [.setFrame(Fixture.windowKey, AXFrame(x: 0, y: 25, width: 756, height: 932))])
        #expect(driver.state.repeatState?.step == 0)
    }

    @Test func snapModeAlwaysReturnsHalfFrameAndNeverInstallsRepeat() {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .snap))
        _ = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(driver.state.repeatState == nil)

        driver.advance(.milliseconds(500))
        let twoThirds = AXFrame(x: 0, y: 25, width: 1008, height: 932)
        let second = driver.invokeLauncher(query: "left", target: Fixture.target(frame: twoThirds))
        #expect(Fixture.operations(second.submit) == [.setFrame(Fixture.windowKey, Fixture.leftHalfFrame)])
        #expect(driver.state.repeatState == nil)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [Fixture.defaultWindowFrame, twoThirds])
    }

    @Test func repeatNextDisplayMovesHalfToNextDisplayAndWraps() throws {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .nextDisplay), displays: Fixture.twoDisplayLayout)
        let original = Fixture.defaultWindowFrame
        let mainLeft = AXFrame(x: 0, y: 25, width: 756, height: 932)
        let rightLeft = AXFrame(x: 1512, y: 25, width: 960, height: 1055)

        var result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: original))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, mainLeft)])
        #expect(driver.state.repeatState?.step == 0)
        #expect(driver.state.repeatState?.target == mainLeft)

        driver.advance(.milliseconds(500))
        result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: mainLeft))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, rightLeft)])
        #expect(result.finish == [.showHUD(HUD(text: "Left Half", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.repeatState?.step == 1)
        #expect(driver.state.repeatState?.target == rightLeft)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original, mainLeft])

        driver.advance(.milliseconds(500))
        result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: rightLeft))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, mainLeft)])
        #expect(result.finish == [.showHUD(HUD(text: "Left Half", tone: .success, display: DisplayID(3)))])
        #expect(driver.state.repeatState?.step == 2)
        #expect(driver.state.repeatState?.target == mainLeft)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original, mainLeft, rightLeft])
    }

    @Test func repeatNextDisplayOnSingleDisplayStaysPutAndInstallsSequenceOnNoOp() throws {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .nextDisplay))
        let original = Fixture.defaultWindowFrame
        var result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: original))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, Fixture.leftHalfFrame)])
        #expect(driver.state.repeatState?.step == 0)

        driver.advance(.milliseconds(500))
        result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: Fixture.leftHalfFrame))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, Fixture.leftHalfFrame)])
        #expect(result.finish == [.showHUD(HUD(text: "Left Half", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.repeatState?.step == 1)
        #expect(driver.state.repeatState?.target == Fixture.leftHalfFrame)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original])
    }

    @Test func cycleInstallsFreshSequenceOnNoOpHalfSoNextPressAdvances() throws {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        var result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: Fixture.leftHalfFrame))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, Fixture.leftHalfFrame)])
        #expect(result.finish == [.showHUD(HUD(text: "Left Half", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)
        #expect(driver.state.repeatState?.step == 0)
        #expect(driver.state.repeatState?.target == Fixture.leftHalfFrame)

        driver.advance(.milliseconds(500))
        result = driver.invokeLauncher(query: "left", target: Fixture.target(frame: Fixture.leftHalfFrame))
        #expect(Fixture.operations(result.submit) == [.setFrame(Fixture.windowKey, AXFrame(x: 0, y: 25, width: 1008, height: 932))])
        #expect(driver.state.repeatState?.step == 1)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [Fixture.leftHalfFrame])
    }

    // MARK: - Deeplink parity and target resolution

    @Test func deeplinkAndLauncherProduceSameOperationWithDifferentFocusAndRecents() throws {
        let t0 = ContinuousClock.now
        let window = Fixture.target()
        let probe = FocusProbe(accessibility: .granted, frontmost: .window(window), displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: 501)

        var launcher = VelaState()
        _ = launcher.handle(.hotkeyPressed(probe), now: t0)
        _ = launcher.handle(.queryChanged("left"), now: t0)
        let fromPanel = launcher.handle(.submit, now: t0.advanced(by: .milliseconds(300)))

        var script = VelaState()
        let fromLink = script.handle(
            .urlOpened(Fixture.url("vela://run?command=left-half"), probe: probe),
            now: t0.advanced(by: .milliseconds(300))
        )

        let panelRun = try #require(Fixture.firstRun(fromPanel))
        let linkRun = try #require(Fixture.firstRun(fromLink))
        let expected = WindowOperation.setFrame(window.window, AXFrame(x: 0, y: 25, width: 756, height: 932))
        #expect(panelRun.operation == expected)
        #expect(linkRun.operation == expected)
        #expect(panelRun.id == OperationID(1))
        #expect(linkRun.id == OperationID(1))
        #expect(fromPanel.first == .dismissLauncher(refocus: nil))
        #expect(panelRun.refocus == 501)
        #expect(fromLink == [.run(expected, id: OperationID(1), refocus: nil)])

        let panelDone = launcher.handle(
            .operationFinished(OperationResult(id: panelRun.id, outcome: .succeeded(.applied))),
            now: t0.advanced(by: .seconds(1))
        )
        let linkDone = script.handle(
            .operationFinished(OperationResult(id: linkRun.id, outcome: .succeeded(.applied))),
            now: t0.advanced(by: .seconds(1))
        )
        #expect(panelDone == [.showHUD(HUD(text: "Left Half", tone: .success, display: DisplayID(1)))])
        #expect(linkDone == panelDone)
        #expect(launcher.history == script.history)
        #expect(launcher.repeatState == script.repeatState)
        #expect(launcher.recents == [.leftHalf])
        #expect(script.recents.isEmpty)
    }

    @Test func deeplinkResizeMoveAndRestoreShareArgumentAndHistoryPath() throws {
        var driver = LauncherDriver()
        let original = Fixture.defaultWindowFrame
        let resized = AXFrame(x: 100, y: 100, width: 1200, height: 800)
        let moved = AXFrame(x: -50, y: 75, width: 1200, height: 800)

        var result = driver.invokeDeeplink("vela://resize?width=1200&height=800", probe: Fixture.probe())
        #expect(Fixture.operations(result.effects) == [.setFrame(Fixture.windowKey, resized)])
        #expect(Fixture.runEffects(result.effects).first?.refocus == nil)
        #expect(result.effects.first != .dismissLauncher(refocus: nil))
        #expect(result.finish == [.showHUD(HUD(text: "Resize Window…", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original])

        result = driver.invokeDeeplink("vela://move?x=-50&y=75", probe: Fixture.probe(frontmost: .window(Fixture.target(frame: resized))))
        #expect(Fixture.operations(result.effects) == [.setFrame(Fixture.windowKey, moved)])
        #expect(result.finish == [.showHUD(HUD(text: "Move Window…", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original, resized])

        result = driver.invokeDeeplink("vela://run?command=restore", probe: Fixture.probe(frontmost: .window(Fixture.target(frame: moved))))
        #expect(Fixture.operations(result.effects) == [.setFrame(Fixture.windowKey, resized)])
        #expect(result.finish == [.showHUD(HUD(text: "Restored", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [original])

        result = driver.invokeDeeplink("vela://run?command=restore", probe: Fixture.probe(frontmost: .window(Fixture.target(frame: resized))))
        #expect(Fixture.operations(result.effects) == [.setFrame(Fixture.windowKey, original)])
        #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)

        result = driver.invokeDeeplink("vela://run?command=restore", probe: Fixture.probe(frontmost: .window(Fixture.target(frame: original))))
        #expect(result.effects == [.showHUD(HUD(text: "Nothing to restore for this window.", tone: .error, display: DisplayID(1)))])
        #expect(result.id == nil)
        #expect(driver.state.recents.isEmpty)
    }

    @Test func deeplinkLauncherOpensSearchWithPrefilledQueryAndSelection() throws {
        var driver = LauncherDriver()
        let view = try Fixture.firstPresentedView(driver.send(.urlOpened(Fixture.url("vela://launcher?query=resize"), probe: Fixture.probe())))
        let search = try #require(Fixture.searchView(view))
        #expect(search.query == "resize")
        #expect(search.selected == .command(.resizeWindow))
        #expect(search.sections.count == 1)
        #expect(search.sections.first?.title == nil)
        #expect(search.emptyMessage == nil)
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "resize", selected: .command(.resizeWindow))))

        var webDriver = LauncherDriver()
        let webView = try Fixture.firstPresentedView(webDriver.send(.urlOpened(Fixture.url("vela://launcher?query=zzzz"), probe: Fixture.probe())))
        let webSearch = try #require(Fixture.searchView(webView))
        #expect(webSearch.query == "zzzz")
        #expect(webSearch.selected == .fileSearch)
        #expect(webSearch.sections.first?.rows.map(\.id) == [.fileSearch, .webSearch])
        #expect(webSearch.emptyMessage == nil)
        #expect(webDriver.state.launcher?.mode == .search(SearchState(query: "zzzz", selected: .fileSearch)))
    }

    @Test func deeplinkLauncherWithDeniedProbeShowsOnboardingIgnoringQuery() throws {
        var driver = LauncherDriver()
        let denied = FocusProbe(accessibility: .denied, frontmost: .noWindow(pid: 42), displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: 42)
        let view = try Fixture.firstPresentedView(driver.send(.urlOpened(Fixture.url("vela://launcher?query=left"), probe: denied)))
        #expect(Fixture.onboardingView(view) != nil)
        #expect(driver.state.launcher?.mode == .onboarding(OnboardingState()))
        #expect(driver.state.launcher?.targetAbsence == .accessibilityDenied)
        #expect(driver.state.launcher?.previousApp == 42)
    }

    @Test func deeplinkLauncherWhileOpenPresentsCurrentViewAndIgnoresQuery() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("left"))
        let current = try #require(driver.state.launcherView)
        let effects = driver.send(.urlOpened(Fixture.url("vela://launcher?query=right"), probe: Fixture.probe()))
        #expect(effects == [.presentLauncher(current)])
        #expect(driver.state.launcherView == current)
        #expect(Fixture.searchView(current)?.query == "left")

        let denied = FocusProbe(accessibility: .denied, frontmost: .noWindow(pid: 42), displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: 42)
        var onboarding = LauncherDriver()
        _ = onboarding.send(.hotkeyPressed(denied))
        let onboardingView = try #require(onboarding.state.launcherView)
        let onboardingEffects = onboarding.send(.urlOpened(Fixture.url("vela://launcher?query=left"), probe: Fixture.probe()))
        #expect(onboardingEffects == [.presentLauncher(onboardingView)])
    }

    @Test func deeplinkRunWhileLauncherOpenUsesSessionTargetAndClosesOnSuccess() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe(previousApp: 501)))
        let selfProbe = FocusProbe(accessibility: .granted, frontmost: .selfApp, displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: nil)
        let effects = driver.send(.urlOpened(Fixture.url("vela://run?command=left-half"), probe: selfProbe))
        let expected = WindowOperation.setFrame(Fixture.windowKey, Fixture.leftHalfFrame)
        #expect(effects == [
            .dismissLauncher(refocus: nil),
            .run(expected, id: OperationID(1), refocus: 501)
        ])
        #expect(driver.state.launcher == nil)
        let finish = driver.send(.operationFinished(OperationResult(id: OperationID(1), outcome: .succeeded(.applied))))
        #expect(finish == [.showHUD(HUD(text: "Left Half", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.recents.isEmpty)
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [Fixture.defaultWindowFrame])
    }

    @Test func deeplinkRunErrorWhileLauncherOpenLeavesLauncherUntouched() throws {
        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("left"))
        let before = try #require(driver.state.launcherView)
        let selfProbe = FocusProbe(accessibility: .granted, frontmost: .selfApp, displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: nil)

        let restoreEffects = driver.send(.urlOpened(Fixture.url("vela://run?command=restore"), probe: selfProbe))
        #expect(restoreEffects == [.showHUD(HUD(text: "Nothing to restore for this window.", tone: .error, display: DisplayID(1)))])
        #expect(driver.state.launcher != nil)
        #expect(driver.state.launcherView == before)

        let argEffects = driver.send(.urlOpened(Fixture.url("vela://run?command=left-half&arg=x"), probe: selfProbe))
        #expect(argEffects == [.showHUD(HUD(text: "Left Half doesn't take an argument.", tone: .error, display: DisplayID(1)))])
        #expect(driver.state.launcherView == before)

        let unknownEffects = driver.send(.urlOpened(Fixture.url("vela://run?command=nope"), probe: selfProbe))
        #expect(unknownEffects == [.showHUD(HUD(text: "Unknown command 'nope'.", tone: .error, display: DisplayID(1)))])
        #expect(driver.state.launcherView == before)
    }

    @Test func deeplinkProbeWindowOverridesOpenSessionTargetAndRefocusesIt() {
        var driver = LauncherDriver(displays: Fixture.twoDisplayLayout)
        let sessionTarget = Fixture.target(frame: AXFrame(x: 100, y: 100, width: 400, height: 300), key: Fixture.windowKey)
        _ = driver.send(.hotkeyPressed(Fixture.hotkeyProbe(sessionTarget, displays: Fixture.twoDisplayLayout)))
        let probeWindow = Fixture.target(frame: AXFrame(x: 2000, y: 100, width: 500, height: 400), key: Fixture.secondWindowKey)
        let probe = FocusProbe(accessibility: .granted, frontmost: .window(probeWindow), displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 700, y: 500), previousApp: 502)
        let effects = driver.send(.urlOpened(Fixture.url("vela://run?command=left-half"), probe: probe))
        let expected = WindowOperation.setFrame(Fixture.secondWindowKey, AXFrame(x: 1512, y: 25, width: 960, height: 1055))
        #expect(effects == [
            .dismissLauncher(refocus: nil),
            .run(expected, id: OperationID(1), refocus: 502)
        ])
        #expect(driver.state.launcher == nil)
    }

    @Test func warmPlainOpenDeeplinkRestoresFocusOnRunAndOnFailures() throws {
        let target = Fixture.target()
        let probe = FocusProbe(
            accessibility: .granted,
            frontmost: .window(target),
            displays: Fixture.layout,
            pointer: CGPoint(x: 700, y: 500),
            previousApp: 501,
            restoreFocusAfterURL: true
        )

        var runner = LauncherDriver()
        let run = runner.send(.urlOpened(Fixture.url("vela://run?command=left-half"), probe: probe))
        let expected = WindowOperation.setFrame(target.window, AXFrame(x: 0, y: 25, width: 756, height: 932))
        #expect(run == [.run(expected, id: OperationID(1), refocus: 501)])
        #expect(run.first != .dismissLauncher(refocus: 501))

        var badLink = LauncherDriver()
        let bad = badLink.send(.urlOpened(Fixture.url("vela://bogus"), probe: probe))
        #expect(bad == [
            .dismissLauncher(refocus: 501),
            .showHUD(HUD(
                text: "Unknown Vela link 'vela://bogus'. Try vela://launcher, vela://run, vela://resize, or vela://move.",
                tone: .error,
                display: DisplayID(1)
            ))
        ])

        var failing = LauncherDriver()
        let early = failing.send(.urlOpened(Fixture.url("vela://run?command=restore"), probe: probe))
        #expect(early == [
            .dismissLauncher(refocus: 501),
            .showHUD(HUD(text: "Nothing to restore for this window.", tone: .error, display: DisplayID(1)))
        ])

        var deniedDriver = LauncherDriver()
        let denied = FocusProbe(
            accessibility: .denied,
            frontmost: .selfApp,
            displays: Fixture.layout,
            pointer: CGPoint(x: 700, y: 500),
            previousApp: 501,
            restoreFocusAfterURL: true
        )
        let deniedEffects = deniedDriver.send(.urlOpened(Fixture.url("vela://run?command=left-half"), probe: denied))
        #expect(deniedEffects == [
            .dismissLauncher(refocus: 501),
            .showHUD(HUD(
                text: "Accessibility permission is required. Open System Settings › Privacy & Security › Accessibility and turn on Vela.",
                tone: .error,
                display: DisplayID(1)
            ))
        ])

        var backgroundDriver = LauncherDriver()
        let background = backgroundDriver.send(.urlOpened(Fixture.url("vela://run?command=restore"), probe: Fixture.probe()))
        #expect(background == [.showHUD(HUD(text: "Nothing to restore for this window.", tone: .error, display: DisplayID(1)))])
    }

    @Test func warmPlainOpenDesktopCommandRestoresFocusBeforePostingKeys() {
        let probe = FocusProbe(
            accessibility: .granted,
            frontmost: .noWindow(pid: 501),
            displays: Fixture.layout,
            pointer: CGPoint(x: 700, y: 500),
            previousApp: 501,
            restoreFocusAfterURL: true
        )
        var driver = LauncherDriver()
        let effects = driver.send(.urlOpened(Fixture.url("vela://run?command=next-desktop"), probe: probe))
        #expect(effects == [
            .dismissLauncher(refocus: 501),
            .run(.desktopKey(.next), id: OperationID(1), refocus: nil)
        ])
    }

    @Test func deeplinkWithoutSessionReportsAbsenceByProbeState() {
        let cases: [(FocusProbe, String)] = [
            (
                FocusProbe(accessibility: .granted, frontmost: .noWindow(pid: 0), displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: nil),
                "No focused window."
            ),
            (
                FocusProbe(accessibility: .granted, frontmost: .selfApp, displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: nil),
                "Vela can't use its own window. Focus another app's window, then press the hotkey."
            ),
            (
                FocusProbe(accessibility: .denied, frontmost: .noWindow(pid: 12), displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: 12),
                "Accessibility permission is required. Open System Settings › Privacy & Security › Accessibility and turn on Vela."
            )
        ]
        for (probe, message) in cases {
            var driver = LauncherDriver()
            let effects = driver.send(.urlOpened(Fixture.url("vela://run?command=left-half"), probe: probe))
            #expect(effects == [.showHUD(HUD(text: message, tone: .error, display: DisplayID(1)))])
            #expect(driver.state.launcher == nil)
            #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)
        }
    }

    @Test func deeplinkAbsenceWithOpenTargetlessLauncherLeavesLauncherOpen() throws {
        var driver = LauncherDriver(displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 2500, y: 500))
        let probe = FocusProbe(accessibility: .granted, frontmost: .noWindow(pid: 777), displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 2500, y: 500), previousApp: 777)
        _ = driver.send(.hotkeyPressed(probe))
        let before = try #require(driver.state.launcherView)
        let effects = driver.send(.urlOpened(Fixture.url("vela://run?command=restore"), probe: probe))
        #expect(effects == [.showHUD(HUD(text: "No focused window.", tone: .error, display: DisplayID(3)))])
        #expect(driver.state.launcher != nil)
        #expect(driver.state.launcherView == before)
    }

    @Test func deeplinkUnknownCommandAndArgumentErrorsFollowInvocationOrder() {
        var driver = LauncherDriver()
        let probe = Fixture.probe()
        let display = DisplayID(1)

        var result = driver.invokeDeeplink("vela://run?command=does-not-exist", probe: probe)
        #expect(result.effects == [.showHUD(HUD(text: "Unknown command 'does-not-exist'.", tone: .error, display: display))])
        #expect(result.id == nil)

        result = driver.invokeDeeplink("vela://run?command=does-not-exist&arg=12x12", probe: probe)
        #expect(result.effects == [.showHUD(HUD(text: "Unknown command 'does-not-exist'.", tone: .error, display: display))])

        result = driver.invokeDeeplink("vela://run?command=left-half&arg=anything", probe: probe)
        #expect(result.effects == [.showHUD(HUD(text: "Left Half doesn't take an argument.", tone: .error, display: display))])

        result = driver.invokeDeeplink("vela://run?command=left-half&arg=", probe: probe)
        #expect(result.effects == [.showHUD(HUD(text: "Left Half doesn't take an argument.", tone: .error, display: display))])

        result = driver.invokeDeeplink("vela://run?command=resize-window", probe: probe)
        #expect(result.effects == [.showHUD(HUD(text: "Resize Window needs a size, for example 1920x1080.", tone: .error, display: display))])

        result = driver.invokeDeeplink("vela://run?command=resize-window&arg=", probe: probe)
        #expect(result.effects == [.showHUD(HUD(text: "Resize Window needs a size, for example 1920x1080.", tone: .error, display: display))])

        result = driver.invokeDeeplink("vela://run?command=resize-window&arg=0x5", probe: probe)
        #expect(result.effects == [.showHUD(HUD(text: "Width and height must be positive whole numbers.", tone: .error, display: display))])

        result = driver.invokeDeeplink("vela://run?command=move-window&arg=abc", probe: probe)
        #expect(result.effects == [.showHUD(HUD(text: "Enter x and y, for example 100,100.", tone: .error, display: display))])

        result = driver.invokeDeeplink("vela://run?command=move-window&arg=", probe: probe)
        #expect(result.effects == [.showHUD(HUD(text: "Move Window needs a position, for example 100,100.", tone: .error, display: display))])

        result = driver.invokeDeeplink("vela://run?command=next-desktop&arg=x", probe: probe)
        #expect(result.effects == [.showHUD(HUD(text: "Next Desktop doesn't take an argument.", tone: .error, display: display))])
    }

    @Test func deeplinkParseErrorUsesPointerDisplayAndLeavesStateUnchanged() throws {
        var driver = LauncherDriver(displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 700, y: 500))
        _ = driver.send(.hotkeyPressed(Fixture.hotkeyProbe(Fixture.target(), displays: Fixture.twoDisplayLayout)))
        let before = try #require(driver.state.launcherView)
        let probe = FocusProbe(accessibility: .granted, frontmost: .window(Fixture.target()), displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 2500, y: 500), previousApp: 501)
        let message = "Unknown Vela link 'vela://bogus'. Try vela://launcher, vela://run, vela://resize, or vela://move."
        let effects = driver.send(.urlOpened(Fixture.url("vela://bogus"), probe: probe))
        #expect(effects == [.showHUD(HUD(text: message, tone: .error, display: DisplayID(3)))])
        #expect(driver.state.launcherView == before)
        #expect(driver.state.launcher != nil)

        let emptyProbe = FocusProbe(accessibility: .granted, frontmost: .noWindow(pid: 0), displays: DisplayLayout([]), pointer: .zero, previousApp: nil)
        let emptyEffects = driver.send(.urlOpened(Fixture.url("vela://bogus"), probe: emptyProbe))
        #expect(emptyEffects == [.showHUD(HUD(text: message, tone: .error, display: nil))])
    }

    @Test func desktopCommandsPlanWithoutTargetAndOrderFocusBeforeKeys() throws {
        var driver = LauncherDriver(displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 2500, y: 500))
        let probe = FocusProbe(accessibility: .granted, frontmost: .noWindow(pid: 777), displays: Fixture.twoDisplayLayout, pointer: CGPoint(x: 2500, y: 500), previousApp: 777)
        _ = driver.send(.hotkeyPressed(probe))
        _ = driver.send(.queryChanged("next desktop"))
        let submit = driver.send(.submit)
        #expect(submit == [
            .dismissLauncher(refocus: 777),
            .run(.desktopKey(.next), id: OperationID(1), refocus: nil)
        ])
        #expect(driver.state.launcher == nil)
        let finish = driver.send(.operationFinished(OperationResult(id: OperationID(1), outcome: .succeeded(.applied))))
        #expect(finish == [.showHUD(HUD(text: "Next Desktop", tone: .success, display: DisplayID(3)))])
        #expect(driver.state.recents == [.nextDesktop])
        #expect(driver.state.history.frames(for: Fixture.windowKey).isEmpty)

        var withTarget = LauncherDriver()
        let result = withTarget.invokeLauncher(query: "previous desktop", target: Fixture.target())
        #expect(Fixture.dismissRefocus(result.submit)?.refocus == 501)
        #expect(Fixture.operations(result.submit) == [.desktopKey(.previous)])
        #expect(Fixture.runEffects(result.submit).first?.refocus == nil)
        #expect(result.finish == [.showHUD(HUD(text: "Previous Desktop", tone: .success, display: DisplayID(1)))])

        var openLauncher = LauncherDriver()
        _ = openLauncher.send(.hotkeyPressed(Fixture.probe()))
        let selfProbe = FocusProbe(accessibility: .granted, frontmost: .selfApp, displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: nil)
        let openedRun = openLauncher.send(.urlOpened(Fixture.url("vela://run?command=previous-desktop"), probe: selfProbe))
        #expect(openedRun == [
            .dismissLauncher(refocus: 501),
            .run(.desktopKey(.previous), id: OperationID(1), refocus: nil)
        ])
        #expect(openLauncher.state.launcher == nil)

        var script = LauncherDriver()
        let noTargetProbe = FocusProbe(accessibility: .granted, frontmost: .noWindow(pid: 0), displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: nil)
        let link = script.invokeDeeplink("vela://run?command=next-desktop", probe: noTargetProbe)
        #expect(link.effects == [.run(.desktopKey(.next), id: OperationID(1), refocus: nil)])
        #expect(link.finish == [.showHUD(HUD(text: "Next Desktop", tone: .success, display: DisplayID(1)))])
        #expect(script.state.recents.isEmpty)

        var deniedScript = LauncherDriver()
        let deniedProbe = FocusProbe(accessibility: .denied, frontmost: .noWindow(pid: 12), displays: Fixture.layout, pointer: CGPoint(x: 700, y: 500), previousApp: 12)
        let deniedEffects = deniedScript.send(.urlOpened(Fixture.url("vela://run?command=next-desktop"), probe: deniedProbe))
        #expect(Fixture.operations(deniedEffects) == [.desktopKey(.next)])
    }

    @Test func customFrameResolvingToNoAreaFailsEarlyFromDeeplinkAndLauncher() {
        let frame = CustomFrame(x: .pixels(0), y: .pixels(0), width: .fraction(0.5, offset: -1000), height: .pixels(300))
        let custom = Fixture.custom("tiny-panel", title: "Tiny Panel", frame: frame)
        let expectedHUD = HUD(
            text: "Tiny Panel has no area on this display. Edit its frame in Settings.",
            tone: .error,
            display: DisplayID(1)
        )

        var script = LauncherDriver(state: Fixture.state(custom: [custom]))
        let linkEffects = script.send(.urlOpened(Fixture.url("vela://run?command=tiny-panel"), probe: Fixture.probe()))
        #expect(linkEffects == [.showHUD(expectedHUD)])
        #expect(script.state.launcher == nil)

        var driver = LauncherDriver(state: Fixture.state(custom: [custom]))
        let result = driver.invokeLauncher(query: "tiny-panel", target: Fixture.target(), finish: false)
        #expect(result.submit == [.dismissLauncher(refocus: 501), .showHUD(expectedHUD)])
        #expect(driver.state.launcher == nil)
    }

    // MARK: - Config and hotkey events

    @Test func configReplacedUpdatesConfigCatalogWarningsClearsRepeatAndRePresents() throws {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        _ = driver.invokeLauncher(query: "left", target: Fixture.target())
        #expect(driver.state.repeatState?.step == 0)
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("left"))

        let notes = Fixture.custom("notes-corner", title: "Notes Corner")
        let newConfig = Config(hotkey: .controlSpace, halfRepeat: .snap, customCommands: [notes])
        let warning = ConfigWarning(path: "customCommands[0].keywords", message: "Use at most 8 keywords.")
        let effects = driver.send(.configReplaced(newConfig, warnings: [warning], announce: .reloaded))

        #expect(effects.count == 2)
        let view = try Fixture.firstPresentedView(effects)
        #expect(view.display == DisplayID(1))
        let search = try #require(Fixture.searchView(view))
        #expect(search.query == "left")
        #expect(search.selected == .command(.leftHalf))
        #expect(effects.last == .showHUD(HUD(text: "Config reloaded with 1 warning. See Settings.", tone: .info, display: DisplayID(1))))
        #expect(driver.state.config == newConfig)
        #expect(driver.state.catalog[notes.id] != nil)
        #expect(driver.state.catalog[notes.id]?.title == "Notes Corner")
        #expect(driver.state.configWarnings == [warning])
        #expect(driver.state.repeatState == nil)
        #expect(driver.state.activeHotkey == nil)
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "left", selected: .command(.leftHalf))))

        let notesView = try Fixture.firstPresentedView(driver.send(.queryChanged("notes")))
        #expect(try #require(Fixture.searchView(notesView)).selected == .command(notes.id))
    }

    @Test func configReplacedAnnouncementsChooseHUDContentOrSilence() {
        var closed = Fixture.state()
        let now = ContinuousClock.now
        #expect(closed.handle(.configReplaced(Config(halfRepeat: .cycle), warnings: [], announce: .silent), now: now).isEmpty)
        #expect(closed.config.halfRepeat == .cycle)
        #expect(closed.handle(.configReplaced(Config(hotkey: .optionShiftSpace), warnings: [], announce: .saved), now: now) == [
            .showHUD(HUD(text: "Config saved.", tone: .success, display: nil))
        ])
        #expect(closed.handle(.configReplaced(Config(hotkey: .controlSpace), warnings: [], announce: .reloaded), now: now) == [
            .showHUD(HUD(text: "Config reloaded.", tone: .info, display: nil))
        ])
        let warning = ConfigWarning(path: "hotkey", message: "bad")
        #expect(closed.handle(.configReplaced(Config(), warnings: [warning], announce: .reloaded), now: now) == [
            .showHUD(HUD(text: "Config reloaded with 1 warning. See Settings.", tone: .info, display: nil))
        ])
        #expect(closed.configWarnings == [warning])
        #expect(closed.handle(.configReplaced(Config(), warnings: [], announce: .silent), now: now).isEmpty)
        #expect(closed.configWarnings.isEmpty)

        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let saved = driver.send(.configReplaced(Config(), warnings: [], announce: .saved))
        #expect(saved.count == 2)
        #expect(saved.last == .showHUD(HUD(text: "Config saved.", tone: .success, display: DisplayID(1))))
        let silent = driver.send(.configReplaced(Config(hotkey: .controlSpace), warnings: [], announce: .silent))
        #expect(silent.count == 1)
        #expect(Fixture.presentedViews(silent).count == 1)
        #expect(driver.state.config.hotkey == .controlSpace)
    }

    @Test func configReplacedKeepsQueryAndResolvesStaleSelectionToFirstRow() throws {
        let leftNotes = Fixture.custom("left-notes", title: "Left Notes")
        var driver = LauncherDriver(state: Fixture.state(custom: [leftNotes]))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        _ = driver.send(.queryChanged("left"))
        _ = driver.send(.highlight(.command(leftNotes.id)))
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "left", selected: .command(leftNotes.id))))

        let effects = driver.send(.configReplaced(Config(), warnings: [], announce: .silent))
        #expect(effects.count == 1)
        let view = try Fixture.firstPresentedView(effects)
        let search = try #require(Fixture.searchView(view))
        #expect(search.query == "left")
        #expect(search.selected == .command(.leftHalf))
        #expect(!search.sections.flatMap(\.rows).contains { $0.id == .command(leftNotes.id) })
        #expect(search.sections.first?.title == nil)
        #expect(driver.state.launcher?.mode == .search(SearchState(query: "left", selected: .command(leftNotes.id))))
    }

    @Test func configRejectedKeepsStateAndShowsErrorHUD() throws {
        var driver = LauncherDriver(state: Fixture.state(hotkey: .cycle))
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let beforeConfig = driver.state.config
        let beforeCatalog = driver.state.catalog
        let beforeLauncher = driver.state.launcher
        let beforeWarnings = driver.state.configWarnings
        let beforeView = try #require(driver.state.launcherView)

        let effects = driver.send(.configRejected("Config isn't valid JSON."))
        #expect(effects == [.showHUD(HUD(text: "Config isn't valid JSON.", tone: .error, display: DisplayID(1)))])
        #expect(driver.state.config == beforeConfig)
        #expect(driver.state.catalog == beforeCatalog)
        #expect(driver.state.launcher == beforeLauncher)
        #expect(driver.state.configWarnings == beforeWarnings)
        #expect(driver.state.launcherView == beforeView)

        var closed = Fixture.state()
        let now = ContinuousClock.now
        #expect(closed.handle(.configRejected("Keep the old config."), now: now) == [
            .showHUD(HUD(text: "Keep the old config.", tone: .error, display: nil))
        ])
    }

    @Test func hotkeyRegisteredSetsActiveAndRegistrationFailureShowsHUDPreservingState() {
        var state = Fixture.state()
        let now = ContinuousClock.now
        #expect(state.activeHotkey == nil)
        #expect(state.handle(.hotkeyRegistered(.optionSpace), now: now).isEmpty)
        #expect(state.activeHotkey == .optionSpace)

        let message = "Couldn't register ⌃Space. Another app or system shortcut may be using it. Pick another shortcut in Settings."
        #expect(state.handle(.hotkeyRegistrationFailed(.controlSpace, message: message), now: now) == [
            .showHUD(HUD(text: message, tone: .error, display: nil))
        ])
        #expect(state.activeHotkey == .optionSpace)
        #expect(state.config.hotkey == .optionSpace)

        var driver = LauncherDriver()
        _ = driver.send(.hotkeyPressed(Fixture.probe()))
        let effects = driver.send(.hotkeyRegistrationFailed(.controlSpace, message: "Busy."))
        #expect(effects == [.showHUD(HUD(text: "Busy.", tone: .error, display: DisplayID(1)))])
        #expect(driver.state.activeHotkey == nil)
        #expect(driver.state.launcher != nil)
    }

    @Test func configReplacedDoesNotDisturbPendingOperationCommit() throws {
        var driver = LauncherDriver()
        let result = driver.invokeLauncher(query: "left", target: Fixture.target(), finish: false)
        let id = try #require(result.id)
        #expect(driver.state.recents.isEmpty)

        _ = driver.send(.configReplaced(Config(hotkey: .controlSpace, customCommands: [Fixture.custom("notes-corner", title: "Notes Corner")]), warnings: [], announce: .silent))
        #expect(driver.state.catalog[.leftHalf] != nil)

        let finish = driver.send(.operationFinished(OperationResult(id: id, outcome: .succeeded(.applied))))
        #expect(finish == [.showHUD(HUD(text: "Left Half", tone: .success, display: DisplayID(1)))])
        #expect(driver.state.recents == [.leftHalf])
        #expect(driver.state.history.frames(for: Fixture.windowKey) == [Fixture.defaultWindowFrame])
    }
}
