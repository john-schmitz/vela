import AppKit
import SwiftUI
import VelaCore

enum PanelTheme {
    static let size = CGSize(width: 680, height: 420)
    static let cornerRadius: CGFloat = 18
    static let primaryText = Color.white.opacity(0.96)
    static let secondaryText = Color.white.opacity(0.58)
    static let tertiaryText = Color.white.opacity(0.40)
    static let hairline = Color.white.opacity(0.08)
    static let selectionFill = Color.white.opacity(0.14)
    static let selectionStroke = Color.white.opacity(0.12)
}

@MainActor
enum Symbols {
    private static var cache: [String: String] = [:]

    static func resolve(_ preferred: String, fallback: String) -> String {
        if let cached = cache[preferred] { return cached }
        let resolved = NSImage(systemSymbolName: preferred, accessibilityDescription: nil) != nil
            ? preferred
            : fallback
        cache[preferred] = resolved
        return resolved
    }
}

struct CommandStyle {
    let symbol: String
    let color: Color

    @MainActor
    static func style(for command: CommandID, category: CommandCategory?) -> CommandStyle {
        switch command {
        case .resizeWindow:
            return CommandStyle(
                symbol: Symbols.resolve("arrow.up.left.and.arrow.down.right", fallback: "rectangle"),
                color: Color(red: 0.30, green: 0.60, blue: 1.0)
            )
        case .moveWindow:
            return CommandStyle(
                symbol: Symbols.resolve("arrow.up.and.down.and.arrow.left.and.right", fallback: "arrow.up.arrow.down"),
                color: Color(red: 0.30, green: 0.60, blue: 1.0)
            )
        case .moveUp:
            return edgeStyle("arrow.up.to.line", fallback: "arrow.up")
        case .moveDown:
            return edgeStyle("arrow.down.to.line", fallback: "arrow.down")
        case .moveLeft:
            return edgeStyle("arrow.left.to.line", fallback: "arrow.left")
        case .moveRight:
            return edgeStyle("arrow.right.to.line", fallback: "arrow.right")
        default:
            return categoryStyle(category ?? .window)
        }
    }

    @MainActor
    private static func edgeStyle(_ symbol: String, fallback: String) -> CommandStyle {
        CommandStyle(
            symbol: Symbols.resolve(symbol, fallback: fallback),
            color: Color(red: 0.20, green: 0.72, blue: 0.78)
        )
    }

    @MainActor
    static var calculator: CommandStyle {
        CommandStyle(
            symbol: Symbols.resolve("plus.forwardslash.minus", fallback: Symbols.resolve("function", fallback: "plusminus")),
            color: Color(red: 0.13, green: 0.68, blue: 0.62)
        )
    }

    @MainActor
    static var web: CommandStyle {
        CommandStyle(
            symbol: Symbols.resolve("globe", fallback: "network"),
            color: Color(red: 0.26, green: 0.55, blue: 0.98)
        )
    }

    @MainActor
    static var setting: CommandStyle {
        CommandStyle(
            symbol: Symbols.resolve("gearshape.fill", fallback: "gear"),
            color: Color(red: 0.48, green: 0.56, blue: 0.68)
        )
    }

