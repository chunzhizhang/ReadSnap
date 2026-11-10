import SwiftUI
import UIKit

/// 分享扩展半屏面板 — v7.0：单行选填说明框，整框 = title，不收想法
struct SharePanelView: View {
    enum Preview {
        case text(String)
        case image(UIImage)
        case loading
        case failed(String)
    }

    let preview: Preview
    /// 已格式化的展示标签，如 `#《三体》` `# 来自 番茄小说` `#截图`
    var displayTags: [String] = []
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

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color(hex: 0xB4B2A9))
                .frame(width: 36, height: 4)
                .padding(.top, 10)
                .padding(.bottom, 10)

            HStack {
                Text("capture.title")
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
            .padding(.bottom, 12)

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
                }

                titleField
            }
            .padding(.horizontal, 20)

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
                    Text(isBusy ? String(localized: "保存中…") : String(localized: "capture.save"))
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
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onAppear {
            if requestFocus { focused = true }
        }
        .preferredColorScheme(.light)
    }

    private var titleField: some View {
        ZStack(alignment: .leading) {
            TextField("", text: $draft)
                .font(.system(size: 14))
                .foregroundStyle(Color(hex: 0x3A3226))
                .focused($focused)
                .submitLabel(.done)
                .onSubmit { onSave() }
                .onTapGesture {
                    focused = true
                    onEditingBegan()
                }
                .onChange(of: focused) { _, on in
                    if on { onEditingBegan() }
                }

            if draft.isEmpty && !focused {
                Text("capture.titlePh")
                    .font(.system(size: 14))
                    .foregroundStyle(Color(hex: 0x98937F))
                    .allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(focused ? Color(hex: 0x854F0B) : Color(hex: 0xD3D1C7), lineWidth: 0.5)
        )
    }

    private var canAct: Bool {
        switch preview {
        case .text, .image: return true
        default: return false
        }
    }

    private var tagsRow: some View {
        HStack(spacing: 6) {
            ForEach(displayTags, id: \.self) { tag in
                Text(tag)
                    .font(.system(size: 10))
                    .foregroundStyle(Color(hex: 0x854F0B))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Color(hex: 0xF5EDD6).opacity(0.9))
                    .clipShape(Capsule())
                    .layoutPriority(1)
            }
            Text("capture.recognized")
                .font(.system(size: 10))
                .foregroundStyle(Color(hex: 0xB4B2A9))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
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
