import CoreGraphics
import Foundation
import VelaCore
import VelaLauncherUI

enum WorkloadFixtures {
    static func makeWorkload(for descriptor: WorkloadDescriptor) -> Workload? {
        switch descriptor.id {
        case "search.command_ranking":
            return searchCommandRanking(descriptor)
        case "search.unified_keystrokes":
            return searchUnifiedKeystrokes(descriptor)
        case "search.file_ranking":
            return searchFileRanking(descriptor)
        case "calculator.evaluate":
            return calculatorEvaluate(descriptor)
        case "arguments.feedback":
            return argumentsFeedback(descriptor)
        case "deeplinks.parse":
            return deeplinksParse(descriptor)
        case "catalog.build_lookup":
            return catalogBuildLookup(descriptor)
        case "geometry.resolve_and_layout":
            return geometryResolveAndLayout(descriptor)
        case "config.decode_large":
            return configDecodeLarge(descriptor)
        case "config.encode_large":
            return configEncodeLarge(descriptor)
        case "config.editing":
            return configEditing(descriptor)
        case "design.fields":
            return designFields(descriptor)
        case "design.edit_flow":
            return designEditFlow(descriptor)
        case "state.window_command_flow":
            return stateWindowCommandFlow(descriptor)
        case "ui.inspection_hit_test":
            return inspectionHitTest(descriptor)
        default:
            return nil
        }
    }

    // MARK: - Search

    private static func searchCommandRanking(_ descriptor: WorkloadDescriptor) -> Workload {
        let catalog = CommandCatalog(custom: Synthetic.customCommands(count: 120))
        let queries = [
            "", "l", "left", "max", "center", "third", "safari", "2+2", "wifi",
            "dark mode", "report", "zzzz", "three fourths", "center three fourths",
            "café", "custom action", "custom-42", "-",
        ]
        let disabled = Synthetic.disabledCommandIDs
        return Workload(descriptor: descriptor) {
            var checksum = PerfChecksum()
            for query in queries {
                let ids = catalog.ranked(matching: query, disabledCommands: disabled)
                checksum.combine(query)
                checksum.combine(ids.count)
                for id in ids {
                    checksum.combine(id.rawValue)
                }
            }
            return checksum.value
        }
    }

    private static func searchUnifiedKeystrokes(_ descriptor: WorkloadDescriptor) -> Workload {
        let config = Config(customCommands: Synthetic.customCommands(count: 60))
        var template = Synthetic.baseState(
            config: config,
            applications: Synthetic.applications(count: 180),
            settings: Synthetic.settings(count: 80)
        )
        _ = template.handle(.hotkeyPressed(Synthetic.probe), now: Synthetic.baseNow)
        let queries = [
            "l", "left", "lef", "max", "safari", "notes", "2+2", "wifi",
            "dark mode", "report", "zzzz", "center three fourths",
        ]
        let now = Synthetic.baseNow
        return Workload(descriptor: descriptor) {
            var state = template
            var checksum = PerfChecksum()
            for query in queries {
                let effects = state.handle(.queryChanged(query), now: now)
                combine(effects: effects, into: &checksum)
            }
            return checksum.value
        }
    }

    private static func searchFileRanking(_ descriptor: WorkloadDescriptor) -> Workload {
        let config = Config(customCommands: Synthetic.customCommands(count: 40))
        var template = Synthetic.baseState(
            config: config,
            applications: Synthetic.applications(count: 60),
            settings: Synthetic.settings(count: 30)
        )
        let now = Synthetic.baseNow
        _ = template.handle(.hotkeyPressed(Synthetic.probe), now: now)
        _ = template.handle(.queryChanged("report"), now: now)
        _ = template.handle(.highlight(.fileSearch), now: now)
        _ = template.handle(.submit, now: now)
        guard case .fileSearch = template.launcher?.mode else {
            preconditionFailure("search.file_ranking fixture failed to enter file-search mode")
        }
        let files = Synthetic.files(count: 2_000)
        let queries = ["notes", "report", "screenshot", "project", "zzzz", "draft"]
        return Workload(descriptor: descriptor) {
            var state = template
            var checksum = PerfChecksum()
            for query in queries {
                let started = state.handle(.queryChanged(query), now: now)
                combine(effects: started, into: &checksum)
                let updated = state.handle(.fileResultsUpdated(query: query, items: files), now: now)
                combine(effects: updated, into: &checksum)
            }
            return checksum.value
        }
    }

