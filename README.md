<div align="center">
  <img src="AppIcon.png" width="128" height="128" alt="Swiftnote++">
  <h1>Swiftnote++</h1>
  <p>A native Mac editor for code, notes, and large text files.</p>
  <p><b>English</b> · <a href="README.zh-CN.md">简体中文</a></p>
  <p><a href="https://github.com/ChensirJ/SwiftnotePlusPlus/releases/latest">Download</a> · <a href="#keys">Shortcuts</a> · <a href="#mcp">MCP</a> · <a href="#build">Build & test</a></p>
  <p>macOS 13+ &nbsp;·&nbsp; Apple Silicon &nbsp;·&nbsp; Swift / AppKit &nbsp;·&nbsp; v0.25.0</p>
  <p><a href="LICENSE"><img src="https://img.shields.io/badge/License-MITNC--1.1-red.svg" alt="License: MITNC-1.1"></a></p>
</div>

## About

Swiftnote++ is an independent Swift implementation inspired by [Notepad++](https://github.com/notepad-plus-plus/notepad-plus-plus). It uses AppKit documents, TextKit layout, native tabs, and the macOS undo manager. It does not run the Windows application or load its plug-ins.

Use Command shortcuts in one tab, Vim motions in another, and Emacs editing commands in a third. Syntax highlighting is independent of the keymap. A built-in MCP server can expose a single file to a client you choose. Launching the editor normally shares nothing.

![Swiftnote++ showing a Swift file, folder sidebar and local completion](Swiftnote-en.png)

*Native AppKit test window with sample Swift code.* English is the default. Choose **Swiftnote++ → Interface Language / 界面语言 → 简体中文**, then quit and reopen. System dialogs follow macOS.
## Live Markdown preview

Open [Notebook.md](Notebook.md) and press **⌃⌘V** or choose **View → Markdown Preview**. Edit the source on the left and read the formatted result on the right. Press the same shortcut to return to one pane.

![Native Markdown split preview](Markdown.png)

**Alerts:** Start a line with `> [!TIP]` and prefix each following line with `>` to keep it in the same panel. Choose from `NOTE`, `TIP`, `IMPORTANT`, `WARNING` and `CAUTION`. Fenced examples stay literal.

**Reading and copying code:** fenced blocks show a language label and a Copy button. Copy takes only the code, without the fence or label. Known languages such as Swift, Python and JavaScript get syntax colors. With auto-indent enabled, Return at the end of a Markdown item continues its bullet, number or task. Return on an empty item ends the list.

[Dark appearance](Markdown.png.dark.png)

**Task lists:** click a checkbox in the preview or press ⌘Return in the source to toggle a task. Select several lines to check all tasks, or clear them if all are checked. Nested tasks and numbered lists work too. Use `- [ ] `, `* [ ] ` or `+ [ ] ` markers. Fenced code stays unchanged. One ⌘Z undoes the batch; save with ⌘S.

**Navigate long notes:** the preview follows the top source line, accounting for headings, code fences and table rows. Option-click the preview to return to the start of the corresponding source line. For independent reading, uncheck **View → Preview Follows Source**. Navigation pauses during refresh.

**Print the formatted preview:** open the preview with ⌃⌘V, then choose **File → Print Markdown Preview…** (⌥⇧⌘P). Select **PDF → Save as PDF** in the print dialog. Printing the preview is disabled while it refreshes. ⌘P still prints the Markdown source. [Formatted PDF sample](MarkdownSample.pdf).

The native reader displays hash headings, single-line Setext headings, simple lists, task boxes, quotes, emphasis, inline code and fenced code. Links are styled but inactive. It does not fetch images or run HTML. Pipe tables support 2–16 columns, left/center/right alignment, escaped pipes and inline styles. Use the same column count in each row. The reader limits table layout to 2,048 cells; excess rows remain text. Math is not rendered. Preview is limited to non-paged documents of up to 262,144 UTF-16 units. Go to Symbol and MCP `document_symbols` both index hash and Setext headings outside code fences. Put `===` or `---` directly below a title for level 1 or 2. Leave a blank line before `---` for a divider. In Vim use `:set ft=md`.


## Install a published version

1. Download the **macOS arm64 ZIP** and **SHA256SUMS.txt** from the [same release](https://github.com/ChensirJ/SwiftnotePlusPlus/releases/latest).
2. In the download directory, run `grep 'macOS-arm64.zip$' SHA256SUMS.txt | shasum -a 256 -c -`. The archive should report `OK`.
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
| Duplicate Document · independent untitled copy with unsaved edits, encoding, line endings, syntax, bookmarks, selection and keymap. Not available for paged or MCP-shared documents. | ⌥⇧⌘D |
| Print · Print Selection | ⌘P · ⌥⌘P |
| Switch open documents · Show invisibles | ⌃⌘P · ⌥⌘. |
| Uppercase · Lowercase | ⇧⌘U · ⇧⌘L |
| Find · Replace · Go to line | ⌘F · ⌘R · ⌘L |
| Advanced search · Search folder | ⌥⌘F · ⇧⌘F |
| Toggle sidebar · Wrap · Line numbers | ⌃⌘S · ⌥⌘W · ⌥⌘L |
| Copy whole lines to clipboard · Cut whole lines | ⇧⌘C · ⇧⌘X |
| Duplicate · Delete · Join lines | ⇧⌘D · ⇧⌘K · ⇧⌘J |
| Move lines · Toggle comment | ⌥⌘↑ / ↓ · ⌘/ |
| Next occurrence · All occurrences | ⌘D · ⌃⌘G |
| Jump to matching bracket · Select pair | ⌃⌘M · ⇧⌃⌘M |
| Fold or unfold · Expand all | ⌃⌘[ · ⌃⌘] |
| Toggle bookmark · Next · Previous | ⌘B · ⌥⌘B · ⇧⌥⌘B |
| Record or stop · Replay macro | ⌃⌘R · ⇧⌘R |
| Save session · Load session | ⌥⌘S · ⌃⌘O |

**Whole-line clipboard commands:** With no selection, ⇧⌘C and ⇧⌘X use the current line. A selection ending at the start of the next line excludes that line. The clipboard keeps original line endings and does not add a newline to an unterminated last line. Cutting that last line also removes the preceding separator. Use ⌘Z to restore the text. These commands require a single selection in a non-paged document.

### Jump to an exact location

Press **⌘L**, use Vim **:** or press **M-g g** in Emacs mode. Enter `42` for line 42, `42:7` for line 42 column 7, or `+5` / `-3` for relative jumps. Lines and columns start at 1. Use `#120:8` to select 8 UTF-16 units at zero-based offset 120, or `#120` for just the caret. These match MCP search offsets for the same text revision. Columns count UTF-16 units, not display cells. Invalid positions and boundaries inside composed characters or CRLF are rejected. In paged mode use positions relative to the active block.

### Working with documents

Press **⌃⌘P** and type filename or directory fragments. Use ↑/↓ and Return to switch without losing your caret. File → Open Recent also lists closed files from macOS history.

![Document switcher / 文档切换](Switcher.png)

**Print or save a PDF:** use ⌘P, or ⌥⌘P for one selection. In the system dialog choose PDF → Save as PDF. The printable copy uses black monospaced text with wrapped lines, without editor overlays. Paged documents print the current block only. Limit: 2,097,152 UTF-16 units per job. [Three-page sample](PrintSample.pdf).

Select a whole identifier for visible matches, or toggle whitespace markers with ⌥⌘. Both settings are stored in sessions.

![Identifier matches / 同名高亮](Smart.png)

![Spaces and tabs / 空格与制表符](Invisibles.png)

### Three keymaps, one editor

- **macOS · ⌥⌘1** — Option-click to add carets. Esc returns to a single caret. IME composition also returns to one caret.
- **Vim · ⌥⌘2** — Try `ciw`, `di(`, `2d2w`, `%`, `gg`, `G`, `v`, `V`, `za`, `qa` and `@a`. In Insert mode, Ctrl-N/P cycles completions. The colon prompt supports `w`, `q`, `wq`, line numbers and `sort`.
- **Emacs · ⌥⌘3** — Control is C, Option is M. Use `C-a/e`, `M-f/b`, `C-k`, `C-y`, `M-y`, `C-M-f/b`, `C-x C-s` and `C-x (` / `C-x )` / `C-x e`.

[Vim :set options and Emacs transpose commands](Keymaps.md) · [Viewport timing](paint.txt)

The editor highlights Swift, Python, JavaScript/TypeScript, C/C++, JSON, shell, SQL, Java, Kotlin, Rust, Go, Lua, Ruby, Vimscript and Emacs Lisp. The keymaps implement selected editing commands, not full Vim or Emacs runtimes. Configuration scripts are not executed.

Syntax highlighting is independent of the editing mode. For example, open `init.el` with macOS shortcuts or use Emacs bindings in `.vimrc`. Emacs Lisp recognizes escaped character literals and radix numbers; Vimscript recognizes doubled quotes inside single-quoted strings and Vim9 declarations.

**Go to Symbol (⇧⌘P)** and MCP `document_symbols` use the same declaration index. In Vim9, jump to classes, interfaces, enums and methods. In Emacs Lisp, find aliases, faces, modes and named structures. The index recognizes declarations at the start of a line, not dynamically generated definitions.

## Editing and search

- **Search:** literal text, escaped newlines and tabs, or ICU regular expressions with captures such as `$1`. Folder searches accept globs like `*.swift;*.md`. The first 5,000 matches are listed. Bulk replacement is confined to one document or selection and requires confirmation.
- **Formatting:** sort naturally, reverse lines, remove duplicates, trim spaces and switch indentation between tabs and 2, 4 or 8 spaces. UTF-8 with or without BOM, BOM-marked UTF-16 LE/BE, LF, CRLF and CR are supported.
- **Indentation and encoding:** convert leading tabs and spaces at 2, 4 or 8 columns. BOM-marked UTF-32 LE/BE is also supported.
- **Bookmark filters:** mark lines with ⌘B or from search results. In Search, keep only bookmarked lines or remove them. ⌘Z restores text and bookmarks. Filtering is disabled in paged mode. Inversion supports up to 100,000 lines.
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
- **`document_statistics`** Get counts without returning text or paths: lines, words, grapheme clusters, non-whitespace characters, UTF-16 units and UTF-8 bytes. Counts use the same rules as the editor and are cached per revision. Pass `revision` to reject stale reads. UTF-8 size describes shared text, not necessarily the file on disk.
- **`document_info`** returns the current revision, mode, UTF-16 length, line count and final-newline flag, without text or paths. An empty file counts as one line. A final newline adds an empty line.
- **`resolve_position`** converts a 1-based line and UTF-16 column (default 1) into a zero-based offset. For example, pass `{"line":2,"column":5}`, then send the returned `offset` and `revision` to `read_context`. Columns inside a surrogate pair or past the insertion point at line end are rejected. A tab counts as one unit, not its display width.
- **`read_context`** takes the zero-based UTF-16 `offset` of a search match or symbol. Pass its `revision` to reject stale results. For example, `{"offset":9,"before":0,"after":1,"revision":"0"}` reads the hit line and the following line in a snapshot. Each side defaults to 3 lines (0–50). The result preserves line endings and includes the anchor line/column and returned span. For long lines, check `clippedBefore` and `clippedAfter`: the window is capped at 65,536 UTF-16 units.
- **`count_text`** Count non-overlapping literal matches in one request, without returning document text, paths or hit locations. For example, `{"query":"note","caseSensitive":false,"wholeWord":true}`. The result contains only `count`, `revision` and `totalUTF16`. An optional zero-based UTF-16 `offset` restricts counting to the remaining text. Pass the same revision to `search_text` when inspecting hits.
- **`search_text`** Search literal text, including line breaks. Matching is case-sensitive by default. Use `{"query":"note","caseSensitive":false,"wholeWord":true}` to find `Note` but skip `notebook` and `note_id`. The word boundaries match the editor’s Find panel. For the next page, pass `nextOffset` as `offset` and keep the query, options and revision unchanged. Use `read_context` to inspect a match.
- **`--mcp-editor`** opens a separate editor process without restoring prior macOS windows. A trusted client can read unsaved edits. Select text, call `get_selection`, then provide the returned token, exact original text as `expected`, and replacement `text` to `replace_selection`. Changing the selection or document invalidates the token. Undo with ⌘Z; save manually with ⌘S.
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

To stress-test MCP shutdown, run `SN_EOF_ROUNDS=4 bash Source/check.sh`. Each round launches the actual editor three times: with an empty pipe, after initialization, and after a complete request sequence. The test checks JSON responses, process exit and the fixture’s bytes. A 15-second timeout fails the run and reports the PID and temporary folder without closing a possibly edited window.

**Source map** · [App menus](Source/main.swift) · [Editor](Source/Editor.swift) · [Paging](Source/PagedFile.swift) · [MCP](Source/MCP.swift) · [Tests](Source/Tests) · [Icon artwork](Source/Artwork/Icon.swift)
### Live MCP disconnect

After the final response, the editor revokes sharing. Only an untouched, single window owned by that connection is eligible for automatic close. If the editor stays open, it reports a reason code to stderr (no path or text) and detaches standard streams. Clients should treat EOF as the transport closing, not wait for a retained window to exit. See [the latest EOF checks](verification.txt).

### Column selection

In macOS mode (⌥⌘1), place the caret at one corner and **⌥⇧-click** the opposite corner. Or select across lines and use **⌃⌥⌘C**. A single clipboard line repeats; multiple lines paste top to bottom when row counts match. Short lines clamp to their end, without padding. Columns count graphemes, not pixels; tabs advance to a configured stop. The selection is limited to 4,096 logical lines and a bounded scan. Esc exits multi-cursor mode.

![Column selection in the native editor](Column.png)

### Insert Number Series

Create a column selection or multiple carets in macOS mode and press **⌥⌘N**. Start and step are signed decimal integers. Choose base 2, 8, 10 or 16, repeat each value 1–4096 times and set minimum digits (0–64). The preview follows document order even for reversed selections. Overflow disables insertion. Undo the whole edit with ⌘Z.

<img src="Series.png" width="410" alt="Insert Number Series panel">

### Vim text registers

In Vim normal mode, type `"ayiw` to copy a word to register a, `"Ayiw` to append and `"ap` to paste. Use `"_dd` to delete a line without changing registers. `"0P` puts the last unnamed yank before the cursor, `"-` holds the latest small deletion and `"1`–`"9` hold recent line deletions. Registers are local to an editor, not shared with the clipboard or macro slots. The extra bank holds up to 8,388,608 UTF-16 units and evicts older writes first. Oversized explicit writes are rejected before editing.

### Folding by depth

Use View → Fold All (⌃⌥⌘[) or Fold at Level (1–7) to collapse indentation blocks. Unfold All with ⌃⌘]. Vim mode also accepts `zM` and `zR`. Indentation depth follows actual nesting and configured tab stops, not syntax parsing. The operation applies to the active block for paged files. Scans above 65,535 UTF-16 units run in the background. Editing or unfolding cancels a pending scan. Limit: 8,192 folded regions.

### Auto-close brackets

Enable **Format → Auto-Close Brackets** for the current document (off by default). Type `(`, `[` or `{` to insert a pair or wrap selected text. Type the matching closer to step over it. Backspace inside an empty generated pair removes both characters. Only the latest 128 pending pairs are tracked. Pasting, marked text, multiple cursors and macro recording/playback bypass pairing.

Set the default for future tabs under **⌘, → Editing → Auto-close brackets**. Restoring a session restores each tab’s switch, not its pending pairs.

### HTML, XML and SVG

Use ⌃⌘M to jump between explicit opening and closing tags, or ⌃⇧⌘M to select the entire element. In Vim mode, use % to jump and d% to delete the pair and its contents. ⌘/ toggles a markup comment. MCP document_symbols lists the first matching opening tag on each line.

Tag matching skips comments, CDATA and quoted attribute values. It requires explicit pairs, not browser-style implied end tags, and is limited to 2,097,152 UTF-16 units.

Type `>` at the end of a line after `<section` to get `<section></section>` with the caret inside. Undo removes the entire insertion. This shortcut skips HTML void tags, self-closing tags, and macro recording. It only scans the first 128 Ki UTF-16 units and checks up to 1,024 following units for an existing closer after whitespace. Pasted text and MCP edits remain literal.

Vim tag objects work in automatically detected HTML, XML and SVG documents. Place the cursor on **Hello** in `<p>Hello</p>`: `vit` selects **Hello**, `vat` selects the whole element, and `cit` replaces the contents while keeping the tags. Use `dit` or `dat` to delete. A count climbs through enclosing pairs: `2dit` deletes the parent’s contents.

### Editing paragraphs

Blank lines, including lines containing only spaces or tabs, separate paragraphs. Soft wrapping does not split one. In Vim, try `vip` to select a paragraph, `dap` to remove it and its separator, or `2dip` to remove two paragraphs. In Emacs, use Meta–{ and Meta–} to navigate, or repeat Option–H to extend the selection. See [keymaps](Keymaps.md).

### Preview performance

The renderer builds an index of quotes and fenced code blocks in the background. Scrolling looks up only the intersecting panels. Superseded renders check for cancellation between lines. In one [comparison](Source/Tests/PanelChecks.swift) on a 120,648 UTF-16-unit input, 363 viewport queries took 14.77 ms with the prior scan and 0.0094 ms with the index, plus 0.35 ms to build it. All returned ranges matched. This measures panel lookup only, not layout or total frame time.

### Vim substitution

Use `:%s/old/new/gi` to replace all occurrences ignoring case. Try `:%s/old//gn` to count first. See [ranges, captures and limits](Keymaps.md).

**Vim marks:** set a local mark with `ma`, then use `'a` to return to the marked line. See [exact jumps, operators and removal](Keymaps.md).

In Emacs mode, **⌃X ⌃O** removes blank lines below the current text line. On a blank line it collapses a run to one, or removes a single blank line.

**Emacs numeric arguments:** ⌃U 3 ⌃N moves down three lines. ⌥3 ⌥F advances three words. [Supported commands and examples](Keymaps.md).

### Shuffle lines

Choose **Format → Shuffle Lines** or search for `shuffle-lines` with ⌘K. The command shuffles complete selected lines, or the whole non-paged document without a selection. Duplicate lines participate separately. Line endings stay in their original slots. A random draw may leave the text unchanged. Use ⌘Z to undo a change.

### Sort by number

Select rows and choose **Format → Sort by Number**. With no selection, sorting applies to the whole non-paged document. Choose integer, decimal point or decimal comma. The first signed ASCII number in each row is compared digit by digit, so even integers larger than 2⁵³ remain distinct. Equal values keep their input order. Rows without a number come first in ascending order and last in descending order. Exponents and thousands separators are not interpreted. Use ⌘Z to undo.

Vim: `:sort n` for integers or `:sort f` for decimal points; use `:sort! n` or `:sort! f` for descending order.

### Sort whole rows by a selected column

Open [Scores.txt](Scores.txt) in macOS mode (⌥⌘1). Place the caret before the spaces following 101, then Option-Shift-click just after 12.3 on the last row. Choose **Format → Sort by Number → Decimal Point Ascending**. The IDs should now read 103, 101, 104, 105, 102. The header stays put and equal scores keep their original order. ⌘Z restores the original rows.

The same rectangle works with lexical, natural, case-insensitive and length sorting. A shorter row contributes only the text inside the rectangle, possibly an empty key. Row endings stay in their original positions.

### Editor settings

Press **⌘,** or choose **Swiftnote++ → Settings…** to set the keymap (macOS, Vim or Emacs), font size, indentation, suggestions, word highlighting, wrapping, line numbers, whitespace and Markdown preview. Changes are saved locally and affect newly created or opened documents. Existing tabs are untouched. Restored session settings take precedence where available. MCP editor processes do not inherit these preferences. **Restore Defaults** resets just the editor preferences.

![Editor Settings](Settings-en.png)

## Command palette

Press **⌘K** in the editor and type a command or menu name. Try `sort` to compare sorting options or `Markdown` to find preview commands. Use ↑/↓ to select, Return to run, or Esc to dismiss. Commands are checked again against the active document before they run.

![Search for sorting commands](Palette.png)

## Encode or decode a selection

Select text and press **⌘K**, then search for **Base64** or **URL**. The same commands are in **Format**. The result stays selected, so you can decode it immediately or press **⌘Z** to undo.

- **UTF-8 Hex** converts `中🙂` to `E4B8ADF09F9982`. Decoding accepts upper- or lowercase hexadecimal digits, spaces, tabs and line breaks.
- **JSON String** adds quotes and escapes special characters. To decode, select one complete quoted JSON string, not a JSON object or array.
- Decoding rejects NUL bytes because the editor cannot reopen them as text. Invalid input leaves the selection unchanged.
- Base64 uses standard padded UTF-8 input/output. Decoding tolerates spaces, tabs and line breaks, but rejects malformed or non-UTF-8 data.
- URL encoding treats the selection as a single component, not a complete URL. For example, `a+b c` becomes `a%2Bb%20c`. A literal plus stays a plus when decoding.
- Use one editable selection in a non-paged document. Input and output are each limited to 1,048,576 UTF-16 code units. Errors leave the text unchanged.

**If saving stops at U+0000:** The editor rejects embedded null characters when reading text. Saving or switching away from an edited page now checks for them first. Use **⌘L** with the reported `line:column` to review the character, remove or replace it, and retry. Coordinates are local to the current page for paged files. No character is removed automatically.

## Named commands

In Emacs mode, press **⌥X** (M-x). In Vim normal mode, type **:Commands** and press Return. **⌘K** works in all three modes. Type a name such as `upcase-region` with text selected, then press Return to run it. Esc dismisses the panel.

These are searchable aliases for Swiftnote++ menu actions, not a Lisp interpreter. They work in either interface language and follow the editor’s selection and undo rules. See [the command list](Keymaps.md#named-commands).

**Vim range sorting:** `:2,8sort n` sorts lines 2–8 numerically; `:%sort iu` sorts the document ignoring case and removes duplicates. [Examples](Keymaps.md).

## Document statistics

Press **⌘I** or choose **View → Document Statistics**. Compare the document with one selected range and use **Copy Counts** for a tab-separated report. In a paged file the first column covers the current page only. A dash means there is no single selection.

Characters are extended grapheme clusters, so a joined emoji counts once. Words are consecutive letters, numbers and underscores, not language-specific segmentation. An empty document has one line; CRLF counts as one break. UTF-8 bytes describe the text without a BOM, not the saved file size. If the text or selection changes during counting, reopen the panel.

![Document statistics](Statistics.png)

### Statistics benchmark

Run `bash Source/benchmark-counts.sh` to compare six statistics against Swift Character iteration. The optimized build measures three runs on 10.8 MB of ASCII source and 2 MB of repeated `hello_1 世界🙂` lines with CRLF. On one Mac the mixed sample took 2.56 ms versus 113.18 ms (medians, counting only). This is a synthetic workload, not a guarantee. The mixed fast path accepts ASCII, common Han characters and selected punctuation and emoji. Combining marks, joined emoji and other unsupported scalars trigger full grapheme counting from the start.

### File paths and source locations

For a saved file, press **⌥⌘C** to copy its full path or **⌥⌘R** to reveal it in Finder. The File menu also offers **Copy File Name**, **Copy Folder Path** and **Copy Path with Line and Column**.

Paste a copied location into **⌘L** in the same document to jump back. The suffix is `:line:column` (1-based, UTF-16, start of selection). The command does not open a different file. Locations are unavailable with multiple cursors or in paged mode. Plain paths still work. Paths may include your local account name; check them before sharing.

## License

This project is licensed under the [MIT + No Capture License (MITNC-1.1)](LICENSE) (`SPDX-License-Identifier: LicenseRef-MITNC-1.1`), a source-available license (not OSI open source).

## Reopen a closed file

Press **⇧⌘T** or choose **File → Reopen Last Closed File**. Swiftnote++ remembers up to 20 distinct local file paths in memory. Entries are used newest first; missing files and files already open are skipped. For a saved document whose modification date has not changed, the editor can restore its selection, bookmarks, keymap and view settings. If the date has changed, the current disk version opens without the old position.

This is not an undo history or a backup. Unsaved text is never stored. Untitled documents and MCP sharing sessions are excluded. **File → Open Recent → Clear Menu** also clears the reopen stack. Quitting clears it independently of session restoration.

## Save all modified documents

Use **File → Save All** (**⌥⇧⌘S**), Vim **:wa** or **:wall**, or search for **save-all-buffers** with ⌘K or Emacs M-x. macOS asks where to save untitled documents. Each document saves independently, so cancelling a dialog does not undo earlier saves. Unchanged files are skipped.

Save All is unavailable during session restoration, in an MCP editor process, or while a document is shared. Finish any active input composition, sheet or running edit in a changed document before trying again.

### Join lines with or without spaces

**⇧⌘J** joins lines and trims leading spaces and tabs from the following lines. **Edit → Remove Line Breaks** preserves indentation and adds no spaces. Both operate on whole lines. With no selection or only one line selected, the next line is joined. A final newline by itself is preserved. In Vim, use **J**, **gJ**, a count such as **3gJ**, or select lines with **V** first.

### Edit bookmarked lines

Use **⌘B** on each target line. In **Search**, choose **Cut Bookmarked Lines** to copy the marked rows in document order and remove them. A failed clipboard write leaves the document untouched. **Replace Bookmarked Lines with Clipboard Line** repeats one nonempty plain-text line at every bookmark, preserving each original line ending. Copy the text without its trailing newline. The combined replacement is limited to 8,388,608 UTF-16 units.

**⌘Z** restores the previous text and bookmarks together, not the clipboard. These edits are unavailable in paged mode, during macro recording or playback, or with multiple cursors.

### Copy search results

**Filter the list without searching again.** Type a document name or part of a line preview in the field below the table. Filtering is case-insensitive and only checks the listed previews (up to 5,000), not the full files. Copy All Listed Results uses the filtered rows. **Replace All and Bookmark still use the original search scope.** Clear the filter to restore the list.

![Filtering results across open documents](Filtered.png)

Open Advanced Find with **⌥⌘F**. Click a result, then use **⌘-click** or **Shift-click** to select rows. **⌘C** copies the displayed previews in list order, prefixed by document name and 1-based line and UTF-16 column. Press Return to visit the first selected match or double-click a specific row.

Right-click to copy all listed previews (up to 5,000) or just the unique local file paths in the selection. Path copying skips rows without a file URL and paths containing line breaks. If no eligible paths remain, the clipboard is left unchanged. A new result set clears the old selection.

### Filter a folder search

Press **⇧⌘F**, choose a folder and enter filters such as `Sources/**/*.swift;!*Tests.swift;!Generated/`. This searches Swift files directly inside Sources and in its descendants, except test files and entire Generated directories. The search skips excluded directories before descending into them.

- A bare pattern matches the file name at any depth. Paths containing a slash are relative to the chosen folder. A standalone `**` path component matches zero or more levels.
- Separate alternatives with semicolons, commas or whitespace. Matching is case-sensitive. Prefix a file pattern with `!` to exclude it. Use `!build/` to skip a directory name anywhere or `!Sources/build/` for one relative directory.
- Exclusions win. An empty field or exclusions alone start from all eligible files. Hidden files, packages and symlinks remain excluded. Searches never modify files on disk.

### Work from the folder sidebar

Open a folder with **⌥⌘O**. Right-click a directory and choose **Find in This Folder** to start a search there. On a file, **Find in Containing Folder** targets its parent. Right-click empty space below the tree for the root folder. Review the folder path and filter before pressing Return to search disk contents.

Use **Copy Relative Path** to share a reference such as `Sources/Editor.swift` without including your home directory. **Copy Full Path** and **Reveal in Finder** are also available. In the tree, Return opens a file or toggles a directory.

### Whole-word search performance

Literal and extended searches without replacement reuse a single prefix table across files. For ASCII text and patterns up to 65,536 bytes, whole-word checks include letters, digits and underscores. Characters just outside the selection still affect whether a word is complete. Unicode text, regexes and replacements use ICU.

Run `bash Source/check.sh` on an unlocked Mac. The WORD SEARCH check compares match ranges against ICU, then times both paths on 5.8 MB of repeated ASCII code. It checks the total count (400,000) and the first 5,000 result ranges. This measures in-memory search, not disk access or window rendering.

### Convert tabs throughout a line

Use **Format → Tabs to Spaces (Entire Lines)** or **Spaces to Tabs (Entire Lines)**. In Emacs mode use **M-x** and enter `untabify` or `tabify`. Select lines first, or leave the selection empty to process the document. Paged files require a selection. Unlike the leading indentation commands, these also change whitespace inside strings and tables.

Stops use the current indentation width (2, 4 or 8). Each Unicode grapheme counts as one logical column, not its rendered pixel width. Compression keeps single spaces and existing tabs. Use ⌘Z to undo.

### Sentence case

Select text and choose **Format → Sentence Case** to lowercase the text and capitalize each sentence. **Capitalize Sentence Initials Only** leaves other letters unchanged, so names like SwiftUI and HTTP retain their casing. Both recognize line breaks, Chinese sentence punctuation, and periods followed by whitespace. A dot inside a domain or version is not a sentence break.

### Count matches without previews

Open **Advanced Find and Replace** (⌥⌘F), choose a scope and click **Count Only**. The status line reports the total and skipped items without creating a list of matching lines. The 5,000-row display limit does not limit the count. Use **Find All** when you want previews and navigation. Folder filters, selection boundaries and page limits still apply.

**Recent searches:** In Advanced Find (⌥⌘F), click the clock beside Find to recall the query, search mode and matching options. Scope and replacement text stay unchanged. Nothing runs until you choose an action. The app keeps up to 20 completed searches in memory across tabs, excluding queries over 4,096 UTF-8 bytes and the separate MCP editor process. Choose **Clear Search History** to remove the list, or quit the app.

![Count Only in the native Find and Replace panel](CountOnly.png)
