# ReadSnap（秒记书摘）· 开发规格书（对齐 PRD v1.0）

> 本文档配合 `reading-notes-prototype.html`（v4 交互原型）一起交给 AI 编辑器（Cursor）开发。
> 原型定义视觉与交互，本文档定义数据结构、技术选型与实现要点。

---

## 1. 产品定位

- 产品名：**ReadSnap / 秒记书摘**。极速碎片采集与灵感暂存器，为阅读/网文场景打造。
- 核心卖点：不跳出阅读 App 完成"图文 + 语音想法"的无感采集；纯本地、无账号无云端；极简排版；一键打包导出。
- 商业模式：低价一次性买断，无广告、无订阅、无 API 成本。
- 设计原则：
  1. 内容输入从外部分享菜单 / 控制中心开始，App 内输入只做补充；
  2. 录入界面必须是**最小占用半屏面板**，不把用户拉离阅读场景；
  3. 原文与用户想法分离存储、分离排版；
  4. 列表页卡片带**自动生成标题**，靠时间（月份）回顾。

## 2. 技术选型

| 模块 | 方案 |
|------|------|
| 语言/UI | Swift 6 + SwiftUI，最低支持 iOS 17 |
| 本地存储 | SwiftData（模型见 §3），截图压缩为 JPEG（长边 1920）存 App Group 容器 |
| OCR | Vision `VNRecognizeTextRequest`（本地，中文支持） |
| 语音转写 | Speech `SFSpeechRecognizer`（`requiresOnDeviceRecognition = true`），**同时保留原音频文件**（`audioFilePath`，供纠错回听） |
| 分享录入 | Share Extension：负责把图片/文本写入 App Group + 面板内 `AVAudioRecorder` 录音到共享容器，**唤醒主 App 处理 OCR / 转写与入库**（Extension 内存约 60MB：不跑 OCR、不做长转写、不跑复杂动画） |
| 快捷入口 | iOS 18 `ControlWidget`（控制中心/锁屏）：读取剪贴板 → 唤起主 App 半屏浮窗 |
| 架构 | `@Observable`，不引入第三方架构库 |

## 3. 数据模型（SwiftData）

```swift
@Model
final class Note {
    var id: UUID = UUID()
    var title: String?            // 自动生成或用户输入；纯图时为空
    var sourceText: String?       // OCR 提取的文字或分享的原文
    var screenshotPath: String?   // 本地截图相对路径；nil = 纯文本
    var tags: [String] = []       // 如 ["《认知觉醒》", "番茄小说"]
    var createdAt: Date = Date()
    @Relationship(deleteRule: .cascade) var thoughts: [Thought] = []
}

@Model
final class Thought {
    var id: UUID = UUID()
    var content: String = ""
    var inputType: String = "text"   // "voice" / "text"
    var audioFilePath: String?       // 原声保留，用于纠错回听
    var createdAt: Date = Date()
}
```

## 4. "一框两用 + 智能切分"（极速录入面板核心逻辑）

面板只有一个输入框（手打或语音转写共用），提交时按规则拆分：

- **规则 A（手动输入含回车）**：`\n` 之前 → `title`，之后 → `thought`；
- **规则 B（≤15 字）**：全部作为 `title`，不产生 thought；
- **规则 C（>15 字）**：找第一个句末标点（。！？），标点前 → `title`，标点后 → `thought`；无标点则强制截前 15 字为 `title`。
- **实时预览**：输入框下方实时显示"标题：xxx · 想法：xxx"拆分预览（见原型 `.cap-split`），让用户提交前心里有数。
- 面板内标签由宿主 App 信息自动推断（书名/来源），详情页可改。

## 5. 页面规格

### 5.1 列表页（Home）
- 顶部：左"秒记书摘"（副标题 ReadSnap · 共 N 条 · 全部本地保存）；右上「＋」（全屏新建纯文字笔记）+「选择」。
- **月份吸顶分组**：`LazyVStack(pinnedViews: [.sectionHeaders])`，节头"2026年11月 · N 条"。
- 卡片层级（对照原型）：
  1. 标签行：`#书名` `#来源App` `#截图`（最多 3 个 chips）；
  2. **标题**：加粗 15pt 深色，15 字内；语音提炼的标题前带小话筒图标；
  3. 正文摘要：浅灰 13pt，最多 2 行（优先展示最新一条想法，否则 OCR/原文）；
  4. 底部：时间；右侧"N 条想法"或琥珀色"待补充想法"。
- 禁止底部大录音按钮。
- **多选模式**：右上「选择」或长按进入；底部升起操作栏：全选 / 按时间 / 导出。

