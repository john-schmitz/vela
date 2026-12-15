import Foundation
import VelaCore

final class FileSearchService: @unchecked Sendable {
    private static let executableURL = URL(fileURLWithPath: "/usr/bin/mdfind")
    private static let newline: UInt8 = 0x0A
    private static let maxRawBytes = 2 * 1024 * 1024
    private static let maxRawLines = 20_000
    private static let maxResults = 40
    private static let searchTimeout: TimeInterval = 2.5
    private static let excludedComponents: Set<String> = ["Library", "node_modules", ".git", "Pods"]
    private static let folderAccessRequestKey = "vela.requestedFileSearchFolders"
    private static let protectedFolders = ["Documents", "Desktop", "Downloads"]

    private let queue = DispatchQueue(label: "dev.john.vela.file-search", qos: .userInitiated)
    private let requestFolderAccess: Bool
    private let stateLock = NSLock()
    private var generation: UInt64 = 0

    init(requestFolderAccess: Bool = true) {
        self.requestFolderAccess = requestFolderAccess
    }

    /// Invalidates queued and in-flight searches so stale queries stop before running mdfind.
    func cancel() {
        stateLock.lock()
        generation &+= 1
        stateLock.unlock()
    }

    func search(query: String, completion: @escaping @Sendable ([FileItem]) -> Void) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            completion([])
            return
        }
        stateLock.lock()
        generation &+= 1
        let token = generation
        stateLock.unlock()
        let shouldRequestAccess = requestFolderAccess

        queue.async { [weak self] in
            guard let self, self.isCurrent(token) else { return }
            if shouldRequestAccess {
                Self.requestProtectedFolderAccessIfNeeded()
            }
            guard self.isCurrent(token) else { return }
            let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL.path
            let items = Self.items(for: trimmed, home: home) { self.isCurrent(token) }
            guard self.isCurrent(token) else { return }
            completion(items)
        }
    }

    private func isCurrent(_ token: UInt64) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return generation == token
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

    private static func items(
        for query: String,
        home: String,
        isCurrent: () -> Bool
    ) -> [FileItem] {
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
            return []
        }
        try? stdout.fileHandleForWriting.close()

        let timeout = DispatchWorkItem {
            if process.isRunning {
                process.terminate()
            }
        }
        DispatchQueue.global(qos: .userInitiated).asyncAfter(
            deadline: .now() + searchTimeout,
            execute: timeout
        )

        let handle = stdout.fileHandleForReading
        let prefix = home + "/"
        let fileManager = FileManager.default
        var items: [FileItem] = []
        var seen = Set<String>()
        var pending = Data()
        var rawBytes = 0
        var rawLines = 0

        while items.count < maxResults, rawBytes < maxRawBytes, rawLines < maxRawLines, isCurrent() {
            let chunk = handle.availableData
            if chunk.isEmpty { break }
            rawBytes += chunk.count
            pending.append(chunk)
            while let newlineIndex = pending.firstIndex(of: newline) {
                let line = pending.subdata(in: pending.startIndex..<newlineIndex)
                pending.removeSubrange(pending.startIndex...newlineIndex)
                rawLines += 1
                guard let path = String(data: line, encoding: .utf8), !path.isEmpty,
                      seen.insert(path).inserted else {
                    if rawLines >= maxRawLines { break }
                    continue
                }
                if let item = item(for: path, home: home, prefix: prefix, fileManager: fileManager) {
                    items.append(item)
                }
                if items.count >= maxResults || rawLines >= maxRawLines { break }
            }
        }

        try? handle.close()
        timeout.cancel()
        if process.isRunning {
            process.terminate()
        }
        process.waitUntilExit()
        return isCurrent() ? items : []
    }

    private static func item(
        for path: String,
        home: String,
        prefix: String,
        fileManager: FileManager
    ) -> FileItem? {
        guard path.hasPrefix(prefix) else { return nil }
        let components = path.dropFirst(prefix.count).split(separator: "/", omittingEmptySubsequences: true)
        guard !components.isEmpty else { return nil }
        let excluded = components.contains { component in
            component.hasPrefix(".") || excludedComponents.contains(String(component))
        }
        if excluded { return nil }
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory) else { return nil }
        let name = (path as NSString).lastPathComponent
        guard !name.isEmpty else { return nil }
        let parent = (path as NSString).deletingLastPathComponent
        let directory: String
        if parent == home {
            directory = "~"
        } else if parent.hasPrefix(prefix) {
            directory = "~\(parent.dropFirst(home.count))"
        } else {
            directory = parent
        }
        return FileItem(
            path: path,
            name: name,
            directory: directory,
            isDirectory: isDirectory.boolValue
        )
    }
}
