<div align="center">
  <img src="AppIcon.png" width="128" height="128" alt="Swiftnote++">
  <h1>Swiftnote++</h1>
  <p>为代码、笔记和大文本文件打造的原生 Mac 编辑器。</p>
  <p><a href="README.md">English</a> · <b>简体中文</b></p>
  <p><a href="https://github.com/ChensirJ/SwiftnotePlusPlus/releases/latest">下载最新版本</a> · <a href="#keys">快捷键</a> · <a href="#mcp">MCP</a> · <a href="#build">构建与测试</a></p>
  <p>macOS 13+ &nbsp;·&nbsp; Apple Silicon &nbsp;·&nbsp; Swift / AppKit &nbsp;·&nbsp; v0.18</p>
  <p><a href="LICENSE"><img src="https://img.shields.io/badge/License-MITNC--1.1-red.svg" alt="License: MITNC-1.1"></a></p>
</div>

## 项目介绍

Swiftnote++ 是一款受 [Notepad++](https://github.com/notepad-plus-plus/notepad-plus-plus) 启发、用 Swift 独立实现的编辑器。它使用 AppKit 文档模型、TextKit 排版、原生标签页和 macOS 撤销机制，不依赖 Windows 程序，也不能加载其插件。

可以在一个标签页中使用 Mac 快捷键，在另一个标签页使用 Vim 动作，再为第三个标签页选择 Emacs 键位。语法高亮与键位独立。内置 MCP 服务只向你选用的客户端提供指定文件，正常启动不共享任何文档。

![Swiftnote++ 简体中文界面：Swift 文件、文件夹侧边栏与本地补全](Swiftnote-zh.png)

*截图来自加载示例 Swift 代码的原生 AppKit 测试窗口。* 默认使用英文。在 **Swiftnote++ → Interface Language / 界面语言 → 简体中文** 中选择语言，退出并重新打开后生效。系统对话框跟随 macOS。

## 安装

1. 从[同一个发布版本](https://github.com/ChensirJ/SwiftnotePlusPlus/releases/latest)下载 **macOS arm64 ZIP** 和 **SHA256SUMS.txt**。
2. 在下载目录执行 `shasum -a 256 -c SHA256SUMS.txt`，确认压缩包显示 `OK`。
3. 保存正在编辑的内容并退出旧版本。解压后将 **Swiftnote++.app** 移入“应用程序”。

> 当前版本采用本地 ad hoc 签名，未通过 Apple 公证。macOS 可能阻止打开下载的应用。也可选择[本地构建](#build)。处理重要文件或批量修改时，建议先使用副本。

## 一分钟上手

1. 按 **⌥⌘O** 打开文件夹。展开目录，双击文件在标签页打开。按 **⇧⌘P** 输入名称，跳转到声明处。
2. 选中一个单词，再按两次 **⌘D**。一次输入即可修改三处，按 **⌘Z** 一次撤销。
3. 在单词末尾键入标识符的开头并按 **⌥/**。方向键选择，Tab 或回车接受，Esc 取消。

![Local completion / 本地代码补全](CompletionPreview.png)

补全优先展示附近的名称及语言关键字。取样范围为当前区块中光标前后各最多 65,536 个 UTF-16 单元，可选自动弹出。它按词法匹配，不依赖语言服务器。

<a id="keys"></a>
## 快捷键速查

| 操作 | 按键 |
|---|---|
| 新建 · 打开 · 保存 · 另存 · 关闭 | ⌘N · ⌘O · ⌘S · ⇧⌘S · ⌘W |
| 查找 · 替换 · 跳转到行 | ⌘F · ⌘R · ⌘L |
| 高级查找 · 搜索文件夹 | ⌥⌘F · ⇧⌘F |
| 侧边栏 · 自动换行 · 行号 | ⌃⌘S · ⌥⌘W · ⌥⌘L |
| 复制行 · 删除行 · 合并行 | ⇧⌘D · ⇧⌘K · ⇧⌘J |
| 移动行 · 切换注释 | ⌥⌘↑ / ↓ · ⌘/ |
| 追加下一匹配 · 选中全部匹配 | ⌘D · ⌃⌘G |
| 跳转配对括号 · 选中整个括号 | ⌃⌘M · ⇧⌃⌘M |
| 折叠或展开 · 全部展开 | ⌃⌘[ · ⌃⌘] |
| 切换书签 · 下一处 · 上一处 | ⌘B · ⌥⌘B · ⇧⌥⌘B |
| 开始或停止录制 · 回放宏 | ⌃⌘R · ⇧⌘R |
| 保存会话 · 载入会话 | ⌥⌘S · ⌃⌘O |

### 三种键位，一个编辑器

- **macOS · ⌥⌘1**：按住 Option 单击可增加光标。Esc 回到单光标。使用输入法组字时也会退回单光标。
- **Vim · ⌥⌘2**：支持 `ciw`、`di(`、`2d2w`、`%`、`gg`、`G`、`v`、`V`、`za`、`qa`、`@a` 等。插入模式用 Ctrl-N/P 切换候选。冒号命令支持 `w`、`q`、`wq`、行号和 `sort`。
- **Emacs · ⌥⌘3**：C 是 Control，M 是 Option。可用 `C-a/e`、`M-f/b`、`C-k`、`C-y`、`M-y`、`C-M-f/b`、`C-x C-s` 和 `C-x (` / `C-x )` / `C-x e`。

支持 Swift、Python、JavaScript/TypeScript、C/C++、JSON、Shell、SQL、Vimscript 和 Emacs Lisp 着色。键位实现常用编辑命令，并非完整 Vim 或 Emacs 运行时，不执行配置脚本。

## 编辑与查找

- **搜索**：支持普通文本、换行和制表符转义、ICU 正则和 `$1` 等捕获替换。文件夹可用 `*.swift;*.md` 等通配符。列表最多显示 5,000 项。全部替换仅作用于当前文档或选区，需确认。
- **格式**：自然排序、反转行序、去重、清理空白，缩进可用制表符或 2、4、8 个空格。支持 UTF-8（可选 BOM）、带 BOM 的 UTF-16 LE/BE 以及 LF、CRLF、CR。
- **会话**：用 `.snworkspace` 保存路径、选区、书签、键位和显示设置。未保存及共享中的文档会被跳过。自动恢复为可选项，不能替代备份。
- **宏**：用 macOS 键位预览并载入[示例宏](Source/Examples/Comment.snmacro)，手动回放会在光标处插入 `// `。宏文件明文保存键入的内容，回放前请检查。

<a id="mcp"></a>
## MCP 接入

如需只读快照，请让 MCP 客户端启动应用包内的可执行文件。请将以下两个路径改为 Mac 上的实际绝对路径。

```json
{
  "mcpServers": {
    "swiftnote": {
      "command": "/Applications/Swiftnote++.app/Contents/MacOS/Swiftnote++",
      "args": ["--mcp", "/absolute/path/to/example.swift"]
    }
  }
}
```

- **`--mcp`** 启动时读取一份文件，重启服务刷新快照。用 `read_lines` 查看带行号的预览、`read_range` 读取精确文本、`document_symbols` 定位声明。
- **`--mcp-editor`** 打开独立编辑器进程，受信任的客户端能看到未保存修改。选中文字后调用 `get_selection`，将返回的 token、原文 `expected` 和替换值 `text` 传给 `replace_selection`。移动选区或修改正文后令牌失效。用 ⌘Z 撤销，⌘S 手动保存。
- 两个模式均使用 stdio，只接受一个不超过 32 MiB 的普通文本文件。工具不能改读其他路径或写盘。可从文件菜单停止共享。

## 大文件与性能

64 MiB 及以上文件以约 512 KiB 的区块打开。用 **⌥⌘J** 跳转，**⌥⌘[ / ]** 切换。切换后编辑内容保留，但撤销栈会清空。所有区块搜索支持普通文本和扩展转义跨界匹配，正则不能跨界。当前是分块编辑，并非连续滚动。

[0.12 的单次测试](gigabyte-test.txt)使用 1 GiB 重复 ASCII 文件，在 2,048 个区块里搜索一处未保存修改，用时 **699 毫秒**，测试进程峰值常驻内存约 **111 MiB**。测试使用 APFS 克隆，保存后逐字节校验并重开。该结果仅代表这项负载。

<a id="build"></a>
## 构建与测试

在已安装 Xcode 命令行工具的 Mac 上退出旧版，然后在仓库根目录执行：

```bash
bash Source/build.sh
bash Source/check.sh
open './Swiftnote++.app'
```

构建脚本直接调用 Swift，使用系统框架。[测试摘要](verification.txt)覆盖编辑、搜索、分块、宏和两种 MCP 模式。可选大文件测试需至少 4 GiB 临时空间，执行 `SWIFTNOTE_GB_TEST=1 bash Source/check.sh`。

**源码导航** · [应用菜单](Source/main.swift) · [编辑器](Source/Editor.swift) · [大文件](Source/PagedFile.swift) · [MCP](Source/MCP.swift) · [测试](Source/Tests) · [图标绘制](Source/Artwork/Icon.swift)

## 许可证

本项目采用 [MIT + No Capture License (MITNC-1.1)](LICENSE)（`SPDX-License-Identifier: LicenseRef-MITNC-1.1`），属于源码可用协议（非 OSI 开源协议）。
