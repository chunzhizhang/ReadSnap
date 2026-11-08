# 拾光 · 阅读速记 App 开发规格书（Handoff Spec）

> 本文档配合 `reading-notes-prototype.html`（交互原型）一起交给 AI 编辑器（Cursor）开发。
> 原型定义视觉与交互，本文档定义数据结构、技术选型与实现要点。

---

## 1. 产品定位

- 一句话：在阅读 App 中通过**系统分享菜单**（截图 / 选中文本）无感知地保存原文并补充想法的 iOS 速记工具。
- 商业模式：**买断制**，无登录，无云服务，**全本地处理**（本地 OCR + 本地语音转写）。
- 设计原则：
  1. 所有内容输入从「外部分享菜单」开始，App 内输入只做补充；
  2. 录入界面必须是**最小占用面板**，不把用户拉离阅读场景；
  3. 原文（书的内容）与用户想法**永远分离存储、分离排版**；
  4. 列表页保持干净，靠时间（月份）回顾，不做复杂层级。

## 2. 技术选型

| 模块 | 方案 |
|------|------|
| 语言/UI | Swift 6 + SwiftUI，最低支持 iOS 17 |
| 本地存储 | SwiftData（模型见 §3），图片存沙盒 Documents 目录，记录相对路径 |
| OCR | Vision 框架 `VNRecognizeTextRequest`（支持中文，全本地） |
| 语音转写 | Speech 框架 `SFSpeechRecognizer`（`requiresOnDeviceRecognition = true`） |
| 分享录入 | Share Extension（`SLComposeServiceViewController` 不可用，自建 SwiftUI 紧凑界面） |
| 语音入口 | iOS 18 Control Center 控件（`ControlWidget`）+ Action Button / 锁屏组件触发 App Intent |
| 状态管理 | `@Observable`，不引入第三方架构库 |

## 3. 数据模型（SwiftData）

```swift
@Model
final class Note {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    // 原文区：OCR 文本或选中文本；纯随手记时为用户输入的正文
    var sourceText: String?
    // 用户想法，一笔记可以有 0..n 条
    @Relationship(deleteRule: .cascade) var thoughts: [Thought] = []
    // 截图本地相对路径；nil 表示纯文本笔记
    var imagePath: String?
    // 自动/手动标签
    var tags: [String] = []
    // 来源标识，如 "番茄小说" / "微信读书" / "随手记"
    var source: String = ""
}

@Model
final class Thought {
    var id: UUID = UUID()
    var createdAt: Date = Date()
    var text: String = ""
    var isVoice: Bool = false   // 决定详情页图标：麦克风 vs 键盘
}
```

要点：
- 原文和想法**绝不合并**到一个字段；
- 截图笔记必须同时有 `imagePath` + `sourceText`（OCR），双保险；
- 随手记（用户当日记用）：`sourceText` = 正文，`source = "随手记"`，`imagePath = nil`。

## 4. 页面清单与交互规格

### 4.1 列表页（Tab 根页面）
- 顶部：大标题「拾光」+ 副标题（总数）+ 右上角「＋」和「选择」两个轻量按钮。
- **月份分组**：按 `createdAt` 的 "yyyy年M月" 分节，节头为粘性 header（`ScrollView` + `LazyVStack` + `pinnedViews: [.sectionHeaders]`），右侧显示该月条数。
- 卡片：标签 chips（书名、来源、截图角标）+ 原文摘要（衬线字体，2 行截断）+ 底部（时间 / 想法条数）。
- 交互：
  - 点卡片 → 详情页；
  - 长按卡片 → 进入多选模式；右上「选择」也可进入；
  - 多选模式：卡片左侧出现勾选圈，底部出现操作条（已选 N 条 / 全选 / 导出）。
- **无任何录入 FAB**。唯一的「＋」是随手记入口（见 4.4）。

### 4.2 详情页
- 背景：米黄纸感（`#FBF4DE`），结构从上到下：
  1. 沉浸式导航：返回按钮（胶囊）+ 时间戳（右对齐）；
  2. 标签行：`#《书名》` `#来自xx`（chips，可点击编辑）；
  3. **原文区**：左侧 2.5pt 竖线（`#D9A72E`）+ 半透明白底块；衬线字体（宋体系），17pt，行距 2.0；
     - 截图笔记：先展示截图（可点击全屏 `fullScreenCover`），下方浅灰小字展示 OCR 文本（可编辑，标注「OCR · 可编辑」）；
     - 文本笔记：直接衬线排版原文；
  4. 分隔：虚线 + 小灯泡图标；
  5. **想法区**：无衬线字体，14pt，深灰 `#55524A`；每条想法前有图标（语音 = 麦克风绿底，键盘 = 键盘灰底）+ 来源小字（"语音转写 · 22:03"）。
     - **想法必须可编辑**：点击任意想法正文 → 就地替换为 `TextEditor`（同一位置、同字号 14pt、同颜色），失焦或点「完成」保存回写；
  6. **新增想法入口（关键）**：想法列表末尾是一个整宽虚线按钮「＋ 新增想法」（虚线 `#D9C58A`、浅琥珀底、文字 `#854F0B`、圆角 12）。点击后就地展开输入框（`TextEditor` + 小麦克风 + 保存）**并自动聚焦、调起系统键盘**。