### 5.2 分享扩展面板（Share Extension，三态：待机 / 录音中 / 已录音）
> 视觉以 `reading-notes-prototype.html` → 「分享扩展面板」为准，顶部有三态切换开关可直接跳转对照。

**通用**：高度 ≤ 260pt，毛玻璃 `.ultraThinMaterial`，背后透出原 App；grab 条 +「保存到 ReadSnap」15pt + 关闭按钮；无多余层级。

**① 待机态**
- 左：截图缩略图 58×62，`RoundedRectangle(cornerRadius: 10)`，`.scaledToFill().clipped()`，0.5pt `#E3D6AC` 描边；无截图（纯文本分享）时整行让给输入框。
- 中：**一框两用输入区**，`RoundedRectangle(14)` 白底 + 0.5pt `#D3D1C7`，聚焦时描边 `#854F0B`；14pt、行距 1.6。
  - **首行**：加粗 `#2C2C2A`（= 标题）；**第二行起**：常规字重 `#8E897C`（= 想法）。
  - 实现建议：用 `AttributedString` 按行拆分设置 `font`/`foregroundColor` 后交给 `TextEditor`，或用「首行 `TextField` + 次行 `TextEditor`」叠在同一背景容器里（视觉上是一个框）；不要用 `::first-line` 这类 Web 技巧。
  - 占位文案两行：`给截图起个名`（14pt `#98937F`）/ `换行写想法…`（11pt `#BEBAAE`）；纯文本分享时为「给这段文字起个名」。
- 右：42pt 圆形麦克风 `#2C2C2A`，图标 19pt 线框。
- 底部：整宽「保存」，高 50，圆角 14，`#2C2C2A` 底 / `#FAEEDA` 字 15pt。

**② 录音中态（点麦克风）**
- 麦克风：`#D64545` + 白色圆角方形（停止）图标，`shadow(#D64545, 15%, r4)` 呼吸感触；点击停止。
- 头部下方出现状态行：红点（1s 脉冲）+ 实时计时 `00:05`（等宽数字）+「正在录音 · 本地转写，不联网」（10.5pt `#B98A87`）。
- 输入区与缩略图 `opacity 0.5`，**仍可输入**（不要 `disabled`，视觉焦点交给录音）。
- 底部按钮：文案「完成录音并保存」，底色 `#A32D2D`；点击 = 停止录音并立即保存。

**③ 已录音态（停止后）**
- 麦克风恢复待机；状态行隐藏；计时停表。
- 输入框下方出现 34pt 提示条：`#F1EFE8` 底、圆角 11、0.5pt `#E4E0D4`；内容 = ▶ 22pt 圆形播放钮 + "语音已录入 (00:05)" 12pt `#55524A` + 右侧 ✕（删除重录）。
- 底部按钮回到「保存」。
- 语义：**语音不写进输入框**——输入框只承载标题/想法文字，语音作为独立 `Thought(isVoice: true)` 入库并保留 `audioFilePath`，详情页按"语音转写"来源展示。

**保存流程**：智能切分（§4）→ 入库 → 面板下滑 → 焦点还给原 App。
**内存红线**：扩展内只用 `AVAudioRecorder` 直接录到 App Group 容器（开销小），**转写延迟到主 App 首次打开时异步补写** `Thought.content`（转写完成前该想法标记 `pending`）；不要在扩展内跑 OCR/长期转写任务。若目标系统支持新版 `SpeechAnalyzer` 且内存充裕，可即时转写，但必须保留延迟兜底。

### 5.3 详情页
- 背景米黄纸感 `#FBF4DE`。结构：
  1. 导航：返回 + 时间戳 + 右上「⋯」（编辑标题 / 分享卡片 / 导出本条 / 删除）；
  2. 标签区：`#《认知觉醒》` `#来自番茄小说`；
  3. **标题区**：20pt 无衬线加粗，语音提炼带话筒图标；
  4. **原文区**：左侧金色竖线（`#D9A72E`）+ 浅色底。截图笔记分两层：
     - **截图缩略图卡片**：宽度约 74%（≈屏幕内容区 3/4，居中）、**固定高度 172pt（上限 200pt）**、圆角 14、0.5pt `#E3D6AC` 描边 + 轻投影，内容 `scaledToFill` 裁切（**不要按原图比例铺满整屏**）；右下角叠 26pt 半透明深色圆形**放大图标**（放大镜 + 号），暗示可全屏；点击 → `fullScreenCover` 看原图（可捏合缩放）；
     - **OCR 文字**：直接排在缩略图下方，**不要包进灰色小文本框或限高的 ScrollView**；衬线体 17.5pt、行距 2.05、色 `#3a3222`、通栏自然换行，可点击就地编辑（`TextEditor` 无边框、无背景，字号与展示态一致）；上方仅一行 10pt 小字「OCR · 识别文字，点击可编辑」。
     - 纯文本笔记：直接衬线排版、可点击编辑。
  5. 虚线 + 灯泡分隔；
  6. **想法区**：无衬线 14pt 深灰；每条带话筒/键盘图标 + 来源小字；**点击任意想法就地编辑**；
  7. **吸底操作条**：整宽虚线「＋ 新增想法」按钮 + 圆形麦克风按钮。
