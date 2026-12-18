import CoreGraphics
import Foundation

public struct DesignColor: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double
    public let alpha: Double
}

extension DesignColor {
    static func white(_ alpha: Double) -> DesignColor {
        DesignColor(red: 1, green: 1, blue: 1, alpha: alpha)
    }

    static func rgba(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double) -> DesignColor {
        DesignColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    static func darkSystemOrange(_ alpha: Double) -> DesignColor {
        DesignColor(red: 1.0, green: 0.6235, blue: 0.0392, alpha: alpha)
    }
}

public enum DesignWeight: String, CaseIterable, Equatable, Sendable {
    case regular, medium, semibold, bold
}

public struct DesignTextStyle: Equatable, Sendable {
    public internal(set) var size: CGFloat = 15
    public internal(set) var weight: DesignWeight = .medium
}

public struct DesignStroke: Equatable, Sendable {
    public internal(set) var color: DesignColor
    public internal(set) var width: CGFloat
}

public struct DesignPoint: Equatable, Sendable {
    public internal(set) var x: CGFloat = 0
    public internal(set) var y: CGFloat = 0
}

public struct DesignGradient: Equatable, Sendable {
    public internal(set) var start: DesignColor
    public internal(set) var end: DesignColor
    public internal(set) var from = DesignPoint(x: 0, y: 0)
    public internal(set) var to = DesignPoint(x: 1, y: 1)
}

public struct DesignShadow: Equatable, Sendable {
    public internal(set) var color: DesignColor
    public internal(set) var radius: CGFloat
    public internal(set) var offsetY: CGFloat
}

public enum PanelMaterial: String, CaseIterable, Equatable, Sendable {
    case hud, sidebar, popover, menu, header, underWindow, content, window, none
}

public enum PanelAnchor: String, CaseIterable, Equatable, Sendable {
    case left, center, right
}

public struct PanelDesign: Equatable, Sendable {
    public struct Placement: Equatable, Sendable {
        public internal(set) var anchor: PanelAnchor = .center
        public internal(set) var offsetX: CGFloat = 0
        public internal(set) var topFraction: CGFloat = 0.16
    }

    public internal(set) var width: CGFloat = 680
    public internal(set) var height: CGFloat = 420
    public internal(set) var cornerRadius: CGFloat = 18
    public internal(set) var material: PanelMaterial = .hud
    public internal(set) var fill: DesignColor = .rgba(0, 0, 0, 0.18)
    public internal(set) var border = DesignStroke(color: .white(0.15), width: 1)
    public internal(set) var shadow: Bool = true
    public internal(set) var placement = Placement()
}

public struct PaletteDesign: Equatable, Sendable {
    public internal(set) var primaryText: DesignColor = .white(0.96)
    public internal(set) var secondaryText: DesignColor = .white(0.58)
    public internal(set) var tertiaryText: DesignColor = .white(0.40)
    public internal(set) var rowTitle: DesignColor = .white(0.86)
    public internal(set) var rowTitleSelected: DesignColor = .white(0.98)
    public internal(set) var rowSubtitle: DesignColor = .white(0.46)
    public internal(set) var rowSubtitleSelected: DesignColor = .white(0.62)
    public internal(set) var rowMeta: DesignColor = .white(0.40)
    public internal(set) var rowMetaSelected: DesignColor = .white(0.68)
    public internal(set) var selectionFill: DesignColor = .white(0.14)
    public internal(set) var selectionStroke: DesignColor = .white(0.12)
    public internal(set) var hairline: DesignColor = .white(0.08)
    public internal(set) var hairlineThickness: CGFloat = 1
    public internal(set) var searchIcon: DesignColor = .white(0.55)
    public internal(set) var emptyIcon: DesignColor = .white(0.26)
    public internal(set) var emptyTitle: DesignColor = .white(0.78)
    public internal(set) var inputText: DesignColor = .white(1)
    public internal(set) var inputPlaceholder: DesignColor = .white(0.30)
    public internal(set) var inputCaret: DesignColor = .white(1)
    public internal(set) var inputSelectionFill = DesignColor.rgba(0.30, 0.52, 0.98, 0.55)
    public internal(set) var inputSelectionText: DesignColor = .white(1)
    public internal(set) var hintKey: DesignColor = .white(0.76)
    public internal(set) var hintText: DesignColor = .white(0.50)
    public internal(set) var hintKeyFill: DesignColor = .white(0.11)
    public internal(set) var warning = DesignColor.darkSystemOrange(0.90)
}

public struct InputDesign: Equatable, Sendable {
    public internal(set) var height: CGFloat = 30
    public internal(set) var style = DesignTextStyle(size: 22, weight: .medium)
}

public struct SearchDesign: Equatable, Sendable {
    public internal(set) var headerHeight: CGFloat = 62
    public internal(set) var horizontalPadding: CGFloat = 22
    public internal(set) var spacing: CGFloat = 12
    public internal(set) var iconSymbol = "magnifyingglass"
    public internal(set) var iconStyle = DesignTextStyle(size: 20, weight: .semibold)
}

public struct ResultsDesign: Equatable, Sendable {
    public struct List: Equatable, Sendable {
        public internal(set) var horizontalPadding: CGFloat = 10
        public internal(set) var topPadding: CGFloat = 6
        public internal(set) var bottomPadding: CGFloat = 8
    }

