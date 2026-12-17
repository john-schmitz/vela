import CoreGraphics
import Foundation

enum LauncherDesignSchema {
    static let root = DesignSchema<LauncherDesign>(
        groups: [
            .group("panel", \.panel, PanelDesign.schema, label: "Panel"),
            .group("palette", \.palette, PaletteDesign.schema, label: "Palette"),
            .group("input", \.input, InputDesign.schema, label: "Input"),
            .group("search", \.search, SearchDesign.schema, label: "Search"),
            .group("results", \.results, ResultsDesign.schema, label: "Results"),
            .group("footer", \.footer, FooterDesign.schema, label: "Footer"),
            .group("argument", \.argument, ArgumentDesign.schema, label: "Argument"),
            .group("onboarding", \.onboarding, OnboardingDesign.schema, label: "Onboarding"),
            .group("icons", \.icons, IconsDesign.schema, label: "Icons"),
            .group("commands", \.commands, CommandStyleDesign.schema, label: "Commands"),
        ]
    )

    static func decode(
        _ raw: Any,
        path: String,
        into warnings: inout [ConfigWarning]
    ) -> LauncherDesign {
        var design = LauncherDesign.default
        decode(raw, into: &design, path: path, warnings: &warnings)
        return design
    }

    static func decode(
        _ raw: Any,
        into design: inout LauncherDesign,
        path: String,
        warnings: inout [ConfigWarning]
    ) {
        root.decode(
            raw,
            into: &design,
            default: LauncherDesign.default,
            path: path,
            label: "Design",
            warnings: &warnings
        )
    }

    static func encodeOverrides(
        _ design: LauncherDesign,
        relativeTo fallback: LauncherDesign = .default
    ) -> JSONValue? {
        root.encodeOverrides(design, relativeTo: fallback)
    }
}

extension DesignTextStyle {
    static let schema = DesignSchema<DesignTextStyle>(
        fields: [
            .number("size", \.size, in: 6...96, label: "Font size"),
            .choice("weight", \.weight, label: "font weight"),
        ]
    )
}

extension DesignPoint {
    static let schema = DesignSchema<DesignPoint>(
        fields: [
            .number("x", \.x, in: -2...2, label: "Gradient X"),
            .number("y", \.y, in: -2...2, label: "Gradient Y"),
        ]
    )
}

extension DesignGradient {
    static let schema = DesignSchema<DesignGradient>(
        fields: [
            .color("start", \.start),
            .color("end", \.end),
        ],
        groups: [
            .group("from", \.from, DesignPoint.schema, label: "Gradient from point"),
            .group("to", \.to, DesignPoint.schema, label: "Gradient to point"),
        ]
    )
}

extension DesignShadow {
    static let schema = DesignSchema<DesignShadow>(
        fields: [
            .color("color", \.color),
            .number("radius", \.radius, in: 0...64, label: "Shadow radius"),
            .number("offsetY", \.offsetY, in: -64...64, label: "Shadow offset Y"),
        ]
    )
}

extension DesignStroke {
    static let schema = DesignSchema<DesignStroke>(
        fields: [
            .color("color", \.color),
            .number("width", \.width, in: 0...8, label: "Border width"),
        ]
    )
}

extension PanelDesign.Placement {
    static let schema = DesignSchema<PanelDesign.Placement>(
        fields: [
            .choice("anchor", \.anchor, label: "anchor"),
            .number("offsetX", \.offsetX, in: -10000...10000, label: "Horizontal offset"),
            .number("topFraction", \.topFraction, in: 0...1, label: "Top fraction"),
        ]
    )
}

extension PanelDesign {
    static let schema = DesignSchema<PanelDesign>(
        fields: [
            .number("width", \.width, in: 320...2400, label: "Width"),
            .number("height", \.height, in: 200...1600, label: "Height"),
            .number("cornerRadius", \.cornerRadius, in: 0...160, label: "Corner radius"),
            .choice("material", \.material, label: "material"),
            .color("fill", \.fill),
            .flag("shadow", \.shadow, label: "Shadow"),
        ],
        groups: [
            .group("border", \.border, DesignStroke.schema, label: "Border"),
            .group("placement", \.placement, PanelDesign.Placement.schema, label: "Placement"),
        ]
    )
}

