import AppKit
import InputMethodIndicatorCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let configURL: URL

    private var statusItem: NSStatusItem!
    private var badgeController: CursorBadgeController!
    private var inputMonitor: InputSourceMonitor!
    private var configStore: ConfigStore!
    private var pointerTimer: Timer?

    private var lastConfigCheck: TimeInterval = 0
    private var currentInputSourceID: String?
    private var activeIcon: IconSpec?
    private var iconWarning: String?
    private var isPaused = false

    private var sourceMenuItem: NSMenuItem!
    private var patternMenuItem: NSMenuItem!
    private var copyIDMenuItem: NSMenuItem!
    private var errorMenuItem: NSMenuItem!
    private var pauseMenuItem: NSMenuItem!
    private var reloadMenuItem: NSMenuItem!
    private var openConfigMenuItem: NSMenuItem!
    private var quitMenuItem: NSMenuItem!

    init(configURL: URL) {
        self.configURL = configURL
        super.init()
    }

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        badgeController = CursorBadgeController()

        configStore = ConfigStore(url: configURL)
        configStore.loadInitial()

        let config = configStore.config
        badgeController.offset = CGPoint(
            x: CGFloat(config.offset.x),
            y: CGFloat(config.offset.y)
        )

        inputMonitor = InputSourceMonitor(pollInterval: config.pollInterval)
        inputMonitor.onChange = { [weak self] identifier in
            self?.currentInputSourceID = identifier
            self?.updateCurrentIndicator()
        }
        inputMonitor.start()
        refreshMenu()
        startPointerTimer()
    }

    func applicationWillTerminate(_ notification: Notification) {
        pointerTimer?.invalidate()
        pointerTimer = nil
        inputMonitor?.stop()
    }

    // MARK: - Pointer tracking and config hot reload

    private func startPointerTimer() {
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.handlePointerTick()
        }
        timer.tolerance = 0.004
        RunLoop.main.add(timer, forMode: .common)
        pointerTimer = timer
    }

    private func handlePointerTick() {
        badgeController.tick()

        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastConfigCheck >= 0.75 else { return }
        lastConfigCheck = now
        if configStore.reloadIfNeeded() {
            applyConfigSettings()
        }
    }

    /// Applies settings that come from the config (offset, polling, icon size,
    /// background, default icon) to the running UI.
    private func applyConfigSettings() {
        let config = configStore.config
        badgeController.offset = CGPoint(
            x: CGFloat(config.offset.x),
            y: CGFloat(config.offset.y)
        )
        inputMonitor.setPollInterval(config.pollInterval)
        updateCurrentIndicator()
    }

    // MARK: - Badge

    private func updateCurrentIndicator() {
        let config = configStore.config
        let badgeSize = CGFloat(config.iconSize)
        let preferredIcon = config.icon(for: currentInputSourceID)

        // Try the configured icon first, then the default icon, then ⌨️.
        var candidates: [IconSpec] = [preferredIcon]
        if preferredIcon != config.defaultIcon {
            candidates.append(config.defaultIcon)
        }
        candidates.append(.text("⌨️"))

        var chosenImage: NSImage?
        var chosenIcon: IconSpec?
        var warning: String?

        for (index, candidate) in candidates.enumerated() {
            guard let image = IconRenderer.makeImage(
                for: candidate,
                size: badgeSize,
                showBackground: config.showBackground
            ) else {
                continue
            }
            chosenImage = image
            chosenIcon = candidate
            if index > 0 {
                warning = "无法加载图案 \(Self.iconDisplayName(preferredIcon))，已改用 \(Self.iconDisplayName(candidate))"
            }
            break
        }

        if let image = chosenImage {
            activeIcon = chosenIcon
            iconWarning = warning
            badgeController.setImage(image)
        } else {
            activeIcon = nil
            iconWarning = "无法渲染当前图案"
        }

        refreshMenu()
    }

    // MARK: - Status item & menu

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            if let symbol = Self.keyboardSymbol() {
                button.image = symbol
                button.imagePosition = .imageOnly
            } else {
                button.title = "IM"
            }
            button.toolTip = "Input Method Indicator"
        }

        let menu = NSMenu()
        menu.autoenablesItems = false

        sourceMenuItem = Self.disabledItem("当前输入源：—")
        patternMenuItem = Self.disabledItem("当前图案：—")

        copyIDMenuItem = NSMenuItem(
            title: "复制当前输入源 ID",
            action: #selector(copySourceIdentifier),
            keyEquivalent: ""
        )
        copyIDMenuItem.target = self

        errorMenuItem = Self.disabledItem("")
        errorMenuItem.isHidden = true

        pauseMenuItem = NSMenuItem(
            title: "暂停跟随",
            action: #selector(togglePause),
            keyEquivalent: "p"
        )
        pauseMenuItem.target = self

        reloadMenuItem = NSMenuItem(
            title: "重新加载配置",
            action: #selector(reloadConfig),
            keyEquivalent: "r"
        )
        reloadMenuItem.target = self

        openConfigMenuItem = NSMenuItem(
            title: "打开配置文件",
            action: #selector(openConfig),
            keyEquivalent: ""
        )
        openConfigMenuItem.target = self

        quitMenuItem = NSMenuItem(
            title: "退出",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quitMenuItem.target = self

        menu.addItem(sourceMenuItem)
        menu.addItem(patternMenuItem)
        menu.addItem(copyIDMenuItem)
        menu.addItem(errorMenuItem)
        menu.addItem(.separator())
        menu.addItem(pauseMenuItem)
        menu.addItem(reloadMenuItem)
        menu.addItem(openConfigMenuItem)
        menu.addItem(.separator())
        menu.addItem(quitMenuItem)

        statusItem.menu = menu
    }

    private func refreshMenu() {
        guard statusItem != nil, configStore != nil else { return }
        let config = configStore.config

        sourceMenuItem.title = "当前输入源：\(currentInputSourceID ?? "未知")"
        copyIDMenuItem.isEnabled = currentInputSourceID != nil

        if let rule = config.matchedRule(for: currentInputSourceID) {
            patternMenuItem.title = "当前图案：\(Self.displayName(for: rule))"
        } else {
            patternMenuItem.title = "当前图案：默认（\(Self.iconDisplayName(config.defaultIcon))）"
        }

        if let icon = activeIcon,
           let preview = IconRenderer.makeImage(for: icon, size: 18, showBackground: false) {
            patternMenuItem.image = preview
        } else {
            patternMenuItem.image = nil
        }

        if let message = configStore.errorMessage ?? iconWarning {
            errorMenuItem.title = "⚠️ " + Self.truncated(message, limit: 72)
            errorMenuItem.toolTip = message
            errorMenuItem.isHidden = false
        } else {
            errorMenuItem.title = ""
            errorMenuItem.toolTip = nil
            errorMenuItem.isHidden = true
        }

        pauseMenuItem.title = isPaused ? "继续跟随" : "暂停跟随"

        if let button = statusItem.button {
            let menuBarImage = activeIcon.flatMap {
                IconRenderer.makeImage(for: $0, size: 20, showBackground: false)
            }
            if let image = menuBarImage ?? Self.keyboardSymbol() {
                button.image = image
                button.imagePosition = .imageOnly
                button.title = ""
            } else {
                button.image = nil
                button.title = "IM"
            }
            button.appearsDisabled = isPaused
            button.toolTip = tooltipText()
        }
    }

    private func tooltipText() -> String {
        var lines = ["Input Method Indicator"]
        lines.append("输入源：\(currentInputSourceID ?? "未知")")
        if let icon = activeIcon {
            lines.append("图案：\(Self.iconDisplayName(icon))")
        }
        if isPaused {
            lines.append("已暂停跟随")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Menu actions

    @objc private func togglePause() {
        isPaused.toggle()
        badgeController.setPaused(isPaused)
        refreshMenu()
    }

    @objc private func reloadConfig() {
        _ = configStore.reload(force: true)
        applyConfigSettings()
    }

    @objc private func openConfig() {
        if !FileManager.default.fileExists(atPath: configURL.path) {
            _ = configStore.loadInitial()
            applyConfigSettings()
        }

        if !NSWorkspace.shared.open(configURL) {
            let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
            if FileManager.default.fileExists(atPath: textEdit.path) {
                NSWorkspace.shared.open(
                    [configURL],
                    withApplicationAt: textEdit,
                    configuration: NSWorkspace.OpenConfiguration(),
                    completionHandler: nil
                )
            } else {
                NSSound.beep()
            }
        }
    }

    @objc private func copySourceIdentifier() {
        guard let identifier = currentInputSourceID else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(identifier, forType: .string)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: - Helpers

    private static func disabledItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private static func keyboardSymbol() -> NSImage? {
        guard let base = NSImage(
            systemSymbolName: "keyboard",
            accessibilityDescription: "Input Method Indicator"
        ) else {
            return nil
        }
        let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        let image = base.withSymbolConfiguration(configuration) ?? base
        image.isTemplate = true
        return image
    }

    private static func displayName(for rule: IndicatorRule) -> String {
        if let label = rule.label, !label.isEmpty {
            return label
        }
        return iconDisplayName(rule.icon)
    }

    private static func iconDisplayName(_ icon: IconSpec) -> String {
        switch icon {
        case let .text(text):
            return text
        case let .image(url):
            return url.lastPathComponent
        }
    }

    private static func truncated(_ message: String, limit: Int) -> String {
        guard message.count > limit else { return message }
        return String(message.prefix(limit)) + "…"
    }
}
