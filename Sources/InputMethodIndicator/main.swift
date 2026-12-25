import AppKit
import Darwin
import Foundation
import InputMethodIndicatorCore

private let usageText = """
Input Method Indicator — 在鼠标指针旁显示当前输入法对应的图案

用法：
  InputMethodIndicator [选项]

选项：
  --config <路径>          使用指定的配置文件
                           （默认：~/Library/Application Support/InputMethodIndicator/config.json）
  --print-input-source     打印当前输入法 ID 后退出
  --watch-input-source     持续打印输入法 ID 的变化（Ctrl-C 退出）
  --list-input-sources     列出系统所有已启用的输入源 ID
  --print-config-path      打印实际使用的配置文件路径
  --check-config           校验配置文件并打印匹配规则
  --render-preview <目录>  把配置中的图案渲染成 PNG 到指定目录，便于检查效果
  -h, --help               显示本帮助

不带选项运行时启动菜单栏托盘程序。
"""

private struct CLIError: Error {
    let message: String

    init(_ message: String) {
        self.message = message
    }
}

private enum CLIMode {
    case run
    case help
    case printInputSource
    case listInputSources
    case watchInputSources
    case printConfigPath
    case checkConfig
    case renderPreview(URL)
}

private struct LaunchOptions {
    var mode: CLIMode = .run
    var configPath: String?
}

// MARK: - Argument parsing and path resolution

