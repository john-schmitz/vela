import CoreGraphics
import Foundation
import Testing
import VelaCore

private func isColor(
    _ color: DesignColor,
    _ red: Double,
    _ green: Double,
    _ blue: Double,
    _ alpha: Double
) -> Bool {
    color.red == red && color.green == green && color.blue == blue && color.alpha == alpha
}

private func decodeDesign(_ json: String) throws -> LauncherDesign {
    let result = ConfigCodec.decode(Data(json.utf8))
    let config = try #require(result.config)
    #expect(result.warnings.isEmpty, "unexpected warnings: \(result.warnings)")
    return config.design
}

private func isClose(_ lhs: CGFloat, _ rhs: CGFloat, tolerance: CGFloat = 0.000_001) -> Bool {
    abs(lhs - rhs) <= tolerance
}

@Suite("Design model")
struct DesignModelTests {
    @Test func defaultDesignMatchesCurrentLauncher() {
        let design = LauncherDesign.default

        #expect(design.panel.width == 680)
        #expect(design.panel.height == 420)
        #expect(design.panel.cornerRadius == 18)
        #expect(design.panel.material == .hud)
        #expect(isColor(design.panel.fill, 0, 0, 0, 0.18))
        #expect(isColor(design.panel.border.color, 1, 1, 1, 0.15))
        #expect(design.panel.border.width == 1)
        #expect(design.panel.shadow)
        #expect(design.panel.placement.anchor == .center)
        #expect(design.panel.placement.offsetX == 0)
        #expect(design.panel.placement.topFraction == 0.16)

        #expect(isColor(design.palette.primaryText, 1, 1, 1, 0.96))
        #expect(isColor(design.palette.secondaryText, 1, 1, 1, 0.58))
        #expect(isColor(design.palette.tertiaryText, 1, 1, 1, 0.40))
        #expect(isColor(design.palette.rowTitle, 1, 1, 1, 0.86))
        #expect(isColor(design.palette.rowTitleSelected, 1, 1, 1, 0.98))
        #expect(isColor(design.palette.rowSubtitle, 1, 1, 1, 0.46))
        #expect(isColor(design.palette.rowSubtitleSelected, 1, 1, 1, 0.62))
        #expect(isColor(design.palette.rowMeta, 1, 1, 1, 0.40))
        #expect(isColor(design.palette.rowMetaSelected, 1, 1, 1, 0.68))
        #expect(isColor(design.palette.selectionFill, 1, 1, 1, 0.14))
        #expect(isColor(design.palette.selectionStroke, 1, 1, 1, 0.12))
        #expect(isColor(design.palette.hairline, 1, 1, 1, 0.08))
        #expect(design.palette.hairlineThickness == 1)
        #expect(isColor(design.palette.searchIcon, 1, 1, 1, 0.55))
        #expect(isColor(design.palette.emptyIcon, 1, 1, 1, 0.26))
        #expect(isColor(design.palette.emptyTitle, 1, 1, 1, 0.78))
        #expect(isColor(design.palette.inputText, 1, 1, 1, 1))
        #expect(isColor(design.palette.inputPlaceholder, 1, 1, 1, 0.30))
        #expect(isColor(design.palette.inputCaret, 1, 1, 1, 1))
        #expect(isColor(design.palette.inputSelectionFill, 0.30, 0.52, 0.98, 0.55))
        #expect(isColor(design.palette.inputSelectionText, 1, 1, 1, 1))
        #expect(isColor(design.palette.hintKey, 1, 1, 1, 0.76))
        #expect(isColor(design.palette.hintText, 1, 1, 1, 0.50))
        #expect(isColor(design.palette.hintKeyFill, 1, 1, 1, 0.11))
        #expect(isColor(design.palette.warning, 1.0, 0.6235, 0.0392, 0.90))

        #expect(design.input.height == 30)
        #expect(design.input.style.size == 22)
        #expect(design.input.style.weight == .medium)

        #expect(design.search.headerHeight == 62)
        #expect(design.search.horizontalPadding == 22)
        #expect(design.search.spacing == 12)
        #expect(design.search.iconSymbol == "magnifyingglass")
        #expect(design.search.iconStyle.size == 20)
        #expect(design.search.iconStyle.weight == .semibold)

        #expect(design.results.list.horizontalPadding == 10)
        #expect(design.results.list.topPadding == 6)
        #expect(design.results.list.bottomPadding == 8)
        #expect(design.results.sectionHeader.style.size == 11)
        #expect(design.results.sectionHeader.style.weight == .semibold)
        #expect(design.results.sectionHeader.tracking == 0.9)
        #expect(design.results.sectionHeader.leadingPadding == 12)
        #expect(design.results.sectionHeader.firstTopPadding == 4)
        #expect(design.results.sectionHeader.topPadding == 12)
        #expect(design.results.sectionHeader.bottomPadding == 5)
        #expect(design.results.row.height == 50)
        #expect(design.results.row.cornerRadius == 10)
        #expect(design.results.row.horizontalPadding == 10)
        #expect(design.results.row.spacing == 12)
        #expect(design.results.row.textSpacing == 1)
        #expect(design.results.row.titleStyle.size == 15)
        #expect(design.results.row.titleStyle.weight == .medium)
        #expect(design.results.row.subtitleStyle.size == 11.5)
        #expect(design.results.row.subtitleStyle.weight == .regular)
        #expect(design.results.row.metaStyle.size == 11.5)
        #expect(design.results.row.metaStyle.weight == .medium)
        #expect(design.results.row.selectionStrokeWidth == 1)
        #expect(design.results.empty.spacing == 8)
        #expect(design.results.empty.horizontalPadding == 24)
        #expect(design.results.empty.iconSymbol == "magnifyingglass")
        #expect(design.results.empty.iconStyle.size == 26)
        #expect(design.results.empty.iconStyle.weight == .medium)
        #expect(design.results.empty.titleStyle.size == 15)
        #expect(design.results.empty.titleStyle.weight == .medium)
        #expect(design.results.empty.hintStyle.size == 12.5)
        #expect(design.results.empty.hintStyle.weight == .regular)

        #expect(design.footer.height == 36)
        #expect(design.footer.horizontalPadding == 18)
        #expect(design.footer.spacing == 14)
        #expect(design.footer.minimumSpacer == 8)
        #expect(design.footer.badge.spacing == 5)
        #expect(design.footer.badge.keyStyle.size == 11)
        #expect(design.footer.badge.keyStyle.weight == .semibold)
        #expect(design.footer.badge.keyHorizontalPadding == 5)
        #expect(design.footer.badge.keyVerticalPadding == 1.5)
        #expect(design.footer.badge.keyCornerRadius == 4)
        #expect(design.footer.badge.textStyle.size == 11.5)
        #expect(design.footer.badge.textStyle.weight == .medium)
        #expect(design.footer.warning.iconSymbol == "exclamationmark.triangle.fill")
        #expect(design.footer.warning.iconStyle.size == 10.5)
        #expect(design.footer.warning.iconStyle.weight == .semibold)
        #expect(design.footer.warning.textStyle.size == 11.5)
        #expect(design.footer.warning.textStyle.weight == .medium)
        #expect(design.footer.warning.spacing == 5)

        #expect(design.argument.headerHeight == 62)
        #expect(design.argument.headerHorizontalPadding == 22)
        #expect(design.argument.headerSpacing == 12)
        #expect(design.argument.bodyHorizontalPadding == 26)
        #expect(design.argument.bodyTopPadding == 22)
        #expect(design.argument.bodyBottomPadding == 20)
        #expect(design.argument.titleStyle.size == 24)
        #expect(design.argument.titleStyle.weight == .bold)
        #expect(design.argument.promptStyle.size == 14)
        #expect(design.argument.promptStyle.weight == .regular)
        #expect(design.argument.promptTopPadding == 6)
        #expect(design.argument.spacerMinLength == 16)
        let feedback = design.argument.feedback
        #expect(feedback.infoSymbol == "info.circle")
        #expect(feedback.infoStyle.size == 13)
        #expect(feedback.infoStyle.weight == .medium)
        #expect(feedback.infoTextStyle.size == 13)
        #expect(feedback.infoTextStyle.weight == .medium)
        #expect(feedback.infoSpacing == 8)
        #expect(feedback.infoVerticalPadding == 4)
        #expect(feedback.cardIconStyle.size == 14)
        #expect(feedback.cardIconStyle.weight == .semibold)
        #expect(feedback.cardTextStyle.size == 15)
        #expect(feedback.cardTextStyle.weight == .semibold)
        #expect(feedback.cardTrailingStyle.size == 11.5)
        #expect(feedback.cardTrailingStyle.weight == .medium)
        #expect(feedback.cardSpacing == 10)
        #expect(feedback.cardTrailingSpacing == 8)
        #expect(feedback.cardHorizontalPadding == 14)
        #expect(feedback.cardVerticalPadding == 12)
        #expect(feedback.cardCornerRadius == 12)
        #expect(feedback.cardFillOpacity == 0.13)
        #expect(feedback.cardStrokeOpacity == 0.30)
        #expect(feedback.cardStrokeWidth == 1)
        #expect(feedback.validSymbol == "checkmark.circle.fill")
        #expect(feedback.invalidSymbol == "exclamationmark.triangle.fill")
        #expect(isColor(feedback.validColor, 0.34, 0.84, 0.56, 1))
        #expect(isColor(feedback.invalidColor, 1.0, 0.46, 0.42, 1))
        #expect(isColor(feedback.textColor, 1, 1, 1, 0.95))
        #expect(isColor(feedback.trailingColor, 1, 1, 1, 0.45))

        let onboarding = design.onboarding
        #expect(onboarding.horizontalPadding == 32)
        #expect(onboarding.iconSize == 68)
        #expect(onboarding.iconCornerRadius == 18)
        #expect(onboarding.iconSymbol == "rectangle.split.2x1")
        #expect(onboarding.iconSymbolStyle.size == 30)
        #expect(onboarding.iconSymbolStyle.weight == .semibold)
        #expect(isColor(onboarding.iconGradient.start, 0.34, 0.62, 1.0, 1))
        #expect(isColor(onboarding.iconGradient.end, 0.42, 0.42, 0.96, 1))
        #expect(onboarding.iconGradient.from.x == 0)
        #expect(onboarding.iconGradient.from.y == 0)
        #expect(onboarding.iconGradient.to.x == 1)
        #expect(onboarding.iconGradient.to.y == 1)
        #expect(isColor(onboarding.iconBorder.color, 1, 1, 1, 0.22))
        #expect(onboarding.iconBorder.width == 1)
        #expect(isColor(onboarding.iconShadow.color, 0, 0, 0, 0.35))
        #expect(onboarding.iconShadow.radius == 10)
        #expect(onboarding.iconShadow.offsetY == 4)
        #expect(onboarding.titleStyle.size == 25)
        #expect(onboarding.titleStyle.weight == .bold)
        #expect(onboarding.titleTopPadding == 18)
        #expect(onboarding.messageStyle.size == 14)
        #expect(onboarding.messageStyle.weight == .regular)
        #expect(isColor(onboarding.messageColor, 1, 1, 1, 0.64))
        #expect(onboarding.messageTopPadding == 8)
        #expect(onboarding.messageLineSpacing == 2)
        #expect(onboarding.messageMaxWidth == 470)
        #expect(onboarding.buttonsTopPadding == 22)
        #expect(onboarding.buttonSpacing == 12)
        #expect(onboarding.buttonStyle.size == 14)
        #expect(onboarding.buttonStyle.weight == .semibold)
        #expect(onboarding.buttonShape == .capsule)
        #expect(onboarding.buttonCornerRadius == 18)
        #expect(onboarding.buttonHorizontalPadding == 20)
        #expect(onboarding.buttonVerticalPadding == 10)
        #expect(isColor(onboarding.primaryButtonTextColor, 1, 1, 1, 1))
        #expect(isColor(onboarding.primaryGradient.start, 0.28, 0.54, 1.0, 1))
        #expect(isColor(onboarding.primaryGradient.end, 0.34, 0.42, 0.96, 1))
        #expect(onboarding.primaryGradient.from.x == 0.5)
        #expect(onboarding.primaryGradient.from.y == 0)
        #expect(onboarding.primaryGradient.to.x == 0.5)
        #expect(onboarding.primaryGradient.to.y == 1)
        #expect(isColor(onboarding.primaryBorder.color, 1, 1, 1, 0.20))
        #expect(onboarding.primaryBorder.width == 1)
        #expect(isColor(onboarding.primaryShadow.color, 0, 0, 0, 0.25))
        #expect(onboarding.primaryShadow.radius == 4)
        #expect(onboarding.primaryShadow.offsetY == 2)
        #expect(isColor(onboarding.secondaryButtonTextColor, 1, 1, 1, 0.92))
        #expect(isColor(onboarding.secondaryButtonFill, 1, 1, 1, 0.12))
        #expect(isColor(onboarding.secondaryBorder.color, 1, 1, 1, 0.14))
        #expect(onboarding.secondaryBorder.width == 1)
        #expect(onboarding.footnoteTopPadding == 16)
        #expect(onboarding.footnoteSpacing == 6)
        #expect(onboarding.footnoteSymbol == "info.circle.fill")
        #expect(onboarding.footnoteIconStyle.size == 11.5)
        #expect(onboarding.footnoteIconStyle.weight == .semibold)
        #expect(onboarding.footnoteTextStyle.size == 12.5)
        #expect(onboarding.footnoteTextStyle.weight == .medium)
        #expect(isColor(onboarding.footnoteIconColor, 1.0, 0.6235, 0.0392, 0.92))
        #expect(isColor(onboarding.footnoteTextColor, 1, 1, 1, 0.68))
        #expect(onboarding.footnoteMaxWidth == 470)

        let icons = design.icons
        #expect(icons.size == 30)
        #expect(icons.cornerRadiusRatio == 0.27)
        #expect(icons.gradientStartOpacity == 0.98)
        #expect(icons.gradientEndOpacity == 0.70)
        #expect(icons.gradientFrom.x == 0)
        #expect(icons.gradientFrom.y == 0)
        #expect(icons.gradientTo.x == 1)
        #expect(icons.gradientTo.y == 1)
        #expect(isColor(icons.borderColor, 1, 1, 1, 0.20))
        #expect(icons.borderWidth == 0.75)
        #expect(icons.symbolScale == 0.47)
        #expect(icons.symbolWeight == .semibold)
        #expect(isColor(icons.symbolColor, 1, 1, 1, 1))
        #expect(isColor(icons.shadow.color, 0, 0, 0, 0.22))
        #expect(icons.shadow.radius == 2)
        #expect(icons.shadow.offsetY == 1)
    }

