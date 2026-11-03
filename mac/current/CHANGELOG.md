# Margin Changelog

## 0.5.5

Saved replies stay readable while Markdown and formulas load. Recent reply views are reused, and appearance changes preserve existing formula layout. Failed or stalled rendering retries once while keeping the reply text visible.

修复 AI 讨论加载时长时间空白的问题。排版完成前先显示可读文字，复用最近打开的回复视图，调整字号和颜色时保留已有排版。排版失败或卡住时自动重试一次，期间仍可阅读回复。

## 0.5.4

Fixed Chinese input in the question box. Interface refreshes now preserve active input-method composition until the text is confirmed.

修复提问框偶尔无法输入中文的问题。界面刷新时保留正在选词的输入法状态，确认后再同步文字。

## 0.5.3 / Windows 0.5.2

OCR language selection, themes, and personalization are now available in both applications. Mac Keychain labels follow the system language.

两端加入 OCR 语言选择、主题和个性化指令，Mac 钥匙串条目名称跟随系统语言。

[Current release notes / 本次发布说明](../../RELEASE_NOTES.md)

## 0.5.0 — 2026-10-23

### 中文

- 点击评论回到原文时保留横向位置，放大阅读时不再左右跳动。
- 新增 PDF 文内搜索：`⌘F` 打开，`⌘G` / `⌘⇧G` 切换下一处／上一处匹配；支持已有文字层和已完成 OCR 的页面。
- AI 回复使用随应用提供的 Markdown 与 KaTeX 组件排版公式，可离线显示，已保存的回复同样生效。
- 每轮提问可选择仅选中文字、划线所在页、前后各一页、指定页码或整份文档；选择随讨论保存，追问可调整，历史继续保留。
- 每轮参考最多 200 页、100,000 个 UTF-16 字符；缺少文字时提示运行本地 OCR，文字过多时提示缩小范围，不截断页面文字。

### English

- Returning to a passage from a comment preserves the horizontal reading position when zoomed in.
- Added PDF text search: `⌘F` opens search; `⌘G` / `⌘⇧G` moves to the next / previous match. Search covers existing text layers and pages with completed OCR.
- AI replies render Markdown and KaTeX formulas locally using bundled components, including while offline. Previously saved replies also use the new rendering.
- Each turn can use the selection, its page, the current and adjacent pages, custom pages, or the entire document. The choice is saved with the conversation and can change for follow-ups while preserving history.
- Each turn accepts up to 200 context pages and 100,000 UTF-16 characters. Pages without text prompt local OCR; longer text prompts a smaller range without truncating page text.

[中英双语发布说明 / Bilingual release notes](RELEASE_NOTES.md) · [GitHub Release](https://github.com/Rosie1898/Margin/releases/tag/v0.5.0)

## 0.4.0

首个公开版本，包含本地 OCR、文件夹浏览、高亮、评论和 ChatGPT 讨论。

First public release, with on-device OCR, folder browsing, highlights, comments, and ChatGPT conversations.

[中英双语发布说明 / Bilingual release notes](https://github.com/Rosie1898/Margin/blob/v0.4.0/RELEASE_NOTES.md) · [GitHub Release](https://github.com/Rosie1898/Margin/releases/tag/v0.4.0)