    // MARK: - Calculator, arguments, deeplinks

    private static func calculatorEvaluate(_ descriptor: WorkloadDescriptor) -> Workload {
        let inputs = [
            "2+2", "(18*4)/3", "50%", "2^10", "= 5", "1.5*4-2/0.5",
            "-(3+4)^2", "100%+25%", "--5", "2^3^2", "0.1+0.2", "999999*999999",
            "1/0", "2+", "hello", "", " ", "=", "1..2+3", ".5+.5",
            String(repeating: "-", count: 40) + "1",
            String(repeating: "(", count: 31) + "1" + String(repeating: ")", count: 31),
            String(repeating: "(", count: 33) + "1" + String(repeating: ")", count: 33),
            Array(repeating: "1", count: 70).joined(separator: "+"),
            String(repeating: "9", count: 255) + "+1",
            String(repeating: "9", count: 257) + "+1",
            "2*3+4*5-6/2+7%",
        ]
        return Workload(descriptor: descriptor) {
            var checksum = PerfChecksum()
            for input in inputs {
                let result = Calculator.evaluate(input)
                checksum.combine(input)
                checksum.combine(result ?? "nil")
            }
            return checksum.value
        }
    }

    private static func argumentsFeedback(_ descriptor: WorkloadDescriptor) -> Workload {
        let cases: [(String, ArgumentKind)] = [
            ("1920x1080", .size), ("1920 1080", .size), ("1920×1080", .size),
            ("1920,1080", .size), ("1x1", .size), ("100000x100000", .size),
            ("100001x100", .size), ("0x100", .size), ("-5x10", .size),
            ("1920", .size), ("abc", .size), ("100000000000000000000x1", .size),
            (" 640 x 480 ", .size), ("", .size),
            ("100,100", .position), ("100 100", .position), ("-100,-50", .position),
            ("+100,-50", .position), ("100000,100000", .position),
            ("100001,0", .position), ("100", .position), ("a,b", .position),
            ("99999999999999999999,0", .position), (" 10 , -20 ", .position),
            ("-0,0", .position),
        ]
        return Workload(descriptor: descriptor) {
            var checksum = PerfChecksum()
            for (text, kind) in cases {
                let feedback = ArgumentParser.feedback(text, as: kind)
                checksum.combine(text)
                combine(feedback: feedback, into: &checksum)
            }
            return checksum.value
        }
    }

    private static func deeplinksParse(_ descriptor: WorkloadDescriptor) -> Workload {
        let rawURLs = [
            "vela://launcher", "vela://launcher?query=left",
            "vela://launcher?query=2%2B2", "vela://run?command=left-half",
            "vela://run?command=resize-window&arg=1920x1080",
            "vela://run?command=move-window&arg=-100,-50",
            "vela://resize?width=1920&height=1080", "vela://move?x=100&y=200",
            "vela://resize?width=0&height=1080", "vela://run?command=Bad_ID",
            "https://example.com", "vela://unknown?x=1",
            "vela://launcher?query=a&query=b", "vela://launcher?bad=1",
            "vela://run?command=", "vela://move?x=100001&y=0",
            "vela://move?x=-100000&y=100000", "vela://resize?width=100000&height=1",
            "vela://run?command=center", "vela://run?command=custom-42",
        ]
        let urls = rawURLs.compactMap { URL(string: $0) }
        return Workload(descriptor: descriptor) {
            var checksum = PerfChecksum()
            for url in urls {
                let result = DeeplinkParser.parse(url)
                checksum.combine(url.absoluteString)
                switch result {
                case .success(.launcher(let query)):
                    checksum.combine(1)
                    checksum.combine(query ?? "nil")
                case .success(.run(let command, let argument)):
                    checksum.combine(2)
                    checksum.combine(command.rawValue)
                    checksum.combine(argument ?? "nil")
                case .failure(let error):
                    checksum.combine(3)
                    checksum.combine(error.message)
                }
            }
            return checksum.value
        }
    }

    // MARK: - Catalog, geometry

