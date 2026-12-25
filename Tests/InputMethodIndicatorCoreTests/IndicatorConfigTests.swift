import XCTest
@testable import InputMethodIndicatorCore

final class IndicatorConfigTests: XCTestCase {
    private var temporaryDirectories: [URL] = []

    override func tearDown() {
        for directory in temporaryDirectories {
            try? FileManager.default.removeItem(at: directory)
        }
        temporaryDirectories.removeAll()
        super.tearDown()
    }

    private func makeTemporaryDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("InputMethodIndicatorTests-\(UUID().uuidString)", isDirectory: true)
        try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        temporaryDirectories.append(url)
        return url
    }

    private func parse(_ json: String, baseURL: URL? = nil, requireImagesExist: Bool = true) throws -> IndicatorConfig {
        let base = baseURL ?? makeTemporaryDirectory()
        return try ConfigLoader.parse(
            data: Data(json.utf8),
            baseURL: base,
            requireImagesExist: requireImagesExist
        )
    }

    private func assertConfigError(
        _ json: String,
        contains expectedFragment: String,
        baseURL: URL? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        do {
            _ = try parse(json, baseURL: baseURL)
            XCTFail("Expected config error containing \(expectedFragment)", file: file, line: line)
        } catch let error as ConfigError {
            XCTAssertTrue(
                error.message.contains(expectedFragment),
                "Error \"\(error.message)\" does not contain \"\(expectedFragment)\"",
                file: file,
                line: line
            )
        } catch {
            XCTFail("Unexpected error type: \(error)", file: file, line: line)
        }
    }

    // MARK: - Defaults

    func testBundledDefaultJSONMatchesBuiltinDefault() throws {
        let config = try parse(IndicatorConfig.defaultJSON)
        XCTAssertEqual(config, IndicatorConfig.builtinDefault)
    }

    func testDefaultsWhenOnlyRulesProvided() throws {
        let config = try parse(#"{"rules": []}"#)
        XCTAssertEqual(config.iconSize, 28)
        XCTAssertEqual(config.offset, CursorOffset(x: 14, y: 12))
        XCTAssertTrue(config.showBackground)
        XCTAssertEqual(config.pollInterval, 0.4)
        XCTAssertEqual(config.defaultIcon, .text("⌨️"))
        XCTAssertTrue(config.rules.isEmpty)
    }

    func testDefaultConfigMapsEnglishAndFallsBackToDragon() throws {
        let config = try parse(IndicatorConfig.defaultJSON)

        // English layouts are whitelisted before the catch-all rule.
        XCTAssertEqual(config.icon(for: "com.apple.keylayout.ABC"), .text("🇬🇧"))
        XCTAssertEqual(config.icon(for: "com.apple.keylayout.British"), .text("🇬🇧"))
        XCTAssertEqual(config.icon(for: "com.apple.keylayout.US"), .text("🇺🇸"))

        // Every non-English input source hits the catch-all dragon rule:
        // built-in Chinese IMEs, third-party IMEs, and other languages alike.
        let nonEnglishIDs = [
            "com.apple.inputmethod.SCIM.ITABC",
            "com.apple.inputmethod.SCIM.Shuangpin",
            "com.apple.inputmethod.SCIM.WBX",
            "com.apple.inputmethod.SCIM.WBH",
            "com.apple.inputmethod.TCIM.Zhuyin",
            "com.apple.inputmethod.TCIM.Cangjie",
            "com.apple.inputmethod.TYIM.Sucheng",
            "im.rime.inputmethod.Squirrel.Hans",
            "im.rime.inputmethod.Squirrel.Hant",
            "com.example.thirdparty.ChineseIME"
        ]
        for identifier in nonEnglishIDs {
            XCTAssertEqual(config.icon(for: identifier), .text("🐉"), identifier)
            XCTAssertEqual(config.matchedRule(for: identifier)?.label, "中文 / 其他非英文输入", identifier)
        }

        // With no identifier at all there is nothing to match, so fall back to
        // the neutral default icon.
        XCTAssertEqual(config.icon(for: nil), .text("⌨️"))
        XCTAssertEqual(config.icon(for: ""), .text("⌨️"))
        XCTAssertEqual(config.rules.last?.match, .anySource)
    }

    func testWriteDefaultConfigCreatesDirectoriesAndRoundTrips() throws {
        let directory = makeTemporaryDirectory()
        let url = directory
            .appendingPathComponent("nested", isDirectory: true)
            .appendingPathComponent("config.json")
        try ConfigLoader.writeDefaultConfig(to: url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        let loaded = try ConfigLoader.load(from: url)
        XCTAssertEqual(loaded, IndicatorConfig.builtinDefault)
    }

    // MARK: - Matching

    func testExactMatching() {
        let rule = IndicatorRule(inputSourceID: "com.apple.keylayout.ABC", icon: .text("🇬🇧"))
        XCTAssertTrue(rule.matches("com.apple.keylayout.ABC"))
        XCTAssertFalse(rule.matches("com.apple.keylayout.ABC-India"))
        XCTAssertFalse(rule.matches("abc"))
    }

    func testPrefixSuffixAndContainsMatching() {
        let prefix = IndicatorRule(
            inputSourceID: "im.rime.inputmethod.Squirrel",
            match: .prefix,
            icon: .text("🐉")
        )
        XCTAssertTrue(prefix.matches("im.rime.inputmethod.Squirrel.Hans"))
        XCTAssertTrue(prefix.matches("im.rime.inputmethod.Squirrel.Hant"))
        XCTAssertFalse(prefix.matches("com.apple.keylayout.ABC"))

        let suffix = IndicatorRule(inputSourceID: ".Hans", match: .suffix, icon: .text("🐉"))
        XCTAssertTrue(suffix.matches("im.rime.inputmethod.Squirrel.Hans"))
        XCTAssertFalse(suffix.matches("im.rime.inputmethod.Squirrel.Hant"))

        let contains = IndicatorRule(inputSourceID: "Squirrel", match: .contains, icon: .text("🐉"))
        XCTAssertTrue(contains.matches("im.rime.inputmethod.Squirrel.Hans"))
        XCTAssertFalse(contains.matches("com.apple.keylayout.ABC"))
    }

    func testRegexMatching() {
        let rule = IndicatorRule(
            inputSourceID: #"^im\.rime\.inputmethod\.Squirrel\.Hans$"#,
            match: .regex,
            icon: .text("🐉")
        )
        XCTAssertTrue(rule.matches("im.rime.inputmethod.Squirrel.Hans"))
        XCTAssertFalse(rule.matches("im.rime.inputmethod.Squirrel.Hans.Extra"))

        // NSRegularExpression searches anywhere unless anchored.
        let anywhere = IndicatorRule(inputSourceID: "Squirrel", match: .regex, icon: .text("🐉"))
        XCTAssertTrue(anywhere.matches("im.rime.inputmethod.Squirrel.Hans"))
    }

    func testFirstMatchingRuleWins() throws {
        let config = try parse(
            """
            {
              "defaultIcon": "⌨️",
              "rules": [
                { "inputSourceID": "im.rime.inputmethod.Squirrel", "match": "prefix", "icon": "🐉", "label": "Rime" },
                { "inputSourceID": "im.rime.inputmethod.Squirrel.Hans", "icon": "🀄", "label": "Exact Hans" }
              ]
            }
            """
        )

        // The prefix rule comes first, so it wins even though rule 2 is exact.
        let matched = config.matchedRule(for: "im.rime.inputmethod.Squirrel.Hans")
        XCTAssertEqual(matched?.icon, .text("🐉"))
        XCTAssertEqual(matched?.label, "Rime")
    }

    func testAnyMatchMode() throws {
        let config = try parse(
            """
            {
              "rules": [
                { "match": "any", "icon": "🐉", "label": "非英文输入" }
              ]
            }
            """
        )

        XCTAssertEqual(config.rules[0].match, .anySource)
        XCTAssertEqual(config.rules[0].inputSourceID, "")
        XCTAssertEqual(config.rules[0].icon, .text("🐉"))
        XCTAssertTrue(config.rules[0].matches("com.apple.inputmethod.SCIM.ITABC"))
        XCTAssertTrue(config.rules[0].matches("com.example.anything"))
        XCTAssertFalse(config.rules[0].matches(""))
        XCTAssertEqual(config.icon(for: "com.example.anything"), .text("🐉"))
        XCTAssertEqual(config.icon(for: nil), .text("⌨️"))
        XCTAssertEqual(config.icon(for: ""), .text("⌨️"))
    }

    func testAnyMatchModeIgnoresInputSourceIDAndIsCaseInsensitive() throws {
        let config = try parse(
            #"{"rules":[{"inputSourceID":"ignored","match":"ANY","icon":"A"}]}"#
        )
        XCTAssertEqual(config.rules[0].match, .anySource)
        XCTAssertEqual(config.rules[0].inputSourceID, "")
        XCTAssertTrue(config.rules[0].matches("com.apple.keylayout.ABC"))
    }

    func testCatchAllRuleHonorsRuleOrder() throws {
        let englishFirst = try parse(
            """
            {
              "rules": [
                { "inputSourceID": "com.apple.keylayout.ABC", "icon": "🇬🇧" },
                { "match": "any", "icon": "🐉", "label": "非英文" }
              ]
            }
            """
        )
        XCTAssertEqual(englishFirst.icon(for: "com.apple.keylayout.ABC"), .text("🇬🇧"))
        XCTAssertEqual(englishFirst.icon(for: "com.apple.inputmethod.SCIM.ITABC"), .text("🐉"))
        XCTAssertEqual(englishFirst.matchedRule(for: "com.apple.inputmethod.SCIM.ITABC")?.label, "非英文")

        // If a catch-all rule is placed first, it swallows every later rule.
        let catchAllFirst = try parse(
            """
            {
              "rules": [
                { "match": "any", "icon": "🐉" },
                { "inputSourceID": "com.apple.keylayout.ABC", "icon": "🇬🇧" }
              ]
            }
            """
        )
        XCTAssertEqual(catchAllFirst.icon(for: "com.apple.keylayout.ABC"), .text("🐉"))
    }

    func testRuleLabelAndTrimmedFields() throws {
        let config = try parse(
            """
            {
              "rules": [
                { "inputSourceID": "  com.apple.keylayout.ABC  ", "icon": "  🇬🇧  ", "label": "  English (ABC)  " },
                { "inputSourceID": "com.example.blank", "icon": "A", "label": "   " }
              ]
            }
            """
        )
        XCTAssertEqual(config.rules[0].inputSourceID, "com.apple.keylayout.ABC")
        XCTAssertEqual(config.rules[0].icon, .text("🇬🇧"))
        XCTAssertEqual(config.rules[0].label, "English (ABC)")
        XCTAssertNil(config.rules[1].label)
        XCTAssertEqual(config.rules[0].match, .exact)
    }

    // MARK: - Images

    func testRelativeImagePathsResolveAgainstConfigDirectory() throws {
        let directory = makeTemporaryDirectory()
        let iconsDirectory = directory.appendingPathComponent("icons", isDirectory: true)
        try FileManager.default.createDirectory(at: iconsDirectory, withIntermediateDirectories: true)
        let imageURL = iconsDirectory.appendingPathComponent("dragon.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: imageURL)

        let config = try parse(
            """
            {
              "defaultImage": "icons/dragon.png",
              "rules": [
                { "inputSourceID": "im.rime.inputmethod.Squirrel.Hans", "image": "icons/../icons/dragon.png" }
              ]
            }
            """,
            baseURL: directory
        )

        XCTAssertEqual(config.defaultIcon, .image(imageURL.standardizedFileURL))
        XCTAssertEqual(config.rules[0].icon, .image(imageURL.standardizedFileURL))
    }

    func testMissingImageFileIsRejected() {
        let directory = makeTemporaryDirectory()
        assertConfigError(
            #"{"rules": [{"inputSourceID": "abc", "image": "icons/missing.png"}]}"#,
            contains: "图片不存在",
            baseURL: directory
        )
        assertConfigError(
            #"{"defaultImage": "nope.png"}"#,
            contains: "图片不存在",
            baseURL: directory
        )
    }

    func testRequireImagesExistFalseStillResolvesPaths() throws {
        let directory = makeTemporaryDirectory()
        let config = try parse(
            #"{"rules": [{"inputSourceID": "abc", "image": "ghost.png"}]}"#,
            baseURL: directory,
            requireImagesExist: false
        )
        XCTAssertEqual(
            config.rules[0].icon,
            .image(directory.appendingPathComponent("ghost.png").standardizedFileURL)
        )
    }

    func testResolveImagePathHandlesAbsoluteRelativeAndTilde() {
        let base = URL(fileURLWithPath: "/tmp/config-dir", isDirectory: true)
        XCTAssertEqual(
            ConfigLoader.resolveImagePath("icons/dragon.png", relativeTo: base).path,
            "/tmp/config-dir/icons/dragon.png"
        )
        XCTAssertEqual(
            ConfigLoader.resolveImagePath("/opt/assets/dragon.png", relativeTo: base).path,
            "/opt/assets/dragon.png"
        )
        XCTAssertEqual(
            ConfigLoader.resolveImagePath("~/Pictures/dragon.png", relativeTo: base).path,
            (NSHomeDirectory() as NSString).appendingPathComponent("Pictures/dragon.png")
        )
    }

    // MARK: - Validation errors

    func testRuleNeedsExactlyOneOfIconOrImage() {
        assertConfigError(
            #"{"rules": [{"inputSourceID": "abc"}]}"#,
            contains: "需要提供"
        )
        assertConfigError(
            #"{"rules": [{"inputSourceID": "abc", "icon": "A", "image": "x.png"}]}"#,
            contains: "只能填写一个"
        )
        assertConfigError(
            #"{"rules": [{"inputSourceID": "abc", "icon": "   "}]}"#,
            contains: "icon 不能为空"
        )
    }

    func testDefaultIconAndImageAreMutuallyExclusive() {
        assertConfigError(
            #"{"defaultIcon": "A", "defaultImage": "x.png"}"#,
            contains: "只能填写一个"
        )
        assertConfigError(
            #"{"defaultIcon": "  "}"#,
            contains: "defaultIcon"
        )
    }

    func testRuleRequiresInputSourceID() {
        assertConfigError(
            #"{"rules": [{"icon": "A"}]}"#,
            contains: "inputSourceID"
        )
        assertConfigError(
            #"{"rules": [{"inputSourceID": "  ", "icon": "A"}]}"#,
            contains: "inputSourceID"
        )
    }

    func testInvalidMatchModeAndRegex() {
        assertConfigError(
            #"{"rules": [{"inputSourceID": "abc", "match": "glob", "icon": "A"}]}"#,
            contains: "match 只能是"
        )
        assertConfigError(
            #"{"rules": [{"inputSourceID": "abc", "match": "glob", "icon": "A"}]}"#,
            contains: "any"
        )
        assertConfigError(
            #"{"rules": [{"inputSourceID": "(", "match": "regex", "icon": "A"}]}"#,
            contains: "不是合法的正则表达式"
        )
    }

    func testNumericRangesAreValidated() {
        assertConfigError(#"{"iconSize": 4}"#, contains: "iconSize")
        assertConfigError(#"{"iconSize": 500}"#, contains: "iconSize")
        assertConfigError(#"{"pollInterval": 0}"#, contains: "pollInterval")
        assertConfigError(#"{"pollInterval": 60}"#, contains: "pollInterval")
        assertConfigError(#"{"offset": {"x": 1000, "y": 0}}"#, contains: "offset.x")
    }

    func testTypeErrorsIncludeFieldPath() {
        assertConfigError(#"{"iconSize": "big"}"#, contains: "iconSize")
        assertConfigError(#"{"rules": [{"inputSourceID": 42, "icon": "A"}]}"#, contains: "rules[0].inputSourceID")
        assertConfigError(#"{"rules": {}}"#, contains: "rules")
        assertConfigError("{ not valid json", contains: "配置文件")
    }

    func testLoadFromDiskReportsMissingFile() {
        let missing = makeTemporaryDirectory().appendingPathComponent("absent.json")
        XCTAssertThrowsError(try ConfigLoader.load(from: missing)) { error in
            XCTAssertTrue(error.localizedDescription.contains("无法读取配置文件"))
        }
    }
}
