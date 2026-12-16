import Foundation
import VelaCore

enum SettingsCatalog {
    private static let extensionsPath = "/System/Library/ExtensionKit/Extensions"
    private static let settingsExtensionPoint = "com.apple.Settings.extension.ui"
    private static let locale = Locale(identifier: "en_US_POSIX")
    private static let skippedBundleIDs: Set<String> = [
        "com.apple.FollowUpSettings.FollowUpSettingsExtension",
    ]

    // Overrides win because several Info.plist titles are internal names such as "PowerPreferences".
    private static let overrides: [String: String] = [
        "com.apple.SystemProfiler.AboutExtension": "About",
        "com.apple.systempreferences.AppleIDSettings": "Apple Account",
        "com.apple.BluetoothSettings": "Bluetooth",
        "com.apple.Battery-Settings.extension": "Battery",
        "com.apple.settings.Storage": "Storage",
        "com.apple.Touch-ID-Settings.extension": "Touch ID & Password",
        "com.apple.HeadphoneSettings": "Headphones",
        "com.apple.NetworkExtensionSettingsUI.NESettingsUIExtension": "VPN",
    ]

    private static let keywords: [String: [String]] = [
        "com.apple.SystemProfiler.AboutExtension": [
            "about", "mac", "macos", "version", "hardware", "serial number", "system information",
        ],
        "com.apple.Accessibility-Settings.extension": [
            "accessibility", "vision", "hearing", "motor", "zoom", "voiceover",
        ],
        "com.apple.AirDrop-Handoff-Settings.extension": [
            "airdrop", "handoff", "continuity", "sharing",
        ],
        "com.apple.Appearance-Settings.extension": [
            "appearance", "theme", "dark mode", "light mode", "accent color",
        ],
        "com.apple.systempreferences.AppleIDSettings": [
            "apple id", "apple account", "icloud", "account", "sign in",
        ],
        "com.apple.BluetoothSettings": [
            "bluetooth", "wireless", "devices",
        ],
        "com.apple.CD-DVD-Settings.extension": [
            "cd", "dvd", "discs", "media", "optical",
        ],
        "com.apple.ClassKit-Settings.extension": [
            "class progress", "classkit", "students", "school",
        ],
        "com.apple.Classroom-Settings.extension": [
            "classroom", "students", "teacher", "school",
        ],
        "com.apple.ControlCenter-Settings.extension": [
            "control center", "menu bar", "battery percentage",
        ],
        "com.apple.Coverage-Settings.extension": [
            "applecare", "warranty", "coverage", "support",
        ],
        "com.apple.Date-Time-Settings.extension": [
            "date", "time", "clock", "time zone",
        ],
        "com.apple.Desktop-Settings.extension": [
            "desktop", "dock", "stage manager", "mission control", "hot corners",
        ],
        "com.apple.Displays-Settings.extension": [
            "displays", "display", "monitor", "resolution", "refresh rate", "arrangement",
        ],
        "com.apple.Family-Settings.extension": [
            "family", "parental controls", "sharing",
        ],
        "com.apple.Focus-Settings.extension": [
            "focus", "do not disturb", "dnd",
        ],
        "com.apple.Game-Center-Settings.extension": [
            "game center", "games", "gaming", "friends",
        ],
        "com.apple.Game-Controller-Settings.extension": [
            "game controllers", "controller", "gamepad", "joystick",
        ],
        "com.apple.HeadphoneSettings": [
            "headphones", "headphone", "airpods", "spatial audio",
        ],
        "com.apple.Internet-Accounts-Settings.extension": [
            "internet accounts", "email", "mail", "accounts", "exchange",
        ],
        "com.apple.Keyboard-Settings.extension": [
            "keyboard", "shortcuts", "key bindings", "input sources",
        ],
        "com.apple.Localization-Settings.extension": [
            "language", "region", "locale", "keyboard layout",
        ],
        "com.apple.Lock-Screen-Settings.extension": [
            "lock screen", "login",
        ],
        "com.apple.LoginItems-Settings.extension": [
            "login items", "startup", "launch at login", "background items",
        ],
        "com.apple.Mouse-Settings.extension": [
            "mouse", "pointer", "tracking speed", "scroll",
        ],
        "com.apple.Network-Settings.extension": [
            "network", "internet", "dns", "firewall", "ethernet", "vpn",
        ],
        "com.apple.Notifications-Settings.extension": [
            "notifications", "alerts", "banners",
        ],
        "com.apple.Battery-Settings.extension": [
            "battery", "power", "energy",
        ],
        "com.apple.Print-Scan-Settings.extension": [
            "printers", "scanners", "printer", "scan", "fax",
        ],
        "com.apple.Profiles-Settings.extension": [
            "device management", "profiles", "configuration profile", "mdm",
        ],
        "com.apple.ScreenSaver-Settings.extension": [
            "screen saver", "screensaver",
        ],
        "com.apple.Screen-Time-Settings.extension": [
            "screen time", "parental controls", "app limits", "downtime",
        ],
        "com.apple.settings.PrivacySecurity.extension": [
            "privacy", "security", "permissions", "accessibility", "screen recording",
            "files and folders", "full disk access", "firewall",
        ],
        "com.apple.Sharing-Settings.extension": [
            "sharing", "file sharing", "screen sharing", "airdrop", "hostname",
        ],
        "com.apple.Siri-Settings.extension": [
            "siri", "assistant",
        ],
        "com.apple.Software-Update-Settings.extension": [
            "software update", "update", "updates", "macos update",
        ],
        "com.apple.Sound-Settings.extension": [
            "sound", "audio", "volume", "output", "input", "alerts",
        ],
        "com.apple.Spotlight-Settings.extension": [
            "spotlight", "search",
        ],
        "com.apple.Startup-Disk-Settings.extension": [
            "startup disk", "boot", "boot disk", "startup",
        ],
        "com.apple.settings.Storage": [
            "storage", "disk", "disk space",
        ],
        "com.apple.Time-Machine-Settings.extension": [
            "time machine", "backup", "backups",
        ],
        "com.apple.Touch-ID-Settings.extension": [
            "touch id", "password", "fingerprint", "passcode",
        ],
        "com.apple.Trackpad-Settings.extension": [
            "trackpad", "gestures", "tap to click",
        ],
        "com.apple.Transfer-Reset-Settings.extension": [
            "transfer", "reset", "erase", "factory reset",
        ],
        "com.apple.Users-Groups-Settings.extension": [
            "users", "groups", "accounts", "login",
        ],
        "com.apple.NetworkExtensionSettingsUI.NESettingsUIExtension": [
            "vpn", "network", "remote access",
        ],
        "com.apple.WalletSettingsExtension": [
            "wallet", "apple pay", "cards", "payments",
        ],
        "com.apple.Wallpaper-Settings.extension": [
            "wallpaper", "background",
        ],
        "com.apple.wifi-settings-extension": [
            "wifi", "wi-fi", "wireless", "internet", "network",
        ],
    ]

