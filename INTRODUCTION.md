# Input Method Indicator：鼠标旁一眼看清当前输入法

你有没有过这种时刻：在聊天框或编辑器里敲下一行字，才发现输入法还停留在中文（或英文），只好删掉重打？

**Input Method Indicator** 是一个常驻 macOS 菜单栏的小工具：它会在鼠标指针旁显示一枚小徽章，让你一眼就知道现在是什么输入法。

- 英文键盘（ABC / British）→ 🇬🇧，U.S. → 🇺🇸
- 其他所有输入法（系统拼音、双拼、五笔、注音、仓颉，以及鼠须管、搜狗、微信输入法等）→ 🐉
- 切换输入法时图案自动变化，菜单栏图标也会同步显示当前图案

徽章不抢焦点、不挡鼠标点击；靠近屏幕边缘时会自动翻到指针另一侧。

## 下载

前往 GitHub Releases 页面：

**https://github.com/paxoscn/input-method-indicator/releases/latest**

下载最新的 `InputMethodIndicator-<版本>-macos-universal.zip`（当前版本 1.0.1）。它同时支持 Intel 和 Apple Silicon，需要 macOS 11 及以上。

## 安装

1. 双击下载的 zip 解压，得到 `InputMethodIndicator.app`。
2. 把它拖进「应用程序」文件夹。
3. 打开应用。启动后不会出现 Dock 图标；菜单栏出现当前图案、鼠标旁出现跟随徽章，就表示它已经开始工作了。

**首次打开被系统拦截？** 应用使用本地签名、未经 Apple 公证，macOS 可能提示“无法验证开发者”。在 Finder 中右键点击应用 → **打开**，再确认一次即可；如果系统没有提供这个选项，请到「系统设置 → 隐私与安全性」页面底部点击「仍要打开」。也可以在终端执行：

```bash
xattr -dr com.apple.quarantine /Applications/InputMethodIndicator.app
```

应用不需要辅助功能、输入监控或屏幕录制权限，也不联网。

## 使用

- 点击菜单栏图标，可以查看当前输入源和图案、暂停/继续跟随、打开配置文件、退出。
- 首次启动会自动生成配置，默认配置已经覆盖常见情况，**无需任何设置**。
- 想换成自己的 emoji 或图片：点击菜单里的「打开配置文件」，保存后立即生效。配置文件位于 `~/Library/Application Support/InputMethodIndicator/config.json`。
- 开机自启：在「系统设置 → 通用 → 登录项」中添加 `InputMethodIndicator.app`。

## 常见问题

**为什么不是直接替换鼠标箭头？**
macOS 不允许普通应用干净地替换系统光标。Input Method Indicator 在指针旁显示一枚跟随的徽章，同样直观，而且不需要任何特殊权限。

**在鼠须管里按 Shift 切到英文，图案为什么不变？**
图案跟随的是 macOS 的“输入源”。如果鼠须管只是内部切换到 ASCII 模式、没有切回系统英文输入源，系统报告的输入源没有变化，图案也不会变。

**如何卸载？**
点击菜单栏图标 →「退出」，然后删除 `InputMethodIndicator.app` 即可；需要的话，再删除 `~/Library/Application Support/InputMethodIndicator` 目录。

---

更详细的配置说明和命令行用法见 [README.md](README.md)。本项目基于 [MIT License](LICENSE) 开源。
