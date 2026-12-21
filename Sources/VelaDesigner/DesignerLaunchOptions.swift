import Foundation

struct DesignerLaunchOptions: Equatable {
    var configFile: URL?

    static func parse(_ arguments: [String]) -> DesignerLaunchOptions {
        var options = DesignerLaunchOptions()
        let args = Array(arguments.dropFirst())
        var index = 0
        while index < args.count {
            let argument = args[index]
            switch argument {
            case "--config":
                if index + 1 < args.count {
                    options.configFile = fileURL(args[index + 1])
                    index += 1
                }
            default:
                break
            }
            index += 1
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
