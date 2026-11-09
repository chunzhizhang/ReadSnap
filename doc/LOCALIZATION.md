# ReadSnap · 控件与功能词表（中 / EN / 日本語）

> 对应 `reading-notes-prototype.html` v6.8。可直接作为 String Catalog（`.xcstrings`）的录入底稿：`Key` 列即 key，三列即三种语言。
>
> 三条硬规则：
> 1. **术语只有一种译法**（见 §1），同义词不进 UI；
> 2. **按钮用动词**，状态用过去/完成式；不写"点击此处"这类废话；
> 3. 英文句首大写、其余小写（Apple 风格）；日文不加空格，靠 `letter-spacing` 拉开字距。

---

## 1. 核心术语（先定这 6 个，其余都跟着走）

| 概念 | 中文 | English | 日本語 | 说明 |
|---|---|---|---|---|
| 一条内容 | 书摘 | Excerpt | 抜粋 | 不用 note / clip / highlight。`highlight` 指"被划亮的区域"，本产品没有划线功能 |
| 用户写的话 | 想法 | Thought | 気づき | 不用 comment / memo。日文「気づき」是读书笔记里的惯用词，比「感想」更贴"读到这里想到的事" |
| 摘录的正文 | 原文 | Source | 原文 | 与"我的想法"成对出现，英文不要译成 Original text（太长） |
| 剪贴板快速录入 | 速记 | Quick note | クイックメモ | 面板标题用它；不要用 Quick capture（像开发者词） |
| 分类 | 标签 | Tag | タグ | |
| 数据位置 | 本地保存 | On device | 端末内に保存 | 不用 Local storage（工程词） |

App 名 **ReadSnap** 三语都不译。中文副名「秒记书摘」只出现在中文商店页，UI 内不出现。

---

## 2. 列表页

| Key | 中文 | English | 日本語 |
|---|---|---|---|
| `list.title` | 秒记书摘 | ReadSnap | ReadSnap |
| `list.subtitle` | ReadSnap · 共 8 条 · 全部本地保存 | ReadSnap · 8 notes · On device | ReadSnap · 全8件 · 端末内に保存 |
| `list.count` | 共 %d 条 | %d notes | 全%d件 |
| `list.month` | 2026年11月 | November 2026 | 2026年11月 |
| `list.monthCount` | %d 条 | %d | %d件 |
| `list.select` | 选择 | Select | 選択 |
| `list.done` | 完成 | Done | 完了 |
| `list.new` | 新建 | New note | 新規メモ |
| `list.thoughts` | %d 条想法 | %d thoughts | 気づき %d件 |
| `list.addThought` | 待补充想法 | Add a thought | 気づきを追加 |
| `list.from` | 来自 %@ | From %@ | %@ より |
| `list.screenshot` | 截图 | Screenshot | スクリーンショット |
| `list.empty` | 还没有书摘 | No excerpts yet | まだ抜粋がありません |

> `%d thoughts` 要在 String Catalog 里开 plural：`1 thought` / `2 thoughts`。

## 3. 剪贴板速记（v6.9b）

| Key | 中文 | English | 日本語 |
|---|---|---|---|
| `clip.paste` | 粘贴 | Paste | ペースト |
| `clip.cancel` | 取消保存 | Cancel | キャンセル |
| `clip.sheetTitle` | 速记 | Quick note | クイックメモ |
| `clip.sheetSub` | 来自剪贴板 · %d 字 · 原文可改 | From clipboard · %d characters · editable | クリップボードより · %d文字 · 編集可 |
| `clip.sourceLabel` | 原 文 | SOURCE | 原 文 |
| `clip.sourceHint` | 一字不动地存进来 | Kept exactly as copied | コピーしたまま保存 |
| `clip.noteLabel` | 标 题 · 想 法 | TITLE · THOUGHT | タ イ ト ル ・ 気 づ き |
| `clip.noteHint` | 都可空；首行做标题，换行写想法 | Both optional — first line is the title, next lines are thoughts | どちらも任意。1行目がタイトル、改行以降が気づき |
| `clip.notePh1` | 第一行做标题 | First line: title | 1行目：タイトル |
| `clip.notePh2` | 换行写想法… | New line: your thought… | 改行して気づきを… |
| `clip.tagDefault` | 随手记 | Quick note | クイックメモ |
| `clip.save` | 保存 | Save | 保存 |
| `clip.saved` | 已存为书摘 · 共 %d 条 | Saved · %d excerpts | 保存しました · 全%d件 |
| `clip.undo` | 撤销 | Undo | 元に戻す |
| `clip.undone` | 已撤销 | Undone | 元に戻しました |

