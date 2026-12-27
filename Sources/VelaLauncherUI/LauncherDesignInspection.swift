import SwiftUI
import VelaCore

private struct LauncherDesignInspectionEnabledKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    var launcherDesignInspectionEnabled: Bool {
        get { self[LauncherDesignInspectionEnabledKey.self] }
        set { self[LauncherDesignInspectionEnabledKey.self] = newValue }
    }
}

public struct LauncherDesignInspectionTarget: Identifiable, Equatable {
    public let id: String
    public let title: String
    public let paths: [String]
    public let frame: CGRect

    public init(id: String, title: String, paths: [String], frame: CGRect) {
        self.id = id
        self.title = title
        self.paths = paths
        self.frame = frame
    }
}

public struct LauncherDesignInspectionPreferenceKey: PreferenceKey {
    public static var defaultValue: [LauncherDesignInspectionTarget] { [] }

    public static func reduce(
        value: inout [LauncherDesignInspectionTarget],
        nextValue: () -> [LauncherDesignInspectionTarget]
    ) {
        var seen = Set<String>()
        value = (value + nextValue()).filter { target in
            seen.insert(target.id).inserted
        }
    }
}

public enum LauncherDesignInspectionCoordinateSpace {
    public static let name = "LauncherDesignInspection"
}

public enum LauncherDesignInspection {
    /// Hit-tests in the launcher's unscaled coordinates. The smallest containing region wins, so
    /// text takes precedence over its row, and a row takes precedence over the panel.
    public static func target(
        at point: CGPoint,
        targets: [LauncherDesignInspectionTarget]
    ) -> LauncherDesignInspectionTarget? {
        targets
            .filter { $0.frame.contains(point) }
            .sorted { lhs, rhs in
                let lhsArea = lhs.frame.width * lhs.frame.height
                let rhsArea = rhs.frame.width * rhs.frame.height
                return lhsArea == rhsArea ? lhs.id < rhs.id : lhsArea < rhsArea
            }
            .first
    }

    /// Returns every design field matched by `paths`, where a path matches either an exact field
    /// path or a group prefix (`path + "."`).
    public static func matchingFields(
        for paths: [String],
        in fields: [DesignEditField] = LauncherDesignEditing.fields
    ) -> [DesignEditField] {
        let normalizedPaths = paths.map { path -> String in
            path.hasSuffix(".") ? String(path.dropLast()) : path
        }
        return fields.filter { field in
            normalizedPaths.contains { path in
                guard !path.isEmpty else { return false }
                return field.path == path || field.path.hasPrefix(path + ".")
            }
        }
    }
}

/// Centralized design path groups attached to the launcher's inspection targets. Keeping every
/// rendered path here lets the test suite validate them against `LauncherDesignEditing.fields`.
public enum LauncherDesignInspectionCatalog {
    // MARK: Panel

    public static let panel = ["design.panel"]

    // MARK: Search

    public static let searchIcon = [
        "design.search.iconSymbol",
        "design.search.iconStyle",
        "design.palette.searchIcon"
    ]

    public static let input = [
        "design.input",
        "design.palette.inputText",
        "design.palette.inputPlaceholder",
        "design.palette.inputCaret",
        "design.palette.inputSelectionFill",
        "design.palette.inputSelectionText"
    ]

    public static let searchInput = input
    public static let argumentInput = input

    public static let searchHeader = [
        "design.search.headerHeight",
        "design.search.horizontalPadding",
        "design.search.spacing"
    ]

    public static let resultsList = ["design.results.list"]

    public static let sectionHeader = [
        "design.results.sectionHeader",
        "design.palette.tertiaryText"
    ]

    // MARK: Empty state

    public static let emptyIcon = [
        "design.results.empty.iconSymbol",
        "design.results.empty.iconStyle",
        "design.palette.emptyIcon"
    ]

    public static let emptyTitle = [
        "design.results.empty.titleStyle",
        "design.palette.emptyTitle"
    ]

    public static let emptyHint = [
        "design.results.empty.hintStyle",
        "design.palette.tertiaryText"
    ]

    public static let emptyLayout = [
        "design.results.empty.spacing",
        "design.results.empty.horizontalPadding"
    ]

