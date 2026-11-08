import SwiftUI
import UIKit

/// 对齐 DEV-SPEC §5.2 / 原型「分享扩展面板」三态
struct SharePanelView: View {
    enum Preview {
        case text(String)
        case image(UIImage)
        case loading
        case failed(String)
    }

    let preview: Preview
    @Binding var draft: String
    var isBusy: Bool
    var requestFocus: Bool
    @ObservedObject var recorder: ExtensionAudioRecorder
    var onEditingBegan: () -> Void
    var onSave: () -> Void
    var onCancel: () -> Void

    @FocusState private var focused: Bool

    private var hasThumb: Bool {
        if case .image = preview { return true }
        return false
    }

    private var placeholderTitle: String {
        hasThumb ? "给截图起个名" : "给这段文字起个名"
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

            // 录音中状态行
            if case .recording(let seconds) = recorder.phase {
                HStack(spacing: 7) {
                    Circle()
                        .fill(Color(hex: 0xD64545))
                        .frame(width: 7, height: 7)
                    Text(format(seconds))
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Color(hex: 0xA32D2D))
                    Text("正在录音 · 本地转写，不联网")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(hex: 0xB98A87))
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
            }

            // 主行：缩略图 | 输入 | 麦克风
            HStack(alignment: .center, spacing: 10) {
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
                        .opacity(recorder.isRecording ? 0.5 : 1)
                }

                inputField
                    .opacity(recorder.isRecording ? 0.5 : 1)

                micButton
            }
            .padding(.horizontal, 20)

            // 已录音提示条
            if case .recorded(let seconds) = recorder.phase {
                recordedBanner(seconds: seconds)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
            }

            // 智能切分预览
            splitPreview
                .padding(.horizontal, 20)
                .padding(.top, 8)

            if case .failed(let message) = preview {
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.red.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
            }

            if case .failed(let message) = recorder.phase {
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(.red.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
            }

            // 整宽保存
            Button(action: onSave) {
                HStack(spacing: 8) {
                    if isBusy {
                        ProgressView().tint(Color(hex: 0xFAEEDA))
                    }
                    Text(saveTitle)
                        .font(.system(size: 15, weight: .medium))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .foregroundStyle(Color(hex: 0xFAEEDA))
                .background(recorder.isRecording ? Color(hex: 0xA32D2D) : Color(hex: 0x2C2C2A))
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
        .background(Color(hex: 0xFFFDF7).opacity(0.86))
        .clipShape(UnevenRoundedRectangle(
            topLeadingRadius: 22,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: 22,
            style: .continuous
        ))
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

            if draft.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(placeholderTitle)
                        .font(.system(size: 14))
                        .foregroundStyle(Color(hex: 0x98937F))
                    Text("换行写想法…")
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

    private var micButton: some View {
        Button {
            recorder.toggleOrStart()
        } label: {
            ZStack {
                Circle()
                    .fill(recorder.isRecording ? Color(hex: 0xD64545) : Color(hex: 0x2C2C2A))
                    .frame(width: 42, height: 42)
                    .shadow(
                        color: recorder.isRecording ? Color(hex: 0xD64545).opacity(0.15) : .clear,
                        radius: 4
                    )
                Image(systemName: recorder.isRecording ? "stop.fill" : "mic")
                    .font(.system(size: recorder.isRecording ? 14 : 17, weight: .medium))
                    .foregroundStyle(Color(hex: 0xFAEEDA))
            }
        }
        .buttonStyle(.plain)
        .disabled(isBusy || !canAct)
    }

    private func recordedBanner(seconds: Int) -> some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(Color(hex: 0x2C2C2A))
                    .frame(width: 22, height: 22)
                Image(systemName: "play.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(Color(hex: 0xFAEEDA))
            }
            Text("语音已录入 (\(format(seconds)))")
                .font(.system(size: 12))
                .foregroundStyle(Color(hex: 0x55524A))
            Spacer()
            Button {
                recorder.start()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xA8A296))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(Color(hex: 0xF1EFE8))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(Color(hex: 0xE4E0D4), lineWidth: 0.5)
        )
    }

    private var splitPreview: some View {
        let split = ShareSmartSplit.split(draft)
        return Group {
            if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("标题：— · 想法：—")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(hex: 0xB4B2A9))
            } else {
                (
                    Text("标题：").foregroundColor(Color(hex: 0x888780))
                    + Text(split.title ?? "—").foregroundColor(Color(hex: 0x854F0B))
                    + Text(" · 想法：").foregroundColor(Color(hex: 0x888780))
                    + Text(split.thought ?? "—").foregroundColor(Color(hex: 0x854F0B))
                )
                .font(.system(size: 11))
                .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 17)
    }

    private var saveTitle: String {
        if isBusy { return "保存中…" }
        if recorder.isRecording { return "完成录音并保存" }
        return "保存"
    }

    private func format(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    private var canAct: Bool {
        switch preview {
        case .text, .image: return true
        default: return false
        }
    }
}

/// 扩展侧轻量切分（与主 App SmartSplit 规则一致，避免链 ReadSnapKit）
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