    @MainActor
    private static func categoryStyle(_ category: CommandCategory) -> CommandStyle {
        switch category {
        case .window:
            return CommandStyle(
                symbol: Symbols.resolve("macwindow", fallback: "rectangle"),
                color: Color(red: 0.30, green: 0.62, blue: 1.0)
            )
        case .halves:
            return CommandStyle(
                symbol: Symbols.resolve("rectangle.split.2x1", fallback: "rectangle"),
                color: Color(red: 0.45, green: 0.50, blue: 0.98)
            )
        case .edges:
            return edgeStyle("arrow.up.to.line", fallback: "arrow.up")
        case .thirds:
            return CommandStyle(
                symbol: Symbols.resolve("rectangle.split.3x1", fallback: "rectangle.split.2x1"),
                color: Color(red: 0.25, green: 0.74, blue: 0.52)
            )
        case .fourths:
            return CommandStyle(
                symbol: Symbols.resolve("square.split.2x1", fallback: "rectangle.split.2x1"),
                color: Color(red: 0.96, green: 0.60, blue: 0.24)
            )
        case .quarters:
            return CommandStyle(
                symbol: Symbols.resolve("square.grid.2x2", fallback: "square.grid.2x2"),
                color: Color(red: 0.94, green: 0.42, blue: 0.60)
            )
        case .sixths:
            return CommandStyle(
                symbol: Symbols.resolve("square.grid.3x2", fallback: "square.grid.2x2"),
                color: Color(red: 0.64, green: 0.46, blue: 0.95)
            )
        case .displays:
            return CommandStyle(
                symbol: Symbols.resolve("display", fallback: "desktopcomputer"),
                color: Color(red: 0.20, green: 0.66, blue: 0.94)
            )
        case .windows:
            return CommandStyle(
                symbol: Symbols.resolve("macwindow.on.rectangle", fallback: "rectangle.on.rectangle"),
                color: Color(red: 0.95, green: 0.70, blue: 0.25)
            )
        case .spaces:
            return CommandStyle(
                symbol: Symbols.resolve("square.stack.3d.up", fallback: "square.stack"),
                color: Color(red: 0.52, green: 0.48, blue: 0.96)
            )
        case .custom:
            return CommandStyle(
                symbol: Symbols.resolve("wand.and.stars", fallback: "star"),
                color: Color(red: 0.96, green: 0.76, blue: 0.30)
            )
        }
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
    let send: (VelaEvent) -> Void
    let recheck: () -> Void

    var body: some View {
        content
            .frame(width: PanelTheme.size.width, height: PanelTheme.size.height)
            .background(
                RoundedRectangle(cornerRadius: PanelTheme.cornerRadius, style: .continuous)
                    .fill(Color.black.opacity(0.18))
            )
            .overlay(
                RoundedRectangle(cornerRadius: PanelTheme.cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: PanelTheme.cornerRadius, style: .continuous))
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

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: Symbols.resolve("magnifyingglass", fallback: "magnifyingglass"))
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.55))
                CommandTextField(
                    text: search.query,
                    placeholder: "Search apps, files, and commands",
                    fontSize: 22,
                    onChange: { send(.queryChanged($0)) }
                )
                .frame(maxWidth: .infinity)
                .frame(height: 30)
            }
            .padding(.horizontal, 22)
            .frame(height: 62)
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
                                    onHover: { hovering in handleHover(hovering, row: row) },
                                    onTap: { handleTap(row) }
                                )
                                .id(row.id)
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
                    .padding(.bottom, 8)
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
        Text(title.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .kerning(0.9)
            .foregroundStyle(PanelTheme.tertiaryText)
            .padding(.leading, 12)
            .padding(.top, isFirst ? 4 : 12)
            .padding(.bottom, 5)
    }

    private func emptyState(_ message: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: Symbols.resolve("magnifyingglass", fallback: "magnifyingglass"))
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.26))
            Text(message)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.78))
                .multilineTextAlignment(.center)
            Text("Try \"safari\", \"left\", or \"2+2\".")
                .font(.system(size: 12.5))
                .foregroundStyle(PanelTheme.tertiaryText)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func handleHover(_ hovering: Bool, row: SearchRow) {
        guard hovering, row.id != search.selected else { return }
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
    let onHover: (Bool) -> Void
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 1) {
                Text(row.title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.white.opacity(isSelected ? 0.98 : 0.86))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if let subtitle = row.subtitle {
                    Text(subtitle)
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(Color.white.opacity(isSelected ? 0.62 : 0.46))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(row.categoryTitle)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(isSelected ? 0.68 : 0.40))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .frame(height: 50)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isSelected ? PanelTheme.selectionFill : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isSelected ? PanelTheme.selectionStroke : Color.clear, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .onHover(perform: onHover)
        .onTapGesture(perform: onTap)
    }

    @ViewBuilder
    private var icon: some View {
        switch row.kind {
        case .command(let commandID, let category):
            CommandIcon(style: CommandStyle.style(for: commandID, category: category), size: 30)
        case .application(let item):
            FileIcon(path: item.path)
        case .setting:
            CommandIcon(style: CommandStyle.setting, size: 30)
        case .file(let item):
            FileIcon(path: item.path)
        case .calculator:
            CommandIcon(style: CommandStyle.calculator, size: 30)
        case .webSearch:
            CommandIcon(style: CommandStyle.web, size: 30)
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
    let style: CommandStyle
    var size: CGFloat = 30

    var body: some View {
        let radius = size * 0.27
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [style.color.opacity(0.98), style.color.opacity(0.70)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75)
            Image(systemName: style.symbol)
                .font(.system(size: size * 0.47, weight: .semibold))
                .foregroundStyle(Color.white)
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.22), radius: 2, y: 1)
    }
}