    // MARK: Result row

    public static let rowTitle = [
        "design.results.row.titleStyle",
        "design.palette.rowTitle",
        "design.palette.rowTitleSelected"
    ]

    public static let rowSubtitle = [
        "design.results.row.subtitleStyle",
        "design.palette.rowSubtitle",
        "design.palette.rowSubtitleSelected"
    ]

    public static let rowMeta = [
        "design.results.row.metaStyle",
        "design.palette.rowMeta",
        "design.palette.rowMetaSelected"
    ]

    public static let rowLayout = [
        "design.results.row.height",
        "design.results.row.cornerRadius",
        "design.results.row.horizontalPadding",
        "design.results.row.spacing",
        "design.results.row.textSpacing",
        "design.results.row.selectionStrokeWidth",
        "design.palette.selectionFill",
        "design.palette.selectionStroke"
    ]

    // MARK: Commands

    public static let commandIconBase = ["design.icons"]

    public static func commandIcon(accentPaths: [String]) -> [String] {
        commandIconBase + accentPaths
    }

    public static func commandCategoryAccent(_ category: CommandCategory) -> [String] {
        ["design.commands.categories.\(category.rawValue)"]
    }

    public static let commandSetting = ["design.commands.setting"]
    public static let commandSystem = ["design.commands.system"]
    public static let commandCalculator = ["design.commands.calculator"]
    public static let commandWeb = ["design.commands.web"]

    // MARK: Argument

    public static let argumentHeader = [
        "design.argument.headerHeight",
        "design.argument.headerHorizontalPadding",
        "design.argument.headerSpacing"
    ]

    public static let argumentTitle = [
        "design.argument.titleStyle",
        "design.palette.primaryText"
    ]

    public static let argumentPrompt = [
        "design.argument.promptStyle",
        "design.argument.promptTopPadding",
        "design.palette.secondaryText"
    ]

    public static let argumentBody = [
        "design.argument.bodyHorizontalPadding",
        "design.argument.bodyTopPadding",
        "design.argument.bodyBottomPadding",
        "design.argument.spacerMinLength"
    ]

    public static let argumentFeedbackInfoIcon = [
        "design.argument.feedback.infoSymbol",
        "design.argument.feedback.infoStyle",
        "design.palette.tertiaryText"
    ]

    public static let argumentFeedbackInfoText = [
        "design.argument.feedback.infoTextStyle",
        "design.palette.tertiaryText"
    ]

    public static let argumentFeedbackInfoLayout = [
        "design.argument.feedback.infoSpacing",
        "design.argument.feedback.infoVerticalPadding",
        "design.palette.tertiaryText"
    ]

    public static let argumentFeedbackValidSymbol = "design.argument.feedback.validSymbol"
    public static let argumentFeedbackValidColor = "design.argument.feedback.validColor"
    public static let argumentFeedbackInvalidSymbol = "design.argument.feedback.invalidSymbol"
    public static let argumentFeedbackInvalidColor = "design.argument.feedback.invalidColor"

    public static func argumentFeedbackCardIcon(
        symbolPath: String,
        tintColorPath: String
    ) -> [String] {
        [
            "design.argument.feedback.cardIconStyle",
            symbolPath,
            tintColorPath
        ]
    }

    public static let argumentFeedbackCardText = [
        "design.argument.feedback.cardTextStyle",
        "design.argument.feedback.textColor"
    ]

    public static let argumentFeedbackCardTrailing = [
        "design.argument.feedback.cardTrailingStyle",
        "design.argument.feedback.trailingColor"
    ]

    public static func argumentFeedbackCardLayout(tintColorPath: String) -> [String] {
        [
            "design.argument.feedback.cardSpacing",
            "design.argument.feedback.cardTrailingSpacing",
            "design.argument.feedback.cardHorizontalPadding",
            "design.argument.feedback.cardVerticalPadding",
            "design.argument.feedback.cardCornerRadius",
            "design.argument.feedback.cardFillOpacity",
            "design.argument.feedback.cardStrokeOpacity",
            "design.argument.feedback.cardStrokeWidth",
            tintColorPath
        ]
    }

    // MARK: Onboarding