    public struct SectionHeader: Equatable, Sendable {
        public internal(set) var style = DesignTextStyle(size: 11, weight: .semibold)
        public internal(set) var tracking: CGFloat = 0.9
        public internal(set) var leadingPadding: CGFloat = 12
        public internal(set) var firstTopPadding: CGFloat = 4
        public internal(set) var topPadding: CGFloat = 12
        public internal(set) var bottomPadding: CGFloat = 5
    }

    public struct Row: Equatable, Sendable {
        public internal(set) var height: CGFloat = 50
        public internal(set) var cornerRadius: CGFloat = 10
        public internal(set) var horizontalPadding: CGFloat = 10
        public internal(set) var spacing: CGFloat = 12
        public internal(set) var textSpacing: CGFloat = 1
        public internal(set) var titleStyle = DesignTextStyle(size: 15, weight: .medium)
        public internal(set) var subtitleStyle = DesignTextStyle(size: 11.5, weight: .regular)
        public internal(set) var metaStyle = DesignTextStyle(size: 11.5, weight: .medium)
        public internal(set) var selectionStrokeWidth: CGFloat = 1
    }

    public struct Empty: Equatable, Sendable {
        public internal(set) var spacing: CGFloat = 8
        public internal(set) var horizontalPadding: CGFloat = 24
        public internal(set) var iconSymbol = "magnifyingglass"
        public internal(set) var iconStyle = DesignTextStyle(size: 26, weight: .medium)
        public internal(set) var titleStyle = DesignTextStyle(size: 15, weight: .medium)
        public internal(set) var hintStyle = DesignTextStyle(size: 12.5, weight: .regular)
    }

    public internal(set) var list = List()
    public internal(set) var sectionHeader = SectionHeader()
    public internal(set) var row = Row()
    public internal(set) var empty = Empty()
}

public struct FooterDesign: Equatable, Sendable {
    public struct Badge: Equatable, Sendable {
        public internal(set) var spacing: CGFloat = 5
        public internal(set) var keyStyle = DesignTextStyle(size: 11, weight: .semibold)
        public internal(set) var keyHorizontalPadding: CGFloat = 5
        public internal(set) var keyVerticalPadding: CGFloat = 1.5
        public internal(set) var keyCornerRadius: CGFloat = 4
        public internal(set) var textStyle = DesignTextStyle(size: 11.5, weight: .medium)
    }

    public struct Warning: Equatable, Sendable {
        public internal(set) var iconSymbol = "exclamationmark.triangle.fill"
        public internal(set) var iconStyle = DesignTextStyle(size: 10.5, weight: .semibold)
        public internal(set) var textStyle = DesignTextStyle(size: 11.5, weight: .medium)
        public internal(set) var spacing: CGFloat = 5
    }

