import CoreGraphics
import Foundation
import VelaCore

/// Deterministic, realistic sandbox data for the designer's live preview.
/// Every value is a pure `VelaCore` type and never touches the real system.
enum DesignerPreviewFixtures {
    static let display = DisplaySnapshot(
        id: DisplayID(1),
        bounds: AXFrame(x: 0, y: 0, width: 1512, height: 982),
        visible: AXFrame(x: 0, y: 25, width: 1512, height: 932)
    )

    static let layout = DisplayLayout([display])

    static let target = TargetSnapshot(
        window: WindowKey(pid: 501, token: .windowID(9001)),
        frame: AXFrame(x: 100, y: 100, width: 800, height: 600)
    )

    static let pointer = CGPoint(x: 700, y: 500)

    static let grantedProbe = FocusProbe(
        accessibility: .granted,
        frontmost: .window(target),
        displays: layout,
        pointer: pointer,
        previousApp: target.window.pid
    )

    static let deniedProbe = FocusProbe(
        accessibility: .denied,
        frontmost: .noWindow(pid: target.window.pid),
        displays: layout,
        pointer: pointer,
        previousApp: target.window.pid
    )

    static let applications: [ApplicationItem] = [
        ApplicationItem(
            id: "com.apple.Safari",
            name: "Safari",
            path: "/System/Applications/Safari.app",
            bundleID: "com.apple.Safari"
        ),
        ApplicationItem(
            id: "com.apple.finder",
            name: "Finder",
            path: "/System/Library/CoreServices/Finder.app",
            bundleID: "com.apple.finder"
        ),
        ApplicationItem(
            id: "com.apple.Terminal",
            name: "Terminal",
            path: "/System/Applications/Utilities/Terminal.app",
            bundleID: "com.apple.Terminal"
        ),
        ApplicationItem(
            id: "com.apple.Notes",
            name: "Notes",
            path: "/System/Applications/Notes.app",
            bundleID: "com.apple.Notes"
        ),
        ApplicationItem(
            id: "com.apple.Music",
            name: "Music",
            path: "/System/Applications/Music.app",
            bundleID: "com.apple.Music"
        ),
        ApplicationItem(
            id: "com.apple.Preview",
            name: "Preview",
            path: "/System/Applications/Preview.app",
            bundleID: "com.apple.Preview"
        ),
    ]

    static let settingsPanes: [SystemSettingItem] = [
        SystemSettingItem(
            id: "com.apple.Displays-Settings.extension",
            name: "Displays",
            keywords: ["display", "monitor", "resolution", "scale", "arrangement", "brightness", "night shift"]
        ),
        SystemSettingItem(
            id: "com.apple.Keyboard-Settings.extension",
            name: "Keyboard",
            keywords: ["keyboard", "keys", "shortcuts", "repeat", "input source", "dictation"]
        ),
        SystemSettingItem(
            id: "com.apple.Sound-Settings.extension",
            name: "Sound",
            keywords: ["sound", "audio", "volume", "output", "input", "alert sound"]
        ),
        SystemSettingItem(
            id: "com.apple.PrivacySecurity-Settings.extension",
            name: "Privacy & Security",
            keywords: ["privacy", "security", "accessibility", "permissions", "screen recording", "filevault", "gatekeeper"]
        ),
        SystemSettingItem(
            id: "com.apple.Appearance-Settings.extension",
            name: "Appearance",
            keywords: ["appearance", "dark mode", "light mode", "accent color", "theme", "highlight color"]
        ),
        SystemSettingItem(
            id: "com.apple.Network-Settings.extension",
            name: "Network",
            keywords: ["network", "wifi", "wi-fi", "internet", "dns", "firewall", "vpn"]
        ),
    ]

    static let files: [FileItem] = [
        FileItem(
            path: "/Users/preview/Projects/Vela Roadmap.md",
            name: "Vela Roadmap.md",
            directory: "Projects",
            isDirectory: false
        ),
        FileItem(
            path: "/Users/preview/Projects/Vela/Design Tokens.json",
            name: "Design Tokens.json",
            directory: "Projects/Vela",
            isDirectory: false
        ),
        FileItem(
            path: "/Users/preview/Desktop/Screenshot 2026.png",
            name: "Screenshot 2026.png",
            directory: "Desktop",
            isDirectory: false
        ),
        FileItem(
            path: "/Users/preview/Documents/Projects",
            name: "Projects",
            directory: "Documents",
            isDirectory: true
        ),
        FileItem(
            path: "/Users/preview/Documents/Budget.xlsx",
            name: "Budget.xlsx",
            directory: "Documents",
            isDirectory: false
        ),
        FileItem(
            path: "/Users/preview/Desktop/Notes.txt",
            name: "Notes.txt",
            directory: "Desktop",
            isDirectory: false
        ),
        FileItem(
            path: "/Users/preview/Projects/Vela/Assets/Vela Icon.svg",
            name: "Vela Icon.svg",
            directory: "Projects/Vela/Assets",
            isDirectory: false
        ),
        FileItem(
            path: "/Users/preview/Documents/Finance/Tax Returns 2025",
            name: "Tax Returns 2025",
            directory: "Documents/Finance",
            isDirectory: true
        ),
    ]

    /// Case-insensitive substring match against file names and directories.
    static func matchingFiles(for query: String) -> [FileItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let needle = trimmed.lowercased()
        return files.filter { file in
            file.name.lowercased().contains(needle)
                || file.directory.lowercased().contains(needle)
        }
    }

    /// A small, stable set of commands for previewing the Recent section.
    static let sampleRecents: [CommandID] = [.leftHalf, .rightHalf, .maximize]
}
