import CoreGraphics
import SwiftUI
import Testing
@testable import VelaLauncherUI

@Suite("Launcher design inspection hit testing")
struct LauncherDesignInspectionTests {
    private let panel = LauncherDesignInspectionTarget(
        id: "panel",
        title: "Launcher Panel",
        paths: ["design.panel"],
        frame: CGRect(x: 0, y: 0, width: 720, height: 440)
    )

    private let row = LauncherDesignInspectionTarget(
        id: "left-half-row",
        title: "Result Row: Left Half",
        paths: [
            "design.results.row.height",
            "design.results.row.cornerRadius",
            "design.results.row.horizontalPadding"
        ],
        frame: CGRect(x: 44, y: 62, width: 632, height: 48)
    )

    private let title = LauncherDesignInspectionTarget(
        id: "left-half-title",
        title: "Result Title: Left Half",
        paths: [
            "design.results.row.titleStyle",
            "design.palette.rowTitle",
            "design.palette.rowTitleSelected"
        ],
        frame: CGRect(x: 62, y: 78, width: 70, height: 18)
    )

    private let hintBadge = LauncherDesignInspectionTarget(
        id: "hint-run-badge",
        title: "Hint Badge",
        paths: ["design.footer.badge.spacing"],
        frame: CGRect(x: 44, y: 390, width: 80, height: 22)
    )

    private let hintKey = LauncherDesignInspectionTarget(
        id: "hint-run-key",
        title: "Hint Badge Key: Run",
        paths: [
            "design.footer.badge.keyHorizontalPadding",
            "design.footer.badge.keyVerticalPadding",
            "design.footer.badge.keyCornerRadius",
            "design.footer.badge.keyStyle",
            "design.palette.hintKey",
            "design.palette.hintKeyFill"
        ],
        frame: CGRect(x: 44, y: 390, width: 28, height: 22)
    )

    private let hintText = LauncherDesignInspectionTarget(
        id: "hint-run-text",
        title: "Hint Badge Text: Run",
        paths: [
            "design.footer.badge.textStyle",
            "design.palette.hintText"
        ],
        frame: CGRect(x: 72, y: 392, width: 52, height: 18)
    )

    private var realisticTargets: [LauncherDesignInspectionTarget] {
        // Ordered largest to smallest, matching the Designer overlay's tap order.
        [panel, row, title, hintBadge, hintKey, hintText]
    }

    @Test func clickLeftHalfTitleSelectsTitleNotRunHintBadge() throws {
        let click = CGPoint(x: 80, y: 87)
        let selected = try #require(
            LauncherDesignInspection.target(at: click, targets: realisticTargets)
        )

        #expect(selected.id == "left-half-title")
        #expect(selected.paths.contains("design.results.row.titleStyle"))
        #expect(selected.id != hintBadge.id)
        #expect(selected.id != hintKey.id)
        #expect(selected.id != hintText.id)
        #expect(!selected.paths.contains("design.footer.badge.textStyle"))
        #expect(!selected.paths.contains("design.palette.hintText"))
    }

    @Test func clickRowPaddingSelectsRowNotPanel() throws {
        let click = CGPoint(x: 200, y: 90)
        let selected = try #require(
            LauncherDesignInspection.target(at: click, targets: realisticTargets)
        )

        #expect(selected.id == row.id)
        #expect(selected.paths.contains("design.results.row.horizontalPadding"))
        #expect(selected.id != panel.id)
    }

    @Test func clickRunSelectsHintText() throws {
        let click = CGPoint(x: 85, y: 400)
        let selected = try #require(
            LauncherDesignInspection.target(at: click, targets: realisticTargets)
        )

        #expect(selected.id == hintText.id)
        #expect(selected.paths.contains("design.footer.badge.textStyle"))
    }

    @Test func clickOutsideAllTargetsReturnsNil() {
        #expect(
            LauncherDesignInspection.target(
                at: CGPoint(x: -10, y: -10),
                targets: realisticTargets
            ) == nil
        )
        #expect(
            LauncherDesignInspection.target(
                at: CGPoint(x: 900, y: 900),
                targets: realisticTargets
            ) == nil
        )
    }

    @Test func equalAreaOverlappingTargetsBreakTiesDeterministicallyByID() throws {
        let frame = CGRect(x: 10, y: 10, width: 60, height: 20)
        let first = LauncherDesignInspectionTarget(
            id: "z-target",
            title: "Z Target",
            paths: ["design.z"],
            frame: frame
        )
        let second = LauncherDesignInspectionTarget(
            id: "a-target",
            title: "A Target",
            paths: ["design.a"],
            frame: frame
        )

        let forward = try #require(
            LauncherDesignInspection.target(
                at: CGPoint(x: 20, y: 20),
                targets: [first, second]
            )
        )
        let reversed = try #require(
            LauncherDesignInspection.target(
                at: CGPoint(x: 20, y: 20),
                targets: [second, first]
            )
        )

        #expect(forward.id == "a-target")
        #expect(reversed.id == "a-target")
        #expect(forward == reversed)
    }

    @Test func environmentDefaultsKeepProductionBehavior() {
        let environment = EnvironmentValues()
        #expect(environment.launcherAutoFocusInput == true)
        #expect(environment.launcherDesignInspectionEnabled == false)
    }
}
