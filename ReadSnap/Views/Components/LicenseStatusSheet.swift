//
//  LicenseStatusSheet.swift
//  ReadSnap — 方案 A「纸感金印」高级版状态页
//  买断说明 + 恢复购买固定在底部，不被裁切
//

import SwiftUI
import ReadSnapKit
import ReadSnapShareSupport

struct LicenseStatusSheet: View {
    @Bindable var license: LicenseStore
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PremiumPaperHeader(
                        title: String(localized: "license.status.title"),
                        subtitle: headerSubtitle,
                        onClose: onClose
                    )

                    PremiumBenefitList()
                }
                .padding(.horizontal, 26)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }

            VStack(spacing: 0) {
                PremiumBuyLine(price: license.displayPrice)
                    .padding(.top, 12)

                PremiumRestoreLink(isBusy: license.isBusy) {
                    Task { await license.restore() }
                }
                .padding(.top, 12)
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 10)
            .background(AppTheme.premiumPaper)
        }
        .background(AppTheme.premiumPaper)
    }

    private var headerSubtitle: String {
        if let date = license.purchaseDate {
            String(localized: "license.paper.unlockedSubPurchased \(formatted(date))")
        } else {
            String(localized: "license.paper.unlockedSub")
        }
    }

    private func formatted(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }
}
