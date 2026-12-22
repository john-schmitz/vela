import CoreGraphics
import Foundation
import VelaCore

struct Workload {
    let name: String
    let run: () -> UInt64
}

enum CoreWorkloads {
    static let all = [
        Workload(name: "command-search", run: commandSearch),
        Workload(name: "config-codec", run: configCodec),
        Workload(name: "calculator", run: calculator),
        Workload(name: "geometry", run: geometry),
    ]

    private static let catalog = CommandCatalog()
    private static let queries = [
        "left", "third", "window", "resize", "next display", "bottom right",
        "maximize", "move", "desktop", "zzzz", "center two", "previous",
    ]

    @inline(never)
    private static func commandSearch() -> UInt64 {
        var checksum: UInt64 = 0
        for query in queries {
            let matches = catalog.ranked(matching: query)
            checksum &+= UInt64(matches.count)
            for match in matches {
                checksum &+= UInt64(match.rawValue.utf8.count)
            }
        }
        return checksum
    }

    private static let config = Config(
        customCommands: (0..<24).map { index in
            CustomCommand(
                id: CommandID("profile-command-\(index)")!,
                title: "Profile Command \(index)",
                keywords: ["benchmark", "window \(index)", "profile"],
                frame: CustomFrame(
                    x: .fraction(0.1, offset: CGFloat(index)),
                    y: .fraction(0.1, offset: 0),
                    width: .fraction(0.8, offset: 0),
                    height: .fraction(0.8, offset: 0)
                )
            )
        },
        disabledCommands: [.makeSmaller, .lastFourth]
    )

    @inline(never)
    private static func configCodec() -> UInt64 {
        let data = ConfigCodec.encode(config)
        let decoded = ConfigCodec.decode(data)
        let commandCount = decoded.config?.customCommands.count ?? 0
        let disabledCount = decoded.config?.disabledCommands.count ?? 0
        let total = data.count + decoded.warnings.count + commandCount + disabledCount
        return UInt64(total)
    }

    private static let expressions = [
        "2 + 2", "(18 + 24) * 3", "2^10 - 24", "120 / 7 + 0.25",
        "45% * 80", "1 + 2 * 3 - 4 / 5", "((9 + 3) / 4)^2", "not a calculation",
    ]

    @inline(never)
    private static func calculator() -> UInt64 {
        var checksum: UInt64 = 0
        for expression in expressions {
            checksum &+= UInt64(Calculator.evaluate(expression)?.utf8.count ?? 0)
        }
        return checksum
    }

    private static let visible = AXFrame(x: 0, y: 25, width: 1512, height: 932)
    private static let current = AXFrame(x: 137, y: 119, width: 803, height: 601)
    private static let rules: [FrameRule] = [
        .fractional(FractionalFrame(x: 0, y: 0, width: 1.0 / 3.0, height: 1)),
        .inset(24),
        .centered(.current),
        .centered(.fraction(width: 0.6, height: 0.6, capWidth: 1025, capHeight: 900)),
        .maximizeHeight,
        .maximizeWidth,
        .grow(fraction: 0.1),
        .grow(fraction: -0.1),
        .push(.left),
        .push(.bottom),
        .size(width: 1280, height: 720),
        .position(x: 42, y: 84),
        .custom(CustomFrame(
            x: .fraction(0.25, offset: 3),
            y: .fraction(0.2, offset: -2),
            width: .fraction(0.5, offset: 20),
            height: .pixels(600)
        )),
    ]

    @inline(never)
    private static func geometry() -> UInt64 {
        var checksum: UInt64 = 0
        for _ in 0..<1_000 {
            for rule in rules {
                guard let frame = Geometry.resolve(rule, current: current, visible: visible) else { continue }
                checksum &+= UInt64(frame.width * 1_000 + frame.height)
            }
        }
        return checksum
    }
}
