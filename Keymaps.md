# Vim options · Vim 设置

From this directory run `bash Source/build.sh` then `bash Source/check.sh`. In Vim normal mode press **:** and enter a command with or without the leading colon. Options are local to this document. Unknown values reject the entire list.

可在本目录依次运行 `bash Source/build.sh` 和 `bash Source/check.sh`。Vim 普通模式按 **:**，输入命令，可省略开头的冒号。设置只影响当前文档，遇到不支持的参数时整条设置不生效。

| Command | English | 中文 |
|---|---|---|
| `:set nu nowrap list` | Show numbers and invisibles; disable wrapping | 显示行号和空白字符，关闭自动换行 |
| `:setlocal ai et sw=2 ft=python` | Python syntax, auto-indent, two spaces | Python 高亮、自动缩进、两空格 |
| `:se noet sw=4 ft=vim` | Vimscript, literal tabs, indentation width 4 | Vimscript、硬 Tab、缩进宽度 4 |
| `:set ft=elisp` | Emacs Lisp | Emacs Lisp 语法 |
| `:set ft=auto` | Resume detection | 恢复自动识别 |
| `:set invnumber wrap! list!` | Toggle three display options | 反转三项显示设置 |
| `:noh` | Clear search highlights | 清除搜索高亮 |

Supported shift widths: 2, 4, 8. This changes subsequent editing, not existing indentation. Use Format to convert existing text.
缩进宽度支持 2、4、8。只影响后续编辑；转换已有缩进请使用「格式」菜单。

## Emacs editing / Emacs 编辑

Select Emacs with ⌥⌘3. Meta maps to Option. Each operation supports ⌘Z. The tests use synthetic AppKit events; system input sources may intercept some combinations.

用 ⌥⌘3 选择 Emacs，Meta 对应 Option。每次操作均可用 ⌘Z 撤销。测试通过 AppKit 合成事件进行，部分组合键可能被系统输入法拦截。

| Keys | English | 中文 |
|---|---|---|
| ⌥T | Transpose adjacent words, keeping separators | 交换相邻单词，保留分隔符 |
| ⌃X then ⌃O | Delete blank lines below text; collapse a blank run or remove a lone blank line | 删除正文下方空行；在空行上合并连续空行或删除单个空行 |
| ⌃X then ⌃T | Transpose current and previous lines | 与上一行交换，保留原换行位置 |
| ⌥⇧6 (US layout) | Join with previous line | 向上合并行 |

Vim macro replay now distinguishes lowercasing with guu from a standalone undo.
Vim 宏回放现在区分 guu 小写转换和独立的 u 撤销。

## Syntax color reuse / 语法着色复用

The last highlighted interval is reused when TextKit layout manager, revision, language and coverage still match. Storage changes invalidate it. The benchmark in Tests/PaintChecks.swift runs 150 calls after warmup on the same viewport of a 4,000-line Swift document. See [results](paint.txt). It does not measure first paint, GPU drawing, scrolling speed or overall editing latency.

布局管理器、文本版本、语言和覆盖范围仍匹配时，编辑器复用上次着色；正文或属性变化时失效。[测试结果](paint.txt) 对比 4,000 行 Swift 文档预热后、同一可见区域连续 150 次调用的总耗时，不代表首次着色、GPU 绘制、滚动或整体编辑速度。

## Switch Document / 快速切换文档

Press **⌃⌘P** or choose Window → Switch Document. Type one or more filename or folder fragments, move with ↑/↓ and press Return. Escape cancels. ✓ marks the current document and ● denotes unsaved changes. Filtering only uses metadata of open documents, never their contents.

按 **⌃⌘P** 或选「窗口 → 快速切换文档」。输入文件名或目录的片段，可用空格分隔多个条件。↑/↓ 选择，回车切换，Esc 取消。✓ 标记当前文档，● 标记未保存的修改。只筛选已打开文档的信息，不扫描正文。

![Native AppKit switcher with sample documents / 原生文档切换面板](Switcher.png)

### Vim · HTML / XML / SVG

| Keys | English | 简体中文 |
|---|---|---|
| vit / vat | Select contents / element | 选中内容 / 整个元素 |
| dit / dat | Delete contents / element | 删除内容 / 整个元素 |
| cit / cat | Change contents / element | 改写内容 / 整个元素 |
| 2dit | Delete parent contents | 删除父元素的内容 |

### Paragraphs / 段落

