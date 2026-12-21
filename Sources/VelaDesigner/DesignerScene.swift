import CoreGraphics
import VelaCore

enum DesignerScene: String, CaseIterable, Equatable, Sendable {
    case defaultLauncher = "default", search, argument, onboarding
}

enum DesignerScenes {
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

    static func view(
        for scene: DesignerScene,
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
        preconditionFailure("Designer scene did not produce a launcher view.")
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
