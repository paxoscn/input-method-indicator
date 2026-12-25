import Foundation

/// How a rule's `inputSourceID` is compared with the current input source ID.
///
/// `anySource` (JSON: `"any"`) matches every non-empty input source ID and
/// ignores `inputSourceID`, which makes it easy to write a catch-all rule at
/// the end of the list.
public enum MatchMode: String, CaseIterable, Equatable {
    case exact
    case prefix
    case suffix
    case contains
    case regex
    case anySource = "any"
}

/// The picture shown for an input source: an emoji/short text, or an image file.
public enum IconSpec: Equatable {
    case text(String)
    case image(URL)
}

/// Badge position relative to the mouse pointer, in points.
///
/// `x` is the gap to the right of the pointer hot spot and `y` is the gap
/// below it. Negative values place the badge on the opposite side. When the
/// preferred position would leave the screen the badge flips to the other side
/// of the pointer automatically.
public struct CursorOffset: Equatable {
    public var x: Double
    public var y: Double

    public init(x: Double = 14, y: Double = 12) {
        self.x = x
        self.y = y
    }
}

public struct IndicatorRule: Equatable {
    public var inputSourceID: String
    public var match: MatchMode
    public var icon: IconSpec
    public var label: String?

    public init(inputSourceID: String = "", match: MatchMode = .exact, icon: IconSpec, label: String? = nil) {
        self.inputSourceID = inputSourceID
        self.match = match
        self.icon = icon
        self.label = label
    }

    public func matches(_ identifier: String) -> Bool {
        switch match {
        case .exact:
            return identifier == inputSourceID
        case .prefix:
            return identifier.hasPrefix(inputSourceID)
        case .suffix:
            return identifier.hasSuffix(inputSourceID)
        case .contains:
            return identifier.contains(inputSourceID)
        case .regex:
            guard let regex = try? NSRegularExpression(pattern: inputSourceID) else {
                return false
            }
            let range = NSRange(identifier.startIndex..<identifier.endIndex, in: identifier)
            return regex.firstMatch(in: identifier, options: [], range: range) != nil
        case .anySource:
            return !identifier.isEmpty
        }
    }
}

public struct IndicatorConfig: Equatable {
    public var iconSize: Double
    public var offset: CursorOffset
    public var showBackground: Bool
    public var pollInterval: Double
    public var defaultIcon: IconSpec
    public var rules: [IndicatorRule]

    public init(
        iconSize: Double = 28,
        offset: CursorOffset = CursorOffset(),
        showBackground: Bool = true,
        pollInterval: Double = 0.4,
        defaultIcon: IconSpec = .text("⌨️"),
        rules: [IndicatorRule] = []
    ) {
        self.iconSize = iconSize
        self.offset = offset
        self.showBackground = showBackground
        self.pollInterval = pollInterval
        self.defaultIcon = defaultIcon
        self.rules = rules
    }

    /// First rule (in config order) matching `identifier`, if any.
    public func matchedRule(for identifier: String?) -> IndicatorRule? {
        guard let identifier = identifier, !identifier.isEmpty else { return nil }
        return rules.first { $0.matches(identifier) }
    }

    /// Icon to display for `identifier`, falling back to `defaultIcon`.
    public func icon(for identifier: String?) -> IconSpec {
        matchedRule(for: identifier)?.icon ?? defaultIcon
    }

    /// Config used when the user's file is missing or unreadable at startup.
    ///
    /// English layouts are whitelisted explicitly; every other input source
    /// (built-in Simplified/Traditional Chinese input methods, third-party
    /// Chinese IMEs, etc.) falls through to the catch-all dragon rule. That
    /// way new or third-party Chinese input methods never show up as English
    /// without having to maintain a list of their IDs.
    public static let builtinDefault = IndicatorConfig(
        iconSize: 28,
        offset: CursorOffset(x: 14, y: 12),
        showBackground: true,
        pollInterval: 0.4,
        defaultIcon: .text("⌨️"),
        rules: [
            IndicatorRule(
                inputSourceID: "com.apple.keylayout.ABC",
                icon: .text("🇬🇧"),
                label: "English (ABC)"
            ),
            IndicatorRule(
                inputSourceID: "com.apple.keylayout.British",
                icon: .text("🇬🇧"),
                label: "English (British)"
            ),
            IndicatorRule(
                inputSourceID: "com.apple.keylayout.US",
                icon: .text("🇺🇸"),
                label: "English (US)"
            ),
            IndicatorRule(
                match: .anySource,
                icon: .text("🐉"),
                label: "中文 / 其他非英文输入"
            )
        ]
    )

