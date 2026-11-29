//
//  MoreAppsSheet.swift
//  ReadSnap — footer「更多应用」纸感金印弹层；卡片直达 App Store，无评分话术
//

import SwiftUI
import ReadSnapKit

struct MoreAppsSheet: View {
    var privacyURL: URL
    var supportURL: URL
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PremiumPaperHeader(
                        eyebrow: String(localized: "moreApps.eyebrow"),
                        title: String(localized: "moreApps.title"),
                        onClose: onClose
                    )

                    VStack(spacing: 14) {
                        ForEach(SisterApps.catalog) { app in
                            SisterAppCard(app: app)
                        }
                    }
                    .padding(.top, 14)

                    Text("moreApps.note")
                        .font(AppTheme.sans(12))
                        .foregroundStyle(Color(hex: 0x9A988F))
                        .tracking(0.4)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 18)
                }
                .padding(.horizontal, 26)
                .padding(.top, 8)
                .padding(.bottom, 8)
            }

            HStack(spacing: 6) {
                Link("隐私政策", destination: privacyURL)
                Text("·")
                Link("技术支持", destination: supportURL)
            }
            .font(AppTheme.sans(13))
            .foregroundStyle(AppTheme.premiumGold)
            .tint(AppTheme.premiumGold)
            .tracking(1)
            .frame(maxWidth: .infinity)
            .padding(.top, 14)
            .padding(.bottom, 10)
            .padding(.horizontal, 26)
            .overlay(alignment: .top) {
                Rectangle()
                    .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(Color(hex: 0xE3E0D7))
                    .frame(height: 1)
                    .padding(.horizontal, 26)
            }
            .background(AppTheme.premiumPaper)
        }
        .background(AppTheme.premiumPaper)
    }
}

private struct SisterAppCard: View {
    let app: SisterApps.Item

    var body: some View {
        Link(destination: app.storeURL) {
            HStack(alignment: .center, spacing: 16) {
                Image(app.iconAsset)
                    .resizable()
                    .aspectRatio(1, contentMode: .fill)
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(LocalizedStringKey(app.nameKey))
                            .font(AppTheme.sans(17, weight: .semibold))
                            .tracking(1)
                            .foregroundStyle(Color(hex: 0x2A2823))

                        Text(LocalizedStringKey(app.tagKey))
                            .font(AppTheme.serif(10.5, weight: .medium))
                            .tracking(2)
                            .foregroundStyle(AppTheme.premiumGold)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(Color(hex: 0xE0D3B4), lineWidth: 1)
                            )
                    }

                    Text(LocalizedStringKey(app.blurbKey))
                        .font(AppTheme.sans(12.5))
                        .foregroundStyle(Color(hex: 0x9A988F))
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xC9C5BB))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 18)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(hex: 0xF7F5F0))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Color(hex: 0xEEEBE3), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