| Mode | Keys | English | 简体中文 |
|---|---|---|---|
| Vim | `{` / `}` | Backward / forward by paragraph | 按段落向前 / 向后移动 |
| Vim | `vip` / `vap` | Select paragraph without / with separator | 选中段落，不含 / 含相邻空行 |
| Vim | `dip` / `dap` | Delete paragraph without / with separator | 删除段落，不含 / 含相邻空行 |
| Vim | `cip` / `yip` | Change / yank paragraph | 改写 / 复制段落 |
| Emacs | ⌥⇧[ / ⌥⇧] | Move by paragraph (US keyboard) | 按段移动（美式键盘） |
| Emacs | ⌥H | Mark paragraph; repeat to extend | 选中段落，再按扩展到下一段 |
| Emacs | ⌃G | Cancel mark | 取消选区 |

## Vim substitution / Vim 替换

| Command | English | 简体中文 |
|---|---|---|
| `:s/old/new/` | First match on current line | 替换当前行首个匹配 |
| `:%s/old/new/gi` | All matches, ignoring case | 全文替换，忽略大小写 |
| `:2,5s#(item)([0-9]+)#\1-\2#g` | Use captures on lines 2–5 | 第 2 至 5 行按捕获组替换 |
| `:'<,'>s/foo/bar/g` | Selected lines | 选区涉及的行 |
| `:%s/old//gn` | Count without editing | 只计数，不修改 |

Patterns use ICU syntax, not Vim's full regex dialect. Matches stay within a line. Replacement tokens: `&` or `\0` for the match, `\1`–`\9` for groups, `\r` for a document line break and `\t` for a tab. Escape the separator with a backslash. Undo the batch with ⌘Z. Excludes paged files. Limits: 8,388,608 input and 16,777,216 output UTF-16 units, 500,000 hits, four-second cooperative time budget.

使用 ICU 正则语法，不是完整 Vim 正则方言。按行匹配，不跨行。替换串中 `&` 或 `\0` 代表整个匹配，`\1`–`\9` 代表捕获组，`\r` 插入文档换行符，`\t` 插入制表符。用反斜杠转义分隔符。⌘Z 一次撤销整批。分页文件不支持。输入、输出分别上限 8,388,608 和 16,777,216 个 UTF-16 单元，最多 500,000 个匹配，计算期间检查 4 秒时间预算。

### Local Vim marks / Vim 文档内标记

| Keys | English | 简体中文 |
|---|---|---|
| `ma` | Set mark a (a–z) | 设置标记 a（a–z） |
| <code>&#96;a</code> | Jump to the exact character | 跳到标记字符 |
| `'a` | Jump to the first nonblank character of the marked line | 跳到该行首个非空字符 |
| <code>&#96;&#96;</code> | Return to the position before the last mark jump | 返回上一次标记跳转前的位置 |
| `y'a` | Yank through the marked line, inclusive | 复制到标记行，含该行 |
| <code>d&#96;a</code> | Delete up to the mark, excluding the later endpoint | 删除到标记位置，不含较后的端点 |
| `:delmarks ab` / `:delmarks!` | Clear named marks / all local marks | 清除指定标记 / 所有本地标记 |

Marks follow insertions and deletions before them. Replacing the marked text invalidates its mark. Marks are in memory only; reloading the document or switching a large-file page clears them. They are independent of gutter bookmarks.

标记会随前方插入或删除的内容移动。标记所在文本被替换时，标记失效。标记仅在内存中保存，重新载入文档或切换大文件区块会清空。它们与行号栏书签相互独立。

### Emacs numeric arguments / Emacs 数字前缀

| Keys | English | 简体中文 |
|---|---|---|
| ⌃U ⌃F | Move four characters forward | 前进四个字符 |
| ⌃U ⌃U ⌃B | Move sixteen characters back | 后退十六个字符 |
| ⌃U 3 ⌃N | Move down three lines | 下移三行 |
| ⌥− 2 ⌃N | Move up two lines | 上移两行 |
| ⌥3 ⌥F | Advance three words | 前进三个词 |
| ⌥3 ⌃A | Start of the line two lines down (N−1 lines) | 下移两行到行首（移动 N−1 行） |
| ⌥0 ⌃E | End of the previous line | 上一行行尾 |
| ⌥2 ⌥U | Uppercase the next two words | 接下来两个词转大写 |
| ⌥− 2 ⌥L | Lowercase the preceding two words, keeping point after them | 前两个词转小写，光标留在它们之后 |
| ⌃U 3 ⌥C | Capitalize the next three words | 接下来三个词首字母大写 |
| ⌥2 ⌃K | Kill through the next two line endings | 剪切到第二个换行符之后 |
| ⌃G | Cancel the argument and active mark | 取消数字前缀和活动标记 |

