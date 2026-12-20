import Foundation

struct DesignLabLaunch: Equatable {
    let inputURL: URL
    let workURL: URL
    let outputURL: URL
}

struct LaunchOptions: Equatable {
    var designerMode = false
    var uiTestPreview = false
    var uiTestArgument: String?
    var uiTestFile: String?
    var configFile: URL?
    var designLab: DesignLabLaunch?
    var designLabError: String?

    static func parse(_ arguments: [String]) -> LaunchOptions {
        var options = LaunchOptions()
        let args = Array(arguments.dropFirst())
        var index = 0
        var labInput: URL?
        var labWork: URL?
        var labOutput: URL?
        var sawDesignLabFlag = false
        while index < args.count {
            let argument = args[index]
            switch argument {
            case "--designer":
                options.designerMode = true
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
                    options.configFile = fileURL(args[index + 1])
                    index += 1
                }
            case "--design-lab":
                sawDesignLabFlag = true
                if index + 1 < args.count {
                    labInput = fileURL(args[index + 1])
                    index += 1
                }
            case "--design-work":
                sawDesignLabFlag = true
                if index + 1 < args.count {
                    labWork = fileURL(args[index + 1])
                    index += 1
                }
            case "--design-output":
                sawDesignLabFlag = true
                if index + 1 < args.count {
                    labOutput = fileURL(args[index + 1])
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
        if let input = labInput, let work = labWork, let output = labOutput {
            options.designLab = DesignLabLaunch(inputURL: input, workURL: work, outputURL: output)
        } else if sawDesignLabFlag {
            options.designLabError = "--design-lab, --design-work, and --design-output must be passed together."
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
