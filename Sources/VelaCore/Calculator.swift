import Foundation

public enum Calculator {
    private static let maxInputLength = 256
    private static let maxTokenCount = 128

    public static func evaluate(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maxInputLength else { return nil }
        let body: String
        if trimmed.hasPrefix("=") {
            body = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { return nil }
        } else {
            guard containsOperator(trimmed) else { return nil }
            body = trimmed
        }
        guard let tokens = tokenize(body), tokens.count <= maxTokenCount else { return nil }
        var parser = Parser(tokens: tokens)
        guard let value = parser.parseComplete(), value.isFinite else { return nil }
        return format(value)
    }

    private static func containsOperator(_ text: String) -> Bool {
        for (index, character) in text.enumerated() {
            switch character {
            case "+", "*", "/", "^", "%", "(", ")":
                return true
            case "-":
                if index > 0 { return true }
            default:
                continue
            }
        }
        return false
    }

    private enum Token: Equatable {
        case number(Double)
        case plus
        case minus
        case multiply
        case divide
        case power
        case percent
        case leftParen
        case rightParen
    }

    private static func tokenize(_ text: String) -> [Token]? {
        let characters = Array(text)
        var tokens: [Token] = []
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character.isWhitespace {
                index += 1
                continue
            }
            switch character {
            case "+": tokens.append(.plus); index += 1
            case "-": tokens.append(.minus); index += 1
            case "*": tokens.append(.multiply); index += 1
            case "/": tokens.append(.divide); index += 1
            case "^": tokens.append(.power); index += 1
            case "%": tokens.append(.percent); index += 1
            case "(": tokens.append(.leftParen); index += 1
            case ")": tokens.append(.rightParen); index += 1
            default:
                guard let parsed = lexNumber(characters, at: &index) else { return nil }
                tokens.append(.number(parsed))
            }
        }
        return tokens.isEmpty ? nil : tokens
    }

    private static func lexNumber(_ characters: [Character], at index: inout Int) -> Double? {
        var literal = ""
        var sawDot = false
        var digits = 0
        while index < characters.count {
            let character = characters[index]
            if isASCIIDigit(character) {
                digits += 1
                literal.append(character)
                index += 1
            } else if character == "." {
                if sawDot { return nil }
                sawDot = true
                literal.append(character)
                index += 1
            } else {
                break
            }
        }
        guard digits > 0 else { return nil }
        var normalized = literal
        if normalized.hasPrefix(".") { normalized = "0" + normalized }
        if normalized.hasSuffix(".") { normalized += "0" }
        guard let value = Double(normalized), value.isFinite else { return nil }
        return value
    }

    private static func isASCIIDigit(_ character: Character) -> Bool {
        character >= "0" && character <= "9"
    }

    private struct Parser {
        private static let maxDepth = 32
        let tokens: [Token]
        var index = 0
        private var depth = 0

        init(tokens: [Token]) {
            self.tokens = tokens
        }

        var isAtEnd: Bool { index >= tokens.count }

        private func peek() -> Token? {
            index < tokens.count ? tokens[index] : nil
        }

        private mutating func advance() {
            if index < tokens.count { index += 1 }
        }

        mutating func parseComplete() -> Double? {
            guard let value = parseExpression(), isAtEnd else { return nil }
            return value
        }

        private mutating func parseExpression() -> Double? {
            guard var value = parseTerm() else { return nil }
            while let token = peek(), token == .plus || token == .minus {
                advance()
                guard let rhs = parseTerm() else { return nil }
                value = token == .plus ? value + rhs : value - rhs
                guard value.isFinite else { return nil }
            }
            return value
        }

        private mutating func parseTerm() -> Double? {
            guard var value = parseUnary() else { return nil }
            while let token = peek(), token == .multiply || token == .divide {
                advance()
                guard let rhs = parseUnary() else { return nil }
                if token == .multiply {
                    value *= rhs
                } else {
                    guard rhs != 0 else { return nil }
                    value /= rhs
                }
                guard value.isFinite else { return nil }
            }
            return value
        }

        private mutating func parseUnary() -> Double? {
            if let token = peek(), token == .plus || token == .minus {
                guard depth < Self.maxDepth else { return nil }
                advance()
                depth += 1
                defer { depth -= 1 }
                guard let operand = parseUnary() else { return nil }
                return token == .minus ? -operand : operand
            }
            return parsePower()
        }

        private mutating func parsePower() -> Double? {
            guard var base = parsePostfix() else { return nil }
            if peek() == .power {
                guard depth < Self.maxDepth else { return nil }
                advance()
                depth += 1
                defer { depth -= 1 }
                guard let exponent = parseUnary() else { return nil }
                base = pow(base, exponent)
                guard base.isFinite else { return nil }
            }
            return base
        }

        private mutating func parsePostfix() -> Double? {
            guard var value = parsePrimary() else { return nil }
            while peek() == .percent {
                advance()
                value /= 100
                guard value.isFinite else { return nil }
            }
            return value
        }

        private mutating func parsePrimary() -> Double? {
            guard let token = peek() else { return nil }
            switch token {
            case .number(let value):
                advance()
                return value
            case .leftParen:
                guard depth < Self.maxDepth else { return nil }
                advance()
                depth += 1
                defer { depth -= 1 }
                guard let value = parseExpression(), peek() == .rightParen else { return nil }
                advance()
                return value
            default:
                return nil
            }
        }
    }

    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    private static func format(_ value: Double) -> String {
        if value == 0 { return "0" }
        let rounded = value.rounded()
        if abs(value) < 1e15, abs(value - rounded) <= 1e-9 {
            return String(Int64(rounded))
        }
        var text = String(format: "%.10f", locale: posixLocale, arguments: [value])
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        if text == "-0" { return "0" }
        return text
    }
}
