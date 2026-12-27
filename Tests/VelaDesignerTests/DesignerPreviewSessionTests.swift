import Foundation
import Testing
import VelaCore
import VelaLauncherUI
@testable import VelaDesigner

@MainActor
private final class PreviewFakeConfigStore: ConfigPersisting {
    let directoryURL: URL
    let fileURL: URL
    let backupURL: URL

    var loadResult: (load: ConfigLoad, created: Bool)
    private(set) var writes: [Config] = []

    init(fileURL: URL, loadResult: (load: ConfigLoad, created: Bool)) {
        self.fileURL = fileURL
        directoryURL = fileURL.deletingLastPathComponent()
        backupURL = directoryURL.appendingPathComponent(
            fileURL.lastPathComponent + ".bak",
            isDirectory: false
        )
        self.loadResult = loadResult
    }

    var displayPath: String { fileURL.path }

    func loadOrCreateDefault() -> (load: ConfigLoad, created: Bool) {
        loadResult
    }

    func read() -> Data? { nil }

    func backupBeforeSanitizedWrite() -> ConfigApplyError? { nil }

    func write(_ config: Config) -> ConfigApplyError? {
        writes.append(config)
        return nil
    }
}

@MainActor
@Suite("Designer preview session")
struct DesignerPreviewSessionTests {
    @Test func fixturesAreDeterministicAndRealistic() {
        #expect(DesignerPreviewFixtures.display.id == DisplayID(1))
        #expect(DesignerPreviewFixtures.layout.displays == [DesignerPreviewFixtures.display])
        #expect(DesignerPreviewFixtures.grantedProbe.accessibility == .granted)
        #expect(DesignerPreviewFixtures.grantedProbe.frontmost == .window(DesignerPreviewFixtures.target))
        #expect(DesignerPreviewFixtures.deniedProbe.accessibility == .denied)
        #expect(DesignerPreviewFixtures.applications.count == 6)
        #expect(
            DesignerPreviewFixtures.applications.map(\.name)
                == ["Safari", "Finder", "Terminal", "Notes", "Music", "Preview"]
        )
        #expect(DesignerPreviewFixtures.settingsPanes.count == 6)
        #expect(DesignerPreviewFixtures.files.count == 8)
        #expect(
            DesignerPreviewFixtures.matchingFiles(for: "VELA").map(\.name)
                == ["Vela Roadmap.md", "Design Tokens.json", "Vela Icon.svg"]
        )
        #expect(DesignerPreviewFixtures.matchingFiles(for: "notes").map(\.name) == ["Notes.txt"])
        #expect(DesignerPreviewFixtures.matchingFiles(for: "   ").isEmpty)
        #expect(DesignerPreviewFixtures.sampleRecents == [.leftHalf, .rightHalf, .maximize])
    }

    @Test func initialScenePresets() throws {
        let defaultSession = DesignerPreviewSession(scene: .defaultLauncher)
        #expect(defaultSession.scene == .defaultLauncher)
        #expect(defaultSession.isAccessibilityGranted)
        #expect(defaultSession.lastAction == nil)
        #expect(defaultSession.simulatedHUD == nil)
        #expect(defaultSession.actionLog.isEmpty)
        #expect(defaultSession.currentView.display == DisplayID(1))
        var search = try searchContent(defaultSession)
        #expect(search.query.isEmpty)
        #expect(search.sections.first?.title == "Window")
        #expect(search.selected == .command(.toggleFullscreen))
        #expect(search.emptyMessage == nil)

        let searchSession = DesignerPreviewSession(scene: .search)
        #expect(searchSession.scene == .search)
        search = try searchContent(searchSession)
        #expect(search.query == "left")
        #expect(search.sections.flatMap(\.rows).map(\.id).contains(.command(.leftHalf)))

        let argumentSession = DesignerPreviewSession(scene: .argument)
        #expect(argumentSession.scene == .argument)
        let argument = try argumentContent(argumentSession)
        #expect(argument.command == .resizeWindow)
        #expect(argument.text == "1920x1080")
        if case .valid = argument.feedback {} else {
            Issue.record("expected valid argument feedback, got \(argument.feedback)")
        }

        let onboardingSession = DesignerPreviewSession(scene: .onboarding)
        #expect(onboardingSession.scene == .onboarding)
        #expect(!onboardingSession.isAccessibilityGranted)
        let onboarding = try onboardingContent(onboardingSession)
        #expect(onboarding.footnote == nil)
        #expect(onboarding.title == "Let Vela move your windows")
    }

    @Test func extendedPresetsBuildExpectedViews() throws {
        let session = DesignerPreviewSession()
        session.loadPreset(.empty)
        #expect(session.scene == .search)
        #expect(session.isAccessibilityGranted)
        let empty = try searchContent(session)
        #expect(empty.query == "?")
        #expect(empty.sections.isEmpty)
        #expect(empty.selected == nil)
        #expect(empty.emptyMessage == "No results for \"?\".")

        session.loadPreset(.argumentInvalid)
        #expect(session.scene == .argument)
        let invalid = try argumentContent(session)
        #expect(invalid.command == .resizeWindow)
        #expect(invalid.text == "bad")
        if case .invalid = invalid.feedback {} else {
            Issue.record("expected invalid argument feedback, got \(invalid.feedback)")
        }

        session.loadPreset(.fileSearch)
        #expect(session.scene == .search)
        let files = try searchContent(session)
        #expect(files.placeholder == "Search files")
        #expect(files.query == "vela")
        let fileTitles = files.sections.flatMap(\.rows).map(\.title)
        #expect(fileTitles.contains("Vela Icon.svg"))
        #expect(fileTitles.contains("Vela Roadmap.md"))
        #expect(files.selected != nil)

        session.loadPreset(.onboardingFootnote)
        #expect(session.scene == .onboarding)
        #expect(!session.isAccessibilityGranted)
        let footnote = try onboardingContent(session)
        #expect(footnote.footnote?.contains("still off") == true)

        session.loadPreset(.calculator)
        #expect(session.preset == .calculator)
        #expect(session.scene == .search)
        let calculator = try searchContent(session)
        #expect(calculator.query == "2+2")
        #expect(calculator.sections.first?.rows.first?.kind == .calculator(expression: "2+2", result: "4"))
        #expect(calculator.selected == .calculator)

        session.send(.queryChanged("safari"))
        session.resetCurrentScene()
        #expect(session.preset == .calculator)
        #expect(try searchContent(session).query == "2+2")
    }

    @Test func liveTypingShowsCalculatorApplicationSettingAndEmptyStates() throws {
        let session = DesignerPreviewSession()

        session.send(.queryChanged("2+2"))
        var search = try searchContent(session)
        #expect(search.query == "2+2")
        #expect(search.sections.first?.rows.first?.kind == .calculator(expression: "2+2", result: "4"))
        #expect(search.selected == .calculator)

        session.send(.queryChanged("safari"))
        search = try searchContent(session)
        #expect(search.query == "safari")
        #expect(search.sections.first?.rows.first?.kind == .application(DesignerPreviewFixtures.applications[0]))
        #expect(search.selected == .application("com.apple.Safari"))

        session.send(.queryChanged("displays"))
        search = try searchContent(session)
        #expect(search.query == "displays")
        #expect(search.sections.first?.rows.first?.kind == .setting(DesignerPreviewFixtures.settingsPanes[0]))
        #expect(search.selected == .setting("com.apple.Displays-Settings.extension"))

        session.send(.queryChanged("?"))
        search = try searchContent(session)
        #expect(search.query == "?")
        #expect(search.sections.isEmpty)
        #expect(search.selected == nil)
        #expect(search.emptyMessage == "No results for \"?\".")
    }

    @Test func unrecognizedQueryFallsBackToFileAndWebRows() throws {
        let session = DesignerPreviewSession()
        session.send(.queryChanged("zzzz-no-match"))
        let search = try searchContent(session)
        #expect(search.query == "zzzz-no-match")
        let rows = search.sections.flatMap(\.rows)
        #expect(rows.contains { row in
            if case .fileSearch(let query) = row.kind { return query == "zzzz-no-match" }
            return false
        })
        #expect(rows.contains { row in
            if case .webSearch(let query) = row.kind { return query == "zzzz-no-match" }
            return false
        })
        #expect(rows.allSatisfy { row in
            switch row.kind {
            case .fileSearch, .webSearch: return true
            default: return false
            }
        })
    }

    @Test func liveKeyboardNavigationAndArgumentFlow() throws {
        let session = DesignerPreviewSession()
        var search = try searchContent(session)
        #expect(search.selected == .command(.toggleFullscreen))

        session.send(.moveSelection(.down))
        search = try searchContent(session)
        #expect(search.selected == .command(.maximize))

        session.send(.moveSelection(.up))
        search = try searchContent(session)
        #expect(search.selected == .command(.toggleFullscreen))

        session.send(.queryChanged("resize-window"))
        search = try searchContent(session)
        #expect(search.selected == .command(.resizeWindow))
        session.send(.submit)

        var argument = try argumentContent(session)
        #expect(argument.command == .resizeWindow)
        #expect(argument.text.isEmpty)
        if case .empty = argument.feedback {} else {
            Issue.record("expected empty argument feedback, got \(argument.feedback)")
        }

        session.send(.argumentChanged("bad"))
        argument = try argumentContent(session)
        if case .invalid = argument.feedback {} else {
            Issue.record("expected invalid argument feedback, got \(argument.feedback)")
        }
        #expect(session.lastAction == nil)

        session.send(.argumentChanged("1280x720"))
        argument = try argumentContent(session)
        if case .valid = argument.feedback {} else {
            Issue.record("expected valid argument feedback, got \(argument.feedback)")
        }

        session.send(.submit)

        let reopened = try searchContent(session)
        #expect(reopened.query.isEmpty)
        #expect(reopened.placeholder == "Search apps, files, and commands")
        #expect(reopened.sections.first?.title == "Recent")
        #expect(reopened.sections.first?.rows.first?.id == .command(.resizeWindow))
        #expect(session.lastAction != nil)
        #expect(session.actionLog.contains {
            $0.summary.contains("Resize Window") && $0.summary.contains("1280x720")
        })
        #expect(session.simulatedHUD?.text == "Resize Window…")
        #expect(session.simulatedHUD?.tone == .success)
    }

    @Test func escapeFromArgumentReturnsToSearchAndRootEscapeReopensPreview() throws {
        let session = DesignerPreviewSession(scene: .argument)
        session.send(.escape)
        var search = try searchContent(session)
        #expect(search.query == "resize-window")
        #expect(search.selected == .command(.resizeWindow))
        #expect(session.lastAction == nil)
        #expect(session.actionLog.isEmpty)

        session.send(.escape)
        search = try searchContent(session)
        #expect(search.query.isEmpty)
        #expect(session.lastAction?.summary == "Simulated: Dismissed launcher (reopened in preview)")
        #expect(session.lastAction?.tone == .info)
        #expect(session.actionLog.last?.summary == "Simulated: Dismissed launcher (reopened in preview)")
    }

    @Test func liveActionsAreSimulatedWithoutTouchingTheSystem() throws {
        let session = DesignerPreviewSession()

        session.send(.queryChanged("safari"))
        session.send(.submit)
        #expect(session.lastAction?.summary == "Simulated: Open Safari")
        #expect(session.lastAction?.tone == .success)
        #expect(try searchContent(session).query.isEmpty)

        session.send(.queryChanged("displays"))
        session.send(.submit)
        #expect(session.lastAction?.summary == "Simulated: Open Setting Displays")
        #expect(try searchContent(session).query.isEmpty)

        session.send(.queryChanged("shut down"))
        session.send(.submit)
        #expect(session.lastAction?.summary == "Simulated: Shut Down")
        #expect(try searchContent(session).query.isEmpty)

        session.send(.queryChanged("2+2"))
        session.send(.submit)
        #expect(session.lastAction?.summary == "Simulated: Copied 4")
        #expect(session.actionLog.contains { $0.summary == "Simulated: Copied \"4\"" })
        #expect(session.simulatedHUD?.text == "Copied 4")
        #expect(session.simulatedHUD?.tone == .success)
        #expect(try searchContent(session).query.isEmpty)
    }

    @Test func liveFileSearchReturnsFixturesAndOpensFile() throws {
        let session = DesignerPreviewSession()
        session.send(.queryChanged("vela"))
        var view = try searchContent(session)
        let fileSearchRow = view.sections.flatMap(\.rows).first { $0.id == .fileSearch }
        #expect(fileSearchRow?.kind == .fileSearch(query: "vela"))
        session.send(.highlight(.fileSearch))
        view = try searchContent(session)
        #expect(view.selected == .fileSearch)

        session.send(.submit)
        var files = try searchContent(session)
        #expect(files.placeholder == "Search files")
        #expect(files.query == "vela")
        let titles = files.sections.flatMap(\.rows).map(\.title)
        #expect(titles.contains("Vela Roadmap.md"))
        #expect(titles.contains("Vela Icon.svg"))
        #expect(files.selected != nil)

        session.send(.queryChanged("v"))
        files = try searchContent(session)
        #expect(files.query == "v")
        #expect(files.sections.isEmpty)
        #expect(files.emptyMessage == "Type at least 2 characters to search files.")

        session.send(.queryChanged("vela"))
        files = try searchContent(session)
        #expect(files.sections.flatMap(\.rows).count == 2)

        session.send(.highlight(.file("/Users/preview/Projects/Vela Roadmap.md")))
        files = try searchContent(session)
        #expect(files.selected == .file("/Users/preview/Projects/Vela Roadmap.md"))

        session.send(.submit)
        #expect(session.lastAction?.summary == "Simulated: Open Vela Roadmap.md")
        #expect(session.lastAction?.tone == .success)
        view = try searchContent(session)
        #expect(view.placeholder == "Search apps, files, and commands")
        #expect(view.query.isEmpty)
    }

    @Test func onboardingRecheckAndGrantTransition() throws {
        let session = DesignerPreviewSession(scene: .onboarding)
        #expect(!session.isAccessibilityGranted)
        var onboarding = try onboardingContent(session)
        #expect(onboarding.footnote == nil)

        session.setAccessibilityGranted(false)
        #expect(!session.isAccessibilityGranted)
        onboarding = try onboardingContent(session)
        #expect(onboarding.footnote == "Accessibility is still off. Turn Vela on in System Settings, then click Recheck.")

        session.setAccessibilityGranted(true)
        #expect(session.isAccessibilityGranted)
        let search = try searchContent(session)
        #expect(search.query.isEmpty)
        #expect(search.placeholder == "Search apps, files, and commands")
        #expect(session.simulatedHUD?.tone == .success)
        #expect(session.simulatedHUD?.text.contains("Accessibility is on") == true)
        #expect(session.lastAction?.summary.contains("Accessibility is on") == true)

        session.recheckAccessibility()
        let stillSearch = try searchContent(session)
        #expect(stillSearch.query.isEmpty)
    }

    @Test func onboardingSubmitSimulatesOpeningAccessibilitySettings() throws {
        let session = DesignerPreviewSession(scene: .onboarding)
        session.send(.submit)
        let onboarding = try onboardingContent(session)
        #expect(onboarding.footnote == "Turn Vela on in System Settings, then click Recheck.")
        #expect(session.lastAction?.summary == "Simulated: Open Accessibility Settings")
        #expect(session.lastAction?.tone == .info)
        #expect(session.actionLog.last?.summary == "Simulated: Open Accessibility Settings")
        #expect(session.simulatedHUD == nil)
    }

    @Test func applyConfigUpdatesCommandsInPlaceAndPreservesQuery() throws {
        let session = DesignerPreviewSession(scene: .search)
        var search = try searchContent(session)
        #expect(search.query == "left")
        #expect(search.sections.flatMap(\.rows).map(\.id).contains(.command(.leftHalf)))

        let custom = CustomCommand(
            id: try #require(CommandID("left-custom-preview")),
            title: "Left Custom Preview",
            frame: CustomFrame(
                x: .fraction(0, offset: 0),
                y: .fraction(0, offset: 0),
                width: .pixels(400),
                height: .pixels(300)
            )
        )
        let config = Config(customCommands: [custom], disabledCommands: [.leftHalf])
        session.applyConfig(config, warnings: [ConfigWarning(path: "design.panel", message: "Preview warning.")])

        search = try searchContent(session)
        #expect(search.query == "left")
        let rows = search.sections.flatMap(\.rows)
        #expect(!rows.map(\.id).contains(.command(.leftHalf)))
        #expect(rows.map(\.id).contains(.command(custom.id)))
        #expect(rows.contains { $0.title == custom.title })
        #expect(session.scene == .search)
        #expect(session.isAccessibilityGranted)
        #expect(session.lastAction == nil)
    }

    @Test func applyConfigNormalizesDisabledArgumentCommand() throws {
        let session = DesignerPreviewSession(scene: .argument)
        session.applyConfig(Config(disabledCommands: [.resizeWindow]))
        let search = try searchContent(session)
        #expect(search.query == "resize-window")
        #expect(!search.sections.flatMap(\.rows).map(\.id).contains(.command(.resizeWindow)))
        #expect(session.lastAction == nil)
    }

    @Test func resetCurrentSceneRestoresPresetAndClearsSimulationBanner() throws {
        let session = DesignerPreviewSession(scene: .search)
        session.send(.queryChanged("resize-window"))
        session.send(.submit)
        session.send(.argumentChanged("1280x720"))
        session.send(.submit)
        #expect(session.simulatedHUD != nil)
        #expect(session.lastAction != nil)
        #expect(!session.actionLog.isEmpty)

        session.resetCurrentScene()
        #expect(session.scene == .search)
        #expect(session.lastAction == nil)
        #expect(session.simulatedHUD == nil)
        #expect(session.actionLog.isEmpty)
        let search = try searchContent(session)
        #expect(search.query == "left")
    }

    @Test func clearSimulationBannerClearsActionAndHUDButKeepsLog() throws {
        let session = DesignerPreviewSession()
        session.send(.queryChanged("2+2"))
        session.send(.submit)
        #expect(session.lastAction != nil)
        #expect(session.simulatedHUD != nil)
        let logCount = session.actionLog.count
        #expect(logCount > 0)

        session.clearSimulationBanner()
        #expect(session.lastAction == nil)
        #expect(session.simulatedHUD == nil)
        #expect(session.actionLog.count == logCount)
    }

    @Test func actionLogIsCappedAtTwentyEntries() {
        let session = DesignerPreviewSession()
        for index in 0..<30 {
            session.send(.configRejected("Rejected \(index)"))
        }
        #expect(session.actionLog.count == DesignerPreviewSession.maxActionLogCount)
        #expect(session.actionLog.first?.summary == "Simulated: Rejected 10")
        #expect(session.actionLog.last?.summary == "Simulated: Rejected 29")
        #expect(session.lastAction?.tone == .error)
        #expect(session.simulatedHUD?.tone == .error)
    }

    // MARK: - DesignerModel integration

    @Test func modelEditsUpdatePreviewSessionLiveAndPreserveQuery() throws {
        let model = makeModel()
        let session = model.previewSession

        #expect(model.launcherView == session.currentView)
        model.loadPreviewPreset(.search)
        var search = try searchContent(session)
        #expect(search.query == "left")
        #expect(search.sections.flatMap(\.rows).map(\.id).contains(.command(.leftHalf)))

        model.setCommand(.leftHalf, disabled: true)
        search = try searchContent(session)
        #expect(search.query == "left")
        #expect(!search.sections.flatMap(\.rows).map(\.id).contains(.command(.leftHalf)))
        #expect(model.launcherView == session.currentView)

        let draft = CustomCommandDraft(
            id: "left-custom",
            title: "Left Custom",
            frame: CustomFrame(
                x: .fraction(0, offset: 0),
                y: .fraction(0, offset: 0),
                width: .pixels(400),
                height: .pixels(300)
            )
        )
        #expect(model.upsertCustomCommand(draft, replacing: nil).isEmpty)
        search = try searchContent(session)
        #expect(search.query == "left")
        let customID = try #require(CommandID("left-custom"))
        #expect(search.sections.flatMap(\.rows).map(\.id).contains(.command(customID)))
        #expect(search.sections.flatMap(\.rows).contains { $0.title == "Left Custom" })
    }

    @Test func modelUndoAndRedoKeepPreviewSessionInSync() throws {
        let model = makeModel()
        let session = model.previewSession
        model.loadPreviewPreset(.search)

        model.setCommand(.leftHalf, disabled: true)
        var search = try searchContent(session)
        #expect(search.query == "left")
        #expect(!search.sections.flatMap(\.rows).map(\.id).contains(.command(.leftHalf)))

        model.undo()
        search = try searchContent(session)
        #expect(search.query == "left")
        #expect(search.sections.flatMap(\.rows).map(\.id).contains(.command(.leftHalf)))

        model.redo()
        search = try searchContent(session)
        #expect(search.query == "left")
        #expect(!search.sections.flatMap(\.rows).map(\.id).contains(.command(.leftHalf)))
    }

    @Test func modelLoadPreviewPresetUpdatesViewSceneAndClearsInspection() throws {
        let model = makeModel()
        let session = model.previewSession

        model.inspect(
            LauncherDesignInspectionTarget(
                id: "search-input",
                title: "Search Input",
                paths: ["design.search"],
                frame: CGRect(x: 0, y: 0, width: 10, height: 10)
            )
        )
        #expect(model.inspectionSelection?.id == "search-input")

        model.loadPreviewPreset(.empty)
        #expect(model.inspectionSelection == nil)
        #expect(model.scene == .search)
        #expect(session.scene == .search)
        let empty = try searchContent(session)
        #expect(empty.query == "?")
        #expect(empty.sections.isEmpty)

        model.inspect(
            LauncherDesignInspectionTarget(
                id: "panel",
                title: "Launcher Panel",
                paths: ["design.panel"],
                frame: CGRect(x: 0, y: 0, width: 10, height: 10)
            )
        )
        model.loadPreviewPreset(.argumentInvalid)
        #expect(model.inspectionSelection == nil)
        #expect(model.scene == .argument)
        #expect(session.scene == .argument)
        let argument = try argumentContent(session)
        #expect(argument.command == .resizeWindow)
        #expect(argument.text == "bad")

        model.loadPreviewPreset(.calculator)
        #expect(model.scene == .search)
        #expect(session.scene == .search)
        let calculator = try searchContent(session)
        #expect(calculator.query == "2+2")
        #expect(calculator.selected == .calculator)
    }

    @Test func modelSceneChangesLoadSceneOnceAndSyncSession() throws {
        let model = makeModel()
        let session = model.previewSession
        model.loadPreviewPreset(.search)
        #expect(try searchContent(session).query == "left")

        model.scene = .argument
        #expect(session.scene == .argument)
        let argument = try argumentContent(session)
        #expect(argument.command == .resizeWindow)
        #expect(argument.text == "1920x1080")
        #expect(model.launcherView == session.currentView)

        model.inspect(
            LauncherDesignInspectionTarget(
                id: "panel",
                title: "Launcher Panel",
                paths: ["design.panel"],
                frame: CGRect(x: 0, y: 0, width: 10, height: 10)
            )
        )
        model.scene = .onboarding
        #expect(model.inspectionSelection == nil)
        #expect(session.scene == .onboarding)
        #expect(!session.isAccessibilityGranted)
    }

    // MARK: - Helpers

    private func makeModel(
        config: Config = .default,
        warnings: [ConfigWarning] = []
    ) -> DesignerModel {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("vela-designer-preview-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileURL = directory.appendingPathComponent("config.json")
        let store = PreviewFakeConfigStore(
            fileURL: fileURL,
            loadResult: (ConfigLoad(config: config, warnings: warnings), created: false)
        )
        return DesignerModel(store: store)
    }

    private func searchContent(_ session: DesignerPreviewSession) throws -> SearchView {
        guard case .search(let search) = session.currentView.content else {
            Issue.record("expected search content, got \(session.currentView.content)")
            throw PreviewContentError()
        }
        return search
    }

    private func argumentContent(_ session: DesignerPreviewSession) throws -> ArgumentView {
        guard case .argument(let argument) = session.currentView.content else {
            Issue.record("expected argument content, got \(session.currentView.content)")
            throw PreviewContentError()
        }
        return argument
    }

    private func onboardingContent(_ session: DesignerPreviewSession) throws -> OnboardingView {
        guard case .onboarding(let onboarding) = session.currentView.content else {
            Issue.record("expected onboarding content, got \(session.currentView.content)")
            throw PreviewContentError()
        }
        return onboarding
    }

    private struct PreviewContentError: Error {}
}
