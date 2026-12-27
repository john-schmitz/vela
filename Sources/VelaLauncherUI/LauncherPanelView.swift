import AppKit
import SwiftUI
import VelaCore

@MainActor
public enum Symbols {
    private static var cache: [String: String] = [:]

    public static func resolve(_ preferred: String, fallback: String) -> String {
        let key = "\(preferred)\u{0}\(fallback)"
        if let cached = cache[key] { return cached }
        let resolved = NSImage(systemSymbolName: preferred, accessibilityDescription: nil) != nil
            ? preferred
            : fallback
        cache[key] = resolved
        return resolved
    }
}

public struct VisualEffectView: NSViewRepresentable {
    public var material: NSVisualEffectView.Material
    public var blending: NSVisualEffectView.BlendingMode
    public var state: NSVisualEffectView.State

    public init(
        material: NSVisualEffectView.Material,
        blending: NSVisualEffectView.BlendingMode = .behindWindow,
        state: NSVisualEffectView.State = .active
    ) {
        self.material = material
        self.blending = blending
        self.state = state
    }

    public func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = state
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    public func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blending
        view.state = state
    }
}

// MARK: - Launcher root

private struct LauncherAutoFocusInputKey: EnvironmentKey {
    static let defaultValue = true
}

public extension EnvironmentValues {
    var launcherAutoFocusInput: Bool {
        get { self[LauncherAutoFocusInputKey.self] }
        set { self[LauncherAutoFocusInputKey.self] = newValue }
    }
}

public struct LauncherPanelView: View {
    let view: LauncherView
    let warningCount: Int
    let design: LauncherDesign
    let send: (VelaEvent) -> Void
    let recheck: () -> Void

    public init(
        view: LauncherView,
        warningCount: Int,
        design: LauncherDesign,
        send: @escaping (VelaEvent) -> Void,
        recheck: @escaping () -> Void
    ) {
        self.view = view
        self.warningCount = warningCount
        self.design = design
        self.send = send
        self.recheck = recheck
    }

    public var body: some View {
        content
            .frame(width: design.panel.width, height: design.panel.height)
            .background(
                RoundedRectangle(cornerRadius: design.panel.cornerRadius, style: .continuous)
                    .fill(design.panel.fill.swiftUIColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: design.panel.cornerRadius, style: .continuous)
                    .strokeBorder(design.panel.border.color.swiftUIColor, lineWidth: design.panel.border.width)
            )
            .clipShape(RoundedRectangle(cornerRadius: design.panel.cornerRadius, style: .continuous))
            .environment(\.launcherDesign, design)
            .coordinateSpace(name: LauncherDesignInspectionCoordinateSpace.name)
            .launcherDesignInspection(id: "panel", title: "Launcher Panel", paths: ["design.panel"])
    }

    @ViewBuilder
    private var content: some View {
        switch view.content {
        case .search(let search):
            SearchLayout(search: search, warningCount: warningCount, send: send)
        case .argument(let argument):
            ArgumentLayout(argument: argument, warningCount: warningCount, send: send)
        case .onboarding(let onboarding):
            OnboardingLayout(
                onboarding: onboarding,
                warningCount: warningCount,
                send: send,
                recheck: recheck
            )
        }
    }
}

private struct SearchLayout: View {
    let search: SearchView
    let warningCount: Int
    let send: (VelaEvent) -> Void
    @Environment(\.launcherDesign) private var design

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: design.search.spacing) {
                Image(systemName: Symbols.resolve(design.search.iconSymbol, fallback: LauncherDesign.default.search.iconSymbol))
                    .font(design.search.iconStyle.swiftUIFont)
                    .foregroundStyle(design.palette.searchIcon.swiftUIColor)
                    .launcherDesignInspection(
                        id: "search-icon",
                        title: "Search Icon",
                        paths: ["design.search.iconSymbol", "design.search.iconStyle", "design.palette.searchIcon"]
                    )
                CommandTextField(
                    text: search.query,
                    placeholder: search.placeholder,
                    onChange: { send(.queryChanged($0)) }
                )
                .frame(maxWidth: .infinity)
                .frame(height: design.input.height)
                .launcherDesignInspection(
                    id: "search-input",
                    title: "Search Input",
                    paths: [
                        "design.input",
                        "design.palette.inputText",
                        "design.palette.inputPlaceholder",
                        "design.palette.inputCaret",
                        "design.palette.inputSelectionFill",
                        "design.palette.inputSelectionText"
                    ]
                )
            }
            .padding(.horizontal, design.search.horizontalPadding)
            .frame(height: design.search.headerHeight)
            .launcherDesignInspection(
                id: "search-header",
                title: "Search Header",
                paths: [
                    "design.search.headerHeight",
                    "design.search.horizontalPadding",
                    "design.search.spacing"
                ]
            )
            .id("search")
            Hairline(inspectionID: "search-header-divider")
            SearchResultsList(search: search, send: send)
            HintFooter(hints: search.hints, warningCount: warningCount)
        }
    }
}

private struct SearchResultsList: View {
    let search: SearchView
    let send: (VelaEvent) -> Void
    @State private var pendingHoverID: ResultID?
    @Environment(\.launcherDesign) private var design