    private static func catalogBuildLookup(_ descriptor: WorkloadDescriptor) -> Workload {
        let custom = Synthetic.customCommands(count: 120)
        let lookupIDs = [
            Synthetic.id("left-half"), Synthetic.id("maximize"),
            Synthetic.id("custom-0"), Synthetic.id("custom-57"),
            Synthetic.id("custom-119"), Synthetic.id("restore"),
            Synthetic.id("center-three-fourths"), Synthetic.id("not-found"),
        ]
        return Workload(descriptor: descriptor) {
            let catalog = CommandCatalog(custom: custom)
            var checksum = PerfChecksum()
            checksum.combine(catalog.commands.count)
            checksum.combine(catalog.categories.count)
            for id in lookupIDs {
                if let command = catalog[id] {
                    checksum.combine(command.id.rawValue)
                    checksum.combine(command.title)
                    checksum.combine(command.keywords.count)
                    checksum.combine(command.category.rawValue)
                } else {
                    checksum.combine(0)
                }
            }
            for command in catalog.commands.prefix(10) {
                checksum.combine(command.title)
            }
            return checksum.value
        }
    }

    private static func geometryResolveAndLayout(_ descriptor: WorkloadDescriptor) -> Workload {
        let catalog = CommandCatalog(custom: Synthetic.customCommands(count: 20))
        let visibleFrames = Synthetic.layout.displays.map(\.visible)
        let currentFrames = [
            AXFrame(x: 100, y: 100, width: 800, height: 600),
            AXFrame(x: -1700, y: 50, width: 400, height: 300),
        ]
        let windows = [
            AXFrame(x: 100, y: 100, width: 800, height: 600),
            AXFrame(x: -1600, y: 100, width: 500, height: 400),
            AXFrame(x: 1600, y: 100, width: 700, height: 500),
        ]
        let points = [
            CGPoint(x: 700, y: 500), CGPoint(x: -1000, y: 500),
            CGPoint(x: 2000, y: 500), CGPoint(x: -5000, y: -5000),
        ]
        return Workload(descriptor: descriptor) {
            var checksum = PerfChecksum()
            for command in catalog.commands {
                switch command.action {
                case .frame(let rule):
                    for current in currentFrames {
                        for visible in visibleFrames {
                            checksum.combine(command.id.rawValue)
                            if let resolved = Geometry.resolve(rule, current: current, visible: visible) {
                                combine(frame: resolved, into: &checksum)
                            } else {
                                checksum.combine(0)
                            }
                        }
                    }
                case .half(let half):
                    for visible in visibleFrames {
                        checksum.combine(command.id.rawValue)
                        combine(frame: Geometry.half(half, fraction: 0.5, in: visible), into: &checksum)
                    }
                default:
                    checksum.combine(command.id.rawValue)
                    checksum.combine(command.category.rawValue)
                }
            }
            for window in windows {
                checksum.combine(Int(Synthetic.layout.display(forWindow: window)?.id.rawValue ?? 0))
                for point in points {
                    checksum.combine(Int(Synthetic.layout.display(at: point)?.id.rawValue ?? 0))
                    checksum.combine(Int(Synthetic.layout.preferred(forWindow: window, pointer: point)?.id.rawValue ?? 0))
                }
                for display in Synthetic.layout.displays {
                    checksum.combine(Int(Synthetic.layout.neighbor(of: display.id, step: .next)?.id.rawValue ?? 0))
                    checksum.combine(Int(Synthetic.layout.neighbor(of: display.id, step: .previous)?.id.rawValue ?? 0))
                }
                checksum.combine(Double(Geometry.transfer(window, source: visibleFrames[0], target: visibleFrames[1]).x).bitPattern)
            }
            return checksum.value
        }
    }

    // MARK: - Config and design

    private static func configDecodeLarge(_ descriptor: WorkloadDescriptor) -> Workload {
        let largeData = ConfigCodec.encode(Synthetic.largeConfig())
        let warningData = Synthetic.warningHeavyConfigData()
        return Workload(descriptor: descriptor) {
            var checksum = PerfChecksum()
            combine(configDecodeResult: ConfigCodec.decode(largeData), into: &checksum)
            combine(configDecodeResult: ConfigCodec.decode(warningData), into: &checksum)
            return checksum.value
        }
    }

