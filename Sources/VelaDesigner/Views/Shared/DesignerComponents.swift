import AppKit
import SwiftUI
import VelaCore

// MARK: - Shared presentation helpers

struct DesignerWorkspaceHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
            Text(subtitle)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 2)
    }
}

struct DesignerCard<Content: View>: View {
    @ViewBuilder let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.075), lineWidth: 1)
            )
    }
}

struct DesignerEmptyState: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 25, weight: .medium))
                .foregroundStyle(.tertiary)
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            Text(message)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 24)
    }
}

enum DesignerEditValues {
    static func equal(_ lhs: DesignEditValue, _ rhs: DesignEditValue) -> Bool {
        switch (lhs, rhs) {
        case (.number(let lhs), .number(let rhs)): return lhs == rhs
        case (.flag(let lhs), .flag(let rhs)): return lhs == rhs
        case (.choice(let lhs), .choice(let rhs)): return lhs == rhs
        case (.color(let lhs), .color(let rhs)): return lhs == rhs
        case (.symbol(let lhs), .symbol(let rhs)): return lhs == rhs
        default: return false
        }
    }
}

enum DesignerColorConversion {
    static func designColor(from color: Color) -> DesignColor? {
        guard let converted = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        return DesignColor(
            red: converted.redComponent,
            green: converted.greenComponent,
            blue: converted.blueComponent,
            alpha: converted.alphaComponent
        )
    }
}

enum DesignerText {
    static func title(_ raw: String) -> String {
        let last = raw.split(separator: ".").last.map(String.init) ?? raw
        var output = ""
        for character in last {
            if character == "_" || character == "-" {
                if !output.hasSuffix(" ") { output.append(" ") }
            } else if character.isUppercase, let previous = output.last, previous != " ", !previous.isUppercase {
                output.append(" ")
                output.append(character)
            } else {
                output.append(character)
            }
        }
        let words = output.split(separator: " ").map { word -> String in
            guard let first = word.first else { return "" }
            return first.uppercased() + word.dropFirst()
        }
        return words.joined(separator: " ")
    }

    static func humanReadablePath(_ path: String) -> String {
        path.split(separator: ".").map { title(String($0)) }.joined(separator: " ")
    }

    static func number(_ value: Double) -> String {
        guard value.isFinite else { return "" }
        if value == value.rounded(), abs(value) < 1e15 {
            return String(Int64(value))
        }
        return String(value)
    }
}