    var body: some View {
        if let message = search.emptyMessage {
            emptyState(message)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(search.sections.enumerated()), id: \.offset) { index, section in
                            if let title = section.title {
                                sectionHeader(title, index: index)
                            }
                            ForEach(section.rows, id: \.id) { row in
                                SearchRowView(
                                    row: row,
                                    isSelected: row.id == search.selected,
                                    onPointerMove: { handlePointerMove(row) },
                                    onTap: { handleTap(row) }
                                )
                                .id(row.id)
                            }
                        }
                    }
                    .padding(.horizontal, design.results.list.horizontalPadding)
                    .padding(.top, design.results.list.topPadding)
                    .padding(.bottom, design.results.list.bottomPadding)
                }
                .launcherDesignInspection(
                    id: "search-results-list",
                    title: "Results List",
                    paths: ["design.results.list"]
                )
                .onAppear {
                    scroll(proxy, to: search.selected, animated: false)
                }
                .onChange(of: scrollKey) { _, newValue in
                    if pendingHoverID == newValue.selected {
                        pendingHoverID = nil
                        return
                    }
                    pendingHoverID = nil
                    scroll(proxy, to: newValue.selected, animated: true)
                }
            }
        }
    }

    private struct ScrollKey: Equatable {
        let selected: ResultID?
        let index: Int?
    }

    private var scrollKey: ScrollKey {
        let rows = search.sections.flatMap(\.rows)
        let index = search.selected.flatMap { selected in
            rows.firstIndex(where: { $0.id == selected })
        }
        return ScrollKey(selected: search.selected, index: index)
    }

    private func sectionHeader(_ title: String, index: Int) -> some View {
        let header = design.results.sectionHeader
        return Text(title.uppercased())
            .font(header.style.swiftUIFont)
            .kerning(header.tracking)
            .foregroundStyle(design.palette.tertiaryText.swiftUIColor)
            .padding(.leading, header.leadingPadding)
            .padding(.top, index == 0 ? header.firstTopPadding : header.topPadding)
            .padding(.bottom, header.bottomPadding)
            .launcherDesignInspection(
                id: "search-section-\(index)",
                title: "Section Header: \(title)",
                paths: ["design.results.sectionHeader", "design.palette.tertiaryText"]
            )
    }

    private func emptyState(_ message: String) -> some View {
        let empty = design.results.empty
        return VStack(spacing: empty.spacing) {
            Image(systemName: Symbols.resolve(empty.iconSymbol, fallback: LauncherDesign.default.results.empty.iconSymbol))
                .font(empty.iconStyle.swiftUIFont)
                .foregroundStyle(design.palette.emptyIcon.swiftUIColor)
                .launcherDesignInspection(
                    id: "search-empty-icon",
                    title: "Empty Results Icon",
                    paths: [
                        "design.results.empty.iconSymbol",
                        "design.results.empty.iconStyle",
                        "design.palette.emptyIcon"
                    ]
                )
            Text(message)
                .font(empty.titleStyle.swiftUIFont)
                .foregroundStyle(design.palette.emptyTitle.swiftUIColor)
                .multilineTextAlignment(.center)
                .launcherDesignInspection(
                    id: "search-empty-title",
                    title: "Empty Results Title",
                    paths: ["design.results.empty.titleStyle", "design.palette.emptyTitle"]
                )
            if let hint = search.emptyHint {
                Text(hint)
                    .font(empty.hintStyle.swiftUIFont)
                    .foregroundStyle(design.palette.tertiaryText.swiftUIColor)
                    .launcherDesignInspection(
                        id: "search-empty-hint",
                        title: "Empty Results Hint",
                        paths: ["design.results.empty.hintStyle", "design.palette.tertiaryText"]
                    )
            }
        }
        .padding(.horizontal, empty.horizontalPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .launcherDesignInspection(
            id: "search-empty-layout",
            title: "Empty Results Layout",
            paths: ["design.results.empty.spacing", "design.results.empty.horizontalPadding"]
        )
    }

    private func handlePointerMove(_ row: SearchRow) {
        guard row.id != search.selected else { return }
        pendingHoverID = row.id
        send(.highlight(row.id))
    }

    private func handleTap(_ row: SearchRow) {
        send(.highlight(row.id))
        send(.submit)
    }

    private func scroll(_ proxy: ScrollViewProxy, to id: ResultID?, animated: Bool) {
        guard let id else { return }
        if animated {
            withAnimation(.easeOut(duration: 0.12)) {
                proxy.scrollTo(id, anchor: nil)
            }
        } else {
            proxy.scrollTo(id, anchor: nil)
        }
    }
}

private struct SearchRowView: View {
    let row: SearchRow
    let isSelected: Bool
    let onPointerMove: () -> Void
    let onTap: () -> Void
    @Environment(\.launcherDesign) private var design

    private var inspectionID: String {
        "search-row-\(String(reflecting: row.id))"
    }