// MARK: - Argument

private struct ArgumentLayout: View {
    let argument: ArgumentView
    let warningCount: Int
    let send: (VelaEvent) -> Void

    var body: some View {
        let style = CommandStyle.style(for: argument.command, category: nil)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                CommandIcon(style: style, size: 30)
                CommandTextField(
                    text: argument.text,
                    placeholder: argument.placeholder,
                    fontSize: 22,
                    onChange: { send(.argumentChanged($0)) }
                )
                .frame(maxWidth: .infinity)
                .frame(height: 30)
            }
            .padding(.horizontal, 22)
            .frame(height: 62)
            .id("argument-\(argument.command.rawValue)")
            Hairline()
            VStack(alignment: .leading, spacing: 0) {
                Text(argument.title)
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(PanelTheme.primaryText)
                Text(argument.prompt)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(PanelTheme.secondaryText)
                    .padding(.top, 6)
                Spacer(minLength: 16)
                ArgumentFeedbackView(
                    feedback: argument.feedback,
                    validCaption: caption(for: argument.command)
                )
            }
            .padding(.horizontal, 26)
            .padding(.top, 22)
            .padding(.bottom, 20)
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

    var body: some View {
        switch feedback {
        case .empty:
            HStack(spacing: 8) {
                Image(systemName: Symbols.resolve("info.circle", fallback: "info.circle"))
                    .font(.system(size: 13, weight: .medium))
                Text("Type a value, then press Return.")
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(PanelTheme.tertiaryText)
            .padding(.vertical, 4)
        case .valid(let preview):
            card(
                icon: Symbols.resolve("checkmark.circle.fill", fallback: "checkmark.circle"),
                text: preview,
                trailing: validCaption,
                tint: Color(red: 0.34, green: 0.84, blue: 0.56)
            )
        case .invalid(let message):
            card(
                icon: Symbols.resolve("exclamationmark.triangle.fill", fallback: "exclamationmark.triangle"),
                text: message,
                trailing: nil,
                tint: Color(red: 1.0, green: 0.46, blue: 0.42)
            )
        }
    }

    private func card(icon: String, text: String, trailing: String?, tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.95))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.45))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.13)))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(tint.opacity(0.30), lineWidth: 1)
        )
    }
}

// MARK: - Onboarding