extension PaletteDesign {
    static let schema = DesignSchema<PaletteDesign>(
        fields: [
            .color("primaryText", \.primaryText),
            .color("secondaryText", \.secondaryText),
            .color("tertiaryText", \.tertiaryText),
            .color("rowTitle", \.rowTitle),
            .color("rowTitleSelected", \.rowTitleSelected),
            .color("rowSubtitle", \.rowSubtitle),
            .color("rowSubtitleSelected", \.rowSubtitleSelected),
            .color("rowMeta", \.rowMeta),
            .color("rowMetaSelected", \.rowMetaSelected),
            .color("selectionFill", \.selectionFill),
            .color("selectionStroke", \.selectionStroke),
            .color("hairline", \.hairline),
            .number("hairlineThickness", \.hairlineThickness, in: 0...8, label: "Hairline thickness"),
            .color("searchIcon", \.searchIcon),
            .color("emptyIcon", \.emptyIcon),
            .color("emptyTitle", \.emptyTitle),
            .color("inputText", \.inputText),
            .color("inputPlaceholder", \.inputPlaceholder),
            .color("inputCaret", \.inputCaret),
            .color("inputSelectionFill", \.inputSelectionFill),
            .color("inputSelectionText", \.inputSelectionText),
            .color("hintKey", \.hintKey),
            .color("hintText", \.hintText),
            .color("hintKeyFill", \.hintKeyFill),
            .color("warning", \.warning),
        ]
    )
}

extension InputDesign {
    static let schema = DesignSchema<InputDesign>(
        fields: [
            .number("height", \.height, in: 16...120, label: "Input height"),
        ],
        groups: [
            .group("style", \.style, DesignTextStyle.schema, label: "Input style"),
        ]
    )
}

extension SearchDesign {
    static let schema = DesignSchema<SearchDesign>(
        fields: [
            .number("headerHeight", \.headerHeight, in: 30...200, label: "Header height"),
            .number("horizontalPadding", \.horizontalPadding, in: 0...400, label: "Horizontal padding"),
            .number("spacing", \.spacing, in: 0...400, label: "Spacing"),
            .symbol("iconSymbol", \.iconSymbol),
        ],
        groups: [
            .group("iconStyle", \.iconStyle, DesignTextStyle.schema, label: "Icon style"),
        ]
    )
}

extension ResultsDesign.List {
    static let schema = DesignSchema<ResultsDesign.List>(
        fields: [
            .number("horizontalPadding", \.horizontalPadding, in: 0...400, label: "Horizontal padding"),
            .number("topPadding", \.topPadding, in: 0...400, label: "Top padding"),
            .number("bottomPadding", \.bottomPadding, in: 0...400, label: "Bottom padding"),
        ]
    )
}

extension ResultsDesign.SectionHeader {
    static let schema = DesignSchema<ResultsDesign.SectionHeader>(
        fields: [
            .number("tracking", \.tracking, in: -5...20, label: "Tracking"),
            .number("leadingPadding", \.leadingPadding, in: 0...400, label: "Leading padding"),
            .number("firstTopPadding", \.firstTopPadding, in: 0...400, label: "First top padding"),
            .number("topPadding", \.topPadding, in: 0...400, label: "Top padding"),
            .number("bottomPadding", \.bottomPadding, in: 0...400, label: "Bottom padding"),
        ],
        groups: [
            .group("style", \.style, DesignTextStyle.schema, label: "Section header style"),
        ]
    )
}

extension ResultsDesign.Row {
    static let schema = DesignSchema<ResultsDesign.Row>(
        fields: [
            .number("height", \.height, in: 24...200, label: "Row height"),
            .number("cornerRadius", \.cornerRadius, in: 0...80, label: "Row corner radius"),
            .number("horizontalPadding", \.horizontalPadding, in: 0...400, label: "Row horizontal padding"),
            .number("spacing", \.spacing, in: 0...400, label: "Row spacing"),
            .number("textSpacing", \.textSpacing, in: 0...400, label: "Row text spacing"),
            .number("selectionStrokeWidth", \.selectionStrokeWidth, in: 0...8, label: "Selection stroke width"),
        ],
        groups: [
            .group("titleStyle", \.titleStyle, DesignTextStyle.schema, label: "Row title style"),
            .group("subtitleStyle", \.subtitleStyle, DesignTextStyle.schema, label: "Row subtitle style"),
            .group("metaStyle", \.metaStyle, DesignTextStyle.schema, label: "Row meta style"),
        ]
    )
}

