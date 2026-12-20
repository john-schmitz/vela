import SwiftUI

struct LauncherDesignInspectionTarget: Identifiable, Equatable {
    let id: String
    let title: String
    let paths: [String]
    let frame: CGRect
}

struct LauncherDesignInspectionPreferenceKey: PreferenceKey {
    static var defaultValue: [LauncherDesignInspectionTarget] { [] }

    static func reduce(
        value: inout [LauncherDesignInspectionTarget],
        nextValue: () -> [LauncherDesignInspectionTarget]
    ) {
        var seen = Set<String>()
        value = (value + nextValue()).filter { target in
            seen.insert(target.id).inserted
        }
    }
}

enum LauncherDesignInspectionCoordinateSpace {
    static let name = "LauncherDesignInspection"
}

enum LauncherDesignInspection {
    /// Hit-tests in the launcher's unscaled coordinates. The smallest containing region wins, so
    /// text takes precedence over its row, and a row takes precedence over the panel.
    static func target(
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

extension View {
    func launcherDesignInspection(id: String, title: String, paths: [String]) -> some View {
        background(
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
    }
}
