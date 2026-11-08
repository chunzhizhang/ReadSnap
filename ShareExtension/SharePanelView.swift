import SwiftUI
import UIKit

/// Extension 极简半屏预览：只展示、只保存中转，不做 OCR / DB。
struct SharePanelView: View {
    enum Preview {
        case text(String)
        case image(UIImage)
        case loading
        case failed(String)
    }

    let preview: Preview
    var isSaving: Bool
    var onSave: () -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color(white: 0.82))
                .frame(width: 36, height: 4)
                .padding(.top, 10)
                .padding(.bottom, 14)

            HStack {
                Text("保存到 ReadSnap")
                    .font(.system(size: 15, weight: .medium))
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
            .padding(.bottom, 14)

            Group {
                switch preview {
                case .loading:
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 72)
                case .failed(let message):
                    Text(message)
                        .font(.system(size: 13))
                        .foregroundStyle(.red.opacity(0.8))
                        .frame(maxWidth: .infinity, alignment: .leading)
                case .text(let text):
                    Text(text)
                        .font(.system(size: 15, design: .serif))
                        .foregroundStyle(Color(hex: 0x3A3222))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                case .image(let image):
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 92, height: 76)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color(hex: 0xE3D6AC), lineWidth: 0.5)
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 18)

            Button(action: onSave) {
                HStack(spacing: 8) {
                    if isSaving {
                        ProgressView().tint(Color(hex: 0xFAEEDA))
                    }
                    Text(isSaving ? "保存中…" : "保存")
                        .font(.system(size: 15, weight: .medium))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(Color(hex: 0xFAEEDA))
                .background(Color(hex: 0x2C2C2A))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(isSaving || !canSave)
            .opacity(canSave ? 1 : 0.45)
            .padding(.horizontal, 20)
            .padding(.bottom, 28)
        }
        .background(Color(hex: 0xFFFDF7))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Color.black.opacity(0.12), radius: 16, y: -4)
        .preferredColorScheme(.light)
    }

    private var canSave: Bool {
        switch preview {
        case .text, .image: return true
        default: return false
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
