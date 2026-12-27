import AppKit
import SwiftUI
import VelaCore
import VelaLauncherUI

// MARK: - Preview interaction mode

enum PreviewInteractionMode: String, CaseIterable {
    case interact = "Interact"
    case inspect = "Inspect"

    var subtitle: String {
        switch self {
        case .interact: return "Interactive sandbox · click to type"
        case .inspect: return "Click an element to inspect its tokens"
        }
    }
}

// MARK: - Live real-renderer preview

struct DesignerLivePreview: View {
    @ObservedObject var model: DesignerModel
    @ObservedObject private var session: DesignerPreviewSession
    @State private var interactionMode: PreviewInteractionMode = .interact
    @State private var targets: [LauncherDesignInspectionTarget] = []
    @State private var hoveredTargetID: String?

    init(model: DesignerModel) {
        _model = ObservedObject(wrappedValue: model)
        _session = ObservedObject(wrappedValue: model.previewSession)
    }

    var body: some View {
        VStack(spacing: 0) {
            previewToolbar

            GeometryReader { proxy in
                let panel = model.config.design.panel
                let horizontalInset: CGFloat = 44
                let verticalInset: CGFloat = 72
                let scale = min(
                    1,
                    max(0.05, (proxy.size.width - horizontalInset) / max(1, panel.width)),
                    max(0.05, (proxy.size.height - verticalInset - simulationPillReserve) / max(1, panel.height))
                )
                ZStack {
                    DesignerDesktopBackdrop()
                    ZStack {
                        launcherPanel
                        if interactionMode == .inspect {
                            inspectionOverlay
                            inspectionInputOverlay
                        }
                    }
                    .frame(width: panel.width, height: panel.height)
                    .scaleEffect(scale)
                    .frame(width: panel.width * scale, height: panel.height * scale)
                    .allowsHitTesting(true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    VStack(spacing: 8) {
                        if let summary = simulationSummary {
                            simulationPill(summary: summary, tone: simulationTone)
                        }
                        statusPill(panel: panel, scale: scale)
                    }
                    .padding(.bottom, 15)
                }
            }
            .clipped()
        }
        .background(Color(nsColor: .underPageBackgroundColor))
        .onPreferenceChange(LauncherDesignInspectionPreferenceKey.self) { targets = $0 }
        .onChange(of: model.scene) { _, _ in hoveredTargetID = nil }
        .onChange(of: interactionMode) { _, _ in hoveredTargetID = nil }
    }

    // MARK: - Toolbar

    private var previewToolbar: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Live Preview")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                Text(interactionMode.subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(interactionMode == .inspect ? Color.cyan : Color.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(minWidth: 0, alignment: .leading)

            Spacer(minLength: 4)

            Picker("Interaction Mode", selection: $interactionMode) {
                ForEach(PreviewInteractionMode.allCases, id: \.self) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 122)
            .fixedSize()
            .help(interactionMode == .interact
                ? "Interact mode forwards arrows, Return, and Escape to the preview"
                : "Inspect mode reveals design tokens when you click preview elements")

            presetMenu

            Button {
                session.resetCurrentScene()
                hoveredTargetID = nil
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 25, height: 25)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color.primary.opacity(0.07))
                    )
            }
            .buttonStyle(.plain)
            .help("Reset the preview scene to its preset state")
            .accessibilityLabel("Reset preview scene")

            if isOnboarding {
                accessibilityToggle
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 54)
        .background(.bar)
    }

    private var presetMenu: some View {
        let currentTitle = previewPresetTitle(session.preset)
        return Menu {
            ForEach(DesignerPreviewPreset.allCases, id: \.self) { preset in
                Button(previewPresetTitle(preset)) {
                    model.loadPreviewPreset(preset)
                    hoveredTargetID = nil
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "square.stack.3d.up")
                    .font(.system(size: 10, weight: .semibold))
                Text(currentTitle)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .bold))
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .frame(height: 25)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.07))
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Choose a preview preset")
        .accessibilityLabel("Preview preset, currently \(currentTitle)")
    }

    private var accessibilityToggle: some View {
        let granted = session.isAccessibilityGranted
        return Button {
            session.setAccessibilityGranted(!granted)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: granted ? "accessibility.fill" : "accessibility")
                    .font(.system(size: 10.5, weight: .semibold))
                Circle()
                    .fill(granted ? Color.green : Color.orange)
                    .frame(width: 5, height: 5)
            }
            .foregroundStyle(granted ? Color.green : Color.orange)
            .frame(width: 25, height: 25)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.07))
            )
        }
        .buttonStyle(.plain)
        .help(granted
            ? "Simulated Accessibility: On — click to turn off"
            : "Simulated Accessibility: Off — click to simulate granting access")
        .accessibilityLabel(granted ? "Simulated Accessibility is on" : "Simulated Accessibility is off")
    }

    private var isOnboarding: Bool {
        if case .onboarding = session.currentView.content { return true }
        return false
    }

    // MARK: - Overlays

    private var inspectionOverlay: some View {
        let design = model.config.design
        let visibleTargets = targets
            .filter { $0.frame.width > 1 && $0.frame.height > 1 }
            .sorted { lhs, rhs in
                lhs.frame.width * lhs.frame.height > rhs.frame.width * rhs.frame.height
            }
        return ZStack {
            ForEach(visibleTargets) { target in
                let isSelected = model.inspectionSelection?.id == target.id
                let isHovered = hoveredTargetID == target.id
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.cyan.opacity(isSelected ? 0.22 : isHovered ? 0.14 : 0.025))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(
                                isSelected ? Color.white : Color.cyan.opacity(isHovered ? 0.95 : 0.32),
                                lineWidth: isSelected ? 2 : isHovered ? 1.5 : 0.75
                            )
                    )
                    .frame(width: target.frame.width, height: target.frame.height)
                    .position(x: target.frame.midX, y: target.frame.midY)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: design.panel.width, height: design.panel.height)
        .clipShape(RoundedRectangle(cornerRadius: design.panel.cornerRadius, style: .continuous))
    }

    /// Intercepts gestures above the real renderer while Inspect mode is active. Without this
    /// layer, launcher rows and text fields consume clicks before the inspector can resolve them.
    private var inspectionInputOverlay: some View {
        Color.clear
            .frame(width: model.config.design.panel.width, height: model.config.design.panel.height)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { point in
                if let target = LauncherDesignInspection.target(at: point, targets: targets) {
                    model.inspect(target)
                }
            }
            .onContinuousHover(coordinateSpace: .local) { phase in
                switch phase {
                case .active(let point):
                    hoveredTargetID = LauncherDesignInspection.target(at: point, targets: targets)?.id
                case .ended:
                    hoveredTargetID = nil
                }
            }
            .help(hoveredTarget.map { "\($0.title)\n\($0.paths.joined(separator: "\n"))" } ?? "Click a preview element to show its config values")
    }

    private var hoveredTarget: LauncherDesignInspectionTarget? {
        targets.first { $0.id == hoveredTargetID }
    }

    // MARK: - Status pills

    private var simulationSummary: String? {
        if let action = session.lastAction {
            return action.summary
        }
        if let hud = session.simulatedHUD {
            return "Simulated: \(hud.text)"
        }
        return nil
    }

    private var simulationTone: HUD.Tone {
        session.lastAction?.tone ?? session.simulatedHUD?.tone ?? .info
    }

    private var simulationPillReserve: CGFloat {
        simulationSummary == nil ? 0 : 34
    }

    private func simulationPill(summary: String, tone: HUD.Tone) -> some View {
        HStack(spacing: 7) {
            Image(systemName: simulationSymbol(tone))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(simulationColor(tone))
            Text(summary)
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(1)
                .truncationMode(.tail)
            Button {
                session.clearSimulationBanner()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.white.opacity(0.64))
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(Color.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .help("Dismiss simulation status")
            .accessibilityLabel("Dismiss simulation status")
        }
        .font(.system(size: 10.5, weight: .medium))
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.46)))
        .overlay(
            Capsule().strokeBorder(simulationColor(tone).opacity(0.38), lineWidth: 0.75)
        )
        .padding(.horizontal, 16)
    }

    private func statusPill(panel: PanelDesign, scale: CGFloat) -> some View {
        HStack(spacing: 7) {
            Image(systemName: interactionMode == .inspect
                ? "cursorarrow.rays"
                : "rectangle.and.arrow.up.right.and.arrow.down.left")
            if interactionMode == .inspect {
                Text("Click an element to show its config")
            } else {
                Text("\(DesignerText.number(Double(panel.width))) × \(DesignerText.number(Double(panel.height))) pt")
                Text("·")
                Text("\(Int((scale * 100).rounded()))%")
            }
        }
        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
        .foregroundStyle(.white.opacity(0.78))
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.black.opacity(0.36)))
        .allowsHitTesting(false)
    }

    private func simulationColor(_ tone: HUD.Tone) -> Color {
        switch tone {
        case .success: return .green
        case .info: return .cyan
        case .error: return .red
        }
    }

    private func simulationSymbol(_ tone: HUD.Tone) -> String {
        switch tone {
        case .success: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .error: return "exclamationmark.triangle.fill"
        }
    }

    // MARK: - Launcher panel

    private var launcherPanel: some View {
        let design = model.config.design
        return ZStack {
            if let material = design.panel.material.nsMaterial {
                VisualEffectView(material: material, blending: .withinWindow, state: .active)
            }
            PreviewKeyboardHost(
                isEnabled: interactionMode == .interact,
                onEvent: { event in session.send(event) }
            ) {
                LauncherPanelView(
                    view: session.currentView,
                    warningCount: model.warnings.count,
                    design: design,
                    send: { event in session.send(event) },
                    recheck: { session.recheckAccessibility() }
                )
                .environment(\.launcherAutoFocusInput, false)
                .environment(\.launcherDesignInspectionEnabled, interactionMode == .inspect)
            }
            .frame(width: design.panel.width, height: design.panel.height)
        }
        .frame(width: design.panel.width, height: design.panel.height)
        .clipShape(RoundedRectangle(cornerRadius: design.panel.cornerRadius, style: .continuous))
        .shadow(
            color: design.panel.shadow ? Color.black.opacity(0.48) : .clear,
            radius: design.panel.shadow ? 28 : 0,
            x: 0,
            y: design.panel.shadow ? 18 : 0
        )
    }
}

private func previewPresetTitle(_ preset: DesignerPreviewPreset) -> String {
    switch preset {
    case .defaultLauncher: return "Default"
    case .search: return "Search"
    case .argument: return "Argument"
    case .argumentInvalid: return "Invalid Argument"
    case .calculator: return "Calculator"
    case .empty: return "Empty State"
    case .fileSearch: return "File Search"
    case .onboarding: return "Onboarding"
    case .onboardingFootnote: return "Onboarding Footnote"
    }
}