    /// Written to disk on first launch.
    public static let defaultJSON = """
    {
      "iconSize": 28,
      "offset": { "x": 14, "y": 12 },
      "showBackground": true,
      "pollInterval": 0.4,
      "defaultIcon": "⌨️",
      "rules": [
        {
          "inputSourceID": "com.apple.keylayout.ABC",
          "icon": "🇬🇧",
          "label": "English (ABC)"
        },
        {
          "inputSourceID": "com.apple.keylayout.British",
          "icon": "🇬🇧",
          "label": "English (British)"
        },
        {
          "inputSourceID": "com.apple.keylayout.US",
          "icon": "🇺🇸",
          "label": "English (US)"
        },
        {
          "match": "any",
          "icon": "🐉",
          "label": "中文 / 其他非英文输入"
        }
      ]
    }
    """
}

public struct ConfigError: Error, LocalizedError, Equatable {
    public let message: String

    public var errorDescription: String? { message }

    public init(_ message: String) {
        self.message = message
    }
}

public enum ConfigLoader {
    public static let iconSizeRange: ClosedRange<Double> = 12...128
    public static let offsetRange: ClosedRange<Double> = -512...512
    public static let pollIntervalRange: ClosedRange<Double> = 0.1...5.0

    /// Loads and validates a config file.
    public static func load(from url: URL) throws -> IndicatorConfig {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw ConfigError("无法读取配置文件 \(url.path)：\(error.localizedDescription)")
        }
        return try parse(data: data, baseURL: url.deletingLastPathComponent())
    }

    /// Parses and validates config JSON. `baseURL` is the directory that
    /// relative `image` / `defaultImage` paths are resolved against.
    public static func parse(
        data: Data,
        baseURL: URL,
        requireImagesExist: Bool = true
    ) throws -> IndicatorConfig {
        let raw: RawConfig
        do {
            raw = try JSONDecoder().decode(RawConfig.self, from: data)
        } catch let error as DecodingError {
            throw ConfigError("配置文件格式错误：\(describe(error))")
        } catch {
            throw ConfigError("无法解析配置文件：\(error.localizedDescription)")
        }
        return try buildConfig(from: raw, baseURL: baseURL, requireImagesExist: requireImagesExist)
    }

    /// Writes the bundled default config, creating parent directories as needed.
    public static func writeDefaultConfig(
        to url: URL,
        fileManager: FileManager = .default
    ) throws {
        do {
            try fileManager.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true,
                attributes: nil
            )
            try Data(IndicatorConfig.defaultJSON.utf8).write(to: url, options: .atomic)
        } catch {
            throw ConfigError("无法写入默认配置文件 \(url.path)：\(error.localizedDescription)")
        }
    }

    /// Resolves an image path from the config: absolute paths and `~` are used
    /// as-is, relative paths are relative to the config file's directory.
    public static func resolveImagePath(_ path: String, relativeTo baseURL: URL) -> URL {
        let expanded = (path as NSString).expandingTildeInPath
        if expanded.hasPrefix("/") {
            return URL(fileURLWithPath: expanded).standardizedFileURL
        }
        return baseURL.appendingPathComponent(expanded).standardizedFileURL
    }

    // MARK: - Validation

    private static func buildConfig(
        from raw: RawConfig,
        baseURL: URL,
        requireImagesExist: Bool
    ) throws -> IndicatorConfig {
        let iconSize = try validated(
            raw.iconSize ?? 28,
            name: "iconSize",
            range: iconSizeRange
        )
        let offsetX = try validated(
            raw.offset?.x ?? 14,
            name: "offset.x",
            range: offsetRange
        )
        let offsetY = try validated(
            raw.offset?.y ?? 12,
            name: "offset.y",
            range: offsetRange
        )
        let pollInterval = try validated(
            raw.pollInterval ?? 0.4,
            name: "pollInterval",
            range: pollIntervalRange
        )

        let defaultIcon = try resolveDefaultIcon(
            raw: raw,
            baseURL: baseURL,
            requireImagesExist: requireImagesExist
        )

        var rules: [IndicatorRule] = []
        for (index, rawRule) in (raw.rules ?? []).enumerated() {
            let path = "rules[\(index)]"
            let match = try resolveMatchMode(rawRule.match, path: path)

            let identifier: String
            if match == .anySource {
                // "any" matches every non-empty ID; inputSourceID is optional
                // and ignored if present.
                identifier = ""
            } else {
                guard let value = rawRule.inputSourceID?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !value.isEmpty else {
                    throw ConfigError("\(path) 缺少非空的 \"inputSourceID\"")
                }
                if match == .regex, (try? NSRegularExpression(pattern: value)) == nil {
                    throw ConfigError("\(path).inputSourceID 不是合法的正则表达式：\(value)")
                }
                identifier = value
            }

            let icon = try resolveRuleIcon(
                rawRule,
                path: path,
                baseURL: baseURL,
                requireImagesExist: requireImagesExist
            )
            let label = rawRule.label?.trimmingCharacters(in: .whitespacesAndNewlines)

            rules.append(
                IndicatorRule(
                    inputSourceID: identifier,
                    match: match,
                    icon: icon,
                    label: (label?.isEmpty ?? true) ? nil : label
                )
            )
        }

        return IndicatorConfig(
            iconSize: iconSize,
            offset: CursorOffset(x: offsetX, y: offsetY),
            showBackground: raw.showBackground ?? true,
            pollInterval: pollInterval,
            defaultIcon: defaultIcon,
            rules: rules
        )
    }

    private static func resolveDefaultIcon(
        raw: RawConfig,
        baseURL: URL,
        requireImagesExist: Bool
    ) throws -> IconSpec {
        switch (raw.defaultIcon, raw.defaultImage) {
        case let (icon?, nil):
            let text = icon.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                throw ConfigError("\"defaultIcon\" 不能为空")
            }
            return .text(text)
        case let (nil, image?):
            return try resolveImage(
                image,
                field: "defaultImage",
                baseURL: baseURL,
                requireExists: requireImagesExist
            )
        case (.some, .some):
            throw ConfigError("\"defaultIcon\" 和 \"defaultImage\" 只能填写一个")
        case (nil, nil):
            return .text("⌨️")
        }
    }

    private static func resolveMatchMode(
        _ rawValue: String?,
        path: String
    ) throws -> MatchMode {
        guard let rawValue = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawValue.isEmpty else {
            return .exact
        }
        guard let mode = MatchMode(rawValue: rawValue.lowercased()) else {
            let allowed = MatchMode.allCases.map(\.rawValue).joined(separator: "、")
            throw ConfigError("\(path).match 只能是 \(allowed)")
        }
        return mode
    }

    private static func resolveRuleIcon(
        _ rawRule: RawRule,
        path: String,
        baseURL: URL,
        requireImagesExist: Bool
    ) throws -> IconSpec {
        switch (rawRule.icon, rawRule.image) {
        case let (icon?, nil):
            let text = icon.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                throw ConfigError("\(path).icon 不能为空")
            }
            return .text(text)
        case let (nil, image?):
            return try resolveImage(
                image,
                field: "\(path).image",
                baseURL: baseURL,
                requireExists: requireImagesExist
            )
        case (.some, .some):
            throw ConfigError("\(path) 的 \"icon\" 和 \"image\" 只能填写一个")
        case (nil, nil):
            throw ConfigError("\(path) 需要提供 \"icon\"（emoji/文字）或 \"image\"（图片路径）")
        }
    }

    private static func resolveImage(
        _ rawPath: String,
        field: String,
        baseURL: URL,
        requireExists: Bool
    ) throws -> IconSpec {
        let path = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !path.isEmpty else {
            throw ConfigError("\(field) 不能为空")
        }
        let url = resolveImagePath(path, relativeTo: baseURL)
        if requireExists, !FileManager.default.fileExists(atPath: url.path) {
            throw ConfigError("\(field) 指向的图片不存在：\(url.path)")
        }
        return .image(url)
    }

    private static func validated(
        _ value: Double,
        name: String,
        range: ClosedRange<Double>
    ) throws -> Double {
        guard value.isFinite, range.contains(value) else {
            throw ConfigError(
                "\"\(name)\" 必须是 \(format(range.lowerBound)) 到 \(format(range.upperBound)) 之间的数字"
            )
        }
        return value
    }

    private static func format(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }

    private static func describe(_ error: DecodingError) -> String {
        func path(_ codingPath: [CodingKey]) -> String {
            var result = ""
            for key in codingPath {
                if let index = key.intValue {
                    result += "[\(index)]"
                } else {
                    result += result.isEmpty ? key.stringValue : ".\(key.stringValue)"
                }
            }
            return result
        }

        switch error {
        case let .keyNotFound(key, context):
            return "缺少字段 \"\(key.stringValue)\"（\(path(context.codingPath))）"
        case let .typeMismatch(_, context):
            return "字段类型不正确（\(path(context.codingPath))）"
        case let .valueNotFound(_, context):
            return "字段值缺失（\(path(context.codingPath))）"
        case let .dataCorrupted(context):
            let location = path(context.codingPath)
            let detail = context.debugDescription
            return location.isEmpty ? detail : "\(detail)（\(location)）"
        @unknown default:
            return error.localizedDescription
        }
    }

    // MARK: - Raw JSON shapes

    private struct RawConfig: Decodable {
        let iconSize: Double?
        let offset: RawOffset?
        let showBackground: Bool?
        let pollInterval: Double?
        let defaultIcon: String?
        let defaultImage: String?
        let rules: [RawRule]?
    }

    private struct RawOffset: Decodable {
        let x: Double?
        let y: Double?
    }

    private struct RawRule: Decodable {
        let inputSourceID: String?
        let icon: String?
        let image: String?
        let label: String?
        let match: String?
    }
}
