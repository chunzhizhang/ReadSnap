//
//  AttachmentCard.swift
//  ReadSnap — §10.1 v7.10：编辑页 / 详情页 / 全屏入口共用缩略卡
//  规格：宽约 74%（max 270pt）、高 172pt、圆角 14、描边 + 轻投影、右下放大角标
//

import SwiftUI
import UIKit
import ReadSnapKit

struct AttachmentCard: View {
    let image: UIImage?
    var caption: String? = nil
    var onTap: (() -> Void)? = nil
    var onRemove: (() -> Void)? = nil

    private let cardHeight: CGFloat = 172
    private let corner: CGFloat = 14

    var body: some View {
        VStack(spacing: 4) {
            Color.clear
                .frame(height: cardHeight)
                .overlay {
                    GeometryReader { geo in
                        let cardWidth = min(geo.size.width * 0.74, 270)
                        HStack {
                            Spacer(minLength: 0)
                            cardBody(width: cardWidth)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .clipped()

            if let caption, !caption.isEmpty {
                Text(caption)
                    .font(AppTheme.sans(10.5))
                    .foregroundStyle(Color(hex: 0x9C9585))
                    .multilineTextAlignment(.center)
            }
        }
    }

    @ViewBuilder
    private func cardBody(width: CGFloat) -> some View {
        ZStack(alignment: .topTrailing) {
            ZStack(alignment: .bottom) {
                Group {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Color(hex: 0xFAF7EF)
                    }
                }
                .frame(width: width, height: cardHeight)
                .clipped()

                LinearGradient(
                    colors: [.clear, Color(hex: 0x1E1C16).opacity(0.35)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 48)
                .allowsHitTesting(false)

                HStack {
                    Spacer()
                    ZStack {
                        Circle()
                            .fill(Color(hex: 0x1E1C16).opacity(0.55))
                            .frame(width: 26, height: 26)
                        Image(systemName: "plus.magnifyingglass")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AppTheme.cream)
                    }
                    .padding(8)
                }
                .allowsHitTesting(false)
            }
            .frame(width: width, height: cardHeight)
            .background(AppTheme.shotBackground)
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .stroke(AppTheme.ocrBorder, lineWidth: 0.5)
            )
            .shadow(color: Color(hex: 0x3C341C).opacity(0.08), radius: 5, y: 2)
            .contentShape(Rectangle())
            .onTapGesture { onTap?() }

            if onRemove != nil {
                Button {
                    onRemove?()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color(hex: 0xFAEEDA))
                        .frame(width: 22, height: 22)
                        .background(Color(hex: 0x1E1C16).opacity(0.55))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .padding(6)
            }
        }
        .frame(width: width, height: cardHeight)
    }
}