    public static let onboardingTitle = [
        "design.onboarding.titleStyle",
        "design.onboarding.titleTopPadding",
        "design.palette.primaryText"
    ]

    public static let onboardingMessage = [
        "design.onboarding.messageStyle",
        "design.onboarding.messageColor",
        "design.onboarding.messageTopPadding",
        "design.onboarding.messageLineSpacing",
        "design.onboarding.messageMaxWidth"
    ]

    public static let onboardingButtons = [
        "design.onboarding.buttonsTopPadding",
        "design.onboarding.buttonSpacing"
    ]

    public static let onboardingFootnoteLayout = [
        "design.onboarding.footnoteTopPadding",
        "design.onboarding.footnoteSpacing",
        "design.onboarding.footnoteMaxWidth"
    ]

    public static let onboardingContent = ["design.onboarding.horizontalPadding"]

    public static let onboardingIcon = [
        "design.onboarding.iconSize",
        "design.onboarding.iconCornerRadius",
        "design.onboarding.iconSymbol",
        "design.onboarding.iconSymbolStyle",
        "design.onboarding.iconGradient",
        "design.onboarding.iconBorder",
        "design.onboarding.iconShadow",
        "design.icons.symbolColor"
    ]

    public static let onboardingPrimaryButton = [
        "design.onboarding.buttonStyle",
        "design.onboarding.buttonShape",
        "design.onboarding.buttonCornerRadius",
        "design.onboarding.buttonHorizontalPadding",
        "design.onboarding.buttonVerticalPadding",
        "design.onboarding.primaryButtonTextColor",
        "design.onboarding.primaryGradient",
        "design.onboarding.primaryBorder",
        "design.onboarding.primaryShadow"
    ]

    public static let onboardingSecondaryButton = [
        "design.onboarding.buttonStyle",
        "design.onboarding.buttonShape",
        "design.onboarding.buttonCornerRadius",
        "design.onboarding.buttonHorizontalPadding",
        "design.onboarding.buttonVerticalPadding",
        "design.onboarding.secondaryButtonTextColor",
        "design.onboarding.secondaryButtonFill",
        "design.onboarding.secondaryBorder"
    ]

    public static let onboardingFootnoteIcon = [
        "design.onboarding.footnoteSymbol",
        "design.onboarding.footnoteIconStyle",
        "design.onboarding.footnoteIconColor"
    ]

    public static let onboardingFootnoteText = [
        "design.onboarding.footnoteTextStyle",
        "design.onboarding.footnoteTextColor"
    ]

    // MARK: Shared chrome

    public static let divider = [
        "design.palette.hairline",
        "design.palette.hairlineThickness"
    ]

    public static let footerWarningIcon = [
        "design.footer.warning.iconSymbol",
        "design.footer.warning.iconStyle",
        "design.palette.warning"
    ]

    public static let footerWarningText = [
        "design.footer.warning.textStyle",
        "design.palette.warning"
    ]

    public static let footerWarningLayout = ["design.footer.warning.spacing"]

    public static let footerLayout = [
        "design.footer.height",
        "design.footer.horizontalPadding",
        "design.footer.spacing",
        "design.footer.minimumSpacer"
    ]

    public static let footerBadgeKey = [
        "design.footer.badge.keyHorizontalPadding",
        "design.footer.badge.keyVerticalPadding",
        "design.footer.badge.keyCornerRadius",
        "design.footer.badge.keyStyle",
        "design.palette.hintKey",
        "design.palette.hintKeyFill"
    ]

    public static let footerBadgeText = [
        "design.footer.badge.textStyle",
        "design.palette.hintText"
    ]

    public static let footerBadgeLayout = ["design.footer.badge.spacing"]

    // MARK: Validation