    private static func configEncodeLarge(_ descriptor: WorkloadDescriptor) -> Workload {
        let config = Synthetic.largeConfig()
        return Workload(descriptor: descriptor) {
            let data = ConfigCodec.encode(config)
            var checksum = PerfChecksum()
            checksum.combine(data.count)
            checksum.combine(data)
            return checksum.value
        }
    }

    private static func configEditing(_ descriptor: WorkloadDescriptor) -> Workload {
        let baseConfig = Config(
            customCommands: Synthetic.customCommands(count: 40),
            disabledCommands: [Synthetic.id("make-larger")]
        )
        var edits: [ConfigEdit] = [
            .setHotkey(.controlSpace),
            .setHalfRepeat(.cycle),
        ]
        for index in 0..<15 {
            let frame = CustomFrame(
                x: .fraction(CGFloat(index % 3) / 3.0, offset: 0),
                y: .fraction(CGFloat(index % 2) / 2.0, offset: 0),
                width: .pixels(CGFloat(320 + index * 10)),
                height: .pixels(CGFloat(220 + index * 8))
            )
            let command = CustomCommand(
                id: Synthetic.id("edited-\(index)"),
                title: "Edited \(index)",
                keywords: ["edited", "layout \(index)"],
                frame: frame
            )
            edits.append(.upsertCustomCommand(command, replacing: nil))
        }
        let replacement = CustomCommand(
            id: Synthetic.id("custom-5-renamed"),
            title: "Renamed Custom",
            keywords: ["renamed"],
            frame: baseConfig.customCommands[5].frame
        )
        edits.append(.upsertCustomCommand(replacement, replacing: Synthetic.id("custom-5")))
        edits.append(.deleteCustomCommand(Synthetic.id("custom-3")))
        edits.append(.setHotkey(.optionShiftSpace))

        return Workload(descriptor: descriptor) {
            var config = baseConfig
            var checksum = PerfChecksum()
            for edit in edits {
                switch ConfigEditing.apply(edit, to: config) {
                case .success(let updated):
                    config = updated
                    checksum.combine(1)
                case .failure(let warnings):
                    checksum.combine(0)
                    checksum.combine(warnings.count)
                    for warning in warnings {
                        checksum.combine(warning.path)
                        checksum.combine(warning.message)
                    }
                }
            }
            checksum.combine(config.hotkey.rawValue)
            checksum.combine(config.halfRepeat.rawValue)
            checksum.combine(config.customCommands.count)
            for command in config.customCommands {
                if command.id.rawValue.hasPrefix("edited-")
                    || command.id.rawValue == "custom-5-renamed" {
                    checksum.combine(command.id.rawValue)
                    checksum.combine(command.title)
                }
            }
            for id in config.disabledCommands.map(\.rawValue).sorted() {
                checksum.combine(id)
            }
            return checksum.value
        }
    }

    private static func designFields(_ descriptor: WorkloadDescriptor) -> Workload {
        let design = Synthetic.designWithOverrides()
        return Workload(descriptor: descriptor) {
            let fields = LauncherDesignEditing.fields
            var checksum = PerfChecksum()
            checksum.combine(fields.count)
            for field in fields {
                checksum.combine(field.path)
                combine(kind: field.kind, into: &checksum)
                combine(editValue: field.value(in: design), into: &checksum)
            }
            return checksum.value
        }
    }

    private static func designEditFlow(_ descriptor: WorkloadDescriptor) -> Workload {
        let commandIDs = CommandCatalog(custom: Synthetic.customCommands(count: 20)).commands.prefix(12).map(\.id)
        return Workload(descriptor: descriptor) {
            let fields = LauncherDesignEditing.fields
            var design = LauncherDesign.default
            var checksum = PerfChecksum()
            for (index, field) in fields.enumerated() where index % 4 == 0 {
                let value = Synthetic.designFieldValue(for: field.kind, index: index)
                let applied = field.apply(value, to: &design)
                checksum.combine(field.path)
                checksum.combine(applied)
            }
            for (index, commandID) in commandIDs.enumerated() {
                if index % 2 == 0 {
                    checksum.combine(
                        LauncherDesignEditing.setOverrideSymbol("star.fill", for: commandID, in: &design)
                    )
                } else {
                    let color = DesignColor(
                        red: 0.2 + Double(index % 5) * 0.1,
                        green: 0.3 + Double(index % 3) * 0.1,
                        blue: 0.4 + Double(index % 4) * 0.1,
                        alpha: 1.0
                    )
                    checksum.combine(
                        LauncherDesignEditing.setOverrideColor(color, for: commandID, in: &design)
                    )
                }
            }
            checksum.combine(design.commands.overrides.count)
            return checksum.value
        }
    }

