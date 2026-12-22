import AppKit
import CoreGraphics
import VelaCore

/// Translates between AppKit screens (bottom-left origin) and VelaCore's top-left AX coordinates.
@MainActor
public enum ScreenGeometry {
    public static var primaryHeight: CGFloat {
        NSScreen.screens.first?.frame.maxY ?? 0
    }

    public static func displayID(for screen: NSScreen) -> DisplayID? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return nil
        }
        return DisplayID(number.uint32Value)
    }

    public static func displayLayout() -> DisplayLayout {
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

    public static func mainDisplayID() -> DisplayID? {
        NSScreen.screens.first.flatMap(displayID(for:))
    }

    /// Mouse pointer in AX coordinates (top-left origin, y down).
    public static func pointerAX() -> CGPoint {
        let point = NSEvent.mouseLocation
        return CGPoint(x: point.x, y: primaryHeight - point.y)
    }

    public static func screen(for display: DisplayID?) -> NSScreen? {
        guard let display else { return nil }
        return NSScreen.screens.first { self.displayID(for: $0) == display }
    }

    public static func screenForPointer() -> NSScreen? {
        let point = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(point) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    /// Bottom-center of the screen's visible frame, with room for the transparent HUD canvas.
    public static func hudOrigin(canvasSize: CGSize, on screen: NSScreen) -> CGPoint {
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
