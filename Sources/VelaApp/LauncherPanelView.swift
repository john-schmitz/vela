import AppKit
import SwiftUI
import VelaCore

@MainActor
enum Symbols {
    private static var cache: [String: String] = [:]

    static func resolve(_ preferred: String, fallback: String) -> String {
        let key = "\(preferred)\u{0}\(fallback)"
        if let cached = cache[key] { return cached }
        let resolved = NSImage(systemSymbolName: preferred, accessibilityDescription: nil) != nil
            ? preferred
            : fallback
        cache[key] = resolved
        return resolved
    }
}

struct VisualEffectView: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blending: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blending
        view.state = state
        view.appearance = NSAppearance(named: .darkAqua)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.material = material
        view.blendingMode = blending
        view.state = state
    }
}

// MARK: - Launcher root

struct LauncherPanelView: View {
    let view: LauncherView
    let warningCount: Int
    let design: LauncherDesign
    let send: (VelaEvent) -> Void
    let recheck: () -> Void

    var body: some View {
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
                CommandTextField(
                    text: search.query,
                    placeholder: search.placeholder,
                    onChange: { send(.queryChanged($0)) }
                )
                .frame(maxWidth: .infinity)
                .frame(height: design.input.height)
            }
            .padding(.horizontal, design.search.horizontalPadding)
            .frame(height: design.search.headerHeight)
            .id("search")
            Hairline()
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
                                sectionHeader(title, isFirst: index == 0)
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

    private func sectionHeader(_ title: String, isFirst: Bool) -> some View {
        let header = design.results.sectionHeader
        return Text(title.uppercased())
            .font(header.style.swiftUIFont)
            .kerning(header.tracking)
            .foregroundStyle(design.palette.tertiaryText.swiftUIColor)
            .padding(.leading, header.leadingPadding)
            .padding(.top, isFirst ? header.firstTopPadding : header.topPadding)
            .padding(.bottom, header.bottomPadding)
    }