    /// Every target path group rendered by `LauncherPanelView`, keyed by a descriptive target ID.
    public static var allTargetPathGroups: [String: [String]] {
        var groups: [String: [String]] = [
            "panel": panel,
            "search-icon": searchIcon,
            "search-input": searchInput,
            "search-header": searchHeader,
            "search-results-list": resultsList,
            "search-section": sectionHeader,
            "search-empty-icon": emptyIcon,
            "search-empty-title": emptyTitle,
            "search-empty-hint": emptyHint,
            "search-empty-layout": emptyLayout,
            "search-row-title": rowTitle,
            "search-row-subtitle": rowSubtitle,
            "search-row-meta": rowMeta,
            "search-row": rowLayout,
            "argument-input": argumentInput,
            "argument-header": argumentHeader,
            "argument-title": argumentTitle,
            "argument-prompt": argumentPrompt,
            "argument-body": argumentBody,
            "argument-feedback-info-icon": argumentFeedbackInfoIcon,
            "argument-feedback-info-text": argumentFeedbackInfoText,
            "argument-feedback-info": argumentFeedbackInfoLayout,
            "argument-feedback-card-icon": argumentFeedbackCardIcon(
                symbolPath: argumentFeedbackValidSymbol,
                tintColorPath: argumentFeedbackValidColor
            ),
            "argument-feedback-card-icon-invalid": argumentFeedbackCardIcon(
                symbolPath: argumentFeedbackInvalidSymbol,
                tintColorPath: argumentFeedbackInvalidColor
            ),
            "argument-feedback-card-text": argumentFeedbackCardText,
            "argument-feedback-card-trailing": argumentFeedbackCardTrailing,
            "argument-feedback-card": argumentFeedbackCardLayout(
                tintColorPath: argumentFeedbackValidColor
            ),
            "argument-feedback-card-invalid": argumentFeedbackCardLayout(
                tintColorPath: argumentFeedbackInvalidColor
            ),
            "onboarding-title": onboardingTitle,
            "onboarding-message": onboardingMessage,
            "onboarding-buttons": onboardingButtons,
            "onboarding-footnote-layout": onboardingFootnoteLayout,
            "onboarding-content": onboardingContent,
            "onboarding-icon": onboardingIcon,
            "onboarding-primary-button": onboardingPrimaryButton,
            "onboarding-secondary-button": onboardingSecondaryButton,
            "onboarding-footnote-icon": onboardingFootnoteIcon,
            "onboarding-footnote-text": onboardingFootnoteText,
            "divider": divider,
            "footer-warning-icon": footerWarningIcon,
            "footer-warning-text": footerWarningText,
            "footer-warning": footerWarningLayout,
            "footer-layout": footerLayout,
            "footer-badge-key": footerBadgeKey,
            "footer-badge-text": footerBadgeText,
            "footer-badge": footerBadgeLayout,
            "command-setting": commandSetting,
            "command-system": commandSystem,
            "command-calculator": commandCalculator,
            "command-web": commandWeb,
            "command-icon-setting": commandIcon(accentPaths: commandSetting),
            "command-icon-system": commandIcon(accentPaths: commandSystem),
            "command-icon-calculator": commandIcon(accentPaths: commandCalculator),
            "command-icon-web": commandIcon(accentPaths: commandWeb)
        ]
        for category in CommandCategory.allCases {
            let accent = commandCategoryAccent(category)
            groups["command-category-\(category.rawValue)"] = accent
            groups["command-icon-\(category.rawValue)"] = commandIcon(accentPaths: accent)
        }
        return groups
    }

    /// Every distinct path referenced by the launcher inspection targets.
    public static var allReferencedPaths: [String] {
        var seen = Set<String>()
        var paths: [String] = []
        for group in allTargetPathGroups.values {
            for path in group where seen.insert(path).inserted {
                paths.append(path)
            }
        }
        return paths.sorted()
    }
}

private struct LauncherDesignInspectionModifier: ViewModifier {
    let id: String
    let title: String
    let paths: [String]
    @Environment(\.launcherDesignInspectionEnabled) private var isEnabled

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content.background(
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: LauncherDesignInspectionPreferenceKey.self,
                        value: [
                            LauncherDesignInspectionTarget(
                                id: id,
                                title: title,
                                paths: paths,
                                frame: proxy.frame(in: .named(LauncherDesignInspectionCoordinateSpace.name))
                            )
                        ]
                    )
                }
            )
        } else {
            content
        }
    }
}

extension View {
    func launcherDesignInspection(id: String, title: String, paths: [String]) -> some View {
        modifier(LauncherDesignInspectionModifier(id: id, title: title, paths: paths))
    }
}
