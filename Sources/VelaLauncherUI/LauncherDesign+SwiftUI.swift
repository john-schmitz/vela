import AppKit
import SwiftUI
import VelaCore

private struct LauncherDesignKey: EnvironmentKey {
    static let defaultValue = LauncherDesign.default
}

extension EnvironmentValues {
    var launcherDesign: LauncherDesign {
        get { self[LauncherDesignKey.self] }
        set { self[LauncherDesignKey.self] = newValue }
    }
}

extension DesignColor {
    public var swiftUIColor: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    public var nsColor: NSColor {
        NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }
}

extension DesignWeight {
    var swiftUIWeight: Font.Weight {
        switch self {
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        }
    }

    var nsFontWeight: NSFont.Weight {
        switch self {
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        }
    }

    func swiftUIFont(size: CGFloat) -> Font {
        .system(size: size, weight: swiftUIWeight)
    }

    func nsFont(size: CGFloat) -> NSFont {
        .systemFont(ofSize: size, weight: nsFontWeight)
    }
}

extension DesignTextStyle {
    var swiftUIFont: Font {
        weight.swiftUIFont(size: size)
    }

    var nsFont: NSFont {
        weight.nsFont(size: size)
    }
}

extension DesignPoint {
    var unitPoint: UnitPoint {
        UnitPoint(x: x, y: y)
    }
}

extension DesignGradient {
    var linearGradient: LinearGradient {
        LinearGradient(
            colors: [start.swiftUIColor, end.swiftUIColor],
            startPoint: from.unitPoint,
            endPoint: to.unitPoint
        )
    }
}

extension PanelMaterial {
    public var nsMaterial: NSVisualEffectView.Material? {
        switch self {
        case .hud: return .hudWindow
        case .sidebar: return .sidebar
        case .popover: return .popover
        case .menu: return .menu
        case .header: return .headerView
        case .underWindow: return .underWindowBackground
        case .content: return .contentBackground
        case .window: return .windowBackground
        case .none: return nil
        }
    }
}

struct CommandTextFieldStyle: Equatable {
    let font: NSFont
    let textColor: NSColor
    let placeholderColor: NSColor
    let caretColor: NSColor
    let selectionFill: NSColor
    let selectionText: NSColor

    init(_ design: LauncherDesign) {
        font = design.input.style.nsFont
        textColor = design.palette.inputText.nsColor
        placeholderColor = design.palette.inputPlaceholder.nsColor
        caretColor = design.palette.inputCaret.nsColor
        selectionFill = design.palette.inputSelectionFill.nsColor
        selectionText = design.palette.inputSelectionText.nsColor
    }
}