extension ResultsDesign.Empty {
    static let schema = DesignSchema<ResultsDesign.Empty>(
        fields: [
            .number("spacing", \.spacing, in: 0...400, label: "Empty state spacing"),
            .number("horizontalPadding", \.horizontalPadding, in: 0...400, label: "Empty state horizontal padding"),
            .symbol("iconSymbol", \.iconSymbol),
        ],
        groups: [
            .group("iconStyle", \.iconStyle, DesignTextStyle.schema, label: "Empty icon style"),
            .group("titleStyle", \.titleStyle, DesignTextStyle.schema, label: "Empty title style"),
            .group("hintStyle", \.hintStyle, DesignTextStyle.schema, label: "Empty hint style"),
        ]
    )
}

extension ResultsDesign {
    static let schema = DesignSchema<ResultsDesign>(
        groups: [
            .group("list", \.list, ResultsDesign.List.schema, label: "List"),
            .group("sectionHeader", \.sectionHeader, ResultsDesign.SectionHeader.schema, label: "Section header"),
            .group("row", \.row, ResultsDesign.Row.schema, label: "Row"),
            .group("empty", \.empty, ResultsDesign.Empty.schema, label: "Empty state"),
        ]
    )
}

extension FooterDesign.Badge {
    static let schema = DesignSchema<FooterDesign.Badge>(
        fields: [
            .number("spacing", \.spacing, in: 0...400, label: "Badge spacing"),
            .number("keyHorizontalPadding", \.keyHorizontalPadding, in: 0...40, label: "Key horizontal padding"),
            .number("keyVerticalPadding", \.keyVerticalPadding, in: 0...20, label: "Key vertical padding"),
            .number("keyCornerRadius", \.keyCornerRadius, in: 0...40, label: "Key corner radius"),
        ],
        groups: [
            .group("keyStyle", \.keyStyle, DesignTextStyle.schema, label: "Key style"),
            .group("textStyle", \.textStyle, DesignTextStyle.schema, label: "Badge text style"),
        ]
    )
}

extension FooterDesign.Warning {
    static let schema = DesignSchema<FooterDesign.Warning>(
        fields: [
            .symbol("iconSymbol", \.iconSymbol),
            .number("spacing", \.spacing, in: 0...400, label: "Warning spacing"),
        ],
        groups: [
            .group("iconStyle", \.iconStyle, DesignTextStyle.schema, label: "Warning icon style"),
            .group("textStyle", \.textStyle, DesignTextStyle.schema, label: "Warning text style"),
        ]
    )
}

extension FooterDesign {
    static let schema = DesignSchema<FooterDesign>(
        fields: [
            .number("height", \.height, in: 20...120, label: "Footer height"),
            .number("horizontalPadding", \.horizontalPadding, in: 0...400, label: "Footer horizontal padding"),
            .number("spacing", \.spacing, in: 0...400, label: "Footer spacing"),
            .number("minimumSpacer", \.minimumSpacer, in: 0...400, label: "Minimum spacer"),
        ],
        groups: [
            .group("badge", \.badge, FooterDesign.Badge.schema, label: "Badge"),
            .group("warning", \.warning, FooterDesign.Warning.schema, label: "Warning"),
        ]
    )
}

extension ArgumentDesign.Feedback {
    static let schema = DesignSchema<ArgumentDesign.Feedback>(
        fields: [
            .symbol("infoSymbol", \.infoSymbol),
            .number("infoSpacing", \.infoSpacing, in: 0...400, label: "Info spacing"),
            .number("infoVerticalPadding", \.infoVerticalPadding, in: 0...400, label: "Info vertical padding"),
            .number("cardSpacing", \.cardSpacing, in: 0...400, label: "Card spacing"),
            .number("cardTrailingSpacing", \.cardTrailingSpacing, in: 0...400, label: "Card trailing spacing"),
            .number("cardHorizontalPadding", \.cardHorizontalPadding, in: 0...80, label: "Card horizontal padding"),
            .number("cardVerticalPadding", \.cardVerticalPadding, in: 0...80, label: "Card vertical padding"),
            .number("cardCornerRadius", \.cardCornerRadius, in: 0...80, label: "Card corner radius"),
            .number("cardFillOpacity", \.cardFillOpacity, in: 0...1, label: "Card fill opacity"),
            .number("cardStrokeOpacity", \.cardStrokeOpacity, in: 0...1, label: "Card stroke opacity"),
            .number("cardStrokeWidth", \.cardStrokeWidth, in: 0...8, label: "Card stroke width"),
            .symbol("validSymbol", \.validSymbol),
            .symbol("invalidSymbol", \.invalidSymbol),
            .color("validColor", \.validColor),
            .color("invalidColor", \.invalidColor),
            .color("textColor", \.textColor),
            .color("trailingColor", \.trailingColor),
        ],
        groups: [
            .group("infoStyle", \.infoStyle, DesignTextStyle.schema, label: "Info style"),
            .group("infoTextStyle", \.infoTextStyle, DesignTextStyle.schema, label: "Info text style"),
            .group("cardIconStyle", \.cardIconStyle, DesignTextStyle.schema, label: "Card icon style"),
            .group("cardTextStyle", \.cardTextStyle, DesignTextStyle.schema, label: "Card text style"),
            .group("cardTrailingStyle", \.cardTrailingStyle, DesignTextStyle.schema, label: "Card trailing style"),
        ]
    )
}

