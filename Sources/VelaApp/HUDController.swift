import AppKit
import QuartzCore
import SwiftUI
import VelaCore
import VelaLauncherUI

final class HUDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Non-activating, click-through pill that never steals focus from the target app.
@MainActor
final class HUDController {
    static let canvasSize = CGSize(width: 500, height: 132)

    private let panel: HUDPanel
    private let hostingView: ClearHostingView<HUDView>
    private var dismissWorkItem: DispatchWorkItem?
    private var generation = 0

    init() {
        let frame = NSRect(origin: .zero, size: Self.canvasSize)
        panel = HUDPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        hostingView = ClearHostingView(rootView: HUDView(hud: HUD(text: "", tone: .info, display: nil)))
        hostingView.frame = frame
        hostingView.autoresizingMask = [.width, .height]

        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.animationBehavior = .none
        panel.contentView = hostingView
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
    }

    func show(_ hud: HUD) {
        generation += 1
        let current = generation
        dismissWorkItem?.cancel()

        hostingView.rootView = HUDView(hud: hud)
        position(for: hud.display)

        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.12
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }

        let item = DispatchWorkItem { [weak self] in
            self?.beginFadeOut(generation: current)
        }
        dismissWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.duration(for: hud.tone), execute: item)
    }

    private func beginFadeOut(generation: Int) {
        guard generation == self.generation else { return }
        dismissWorkItem = nil
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.generation == generation else { return }
                self.panel.orderOut(nil)
                self.panel.alphaValue = 1
            }
        })
    }

    private func position(for display: DisplayID?) {
        let screen = ScreenGeometry.screen(for: display)
            ?? ScreenGeometry.screenForPointer()
            ?? NSScreen.screens.first
        guard let screen else { return }
        let origin = ScreenGeometry.hudOrigin(canvasSize: Self.canvasSize, on: screen)
        let frame = NSRect(origin: origin, size: Self.canvasSize)
        if panel.frame != frame {
            panel.setFrame(frame, display: true)
        }
    }

    private static func duration(for tone: HUD.Tone) -> TimeInterval {
        switch tone {
        case .success: return 1.0
        case .info: return 1.8
        case .error: return 3.2
        }
    }
}

struct HUDView: View {
    let hud: HUD

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: iconName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
            Text(hud.text)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.96))
                .multilineTextAlignment(.leading)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .background(
            ZStack {
                VisualEffectView(material: .hudWindow, blending: .behindWindow, state: .active)
                Color.black.opacity(0.24)
            }
            .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 19, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
        )
        .padding(.horizontal, 20)
        .frame(width: HUDController.canvasSize.width, height: HUDController.canvasSize.height)
    }

    private var iconName: String {
        switch hud.tone {
        case .success:
            return Symbols.resolve("checkmark.circle.fill", fallback: "checkmark.circle")
        case .info:
            return Symbols.resolve("info.circle.fill", fallback: "info.circle")
        case .error:
            return Symbols.resolve("exclamationmark.triangle.fill", fallback: "exclamationmark.triangle")
        }
    }

    private var tint: Color {
        switch hud.tone {
        case .success: return Color(red: 0.36, green: 0.86, blue: 0.58)
        case .info: return Color(red: 0.45, green: 0.70, blue: 1.0)
        case .error: return Color(red: 1.0, green: 0.52, blue: 0.42)
        }
    }
}