    // MARK: - State and UI

    private static func stateWindowCommandFlow(_ descriptor: WorkloadDescriptor) -> Workload {
        let config = Config(customCommands: Synthetic.customCommands(count: 40))
        let template = Synthetic.baseState(
            config: config,
            applications: Synthetic.applications(count: 120),
            settings: Synthetic.settings(count: 60)
        )
        let now = Synthetic.baseNow
        return Workload(descriptor: descriptor) {
            var state = template
            var checksum = PerfChecksum()

            combine(effects: state.handle(.hotkeyPressed(Synthetic.probe), now: now), into: &checksum)
            combine(effects: state.handle(.queryChanged("left"), now: now), into: &checksum)
            let submitEffects = state.handle(.submit, now: now)
            combine(effects: submitEffects, into: &checksum)

            var operationID: OperationID?
            for effect in submitEffects {
                if case .run(_, let id, _) = effect {
                    operationID = id
                }
            }
            if let operationID {
                let finish = state.handle(
                    .operationFinished(OperationResult(id: operationID, outcome: .succeeded(.applied))),
                    now: now.advanced(by: .milliseconds(250))
                )
                combine(effects: finish, into: &checksum)
            } else {
                checksum.combine(0)
            }
            checksum.combine(state.recents.count)
            for id in state.recents {
                checksum.combine(id.rawValue)
            }
            if let frame = state.history.last(for: Synthetic.target.window) {
                combine(frame: frame, into: &checksum)
            } else {
                checksum.combine(0)
            }
            return checksum.value
        }
    }

    private static func inspectionHitTest(_ descriptor: WorkloadDescriptor) -> Workload {
        let targets = (0..<120).map { index in
            let column = index % 10
            let row = index / 10
            let frame = CGRect(
                x: CGFloat(column * 35 + (index % 3) * 4),
                y: CGFloat(row * 28 + (index % 5) * 2),
                width: CGFloat(120 + (index % 7) * 10),
                height: CGFloat(60 + (index % 4) * 5)
            )
            return LauncherDesignInspectionTarget(
                id: "target-\(index)",
                title: "Target \(index)",
                paths: ["design", "target\(index)"],
                frame: frame
            )
        }
        let points = (0..<40).map { index in
            CGPoint(
                x: CGFloat((index * 37) % 620),
                y: CGFloat((index * 23) % 460)
            )
        }
        let chunks = stride(from: 0, to: targets.count, by: 20).map { start in
            Array(targets[start..<min(start + 20, targets.count)])
        }
        return Workload(descriptor: descriptor) {
            var checksum = PerfChecksum()
            for point in points {
                checksum.combine(Double(point.x).bitPattern)
                checksum.combine(Double(point.y).bitPattern)
                if let hit = LauncherDesignInspection.target(at: point, targets: targets) {
                    checksum.combine(hit.id)
                    checksum.combine(hit.title)
                } else {
                    checksum.combine(0)
                }
            }
            var reduced: [LauncherDesignInspectionTarget] = []
            for chunk in chunks {
                LauncherDesignInspectionPreferenceKey.reduce(value: &reduced, nextValue: { chunk })
                checksum.combine(reduced.count)
                for target in reduced {
                    checksum.combine(target.id)
                }
            }
            return checksum.value
        }
    }
}

// MARK: - Checksum helpers