    var body: some View {
        let rowDesign = design.results.row
        HStack(spacing: rowDesign.spacing) {
            icon
            VStack(alignment: .leading, spacing: rowDesign.textSpacing) {
                Text(row.title)
                    .font(rowDesign.titleStyle.swiftUIFont)
                    .foregroundStyle((isSelected ? design.palette.rowTitleSelected : design.palette.rowTitle).swiftUIColor)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .launcherDesignInspection(
                        id: "\(inspectionID)-title",
                        title: "Result Title: \(row.title)",
                        paths: [
                            "design.results.row.titleStyle",
                            "design.palette.rowTitle",
                            "design.palette.rowTitleSelected"
                        ]
                    )
                if let subtitle = row.subtitle {
                    Text(subtitle)
                        .font(rowDesign.subtitleStyle.swiftUIFont)
                        .foregroundStyle((isSelected ? design.palette.rowSubtitleSelected : design.palette.rowSubtitle).swiftUIColor)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .launcherDesignInspection(
                            id: "\(inspectionID)-subtitle",
                            title: "Result Subtitle: \(subtitle)",
                            paths: [
                                "design.results.row.subtitleStyle",
                                "design.palette.rowSubtitle",
                                "design.palette.rowSubtitleSelected"
                            ]
                        )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.categoryTitle)
                .font(rowDesign.metaStyle.swiftUIFont)
                .foregroundStyle((isSelected ? design.palette.rowMetaSelected : design.palette.rowMeta).swiftUIColor)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .launcherDesignInspection(
                    id: "\(inspectionID)-meta",
                    title: "Result Meta: \(row.categoryTitle)",
                    paths: [
                        "design.results.row.metaStyle",
                        "design.palette.rowMeta",
                        "design.palette.rowMetaSelected"
                    ]
                )
        }
        .padding(.horizontal, rowDesign.horizontalPadding)
        .frame(height: rowDesign.height)
        .background(
            RoundedRectangle(cornerRadius: rowDesign.cornerRadius, style: .continuous)
                .fill(isSelected ? design.palette.selectionFill.swiftUIColor : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: rowDesign.cornerRadius, style: .continuous)
                .strokeBorder(
                    isSelected ? design.palette.selectionStroke.swiftUIColor : Color.clear,
                    lineWidth: rowDesign.selectionStrokeWidth
                )
        )
        .launcherDesignInspection(
            id: inspectionID,
            title: "Result Row: \(row.title)",
            paths: [
                "design.results.row.height",
                "design.results.row.cornerRadius",
                "design.results.row.horizontalPadding",
                "design.results.row.spacing",
                "design.results.row.textSpacing",
                "design.results.row.selectionStrokeWidth",
                "design.palette.selectionFill",
                "design.palette.selectionStroke"
            ]
        )
        .contentShape(RoundedRectangle(cornerRadius: rowDesign.cornerRadius, style: .continuous))
        .background(PointerMotionObserver(onMove: onPointerMove))
        .onTapGesture(perform: onTap)
    }

    @ViewBuilder
    private var icon: some View {
        switch row.kind {
        case .command(let commandID, let category):
            CommandIcon(
                accent: design.commands.accent(for: commandID, category: category),
                fallback: LauncherDesign.default.commands.accent(for: commandID, category: category),
                size: design.icons.size,
                inspectionID: "\(inspectionID)-icon",
                inspectionTitle: "Command Icon: \(row.title)",
                accentPaths: ["design.commands.categories.\(category.rawValue)"]
            )
        case .application(let item):
            FileIcon(path: item.path, size: design.icons.size)
        case .setting:
            CommandIcon(
                accent: design.commands.setting,
                fallback: LauncherDesign.default.commands.setting,
                size: design.icons.size,
                inspectionID: "\(inspectionID)-icon",
                inspectionTitle: "Command Icon: \(row.title)",
                accentPaths: ["design.commands.setting"]
            )
        case .systemAction(let action):
            CommandIcon(
                accent: design.commands.accent(for: action),
                fallback: LauncherDesign.default.commands.accent(for: action),
                size: design.icons.size,
                inspectionID: "\(inspectionID)-icon",
                inspectionTitle: "Command Icon: \(row.title)",
                accentPaths: ["design.commands.system"]
            )
        case .file(let item):
            FileIcon(path: item.path, size: design.icons.size)
        case .fileSearch:
            FileIcon(path: FileManager.default.homeDirectoryForCurrentUser.path, size: design.icons.size)
        case .calculator:
            CommandIcon(
                accent: design.commands.calculator,
                fallback: LauncherDesign.default.commands.calculator,
                size: design.icons.size,
                inspectionID: "\(inspectionID)-icon",
                inspectionTitle: "Command Icon: \(row.title)",
                accentPaths: ["design.commands.calculator"]
            )
        case .webSearch:
            CommandIcon(
                accent: design.commands.web,
                fallback: LauncherDesign.default.commands.web,
                size: design.icons.size,
                inspectionID: "\(inspectionID)-icon",
                inspectionTitle: "Command Icon: \(row.title)",
                accentPaths: ["design.commands.web"]
            )
        }
    }
}

private enum FileIconCache {
    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 256
        return cache
    }()

    static func icon(for path: String) -> NSImage {
        let key = path as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        let icon = NSWorkspace.shared.icon(forFile: path)
        cache.setObject(icon, forKey: key)
        return icon
    }
}

private struct FileIcon: View {
    let path: String
    var size: CGFloat = 30

    var body: some View {
        Image(nsImage: FileIconCache.icon(for: path))
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }
}

struct CommandIcon: View {
    let accent: CommandAccentDesign
    let fallback: CommandAccentDesign
    let size: CGFloat
    var inspectionID: String?
    var inspectionTitle: String
    var accentPaths: [String]
    @Environment(\.launcherDesign) private var design