extension ArgumentDesign {
    static let schema = DesignSchema<ArgumentDesign>(
        fields: [
            .number("headerHeight", \.headerHeight, in: 30...200, label: "Header height"),
            .number("headerHorizontalPadding", \.headerHorizontalPadding, in: 0...400, label: "Header horizontal padding"),
            .number("headerSpacing", \.headerSpacing, in: 0...400, label: "Header spacing"),
            .number("bodyHorizontalPadding", \.bodyHorizontalPadding, in: 0...400, label: "Body horizontal padding"),
            .number("bodyTopPadding", \.bodyTopPadding, in: 0...400, label: "Body top padding"),
            .number("bodyBottomPadding", \.bodyBottomPadding, in: 0...400, label: "Body bottom padding"),
            .number("promptTopPadding", \.promptTopPadding, in: 0...400, label: "Prompt top padding"),
            .number("spacerMinLength", \.spacerMinLength, in: 0...200, label: "Spacer minimum length"),
        ],
        groups: [
            .group("titleStyle", \.titleStyle, DesignTextStyle.schema, label: "Argument title style"),
            .group("promptStyle", \.promptStyle, DesignTextStyle.schema, label: "Argument prompt style"),
            .group("feedback", \.feedback, ArgumentDesign.Feedback.schema, label: "Feedback"),
        ]
    )
}

extension OnboardingDesign {
    static let schema = DesignSchema<OnboardingDesign>(
        fields: [
            .number("horizontalPadding", \.horizontalPadding, in: 0...200, label: "Horizontal padding"),
            .number("iconSize", \.iconSize, in: 24...200, label: "Icon size"),
            .number("iconCornerRadius", \.iconCornerRadius, in: 0...100, label: "Icon corner radius"),
            .symbol("iconSymbol", \.iconSymbol),
            .number("titleTopPadding", \.titleTopPadding, in: 0...200, label: "Title top padding"),
            .color("messageColor", \.messageColor),
            .number("messageTopPadding", \.messageTopPadding, in: 0...200, label: "Message top padding"),
            .number("messageLineSpacing", \.messageLineSpacing, in: 0...40, label: "Message line spacing"),
            .number("messageMaxWidth", \.messageMaxWidth, in: 100...2000, label: "Message max width"),
            .number("buttonsTopPadding", \.buttonsTopPadding, in: 0...200, label: "Buttons top padding"),
            .number("buttonSpacing", \.buttonSpacing, in: 0...400, label: "Button spacing"),
            .choice("buttonShape", \.buttonShape, label: "button shape"),
            .number("buttonCornerRadius", \.buttonCornerRadius, in: 0...80, label: "Button corner radius"),
            .number("buttonHorizontalPadding", \.buttonHorizontalPadding, in: 0...80, label: "Button horizontal padding"),
            .number("buttonVerticalPadding", \.buttonVerticalPadding, in: 0...80, label: "Button vertical padding"),
            .color("primaryButtonTextColor", \.primaryButtonTextColor),
            .color("secondaryButtonTextColor", \.secondaryButtonTextColor),
            .color("secondaryButtonFill", \.secondaryButtonFill),
            .number("footnoteTopPadding", \.footnoteTopPadding, in: 0...200, label: "Footnote top padding"),
            .number("footnoteSpacing", \.footnoteSpacing, in: 0...40, label: "Footnote spacing"),
            .symbol("footnoteSymbol", \.footnoteSymbol),
            .color("footnoteIconColor", \.footnoteIconColor),
            .color("footnoteTextColor", \.footnoteTextColor),
            .number("footnoteMaxWidth", \.footnoteMaxWidth, in: 100...2000, label: "Footnote max width"),
        ],
        groups: [
            .group("iconSymbolStyle", \.iconSymbolStyle, DesignTextStyle.schema, label: "Icon symbol style"),
            .group("iconGradient", \.iconGradient, DesignGradient.schema, label: "Icon gradient"),
            .group("iconBorder", \.iconBorder, DesignStroke.schema, label: "Icon border"),
            .group("iconShadow", \.iconShadow, DesignShadow.schema, label: "Icon shadow"),
            .group("titleStyle", \.titleStyle, DesignTextStyle.schema, label: "Onboarding title style"),
            .group("messageStyle", \.messageStyle, DesignTextStyle.schema, label: "Message style"),
            .group("buttonStyle", \.buttonStyle, DesignTextStyle.schema, label: "Button style"),
            .group("primaryGradient", \.primaryGradient, DesignGradient.schema, label: "Primary gradient"),
            .group("primaryBorder", \.primaryBorder, DesignStroke.schema, label: "Primary border"),
            .group("primaryShadow", \.primaryShadow, DesignShadow.schema, label: "Primary shadow"),
            .group("secondaryBorder", \.secondaryBorder, DesignStroke.schema, label: "Secondary border"),
            .group("footnoteIconStyle", \.footnoteIconStyle, DesignTextStyle.schema, label: "Footnote icon style"),
            .group("footnoteTextStyle", \.footnoteTextStyle, DesignTextStyle.schema, label: "Footnote text style"),
        ]
    )
}

