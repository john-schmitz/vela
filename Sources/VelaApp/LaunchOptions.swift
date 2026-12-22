import Foundation

struct LaunchOptions: Equatable {
    var uiTestPreview = false
    var uiTestArgument: String?
    var uiTestFile: String?
    var configFile: URL?

    static func parse(_ arguments: [String]) -> LaunchOptions {
        var options = LaunchOptions()
        let args = Array(arguments.dropFirst())
        var index = 0
        while index < args.count {
            let argument = args[index]
            switch argument {
            case "--ui-test":
                options.uiTestPreview = true
            case "--ui-test-argument":
                if index + 1 < args.count {
                    options.uiTestArgument = args[index + 1]
                    index += 1
                }
            case "--ui-test-file":
                if index + 1 < args.count {
                    options.uiTestFile = args[index + 1]
                    index += 1
                }
            case "--config":
                if index + 1 < args.count {
                    options.configFile = Self.fileURL(args[index + 1])
                    index += 1
                }
            default:
                break
            }
            index += 1
        }
        if !options.uiTestPreview {
            options.uiTestArgument = nil
            options.uiTestFile = nil
        }
        return options
    }

    private static func fileURL(_ path: String) -> URL {
        let expanded = (path as NSString).expandingTildeInPath
        if expanded.hasPrefix("/") {
            return URL(fileURLWithPath: expanded).standardizedFileURL
        }
        let base = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        return base.appendingPathComponent(expanded).standardizedFileURL
    }
}