Counts are capped at 9,999. Supported commands: C-a/e/b/f/n/p, C-d/h/k/o, M-b/f/d/u/l/c and M-{ or M-}. Negative counts reverse movement; C-o only inserts a positive count of newlines. Prefixes are included in recorded macros. Option is Meta.

次数上限为 9,999。支持 C-a/e/b/f/n/p、C-d/h/k/o、M-b/f/d/u/l/c 和 M-{、M-}。负数可反向移动，C-o 仅在正数时插入换行。宏录制保留数字前缀。Option 对应 Meta。

### Numeric sorting / 按数值排序

| Vim | English | 简体中文 |
|---|---|---|
| `:sort n` / `:sort! n` | Integers, ascending / descending | 整数升序 / 降序 |
| `:sort f` / `:sort! f` | Decimal point, ascending / descending | 小数点升序 / 降序 |

**⌘K** — Command Palette / 命令面板 · ↑↓ · ↩ · Esc

## Named commands

Emacs **M-x** (⌥X) · Vim **:Commands** · macOS **⌘K**. Hover over a result to see its alias. / 悬停查看命令别名。

| Group / 类别 | Search aliases / 英文搜索名 |
| --- | --- |
| Files / 文件 | `find-file`, `save-buffer`, `write-file` |
| Navigation / 导航 | `goto-line`, `imenu`, `mark-whole-buffer` |
| Editing / 编辑 | `undo`, `undo-redo`, `comment-dwim`, `completion-at-point` |
| Lines / 行操作 | `sort-lines`, `reverse-region`, `delete-duplicate-lines`, `delete-trailing-whitespace` |
| Case / 大小写 | `upcase-region`, `downcase-region`, `capitalize-region` |
| Encoding / 编解码 | `base64-encode-region`, `base64-decode-region`, `url-encode-region`, `url-decode-region` |

### Vim sort ranges / Vim 排序范围

| Command | English | 中文 |
| --- | --- | --- |
| `:2,8sort n` | Sort lines 2–8 by integer | 第 2 至 8 行按整数升序 |
| `:.,$sort! f` | Current line through EOF, decimal descending | 当前行至末行按小数降序 |
| `:%sort iu` | Whole document, ignore case and merge duplicates | 全文忽略大小写排序去重 |
| `:'<,'>sort u` | Sort selected lines and merge duplicates | 选区整行排序去重 |

Use one of **n**, **f**, **i** or none. **u** removes adjacent duplicate lines after sorting, not all equal numeric keys. Explicit ranges and deduplication are unavailable for column selections. In paged documents, select rows in the current page and omit the address.

**n、f、i** 三选一或省略。**u** 只合并排序后相邻的重复行，不会仅凭数字相等合并不同文本。列选区不支持显式行范围和去重；分页文档请在当前页选中需要排序的行并省略地址。

**⌘I** · Emacs **M-x count-words** · Document Statistics / 文档统计

**⌥⌘C** Copy File Path / 复制完整路径 · **⌥⌘R** Reveal in Finder / 在 Finder 中显示 · **⌘L** Go to Location / 跳转到位置

**⇧⌘T** · Reopen Last Closed File / 重新打开上次关闭的文件

**⌥⇧⌘S** · Vim **:wa** / **:wall** · Emacs **M-x save-all-buffers** · Save All / 全部保存

**⇧⌘J** / Vim **J** · Join Lines / 合并行 · **gJ** Remove Line Breaks / 仅移除换行 · **VjjgJ** join three selected lines verbatim / 原样合并三行

**⌥⌘F → ⌘C** · Copy selected search results / 复制所选搜索结果 · **↩** Go to first selected match / 跳到首个选中项

## Emacs spacing · Emacs 空白编辑

| Shortcut | English | 中文 |
|---|---|---|
| ⌥Space | Replace adjacent spaces and tabs with one space, inserting it if needed. | 把光标两侧连续的空格和制表符合并为一个空格；没有则插入。 |
| ⌥\ | Delete adjacent spaces and tabs. | 删除光标两侧连续的空格和制表符。 |