private func combine(
    configDecodeResult: ConfigDecodeResult,
    into checksum: inout PerfChecksum
) {
    if let config = configDecodeResult.config {
        checksum.combine(1)
        checksum.combine(config.hotkey.rawValue)
        checksum.combine(config.halfRepeat.rawValue)
        checksum.combine(config.customCommands.count)
        for command in config.customCommands {
            checksum.combine(command.id.rawValue)
            checksum.combine(command.title)
            checksum.combine(command.keywords.count)
            for keyword in command.keywords {
                checksum.combine(keyword)
            }
        }
        for id in config.disabledCommands.map(\.rawValue).sorted() {
            checksum.combine(id)
        }
        checksum.combine(config.design.commands.overrides.count)
    } else {
        checksum.combine(0)
    }
    checksum.combine(configDecodeResult.warnings.count)
    for warning in configDecodeResult.warnings {
        checksum.combine(warning.path)
        checksum.combine(warning.message)
    }
}

private func combine(frame: AXFrame, into checksum: inout PerfChecksum) {
    checksum.combine(Double(frame.x).bitPattern)
    checksum.combine(Double(frame.y).bitPattern)
    checksum.combine(Double(frame.width).bitPattern)
    checksum.combine(Double(frame.height).bitPattern)
}

private func combine(window: WindowKey, into checksum: inout PerfChecksum) {
    checksum.combine(Int(window.pid))
    switch window.token {
    case .windowID(let value):
        checksum.combine(1)
        checksum.combine(UInt64(value))
    case .elementHash(let value):
        checksum.combine(2)
        checksum.combine(UInt64(bitPattern: Int64(value)))
    }
}

private func combine(operation: WindowOperation, into checksum: inout PerfChecksum) {
    switch operation {
    case .setFrame(let window, let frame):
        checksum.combine(1)
        combine(window: window, into: &checksum)
        combine(frame: frame, into: &checksum)
    case .toggleFullScreen(let window):
        checksum.combine(2)
        combine(window: window, into: &checksum)
    case .cycleAppWindow(let window, let step):
        checksum.combine(3)
        combine(window: window, into: &checksum)
        checksum.combine(step == .next ? 1 : 2)
    case .minimizeDisplay(let id):
        checksum.combine(4)
        checksum.combine(Int(id.rawValue))
    case .desktopKey(let step):
        checksum.combine(5)
        checksum.combine(step == .next ? 1 : 2)
    }
}

private func combine(resultID: ResultID?, into checksum: inout PerfChecksum) {
    guard let resultID else {
        checksum.combine(0)
        return
    }
    switch resultID {
    case .command(let id):
        checksum.combine(1)
        checksum.combine(id.rawValue)
    case .application(let id):
        checksum.combine(2)
        checksum.combine(id)
    case .setting(let id):
        checksum.combine(3)
        checksum.combine(id)
    case .systemAction(let action):
        checksum.combine(4)
        checksum.combine(action.rawValue)
    case .file(let path):
        checksum.combine(5)
        checksum.combine(path)
    case .fileSearch:
        checksum.combine(6)
    case .calculator:
        checksum.combine(7)
    case .webSearch:
        checksum.combine(8)
    }
}

private func combine(row: SearchRow, into checksum: inout PerfChecksum) {
    combine(resultID: row.id, into: &checksum)
    checksum.combine(row.title)
    checksum.combine(row.subtitle ?? "nil")
    checksum.combine(row.categoryTitle)
    switch row.kind {
    case .command(let id, let category):
        checksum.combine(id.rawValue)
        checksum.combine(category.rawValue)
    case .application(let item):
        checksum.combine(item.id)
        checksum.combine(item.name)
    case .setting(let item):
        checksum.combine(item.id)
        checksum.combine(item.name)
        for keyword in item.keywords {
            checksum.combine(keyword)
        }
    case .systemAction(let action):
        checksum.combine(action.rawValue)
    case .file(let item):
        checksum.combine(item.path)
        checksum.combine(item.name)
    case .fileSearch(let query):
        checksum.combine(query)
    case .calculator(let expression, let result):
        checksum.combine(expression)
        checksum.combine(result)
    case .webSearch(let query):
        checksum.combine(query)
    }
}

