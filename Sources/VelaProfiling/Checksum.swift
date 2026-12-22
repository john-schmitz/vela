import Foundation

/// Stable FNV-1a checksum used to verify that a workload still produces the same outputs.
/// Do not use Swift's randomized `Hasher` here: baselines must survive process restarts.
public struct PerfChecksum: Sendable {
    public private(set) var value: UInt64

    public init() {
        value = 0xcbf29ce484222325
    }

    @inline(__always)
    public mutating func combine(_ byte: UInt8) {
        value ^= UInt64(byte)
        value &*= 0x100000001b3
    }

    @inline(__always)
    public mutating func combine(_ integer: UInt64) {
        var remaining = integer
        for _ in 0..<8 {
            combine(UInt8(truncatingIfNeeded: remaining))
            remaining >>= 8
        }
    }

    @inline(__always)
    public mutating func combine(_ integer: Int) {
        combine(UInt64(bitPattern: Int64(integer)))
    }

    @inline(__always)
    public mutating func combine(_ double: Double) {
        combine(double.bitPattern)
    }

    @inline(__always)
    public mutating func combine(_ flag: Bool) {
        combine(flag ? UInt8(1) : UInt8(0))
    }

    @inline(__always)
    public mutating func combine(_ string: String) {
        for byte in string.utf8 {
            combine(byte)
        }
        combine(UInt8(0))
    }

    public mutating func combine(_ data: Data) {
        for byte in data {
            combine(byte)
        }
    }

    public var hex: String {
        String(format: "fnv1a:%016llx", value)
    }
}
