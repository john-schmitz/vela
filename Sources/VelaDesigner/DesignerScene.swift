import CoreGraphics
import VelaCore

enum DesignerScene: String, CaseIterable, Equatable, Sendable {
    case defaultLauncher = "default", search, argument, onboarding
}

enum DesignerScenes {
    static func view(
        for scene: DesignerScene,
        config: Config = .default
    ) -> LauncherView {
        var state = VelaState(load: ConfigLoad(config: config, warnings: []))
        let now = ContinuousClock.now
        var lastPresented: LauncherView?
        switch scene {
        case .defaultLauncher:
            send(.hotkeyPressed(DesignerPreviewFixtures.grantedProbe), to: &state, now: now, lastPresented: &lastPresented)
        case .search:
            send(.hotkeyPressed(DesignerPreviewFixtures.grantedProbe), to: &state, now: now, lastPresented: &lastPresented)
            send(.queryChanged("left"), to: &state, now: now, lastPresented: &lastPresented)
        case .argument:
            send(.hotkeyPressed(DesignerPreviewFixtures.grantedProbe), to: &state, now: now, lastPresented: &lastPresented)
            send(.queryChanged("resize-window"), to: &state, now: now, lastPresented: &lastPresented)
            send(.highlight(.command(.resizeWindow)), to: &state, now: now, lastPresented: &lastPresented)
            send(.submit, to: &state, now: now, lastPresented: &lastPresented)
            send(.argumentChanged("1920x1080"), to: &state, now: now, lastPresented: &lastPresented)
        case .onboarding:
            send(.hotkeyPressed(DesignerPreviewFixtures.deniedProbe), to: &state, now: now, lastPresented: &lastPresented)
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
