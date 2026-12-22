import CoreGraphics
import Foundation
import VelaCore

enum Synthetic {
    static let mainDisplay = DisplaySnapshot(
        id: DisplayID(1),
        bounds: AXFrame(x: 0, y: 0, width: 1512, height: 982),
        visible: AXFrame(x: 0, y: 25, width: 1512, height: 932)
    )

    static let leftDisplay = DisplaySnapshot(
        id: DisplayID(2),
        bounds: AXFrame(x: -1680, y: 0, width: 1680, height: 1050),
        visible: AXFrame(x: -1680, y: 25, width: 1680, height: 1025)
    )

    static let rightDisplay = DisplaySnapshot(
        id: DisplayID(3),
        bounds: AXFrame(x: 1512, y: 0, width: 1920, height: 1080),
        visible: AXFrame(x: 1512, y: 25, width: 1920, height: 1055)
    )

    static let layout = DisplayLayout([mainDisplay, leftDisplay, rightDisplay])

    static let target = TargetSnapshot(
        window: WindowKey(pid: 501, token: .windowID(9001)),
        frame: AXFrame(x: 100, y: 100, width: 800, height: 600)
    )

    static let probe = FocusProbe(
        accessibility: .granted,
        frontmost: .window(target),
        displays: layout,
        pointer: CGPoint(x: 700, y: 500),
        previousApp: 501
    )

    static let baseNow = ContinuousClock.now

    static func id(_ raw: String) -> CommandID {
        guard let value = CommandID(raw) else {
            preconditionFailure("Invalid synthetic command ID: \(raw)")
        }
        return value
    }

    static func customCommands(count: Int) -> [CustomCommand] {
        (0..<count).map { index in
            let frame = CustomFrame(
                x: .fraction(CGFloat(index % 4) / 4.0, offset: CGFloat(index % 3)),
                y: .fraction(CGFloat(index % 3) / 3.0, offset: 0),
                width: .pixels(CGFloat(300 + (index % 5) * 40)),
                height: .pixels(CGFloat(200 + (index % 4) * 30))
            )
            return CustomCommand(
                id: id("custom-\(index)"),
                title: "Custom Action \(index)",
                keywords: ["custom", "action", "layout \(index)", "snap \(index)"],
                frame: frame
            )
        }
    }

    static func applications(count: Int) -> [ApplicationItem] {
        let names = [
            "Safari", "Chrome", "Firefox", "Notes", "Terminal", "Finder", "Mail",
            "Messages", "Calendar", "Music", "Photos", "Slack", "Figma", "Xcode",
            "Luna", "Preview", "Activity Monitor", "System Settings",
        ]
        var items: [ApplicationItem] = []
        items.reserveCapacity(count)
        for index in 0..<count {
            let name: String
            if index < names.count {
                name = names[index]
            } else {
                name = "App \(index) \(["Alpha", "Beta", "Gamma", "Delta"][index % 4])"
            }
            let path = "/Applications/\(name).app"
            items.append(
                ApplicationItem(
                    id: "app-\(index)-\(name.lowercased().replacingOccurrences(of: " ", with: "-"))",
                    name: name,
                    path: path,
                    bundleID: "com.example.app\(index)"
                )
            )
        }
        return items
    }

    static func settings(count: Int) -> [SystemSettingItem] {
        var items: [SystemSettingItem] = [
            SystemSettingItem(id: "wifi", name: "Wi-Fi", keywords: ["wireless", "network", "internet"]),
            SystemSettingItem(id: "bluetooth", name: "Bluetooth", keywords: ["devices", "wireless"]),
            SystemSettingItem(id: "appearance", name: "Appearance", keywords: ["dark mode", "light mode", "theme"]),
            SystemSettingItem(id: "displays", name: "Displays", keywords: ["monitor", "resolution", "arrangement"]),
            SystemSettingItem(id: "dock", name: "Desktop & Dock", keywords: ["dock", "desktop", "mission control"]),
            SystemSettingItem(id: "sound", name: "Sound", keywords: ["volume", "audio", "output"]),
            SystemSettingItem(id: "privacy", name: "Privacy & Security", keywords: ["accessibility", "permissions"]),
            SystemSettingItem(id: "keyboard", name: "Keyboard", keywords: ["shortcuts", "keys"]),
        ]
        if items.count < count {
            for index in items.count..<count {
                items.append(
                    SystemSettingItem(
                        id: "setting-\(index)",
                        name: "Setting \(index)",
                        keywords: ["preference", "setting \(index)"]
                    )
                )
            }
        }
        if items.count > count {
            items.removeLast(items.count - count)
        }
        return items
    }