Both commands stop at line breaks and nonbreaking spaces. Neither modifies the clipboard.

两个命令都不会跨越换行或不换行空格，也不会改写剪贴板。

## Vim word and line motions · Vim 词尾与行内移动

| Keys | English | 中文 |
|---|---|---|
| `ge` / `gE` | Move to the previous word end. Use `gE` to keep punctuation inside a whitespace-delimited WORD. | 移到前一个词尾。用 `gE` 时只按空白分词，标点不拆分。 |
| `+` / `-` | Move to the first nonblank character of the next / previous line. | 移到下一行或上一行的首个非空白字符。 |
| `_` / `g_` | Move to the first / last nonblank character. Counts include the current line. | 移到首个或末个非空白字符，计数包含当前行。 |

Try `2+` to move down two lines, `vge` to select back to the previous word end, or `dg_` to delete through the last nonblank character without removing trailing spaces.

例如，`2+` 下移两行，`vge` 反向选择到前一词尾，`dg_` 删除到本行最后一个非空白字符并保留尾随空格。

## Vim line commands · Vim 行命令

Use **:** in Normal or Visual mode. Without an address the command acts on the current line or the lines touched by the Visual selection. The commands operate on an ordinary single-buffer document, not paged files or multiple cursors.

普通模式或可视模式下按 **:**。省略范围时，处理当前行或可视选区所涉及的整行。分块文件和多光标状态不支持这些命令。

| Command | English | 中文 |
|---|---|---|
| `:2,3move $` | Move lines 2–3 after the last line. | 把第 2 至 3 行移到文末。 |
| `:m+` | Move the current line down one line. | 当前行下移一行。 |
| `:'<,'>m0` | Move selected lines to the top. | 将选中行移到文首。 |
| `:2,3copy 0` | Copy lines 2–3 to the top without changing registers. | 将第 2 至 3 行复制到文首，不改变寄存器。 |
| `:t.` | Duplicate the current line (`t` and `co` are aliases for `copy`). | 在当前行下方复制一行（`t` 和 `co` 都是 `copy` 的简写）。 |
| `:-1,+1d` | Delete the previous, current and next lines | 删除前一行、当前行和后一行 |
| `:.+1,$-1y a` | Yank from the next through the penultimate line into register a | 从下一行复制到倒数第二行，写入寄存器 a |
| `:2,$-sort` | Sort all but the first and last lines | 保留首尾两行，排序中间的行 |
| `:+,$s/foo/bar/g` | Replace from the next line through EOF | 从下一行到文末替换全部匹配 |
| `:2,4delete` | Delete lines 2 through 4. Undo with ⌘Z. | 删除第 2 至 4 行，用 ⌘Z 撤销。 |
| `:.,$yank a` | Copy the current line through the last line to register a. Use `"ap` to paste. | 将当前行至末行复制到寄存器 a，按 `"ap` 粘贴。 |
| `:%y` | Yank all lines into the unnamed register. | 将全文逐行复制到无名寄存器。 |
| `:2,3d 2` | A count starts at the final address: delete lines 3 and 4. | 计数从范围末行开始，即删除第 3、4 行。 |
| `:d _` | Delete without changing the registers. | 删除当前行，不改写寄存器。 |

Use lowercase letters to write registers and uppercase letters to append. These registers are local to the editor, not the macOS clipboard.

小写字母写入寄存器，大写字母追加。寄存器仅属于当前编辑器，不影响 macOS 剪贴板。

## Emacs indentation and region case · Emacs 缩进与选区大小写

| Keys | English | 中文 |
|---|---|---|
| ⌥M | Move to the first character after spaces and tabs, or to the end of a whitespace-only line. Extends an active mark. | 移到行首缩进之后；纯空白行移到行尾。已设置标记时扩展选区。 |
| ⌥I | Insert to the next tab stop using the current tabs/spaces setting. | 按当前缩进设置插入制表符或空格，到达下一个制表位。 |
| ⌃X ⌃U | Uppercase the selected text. | 将选区转为大写。 |
| ⌃X ⌃L | Lowercase the selected text. | 将选区转为小写。 |

⌥M and ⌥I can be recorded in keyboard macros. Space indentation counts a composed character as one logical column; an existing tab resets the column remainder.

⌥M 和 ⌥I 可以录入键盘宏。使用空格缩进时，每个组合字符按一个逻辑列计算，已有制表符使列位置对齐到制表位。
