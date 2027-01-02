import Foundation
import Testing
import VelaProfiling

@Suite("Workload catalog")
struct WorkloadTests {
    @Test("Catalog entries have unique IDs and positive thresholds")
    func catalogShape() {
        let descriptors = WorkloadCatalog.all
        #expect(!descriptors.isEmpty)
        #expect(Set(descriptors.map(\.id)).count == descriptors.count)
        for descriptor in descriptors {
            #expect(descriptor.thresholdPct > 0)
            #expect(descriptor.absoluteFloor > 0)
            #expect(WorkloadCatalog.descriptor(for: descriptor.id) == descriptor)
        }
    }

    @Test("Every workload builds and returns a deterministic checksum")
    func deterministicChecksums() throws {
        for descriptor in WorkloadCatalog.all {
            let workload = try #require(WorkloadCatalog.makeWorkload(id: descriptor.id))
            let first = workload.run()
            let second = workload.run()
            #expect(first == second, "workload '\(descriptor.id)' changed checksum between runs")
        }
    }

    @Test("Filters select workloads by substring")
    func filtering() {
        #expect(WorkloadCatalog.descriptors(matching: "search").allSatisfy { $0.id.contains("search") })
        #expect(WorkloadCatalog.descriptors(matching: nil).count == WorkloadCatalog.all.count)
        #expect(WorkloadCatalog.descriptors(matching: "no-such-workload").isEmpty)
    }
}
