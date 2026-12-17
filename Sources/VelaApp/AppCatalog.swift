import Foundation
import VelaCore

enum AppCatalog {
    private static let maxDepth = 3
    private static let excludedBundleIDs: Set<String> = ["dev.john.vela", "dev.john.vela.preview"]
    private static let locale = Locale(identifier: "en_US_POSIX")

    @MainActor
    static func load() -> [ApplicationItem] {
        let fileManager = FileManager.default
        let roots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true),
        ]
        var seen = Set<String>()
        var items: [ApplicationItem] = []
        for root in roots {
            let rootURL = root.standardizedFileURL
            // `.skipsHiddenFiles` drops /Applications/Safari.app, a system symlink marked hidden.
            guard let enumerator = fileManager.enumerator(
                at: rootURL,
                includingPropertiesForKeys: nil,
                options: [.skipsPackageDescendants]
            ) else { continue }
            let rootDepth = rootURL.pathComponents.count
            for case let url as URL in enumerator {
                let depth = url.pathComponents.count - rootDepth
                if depth > maxDepth {
                    enumerator.skipDescendants()
                    continue
                }
                if url.lastPathComponent.hasPrefix(".") {
                    enumerator.skipDescendants()
                    continue
                }
                guard url.pathExtension.lowercased() == "app" else {
                    if depth >= maxDepth { enumerator.skipDescendants() }
                    continue
                }
                enumerator.skipDescendants()
                var isDirectory: ObjCBool = false
                guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue,
                      let item = applicationItem(for: url),
                      seen.insert(item.id).inserted else { continue }
                items.append(item)
            }
        }
        let finderURL = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app", isDirectory: true)
        var finderIsDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: finderURL.path, isDirectory: &finderIsDirectory), finderIsDirectory.boolValue,
           let finder = applicationItem(for: finderURL),
           seen.insert(finder.id).inserted {
            items.append(finder)
        }
        return items.sorted(by: ordered)
    }

    private static func applicationItem(for url: URL) -> ApplicationItem? {
        let path = url.standardizedFileURL.path
        let plistURL = url.appendingPathComponent("Contents", isDirectory: true).appendingPathComponent("Info.plist")
        var plist: [String: Any] = [:]
        if let data = try? Data(contentsOf: plistURL),
           let parsed = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
           let dictionary = parsed as? [String: Any] {
            plist = dictionary
        }
        let bundleID = string("CFBundleIdentifier", in: plist)
        if let bundleID, excludedBundleIDs.contains(bundleID) { return nil }
        let name = string("CFBundleDisplayName", in: plist)
            ?? string("CFBundleName", in: plist)
            ?? url.deletingPathExtension().lastPathComponent
        return ApplicationItem(id: bundleID ?? path, name: name, path: path, bundleID: bundleID)
    }

    private static func string(_ key: String, in plist: [String: Any]) -> String? {
        guard let value = plist[key] as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func ordered(_ lhs: ApplicationItem, _ rhs: ApplicationItem) -> Bool {
        let comparison = lhs.name.compare(rhs.name, options: [.caseInsensitive], range: nil, locale: locale)
        if comparison != .orderedSame { return comparison == .orderedAscending }
        return lhs.id < rhs.id
    }
}
