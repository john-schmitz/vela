import Foundation

public struct WorkloadDescriptor: Codable, Equatable, Sendable {
    public let id: String
    public let category: String
    public let summary: String
    public let thresholdPct: Double
    public let absoluteFloor: Double

    public init(
        id: String,
        category: String,
        summary: String,
        thresholdPct: Double,
        absoluteFloor: Double
    ) {
        self.id = id
        self.category = category
        self.summary = summary
        self.thresholdPct = thresholdPct
        self.absoluteFloor = absoluteFloor
    }
}

public struct Workload {
    public let descriptor: WorkloadDescriptor
    private let body: () -> UInt64

    public init(descriptor: WorkloadDescriptor, body: @escaping () -> UInt64) {
        self.descriptor = descriptor
        self.body = body
    }

    /// `@inline(never)` keeps the measurement loop from folding a pure workload body or
    /// hoisting it out of the timed region.
    @inline(never)
    public func run() -> UInt64 {
        body()
    }
}

public enum WorkloadCatalog {
    public static let version = PerformanceBaseline.currentWorkloadVersion

    public static let all: [WorkloadDescriptor] = [
        WorkloadDescriptor(
            id: "search.command_ranking",
            category: "search",
            summary: "Rank built-in and custom commands across representative queries",
            thresholdPct: 8,
            absoluteFloor: 2_000
        ),
        WorkloadDescriptor(
            id: "search.unified_keystrokes",
            category: "search",
            summary: "Search commands, apps, settings, actions, calculator, files, and web rows",
            thresholdPct: 8,
            absoluteFloor: 2_000
        ),
        WorkloadDescriptor(
            id: "search.file_ranking",
            category: "search",
            summary: "Rank 2,000 synthetic file results across queries",
            thresholdPct: 8,
            absoluteFloor: 2_000
        ),
        WorkloadDescriptor(
            id: "calculator.evaluate",
            category: "calculator",
            summary: "Evaluate valid, invalid, and limit-case calculator inputs",
            thresholdPct: 10,
            absoluteFloor: 500
        ),
        WorkloadDescriptor(
            id: "arguments.feedback",
            category: "arguments",
            summary: "Parse and validate argument-step size and position input",
            thresholdPct: 10,
            absoluteFloor: 500
        ),
        WorkloadDescriptor(
            id: "deeplinks.parse",
            category: "deeplink",
            summary: "Parse valid and invalid vela:// links",
            thresholdPct: 10,
            absoluteFloor: 500
        ),
        WorkloadDescriptor(
            id: "catalog.build_lookup",
            category: "catalog",
            summary: "Build a catalog with custom commands and look up command IDs",
            thresholdPct: 10,
            absoluteFloor: 500
        ),
        WorkloadDescriptor(
            id: "geometry.resolve_and_layout",
            category: "geometry",
            summary: "Resolve frame rules and query multi-display layouts",
            thresholdPct: 15,
            absoluteFloor: 200
        ),
        WorkloadDescriptor(
            id: "config.decode_large",
            category: "config",
            summary: "Decode a config with 120 custom commands and design overrides",
            thresholdPct: 10,
            absoluteFloor: 500
        ),
        WorkloadDescriptor(
            id: "config.encode_large",
            category: "config",
            summary: "Encode a config with 120 custom commands and design overrides",
            thresholdPct: 10,
            absoluteFloor: 500
        ),
        WorkloadDescriptor(
            id: "config.editing",
            category: "config",
            summary: "Apply command upserts, deletes, hotkey, and repeat edits",
            thresholdPct: 10,
            absoluteFloor: 500
        ),
        WorkloadDescriptor(
            id: "design.fields",
            category: "design",
            summary: "Enumerate design edit descriptors and read field values",
            thresholdPct: 10,
            absoluteFloor: 500
        ),
        WorkloadDescriptor(
            id: "design.edit_flow",
            category: "design",
            summary: "Recompute design fields and apply representative edits",
            thresholdPct: 10,
            absoluteFloor: 500
        ),
        WorkloadDescriptor(
            id: "state.window_command_flow",
            category: "state",
            summary: "Open launcher, query, submit, and finish a window command",
            thresholdPct: 8,
            absoluteFloor: 2_000
        ),
        WorkloadDescriptor(
            id: "ui.inspection_hit_test",
            category: "ui",
            summary: "Hit-test and deduplicate launcher design inspection targets",
            thresholdPct: 15,
            absoluteFloor: 200
        ),
    ]

    public static func descriptor(for id: String) -> WorkloadDescriptor? {
        all.first { $0.id == id }
    }

    public static func descriptors(matching filter: String?) -> [WorkloadDescriptor] {
        guard let filter = filter?.trimmingCharacters(in: .whitespacesAndNewlines),
              !filter.isEmpty else {
            return all
        }
        let needle = filter.lowercased()
        return all.filter { $0.id.lowercased().contains(needle) }
    }

    public static func makeWorkload(id: String) -> Workload? {
        guard let descriptor = descriptor(for: id) else { return nil }
        return WorkloadFixtures.makeWorkload(for: descriptor)
    }
}