- **禁止底部悬浮操作坞**：v2 演示版的真实缺陷就是悬浮坞浮在内容之上，键盘弹出后遮挡原文、且不会自动隐藏。
- **键盘避让**：详情页滚动容器底部预留 130pt；键盘弹出时由 `safeAreaInset(edge: .bottom)` 或 SwiftUI 自动避让推动内容上移，输入框始终位于键盘正上方，禁止被遮挡。

### 4.3 语音输入（内联，不跳页）
- 详情页输入框内的小麦克风：点按开始录音（变红 + 提示语改为计时），再点停止 → `SFSpeechRecognizer` 本地转写 → 文本插入输入框，用户可继续编辑后保存。
- 语音与键盘写入同一条 `Thought`，用 `isVoice` 区分图标与来源文案。
- 备用入口：控制中心控件 / Action Button 直接唤起沉浸式录音页（深色界面，见原型「语音速记」标签），用于没有原文、纯口述的场景。

### 4.3 快速录入面板（Share Extension，核心）
- 触发：在其他 App 中分享截图或选中文本 → 选择「拾光」。
- 形态：**贴底紧凑面板**（约占屏幕 40%），背后透出宿主 App；绝不全屏。
- 面板内容（从上到下）：
  1. grab 条 + 头部（"来自 xx 的截图/选中文本" + 关闭按钮）；
  2. 预览：截图缩略图（约 92×76pt）+ OCR 文本（识别中显示进度条动效，识别完成替换文本，全程标注"本地识别 · 不上传"）；纯文本则直接衬线预览；
  3. 自动标签行：尝试从宿主 App 信息推断书名/来源，允许"＋ 手动补充"；
  4. 想法输入行：单行输入框（placeholder「记一条想法（可不填）」）+ 小麦克风按钮；
  5. 麦克风点按 → 就地录音（输入行变成波形 + 计时），再点停止 → 转写文本填入输入框，**不跳页**；
  6. 主按钮「完成 · 回到阅读页面」→ 保存并立即收起 Extension。
- 允许下滑关闭面板直接放弃。

### 4.4 随手记面板（App 内）
- 列表页「＋」→ 贴底 sheet（与 4.3 同一套设计语言）：
  - 大输入框（约 180pt 高，placeholder「今天想记点什么…」）；
  - 标签栏（默认 `#随手记`）+ 小麦克风（就地录音转写）；
  - 单个「保存」按钮 → 存为 `Note(source: "随手记", sourceText: 正文)`。

### 4.5 沉浸式录音页（仅 Action Button / 控制中心触发，详情页不再跳入）
- 深色沉浸页（`#1E1C16`）：计时器 + 脉冲麦克风圆钮 + 波形动画；
- 停止 → 本地转写 → 生成一条无原文的语音笔记（`Thought(isVoice: true)` 作为正文，`source = "语音速记"`）。

### 4.6 导出
- 入口：多选模式底部操作条「导出」。
- 导出 sheet：
  - 格式：Markdown（默认）/ 纯文本 / 长图；
  - 范围快捷选择：本月 / 最近 7 天 / 全部（点击即更新勾选集合）；
  - 「开始导出」→ 生成临时文件 → `UIActivityViewController` 系统分享。
- Markdown 结构建议：

```markdown
## 2026年11月8日 · 《三体》 · 来自 番茄小说
> 原文（截图已附：screenshot-20261108-01.png）
…OCR 文本…

- 💬 语音 · 22:03：…想法…
```

## 5. 需要特别注意的实现细节

1. **Share Extension 与主 App 共享数据**：使用 App Group（`suiteName: "group.chunzhi-zhang.ReadSnap"`）。Extension **只做中转**（共享 UserDefaults 队列 + ShareInbox 原图文件），禁止在 Extension 内 OCR / 压缩 / 写 SwiftData；主 App 在启动或 `scenePhase == .active` 时消费队列并入库。SwiftData store 与长期图片也放在同一 App Group 容器内。
2. **OCR 时机**：主 App 消费 Inbox 时用 Vision 本地识别；Extension 侧只展示缩略图/文本预览并立刻 `completeRequest`。
3. **语音权限**：`NSMicrophoneUsageDescription` + `NSSpeechRecognitionUsageDescription` 文案要强调"全程本地、不上传"，与产品定位一致。
4. **键盘弹出**：面板内输入框聚焦时 Extension 高度自适应，收键盘后面板回到紧凑高度。
5. **多语言**：所有 UI 文案用 `String Catalog`，首版支持简体中文 / English / 日文。
6. **主题**：仅支持浅色（纸感是产品视觉核心），`preferredColorScheme(.light)`。

## 6. 里程碑建议

1. M1：数据模型 + 列表页（月份分组、卡片、多选导出）+ 详情页排版；
2. M2：Share Extension（文本分享 → 面板 → 落库）；
3. M3：截图分享 + Vision OCR；
4. M4：语音（面板内录音 + 详情页补录）+ 随手记面板；
5. M5：导出 + 三语本地化 + 图标上架。

## 7. 交给 Cursor 的用法

把本文件与 `reading-notes-prototype.html` 放进 iOS 仓库根目录，然后对新会话说：

> 请先阅读 DEV-SPEC.md 和 reading-notes-prototype.html（浏览器打开原型可查看视觉与交互细节），严格按照规格书 §3 的数据模型和 §4 的页面规格实现。先完成 M1（列表页 + 详情页），原型 HTML 中的交互（多选导出、月份粘性分组）和视觉（颜色、字体、圆角）请逐项对照还原。

建议按里程碑逐个推进，每个里程碑让 Cursor 跑一遍 `xcodebuild build` 验证。
