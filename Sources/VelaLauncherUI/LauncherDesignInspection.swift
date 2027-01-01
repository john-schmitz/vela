import SwiftUI

public struct LauncherDesignInspectionTarget: Identifiable, Equatable {
    public let id: String
    public let title: String
    public let paths: [String]
    public let frame: CGRect

    public init(id: String, title: String, paths: [String], frame: CGRect) {
        self.id = id
        self.title = title
        self.paths = paths
        self.frame = frame
    }
}

public struct LauncherDesignInspectionPreferenceKey: PreferenceKey {
    public static var defaultValue: [LauncherDesignInspectionTarget] { [] }

    public static func reduce(
        value: inout [LauncherDesignInspectionTarget],
        nextValue: () -> [LauncherDesignInspectionTarget]
    ) {
        var seen = Set<String>()
        value = (value + nextValue()).filter { target in
            seen.insert(target.id).inserted
        }
    }
}

public enum LauncherDesignInspectionCoordinateSpace {
    public static let name = "LauncherDesignInspection"
}

public enum LauncherDesignInspection {
    /// Hit-tests in the launcher's unscaled coordinates. The smallest containing region wins, so
    /// text takes precedence over its row, and a row takes precedence over the panel.
    public static func target(
        at point: CGPoint,
        targets: [LauncherDesignInspectionTarget]
    ) -> LauncherDesignInspectionTarget? {
        targets
            .filter { $0.frame.contains(point) }
            .sorted { lhs, rhs in
                let lhsArea = lhs.frame.width * lhs.frame.height
                let rhsArea = rhs.frame.width * rhs.frame.height
                return lhsArea == rhsArea ? lhs.id < rhs.id : lhsArea < rhsArea
            }
            .first
    }
}

private struct LauncherInspectionEnabledKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The designer turns this on. The shipping launcher leaves it off so result rows do not
    /// carry a `GeometryReader` on every keystroke.
    public var launcherInspectionEnabled: Bool {
        get { self[LauncherInspectionEnabledKey.self] }
        set { self[LauncherInspectionEnabledKey.self] = newValue }
    }
}

extension View {
    func launcherDesignInspection(id: String, title: String, paths: [String]) -> some View {
        modifier(LauncherInspectionModifier(id: id, title: title, paths: paths))
    }
}

private struct LauncherInspectionModifier: ViewModifier {
    let id: String
    let title: String
    let paths: [String]
    @Environment(\.launcherInspectionEnabled) private var enabled

    func body(content: Content) -> some View {
        if enabled {
            content.background(
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: LauncherDesignInspectionPreferenceKey.self,
                        value: [
                            LauncherDesignInspectionTarget(
                                id: id,
                                title: title,
                                paths: paths,
                                frame: proxy.frame(in: .named(LauncherDesignInspectionCoordinateSpace.name))
                            )
                        ]
                    )
                }
            )
        } else {
            content
        }
    }
}
