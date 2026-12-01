//
//  PremiumPaperBenefits.swift
//  ReadSnap — 方案 A「纸感金印」共用：眉题 / 权益列表 / 金棕勾
//

import SwiftUI
import ReadSnapKit

enum PremiumPaperCopy {
    struct Benefit: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let tag: String?
    }

    static var benefits: [Benefit] {[
        Benefit(
            id: "screenRec",
            title: String(localized: "license.feature.screenRec.title"),
            subtitle: String(localized: "license.feature.screenRec.sub"),
            tag: String(localized: "license.feature.screenRec.tag")
        ),
        Benefit(
            id: "notes",
            title: String(localized: "license.feature.unlimited.title"),
            subtitle: String(localized: "license.feature.unlimited.sub"),
            tag: nil
        ),
        Benefit(
            id: "export",
            title: String(localized: "license.feature.export.title"),
            subtitle: String(localized: "license.feature.export.sub"),
            tag: String(localized: "license.feature.export.tag")
        ),
        Benefit(
            id: "templates",
            title: String(localized: "license.feature.templates.title"),
            subtitle: String(localized: "license.feature.templates.sub"),
            tag: nil
        ),
        Benefit(
            id: "family",
            title: String(localized: "license.status.family"),
            subtitle: String(localized: "license.feature.family.sub"),
            tag: nil
        ),
    ]}
}

/// 顶部 eyebrow + 宋体大标题 + 副文案 + 金线
struct PremiumPaperHeader: View {
    var eyebrow: String = String(localized: "license.paper.eyebrow")
    let title: String
    var subtitle: String? = nil
    var onClose: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 0) {
                Text(eyebrow)
                    .font(AppTheme.sans(11, weight: .semibold))
                    .tracking(3.2)
                    .textCase(.uppercase)
                    .foregroundStyle(AppTheme.premiumGold)
                    .padding(.bottom, 10)

                Text(title)
                    .font(AppTheme.serif(34, weight: .semibold))
                    .tracking(2)
                    .foregroundStyle(AppTheme.premiumInk)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(AppTheme.sans(14))
                        .foregroundStyle(Color(hex: 0x8C8A83))
                        .tracking(0.4)
                        .padding(.top, 8)
                }

                PremiumGoldRule()
                    .padding(.top, 22)
                    .padding(.bottom, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x8C8A83))
                    .frame(width: 30, height: 30)
                    .background(AppTheme.premiumCloseFill)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .offset(y: -2)
        }
    }
}

struct PremiumGoldRule: View {
    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                Rectangle()
                    .fill(AppTheme.premiumGold)
                    .frame(width: min(36, geo.size.width), height: 1)
                Rectangle()
                    .fill(Color(hex: 0xECE9E1))
                    .frame(maxWidth: .infinity)
                    .frame(height: 1)
            }
        }
        .frame(height: 1)
    }
}

struct PremiumBenefitList: View {
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(PremiumPaperCopy.benefits.enumerated()), id: \.element.id) { index, item in
                PremiumBenefitRow(benefit: item)
                if index < PremiumPaperCopy.benefits.count - 1 {
                    Rectangle()
                        .fill(AppTheme.premiumHairline)
                        .frame(height: 1)
                }
            }
        }
    }
}

struct PremiumBenefitRow: View {
    let benefit: PremiumPaperCopy.Benefit

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle()
                    .fill(AppTheme.premiumGoldFill)
                    .overlay(Circle().stroke(AppTheme.premiumGoldStroke, lineWidth: 1))
                Image(systemName: "checkmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(AppTheme.premiumGold)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(benefit.title)
                        .font(AppTheme.sans(16, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(Color(hex: 0x2A2823))
                    if let tag = benefit.tag {
                        Text(tag)
                            .font(AppTheme.serif(11, weight: .medium))
                            .tracking(1.6)
                            .foregroundStyle(AppTheme.premiumGold)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .stroke(Color(hex: 0xE0D3B4), lineWidth: 1)
                            )
                    }
                }
                .padding(.top, 4)

                Text(benefit.subtitle)
                    .font(AppTheme.sans(12.5))
                    .foregroundStyle(AppTheme.premiumDesc)
                    .lineSpacing(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 11)
    }
}

/// 「¥12 买断，不订阅 · 不限次数 · 永久有效」
struct PremiumBuyLine: View {
    let price: String

    var body: some View {
        (Text(price + " ")
            .foregroundStyle(Color(hex: 0x6E6C64))
         + Text("license.paper.buyEmphasis")
            .font(AppTheme.serif(15, weight: .semibold))
            .foregroundStyle(AppTheme.premiumInk)
         + Text("license.paper.buySuffix")
            .foregroundStyle(Color(hex: 0x6E6C64)))
        .font(AppTheme.sans(13))
        .tracking(0.8)
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
    }
}

struct PremiumRestoreLink: View {
    var isBusy: Bool
    var action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .foregroundStyle(Color(hex: 0xE3E0D7))
                .frame(height: 1)
                .padding(.bottom, 2)

            Button(action: action) {
                Group {
                    if isBusy {
                        ProgressView()
                    } else {
                        Text("legal.restore")
                            .font(AppTheme.sans(13))
                            .tracking(0.8)
                            .foregroundStyle(AppTheme.premiumGold)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
        }
    }
}
