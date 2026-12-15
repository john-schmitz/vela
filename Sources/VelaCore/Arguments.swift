import CoreGraphics
import Foundation

public enum ArgumentValue: Equatable, Sendable {
    case size(width: CGFloat, height: CGFloat)
    case position(x: CGFloat, y: CGFloat)

    public var rule: FrameRule {
        switch self {
        case .size(let width, let height):
            return .size(width: width, height: height)
        case .position(let x, let y):
            return .position(x: x, y: y)
        }
    }

    public var preview: String {
        switch self {
        case .size(let width, let height):
            return "\(whole(width)) × \(whole(height))"
        case .position(let x, let y):
            return "\(whole(x)), \(whole(y))"
        }
    }

    private func whole(_ value: CGFloat) -> String {
        if value.isFinite, value == value.rounded(.toNearestOrAwayFromZero), abs(value) < 1e15 {
            return String(Int(value))
        }
        return String(Double(value))
    }
}

public struct ArgumentError: Error, Equatable, Sendable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
}

public enum ArgumentParser {
    public static let maximumMagnitude = 100000

    public static func parse(_ text: String, as kind: ArgumentKind) -> Result<ArgumentValue, ArgumentError> {
        switch kind {
        case .size:
            return parseSize(text)
        case .position:
            return parsePosition(text)
        }
    }

    public static func feedback(_ text: String, as kind: ArgumentKind) -> ArgumentFeedback {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .empty }
        switch parse(text, as: kind) {
        case .success(let value):
            return .valid(preview: value.preview)
        case .failure(let error):
            return .invalid(error.message)
        }
    }

    private static let sizeShapeMessage = "Enter width and height, for example 1920x1080."
    private static let sizePositiveMessage = "Width and height must be positive whole numbers."
    private static let sizeLimitMessage = "Width and height must be at most 100000."
    private static let positionShapeMessage = "Enter x and y, for example 100,100."
    private static let positionRangeMessage = "x and y must be between -100000 and 100000."

    private static func parseSize(_ text: String) -> Result<ArgumentValue, ArgumentError> {
        let tokens = split(text, separators: ["x", "X", "×", ","])
        guard tokens.count == 2,
              let widthDigits = asciiDigits(tokens[0]),
              let heightDigits = asciiDigits(tokens[1]) else {
            return .failure(ArgumentError(message: sizeShapeMessage))
        }
        let width = decimalValue(widthDigits, limit: maximumMagnitude)
        let height = decimalValue(heightDigits, limit: maximumMagnitude)
        guard width > 0, height > 0 else {
            return .failure(ArgumentError(message: sizePositiveMessage))
        }
        guard width <= maximumMagnitude, height <= maximumMagnitude else {
            return .failure(ArgumentError(message: sizeLimitMessage))
        }
        return .success(.size(width: CGFloat(width), height: CGFloat(height)))
    }

    private static func parsePosition(_ text: String) -> Result<ArgumentValue, ArgumentError> {
        let tokens = split(text, separators: [","])
        guard tokens.count == 2,
              let xParts = signedParts(tokens[0]),
              let yParts = signedParts(tokens[1]) else {
            return .failure(ArgumentError(message: positionShapeMessage))
        }
        let xMagnitude = decimalValue(xParts.digits, limit: maximumMagnitude)
        let yMagnitude = decimalValue(yParts.digits, limit: maximumMagnitude)
        guard xMagnitude <= maximumMagnitude, yMagnitude <= maximumMagnitude else {
            return .failure(ArgumentError(message: positionRangeMessage))
        }
        let x = xParts.negative ? -xMagnitude : xMagnitude
        let y = yParts.negative ? -yMagnitude : yMagnitude
        return .success(.position(x: CGFloat(x), y: CGFloat(y)))
    }

    private static func split(_ text: String, separators: Set<Character>) -> [String] {
        var tokens: [String] = []
        var current = ""
        for character in text {
            if character.isWhitespace || separators.contains(character) {
                if !current.isEmpty {
                    tokens.append(current)
                    current = ""
                }
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
    }

    private static func asciiDigits(_ token: String) -> [UInt8]? {
        let bytes = Array(token.utf8)
        guard !bytes.isEmpty, bytes.allSatisfy({ $0 >= 48 && $0 <= 57 }) else { return nil }
        return bytes
    }

    private static func signedParts(_ token: String) -> (negative: Bool, digits: [UInt8])? {
        var bytes = Array(token.utf8)
        var negative = false
        if let first = bytes.first, first == 43 || first == 45 {
            negative = first == 45
            bytes.removeFirst()
        }
        guard !bytes.isEmpty, bytes.allSatisfy({ $0 >= 48 && $0 <= 57 }) else { return nil }
        return (negative, bytes)
    }

    /// Parses ASCII digit bytes, saturating at limit + 1 so oversized input never overflows.
    private static func decimalValue(_ digits: [UInt8], limit: Int) -> Int {
        var value = 0
        for byte in digits {
            let digit = Int(byte - 48)
            if value > (limit - digit) / 10 { return limit + 1 }
            value = value * 10 + digit
        }
        return value
    }
}
