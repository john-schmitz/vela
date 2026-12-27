import Foundation

/// Storage abstraction for config loading and persistence. `ConfigStore` is the on-disk
/// implementation; tests and previews can inject an in-memory conformer.
@MainActor
public protocol ConfigPersisting: AnyObject {
    var directoryURL: URL { get }
    var fileURL: URL { get }
    var backupURL: URL { get }
    var displayPath: String { get }
    func loadOrCreateDefault() -> (load: ConfigLoad, created: Bool)
    func read() -> Data?
    func backupBeforeSanitizedWrite() -> ConfigApplyError?
    func write(_ config: Config) -> ConfigApplyError?
}

@MainActor
public extension ConfigPersisting {
    /// Reads and decodes whatever is currently on disk without creating, sanitizing, or
    /// rewriting the file. Missing or unreadable data yields `config == nil` plus a warning.
    func decodeExisting() -> ConfigDecodeResult {
        guard let data = read() else {
            let warning = ConfigWarning(
                path: "",
                message: "Couldn't read \(fileURL.lastPathComponent)."
            )
            return ConfigDecodeResult(config: nil, warnings: [warning])
        }
        return ConfigCodec.decode(data)
    }
}

/// Owns the on-disk location and I/O for `config.json`. Every method runs on the main actor.
@MainActor
public final class ConfigStore: ConfigPersisting {
    public let directoryURL: URL
    public let fileURL: URL
    public let backupURL: URL

    public init(fileURL: URL? = nil) {
        let resolved: URL
        if let fileURL {
            resolved = fileURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
                    .appendingPathComponent("Library/Application Support", isDirectory: true)
            resolved = base
                .appendingPathComponent("Vela", isDirectory: true)
                .appendingPathComponent("config.json", isDirectory: false)
        }
        self.fileURL = resolved
        directoryURL = resolved.deletingLastPathComponent()
        backupURL = directoryURL.appendingPathComponent(
            resolved.lastPathComponent + ".bak",
            isDirectory: false
        )
    }

    public var displayPath: String {
        (fileURL.path as NSString).abbreviatingWithTildeInPath
    }

    /// Creates the directory and a default config when the file is missing, then decodes whatever is on disk.
    /// An unreadable or non-object file yields defaults plus warnings and is never overwritten.
    public func loadOrCreateDefault() -> (load: ConfigLoad, created: Bool) {
        let fileManager = FileManager.default
        var created = false
        if !fileManager.fileExists(atPath: fileURL.path) {
            do {
                try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
                try ConfigCodec.encode(.default).write(to: fileURL, options: .atomic)
                created = true
            } catch {
                let warning = ConfigWarning(
                    path: "",
                    message: "Couldn't create \(fileURL.lastPathComponent): \(error.localizedDescription)"
                )
                return (ConfigLoad(config: .default, warnings: [warning]), false)
            }
        }
        guard let data = try? Data(contentsOf: fileURL) else {
            let warning = ConfigWarning(path: "", message: "Couldn't read \(fileURL.lastPathComponent).")
            return (ConfigLoad(config: .default, warnings: [warning]), created)
        }
        let decoded = ConfigCodec.decode(data)
        return (ConfigLoad(config: decoded.config ?? .default, warnings: decoded.warnings), created)
    }

    public func read() -> Data? {
        try? Data(contentsOf: fileURL)
    }

    /// Preserves the untouched file before a Settings save rewrites content that decoding skipped
    /// or ignored. Returns nil on success (or when there is no file to back up).
    public func backupBeforeSanitizedWrite() -> ConfigApplyError? {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: fileURL.path) else { return nil }
        do {
            let data = try Data(contentsOf: fileURL)
            try data.write(to: backupURL, options: .atomic)
            return nil
        } catch {
            return .writeFailed("Couldn't back up \(fileURL.lastPathComponent) before saving: \(error.localizedDescription)")
        }
    }

    /// Atomically writes the encoded config. Returns nil on success or the error to surface.
    public func write(_ config: Config) -> ConfigApplyError? {
        let data = ConfigCodec.encode(config)
        guard !data.isEmpty else {
            return .writeFailed("The config couldn't be encoded.")
        }
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            try data.write(to: fileURL, options: .atomic)
            return nil
        } catch {
            return .writeFailed(error.localizedDescription)
        }
    }
}