private func combine(view: LauncherView, into checksum: inout PerfChecksum) {
    checksum.combine(Int(view.display.rawValue))
    switch view.content {
    case .search(let search):
        checksum.combine(1)
        checksum.combine(search.query)
        checksum.combine(search.sections.count)
        combine(resultID: search.selected, into: &checksum)
        checksum.combine(search.emptyMessage ?? "nil")
        checksum.combine(search.emptyHint ?? "nil")
        checksum.combine(search.placeholder)
        for hint in search.hints {
            checksum.combine(hint)
        }
        for section in search.sections {
            checksum.combine(section.title ?? "nil")
            checksum.combine(section.rows.count)
            for row in section.rows {
                combine(row: row, into: &checksum)
            }
        }
    case .argument(let argument):
        checksum.combine(2)
        checksum.combine(argument.command.rawValue)
        checksum.combine(argument.title)
        checksum.combine(argument.prompt)
        checksum.combine(argument.placeholder)
        checksum.combine(argument.text)
        combine(feedback: argument.feedback, into: &checksum)
        for hint in argument.hints {
            checksum.combine(hint)
        }
    case .onboarding(let onboarding):
        checksum.combine(3)
        checksum.combine(onboarding.title)
        checksum.combine(onboarding.message)
        checksum.combine(onboarding.primaryButton)
        checksum.combine(onboarding.recheckButton)
        checksum.combine(onboarding.footnote ?? "nil")
        for hint in onboarding.hints {
            checksum.combine(hint)
        }
    }
}

private func combine(effects: [Effect], into checksum: inout PerfChecksum) {
    checksum.combine(effects.count)
    for effect in effects {
        switch effect {
        case .presentLauncher(let view):
            checksum.combine(1)
            combine(view: view, into: &checksum)
        case .dismissLauncher(let pid):
            checksum.combine(2)
            checksum.combine(Int(pid ?? 0))
        case .run(let operation, let id, let refocus):
            checksum.combine(3)
            combine(operation: operation, into: &checksum)
            checksum.combine(id.rawValue)
            checksum.combine(Int(refocus ?? 0))
        case .showHUD(let hud):
            checksum.combine(4)
            checksum.combine(hud.text)
            checksum.combine(Int(hud.display?.rawValue ?? 0))
            switch hud.tone {
            case .success:
                checksum.combine(1)
            case .info:
                checksum.combine(2)
            case .error:
                checksum.combine(3)
            }
        case .openAccessibilitySettings:
            checksum.combine(5)
        case .openApplication(let item):
            checksum.combine(6)
            checksum.combine(item.id)
            checksum.combine(item.name)
        case .openSetting(let item):
            checksum.combine(7)
            checksum.combine(item.id)
            checksum.combine(item.name)
        case .openFile(let item):
            checksum.combine(8)
            checksum.combine(item.path)
            checksum.combine(item.name)
        case .runSystemAction(let action):
            checksum.combine(9)
            checksum.combine(action.rawValue)
        case .copyToClipboard(let text):
            checksum.combine(10)
            checksum.combine(text)
        case .openURL(let url):
            checksum.combine(11)
            checksum.combine(url.absoluteString)
        }
    }
}

private func combine(feedback: ArgumentFeedback, into checksum: inout PerfChecksum) {
    switch feedback {
    case .empty:
        checksum.combine(0)
    case .valid(let preview):
        checksum.combine(1)
        checksum.combine(preview)
    case .invalid(let message):
        checksum.combine(2)
        checksum.combine(message)
    }
}

private func combine(kind: DesignEditKind, into checksum: inout PerfChecksum) {
    switch kind {
    case .number(let range):
        checksum.combine(1)
        checksum.combine(range.lowerBound)
        checksum.combine(range.upperBound)
    case .flag:
        checksum.combine(2)
    case .choice(let options):
        checksum.combine(3)
        checksum.combine(options.count)
        for option in options {
            checksum.combine(option)
        }
    case .color:
        checksum.combine(4)
    case .symbol:
        checksum.combine(5)
    }
}

private func combine(editValue: DesignEditValue, into checksum: inout PerfChecksum) {
    switch editValue {
    case .number(let value):
        checksum.combine(1)
        checksum.combine(value)
    case .flag(let value):
        checksum.combine(2)
        checksum.combine(value)
    case .choice(let value):
        checksum.combine(3)
        checksum.combine(value)
    case .color(let color):
        checksum.combine(4)
        checksum.combine(color.red)
        checksum.combine(color.green)
        checksum.combine(color.blue)
        checksum.combine(color.alpha)
    case .symbol(let value):
        checksum.combine(5)
        checksum.combine(value)
    }
}