    public internal(set) var height: CGFloat = 36
    public internal(set) var horizontalPadding: CGFloat = 18
    public internal(set) var spacing: CGFloat = 14
    public internal(set) var minimumSpacer: CGFloat = 8
    public internal(set) var badge = Badge()
    public internal(set) var warning = Warning()
}

public struct ArgumentDesign: Equatable, Sendable {
    public struct Feedback: Equatable, Sendable {
        public internal(set) var infoSymbol = "info.circle"
        public internal(set) var infoStyle = DesignTextStyle(size: 13, weight: .medium)
        public internal(set) var infoTextStyle = DesignTextStyle(size: 13, weight: .medium)
        public internal(set) var infoSpacing: CGFloat = 8
        public internal(set) var infoVerticalPadding: CGFloat = 4
        public internal(set) var cardIconStyle = DesignTextStyle(size: 14, weight: .semibold)
        public internal(set) var cardTextStyle = DesignTextStyle(size: 15, weight: .semibold)
        public internal(set) var cardTrailingStyle = DesignTextStyle(size: 11.5, weight: .medium)
        public internal(set) var cardSpacing: CGFloat = 10
        public internal(set) var cardTrailingSpacing: CGFloat = 8
        public internal(set) var cardHorizontalPadding: CGFloat = 14
        public internal(set) var cardVerticalPadding: CGFloat = 12
        public internal(set) var cardCornerRadius: CGFloat = 12
        public internal(set) var cardFillOpacity: CGFloat = 0.13
        public internal(set) var cardStrokeOpacity: CGFloat = 0.30
        public internal(set) var cardStrokeWidth: CGFloat = 1
        public internal(set) var validSymbol = "checkmark.circle.fill"
        public internal(set) var invalidSymbol = "exclamationmark.triangle.fill"
        public internal(set) var validColor = DesignColor.rgba(0.34, 0.84, 0.56, 1)
        public internal(set) var invalidColor = DesignColor.rgba(1.0, 0.46, 0.42, 1)
        public internal(set) var textColor: DesignColor = .white(0.95)
        public internal(set) var trailingColor: DesignColor = .white(0.45)
    }

    public internal(set) var headerHeight: CGFloat = 62
    public internal(set) var headerHorizontalPadding: CGFloat = 22
    public internal(set) var headerSpacing: CGFloat = 12
    public internal(set) var bodyHorizontalPadding: CGFloat = 26
    public internal(set) var bodyTopPadding: CGFloat = 22
    public internal(set) var bodyBottomPadding: CGFloat = 20
    public internal(set) var titleStyle = DesignTextStyle(size: 24, weight: .bold)
    public internal(set) var promptStyle = DesignTextStyle(size: 14, weight: .regular)
    public internal(set) var promptTopPadding: CGFloat = 6
    public internal(set) var spacerMinLength: CGFloat = 16
    public internal(set) var feedback = Feedback()
}

public struct OnboardingDesign: Equatable, Sendable {
    public enum ButtonShape: String, CaseIterable, Equatable, Sendable {
        case capsule, rounded
    }

