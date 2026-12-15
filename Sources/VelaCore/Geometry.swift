import CoreGraphics
import Foundation

public struct AXFrame: Equatable, Hashable, Sendable {
    public var x: CGFloat
    public var y: CGFloat
    public var width: CGFloat
    public var height: CGFloat

    public init(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(_ rect: CGRect) {
        self.init(x: rect.origin.x, y: rect.origin.y, width: rect.width, height: rect.height)
    }

    /// Cocoa rects use a bottom-left origin with y up. AX uses top-left with y down,
    /// global across displays; primaryHeight is the primary display's height.
    public init(cocoa rect: CGRect, primaryHeight: CGFloat) {
        self.init(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    public var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
    public var minX: CGFloat { x }
    public var maxX: CGFloat { x + width }
    public var minY: CGFloat { y }
    public var maxY: CGFloat { y + height }
    public var midX: CGFloat { x + width / 2 }
    public var midY: CGFloat { y + height / 2 }
    public var center: CGPoint { CGPoint(x: midX, y: midY) }

    public func matches(_ other: AXFrame, tolerance: CGFloat) -> Bool {
        abs(minX - other.minX) <= tolerance
            && abs(maxX - other.maxX) <= tolerance
            && abs(minY - other.minY) <= tolerance
            && abs(maxY - other.maxY) <= tolerance
    }
}

public struct DisplayID: Hashable, Sendable {
    public let rawValue: UInt32

    public init(_ rawValue: UInt32) {
        self.rawValue = rawValue
    }
}

public struct DisplaySnapshot: Equatable, Sendable {
    public let id: DisplayID
    public let bounds: AXFrame
    public let visible: AXFrame

    public init(id: DisplayID, bounds: AXFrame, visible: AXFrame) {
        self.id = id
        self.bounds = bounds
        self.visible = visible
    }
}

public struct DisplayLayout: Equatable, Sendable {
    public let displays: [DisplaySnapshot]

    public init(_ displays: [DisplaySnapshot]) {
        self.displays = displays.sorted { lhs, rhs in
            if lhs.bounds.minX != rhs.bounds.minX { return lhs.bounds.minX < rhs.bounds.minX }
            if lhs.bounds.minY != rhs.bounds.minY { return lhs.bounds.minY < rhs.bounds.minY }
            return lhs.id.rawValue < rhs.id.rawValue
        }
    }

    public func display(id: DisplayID) -> DisplaySnapshot? {
        displays.first { $0.id == id }
    }

    public func containing(_ point: CGPoint) -> DisplaySnapshot? {
        displays.first { $0.bounds.rect.contains(point) }
    }

    /// The display containing the point, or the nearest display by point-to-rect distance.
    /// Ties resolve to the earlier display in layout order.
    public func display(at point: CGPoint) -> DisplaySnapshot? {
        if let hit = containing(point) { return hit }
        var best: DisplaySnapshot?
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for display in displays {
            let distance = Self.distanceSquared(from: point, to: display.bounds)
            if distance < bestDistance {
                bestDistance = distance
                best = display
            }
        }
        return best
    }

    /// Largest intersection area with display bounds; nil when no display has a positive intersection.
    public func display(forWindow frame: AXFrame) -> DisplaySnapshot? {
        var best: DisplaySnapshot?
        var bestArea: CGFloat = 0
        for display in displays {
            let intersection = frame.rect.intersection(display.bounds.rect)
            guard !intersection.isNull, !intersection.isEmpty else { continue }
            let area = intersection.width * intersection.height
            if area > 0 && area > bestArea {
                bestArea = area
                best = display
            }
        }
        return best
    }

    public func neighbor(of id: DisplayID, step: Step) -> DisplaySnapshot? {
        guard displays.count >= 2, let index = displays.firstIndex(where: { $0.id == id }) else { return nil }
        let offset = step == .next ? 1 : displays.count - 1
        return displays[(index + offset) % displays.count]
    }

    public func preferred(forWindow frame: AXFrame?, pointer: CGPoint) -> DisplaySnapshot? {
        if let frame, let display = display(forWindow: frame) { return display }
        if let display = display(at: pointer) { return display }
        return displays.first
    }

    private static func distanceSquared(from point: CGPoint, to frame: AXFrame) -> CGFloat {
        let dx = max(frame.minX - point.x, 0, point.x - frame.maxX)
        let dy = max(frame.minY - point.y, 0, point.y - frame.maxY)
        return dx * dx + dy * dy
    }
}

public enum Step: Equatable, Sendable {
    case next
    case previous
}

public enum Half: String, Equatable, Sendable, CaseIterable {
    case left
    case right
    case top
    case bottom
}

public enum Edge: Equatable, Sendable {
    case top
    case bottom
    case left
    case right
}

public enum FrameComponent: Equatable, Sendable {
    /// fraction * visible extent + offset in points.
    case fraction(CGFloat, offset: CGFloat)
    /// Points: an offset from the visible frame's top-left for origins, an absolute extent for sizes.
    case pixels(CGFloat)
}

public struct CustomFrame: Equatable, Sendable {
    public var x: FrameComponent
    public var y: FrameComponent
    public var width: FrameComponent
    public var height: FrameComponent

    public init(x: FrameComponent, y: FrameComponent, width: FrameComponent, height: FrameComponent) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    /// Exact frame in the visible frame; nil when width or height resolves to zero or less.
    public func resolve(in visible: AXFrame) -> AXFrame? {
        let resolvedX = Self.origin(x, minimum: visible.minX, extent: visible.width)
        let resolvedY = Self.origin(y, minimum: visible.minY, extent: visible.height)
        let resolvedWidth = Self.extent(width, of: visible.width)
        let resolvedHeight = Self.extent(height, of: visible.height)
        guard resolvedWidth > 0, resolvedHeight > 0 else { return nil }
        return AXFrame(x: resolvedX, y: resolvedY, width: resolvedWidth, height: resolvedHeight)
    }

    private static func origin(_ component: FrameComponent, minimum: CGFloat, extent: CGFloat) -> CGFloat {
        switch component {
        case .fraction(let fraction, let offset):
            return minimum + (fraction * extent).rounded(.toNearestOrAwayFromZero) + offset
        case .pixels(let points):
            return minimum + points
        }
    }

    private static func extent(_ component: FrameComponent, of extent: CGFloat) -> CGFloat {
        switch component {
        case .fraction(let fraction, let offset):
            return (fraction * extent).rounded(.toNearestOrAwayFromZero) + offset
        case .pixels(let points):
            return points
        }
    }
}

public struct FractionalFrame: Equatable, Sendable {
    public var x: CGFloat
    public var y: CGFloat
    public var width: CGFloat
    public var height: CGFloat

    public init(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public enum CenteredSize: Equatable, Sendable {
    case current
    case fraction(width: CGFloat, height: CGFloat, capWidth: CGFloat, capHeight: CGFloat)
}

public enum FrameRule: Equatable, Sendable {
    case fractional(FractionalFrame)
    case inset(CGFloat)
    case centered(CenteredSize)
    case maximizeHeight
    case maximizeWidth
    case grow(fraction: CGFloat)
    case push(Edge)
    case size(width: CGFloat, height: CGFloat)
    case position(x: CGFloat, y: CGFloat)
    case custom(CustomFrame)
}

public enum Geometry {
    public static let almostMaximizeGap: CGFloat = 24
    public static let growStep: CGFloat = 0.1
    public static let minimumSize = CGSize(width: 200, height: 150)
    public static let reasonableFraction: CGFloat = 0.6
    public static let reasonableCap = CGSize(width: 1025, height: 900)
    public static let sameFrameTolerance: CGFloat = 0.5

    /// Returns nil only when a custom frame resolves to a non-positive width or height.
    public static func resolve(_ rule: FrameRule, current: AXFrame, visible: AXFrame) -> AXFrame? {
        switch rule {
        case .fractional(let fraction):
            return fractional(fraction, in: visible)
        case .inset(let gap):
            return inset(gap, in: visible)
        case .centered(let size):
            return centered(size, current: current, visible: visible)
        case .maximizeHeight:
            return AXFrame(x: current.x, y: visible.minY, width: current.width, height: visible.height)
        case .maximizeWidth:
            return AXFrame(x: visible.minX, y: current.y, width: visible.width, height: current.height)
        case .grow(let fraction):
            return grow(fraction, current: current, visible: visible)
        case .push(let edge):
            return push(edge, current: current, visible: visible)
        case .size(let width, let height):
            return AXFrame(x: current.x, y: current.y, width: width, height: height)
        case .position(let x, let y):
            return AXFrame(x: x, y: y, width: current.width, height: current.height)
        case .custom(let frame):
            return frame.resolve(in: visible)
        }
    }

    public static func fractional(_ fraction: FractionalFrame, in visible: AXFrame) -> AXFrame {
        let left = edge(minimum: visible.minX, extent: visible.width, fraction: fraction.x)
        let right = edge(minimum: visible.minX, extent: visible.width, fraction: fraction.x + fraction.width)
        let top = edge(minimum: visible.minY, extent: visible.height, fraction: fraction.y)
        let bottom = edge(minimum: visible.minY, extent: visible.height, fraction: fraction.y + fraction.height)
        return AXFrame(x: left, y: top, width: right - left, height: bottom - top)
    }

    public static func half(_ half: Half, fraction: CGFloat, in visible: AXFrame) -> AXFrame {
        let fractional: FractionalFrame
        switch half {
        case .left:
            fractional = FractionalFrame(x: 0, y: 0, width: fraction, height: 1)
        case .right:
            fractional = FractionalFrame(x: 1 - fraction, y: 0, width: fraction, height: 1)
        case .top:
            fractional = FractionalFrame(x: 0, y: 0, width: 1, height: fraction)
        case .bottom:
            fractional = FractionalFrame(x: 0, y: 1 - fraction, width: 1, height: fraction)
        }
        return Self.fractional(fractional, in: visible)
    }

    public static func transfer(_ frame: AXFrame, source: AXFrame, target: AXFrame) -> AXFrame {
        let u = (frame.minX - source.minX) / source.width
        let v = (frame.minY - source.minY) / source.height
        let rawWidth = frame.width / source.width
        let rawHeight = frame.height / source.height
        let normalizedWidth = clamp(rawWidth, 0, 1)
        let normalizedHeight = clamp(rawHeight, 0, 1)
        let normalizedX = clamp(u, 0, 1 - normalizedWidth)
        let normalizedY = clamp(v, 0, 1 - normalizedHeight)

        let left = edge(minimum: target.minX, extent: target.width, fraction: normalizedX)
        let right = edge(minimum: target.minX, extent: target.width, fraction: normalizedX + normalizedWidth)
        let top = edge(minimum: target.minY, extent: target.height, fraction: normalizedY)
        let bottom = edge(minimum: target.minY, extent: target.height, fraction: normalizedY + normalizedHeight)
        return AXFrame(x: left, y: top, width: right - left, height: bottom - top)
    }

    private static func edge(minimum: CGFloat, extent: CGFloat, fraction: CGFloat) -> CGFloat {
        (minimum + extent * fraction).rounded(.toNearestOrAwayFromZero)
    }

    private static func inset(_ gap: CGFloat, in visible: AXFrame) -> AXFrame {
        let effectiveGap = max(0, min(gap, visible.width / 2, visible.height / 2))
        return AXFrame(
            x: visible.minX + effectiveGap,
            y: visible.minY + effectiveGap,
            width: visible.width - 2 * effectiveGap,
            height: visible.height - 2 * effectiveGap
        )
    }

    private static func centered(_ size: CenteredSize, current: AXFrame, visible: AXFrame) -> AXFrame {
        switch size {
        case .current:
            let width = current.width
            let height = current.height
            let desiredX = (visible.minX + (visible.width - width) / 2).rounded(.toNearestOrAwayFromZero)
            let desiredY = (visible.minY + (visible.height - height) / 2).rounded(.toNearestOrAwayFromZero)
            return frame(originX: desiredX, originY: desiredY, width: width, height: height, in: visible)
        case .fraction(let widthFraction, let heightFraction, let capWidth, let capHeight):
            let width = min((widthFraction * visible.width).rounded(.toNearestOrAwayFromZero), capWidth)
            let height = min((heightFraction * visible.height).rounded(.toNearestOrAwayFromZero), capHeight)
            let desiredX = (visible.minX + (visible.width - width) / 2).rounded(.toNearestOrAwayFromZero)
            let desiredY = (visible.minY + (visible.height - height) / 2).rounded(.toNearestOrAwayFromZero)
            return frame(originX: desiredX, originY: desiredY, width: width, height: height, in: visible)
        }
    }

    private static func grow(_ fraction: CGFloat, current: AXFrame, visible: AXFrame) -> AXFrame {
        let width = clamp(
            (current.width + fraction * visible.width).rounded(.toNearestOrAwayFromZero),
            min(minimumSize.width, visible.width),
            visible.width
        )
        let height = clamp(
            (current.height + fraction * visible.height).rounded(.toNearestOrAwayFromZero),
            min(minimumSize.height, visible.height),
            visible.height
        )
        let desiredX = (current.midX - width / 2).rounded(.toNearestOrAwayFromZero)
        let desiredY = (current.midY - height / 2).rounded(.toNearestOrAwayFromZero)
        return frame(originX: desiredX, originY: desiredY, width: width, height: height, in: visible)
    }

    private static func push(_ edge: Edge, current: AXFrame, visible: AXFrame) -> AXFrame {
        var x = current.x
        var y = current.y
        switch edge {
        case .top: y = visible.minY
        case .bottom: y = visible.maxY - current.height
        case .left: x = visible.minX
        case .right: x = visible.maxX - current.width
        }
        return frame(
            originX: x,
            originY: y,
            width: current.width,
            height: current.height,
            in: visible
        )
    }

    /// Clamps an origin into the visible frame; a window at least as large as the visible
    /// frame on an axis pins to that axis's leading edge.
    private static func frame(originX: CGFloat, originY: CGFloat, width: CGFloat, height: CGFloat, in visible: AXFrame) -> AXFrame {
        let x: CGFloat
        if width >= visible.width {
            x = visible.minX
        } else {
            x = clamp(originX, visible.minX, visible.maxX - width)
        }
        let y: CGFloat
        if height >= visible.height {
            y = visible.minY
        } else {
            y = clamp(originY, visible.minY, visible.maxY - height)
        }
        return AXFrame(x: x, y: y, width: width, height: height)
    }

    private static func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        min(max(value, lower), upper)
    }
}