    private func emptyState(_ message: String) -> some View {
        let empty = design.results.empty
        return VStack(spacing: empty.spacing) {
            Image(systemName: Symbols.resolve(empty.iconSymbol, fallback: LauncherDesign.default.results.empty.iconSymbol))
                .font(empty.iconStyle.swiftUIFont)
                .foregroundStyle(design.palette.emptyIcon.swiftUIColor)
            Text(message)
                .font(empty.titleStyle.swiftUIFont)
                .foregroundStyle(design.palette.emptyTitle.swiftUIColor)
                .multilineTextAlignment(.center)
            if let hint = search.emptyHint {
                Text(hint)
                    .font(empty.hintStyle.swiftUIFont)
                    .foregroundStyle(design.palette.tertiaryText.swiftUIColor)
            }
        }
        .padding(.horizontal, empty.horizontalPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                if let subtitle = row.subtitle {
                    Text(subtitle)
                        .font(rowDesign.subtitleStyle.swiftUIFont)
                        .foregroundStyle((isSelected ? design.palette.rowSubtitleSelected : design.palette.rowSubtitle).swiftUIColor)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.categoryTitle)
                .font(rowDesign.metaStyle.swiftUIFont)
                .foregroundStyle((isSelected ? design.palette.rowMetaSelected : design.palette.rowMeta).swiftUIColor)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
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
                size: design.icons.size
            )
        case .application(let item):
            FileIcon(path: item.path, size: design.icons.size)
        case .setting:
            CommandIcon(
                accent: design.commands.setting,
                fallback: LauncherDesign.default.commands.setting,
                size: design.icons.size
            )
        case .systemAction(let action):
            CommandIcon(
                accent: design.commands.accent(for: action),
                fallback: LauncherDesign.default.commands.accent(for: action),
                size: design.icons.size
            )
        case .file(let item):
            FileIcon(path: item.path, size: design.icons.size)
        case .fileSearch:
            FileIcon(path: FileManager.default.homeDirectoryForCurrentUser.path, size: design.icons.size)
        case .calculator:
            CommandIcon(
                accent: design.commands.calculator,
                fallback: LauncherDesign.default.commands.calculator,
                size: design.icons.size
            )
        case .webSearch:
            CommandIcon(
                accent: design.commands.web,
                fallback: LauncherDesign.default.commands.web,
                size: design.icons.size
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
    @Environment(\.launcherDesign) private var design

    var body: some View {
        let radius = size * design.icons.cornerRadiusRatio
        let color = accent.color.swiftUIColor
        ZStack {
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
                CommandIcon(accent: accent, fallback: fallback, size: design.icons.size)
                CommandTextField(
                    text: argument.text,
                    placeholder: argument.placeholder,
                    onChange: { send(.argumentChanged($0)) }
                )
                .frame(maxWidth: .infinity)
                .frame(height: design.input.height)
            }
            .padding(.horizontal, design.argument.headerHorizontalPadding)
            .frame(height: design.argument.headerHeight)
            .id("argument-\(argument.command.rawValue)")
            Hairline()
            VStack(alignment: .leading, spacing: 0) {
                Text(argument.title)
                    .font(design.argument.titleStyle.swiftUIFont)
                    .foregroundStyle(design.palette.primaryText.swiftUIColor)
                Text(argument.prompt)
                    .font(design.argument.promptStyle.swiftUIFont)
                    .foregroundStyle(design.palette.secondaryText.swiftUIColor)
                    .padding(.top, design.argument.promptTopPadding)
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
                Text("Type a value, then press Return.")
                    .font(feedbackDesign.infoTextStyle.swiftUIFont)
            }
            .foregroundStyle(design.palette.tertiaryText.swiftUIColor)
            .padding(.vertical, feedbackDesign.infoVerticalPadding)
        case .valid(let preview):
            card(
                icon: Symbols.resolve(feedbackDesign.validSymbol, fallback: defaultFeedback.validSymbol),
                text: preview,
                trailing: validCaption,
                tint: feedbackDesign.validColor.swiftUIColor
            )
        case .invalid(let message):
            card(
                icon: Symbols.resolve(feedbackDesign.invalidSymbol, fallback: defaultFeedback.invalidSymbol),
                text: message,
                trailing: nil,
                tint: feedbackDesign.invalidColor.swiftUIColor
            )
        }
    }

    private func card(icon: String, text: String, trailing: String?, tint: Color) -> some View {
        let feedbackDesign = design.argument.feedback
        return HStack(alignment: .firstTextBaseline, spacing: feedbackDesign.cardSpacing) {
            Image(systemName: icon)
                .font(feedbackDesign.cardIconStyle.swiftUIFont)
                .foregroundStyle(tint)
            Text(text)
                .font(feedbackDesign.cardTextStyle.swiftUIFont)
                .foregroundStyle(feedbackDesign.textColor.swiftUIColor)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: feedbackDesign.cardTrailingSpacing)
            if let trailing {
                Text(trailing)
                    .font(feedbackDesign.cardTrailingStyle.swiftUIFont)
                    .foregroundStyle(feedbackDesign.trailingColor.swiftUIColor)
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
                Text(onboarding.message)
                    .font(design.onboarding.messageStyle.swiftUIFont)
                    .foregroundStyle(design.onboarding.messageColor.swiftUIColor)
                    .multilineTextAlignment(.center)
                    .lineSpacing(design.onboarding.messageLineSpacing)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: design.onboarding.messageMaxWidth)
                    .padding(.top, design.onboarding.messageTopPadding)
                buttons
                    .padding(.top, design.onboarding.buttonsTopPadding)
                if let footnote = onboarding.footnote {
                    footnoteView(footnote)
                        .padding(.top, design.onboarding.footnoteTopPadding)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, design.onboarding.horizontalPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            Text(footnote)
                .font(onboardingDesign.footnoteTextStyle.swiftUIFont)
                .foregroundStyle(onboardingDesign.footnoteTextColor.swiftUIColor)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: onboardingDesign.footnoteMaxWidth, alignment: .leading)
    }
}

// MARK: - Shared chrome

private struct Hairline: View {
    @Environment(\.launcherDesign) private var design

    var body: some View {
        Rectangle()
            .fill(design.palette.hairline.swiftUIColor)
            .frame(height: design.palette.hairlineThickness)
    }
}

private struct HintFooter: View {
    let hints: [String]
    let warningCount: Int
    @Environment(\.launcherDesign) private var design

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: design.footer.spacing) {
                ForEach(hints, id: \.self) { hint in
                    HintBadge(hint: hint)
                }
                Spacer(minLength: design.footer.minimumSpacer)
                if warningCount > 0 {
                    HStack(spacing: design.footer.warning.spacing) {
                        Image(systemName: Symbols.resolve(design.footer.warning.iconSymbol, fallback: LauncherDesign.default.footer.warning.iconSymbol))
                            .font(design.footer.warning.iconStyle.swiftUIFont)
                        Text("\(warningCount) config warning\(warningCount == 1 ? "" : "s")")
                            .font(design.footer.warning.textStyle.swiftUIFont)
                    }
                    .foregroundStyle(design.palette.warning.swiftUIColor)
                }
            }
            .padding(.horizontal, design.footer.horizontalPadding)
            .frame(height: design.footer.height)
        }
    }
}

private struct HintBadge: View {
    let hint: String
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
            if parts.count > 1 {
                Text(parts[1])
                    .font(badge.textStyle.swiftUIFont)
                    .foregroundStyle(design.palette.hintText.swiftUIColor)
            }
        }
    }
}

// MARK: - AppKit-backed text field

struct CommandTextField: NSViewRepresentable {
    let text: String
    let placeholder: String
    let onChange: (String) -> Void
    @Environment(\.launcherDesign) private var design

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

        DispatchQueue.main.async { [weak field] in
            guard let field, let window = field.window else { return }
            Self.focus(field, in: window)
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