    @Test func tokenEnumCasesAndRawValues() {
        #expect(DesignWeight.allCases == [.regular, .medium, .semibold, .bold])
        #expect(DesignWeight.allCases.map(\.rawValue) == ["regular", "medium", "semibold", "bold"])
        #expect(PanelAnchor.allCases == [.left, .center, .right])
        #expect(PanelAnchor.allCases.map(\.rawValue) == ["left", "center", "right"])
        #expect(PanelMaterial.allCases.map(\.rawValue) == [
            "hud", "sidebar", "popover", "menu", "header",
            "underWindow", "content", "window", "none",
        ])
        #expect(OnboardingDesign.ButtonShape.allCases.map(\.rawValue) == ["capsule", "rounded"])
        #expect(Config.default.design == LauncherDesign.default)
    }

    @Test func commandCategoryAccentsAndAccentResolutionMatchOldStyle() throws {
        let commands = LauncherDesign.default.commands
        let expected: [(CommandCategory, String, Double, Double, Double)] = [
            (.window, "macwindow", 0.30, 0.62, 1.0),
            (.halves, "rectangle.split.2x1", 0.45, 0.50, 0.98),
            (.edges, "arrow.up.to.line", 0.20, 0.72, 0.78),
            (.thirds, "rectangle.split.3x1", 0.25, 0.74, 0.52),
            (.fourths, "square.split.2x1", 0.96, 0.60, 0.24),
            (.quarters, "square.grid.2x2", 0.94, 0.42, 0.60),
            (.sixths, "square.grid.3x2", 0.64, 0.46, 0.95),
            (.displays, "display", 0.20, 0.66, 0.94),
            (.windows, "macwindow.on.rectangle", 0.95, 0.70, 0.25),
            (.spaces, "square.stack.3d.up", 0.52, 0.48, 0.96),
            (.custom, "wand.and.stars", 0.96, 0.76, 0.30),
        ]
        for (category, symbol, red, green, blue) in expected {
            let accent = commands.categories[category]
            #expect(accent.symbol == symbol)
            #expect(isColor(accent.color, red, green, blue, 1))
        }

        let resize = commands.accent(for: .resizeWindow, category: .window)
        #expect(resize.symbol == "arrow.up.left.and.arrow.down.right")
        #expect(isColor(resize.color, 0.30, 0.60, 1.0, 1))
        let moveWindow = commands.accent(for: .moveWindow, category: .window)
        #expect(moveWindow.symbol == "arrow.up.and.down.and.arrow.left.and.right")
        #expect(isColor(moveWindow.color, 0.30, 0.60, 1.0, 1))

        let edgeCases: [(CommandID, String)] = [
            (.moveUp, "arrow.up.to.line"),
            (.moveDown, "arrow.down.to.line"),
            (.moveLeft, "arrow.left.to.line"),
            (.moveRight, "arrow.right.to.line"),
        ]
        for (id, symbol) in edgeCases {
            let accent = commands.accent(for: id, category: nil)
            #expect(accent.symbol == symbol)
            #expect(isColor(accent.color, 0.20, 0.72, 0.78, 1))
            let explicit = commands.accent(for: id, category: .edges)
            #expect(explicit.symbol == symbol)
            #expect(isColor(explicit.color, 0.20, 0.72, 0.78, 1))
        }

        let windowBase = commands.categories.window
        let defaultCategory = commands.accent(for: .toggleFullscreen, category: nil)
        #expect(defaultCategory.symbol == windowBase.symbol)
        #expect(isColor(
            defaultCategory.color,
            windowBase.color.red,
            windowBase.color.green,
            windowBase.color.blue,
            windowBase.color.alpha
        ))
        let halvesBase = commands.accent(for: .leftHalf, category: .halves)
        #expect(halvesBase.symbol == "rectangle.split.2x1")
        #expect(isColor(halvesBase.color, 0.45, 0.50, 0.98, 1))

        #expect(commands.calculator.symbol == "plus.forwardslash.minus")
        #expect(isColor(commands.calculator.color, 0.13, 0.68, 0.62, 1))
        #expect(commands.web.symbol == "globe")
        #expect(isColor(commands.web.color, 0.26, 0.55, 0.98, 1))
        #expect(commands.setting.symbol == "gearshape.fill")
        #expect(isColor(commands.setting.color, 0.48, 0.56, 0.68, 1))
        #expect(commands.system.symbol == "power")
        #expect(isColor(commands.system.color, 0.90, 0.38, 0.32, 1))

        #expect(Set(commands.overrides.keys).count == 6)

        let customID = try #require(CommandID("custom-command"))
        let custom = commands.accent(for: customID, category: .custom)
        #expect(custom.symbol == "wand.and.stars")
        #expect(isColor(custom.color, 0.96, 0.76, 0.30, 1))
    }

    @Test func systemActionAccentPreservesConfiguredStyleAndUsesLockSymbol() throws {
        let design = try decodeDesign(
            #"{"design":{"commands":{"system":{"symbol":"power.circle","color":[0.25,0.5,0.75,1]}}}}"#
        )

        let lock = design.commands.accent(for: .lock)
        #expect(lock.symbol == "lock.fill")
        #expect(isColor(lock.color, 0.25, 0.5, 0.75, 1))

        for action in [SystemAction.shutDown, .restart] {
            let accent = design.commands.accent(for: action)
            #expect(accent.symbol == "power.circle")
            #expect(isColor(accent.color, 0.25, 0.5, 0.75, 1))
        }

        let defaults = LauncherDesign.default.commands
        #expect(defaults.accent(for: .lock).symbol == "lock.fill")
        #expect(defaults.accent(for: .lock).color == defaults.system.color)
        #expect(defaults.accent(for: .shutDown).symbol == defaults.system.symbol)
        #expect(defaults.accent(for: .shutDown).color == defaults.system.color)
        #expect(defaults.accent(for: .restart).symbol == defaults.system.symbol)
        #expect(defaults.accent(for: .restart).color == defaults.system.color)
    }

    @Test func defaultOverrideSetMatchesExpectedIDs() {
        let overrides = LauncherDesign.default.commands.overrides
        #expect(Set(overrides.keys) == [
            .resizeWindow, .moveWindow, .moveUp, .moveDown, .moveLeft, .moveRight,
        ])
        #expect(overrides[.resizeWindow]?.symbol == "arrow.up.left.and.arrow.down.right")
        #expect(overrides[.moveWindow]?.symbol == "arrow.up.and.down.and.arrow.left.and.right")
        #expect(overrides[.moveUp]?.symbol == "arrow.up.to.line")
        #expect(overrides[.moveDown]?.symbol == "arrow.down.to.line")
        #expect(overrides[.moveLeft]?.symbol == "arrow.left.to.line")
        #expect(overrides[.moveRight]?.symbol == "arrow.right.to.line")
    }

    @Test func panelGeometryDefaultMatchesOldScreenGeometry() {
        let visible = CGRect(x: 0, y: 25, width: 1512, height: 932)
        let origin = PanelGeometry.origin(of: LauncherDesign.default.panel, in: visible)
        let oldX = visible.midX - 680 / 2
        let oldTop = visible.maxY - visible.height * 0.16
        let oldY = oldTop - 420
        #expect(isClose(origin.x, oldX))
        #expect(isClose(origin.y, oldY))
        #expect(isClose(origin.x, 416))
        #expect(isClose(origin.y, 387.88))
    }

    @Test func panelGeometryAnchorsOffsetsAndTopFraction() throws {
        let visible = CGRect(x: 0, y: 25, width: 1512, height: 932)

        let left = try decodeDesign(#"{"design":{"panel":{"placement":{"anchor":"left","offsetX":12}}}}"#)
        let leftOrigin = PanelGeometry.origin(of: left.panel, in: visible)
        #expect(isClose(leftOrigin.x, 12))
        #expect(isClose(leftOrigin.y, 387.88))

        let right = try decodeDesign(#"{"design":{"panel":{"placement":{"anchor":"right","offsetX":-10}}}}"#)
        let rightOrigin = PanelGeometry.origin(of: right.panel, in: visible)
        #expect(isClose(rightOrigin.x, 1512 - 680 - 10))

        let top = try decodeDesign(#"{"design":{"panel":{"placement":{"topFraction":0.10}}}}"#)
        let topOrigin = PanelGeometry.origin(of: top.panel, in: visible)
        #expect(isClose(topOrigin.x, 416))
        #expect(isClose(topOrigin.y, 25 + 932 - 932 * 0.10 - 420))
    }

    @Test func panelGeometryClampsToVisibleFrameAndPinsOversizedPanel() throws {
        let visible = CGRect(x: 0, y: 25, width: 1512, height: 932)

        let farLeft = try decodeDesign(#"{"design":{"panel":{"placement":{"offsetX":-5000}}}}"#)
        #expect(isClose(PanelGeometry.origin(of: farLeft.panel, in: visible).x, 0))

        let farRight = try decodeDesign(#"{"design":{"panel":{"placement":{"offsetX":5000}}}}"#)
        #expect(isClose(PanelGeometry.origin(of: farRight.panel, in: visible).x, 1512 - 680))

        let bottom = try decodeDesign(#"{"design":{"panel":{"placement":{"topFraction":1}}}}"#)
        let bottomOrigin = PanelGeometry.origin(of: bottom.panel, in: visible)
        #expect(isClose(bottomOrigin.y, 25))

        let high = try decodeDesign(#"{"design":{"panel":{"placement":{"topFraction":0}}}}"#)
        let highOrigin = PanelGeometry.origin(of: high.panel, in: visible)
        #expect(isClose(highOrigin.y, 25 + 932 - 420))

        let oversized = try decodeDesign(
            #"{"design":{"panel":{"width":2000,"height":1200,"placement":{"anchor":"right","offsetX":20,"topFraction":0.5}}}}"#
        )
        let oversizedOrigin = PanelGeometry.origin(of: oversized.panel, in: visible)
        #expect(isClose(oversizedOrigin.x, 0))
        #expect(isClose(oversizedOrigin.y, 25))

        let exactWidth = try decodeDesign(#"{"design":{"panel":{"width":1512}}}"#)
        let exactOrigin = PanelGeometry.origin(of: exactWidth.panel, in: visible)
        #expect(isClose(exactOrigin.x, 0))
        #expect(isClose(exactOrigin.y, 387.88))

        let secondary = CGRect(x: -1680, y: 25, width: 1680, height: 1025)
        let secondaryOrigin = PanelGeometry.origin(of: LauncherDesign.default.panel, in: secondary)
        #expect(isClose(secondaryOrigin.x, -1680 + 1680 / 2 - 340))
        #expect(isClose(secondaryOrigin.y, 25 + 1025 - 1025 * 0.16 - 420))
    }
}