    public internal(set) var horizontalPadding: CGFloat = 32
    public internal(set) var iconSize: CGFloat = 68
    public internal(set) var iconCornerRadius: CGFloat = 18
    public internal(set) var iconSymbol = "rectangle.split.2x1"
    public internal(set) var iconSymbolStyle = DesignTextStyle(size: 30, weight: .semibold)
    public internal(set) var iconGradient = DesignGradient(
        start: .rgba(0.34, 0.62, 1.0, 1),
        end: .rgba(0.42, 0.42, 0.96, 1)
    )
    public internal(set) var iconBorder = DesignStroke(color: .white(0.22), width: 1)
    public internal(set) var iconShadow = DesignShadow(color: .rgba(0, 0, 0, 0.35), radius: 10, offsetY: 4)
    public internal(set) var titleStyle = DesignTextStyle(size: 25, weight: .bold)
    public internal(set) var titleTopPadding: CGFloat = 18
    public internal(set) var messageStyle = DesignTextStyle(size: 14, weight: .regular)
    public internal(set) var messageColor: DesignColor = .white(0.64)
    public internal(set) var messageTopPadding: CGFloat = 8
    public internal(set) var messageLineSpacing: CGFloat = 2
    public internal(set) var messageMaxWidth: CGFloat = 470
    public internal(set) var buttonsTopPadding: CGFloat = 22
    public internal(set) var buttonSpacing: CGFloat = 12
    public internal(set) var buttonStyle = DesignTextStyle(size: 14, weight: .semibold)
    public internal(set) var buttonShape: ButtonShape = .capsule
    public internal(set) var buttonCornerRadius: CGFloat = 18
    public internal(set) var buttonHorizontalPadding: CGFloat = 20
    public internal(set) var buttonVerticalPadding: CGFloat = 10
    public internal(set) var primaryButtonTextColor: DesignColor = .white(1)
    public internal(set) var primaryGradient = DesignGradient(
        start: .rgba(0.28, 0.54, 1.0, 1),
        end: .rgba(0.34, 0.42, 0.96, 1),
        from: DesignPoint(x: 0.5, y: 0),
        to: DesignPoint(x: 0.5, y: 1)
    )
    public internal(set) var primaryBorder = DesignStroke(color: .white(0.20), width: 1)
    public internal(set) var primaryShadow = DesignShadow(color: .rgba(0, 0, 0, 0.25), radius: 4, offsetY: 2)
    public internal(set) var secondaryButtonTextColor: DesignColor = .white(0.92)
    public internal(set) var secondaryButtonFill: DesignColor = .white(0.12)
    public internal(set) var secondaryBorder = DesignStroke(color: .white(0.14), width: 1)
    public internal(set) var footnoteTopPadding: CGFloat = 16
    public internal(set) var footnoteSpacing: CGFloat = 6
    public internal(set) var footnoteSymbol = "info.circle.fill"
    public internal(set) var footnoteIconStyle = DesignTextStyle(size: 11.5, weight: .semibold)
    public internal(set) var footnoteTextStyle = DesignTextStyle(size: 12.5, weight: .medium)
    public internal(set) var footnoteIconColor = DesignColor.darkSystemOrange(0.92)
    public internal(set) var footnoteTextColor: DesignColor = .white(0.68)
    public internal(set) var footnoteMaxWidth: CGFloat = 470
}

public struct IconsDesign: Equatable, Sendable {
    public internal(set) var size: CGFloat = 30
    public internal(set) var cornerRadiusRatio: CGFloat = 0.27
    public internal(set) var gradientStartOpacity: CGFloat = 0.98
    public internal(set) var gradientEndOpacity: CGFloat = 0.70
    public internal(set) var gradientFrom = DesignPoint(x: 0, y: 0)
    public internal(set) var gradientTo = DesignPoint(x: 1, y: 1)
    public internal(set) var borderColor: DesignColor = .white(0.20)
    public internal(set) var borderWidth: CGFloat = 0.75
    public internal(set) var symbolScale: CGFloat = 0.47
    public internal(set) var symbolWeight: DesignWeight = .semibold
    public internal(set) var symbolColor: DesignColor = .white(1)
    public internal(set) var shadow = DesignShadow(color: .rgba(0, 0, 0, 0.22), radius: 2, offsetY: 1)
}

public struct CommandAccentDesign: Equatable, Sendable {
    public internal(set) var symbol: String
    public internal(set) var color: DesignColor
}

public struct CommandAccentOverride: Equatable, Sendable {
    public internal(set) var symbol: String? = nil
    public internal(set) var color: DesignColor? = nil
}

public struct CommandCategoryAccents: Equatable, Sendable {
    public internal(set) var window = CommandAccentDesign(symbol: "macwindow", color: .rgba(0.30, 0.62, 1.0, 1))
    public internal(set) var halves = CommandAccentDesign(symbol: "rectangle.split.2x1", color: .rgba(0.45, 0.50, 0.98, 1))
    public internal(set) var edges = CommandAccentDesign(symbol: "arrow.up.to.line", color: .rgba(0.20, 0.72, 0.78, 1))
    public internal(set) var thirds = CommandAccentDesign(symbol: "rectangle.split.3x1", color: .rgba(0.25, 0.74, 0.52, 1))
    public internal(set) var fourths = CommandAccentDesign(symbol: "square.split.2x1", color: .rgba(0.96, 0.60, 0.24, 1))
    public internal(set) var quarters = CommandAccentDesign(symbol: "square.grid.2x2", color: .rgba(0.94, 0.42, 0.60, 1))
    public internal(set) var sixths = CommandAccentDesign(symbol: "square.grid.3x2", color: .rgba(0.64, 0.46, 0.95, 1))
    public internal(set) var displays = CommandAccentDesign(symbol: "display", color: .rgba(0.20, 0.66, 0.94, 1))
    public internal(set) var windows = CommandAccentDesign(symbol: "macwindow.on.rectangle", color: .rgba(0.95, 0.70, 0.25, 1))
    public internal(set) var spaces = CommandAccentDesign(symbol: "square.stack.3d.up", color: .rgba(0.52, 0.48, 0.96, 1))
    public internal(set) var custom = CommandAccentDesign(symbol: "wand.and.stars", color: .rgba(0.96, 0.76, 0.30, 1))

