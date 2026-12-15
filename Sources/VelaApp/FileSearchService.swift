import Foundation
import VelaCore

final class FileSearchService: @unchecked Sendable {
    private static let executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
    private static let newline: UInt8 = 0x0A
    private static let maxBytes = 256 * 1024
    private static let maxLines = 150
    private static let maxResults = 40
    private static let excludedComponents: Set<String> = ["Library", "node_modules", ".git", "Pods"]
    private static let folderAccessRequestKey = "vela.requestedFileSearchFolders"
    private static let protectedFolders = ["Documents", "Desktop", "Downloads"]

    private let queue = DispatchQueue(label: "dev.john.vela.file-search", qos: .userInitiated)
    private let requestFolderAccess: Bool

    init(requestFolderAccess: Bool = true) {
        self.requestFolderAccess = requestFolderAccess
    }

    func search(query: String, completion: @escaping @Sendable ([FileItem]) -> Void) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            completion([])
            return
        }
        let shouldRequestAccess = requestFolderAccess
        queue.async {
            if shouldRequestAccess {
                Self.requestProtectedFolderAccessIfNeeded()
            }
            let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
            completion(Self.items(for: trimmed, home: home))
        }
    }

    /// mdfind inherits this app's TCC decisions. Listing each protected folder once makes macOS
    /// ask for Files-and-Folders access, so later Spotlight queries include those folders.
    private static func requestProtectedFolderAccessIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: folderAccessRequestKey) else { return }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let fileManager = FileManager.default
        for folder in protectedFolders {
            let url = home.appendingPathComponent(folder, isDirectory: true)
            guard fileManager.fileExists(atPath: url.path) else { continue }
            _ = try? fileManager.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
        }
        defaults.set(true, forKey: folderAccessRequestKey)
    }

    private static func items(for query: String, home: String) -> [FileItem] {
        guard let output = runMDFind(query: query, home: home) else { return [] }
        let lines = uniqueLines(from: output)
        let prefix = home + "/"
        let fileManager = FileManager.default
        var items: [FileItem] = []
        for path in lines {
            guard items.count < maxResults else { break }
            guard path.hasPrefix(prefix) else { continue }
            let components = path.dropFirst(prefix.count).split(separator: "/", omittingEmptySubsequences: true)
            guard !components.isEmpty else { continue }
            let excluded = components.contains { component in
                component.hasPrefix(".") || excludedComponents.contains(String(component))
            }
            if excluded { continue }
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory) else { continue }
            let name = (path as NSString).lastPathComponent
            guard !name.isEmpty else { continue }
            let parent = (path as NSString).deletingLastPathComponent
            let directory: String
            if parent == home {
                directory = "~"
            } else if parent.hasPrefix(prefix) {
                directory = "~\(parent.dropFirst(home.count))"
            } else {
                directory = parent
            }
            items.append(
                FileItem(
                    path: path,
                    name: name,
                    directory: directory,
                    isDirectory: isDirectory.boolValue
                )
            )
        }
        return items
    }

    private static func runMDFind(query: String, home: String) -> Data? {
        let process = Process()
        process.executableURL = executableURL
        process.arguments = ["-onlyin", home, "-name", query]
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        try? stdout.fileHandleForWriting.close()

        let handle = stdout.fileHandleForReading
        var buffer = Data()
        var lineCount = 0
        var truncated = false
        while true {
            let chunk = handle.availableData
            if chunk.isEmpty { break }
            buffer.append(chunk)
            lineCount += chunk.reduce(into: 0) { count, byte in
                if byte == newline { count += 1 }
            }
            if buffer.count >= maxBytes || lineCount >= maxLines {
                truncated = true
                break
            }
        }
        try? handle.close()
        if truncated && process.isRunning {
            process.terminate()
        }
        process.waitUntilExit()
        return truncated ? trimmedToCompleteLines(buffer) : buffer
    }

    private static func trimmedToCompleteLines(_ data: Data) -> Data {
        guard data.last != newline else { return data }
        guard let lastNewline = data.lastIndex(of: newline) else { return Data() }
        return Data(data[data.startIndex...lastNewline])
    }

    private static func uniqueLines(from data: Data) -> [String] {
        var seen = Set<String>()
        var lines: [String] = []
        for line in data.split(separator: newline, omittingEmptySubsequences: true) {
            let text = String(decoding: line, as: UTF8.self)
            guard !text.isEmpty, seen.insert(text).inserted else { continue }
            lines.append(text)
            if lines.count >= maxLines { break }
        }
        return lines
    }
}
