import CoreGraphics
import Foundation

public enum DesignLabScene: String, CaseIterable, Equatable, Sendable {
    case defaultLauncher = "default", search, argument, onboarding
}

public struct DesignLabVariant: Equatable, Sendable {
    public let name: String
    public let scene: DesignLabScene
    public let design: LauncherDesign
    public let warnings: [ConfigWarning]
}

public struct DesignLabPlan: Equatable, Sendable {
    public let variants: [DesignLabVariant]
}

public struct DesignLabDecodeResult: Equatable, Sendable {
    public let plan: DesignLabPlan?
    public let warnings: [ConfigWarning]
}

public enum DesignLabPlanCodec {
    public static func decode(_ data: Data) -> DesignLabDecodeResult {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        } catch {
            return DesignLabDecodeResult(
                plan: nil,
                warnings: [ConfigWarning(path: "", message: "Variant file isn't valid JSON.")]
            )
        }
        guard let entries = object as? [Any] else {
            return DesignLabDecodeResult(
                plan: nil,
                warnings: [ConfigWarning(path: "", message: "Variant file must be a JSON array.")]
            )
        }
        guard !entries.isEmpty else {
            return DesignLabDecodeResult(
                plan: nil,
                warnings: [ConfigWarning(path: "", message: "Variant file must contain at least one variant.")]
            )
        }
        guard entries.count <= 24 else {
            return DesignLabDecodeResult(
                plan: nil,
                warnings: [ConfigWarning(path: "", message: "Variant file can contain at most 24 variants.")]
            )
        }

        var exactEntries: [Any]?
        if let exact = RawJSON.parse(data),
           case .array(let exactArray) = exact,
           exactArray.count == entries.count {
            exactEntries = exactArray.map(\.foundationValue)
        }

        var variants: [DesignLabVariant] = []
        var skippedWarnings: [ConfigWarning] = []
        var seenNames: Set<String> = []
        for (index, entry) in entries.enumerated() {
            let prefix = "variants[\(index)]"
            guard let object = entry as? [String: Any] else {
                skippedWarnings.append(
                    ConfigWarning(path: prefix, message: "Variant must be an object.")
                )
                continue
            }
            let knownKeys: Set<String> = ["name", "scene", "design"]
            let unknownWarnings = object.keys
                .filter { !knownKeys.contains($0) }
                .sorted()
                .map { key in
                    ConfigWarning(
                        path: JSONSupport.join(prefix, key),
                        message: "Unknown variant setting '\(key)' was ignored."
                    )
                }
            guard let rawName = object["name"] as? String else {
                skippedWarnings.append(contentsOf: unknownWarnings)
                skippedWarnings.append(
                    ConfigWarning(
                        path: JSONSupport.join(prefix, "name"),
                        message: "Variant name must be a non-empty string of at most 80 characters."
                    )
                )
                continue
            }
            let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name.count <= 80 else {
                skippedWarnings.append(contentsOf: unknownWarnings)
                skippedWarnings.append(
                    ConfigWarning(
                        path: JSONSupport.join(prefix, "name"),
                        message: "Variant name must be a non-empty string of at most 80 characters."
                    )
                )
                continue
            }
            guard seenNames.insert(name.lowercased()).inserted else {
                skippedWarnings.append(contentsOf: unknownWarnings)
                skippedWarnings.append(
                    ConfigWarning(
                        path: JSONSupport.join(prefix, "name"),
                        message: "Variant name '\(name)' is already used."
                    )
                )
                continue
            }

            var scene = DesignLabScene.search
            var sceneWarnings: [ConfigWarning] = []
            if let rawScene = object["scene"] {
                if let string = rawScene as? String {
                    if let parsed = DesignLabScene(rawValue: string) {
                        scene = parsed
                    } else {
                        sceneWarnings.append(
                            ConfigWarning(
                                path: JSONSupport.join(prefix, "scene"),
                                message: "Unknown scene '\(string)'. Using search."
                            )
                        )
                    }
                } else {
                    sceneWarnings.append(
                        ConfigWarning(
                            path: JSONSupport.join(prefix, "scene"),
                            message: "Scene must be a string. Using search."
                        )
                    )
                }
            }

            var design = LauncherDesign.default
            var designWarnings: [ConfigWarning] = []
            let exactEntry = exactEntries?[index] as? [String: Any]
            if let rawDesign = exactEntry?["design"] ?? object["design"] {
                design = LauncherDesignSchema.decode(
                    rawDesign,
                    path: JSONSupport.join(prefix, "design"),
                    into: &designWarnings
                )
            }

            variants.append(
                DesignLabVariant(
                    name: name,
                    scene: scene,
                    design: design,
                    warnings: unknownWarnings + sceneWarnings + designWarnings
                )
            )
        }

