import SwiftUI
import UIKit

/// 分享扩展半屏面板：缩略图 + 一框两用文本 + 保存（无录音，扩展无权用麦克风）。
struct SharePanelView: View {
    enum Preview {
        case text(String)
        case image(UIImage)
        case loading
        case failed(String)
    }

    let preview: Preview
    /// 宿主推断标签，如「《三体》」「番茄小说」
    var inferredTags: [String] = []
    @Binding var draft: String
    var isBusy: Bool
    var requestFocus: Bool
    var onEditingBegan: () -> Void
    var onSave: () -> Void
    var onCancel: () -> Void

    @FocusState private var focused: Bool

    private var hasThumb: Bool {
        if case .image = preview { return true }
        return false
    }

    private var placeholderTitle: String {
        hasThumb
            ? String(localized: "给截图起个名")
            : String(localized: "给这段文字起个名")
    }

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color(hex: 0xB4B2A9))
                .frame(width: 36, height: 4)
                .padding(.top, 10)
                .padding(.bottom, 10)

            HStack {
                Text("保存到 ReadSnap")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x2C2C2A))
                Spacer()
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(hex: 0x888780))
                        .frame(width: 28, height: 28)
                        .background(Color.white)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(Color(hex: 0xD3D1C7), lineWidth: 0.5))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            HStack(alignment: .top, spacing: 10) {
                if case .image(let image) = preview {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 58, height: 62)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color(hex: 0xE3D6AC), lineWidth: 0.5)
                        )
                }

                inputField
            }
            .padding(.horizontal, 20)

            if shouldShowSplitPreview {
                splitPreview
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
            }

            if case .failed(let message) = preview {
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.red.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
            }

            tagsRow
                .padding(.horizontal, 20)
                .padding(.top, 10)

            Button(action: onSave) {
                HStack(spacing: 8) {
                    if isBusy {
                        ProgressView().tint(Color(hex: 0xFAEEDA))
                    }
                    Text(isBusy ? String(localized: "保存中…") : String(localized: "保存"))
                        .font(.system(size: 15, weight: .medium))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .foregroundStyle(Color(hex: 0xFAEEDA))
                .background(Color(hex: 0x2C2C2A))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(isBusy || !canAct)
            .opacity(canAct ? 1 : 0.45)
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 16)
        }
        .background(.ultraThinMaterial)
        .background(Color(hex: 0xFFFDF7).opacity(0.92))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
        // 挡住下层 dimming，避免点卡片也触发取消
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onAppear {
            if requestFocus { focused = true }
        }
        .preferredColorScheme(.light)
    }

    private var inputField: some View {
        ZStack(alignment: .topLeading) {
            TextField("", text: $draft, axis: .vertical)
                .font(.system(size: 14))
                .foregroundStyle(Color(hex: 0x2C2C2A))
                .lineLimit(2...4)
                .focused($focused)
                .onTapGesture {
                    focused = true
                    onEditingBegan()
                }
                .onChange(of: focused) { _, on in
                    if on { onEditingBegan() }
                }

            // 一点击进入输入就隐藏占位，不必等有字
            if draft.isEmpty && !focused {
                VStack(alignment: .leading, spacing: 2) {
                    Text(placeholderTitle)
                        .font(.system(size: 14))
                        .foregroundStyle(Color(hex: 0x98937F))
                    Text(String(localized: "换行写想法…"))
                        .font(.system(size: 11))
                        .foregroundStyle(Color(hex: 0xBEBAAE))
                }
                .allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .topLeading)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(focused ? Color(hex: 0x854F0B) : Color(hex: 0xD3D1C7), lineWidth: 0.5)
        )
    }

    private var splitPreview: some View {
        let split = ShareSmartSplit.split(draft)
        return Group {
            if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(String(localized: "标题：— · 想法：—"))
                    .font(.system(size: 11))
                    .foregroundStyle(Color(hex: 0xB4B2A9))
            } else {
                (
                    Text(String(localized: "标题：")).foregroundColor(Color(hex: 0x888780))
                    + Text(split.title ?? "—").foregroundColor(Color(hex: 0x854F0B))
                    + Text(String(localized: " · 想法：")).foregroundColor(Color(hex: 0x888780))
                    + Text(split.thought ?? "—").foregroundColor(Color(hex: 0x854F0B))
                )
                .font(.system(size: 11))
                .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 17)
    }

    private var canAct: Bool {
        switch preview {
        case .text, .image: return true
        default: return false
        }
    }

    /// 有输入内容时才显示「标题/想法」拆分预览；空占位在点击输入后隐藏
    private var shouldShowSplitPreview: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var tagsRow: some View {
        HStack(spacing: 6) {
            ForEach(displayTags, id: \.self) { tag in
                let shown = localizedTag(tag)
                Text(shown.hasPrefix("#") ? shown : "#\(shown)")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(hex: 0x854F0B))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color(hex: 0xF5EDD6))
                    .clipShape(Capsule())
            }
            Text(String(localized: "本地识别 · 详情页可改"))
                .font(.system(size: 10))
                .foregroundStyle(Color(hex: 0xB4B2A9))
            Spacer(minLength: 0)
        }
    }

    private var displayTags: [String] {
        var tags = inferredTags
        if hasThumb, !tags.contains(where: { $0.contains("截图") }) {
            tags.append("截图")
        }
        return Array(tags.prefix(3))
    }

    private func localizedTag(_ tag: String) -> String {
        switch tag {
        case "截图": String(localized: "截图")
        case "随手记": String(localized: "随手记")
        case "选中文本": String(localized: "选中文本")
        case "备忘录": String(localized: "备忘录")
        default: tag
        }
    }
}

enum ShareSmartSplit {
    struct Result {
        var title: String?
        var thought: String?
    }

    static func split(_ raw: String) -> Result {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return Result(title: nil, thought: nil) }

        if let nl = text.firstIndex(of: "\n") {
            let title = String(text[..<nl]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rest = String(text[text.index(after: nl)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return Result(title: title.isEmpty ? nil : String(title.prefix(15)), thought: rest.isEmpty ? nil : rest)
        }
        if text.count <= 15 {
            return Result(title: text, thought: nil)
        }
        let terminals: Set<Character> = ["。", "！", "？", "!", "?"]
        if let idx = text.firstIndex(where: { terminals.contains($0) }) {
            let end = text.index(after: idx)
            let title = String(text[..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rest = String(text[end...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return Result(title: String(title.prefix(15)), thought: rest.isEmpty ? nil : rest)
        }
        return Result(title: String(text.prefix(15)), thought: String(text.dropFirst(15)))
    }
}

private extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}
