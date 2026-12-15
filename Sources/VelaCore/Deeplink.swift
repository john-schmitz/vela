import Foundation

public enum Deeplink: Equatable, Sendable {
    case launcher(query: String?)
    case run(command: CommandID, argument: String?)
}

public struct DeeplinkError: Error, Equatable, Sendable {
    public let message: String

    public init(message: String) {
        self.message = message
    }
}

public enum DeeplinkParser {
    private static let malformedMessage = "Malformed Vela link. Try vela://launcher, vela://run, vela://resize, or vela://move."

    public static func parse(_ url: URL) -> Result<Deeplink, DeeplinkError> {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return .failure(DeeplinkError(message: malformedMessage))
        }
        guard let rawScheme = components.scheme, !rawScheme.isEmpty else {
            return .failure(DeeplinkError(message: malformedMessage))
        }
        let scheme = rawScheme.lowercased()
        guard scheme == "vela" else {
            return .failure(
                DeeplinkError(message: "Unsupported URL scheme '\(scheme)'. Vela links start with vela://.")
            )
        }
        let path = components.path
        guard path.isEmpty || path == "/" else {
            return .failure(DeeplinkError(message: malformedMessage))
        }
        let host = (components.host ?? "").lowercased()
        guard !host.isEmpty else {
            return .failure(DeeplinkError(message: malformedMessage))
        }

        let allowed: Set<String>
        switch host {
        case "launcher":
            allowed = ["query"]
        case "run":
            allowed = ["command", "arg"]
        case "resize":
            allowed = ["width", "height"]
        case "move":
            allowed = ["x", "y"]
        default:
            return .failure(
                DeeplinkError(
                    message: "Unknown Vela link 'vela://\(host)'. Try vela://launcher, vela://run, vela://resize, or vela://move."
                )
            )
        }

        var parameters: [String: String] = [:]
        for item in components.queryItems ?? [] {
            let name = item.name
            if parameters[name] != nil {
                return .failure(DeeplinkError(message: "Link parameter '\(name)' appears more than once."))
            }
            guard allowed.contains(name) else {
                return .failure(DeeplinkError(message: "Unknown link parameter '\(name)'."))
            }
            parameters[name] = item.value ?? ""
        }

        switch host {
        case "launcher":
            return .success(.launcher(query: parameters["query"]))

        case "run":
            guard let rawCommand = parameters["command"],
                  !rawCommand.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .failure(
                    DeeplinkError(message: "vela://run needs a command, for example vela://run?command=left-half.")
                )
            }
            guard let command = CommandID(rawCommand) else {
                return .failure(DeeplinkError(message: "Invalid command id '\(rawCommand)'."))
            }
            return .success(.run(command: command, argument: parameters["arg"]))

        case "resize":
            guard let widthText = parameters["width"], let heightText = parameters["height"] else {
                return .failure(
                    DeeplinkError(
                        message: "vela://resize needs width and height, for example vela://resize?width=1920&height=1080."
                    )
                )
            }
            guard let width = parseInteger(widthText, allowsSign: false, range: 1...100000) else {
                return .failure(DeeplinkError(message: "Width must be a positive whole number of points."))
            }
            guard let height = parseInteger(heightText, allowsSign: false, range: 1...100000) else {
                return .failure(DeeplinkError(message: "Height must be a positive whole number of points."))
            }
            return .success(.run(command: .resizeWindow, argument: "\(width)x\(height)"))

        case "move":
            guard let xText = parameters["x"], let yText = parameters["y"] else {
                return .failure(
                    DeeplinkError(message: "vela://move needs x and y, for example vela://move?x=100&y=100.")
                )
            }
            guard let x = parseInteger(xText, allowsSign: true, range: -100000...100000) else {
                return .failure(DeeplinkError(message: "x must be a whole number (negative values are allowed)."))
            }
            guard let y = parseInteger(yText, allowsSign: true, range: -100000...100000) else {
                return .failure(DeeplinkError(message: "y must be a whole number (negative values are allowed)."))
            }
            return .success(.run(command: .moveWindow, argument: "\(x),\(y)"))

        default:
            return .failure(DeeplinkError(message: malformedMessage))
        }
    }

    private static func parseInteger(_ text: String, allowsSign: Bool, range: ClosedRange<Int>) -> Int? {
        let bytes = Array(text.utf8)
        guard !bytes.isEmpty else { return nil }
        var index = 0
        var negative = false
        if allowsSign, let first = bytes.first, first == 43 || first == 45 {
            negative = first == 45
            index = 1
        }
        guard index < bytes.count else { return nil }
        let bound = max(abs(range.lowerBound), abs(range.upperBound))
        var magnitude = 0
        for position in index..<bytes.count {
            let byte = bytes[position]
            guard byte >= 48, byte <= 57 else { return nil }
            let digit = Int(byte - 48)
            if magnitude > (bound - digit) / 10 { return nil }
            magnitude = magnitude * 10 + digit
        }
        let value = negative ? -magnitude : magnitude
        return range.contains(value) ? value : nil
    }
}