    init(
        accent: CommandAccentDesign,
        fallback: CommandAccentDesign,
        size: CGFloat,
        inspectionID: String? = nil,
        inspectionTitle: String = "Command Icon",
        accentPaths: [String] = []
    ) {
        self.accent = accent
        self.fallback = fallback
        self.size = size
        self.inspectionID = inspectionID
        self.inspectionTitle = inspectionTitle
        self.accentPaths = accentPaths
    }

    @ViewBuilder
    var body: some View {
        if let inspectionID {
            icon.launcherDesignInspection(
                id: inspectionID,
                title: inspectionTitle,
                paths: ["design.icons"] + accentPaths
            )
        } else {
            icon
        }
    }

    private var icon: some View {
        let radius = size * design.icons.cornerRadiusRatio
        let color = accent.color.swiftUIColor
        return ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            color.opacity(design.icons.gradientStartOpacity),
                            color.opacity(design.icons.gradientEndOpacity)
                        ],
                        startPoint: design.icons.gradientFrom.unitPoint,
                        endPoint: design.icons.gradientTo.unitPoint
                    )
                )
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(design.icons.borderColor.swiftUIColor, lineWidth: design.icons.borderWidth)
            Image(systemName: Symbols.resolve(accent.symbol, fallback: fallback.symbol))
                .font(design.icons.symbolWeight.swiftUIFont(size: size * design.icons.symbolScale))
                .foregroundStyle(design.icons.symbolColor.swiftUIColor)
        }
        .frame(width: size, height: size)
        .shadow(
            color: design.icons.shadow.color.swiftUIColor,
            radius: design.icons.shadow.radius,
            x: 0,
            y: design.icons.shadow.offsetY
        )
    }
}

// MARK: - Argument

private struct ArgumentLayout: View {
    let argument: ArgumentView
    let warningCount: Int
    let send: (VelaEvent) -> Void
    @Environment(\.launcherDesign) private var design

    var body: some View {
        let accent = design.commands.accent(for: argument.command, category: nil)
        let fallback = LauncherDesign.default.commands.accent(for: argument.command, category: nil)
        VStack(spacing: 0) {
            HStack(spacing: design.argument.headerSpacing) {
                CommandIcon(
                    accent: accent,
                    fallback: fallback,
                    size: design.icons.size,
                    inspectionID: "argument-icon",
                    inspectionTitle: "Command Icon: \(argument.title)",
                    accentPaths: ["design.commands.categories.window"]
                )
                CommandTextField(
                    text: argument.text,
                    placeholder: argument.placeholder,
                    onChange: { send(.argumentChanged($0)) }
                )
                .frame(maxWidth: .infinity)
                .frame(height: design.input.height)
                .launcherDesignInspection(
                    id: "argument-input",
                    title: "Argument Input",
                    paths: [
                        "design.input",
                        "design.palette.inputText",
                        "design.palette.inputPlaceholder",
                        "design.palette.inputCaret",
                        "design.palette.inputSelectionFill",
                        "design.palette.inputSelectionText"
                    ]
                )
            }
            .padding(.horizontal, design.argument.headerHorizontalPadding)
            .frame(height: design.argument.headerHeight)
            .launcherDesignInspection(
                id: "argument-header",
                title: "Argument Header",
                paths: [
                    "design.argument.headerHeight",
                    "design.argument.headerHorizontalPadding",
                    "design.argument.headerSpacing"
                ]
            )
            .id("argument-\(argument.command.rawValue)")
            Hairline(inspectionID: "argument-header-divider")
            VStack(alignment: .leading, spacing: 0) {
                Text(argument.title)
                    .font(design.argument.titleStyle.swiftUIFont)
                    .foregroundStyle(design.palette.primaryText.swiftUIColor)
                    .launcherDesignInspection(
                        id: "argument-title",
                        title: "Argument Title",
                        paths: ["design.argument.titleStyle", "design.palette.primaryText"]
                    )
                Text(argument.prompt)
                    .font(design.argument.promptStyle.swiftUIFont)
                    .foregroundStyle(design.palette.secondaryText.swiftUIColor)
                    .padding(.top, design.argument.promptTopPadding)
                    .launcherDesignInspection(
                        id: "argument-prompt",
                        title: "Argument Prompt",
                        paths: [
                            "design.argument.promptStyle",
                            "design.argument.promptTopPadding",
                            "design.palette.secondaryText"
                        ]
                    )
                Spacer(minLength: design.argument.spacerMinLength)
                ArgumentFeedbackView(
                    feedback: argument.feedback,
                    validCaption: caption(for: argument.command)
                )
            }
            .padding(.horizontal, design.argument.bodyHorizontalPadding)
            .padding(.top, design.argument.bodyTopPadding)
            .padding(.bottom, design.argument.bodyBottomPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .launcherDesignInspection(
                id: "argument-body",
                title: "Argument Body",
                paths: [
                    "design.argument.bodyHorizontalPadding",
                    "design.argument.bodyTopPadding",
                    "design.argument.bodyBottomPadding",
                    "design.argument.spacerMinLength"
                ]
            )
            HintFooter(hints: argument.hints, warningCount: warningCount)
        }
    }

    private func caption(for command: CommandID) -> String? {
        switch command {
        case .resizeWindow: return "Width × Height"
        case .moveWindow: return "X, Y"
        default: return nil
        }
    }
}

private struct ArgumentFeedbackView: View {
    let feedback: ArgumentFeedback
    let validCaption: String?
    @Environment(\.launcherDesign) private var design