private func parseArguments(_ arguments: [String]) throws -> LaunchOptions {
    var options = LaunchOptions()
    var wantsHelp = false
    var index = 0

    func requireValue(for flag: String) throws -> String {
        index += 1
        guard index < arguments.count else {
            throw CLIError("\(flag) 缺少参数")
        }
        let value = arguments[index].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            throw CLIError("\(flag) 的参数不能为空")
        }
        return value
    }

    while index < arguments.count {
        let argument = arguments[index]
        switch argument {
        case "-h", "--help":
            wantsHelp = true
        case "--config":
            options.configPath = try requireValue(for: "--config")
        case "--print-input-source":
            options.mode = .printInputSource
        case "--list-input-sources":
            options.mode = .listInputSources
        case "--watch-input-source":
            options.mode = .watchInputSources
        case "--print-config-path":
            options.mode = .printConfigPath
        case "--check-config":
            options.mode = .checkConfig
        case "--render-preview":
            let path = try requireValue(for: "--render-preview")
            options.mode = .renderPreview(resolveUserPath(path))
        default:
            if argument.hasPrefix("--config=") {
                let value = String(argument.dropFirst("--config=".count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty else { throw CLIError("--config 的参数不能为空") }
                options.configPath = value
            } else if argument.hasPrefix("--render-preview=") {
                let value = String(argument.dropFirst("--render-preview=".count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty else { throw CLIError("--render-preview 的参数不能为空") }
                options.mode = .renderPreview(resolveUserPath(value))
            } else {
                throw CLIError("未知参数：\(argument)")
            }
        }
        index += 1
    }

    if wantsHelp {
        options.mode = .help
    }
    return options
}

/// Resolves a user-supplied path against the current directory, expanding `~`.
private func resolveUserPath(_ path: String) -> URL {
    let expanded = (path as NSString).expandingTildeInPath
    if expanded.hasPrefix("/") {
        return URL(fileURLWithPath: expanded).standardizedFileURL
    }
    let currentDirectory = URL(
        fileURLWithPath: FileManager.default.currentDirectoryPath,
        isDirectory: true
    )
    return currentDirectory.appendingPathComponent(expanded).standardizedFileURL
}

private func resolveConfigURL(explicitPath: String?) -> URL {
    if let path = explicitPath {
        return resolveUserPath(path)
    }
    if let environmentPath = ProcessInfo.processInfo.environment["INPUT_METHOD_INDICATOR_CONFIG"],
       !environmentPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        return resolveUserPath(environmentPath)
    }
    let applicationSupport = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask)
        .first
        ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
            .appendingPathComponent("Library/Application Support", isDirectory: true)
    return applicationSupport
        .appendingPathComponent("InputMethodIndicator", isDirectory: true)
        .appendingPathComponent("config.json")
}

// MARK: - CLI commands

private func errorMessage(for error: Error) -> String {
    if let localized = error as? LocalizedError, let description = localized.errorDescription {
        return description
    }
    return error.localizedDescription
}

private func formatNumber(_ value: Double) -> String {
    value == value.rounded() ? String(Int(value)) : String(value)
}

private func describeIcon(_ icon: IconSpec) -> String {
    switch icon {
    case let .text(text):
        return "\"\(text)\""
    case let .image(url):
        return "image(\(url.path))"
    }
}

private func checkConfig(at url: URL) throws {
    guard FileManager.default.fileExists(atPath: url.path) else {
        throw ConfigError(
            "配置文件不存在：\(url.path)\n"
                + "提示：先运行一次 InputMethodIndicator 会自动生成默认配置，或复制 config.example.json 到该路径。"
        )
    }

    let config = try ConfigLoader.load(from: url)
    print("配置文件：\(url.path)  ✓ 有效")
    print(
        "图标大小：\(formatNumber(config.iconSize)) pt；"
            + "背景：\(config.showBackground ? "开" : "关")；"
            + "轮询间隔：\(formatNumber(config.pollInterval)) 秒"
    )
    print(
        "偏移：右 \(formatNumber(config.offset.x)) pt，"
            + "下 \(formatNumber(config.offset.y)) pt"
    )
    print("默认图案：\(describeIcon(config.defaultIcon))")

    if config.rules.isEmpty {
        print("匹配规则：无（始终显示默认图案）")
    } else {
        print("匹配规则（\(config.rules.count) 条，自上而下取第一条匹配）：")
        for (index, rule) in config.rules.enumerated() {
            let label = rule.label.map { "（\($0)）" } ?? ""
            let target = rule.match == .anySource
                ? "任何输入源"
                : "\(rule.inputSourceID)"
            print(
                "  \(index + 1). [\(rule.match.rawValue)] "
                    + "\(target) → \(describeIcon(rule.icon))\(label)"
            )
        }
    }
}

private func sanitizeFileName(_ text: String) -> String {
    let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
    let mapped = text.unicodeScalars.map { scalar -> Character in
        allowed.contains(scalar) ? Character(scalar) : "_"
    }
    let result = String(mapped.prefix(60))
    return result.isEmpty ? "rule" : result
}

private func renderPreview(configURL: URL, outputDirectory: URL) throws {
    let config = try ConfigLoader.load(from: configURL)
    do {
        try FileManager.default.createDirectory(
            at: outputDirectory,
            withIntermediateDirectories: true,
            attributes: nil
        )
    } catch {
        throw ConfigError("无法创建输出目录 \(outputDirectory.path)：\(error.localizedDescription)")
    }

    var entries: [(name: String, icon: IconSpec)] = [("00-default", config.defaultIcon)]
    for (index, rule) in config.rules.enumerated() {
        let number = String(format: "%02d", index + 1)
        let name = rule.match == .anySource ? "any" : rule.inputSourceID
        entries.append(("\(number)-\(sanitizeFileName(name))", rule.icon))
    }

    print("配置：\(configURL.path)")
    print("输出目录：\(outputDirectory.path)")

    let size = CGFloat(config.iconSize)
    var failures = 0
    for entry in entries {
        guard let image = IconRenderer.makeImage(
            for: entry.icon,
            size: size,
            showBackground: config.showBackground
        ) else {
            fputs("跳过（无法加载）：\(describeIcon(entry.icon))\n", stderr)
            failures += 1
            continue
        }
        let fileURL = outputDirectory.appendingPathComponent(entry.name + ".png")
        try IconRenderer.writePNG(image, to: fileURL)
        print("  \(describeIcon(entry.icon)) → \(fileURL.path)")
    }

    if failures > 0 {
        exit(1)
    }
}

private func watchInputSources() {
    let monitor = InputSourceMonitor(pollInterval: 0.4)
    monitor.onChange = { identifier in
        print(identifier ?? "<未知>")
        fflush(stdout)
    }
    monitor.start()
    withExtendedLifetime(monitor) {
        RunLoop.main.run()
    }
}

private func runApplication(configURL: URL) {
    let app = NSApplication.shared
    let delegate = AppDelegate(configURL: configURL)
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
    withExtendedLifetime(delegate) {}
}

// MARK: - Entry point

do {
    let options = try parseArguments(Array(CommandLine.arguments.dropFirst()))
    let configURL = resolveConfigURL(explicitPath: options.configPath)

    switch options.mode {
    case .help:
        print(usageText)
    case .printInputSource:
        if let identifier = InputSource.currentIdentifier() {
            print(identifier)
        } else {
            fputs("无法获取当前输入源\n", stderr)
            exit(1)
        }
    case .listInputSources:
        for identifier in InputSource.availableIdentifiers() {
            print(identifier)
        }
    case .watchInputSources:
        watchInputSources()
    case .printConfigPath:
        print(configURL.path)
    case .checkConfig:
        try checkConfig(at: configURL)
    case let .renderPreview(directory):
        try renderPreview(configURL: configURL, outputDirectory: directory)
    case .run:
        runApplication(configURL: configURL)
    }
} catch let error as CLIError {
    fputs("错误：\(error.message)\n\n\(usageText)\n", stderr)
    exit(2)
} catch {
    fputs("错误：\(errorMessage(for: error))\n", stderr)
    exit(1)
}
