import AppKit
import Foundation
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

    /// Formats an sRGB color as `#RRGGBB` when opaque, or `#RRGGBBAA` when translucent.
    static func hexString(for color: DesignColor) -> String {
        func channel(_ value: Double) -> Int {
            guard value.isFinite else { return 0 }
            return Int((min(max(value, 0), 1) * 255).rounded())
        }

        func pair(_ value: Int) -> String {
            let hex = String(value, radix: 16, uppercase: true)
            return value < 16 ? "0\(hex)" : hex
        }

        var output = "#\(pair(channel(color.red)))\(pair(channel(color.green)))\(pair(channel(color.blue)))"
        if color.alpha < 0.999 {
            output += pair(channel(color.alpha))
        }
        return output
    }

    /// Parses `#RRGGBB` or `#RRGGBBAA` (case-insensitive, surrounding whitespace allowed).
    static func designColor(fromHex raw: String) -> DesignColor? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("#") else { return nil }
        let digits = Array(trimmed.dropFirst().utf8)
        guard digits.count == 6 || digits.count == 8 else { return nil }
        guard digits.allSatisfy(isHexDigit) else { return nil }

        func byte(at offset: Int) -> Double {
            let high = hexValue(digits[offset])
            let low = hexValue(digits[offset + 1])
            return Double((high << 4) | low) / 255.0
        }

        return DesignColor(
            red: byte(at: 0),
            green: byte(at: 2),
            blue: byte(at: 4),
            alpha: digits.count == 8 ? byte(at: 6) : 1
        )
    }

    private static func isHexDigit(_ byte: UInt8) -> Bool {
        switch byte {
        case 48...57, 65...70, 97...102: return true
        default: return false
        }
    }

    private static func hexValue(_ byte: UInt8) -> UInt8 {
        switch byte {
        case 48...57: return byte - 48
        case 65...70: return byte - 65 + 10
        case 97...102: return byte - 97 + 10
        default: return 0
        }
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
        let normalized = value == 0 ? 0 : value
        if normalized == normalized.rounded(), abs(normalized) < 1e15 {
            return String(Int64(normalized))
        }
        let rounded = (normalized * 1_000_000).rounded() / 1_000_000
        if rounded == rounded.rounded(), abs(rounded) < 1e15 {
            return String(Int64(rounded))
        }
        return String(rounded)
    }

    /// Clamps a slider value to `range` and removes IEEE-754 drift for stepped sliders
    /// (for example `0.30000000000000004` with `step: 0.01` becomes `0.3`).
    static func snap(_ value: Double, step: Double?, in range: ClosedRange<Double>) -> Double {
        guard value.isFinite else { return range.lowerBound }
        let clamped = min(max(value, range.lowerBound), range.upperBound)
        guard let step, step.isFinite, step > 0 else {
            return clamped == 0 ? 0 : clamped
        }
        let stepped = range.lowerBound + ((clamped - range.lowerBound) / step).rounded() * step
        let precision = min(max(decimalPlaces(of: step), 0), 6)
        let factor = pow(10.0, Double(precision))
        let cleaned = (stepped * factor).rounded() / factor
        let bounded = min(max(cleaned, range.lowerBound), range.upperBound)
        return bounded == 0 ? 0 : bounded
    }

    private static func decimalPlaces(of value: Double) -> Int {
        guard value.isFinite, value > 0 else { return 0 }
        var scaled = value
        var places = 0
        while places < 6 && abs(scaled - scaled.rounded()) > 1e-6 {
            scaled *= 10
            places += 1
        }
        return places
    }

    static func unitSuffix(for unit: DesignNumberUnit) -> String? {
        switch unit {
        case .none: return nil
        case .points: return "pt"
        case .fraction: return "×"
        case .opacity: return "α"
        case .tracking: return "pt"
        }
    }

    static func formattedPercent(_ value: Double) -> String {
        guard value.isFinite else { return "" }
        let percent = value * 100
        if percent == percent.rounded() {
            return "\(Int(percent))%"
        }
        return "\(String(format: "%.1f", percent))%"
    }
}