    var body: some View {
        let feedbackDesign = design.argument.feedback
        let defaultFeedback = LauncherDesign.default.argument.feedback
        switch feedback {
        case .empty:
            HStack(spacing: feedbackDesign.infoSpacing) {
                Image(systemName: Symbols.resolve(feedbackDesign.infoSymbol, fallback: defaultFeedback.infoSymbol))
                    .font(feedbackDesign.infoStyle.swiftUIFont)
                    .launcherDesignInspection(
                        id: "argument-feedback-info-icon",
                        title: "Argument Feedback Info Icon",
                        paths: [
                            "design.argument.feedback.infoSymbol",
                            "design.argument.feedback.infoStyle",
                            "design.palette.tertiaryText"
                        ]
                    )
                Text("Type a value, then press Return.")
                    .font(feedbackDesign.infoTextStyle.swiftUIFont)
                    .launcherDesignInspection(
                        id: "argument-feedback-info-text",
                        title: "Argument Feedback Info Text",
                        paths: ["design.argument.feedback.infoTextStyle", "design.palette.tertiaryText"]
                    )
            }
            .foregroundStyle(design.palette.tertiaryText.swiftUIColor)
            .padding(.vertical, feedbackDesign.infoVerticalPadding)
            .launcherDesignInspection(
                id: "argument-feedback-info",
                title: "Argument Feedback Info",
                paths: [
                    "design.argument.feedback.infoSpacing",
                    "design.argument.feedback.infoVerticalPadding",
                    "design.palette.tertiaryText"
                ]
            )
        case .valid(let preview):
            card(
                icon: Symbols.resolve(feedbackDesign.validSymbol, fallback: defaultFeedback.validSymbol),
                text: preview,
                trailing: validCaption,
                tint: feedbackDesign.validColor.swiftUIColor,
                tintColorPath: "design.argument.feedback.validColor",
                symbolPath: "design.argument.feedback.validSymbol"
            )
        case .invalid(let message):
            card(
                icon: Symbols.resolve(feedbackDesign.invalidSymbol, fallback: defaultFeedback.invalidSymbol),
                text: message,
                trailing: nil,
                tint: feedbackDesign.invalidColor.swiftUIColor,
                tintColorPath: "design.argument.feedback.invalidColor",
                symbolPath: "design.argument.feedback.invalidSymbol"
            )
        }
    }

    private func card(
        icon: String,
        text: String,
        trailing: String?,
        tint: Color,
        tintColorPath: String,
        symbolPath: String
    ) -> some View {
        let feedbackDesign = design.argument.feedback
        return HStack(alignment: .firstTextBaseline, spacing: feedbackDesign.cardSpacing) {
            Image(systemName: icon)
                .font(feedbackDesign.cardIconStyle.swiftUIFont)
                .foregroundStyle(tint)
                .launcherDesignInspection(
                    id: "argument-feedback-card-icon",
                    title: "Argument Feedback Card Icon",
                    paths: ["design.argument.feedback.cardIconStyle", symbolPath, tintColorPath]
                )
            Text(text)
                .font(feedbackDesign.cardTextStyle.swiftUIFont)
                .foregroundStyle(feedbackDesign.textColor.swiftUIColor)
                .fixedSize(horizontal: false, vertical: true)
                .launcherDesignInspection(
                    id: "argument-feedback-card-text",
                    title: "Argument Feedback Card Text",
                    paths: ["design.argument.feedback.cardTextStyle", "design.argument.feedback.textColor"]
                )
            Spacer(minLength: feedbackDesign.cardTrailingSpacing)
            if let trailing {
                Text(trailing)
                    .font(feedbackDesign.cardTrailingStyle.swiftUIFont)
                    .foregroundStyle(feedbackDesign.trailingColor.swiftUIColor)
                    .launcherDesignInspection(
                        id: "argument-feedback-card-trailing",
                        title: "Argument Feedback Card Trailing Text",
                        paths: [
                            "design.argument.feedback.cardTrailingStyle",
                            "design.argument.feedback.trailingColor"
                        ]
                    )
            }
        }
        .padding(.horizontal, feedbackDesign.cardHorizontalPadding)
        .padding(.vertical, feedbackDesign.cardVerticalPadding)
        .background(
            RoundedRectangle(cornerRadius: feedbackDesign.cardCornerRadius, style: .continuous)
                .fill(tint.opacity(feedbackDesign.cardFillOpacity))
        )
        .overlay(
            RoundedRectangle(cornerRadius: feedbackDesign.cardCornerRadius, style: .continuous)
                .strokeBorder(tint.opacity(feedbackDesign.cardStrokeOpacity), lineWidth: feedbackDesign.cardStrokeWidth)
        )
        .launcherDesignInspection(
            id: "argument-feedback-card",
            title: "Argument Feedback Card",
            paths: [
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
        )
    }
}

// MARK: - Onboarding

private struct OnboardingLayout: View {
    let onboarding: OnboardingView
    let warningCount: Int
    let send: (VelaEvent) -> Void
    let recheck: () -> Void
    @Environment(\.launcherDesign) private var design

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                iconTile
                Text(onboarding.title)
                    .font(design.onboarding.titleStyle.swiftUIFont)
                    .foregroundStyle(design.palette.primaryText.swiftUIColor)
                    .padding(.top, design.onboarding.titleTopPadding)
                    .launcherDesignInspection(
                        id: "onboarding-title",
                        title: "Onboarding Title",
                        paths: [
                            "design.onboarding.titleStyle",
                            "design.onboarding.titleTopPadding",
                            "design.palette.primaryText"
                        ]
                    )
                Text(onboarding.message)
                    .font(design.onboarding.messageStyle.swiftUIFont)
                    .foregroundStyle(design.onboarding.messageColor.swiftUIColor)
                    .multilineTextAlignment(.center)
                    .lineSpacing(design.onboarding.messageLineSpacing)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: design.onboarding.messageMaxWidth)
                    .padding(.top, design.onboarding.messageTopPadding)
                    .launcherDesignInspection(
                        id: "onboarding-message",
                        title: "Onboarding Message",
                        paths: [
                            "design.onboarding.messageStyle",
                            "design.onboarding.messageColor",
                            "design.onboarding.messageTopPadding",
                            "design.onboarding.messageLineSpacing",
                            "design.onboarding.messageMaxWidth"
                        ]
                    )
                buttons
                    .padding(.top, design.onboarding.buttonsTopPadding)
                    .launcherDesignInspection(
                        id: "onboarding-buttons",
                        title: "Onboarding Buttons Layout",
                        paths: ["design.onboarding.buttonsTopPadding", "design.onboarding.buttonSpacing"]
                    )
                if let footnote = onboarding.footnote {
                    footnoteView(footnote)
                        .padding(.top, design.onboarding.footnoteTopPadding)
                        .launcherDesignInspection(
                            id: "onboarding-footnote-layout",
                            title: "Onboarding Footnote Layout",
                            paths: [
                                "design.onboarding.footnoteTopPadding",
                                "design.onboarding.footnoteSpacing",
                                "design.onboarding.footnoteMaxWidth"
                            ]
                        )
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, design.onboarding.horizontalPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .launcherDesignInspection(
                id: "onboarding-content",
                title: "Onboarding Content",
                paths: ["design.onboarding.horizontalPadding"]
            )
            HintFooter(hints: onboarding.hints, warningCount: warningCount)
        }
    }

