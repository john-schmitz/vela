import Foundation
import VelaCore

enum SystemActionRunOutcome: Equatable, Sendable {
    case succeeded
    case failed(permissionDenied: Bool, detail: String)
}

enum SystemActionRunner {
    private static let executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    private static let queue = DispatchQueue(label: "dev.john.vela.system-action", qos: .userInitiated)
    private static let lockScreenShortcutScript = "tell application \"System Events\" to key code 12 using {control down, command down}"

    static func run(_ action: SystemAction, completion: @escaping @Sendable (SystemActionRunOutcome) -> Void) {
        let script: String
        switch action {
        case .shutDown:
            script = "tell application \"System Events\" to shut down"
        case .restart:
            script = "tell application \"System Events\" to restart"
        case .lock:
            script = lockScreenShortcutScript
        }
        queue.async {
            let outcome = perform(script: script)
            DispatchQueue.main.async {
                completion(outcome)
            }
        }
    }

    private static func perform(script: String) -> SystemActionRunOutcome {
        let process = Process()
        process.executableURL = executableURL
        process.arguments = ["-e", script]
        let stderr = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = stderr
        process.standardInput = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return .failed(permissionDenied: false, detail: error.localizedDescription)
        }
        let data = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        if process.terminationStatus == 0 {
            return .succeeded
        }
        let detail = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = detail.lowercased()
        let permissionDenied = lowered.contains("-1743") || lowered.contains("not authorized")
        return .failed(permissionDenied: permissionDenied, detail: detail)
    }
}