> 英文的 `characters` 在窄条里偏长，`clip.sheetSub` 可缩为 `From clipboard · %d chars`。日文不需要"字"之外的量词。

## 4. 详情页

| Key | 中文 | English | 日本語 |
|---|---|---|---|
| `detail.source` | 原 文 | SOURCE | 原 文 |
| `detail.thoughts` | 我 的 想 法 | THOUGHTS | 気 づ き |
| `detail.thoughtsCount` | 我 的 想 法 · %d | THOUGHTS · %d | 気 づ き · %d |
| `detail.addThought` | 新增想法 | Add a thought | 気づきを追加 |
| `detail.ocrTag` | OCR · 识别文字 · 点击可编辑 | OCR · Recognized text · Tap to edit | OCR・認識したテキスト・タップで編集 |
| `detail.noThought` | 还没有想法。点下面的「＋ 新增想法」，写一句或说一句。 | No thoughts yet. Tap “Add a thought” below. | まだ気づきはありません。下の「気づきを追加」からどうぞ。 |
| `detail.edit` | 点击编辑 | Tap to edit | タップで編集 |
| `detail.composerPlaceholder` | 写下此刻的想法… | What are you thinking? | 今の気づきを書く… |
| `detail.composerHint` | 支持打字与键盘听写 | Type or use keyboard dictation | 入力も音声入力も可 |
| `detail.save` | 保存 | Save | 保存 |
| `detail.done` | 完成 | Done | 完了 |
| `detail.menu` | ⋯ | ⋯ | ⋯ |
| `detail.menuEdit` | 编辑标题 | Edit title | タイトルを編集 |
| `detail.menuShare` | 分享卡片 | Share card | カードを共有 |
| `detail.menuExport` | 导出本条 | Export this excerpt | この抜粋を書き出す |
| `detail.menuDelete` | 删除 | Delete | 削除 |

## 5. 分享扩展 / 极速录入

| Key | 中文 | English | 日本語 |
|---|---|---|---|
| `capture.title` | 保存到 ReadSnap | Save to ReadSnap | ReadSnap に保存 |
| `capture.nameShot` | 给截图起个名 | Name this screenshot | スクリーンショットに名前を付ける |
| `capture.nameText` | 给这段文字起个名 | Name this excerpt | この抜粋に名前を付ける |
| `capture.thoughtHint` | 换行写想法… | New line for a thought… | 改行して気づきを書く… |
| `capture.recognized` | 本地识别 · 详情页可改 | Recognized on device · editable in the excerpt | 端末内で認識 · 詳細画面で編集可 |
| `capture.save` | 保存 | Save | 保存 |
| `capture.saved` | 已存入秒记书摘 · 焦点已回到阅读 App | Saved · Back to your book | 保存しました · 読書アプリに戻ります |
| `capture.modeShot` | 截图分享 | Share screenshot | スクリーンショットを共有 |
| `capture.modeText` | 选中文本分享 | Share selected text | 選択テキストを共有 |
| `capture.modeClip` | 控制中心·读剪贴板 | Control Center · Clipboard | コントロールセンター・クリップボード |

## 6. 新建 / 导出

