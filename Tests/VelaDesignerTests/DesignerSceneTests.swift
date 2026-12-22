import Foundation
import Testing
import VelaCore
@testable import VelaDesigner

@Suite("Designer scenes")
struct DesignerSceneTests {
    @Test func sceneCasesAndRawValues() {
        #expect(DesignerScene.allCases == [.defaultLauncher, .search, .argument, .onboarding])
        #expect(DesignerScene.allCases.map(\.rawValue) == ["default", "search", "argument", "onboarding"])
    }

    @Test func defaultLauncherSceneBuildsEmptyQueryView() throws {
        let view = DesignerScenes.view(for: .defaultLauncher)
        #expect(view.display == DisplayID(1))
        guard case .search(let search) = view.content else {
            Issue.record("expected default launcher to be a search view, got \(view.content)")
            return
        }
        #expect(search.query.isEmpty)
        #expect(!search.sections.isEmpty)
        #expect(search.sections.first?.title == "Window")
        #expect(search.selected != nil)
        #expect(search.emptyMessage == nil)
        #expect(search.hints == ["↑↓ Navigate", "↵ Run", "esc Close"])
        #expect(DesignerScenes.view(for: .defaultLauncher) == view)
        #expect(DesignerScenes.view(for: .search) != view)
    }

    @Test func searchSceneBuildsDeterministicLeftQueryView() throws {
        let view = DesignerScenes.view(for: .search)
        #expect(view.display == DisplayID(1))
        guard case .search(let search) = view.content else {
            Issue.record("expected search scene, got \(view.content)")
            return
        }
        #expect(search.query == "left")
        #expect(!search.sections.isEmpty)
        #expect(search.selected != nil)
        #expect(search.emptyMessage == nil)
        #expect(search.hints == ["↑↓ Navigate", "↵ Run", "esc Close"])
        #expect(DesignerScenes.view(for: .search) == view)
    }

    @Test func argumentSceneBuildsResizeWindowArgumentView() throws {
        let view = DesignerScenes.view(for: .argument)
        #expect(view.display == DisplayID(1))
        guard case .argument(let argument) = view.content else {
            Issue.record("expected argument scene, got \(view.content)")
            return
        }
        #expect(argument.command == .resizeWindow)
        #expect(argument.title == "Resize Window…")
        #expect(argument.prompt == ArgumentKind.size.prompt)
        #expect(argument.placeholder == "1920x1080")
        #expect(argument.text == "1920x1080")
        #expect(argument.hints == ["↵ Apply", "esc Back"])
        switch argument.feedback {
        case .valid(let preview):
            #expect(!preview.isEmpty)
        case .empty, .invalid:
            Issue.record("expected valid argument feedback, got \(argument.feedback)")
        }
        #expect(DesignerScenes.view(for: .argument) == view)
    }

    @Test func onboardingSceneBuildsDeniedGrantOnboardingView() throws {
        let view = DesignerScenes.view(for: .onboarding)
        #expect(view.display == DisplayID(1))
        guard case .onboarding(let onboarding) = view.content else {
            Issue.record("expected onboarding scene, got \(view.content)")
            return
        }
        #expect(onboarding.title == "Let Vela move your windows")
        #expect(onboarding.message.contains("Accessibility"))
        #expect(onboarding.primaryButton == "Open System Settings")
        #expect(onboarding.recheckButton == "Recheck")
        #expect(onboarding.footnote == nil)
        #expect(onboarding.hints == ["↵ Open System Settings", "esc Close"])
        #expect(DesignerScenes.view(for: .onboarding) == view)
        #expect(DesignerScenes.view(for: .search) != view)
        #expect(DesignerScenes.view(for: .argument) != view)
    }

    @Test func searchSceneUsesCustomAndDisabledCommandsFromConfig() throws {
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

        let defaultView = DesignerScenes.view(for: .search)
        let configuredView = DesignerScenes.view(for: .search, config: config)
        let defaultSearch = try searchContent(defaultView)
        let configuredSearch = try searchContent(configuredView)
        let defaultIDs = defaultSearch.sections.flatMap(\.rows).map(\.id)
        let configuredRows = configuredSearch.sections.flatMap(\.rows)
        let configuredIDs = configuredRows.map(\.id)

        #expect(defaultIDs.contains(.command(.leftHalf)))
        #expect(!defaultIDs.contains(.command(custom.id)))
        #expect(!configuredIDs.contains(.command(.leftHalf)))
        #expect(configuredIDs.contains(.command(custom.id)))
        #expect(configuredRows.contains { $0.title == custom.title })
    }

    private func searchContent(_ view: LauncherView) throws -> SearchView {
        guard case .search(let search) = view.content else {
            Issue.record("expected search content, got \(view.content)")
            throw SceneContentError()
        }
        return search
    }

    private struct SceneContentError: Error {}
}