    @MainActor
    static func load() -> [SystemSettingItem] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: extensionsPath))?
            .filter { $0.hasSuffix(".appex") }
            .sorted() ?? []
        var seen = Set<String>()
        var items: [SystemSettingItem] = []
        for name in names {
            let path = (extensionsPath as NSString).appendingPathComponent(name)
            guard let plist = infoPlist(at: path),
                  isSettingsExtension(plist),
                  let bundleID = string("CFBundleIdentifier", in: plist),
                  !skippedBundleIDs.contains(bundleID),
                  !seen.contains(bundleID),
                  let title = resolvedTitle(bundleID: bundleID, path: path, plist: plist),
                  !title.contains("Extension"),
                  title != bundleID else { continue }
            seen.insert(bundleID)
            items.append(SystemSettingItem(id: bundleID, name: title, keywords: keywords[bundleID] ?? []))
        }
        return items.sorted(by: ordered)
    }

    private static func infoPlist(at appexPath: String) -> [String: Any]? {
        let url = URL(fileURLWithPath: appexPath, isDirectory: true)
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Info.plist")
        guard let data = try? Data(contentsOf: url),
              let parsed = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dictionary = parsed as? [String: Any] else { return nil }
        return dictionary
    }

    private static func isSettingsExtension(_ plist: [String: Any]) -> Bool {
        let attributes = plist["EXAppExtensionAttributes"] as? [String: Any]
        return attributes?["EXExtensionPointIdentifier"] as? String == settingsExtensionPoint
    }

    private static func resolvedTitle(bundleID: String, path: String, plist: [String: Any]) -> String? {
        if let override = overrides[bundleID] { return override }
        if let localized = Bundle(path: path)?.localizedInfoDictionary?["CFBundleDisplayName"] as? String,
           let title = nonEmpty(localized) {
            return title
        }
        return string("CFBundleDisplayName", in: plist) ?? string("CFBundleName", in: plist)
    }

    private static func string(_ key: String, in plist: [String: Any]) -> String? {
        guard let value = plist[key] as? String else { return nil }
        return nonEmpty(value)
    }

    private static func nonEmpty(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func ordered(_ lhs: SystemSettingItem, _ rhs: SystemSettingItem) -> Bool {
        let comparison = lhs.name.compare(rhs.name, options: [.caseInsensitive], range: nil, locale: locale)
        if comparison != .orderedSame { return comparison == .orderedAscending }
        return lhs.id < rhs.id
    }
}