| Key | 中文 | English | 日本語 |
|---|---|---|---|
| `compose.title` | 新建纯文字笔记 | New note | 新規メモ |
| `compose.placeholder` | 第一行会自动成为标题\n之后的内容进入想法区 | First line becomes the title\nEverything below becomes a thought | 1行目がタイトルになります\n以降は気づきになります |
| `compose.tagPlaceholder` | 标签（默认 #随手记） | Tag (default #Quick note) | タグ（既定 #クイックメモ） |
| `compose.save` | 保存 | Save | 保存 |
| `export.title` | 导出 | Export | 書き出す |
| `export.selected` | （已选 %d 条） | (%d selected) | （%d件を選択） |
| `export.markdown` | Markdown | Markdown | Markdown |
| `export.plain` | 纯文本 | Plain text | プレーンテキスト |
| `export.longImage` | 长图 | Long image | 長い画像 |
| `export.cancel` | 取消 | Cancel | キャンセル |
| `export.confirm` | 打包导出 | Export .zip | ZIPで書き出す |
| `export.busy` | 打包中… | Packing… | 書き出し中… |
| `export.done` | 已导出 Markdown，已调起系统分享 | Exported Markdown · Opening share sheet | Markdownを書き出しました · 共有シートを開きます |
| `export.rangeTitle` | 按时间范围选择 | Select by date | 期間で選ぶ |
| `export.rangeHint` | 选中后自动勾选该范围内的笔记，可以再手动加减 | Picks every excerpt in the range — you can adjust after | 期間内の抜粋を自動で選択します（後から調整可） |
| `export.thisMonth` | 本月 | This month | 今月 |
| `export.last7` | 最近 7 天 | Last 7 days | 過去7日間 |
| `export.all` | 全部笔记 | All excerpts | すべての抜粋 |
| `selection.all` | 全选 | Select all | すべて選択 |
| `selection.none` | 清除 | Clear | 選択を解除 |
| `selection.count` | 已选 %d 条 | %d selected | %d件を選択 |
| `selection.empty` | 未选择笔记 | Nothing selected | 未選択 |

## 7. 法务 / 通用

| Key | 中文 | English | 日本語 |
|---|---|---|---|
| `legal.privacy` | 隐私政策 | Privacy Policy | プライバシーポリシー |
| `legal.support` | 技术支持 | Support | サポート |
| `legal.restore` | 恢复购买 | Restore Purchases | 購入の復元 |
| `legal.ok` | 好的 | OK | OK |
| `legal.version` | ReadSnap v1.0 | ReadSnap v1.0 | ReadSnap v1.0 |
| `support.contact` | 联系我们 | Contact us | お問い合わせ |
| `support.faq` | 常见问题 | Frequently asked questions | よくある質問 |

---

## 8. 写法规范（本地化时容易踩的坑）

**① 同一条中文，英文要分单复数**
`共 8 条` → `8 notes`；`1 条想法` → `1 thought`。String Catalog 里对 `%d` 开 plural variation，别在代码里拼 `"s"`。

**② 日文不要照搬中文的「空格分字」**
中文用 `原 文`（字间空格）是排版手法；日文写成 `原 文` 会读成两个词。日文用 `letter-spacing: 2` 实现同样的疏朗感，字符串本身写 `原文`。

**③ 英文别把中文的动词短语直译**
- `待补充想法` → `Add a thought`（不要 `Thought to be added`）
- `点击可编辑` → `Tap to edit`（不要 `Click to edit`，iOS 是 tap）
- `本地保存` → `On device`（不要 `Locally saved`）

**④ 日文按钮用「ます形」还是「辞書形」**
Apple 日文 UI 统一用动词终止形：`保存`、`書き出す`、`元に戻す`、`追加`。不要写 `保存します`。

**⑤ 引号与标点**
英文用 “ ” 和 ’；日文用 「 」；中文用 “ ”（与英文同形但字距不同）。三语的省略号分别是 `…` / `...` / `…`，别混。

**⑥ 日期与数字**
`2026年11月9日 23:06` / `Nov 9, 2026 at 23:06` / `2026年11月9日 23:06`。英文用 `DateFormatter` 的 `.medium`，不要在字符串里写死月份名。

**⑦ 长度预算**
英文比中文长约 35%，日文与中文接近。列表页的 `待补充想法` 在英文下是 `Add a thought`（13 字符），仍能单行；但 `剪贴板里有文字` → `Text on your clipboard`（22 字符）在细条里会挤，建议细条标题英文改用 `Text on clipboard`（17），日文 `クリップボードにテキスト`（13 字）。

**⑧ 不要翻译的词**
`ReadSnap`、`Markdown`、`OCR`、`ZIP`、`#tag` 前缀、邮箱、网址。
