import AppKit
import SwiftUI
import VelaCore
import VelaLauncherUI

// MARK: - Live real-renderer preview

struct DesignerLivePreview: View {
    @ObservedObject var model: DesignerModel
    @State private var isInspecting = false
    @State private var targets: [LauncherDesignInspectionTarget] = []
    @State private var hoveredTargetID: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Live Preview")
                        .font(.system(size: 13, weight: .semibold))
                    Text(isInspecting ? "Click a text or layout element" : "Real renderer · no autosave")
                        .font(.system(size: 10))
                        .foregroundStyle(isInspecting ? Color.cyan : Color.secondary)
                }
                Spacer()
                Button {
                    isInspecting.toggle()
                    hoveredTargetID = nil
                } label: {
                    Label("Inspect", systemImage: "cursorarrow.rays")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isInspecting ? Color.white : Color.secondary)
                        .frame(width: 66, height: 25)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isInspecting ? Color.accentColor : Color.primary.opacity(0.07))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isInspecting ? "Turn off Inspect mode" : "Inspect preview elements")
                .help(isInspecting ? "Turn off Inspect mode" : "Click preview elements to find their config values")
                Picker("Scene", selection: $model.scene) {
                    ForEach(DesignerScene.allCases, id: \.self) { scene in
                        Text(DesignerText.title(scene.rawValue)).tag(scene)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 300)
            }
            .padding(.horizontal, 18)
            .frame(height: 54)
            .background(.bar)

            GeometryReader { proxy in
                let panel = model.config.design.panel
                let horizontalInset: CGFloat = 44
                let verticalInset: CGFloat = 72
                let scale = min(
                    1,
                    max(0.05, (proxy.size.width - horizontalInset) / max(1, panel.width)),
                    max(0.05, (proxy.size.height - verticalInset) / max(1, panel.height))
                )
                ZStack {
                    DesignerDesktopBackdrop()
                    ZStack {
                        launcherPanel
                        if isInspecting {
                            inspectionOverlay
                            inspectionInputOverlay
                        }
                    }
                    .frame(width: panel.width, height: panel.height)
                    .scaleEffect(scale)
                    .frame(width: panel.width * scale, height: panel.height * scale)
                    .allowsHitTesting(isInspecting)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    HStack(spacing: 7) {
                        Image(systemName: isInspecting ? "cursorarrow.rays" : "rectangle.and.arrow.up.right.and.arrow.down.left")
                        Text(isInspecting ? "Click an element to show its config" : "\(DesignerText.number(Double(panel.width))) × \(DesignerText.number(Double(panel.height))) pt")
                        if !isInspecting {
                            Text("·")
                            Text("\(Int((scale * 100).rounded()))%")
                        }
                    }
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.78))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.36)))
                    .padding(.bottom, 15)
                    .allowsHitTesting(false)
                }
            }
            .clipped()
        }
        .background(Color(nsColor: .underPageBackgroundColor))
        .onPreferenceChange(LauncherDesignInspectionPreferenceKey.self) { targets = $0 }
        .onChange(of: model.scene) { _, _ in hoveredTargetID = nil }
    }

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

    private var launcherPanel: some View {
        let design = model.config.design
        return ZStack {
            if let material = design.panel.material.nsMaterial {
                VisualEffectView(material: material, blending: .withinWindow, state: .active)
            }
            LauncherPanelView(
                view: model.launcherView,
                warningCount: model.warnings.count,
                design: design,
                send: { _ in },
                recheck: {}
            )
            .environment(\.launcherAutoFocusInput, false)
            .environment(\.launcherDesignInspectionEnabled, isInspecting)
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