    private var iconTile: some View {
        let onboardingDesign = design.onboarding
        return ZStack {
            RoundedRectangle(cornerRadius: onboardingDesign.iconCornerRadius, style: .continuous)
                .fill(onboardingDesign.iconGradient.linearGradient)
            RoundedRectangle(cornerRadius: onboardingDesign.iconCornerRadius, style: .continuous)
                .strokeBorder(onboardingDesign.iconBorder.color.swiftUIColor, lineWidth: onboardingDesign.iconBorder.width)
            Image(systemName: Symbols.resolve(onboardingDesign.iconSymbol, fallback: LauncherDesign.default.onboarding.iconSymbol))
                .font(onboardingDesign.iconSymbolStyle.swiftUIFont)
                .foregroundStyle(design.icons.symbolColor.swiftUIColor)
        }
        .frame(width: onboardingDesign.iconSize, height: onboardingDesign.iconSize)
        .shadow(
            color: onboardingDesign.iconShadow.color.swiftUIColor,
            radius: onboardingDesign.iconShadow.radius,
            x: 0,
            y: onboardingDesign.iconShadow.offsetY
        )
        .launcherDesignInspection(
            id: "onboarding-icon-tile",
            title: "Onboarding Icon Tile",
            paths: [
                "design.onboarding.iconSize",
                "design.onboarding.iconCornerRadius",
                "design.onboarding.iconSymbol",
                "design.onboarding.iconSymbolStyle",
                "design.onboarding.iconGradient",
                "design.onboarding.iconBorder",
                "design.onboarding.iconShadow",
                "design.icons.symbolColor"
            ]
        )
    }

    @ViewBuilder
    private func buttonFill<S: ShapeStyle>(_ fill: S) -> some View {
        switch design.onboarding.buttonShape {
        case .capsule:
            Capsule().fill(fill)
        case .rounded:
            RoundedRectangle(cornerRadius: design.onboarding.buttonCornerRadius, style: .continuous)
                .fill(fill)
        }
    }

    @ViewBuilder
    private func buttonStroke(_ color: Color, lineWidth: CGFloat) -> some View {
        switch design.onboarding.buttonShape {
        case .capsule:
            Capsule().strokeBorder(color, lineWidth: lineWidth)
        case .rounded:
            RoundedRectangle(cornerRadius: design.onboarding.buttonCornerRadius, style: .continuous)
                .strokeBorder(color, lineWidth: lineWidth)
        }
    }

