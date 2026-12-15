import CoreGraphics
import Foundation

let ownerFilter = CommandLine.arguments.dropFirst().first
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []

for info in list {
    let owner = info[kCGWindowOwnerName as String] as? String ?? ""
    if let ownerFilter, owner.caseInsensitiveCompare(ownerFilter) != .orderedSame { continue }
    let layer = info[kCGWindowLayer as String] as? Int ?? -1
    let bounds = info[kCGWindowBounds as String] as? [String: Any] ?? [:]
    let x = bounds["X"] ?? "?"
    let y = bounds["Y"] ?? "?"
    let width = bounds["Width"] ?? "?"
    let height = bounds["Height"] ?? "?"
    let number = info[kCGWindowNumber as String] ?? "?"
    print("owner=\(owner) layer=\(layer) number=\(number) bounds=\(x),\(y),\(width),\(height)")
}