- **吸底操作条实现要求**：用 `safeAreaInset(edge: .bottom)` 承载，键盘弹出时随安全区整体上移；**禁止 ZStack overlay 浮层**（v2 真机缺陷：悬浮坞遮挡原文且不随键盘隐藏）。
- 「＋ 新增想法」点击后就地展开输入框（`TextEditor` + 保存）并聚焦；麦克风点击 → 唤起沉浸式录音页（§5.4），转写结果回填输入框，用户确认后入库。
- 原文 OCR 编辑、想法编辑均就地完成，无弹窗跳转。

### 5.4 沉浸式语音速记页
- 全屏暗色 `#1E1C16`：顶部计时器、中央脉冲麦克风圆钮、底部动态音波；文案"语音全程本地转写，不联网"。
- 停止 → 本地转写 → 关闭页面 → 结果回填来源处的输入框或想法区。
- 触发：详情页吸底麦克风、控制中心纯口述场景（生成无原文语音笔记）。

### 5.5 纯文字新建（＋ 按钮）
- 贴底 sheet：大输入框（第一行自动成标题）+ 智能切分预览 + 标签栏（默认 `#随手记`）+ 麦克风 + 保存。

### 5.6 导出（买断制的灵魂）
- 格式：**Markdown 文件 + 图片文件夹，打包为 .zip**。
- 模板：

```markdown
# {{title}}
标签：{{tags}}
时间：{{createdAt}}

## 原文/截图
{{sourceText}}
![截图](./images/{{filename}}.jpg)

## 我的想法
{{thoughts}}
```

- 交互：多选（含按时间范围 快捷选择：本月 / 最近 7 天 / 全部）→ 打包 Zip → `UIActivityViewController`（存文件 App / 微信 / AirDrop 到电脑）。

## 6. 关键实现注意

1. **App Group**：`suiteName: "group.com.yourname.readsnap"`；SwiftData store 与图片都放共享容器，主 App 与 Extension 共用。
2. **主 App 接管**：Extension 只写原始数据 + 唤醒主 App；OCR、语音、入库全部在主 App 完成。
3. **权限文案**：麦克风与语音识别的用途描述必须强调"全程本地、不上传"。
4. **多语言**：String Catalog，首版简体中文 / English / 日文（美区/日区/国区独立命名与 ASO）。
5. **仅浅色模式**（纸感是视觉核心），`preferredColorScheme(.light)`。

## 7. 里程碑

1. M1：数据模型 + 详情页 UI（标题/原文/想法三层排版 + 吸底操作条 + 就地编辑）；
2. M2：列表页（月份吸顶、卡片、多选、纯文字新建）；
3. M3：Share Extension + App Group + 主 App 接管 OCR；
4. M4：智能切分 + 语音（面板内录音 + 沉浸式录音页 + 原声保留）；
5. M5：Zip 导出 + 三语本地化 + ControlWidget + 上架。

## 8. Roadmap（PRD §六）

- V1.0：纯本地、极速采集、买断制；
- V1.1：iCloud 同步（iPhone ↔ Mac）；
- V1.2：Mac 版 + 全局快捷键 Option+S；
- V2.0（BYOK）：用户自配 OpenAI/DeepSeek Key，一键 AI 整理书摘、月度阅读总结（零服务器成本）。

## 9. 交给 Cursor 的用法

把本文件与 `reading-notes-prototype.html` 放进 iOS 仓库根目录，对新会话说：

> 请先阅读 DEV-SPEC.md 和 reading-notes-prototype.html（浏览器打开原型查看视觉与交互），严格按 §3 数据模型与 §5 页面规格实现，从 M1 开始。特别遵守 §5.3 的吸底操作条实现要求（禁止 overlay 浮层）与 §4 智能切分规则。每个里程碑完成后运行 xcodebuild build 验证。