    private var buttons: some View {
        let onboardingDesign = design.onboarding
        return HStack(spacing: onboardingDesign.buttonSpacing) {
            Button(action: { send(.submit) }) {
                Text(onboarding.primaryButton)
                    .font(onboardingDesign.buttonStyle.swiftUIFont)
                    .foregroundStyle(onboardingDesign.primaryButtonTextColor.swiftUIColor)
                    .padding(.horizontal, onboardingDesign.buttonHorizontalPadding)
                    .padding(.vertical, onboardingDesign.buttonVerticalPadding)
                    .background(buttonFill(onboardingDesign.primaryGradient.linearGradient))
                    .overlay(
                        buttonStroke(
                            onboardingDesign.primaryBorder.color.swiftUIColor,
                            lineWidth: onboardingDesign.primaryBorder.width
                        )
                    )
                    .shadow(
                        color: onboardingDesign.primaryShadow.color.swiftUIColor,
                        radius: onboardingDesign.primaryShadow.radius,
                        x: 0,
                        y: onboardingDesign.primaryShadow.offsetY
                    )
                    .launcherDesignInspection(
                        id: "onboarding-primary-button",
                        title: "Primary Onboarding Button",
                        paths: [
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
                    )
            }
            .buttonStyle(.plain)

            Button(action: recheck) {
                Text(onboarding.recheckButton)
                    .font(onboardingDesign.buttonStyle.swiftUIFont)
                    .foregroundStyle(onboardingDesign.secondaryButtonTextColor.swiftUIColor)
                    .padding(.horizontal, onboardingDesign.buttonHorizontalPadding)
                    .padding(.vertical, onboardingDesign.buttonVerticalPadding)
                    .background(buttonFill(onboardingDesign.secondaryButtonFill.swiftUIColor))
                    .overlay(
                        buttonStroke(
                            onboardingDesign.secondaryBorder.color.swiftUIColor,
                            lineWidth: onboardingDesign.secondaryBorder.width
                        )
                    )
                    .launcherDesignInspection(
                        id: "onboarding-secondary-button",
                        title: "Secondary Onboarding Button",
                        paths: [
                            "design.onboarding.buttonStyle",
                            "design.onboarding.buttonShape",
                            "design.onboarding.buttonCornerRadius",
                            "design.onboarding.buttonHorizontalPadding",
                            "design.onboarding.buttonVerticalPadding",
                            "design.onboarding.secondaryButtonTextColor",
                            "design.onboarding.secondaryButtonFill",
                            "design.onboarding.secondaryBorder"
                        ]
                    )
            }
            .buttonStyle(.plain)
        }
    }

    private func footnoteView(_ footnote: String) -> some View {
        let onboardingDesign = design.onboarding
        return HStack(alignment: .firstTextBaseline, spacing: onboardingDesign.footnoteSpacing) {
            Image(systemName: Symbols.resolve(onboardingDesign.footnoteSymbol, fallback: LauncherDesign.default.onboarding.footnoteSymbol))
                .font(onboardingDesign.footnoteIconStyle.swiftUIFont)
                .foregroundStyle(onboardingDesign.footnoteIconColor.swiftUIColor)
                .launcherDesignInspection(
                    id: "onboarding-footnote-icon",
                    title: "Onboarding Footnote Icon",
                    paths: [
                        "design.onboarding.footnoteSymbol",
                        "design.onboarding.footnoteIconStyle",
                        "design.onboarding.footnoteIconColor"
                    ]
                )
            Text(footnote)
                .font(onboardingDesign.footnoteTextStyle.swiftUIFont)
                .foregroundStyle(onboardingDesign.footnoteTextColor.swiftUIColor)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .launcherDesignInspection(
                    id: "onboarding-footnote-text",
                    title: "Onboarding Footnote Text",
                    paths: ["design.onboarding.footnoteTextStyle", "design.onboarding.footnoteTextColor"]
                )
        }
        .frame(maxWidth: onboardingDesign.footnoteMaxWidth, alignment: .leading)
    }
}

// MARK: - Shared chrome

private struct Hairline: View {
    let inspectionID: String
    @Environment(\.launcherDesign) private var design

    var body: some View {
        Rectangle()
            .fill(design.palette.hairline.swiftUIColor)
            .frame(height: design.palette.hairlineThickness)
            .launcherDesignInspection(
                id: inspectionID,
                title: "Divider",
                paths: ["design.palette.hairline", "design.palette.hairlineThickness"]
            )
    }
}

private struct HintFooter: View {
    let hints: [String]
    let warningCount: Int
    @Environment(\.launcherDesign) private var design

    var body: some View {
        VStack(spacing: 0) {
            Hairline(inspectionID: "footer-divider")
            HStack(spacing: design.footer.spacing) {
                ForEach(Array(hints.enumerated()), id: \.offset) { index, hint in
                    HintBadge(hint: hint, inspectionID: "footer-badge-\(index)")
                }
                Spacer(minLength: design.footer.minimumSpacer)
                if warningCount > 0 {
                    HStack(spacing: design.footer.warning.spacing) {
                        Image(systemName: Symbols.resolve(design.footer.warning.iconSymbol, fallback: LauncherDesign.default.footer.warning.iconSymbol))
                            .font(design.footer.warning.iconStyle.swiftUIFont)
                            .launcherDesignInspection(
                                id: "footer-warning-icon",
                                title: "Configuration Warning Icon",
                                paths: [
                                    "design.footer.warning.iconSymbol",
                                    "design.footer.warning.iconStyle",
                                    "design.palette.warning"
                                ]
                            )
                        Text("\(warningCount) config warning\(warningCount == 1 ? "" : "s")")
                            .font(design.footer.warning.textStyle.swiftUIFont)
                            .launcherDesignInspection(
                                id: "footer-warning-text",
                                title: "Configuration Warning Text",
                                paths: ["design.footer.warning.textStyle", "design.palette.warning"]
                            )
                    }
                    .foregroundStyle(design.palette.warning.swiftUIColor)
                    .launcherDesignInspection(
                        id: "footer-warning",
                        title: "Configuration Warning Layout",
                        paths: ["design.footer.warning.spacing"]
                    )
                }
            }
            .padding(.horizontal, design.footer.horizontalPadding)
            .frame(height: design.footer.height)
            .launcherDesignInspection(
                id: "footer-layout",
                title: "Hint Footer Layout",
                paths: [
                    "design.footer.height",
                    "design.footer.horizontalPadding",
                    "design.footer.spacing",
                    "design.footer.minimumSpacer"
                ]
            )
        }
    }
}

private struct HintBadge: View {
    let hint: String
    let inspectionID: String
    @Environment(\.launcherDesign) private var design

