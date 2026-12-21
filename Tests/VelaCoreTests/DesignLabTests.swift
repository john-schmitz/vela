import CoreGraphics
import Foundation
import Testing
import VelaCore

private func decodePlan(_ json: String) -> DesignLabDecodeResult {
    DesignLabPlanCodec.decode(Data(json.utf8))
}

@Suite("Design lab")
struct DesignLabTests {
    @Test func sceneCasesAndRawValues() {
        #expect(DesignLabScene.allCases == [.defaultLauncher, .search, .argument, .onboarding])
        #expect(DesignLabScene.allCases.map(\.rawValue) == ["default", "search", "argument", "onboarding"])
    }

    @Test func defaultLauncherSceneBuildsEmptyQueryView() throws {
        let view = DesignLabScenes.view(for: .defaultLauncher)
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
        #expect(DesignLabScenes.view(for: .defaultLauncher) == view)
        #expect(DesignLabScenes.view(for: .search) != view)
    }

    @Test func planDecodesValidVariantsAndStoresDesignWarningsOnVariant() throws {
        let json = #"""
        [
          {"name": "  default  ", "design": {}},
          {
            "name": "argument",
            "scene": "argument",
            "design": {
              "panel": {"width": -1},
              "argument": {"titleStyle": {"size": 28}}
            }
          },
          {"name": "onboarding", "scene": "onboarding"}
        ]
        """#
        let result = decodePlan(json)
        #expect(result.warnings.isEmpty)
        let plan = try #require(result.plan)
        #expect(plan.variants.count == 3)

        let first = plan.variants[0]
        #expect(first.name == "default")
        #expect(first.scene == .search)
        #expect(first.design == LauncherDesign.default)
        #expect(first.warnings.isEmpty)

        let second = plan.variants[1]
        #expect(second.name == "argument")
        #expect(second.scene == .argument)
        #expect(second.design.panel.width == 680)
        #expect(second.design.argument.titleStyle.size == 28)
        #expect(second.design.argument.titleStyle.weight == .bold)
        #expect(second.warnings.map(\.path) == ["variants[1].design.panel.width"])
        #expect(second.warnings.first?.message == "Width must be between 320 and 2400. Using 680.")

        let third = plan.variants[2]
        #expect(third.name == "onboarding")
        #expect(third.scene == .onboarding)
        #expect(third.design == LauncherDesign.default)
        #expect(third.warnings.isEmpty)

        #expect(decodePlan(json).plan == plan)
    }

    @Test func planSkipsInvalidEntriesAndReportsSkippedWarnings() throws {
        let tooLong = String(repeating: "a", count: 81)
        let json = #"""
        [
          {"name": "valid"},
          5,
          {"scene": "search"},
          {"name": "   ", "zeta": 1, "alpha": 2},
          {"name": "\#(tooLong)"},
          {"name": "VALID"}
        ]
        """#
        let result = decodePlan(json)
        let plan = try #require(result.plan)
        #expect(plan.variants.map(\.name) == ["valid"])
        #expect(plan.variants[0].scene == .search)
        #expect(plan.variants[0].design == LauncherDesign.default)
        #expect(plan.variants[0].warnings.isEmpty)
        #expect(result.warnings.map(\.path) == [
            "variants[1]",
            "variants[2].name",
            "variants[3].alpha",
            "variants[3].zeta",
            "variants[3].name",
            "variants[4].name",
            "variants[5].name",
        ])
        #expect(result.warnings.map(\.message) == [
            "Variant must be an object.",
            "Variant name must be a non-empty string of at most 80 characters.",
            "Unknown variant setting 'alpha' was ignored.",
            "Unknown variant setting 'zeta' was ignored.",
            "Variant name must be a non-empty string of at most 80 characters.",
            "Variant name must be a non-empty string of at most 80 characters.",
            "Variant name 'VALID' is already used.",
        ])
    }

    @Test func planKeepsVariantsWithUnknownKeysSceneAndDesignWarnings() throws {
        let json = #"""
        [
          {
            "name": "  ok  ",
            "scene": "bogus",
            "extra2": true,
            "extra1": false,
            "design": {
              "panel": {"shadow": 1},
              "palette": {"hairline": [1, 1, 1, 2]}
            },
            "zeta": 1,
            "alpha": 2
          }
        ]
        """#
        let result = decodePlan(json)
        #expect(result.warnings.isEmpty)
        let plan = try #require(result.plan)
        let variant = try #require(plan.variants.first)
        #expect(variant.name == "ok")
        #expect(variant.scene == .search)
        #expect(variant.design.panel.shadow)
        #expect(variant.design.palette.hairline.alpha == 0.08)
        #expect(variant.warnings.map(\.path) == [
            "variants[0].alpha",
            "variants[0].extra1",
            "variants[0].extra2",
            "variants[0].zeta",
            "variants[0].scene",
            "variants[0].design.panel.shadow",
            "variants[0].design.palette.hairline",
        ])
        #expect(variant.warnings.map(\.message) == [
            "Unknown variant setting 'alpha' was ignored.",
            "Unknown variant setting 'extra1' was ignored.",
            "Unknown variant setting 'extra2' was ignored.",
            "Unknown variant setting 'zeta' was ignored.",
            "Unknown scene 'bogus'. Using search.",
            "Shadow must be true or false. Using true.",
            "Color must be [r, g, b, a] or #RRGGBB/#RRGGBBAA with components from 0 to 1. Using [1, 1, 1, 0.08].",
        ])

        let wrongScene = decodePlan(#"[{"name":"x","scene":5}]"#)
        let wrongSceneVariant = try #require(wrongScene.plan?.variants.first)
        #expect(wrongSceneVariant.scene == .search)
        #expect(wrongSceneVariant.warnings.map(\.path) == ["variants[0].scene"])
        #expect(wrongSceneVariant.warnings.first?.message == "Scene must be a string. Using search.")

        let nullDesign = decodePlan(#"[{"name":"x","design":null}]"#)
        let nullDesignVariant = try #require(nullDesign.plan?.variants.first)
        #expect(nullDesignVariant.design == LauncherDesign.default)
        #expect(nullDesignVariant.warnings.map(\.path) == ["variants[0].design"])
        #expect(nullDesignVariant.warnings.first?.message == "Design must be an object. Using defaults.")
    }

    @Test func planFatalInputsAndBoundsReturnNilWithPathEmptyWarning() throws {
        let invalidJSON = decodePlan("{")
        #expect(invalidJSON.plan == nil)
        #expect(invalidJSON.warnings.count == 1)
        #expect(invalidJSON.warnings.first?.path == "")
        #expect(invalidJSON.warnings.first?.message == "Variant file isn't valid JSON.")

        let nonArray = decodePlan(#"{"name":"x"}"#)
        #expect(nonArray.plan == nil)
        #expect(nonArray.warnings.count == 1)
        #expect(nonArray.warnings.first?.path == "")
        #expect(nonArray.warnings.first?.message == "Variant file must be a JSON array.")

        let empty = decodePlan("[]")
        #expect(empty.plan == nil)
        #expect(empty.warnings.count == 1)
        #expect(empty.warnings.first?.path == "")
        #expect(empty.warnings.first?.message == "Variant file must contain at least one variant.")

        let entries = (0..<25).map { "{\"name\":\"v\($0)\"}" }.joined(separator: ",")
        let tooMany = decodePlan("[\(entries)]")
        #expect(tooMany.plan == nil)
        #expect(tooMany.warnings.count == 1)
        #expect(tooMany.warnings.first?.path == "")
        #expect(tooMany.warnings.first?.message == "Variant file can contain at most 24 variants.")

        let maxEntries = (0..<24).map { "{\"name\":\"v\($0)\"}" }.joined(separator: ",")
        let maxResult = decodePlan("[\(maxEntries)]")
        let maxPlan = try #require(maxResult.plan)
        #expect(maxResult.warnings.isEmpty)
        #expect(maxPlan.variants.count == 24)
        #expect(maxPlan.variants.last?.name == "v23")
    }

    @Test func planWithoutValidVariantsReturnsNilWithEntryWarnings() {
        let result = decodePlan(#"[5,{"name":""}]"#)
        #expect(result.plan == nil)
        #expect(result.warnings.map(\.path) == [
            "variants[0]",
            "variants[1].name",
        ])
        #expect(result.warnings.map(\.message) == [
            "Variant must be an object.",
            "Variant name must be a non-empty string of at most 80 characters.",
        ])
    }

    @Test func searchSceneBuildsDeterministicLeftQueryView() throws {
        let view = DesignLabScenes.view(for: .search)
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
        #expect(DesignLabScenes.view(for: .search) == view)
    }

    @Test func argumentSceneBuildsResizeWindowArgumentView() throws {
        let view = DesignLabScenes.view(for: .argument)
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
        #expect(DesignLabScenes.view(for: .argument) == view)
    }

    @Test func onboardingSceneBuildsDeniedGrantOnboardingView() throws {
        let view = DesignLabScenes.view(for: .onboarding)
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
        #expect(DesignLabScenes.view(for: .onboarding) == view)
        #expect(DesignLabScenes.view(for: .search) != view)
        #expect(DesignLabScenes.view(for: .argument) != view)
    }
}
