import AppKit
import CoreGraphics
import VelaCore

/// Translates between AppKit screens (bottom-left origin) and VelaCore's top-left AX coordinates.
@MainActor
enum ScreenGeometry {
    static var primaryHeight: CGFloat {
        NSScreen.screens.first?.frame.maxY ?? 0
    }

    static func displayID(for screen: NSScreen) -> DisplayID? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        return DisplayID(number.uint32Value)
    }

    static func displayLayout() -> DisplayLayout {
        let height = primaryHeight
        let snapshots = NSScreen.screens.compactMap { screen -> DisplaySnapshot? in
            guard let id = displayID(for: screen) else { return nil }
            return DisplaySnapshot(
                id: id,
                bounds: AXFrame(cocoa: screen.frame, primaryHeight: height),
                visible: AXFrame(cocoa: screen.visibleFrame, primaryHeight: height)
            )
        }
        return DisplayLayout(snapshots)
    }

    static func mainDisplayID() -> DisplayID? {
        NSScreen.screens.first.flatMap(displayID(for:))
    }

    /// Mouse pointer in AX coordinates (top-left origin, y down).
    static func pointerAX() -> CGPoint {
        let point = NSEvent.mouseLocation
        return CGPoint(x: point.x, y: primaryHeight - point.y)
    }

    static func screen(for display: DisplayID?) -> NSScreen? {
        guard let display else { return nil }
        return NSScreen.screens.first { self.displayID(for: $0) == display }
    }

    static func screenContaining(_ frame: AXFrame) -> NSScreen? {
        let cocoa = CGRect(
            x: frame.x,
            y: primaryHeight - frame.maxY,
            width: frame.width,
            height: frame.height
        )
        return NSScreen.screens.first { $0.frame.intersects(cocoa) }
    }

    static func screenForPointer() -> NSScreen? {
        let point = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(point) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    /// Horizontally centered in the screen's visible frame, top edge about 16% down, clamped to stay visible.
    static func panelOrigin(size: CGSize, on screen: NSScreen) -> CGPoint {
        let visible = screen.visibleFrame
        let x = clampedOrigin(
            desired: visible.midX - size.width / 2,
            size: size.width,
            lower: visible.minX,
            upper: visible.maxX
        )
        let top = visible.maxY - visible.height * 0.16
        let y = clampedOrigin(
            desired: top - size.height,
            size: size.height,
            lower: visible.minY,
            upper: visible.maxY
        )
        return CGPoint(x: x, y: y)
    }

    /// Bottom-center of the screen's visible frame, with room for the transparent HUD canvas.
    static func hudOrigin(canvasSize: CGSize, on screen: NSScreen) -> CGPoint {
        let visible = screen.visibleFrame
        let x = clampedOrigin(
            desired: visible.midX - canvasSize.width / 2,
            size: canvasSize.width,
            lower: visible.minX,
            upper: visible.maxX
        )
        return CGPoint(x: x, y: visible.minY + 18)
    }

    private static func clampedOrigin(
        desired: CGFloat,
        size: CGFloat,
        lower: CGFloat,
        upper: CGFloat
    ) -> CGFloat {
        guard size < upper - lower else { return lower }
        return min(max(desired, lower), upper - size)
    }
}