    static func files(count: Int) -> [FileItem] {
        let prefixes = [
            "report", "invoice", "notes", "screenshot", "project", "design",
            "budget", "meeting", "roadmap", "photo", "archive", "draft",
        ]
        let extensions = ["pdf", "txt", "png", "md", "docx", "swift", "json", "csv"]
        var items: [FileItem] = []
        items.reserveCapacity(count)
        for index in 0..<count {
            let prefix = prefixes[index % prefixes.count]
            let directory = "~/Documents/Project \(index % 25)"
            let name: String
            let isDirectory: Bool
            if index % 23 == 0 {
                name = "\(prefix)-folder-\(index)"
                isDirectory = true
            } else {
                let ext = extensions[(index / prefixes.count) % extensions.count]
                name = "\(prefix)-\(String(format: "%04d", index)).\(ext)"
                isDirectory = false
            }
            items.append(
                FileItem(
                    path: "\(directory)/\(name)",
                    name: name,
                    directory: directory,
                    isDirectory: isDirectory
                )
            )
        }
        return items
    }

    static func designFieldValue(for kind: DesignEditKind, index: Int) -> DesignEditValue {
        switch kind {
        case .number(let range):
            let fraction = Double((index * 37) % 101) / 100.0
            let value = range.lowerBound + (range.upperBound - range.lowerBound) * fraction
            return .number(value)
        case .flag:
            return .flag(index % 2 == 0)
        case .choice(let options):
            return .choice(options.isEmpty ? "" : options[index % options.count])
        case .color:
            let red = 0.12 + Double((index * 17) % 80) / 100.0
            let green = 0.18 + Double((index * 29) % 75) / 100.0
            let blue = 0.22 + Double((index * 41) % 70) / 100.0
            return .color(DesignColor(red: red, green: green, blue: blue, alpha: 1.0))
        case .symbol:
            return .symbol("star.fill")
        }
    }

    static func designWithOverrides() -> LauncherDesign {
        var design = LauncherDesign.default
        let fields = LauncherDesignEditing.fields
        for (index, field) in fields.enumerated() where index % 2 == 0 {
            let value = designFieldValue(for: field.kind, index: index)
            _ = field.apply(value, to: &design)
        }
        let catalog = CommandCatalog(custom: customCommands(count: 40))
        for (index, command) in catalog.commands.prefix(30).enumerated() {
            if index % 2 == 0 {
                _ = LauncherDesignEditing.setOverrideSymbol("star.fill", for: command.id, in: &design)
            } else {
                let color = DesignColor(
                    red: 0.25 + Double(index % 5) * 0.1,
                    green: 0.3 + Double(index % 4) * 0.1,
                    blue: 0.4 + Double(index % 3) * 0.1,
                    alpha: 1.0
                )
                _ = LauncherDesignEditing.setOverrideColor(color, for: command.id, in: &design)
            }
        }
        return design
    }

    static let disabledCommandIDs: Set<CommandID> = [
        id("left-half"),
        id("right-half"),
        id("make-larger"),
        id("next-desktop"),
    ]

    static func largeConfig() -> Config {
        Config(
            hotkey: .controlOptionSpace,
            halfRepeat: .cycle,
            customCommands: customCommands(count: 120),
            disabledCommands: disabledCommandIDs,
            design: designWithOverrides()
        )
    }

    static func warningHeavyConfigData() -> Data {
        let json = """
        {
          "hotkey": "not-a-hotkey",
          "halfRepeat": 42,
          "customCommands": [
            {
              "id": "Bad_ID",
              "title": "",
              "keywords": ["ok", "OK", 7],
              "frame": {
                "x": {"pixels": 0},
                "y": {"pixels": 0},
                "width": {"pixels": 0},
                "height": {"pixels": 0}
              }
            }
          ],
          "disabledCommands": ["left-half", "not-a-command", 99],
          "design": {
            "panel": {"width": 500, "unknownDesignKey": true},
            "palette": {"background": "not-a-color"}
          },
          "unknownTopLevel": true
        }
        """
        return Data(json.utf8)
    }

    static func baseState(
        config: Config,
        applications: [ApplicationItem] = [],
        settings: [SystemSettingItem] = []
    ) -> VelaState {
        var state = VelaState(load: ConfigLoad(config: config, warnings: []))
        _ = state.handle(.applicationsUpdated(applications), now: baseNow)
        _ = state.handle(.settingsPanesUpdated(settings), now: baseNow)
        return state
    }
}
