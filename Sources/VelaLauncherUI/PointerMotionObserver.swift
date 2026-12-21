import AppKit
import SwiftUI

struct PointerMotionObserver: NSViewRepresentable {
    let onMove: () -> Void

    func makeNSView(context: Context) -> MouseMoveView {
        MouseMoveView(onMove: onMove)
    }

    func updateNSView(_ view: MouseMoveView, context: Context) {
        view.onMove = onMove
    }
}

final class MouseMoveView: NSView {
    var onMove: () -> Void
    private var trackingArea: NSTrackingArea?

    init(onMove: @escaping () -> Void) {
        self.onMove = onMove
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func mouseMoved(with event: NSEvent) {
        onMove()
    }
}
