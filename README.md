<div align="center">
  <img src="AppIcon.png" width="128" height="128" alt="Swiftnote++">
  <h1>Swiftnote++</h1>
  <p>A native Mac editor for code, notes, and large text files.</p>
  <p><b>English</b> · <a href="README.zh-CN.md">简体中文</a></p>
  <p><a href="https://github.com/ChensirJ/SwiftnotePlusPlus/releases/latest">Download</a> · <a href="#keys">Shortcuts</a> · <a href="#mcp">MCP</a> · <a href="#build">Build & test</a></p>
  <p>macOS 13+ &nbsp;·&nbsp; Apple Silicon &nbsp;·&nbsp; Swift / AppKit &nbsp;·&nbsp; v0.18</p>
  <p><a href="LICENSE"><img src="https://img.shields.io/badge/License-MITNC--1.1-red.svg" alt="License: MITNC-1.1"></a></p>
</div>

## About

Swiftnote++ is an independent Swift implementation inspired by [Notepad++](https://github.com/notepad-plus-plus/notepad-plus-plus). It uses AppKit documents, TextKit layout, native tabs, and the macOS undo manager. It does not run the Windows application or load its plug-ins.

Use Command shortcuts in one tab, Vim motions in another, and Emacs editing commands in a third. Syntax highlighting is independent of the keymap. A built-in MCP server can expose a single file to a client you choose. Launching the editor normally shares nothing.

![Swiftnote++ showing a Swift file, folder sidebar and local completion](Swiftnote-en.png)

*Native AppKit test window with sample Swift code.* English is the default. Choose **Swiftnote++ → Interface Language / 界面语言 → 简体中文**, then quit and reopen. System dialogs follow macOS.

## Install

1. Download the **macOS arm64 ZIP** and **SHA256SUMS.txt** from the [same release](https://github.com/ChensirJ/SwiftnotePlusPlus/releases/latest).
2. In the download directory, run `shasum -a 256 -c SHA256SUMS.txt`. The archive should report `OK`.
3. Save your work and quit the previous version. Unzip and move **Swiftnote++.app** to Applications.

> The current build is ad hoc signed, not notarized by Apple. macOS may prevent a downloaded build from opening. You can also [build locally](#build). Test large or important edits on a copy first.

## Try it in a minute

1. Open a folder with **⌥⌘O**. Expand a directory and double-click a file to open it in a tab. Use **⇧⌘P** to jump to a declaration by name.
2. Select a word and press **⌘D** twice. Type once to change three occurrences. **⌘Z** undoes the batch.
3. Type the first few characters of an identifier at the end of a word and press **⌥/**. Choose with the arrow keys, accept with Tab or Return, or dismiss with Esc.

![Local completion / 本地代码补全](CompletionPreview.png)

Completion ranks nearby names and language keywords. It reads at most 65,536 UTF-16 units on either side of the caret within the current page. Automatic suggestions are optional. This is lexical completion, not a language server.

<a id="keys"></a>
## Keyboard guide

| Action | Keys |
|---|---|
| New · Open · Save · Save As · Close | ⌘N · ⌘O · ⌘S · ⇧⌘S · ⌘W |
| Find · Replace · Go to line | ⌘F · ⌘R · ⌘L |
| Advanced search · Search folder | ⌥⌘F · ⇧⌘F |
| Toggle sidebar · Wrap · Line numbers | ⌃⌘S · ⌥⌘W · ⌥⌘L |
| Duplicate · Delete · Join lines | ⇧⌘D · ⇧⌘K · ⇧⌘J |
| Move lines · Toggle comment | ⌥⌘↑ / ↓ · ⌘/ |
| Next occurrence · All occurrences | ⌘D · ⌃⌘G |
| Jump to matching bracket · Select pair | ⌃⌘M · ⇧⌃⌘M |
| Fold or unfold · Expand all | ⌃⌘[ · ⌃⌘] |
| Toggle bookmark · Next · Previous | ⌘B · ⌥⌘B · ⇧⌥⌘B |
| Record or stop · Replay macro | ⌃⌘R · ⇧⌘R |
| Save session · Load session | ⌥⌘S · ⌃⌘O |

### Three keymaps, one editor

- **macOS · ⌥⌘1** — Option-click to add carets. Esc returns to a single caret. IME composition also returns to one caret.
- **Vim · ⌥⌘2** — Try `ciw`, `di(`, `2d2w`, `%`, `gg`, `G`, `v`, `V`, `za`, `qa` and `@a`. In Insert mode, Ctrl-N/P cycles completions. The colon prompt supports `w`, `q`, `wq`, line numbers and `sort`.
- **Emacs · ⌥⌘3** — Control is C, Option is M. Use `C-a/e`, `M-f/b`, `C-k`, `C-y`, `M-y`, `C-M-f/b`, `C-x C-s` and `C-x (` / `C-x )` / `C-x e`.

The editor highlights Swift, Python, JavaScript/TypeScript, C/C++, JSON, shell, SQL, Vimscript and Emacs Lisp. The keymaps implement selected editing commands, not full Vim or Emacs runtimes. Configuration scripts are not executed.

## Editing and search

- **Search:** literal text, escaped newlines and tabs, or ICU regular expressions with captures such as `$1`. Folder searches accept globs like `*.swift;*.md`. The first 5,000 matches are listed. Bulk replacement is confined to one document or selection and requires confirmation.
- **Formatting:** sort naturally, reverse lines, remove duplicates, trim spaces and switch indentation between tabs and 2, 4 or 8 spaces. UTF-8 with or without BOM, BOM-marked UTF-16 LE/BE, LF, CRLF and CR are supported.
- **Sessions:** save paths, selections, bookmarks, keymaps and view settings to `.snworkspace`. Unsaved or shared documents are excluded. Session restore is optional, not a backup.
- **Macros:** preview and load [the example](Source/Examples/Comment.snmacro) in macOS mode. Replay inserts `// ` at the caret. Macro files contain typed text in plain text. Review before replaying.

<a id="mcp"></a>
## Model Context Protocol

For a read-only snapshot, point your MCP client at the executable inside the app. Replace both paths below with absolute paths on your Mac.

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

- **`--mcp`** reads one file at startup. Restart the server to refresh the snapshot. Use `read_lines` for numbered previews, `read_range` for exact text and `document_symbols` for declarations.
- **`--mcp-editor`** opens a separate editor process. A trusted client can read unsaved edits. Select text, call `get_selection`, then provide the returned token, exact original text as `expected`, and replacement `text` to `replace_selection`. Changing the selection or document invalidates the token. Undo with ⌘Z; save manually with ⌘S.
- Both modes use stdio and accept one regular text file up to 32 MiB. No tool accepts another path or saves to disk. Stop sharing from the File menu.

## Large files and performance

Files of 64 MiB or more open in pages of about 512 KiB. Jump with **⌥⌘J** or move with **⌥⌘[ / ]**. Edits survive page switches, but undo history does not. All-pages literal and escaped searches can cross boundaries; regex matches cannot. This is paged editing, not continuous scrolling.

[One v0.12 run](gigabyte-test.txt) searched 2,048 pages of a 1 GiB repeated ASCII file for a single unsaved change in **699 ms**. Peak process RSS was **111 MiB**. The test used an APFS clone, verified every saved byte, then reopened the file. This is a reproducible workload, not a general speed guarantee.

<a id="build"></a>
## Build and test

On a Mac with Xcode Command Line Tools, quit any previous build and run from the repository root:

```bash
bash Source/build.sh
bash Source/check.sh
open './Swiftnote++.app'
```

The scripts invoke Swift directly and use system frameworks. The [test summary](verification.txt) covers editor behavior, search, paging, macros and both MCP modes. For the optional large-file test, reserve at least 4 GiB of temporary disk space and run `SWIFTNOTE_GB_TEST=1 bash Source/check.sh`.

**Source map** · [App menus](Source/main.swift) · [Editor](Source/Editor.swift) · [Paging](Source/PagedFile.swift) · [MCP](Source/MCP.swift) · [Tests](Source/Tests) · [Icon artwork](Source/Artwork/Icon.swift)

## License

This project is licensed under the [MIT + No Capture License (MITNC-1.1)](LICENSE) (`SPDX-License-Identifier: LicenseRef-MITNC-1.1`), a source-available license (not OSI open source).
