# Margin for macOS 0.5.5

This update improves AI discussion loading and includes the Chinese input fix from 0.5.4.

- Saved reply text appears while Markdown and formulas load. Recent reply views are reused, and stalled rendering retries once while the text stays readable.
- Changing text size or color preserves the parsed reply. Older rendering results cannot replace newer content during rapid updates.
- The question box preserves active Chinese input when the interface refreshes.

Download [Margin-0.5.5-macOS-arm64.zip](https://github.com/Rosie1898/Margin/releases/download/v0.5.5/Margin-0.5.5-macOS-arm64.zip) for macOS 14 or later on Apple Silicon. Unzip it and move `Margin.app` into Applications. Node.js is included. The build number is 17, and `SHA256SUMS.txt` contains the archive checksum.

The app is ad-hoc signed and has not been notarized. Reading records and conversations use the existing local data directory.

Checks passed for Markdown and formulas, reply reuse and recovery, and Chinese input. Installed-app checks covered saved discussions, multiple turns, and expanded formula replies. The installed signature and all 82 bundle files matched the verified build.

[Windows 0.5.2 remains available from the previous release.](https://github.com/Rosie1898/Margin/releases/tag/v0.5.3)

本次更新改善 AI 讨论加载，并包含 0.5.4 的中文输入修复。

- Markdown 和公式加载时先显示已保存的回复文字。最近打开的回复视图会复用，排版卡住时自动重试一次，期间仍可阅读文字。
- 调整字号或颜色时保留已解析的回复。快速更新时，旧排版结果不会覆盖新内容。
- 界面刷新时保留提问框中正在选词的中文输入。

下载 [Margin-0.5.5-macOS-arm64.zip](https://github.com/Rosie1898/Margin/releases/download/v0.5.5/Margin-0.5.5-macOS-arm64.zip)，要求 macOS 14 或更新版本与 Apple Silicon。解压后将 `Margin.app` 放入“应用程序”。安装包包含 Node.js，构建号为 17，压缩包校验值见 `SHA256SUMS.txt`。

应用采用 ad-hoc 签名，尚未进行 Apple 公证。阅读记录和讨论沿用现有本地资料目录。

Markdown 与公式、回复复用与异常恢复、中文输入检查均已通过。已在安装后的应用中检查历史讨论、多轮问答和长公式回复。安装签名及全部 82 个应用文件均已校验。

[Windows 0.5.2 可继续从上次发布页面下载。](https://github.com/Rosie1898/Margin/releases/tag/v0.5.3)