        guard !variants.isEmpty else {
            return DesignLabDecodeResult(plan: nil, warnings: skippedWarnings)
        }
        return DesignLabDecodeResult(
            plan: DesignLabPlan(variants: variants),
            warnings: skippedWarnings
        )
    }
}

public enum DesignLabScenes {
    private enum Fixture {
        static var display: DisplaySnapshot {
            DisplaySnapshot(
                id: DisplayID(1),
                bounds: AXFrame(x: 0, y: 0, width: 1512, height: 982),
                visible: AXFrame(x: 0, y: 25, width: 1512, height: 932)
            )
        }

        static var layout: DisplayLayout {
            DisplayLayout([display])
        }

        static var target: TargetSnapshot {
            TargetSnapshot(
                window: WindowKey(pid: 501, token: .windowID(9001)),
                frame: AXFrame(x: 100, y: 100, width: 800, height: 600)
            )
        }

        static var pointer: CGPoint {
            CGPoint(x: 700, y: 500)
        }

        static var grantedProbe: FocusProbe {
            FocusProbe(
                accessibility: .granted,
                frontmost: .window(target),
                displays: layout,
                pointer: pointer,
                previousApp: target.window.pid
            )
        }

        static var deniedProbe: FocusProbe {
            FocusProbe(
                accessibility: .denied,
                frontmost: .noWindow(pid: target.window.pid),
                displays: layout,
                pointer: pointer,
                previousApp: target.window.pid
            )
        }
    }

    public static func view(
        for scene: DesignLabScene,
        config: Config = .default
    ) -> LauncherView {
        var state = VelaState(load: ConfigLoad(config: config, warnings: []))
        let now = ContinuousClock.now
        var lastPresented: LauncherView?
        switch scene {
        case .defaultLauncher:
            send(.hotkeyPressed(Fixture.grantedProbe), to: &state, now: now, lastPresented: &lastPresented)
        case .search:
            send(.hotkeyPressed(Fixture.grantedProbe), to: &state, now: now, lastPresented: &lastPresented)
            send(.queryChanged("left"), to: &state, now: now, lastPresented: &lastPresented)
        case .argument:
            send(.hotkeyPressed(Fixture.grantedProbe), to: &state, now: now, lastPresented: &lastPresented)
            send(.queryChanged("resize-window"), to: &state, now: now, lastPresented: &lastPresented)
            send(.highlight(.command(.resizeWindow)), to: &state, now: now, lastPresented: &lastPresented)
            send(.submit, to: &state, now: now, lastPresented: &lastPresented)
            send(.argumentChanged("1920x1080"), to: &state, now: now, lastPresented: &lastPresented)
        case .onboarding:
            send(.hotkeyPressed(Fixture.deniedProbe), to: &state, now: now, lastPresented: &lastPresented)
        }
        if let view = state.launcherView {
            return view
        }
        if let lastPresented {
            return lastPresented
        }
        preconditionFailure("Design lab scene did not produce a launcher view.")
    }

    private static func send(
        _ event: VelaEvent,
        to state: inout VelaState,
        now: ContinuousClock.Instant,
        lastPresented: inout LauncherView?
    ) {
        for effect in state.handle(event, now: now) {
            if case .presentLauncher(let view) = effect {
                lastPresented = view
            }
        }
    }
}