    var body: some View {
        let parts = hint.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true).map(String.init)
        let badge = design.footer.badge
        return HStack(spacing: badge.spacing) {
            Text(parts.first ?? hint)
                .font(badge.keyStyle.swiftUIFont)
                .foregroundStyle(design.palette.hintKey.swiftUIColor)
                .padding(.horizontal, badge.keyHorizontalPadding)
                .padding(.vertical, badge.keyVerticalPadding)
                .background(
                    RoundedRectangle(cornerRadius: badge.keyCornerRadius, style: .continuous)
                        .fill(design.palette.hintKeyFill.swiftUIColor)
                )
                .launcherDesignInspection(
                    id: "\(inspectionID)-key",
                    title: "Hint Badge Key: \(parts.first ?? hint)",
                    paths: [
                        "design.footer.badge.keyHorizontalPadding",
                        "design.footer.badge.keyVerticalPadding",
                        "design.footer.badge.keyCornerRadius",
                        "design.footer.badge.keyStyle",
                        "design.palette.hintKey",
                        "design.palette.hintKeyFill"
                    ]
                )
            if parts.count > 1 {
                Text(parts[1])
                    .font(badge.textStyle.swiftUIFont)
                    .foregroundStyle(design.palette.hintText.swiftUIColor)
                    .launcherDesignInspection(
                        id: "\(inspectionID)-text",
                        title: "Hint Badge Text: \(parts[1])",
                        paths: ["design.footer.badge.textStyle", "design.palette.hintText"]
                    )
            }
        }
        .launcherDesignInspection(
            id: inspectionID,
            title: "Hint Badge",
            paths: ["design.footer.badge.spacing"]
        )
    }
}

// MARK: - AppKit-backed text field

struct CommandTextField: NSViewRepresentable {
    let text: String
    let placeholder: String
    let onChange: (String) -> Void
    @Environment(\.launcherDesign) private var design
    @Environment(\.launcherAutoFocusInput) private var autoFocusInput

    func makeCoordinator() -> Coordinator {
        Coordinator(onChange: onChange)
    }

    func makeNSView(context: Context) -> CommandTextFieldView {
        let field = CommandTextFieldView()
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.backgroundColor = .clear
        field.isEditable = true
        field.isSelectable = true
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.lineBreakMode = .byTruncatingTail
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.cell?.truncatesLastVisibleLine = true
        field.apply(CommandTextFieldStyle(design), placeholder: placeholder)
        field.alignment = .left
        field.stringValue = text
        field.delegate = context.coordinator
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        if autoFocusInput {
            DispatchQueue.main.async { [weak field] in
                guard let field, let window = field.window else { return }
                Self.focus(field, in: window)
            }
        }
        return field
    }

    func updateNSView(_ field: CommandTextFieldView, context: Context) {
        context.coordinator.onChange = onChange
        if field.stringValue != text {
            field.stringValue = text
        }
        let style = CommandTextFieldStyle(design)
        if field.style != style || field.placeholderText != placeholder {
            field.apply(style, placeholder: placeholder)
        }
    }

    private static func focus(_ field: NSTextField, in window: NSWindow) {
        guard window.firstResponder !== field, window.firstResponder !== field.currentEditor() else { return }
        window.makeFirstResponder(field)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var onChange: (String) -> Void

        init(onChange: @escaping (String) -> Void) {
            self.onChange = onChange
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            onChange(field.stringValue)
        }
    }
}

final class CommandTextFieldView: NSTextField {
    private(set) var style: CommandTextFieldStyle?
    private(set) var placeholderText = ""

    func apply(_ style: CommandTextFieldStyle, placeholder: String) {
        self.style = style
        placeholderText = placeholder
        font = style.font
        textColor = style.textColor
        placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [
                .font: style.font,
                .foregroundColor: style.placeholderColor
            ]
        )
        if let editor = currentEditor() as? NSTextView {
            Self.applyEditor(style, to: editor)
        }
    }

    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        if let editor = currentEditor() as? NSTextView, let style {
            Self.applyEditor(style, to: editor)
        }
        return true
    }

    private static func applyEditor(_ style: CommandTextFieldStyle, to editor: NSTextView) {
        editor.insertionPointColor = style.caretColor
        editor.selectedTextAttributes = [
            .backgroundColor: style.selectionFill,
            .foregroundColor: style.selectionText
        ]
    }
}