private struct OnboardingLayout: View {
    let onboarding: OnboardingView
    let warningCount: Int
    let send: (VelaEvent) -> Void
    let recheck: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                iconTile
                Text(onboarding.title)
                    .font(.system(size: 25, weight: .bold))
                    .foregroundStyle(PanelTheme.primaryText)
                    .padding(.top, 18)
                Text(onboarding.message)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.64))
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 470)
                    .padding(.top, 8)
                buttons
                    .padding(.top, 22)
                if let footnote = onboarding.footnote {
                    footnoteView(footnote)
                        .padding(.top, 16)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            HintFooter(hints: onboarding.hints, warningCount: warningCount)
        }
    }

    private var iconTile: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.34, green: 0.62, blue: 1.0),
                            Color(red: 0.42, green: 0.42, blue: 0.96)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
            Image(systemName: Symbols.resolve("rectangle.split.2x1", fallback: "macwindow"))
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Color.white)
        }
        .frame(width: 68, height: 68)
        .shadow(color: Color.black.opacity(0.35), radius: 10, y: 4)
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            Button(action: { send(.submit) }) {
                Text(onboarding.primaryButton)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(
                        Capsule().fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.28, green: 0.54, blue: 1.0),
                                    Color(red: 0.34, green: 0.42, blue: 0.96)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    )
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.20), lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.25), radius: 4, y: 2)
            }
            .buttonStyle(.plain)

            Button(action: recheck) {
                Text(onboarding.recheckButton)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.white.opacity(0.12)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
    }

    private func footnoteView(_ footnote: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: Symbols.resolve("info.circle.fill", fallback: "info.circle"))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.orange.opacity(0.92))
            Text(footnote)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.68))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 470, alignment: .leading)
    }
}

// MARK: - Shared chrome

private struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(PanelTheme.hairline)
            .frame(height: 1)
    }
}

private struct HintFooter: View {
    let hints: [String]
    let warningCount: Int

    var body: some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 14) {
                ForEach(hints, id: \.self) { hint in
                    HintBadge(hint: hint)
                }
                Spacer(minLength: 8)
                if warningCount > 0 {
                    HStack(spacing: 5) {
                        Image(systemName: Symbols.resolve("exclamationmark.triangle.fill", fallback: "exclamationmark.triangle"))
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("\(warningCount) config warning\(warningCount == 1 ? "" : "s")")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .foregroundStyle(Color.orange.opacity(0.9))
                }
            }
            .padding(.horizontal, 18)
            .frame(height: 36)
        }
    }
}

private struct HintBadge: View {
    let hint: String

    var body: some View {
        let parts = hint.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true).map(String.init)
        HStack(spacing: 5) {
            Text(parts.first ?? hint)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.76))
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.white.opacity(0.11))
                )
            if parts.count > 1 {
                Text(parts[1])
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.50))
            }
        }
    }
}

// MARK: - AppKit-backed text field

struct CommandTextField: NSViewRepresentable {
    let text: String
    let placeholder: String
    let fontSize: CGFloat
    let onChange: (String) -> Void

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
        field.textColor = .white
        field.font = Self.font(size: fontSize)
        field.alignment = .left
        field.stringValue = text
        field.placeholderAttributedString = Self.placeholder(placeholder, fontSize: fontSize)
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
        let font = Self.font(size: fontSize)
        if field.font != font {
            field.font = font
        }
        let placeholder = Self.placeholder(self.placeholder, fontSize: fontSize)
        if field.placeholderAttributedString != placeholder {
            field.placeholderAttributedString = placeholder
        }
    }

    private static func font(size: CGFloat) -> NSFont {
        NSFont.systemFont(ofSize: size, weight: .medium)
    }

    private static func placeholder(_ text: String, fontSize: CGFloat) -> NSAttributedString {
        NSAttributedString(
            string: text,
            attributes: [
                .font: font(size: fontSize),
                .foregroundColor: NSColor.white.withAlphaComponent(0.30)
            ]
        )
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
    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        if let editor = currentEditor() as? NSTextView {
            editor.insertionPointColor = .white
            editor.selectedTextAttributes = [
                .backgroundColor: NSColor(calibratedRed: 0.30, green: 0.52, blue: 0.98, alpha: 0.55),
                .foregroundColor: NSColor.white
            ]
        }
        return true
    }
}
