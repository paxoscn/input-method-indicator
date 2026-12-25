# Input Method Indicator

macOS 菜单栏小工具：检测当前输入法（Text Input Source），并在鼠标指针旁显示配置好的图案。

![Input Method Indicator：鼠标旁的中国龙徽章提示当前是中文输入法](screenshot.png)

📖 **[用户简介与安装说明](INTRODUCTION.md)**（含下载与安装步骤） · ⬇️ **[下载最新版本](https://github.com/paxoscn/input-method-indicator/releases/latest)**

默认配置采用「英文白名单 + 兜底通配」：

- `com.apple.keylayout.ABC`、`com.apple.keylayout.British` → 🇬🇧
- `com.apple.keylayout.US` → 🇺🇸
- 其他所有输入源（系统内置的简体拼音、双拼、五笔、注音、仓颉，以及鼠须管、搜狗、微信输入法等第三方中文输入法）→ 🐉
- 系统没有返回输入源 ID 时 → ⌨️

也就是说，只要当前不是英文键盘布局，指针旁就会显示中国龙图案，不需要逐一列举各个中文输入法的 ID。

菜单栏图标也会同步显示当前图案，打开菜单可以查看当前输入源 ID、暂停跟随、重新加载配置或打开配置文件。

## 特性

- **输入源检测**：使用与 [im-select](https://github.com/daipeihust/im-select) 相同的 Carbon TIS API，读取 `TISCopyCurrentKeyboardInputSource()` 的 `kTISPropertyInputSourceID`。
- **即时响应 + 兜底轮询**：监听系统分布式通知 `com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged` 即时切换，同时按 `pollInterval` 低频轮询，防止漏通知。
- **跟随指针的图案**：无边框、不抢焦点、鼠标穿透、置顶的透明浮层始终停在指针旁；靠近屏幕边缘时自动翻到指针另一侧。
- **可配置**：emoji/文字或本地图片（PNG/JPG/HEIC 等）、精确/前缀/后缀/包含/正则匹配以及 `any` 兜底通配、图案尺寸、偏移、圆形背景、默认图案。
- **配置热重载**：保存配置文件后自动生效；写错时保留上一份有效配置，并在菜单里显示错误提示。
- **无需特殊权限**：不需要辅助功能、输入监控或屏幕录制权限，也不联网。

## 工作原理与限制

- **检测**：读取当前输入源的稳定 ID（例如 `com.apple.keylayout.ABC`、`im.rime.inputmethod.Squirrel.Hans`）。
- **显示**：浮层是一个 `NSPanel`（`.borderless` + `.nonactivatingPanel`，`ignoresMouseEvents = true`）。应用以约 60 Hz 读取 `NSEvent.mouseLocation` 并移动浮层，因此不需要全局事件监听。
- **它不会替换系统箭头光标**，而是在指针旁显示跟随的徽章图案。
- **图案跟随的是系统输入源 ID**。如果输入法只是内部切换中英文而没有切换系统输入源（例如鼠须管 Squirrel 的 `ascii_mode`），系统报告的 ID 不变，图案也不会变。用 `--watch-input-source` 或菜单里的“复制当前输入源 ID”可以确认当前实际 ID。
- 输入源切换通过系统通知即时生效；配置文件热重载最多约 0.75 秒延迟。

## 下载安装

在 [Releases](https://github.com/paxoscn/input-method-indicator/releases) 页面下载最新的 `InputMethodIndicator-<版本>-macos-universal.zip`（`x86_64` + `arm64` 通用二进制，需要 macOS 11+），解压后把 `InputMethodIndicator.app` 放进「应用程序」并打开即可。

> 发布包使用本地 ad-hoc 签名，未经 Apple 公证。从浏览器下载后首次打开如果被 Gatekeeper 拦截，请在 Finder 中右键点击应用 → **打开**，或执行：
> `xattr -dr com.apple.quarantine /Applications/InputMethodIndicator.app`

## 环境要求

- macOS 11 及以上（已在 macOS 12.7 / Swift 5.6 上构建并实测）
- Xcode（Swift 5.6+）。如果 `xcode-select` 当前指向 Command Line Tools 而本机装有 Xcode，`scripts/build-app.sh` 会自动临时使用 `/Applications/Xcode.app/Contents/Developer` 的工具链，不改动全局设置；只装 Command Line Tools 时 SwiftPM 可能因缺少 `xctest` 无法构建，安装完整 Xcode 即可。

## 构建与运行

```bash
# 构建 release 版 build/InputMethodIndicator.app（本机架构）并做 ad-hoc 签名
./scripts/build-app.sh

# 构建 x86_64 + arm64 通用二进制（发布用）
./scripts/build-app.sh release universal

# 启动（LSUIElement，不显示 Dock 图标）
open build/InputMethodIndicator.app
```

只想运行不打包也可以：

```bash
swift run InputMethodIndicator --config ./config.example.json
```

首次启动时如果配置文件不存在，会自动创建默认配置：

```
~/Library/Application Support/InputMethodIndicator/config.json
```

退出：点击菜单栏图标 → **退出**。  
开机自启：在“系统设置 → 通用 → 登录项”里添加 `InputMethodIndicator.app`（应用本身不会偷偷写登录项）。

> 构建脚本会优先使用 Xcode 自带的工具链；如果你想手动执行 `swift build` / `swift test` 且遇到 `xctest` 找不到的错误，可以这样运行：
> `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`

## 配置

配置文件路径优先级：`--config <路径>` > 环境变量 `INPUT_METHOD_INDICATOR_CONFIG` > 默认路径。

### 顶层字段

| 字段 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `iconSize` | number | `28` | 图案尺寸（点），范围 12–128。开启背景时，返回的图片会额外包含透明阴影边距。 |
| `offset` | object | `{ "x": 14, "y": 12 }` | 徽章与指针热点的间距（点）。`x > 0` 在右侧，`x < 0` 在左侧；`y > 0` 在下方，`y < 0` 在上方。接近屏幕边缘时自动翻到另一侧，保证完整可见。 |
| `showBackground` | boolean | `true` | 是否绘制深色圆形背景、描边和阴影；`false` 时直接显示图案本身。 |
| `pollInterval` | number | `0.4` | 兜底轮询间隔（秒），范围 0.1–5。切换输入源的即时响应来自系统通知，不依赖这个间隔。 |
| `defaultIcon` | string | `"⌨️"` | 没有任何规则匹配时（包括系统未返回输入源 ID 时）显示的 emoji / 短文字。与 `defaultImage` 二选一。 |
| `defaultImage` | string | — | 默认图案使用图片文件。与 `defaultIcon` 二选一。 |
| `rules` | array | `[]` | 匹配规则，**自上而下取第一条匹配**。 |

### 规则字段

| 字段 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `inputSourceID` | string | 必填（`match: "any"` 时不需要） | 要匹配的输入源 ID（`match` 为 `regex` 时是正则表达式）。`match` 为 `any` 时此项可省略，即使填写也会被忽略。 |
| `match` | string | `"exact"` | 匹配方式：`exact`、`prefix`、`suffix`、`contains`、`regex`、`any`。`regex` 默认在字符串中搜索，整串匹配请写 `^...$`；`any` 匹配任何非空输入源 ID，适合放在规则末尾做兜底通配。 |
| `icon` | string | 与 `image` 二选一 | emoji 或短文字作为图案。 |
| `image` | string | 与 `icon` 二选一 | 图片路径（PNG、JPG、TIFF、HEIC、ICNS 等 `NSImage` 支持的格式）。绝对路径和 `~` 按原样解析；相对路径相对于**配置文件所在目录**。 |
| `label` | string | 可选 | 菜单中“当前图案”显示的名称，例如 `"Rime 简体"`。不填则显示图案文字或图片文件名。 |

### 默认配置与完整示例

首次启动自动生成的配置就是「英文白名单 + 一条 `any` 兜底规则」：

```json
{
  "defaultIcon": "⌨️",
  "rules": [
    { "inputSourceID": "com.apple.keylayout.ABC", "icon": "🇬🇧", "label": "English (ABC)" },
    { "inputSourceID": "com.apple.keylayout.British", "icon": "🇬🇧", "label": "English (British)" },
    { "inputSourceID": "com.apple.keylayout.US", "icon": "🇺🇸", "label": "English (US)" },
    { "match": "any", "icon": "🐉", "label": "中文 / 其他非英文输入" }
  ]
}
```

仓库里的 [`config.example.json`](config.example.json) 在此基础上演示了如何为特定输入法加更细的规则（精确规则必须放在 `any` 兜底规则之前）：

```json
{
  "iconSize": 28,
  "offset": { "x": 14, "y": 12 },
  "showBackground": true,
  "pollInterval": 0.4,
  "defaultIcon": "⌨️",
  "rules": [
    { "inputSourceID": "com.apple.keylayout.ABC", "icon": "🇬🇧", "label": "English (ABC)" },
    { "inputSourceID": "com.apple.keylayout.British", "icon": "🇬🇧", "label": "English (British)" },
    { "inputSourceID": "com.apple.keylayout.US", "icon": "🇺🇸", "label": "English (US)" },
    { "inputSourceID": "im.rime.inputmethod.Squirrel.Hans", "icon": "🐉", "label": "Rime 简体" },
    { "inputSourceID": "com.apple.inputmethod.SCIM", "match": "prefix", "icon": "🀄", "label": "简体中文（系统）" },
    { "match": "any", "icon": "🐉", "label": "中文 / 其他非英文输入" }
  ]
}
```

图片和正则的写法示例（放在你自己的配置里）：

```json
{
  "rules": [
    {
      "inputSourceID": "im.rime.inputmethod.Squirrel.Hans",
      "image": "icons/rime.png",
      "label": "Rime 简体"
    },
    {
      "inputSourceID": "im\\.rime\\.inputmethod\\.Squirrel\\..*",
      "match": "regex",
      "icon": "🐲",
      "label": "其他 Rime 模式"
    },
    {
      "inputSourceID": "com.apple.inputmethod.SCIM",
      "match": "prefix",
      "icon": "🀄",
      "label": "简体中文（系统）"
    },
    { "match": "any", "icon": "🐉", "label": "其他非英文输入" }
  ]
}
```

上面的 `icons/rime.png` 相对于配置文件所在目录解析。规则按顺序匹配，所以要把更精确的规则放在更宽泛的规则前面；`any` 兜底规则如果放在最前面，会让后面的规则全部失效。如果你用到了其他英文键盘布局（例如澳大利亚、加拿大、Dvorak 等），也请把它们加在 `any` 规则之前，否则会被归入非英文图案。

### 热重载与错误处理

- 应用每约 0.75 秒检查配置文件指纹（修改时间、大小、inode），保存后自动重新加载。
- 新配置无效时（JSON 写错、图片不存在、字段缺失等），**继续使用上一份有效配置**，菜单顶部会显示 `⚠️` 错误；修正并保存后错误自动消失。
- 配置文件被删除时会自动重新生成默认配置。
- 如果规则里的图片文件存在但无法解码，会按“规则图案 → 默认图案 → ⌨️”的顺序回退，并在菜单中提示。

## 命令行用法

除了托盘模式，程序还提供了一些调试/发现用子命令：

```bash
BIN=.build/debug/InputMethodIndicator
# 或者使用构建好的 app 内二进制：
# BIN=build/InputMethodIndicator.app/Contents/MacOS/InputMethodIndicator

$BIN --print-input-source          # 打印当前输入源 ID
$BIN --watch-input-source          # 持续打印输入源 ID 变化（Ctrl-C 退出）
$BIN --list-input-sources          # 列出所有已启用的输入源 ID
$BIN --print-config-path           # 打印实际使用的配置文件路径
$BIN --config ./config.example.json --check-config
$BIN --config ./config.example.json --render-preview /tmp/imi-preview
$BIN --help
```

- `--check-config`：校验配置并打印所有规则，出错时以非零状态退出并给出具体原因。
- `--render-preview <目录>`：把默认图案和每条规则的图案渲染成 PNG，方便在不启动托盘的情况下检查图片和效果。
- 给托盘程序指定配置：`open build/InputMethodIndicator.app --args --config /path/to/config.json`，或直接运行 `InputMethodIndicator --config /path/to/config.json`。

### 常见输入源 ID

以 `--list-input-sources` 在本机的实际输出为准，例如：

| 输入源 | ID |
| --- | --- |
| ABC | `com.apple.keylayout.ABC` |
| U.S. | `com.apple.keylayout.US` |
| British | `com.apple.keylayout.British` |
| 鼠须管 Rime 简体 | `im.rime.inputmethod.Squirrel.Hans` |
| 鼠须管 Rime 繁体 | `im.rime.inputmethod.Squirrel.Hant` |
| 简体拼音 | `com.apple.inputmethod.SCIM.ITABC` |
| 简体双拼 | `com.apple.inputmethod.SCIM.Shuangpin` |
| 简体五笔 | `com.apple.inputmethod.SCIM.WBX` |
| 简体笔画 | `com.apple.inputmethod.SCIM.WBH` |

系统内置的繁体/粤语中文输入法还有：`com.apple.inputmethod.TCIM.Pinyin`、`TCIM.Shuangpin`、`TCIM.Zhuyin`、`TCIM.ZhuyinEten`、`TCIM.Cangjie`、`TCIM.Jianyi`、`TCIM.WBH`，以及 `com.apple.inputmethod.TYIM.Cangjie`、`TYIM.Sucheng`、`TYIM.Stroke`（前缀均为 `com.apple.inputmethod.`）。默认配置里的 `any` 兜底规则会自动覆盖以上所有输入法以及第三方中文输入法，通常不需要单独配置。

## 项目结构

```
Package.swift
Sources/
  InputMethodIndicatorCore/      # 可测试的核心逻辑
    InputSource.swift            #   TIS 输入源读取与变化监听
    IndicatorConfig.swift        #   配置解析、校验、规则匹配、默认配置
    BadgeLayout.swift            #   徽章相对指针的定位与靠边翻转
    IconRenderer.swift           #   emoji/文字/图片 → 圆形徽章图片
  InputMethodIndicator/          # 托盘应用与命令行入口
    main.swift                   #   参数解析、CLI 子命令、启动 NSApplication
    AppDelegate.swift            #   菜单栏图标、菜单、输入源/配置联动
    ConfigStore.swift            #   配置自动创建、热重载、错误保留
    CursorBadgeController.swift  #   跟随指针的透明浮层
Tests/InputMethodIndicatorCoreTests/   # XCTest 单元测试
Resources/Info.plist
scripts/build-app.sh
config.example.json
LICENSE
```

## 测试

```bash
swift test
```

测试覆盖配置默认值与校验、六种匹配方式（含 `any` 兜底通配）、规则优先级、图片路径解析、徽章靠边翻转几何以及图标渲染。如果系统 `xcode-select` 指向 Command Line Tools 且缺少 `xctest`，请使用 Xcode 的工具链运行：

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

## 隐私

程序只读取当前输入源 ID 与本机配置文件，不访问网络，不记录按键，不安装登录项或后台服务，不需要辅助功能/输入监控/屏幕录制权限。

## 许可证

[MIT License](LICENSE) © 2026 Mergen
