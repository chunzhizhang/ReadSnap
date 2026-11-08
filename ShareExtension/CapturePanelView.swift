import SwiftUI
import ShiguangKit

struct CapturePanelView: View {
    @Bindable var model: CapturePanelModel
    var onClose: () -> Void
    var onDone: () -> Void

    @State private var showManualTag = false

    var body: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(AppTheme.buttonBorder)
                .frame(width: 36, height: 4)
                .padding(.top, 10)
                .padding(.bottom, 12)

            HStack {
                headerLabel
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppTheme.inkMuted)
                        .frame(width: 28, height: 28)
                        .background(Color.white)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(AppTheme.buttonBorder, lineWidth: 0.5))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            preview
                .padding(.horizontal, 20)
                .padding(.bottom, 12)

            tagsRow
                .padding(.horizontal, 20)
                .padding(.bottom, 12)

            HStack(spacing: 10) {
                TextField("记一条想法（可不填）…", text: $model.thoughtText)
                    .font(AppTheme.sans(14))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(AppTheme.buttonBorder, lineWidth: 0.5)
                    )

                // 语音留给 M4，视觉保留
                Circle()
                    .fill(AppTheme.ink)
                    .frame(width: 44, height: 44)
                    .overlay {
                        Image(systemName: "mic")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(AppTheme.cream)
                    }
                    .opacity(0.35)
            }
            .padding(.horizontal, 20)

            if let error = model.errorMessage {
                Text(error)
                    .font(AppTheme.sans(12))
                    .foregroundStyle(.red.opacity(0.8))
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
            }

            Button {
                Task {
                    if await model.save() {
                        onDone()
                    }
                }
            } label: {
                HStack {
                    if model.isSaving {
                        ProgressView()
                            .tint(AppTheme.cream)
                    }
                    Text("完成 · 回到阅读页面")
                        .font(AppTheme.sans(15))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(AppTheme.cream)
                .background(AppTheme.ink)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(model.isSaving)
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 30)
        }
        .background(AppTheme.sheetBackground)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Color(hex: 0x3C341C).opacity(0.16), radius: 17, y: -5)
        .preferredColorScheme(.light)
    }

    private var headerLabel: some View {
        Group {
            if model.mode == .image {
                Text("来自 ") + Text(model.inferred.sourceName).bold() + Text(" 的截图")
            } else {
                Text("来自 ") + Text(model.inferred.sourceName).bold() + Text(" 的选中文本")
            }
        }
        .font(AppTheme.sans(12))
        .foregroundStyle(AppTheme.inkMuted)
    }

    @ViewBuilder
    private var preview: some View {
        if model.mode == .image {
            HStack(alignment: .top, spacing: 12) {
                if let image = model.previewImage {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 92, height: 76)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(AppTheme.ocrBorder, lineWidth: 0.5)
                        )
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text("OCR")
                            .font(AppTheme.sans(10))
                            .foregroundStyle(AppTheme.goldMuted)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4)
                                    .stroke(AppTheme.ocrBorder, lineWidth: 0.5)
                            )
                        if model.isRecognizing {
                            Text("识别中…")
                                .font(AppTheme.sans(12.5))
                                .foregroundStyle(AppTheme.thoughtText)
                        }
                    }

                    if model.isRecognizing {
                        HStack(spacing: 8) {
                            ScanBar()
                            Text("本地识别 · 不上传")
                                .font(AppTheme.sans(11))
                                .foregroundStyle(AppTheme.chipInk)
                        }
                    } else if model.recognitionFailed {
                        Text("未能识别文字，仍会保存截图")
                            .font(AppTheme.sans(12.5))
                            .foregroundStyle(AppTheme.thoughtText)
                    } else {
                        Text(model.ocrText)
                            .font(AppTheme.sans(12.5))
                            .foregroundStyle(AppTheme.thoughtText)
                            .lineLimit(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        } else {
            Text(model.previewText)
                .font(AppTheme.serif(14))
                .foregroundStyle(AppTheme.sourceText)
                .lineSpacing(14 * 0.85)
                .lineLimit(5)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var tagsRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.displayTags, id: \.self) { tag in
                        ChipView(text: tag.hasPrefix("#") ? tag : "#\(tag)", style: .book)
                    }
                    ChipView(text: "# 来自 \(model.inferred.sourceName)", style: .book)

                    Button {
                        withAnimation { showManualTag.toggle() }
                    } label: {
                        Text("＋ 手动补充")
                            .font(AppTheme.sans(12))
                            .foregroundStyle(AppTheme.inkSecondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .overlay(Capsule().stroke(AppTheme.buttonBorder, lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                }
            }

            if showManualTag {
                TextField("补充标签，如 三体", text: $model.manualTag)
                    .font(AppTheme.sans(13))
                    .padding(10)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.buttonBorder, lineWidth: 0.5))
            }
        }
    }
}

/// Extension 内轻量 Chip，避免依赖主 App 视图
private struct ChipView: View {
    let text: String
    var style: Style = .book

    enum Style { case book }

    var body: some View {
        Text(text)
            .font(AppTheme.sans(12))
            .foregroundStyle(AppTheme.chipInk)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(AppTheme.chipFill, in: Capsule())
    }
}

private struct ScanBar: View {
    @State private var phase = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(AppTheme.chipGrayFill)
                Capsule()
                    .fill(AppTheme.chipInk)
                    .frame(width: geo.size.width * 0.3)
                    .offset(x: phase ? geo.size.width * 0.7 : -geo.size.width * 0.3)
            }
        }
        .frame(height: 3)
        .clipShape(Capsule())
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: false)) {
                phase = true
            }
        }
    }
}
