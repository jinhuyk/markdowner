# markdowner

[한국어](README.md) · **简体中文** · [日本語](README.ja.md)

一款适用于 macOS 14 及以上版本的离线 Markdown 编辑器，支持实时预览、LaTeX 公式和 PDF 导出。

## 安装

从 [GitHub Releases](https://github.com/jinhuyk/markdowner/releases/latest) 下载 DMG，打开后将 **markdowner.app** 拖入 **应用程序**文件夹。支持 Apple 芯片和 Intel 芯片的 Mac。

发行版 DMG 尚未通过 Apple 公证，macOS 可能会阻止首次启动。[Apple 的应用打开指南](https://support.apple.com/zh-cn/102445)

通过应用菜单中的 **Check for Updates…** 检查新版本。选择 **Install and Relaunch** 后，Sparkle 会验证签名、安装更新并重新打开应用。

## 使用

- 用工具栏的 **Edit**、**Split** 和 **Preview** 切换编辑、并排和预览模式，也可调整缩放倍率。在并排模式中，拖动中间的分隔线即可调整宽度。
- 在 **Outline** 中点击标题可跳转到对应的源文本。在预览中点击段落或公式也可定位并选中对应的 Markdown。
- 在 **Insert** 中插入 H1–H6 标题、表格、列表、引用、代码块、链接、分隔线和公式。选择 **Table** 后可指定列数和正文行数。在表格内使用 Tab 和 Shift-Tab 在单元格之间移动。
- 选择文本后可用浮动菜单设置标题、粗体、斜体、链接、删除线和行内代码等格式。
- 点击窗口中的文档标题可以重命名。用 **Export PDF** 保存包含排版和 LaTeX 公式的 PDF。
- 使用 ⌘O 打开文档、⌘S 保存。在编辑器中，⌘B 加粗，⌘I 设置斜体，⌘K 插入链接。

## LaTeX 公式

使用 `$...$` 或 `\(...\)` 输入行内公式，使用 `$$...$$` 或 `\[...\]` 输入独立公式。应用通过 MathJax 离线渲染公式，支持 AMS 环境、矩阵和自定义宏等语法。代码块和行内代码保留原文。

## 构建

    ./build-app.sh
    open ".build/markdowner.app"

运行 `./package-dmg.sh` 可构建通用 DMG 并生成 SHA-256 校验文件。需要包含 macOS 26 或更新版本 SDK 的 Xcode Command Line Tools 或 Xcode。

## 许可证

markdowner 源代码采用 [MIT 许可证](LICENSE)。随应用发布的 markdown-it 14.2.0 和 MathJax 3.2.2 各自遵循其[许可证](Sources/MDView/Resources/Preview)。
应用也包含 Sparkle 更新框架及其[许可证](Assets/Sparkle.LICENSE)。