extension IconsDesign {
    static let schema = DesignSchema<IconsDesign>(
        fields: [
            .number("size", \.size, in: 12...120, label: "Icon size"),
            .number("cornerRadiusRatio", \.cornerRadiusRatio, in: 0...1, label: "Corner radius ratio"),
            .number("gradientStartOpacity", \.gradientStartOpacity, in: 0...1, label: "Gradient start opacity"),
            .number("gradientEndOpacity", \.gradientEndOpacity, in: 0...1, label: "Gradient end opacity"),
            .color("borderColor", \.borderColor),
            .number("borderWidth", \.borderWidth, in: 0...8, label: "Border width"),
            .number("symbolScale", \.symbolScale, in: 0...1, label: "Symbol scale"),
            .choice("symbolWeight", \.symbolWeight, label: "symbol weight"),
            .color("symbolColor", \.symbolColor),
        ],
        groups: [
            .group("gradientFrom", \.gradientFrom, DesignPoint.schema, label: "Gradient from point"),
            .group("gradientTo", \.gradientTo, DesignPoint.schema, label: "Gradient to point"),
            .group("shadow", \.shadow, DesignShadow.schema, label: "Icon shadow"),
        ]
    )
}

extension CommandAccentDesign {
    static let schema = DesignSchema<CommandAccentDesign>(
        fields: [
            .symbol("symbol", \.symbol),
            .color("color", \.color),
        ]
    )
}

extension CommandCategoryAccents {
    static let schema = DesignSchema<CommandCategoryAccents>(
        groups: [
            .group("window", \.window, CommandAccentDesign.schema, label: "Window accent"),
            .group("halves", \.halves, CommandAccentDesign.schema, label: "Halves accent"),
            .group("edges", \.edges, CommandAccentDesign.schema, label: "Edges accent"),
            .group("thirds", \.thirds, CommandAccentDesign.schema, label: "Thirds accent"),
            .group("fourths", \.fourths, CommandAccentDesign.schema, label: "Fourths accent"),
            .group("quarters", \.quarters, CommandAccentDesign.schema, label: "Quarters accent"),
            .group("sixths", \.sixths, CommandAccentDesign.schema, label: "Sixths accent"),
            .group("displays", \.displays, CommandAccentDesign.schema, label: "Displays accent"),
            .group("windows", \.windows, CommandAccentDesign.schema, label: "Windows accent"),
            .group("spaces", \.spaces, CommandAccentDesign.schema, label: "Spaces accent"),
            .group("custom", \.custom, CommandAccentDesign.schema, label: "Custom accent"),
        ]
    )
}

extension CommandStyleDesign {
    static let schema = DesignSchema<CommandStyleDesign>(
        groups: [
            .group("categories", \.categories, CommandCategoryAccents.schema, label: "Categories"),
            .group("calculator", \.calculator, CommandAccentDesign.schema, label: "Calculator accent"),
            .group("web", \.web, CommandAccentDesign.schema, label: "Web accent"),
            .group("setting", \.setting, CommandAccentDesign.schema, label: "Setting accent"),
            .group("system", \.system, CommandAccentDesign.schema, label: "System accent"),
        ],
        maps: [
            .commandOverrides("overrides", \.overrides),
        ]
    )
}