    public subscript(category: CommandCategory) -> CommandAccentDesign {
        switch category {
        case .window: return window
        case .halves: return halves
        case .edges: return edges
        case .thirds: return thirds
        case .fourths: return fourths
        case .quarters: return quarters
        case .sixths: return sixths
        case .displays: return displays
        case .windows: return windows
        case .spaces: return spaces
        case .custom: return custom
        }
    }
}

public struct CommandStyleDesign: Equatable, Sendable {
    public internal(set) var categories = CommandCategoryAccents()
    public internal(set) var calculator = CommandAccentDesign(
        symbol: "plus.forwardslash.minus",
        color: .rgba(0.13, 0.68, 0.62, 1)
    )
    public internal(set) var web = CommandAccentDesign(symbol: "globe", color: .rgba(0.26, 0.55, 0.98, 1))
    public internal(set) var setting = CommandAccentDesign(symbol: "gearshape.fill", color: .rgba(0.48, 0.56, 0.68, 1))
    public internal(set) var system = CommandAccentDesign(symbol: "power", color: .rgba(0.90, 0.38, 0.32, 1))
    public internal(set) var overrides: [CommandID: CommandAccentOverride] = [
        .resizeWindow: CommandAccentOverride(
            symbol: "arrow.up.left.and.arrow.down.right",
            color: .rgba(0.30, 0.60, 1.0, 1)
        ),
        .moveWindow: CommandAccentOverride(
            symbol: "arrow.up.and.down.and.arrow.left.and.right",
            color: .rgba(0.30, 0.60, 1.0, 1)
        ),
        .moveUp: CommandAccentOverride(
            symbol: "arrow.up.to.line",
            color: .rgba(0.20, 0.72, 0.78, 1)
        ),
        .moveDown: CommandAccentOverride(
            symbol: "arrow.down.to.line",
            color: .rgba(0.20, 0.72, 0.78, 1)
        ),
        .moveLeft: CommandAccentOverride(
            symbol: "arrow.left.to.line",
            color: .rgba(0.20, 0.72, 0.78, 1)
        ),
        .moveRight: CommandAccentOverride(
            symbol: "arrow.right.to.line",
            color: .rgba(0.20, 0.72, 0.78, 1)
        ),
    ]

    public func accent(for command: CommandID, category: CommandCategory?) -> CommandAccentDesign {
        let base = categories[category ?? .window]
        guard let override = overrides[command] else { return base }
        return CommandAccentDesign(
            symbol: override.symbol ?? base.symbol,
            color: override.color ?? base.color
        )
    }

    public func accent(for action: SystemAction) -> CommandAccentDesign {
        CommandAccentDesign(symbol: action.symbolOverride ?? system.symbol, color: system.color)
    }
}

public struct LauncherDesign: Equatable, Sendable {
    public internal(set) var panel = PanelDesign()
    public internal(set) var palette = PaletteDesign()
    public internal(set) var input = InputDesign()
    public internal(set) var search = SearchDesign()
    public internal(set) var results = ResultsDesign()
    public internal(set) var footer = FooterDesign()
    public internal(set) var argument = ArgumentDesign()
    public internal(set) var onboarding = OnboardingDesign()
    public internal(set) var icons = IconsDesign()
    public internal(set) var commands = CommandStyleDesign()

    public static let `default` = LauncherDesign()
}

public enum PanelGeometry {
    /// Computes the Cocoa (bottom-left origin) panel origin inside a visible frame.
    /// Anchors align the panel's left edge, center, or right edge to the visible frame,
    /// shifted by `offsetX`. `topFraction` is measured downward from the visible top.
    /// The result is clamped inside the visible frame, pinning to the minimum edge on an
    /// axis when the panel is at least as large as the visible frame.
    public static func origin(of panel: PanelDesign, in visibleFrame: CGRect) -> CGPoint {
        let placement = panel.placement
        let desiredX: CGFloat
        switch placement.anchor {
        case .left:
            desiredX = visibleFrame.minX + placement.offsetX
        case .center:
            desiredX = visibleFrame.midX - panel.width / 2 + placement.offsetX
        case .right:
            desiredX = visibleFrame.maxX - panel.width + placement.offsetX
        }
        let x = clampOrigin(
            desiredX,
            size: panel.width,
            lower: visibleFrame.minX,
            upper: visibleFrame.maxX
        )
        let top = visibleFrame.maxY - visibleFrame.height * placement.topFraction
        let y = clampOrigin(
            top - panel.height,
            size: panel.height,
            lower: visibleFrame.minY,
            upper: visibleFrame.maxY
        )
        return CGPoint(x: x, y: y)
    }

    private static func clampOrigin(
        _ desired: CGFloat,
        size: CGFloat,
        lower: CGFloat,
        upper: CGFloat
    ) -> CGFloat {
        guard size < upper - lower else { return lower }
        return min(max(desired, lower), upper - size)
    }
}
