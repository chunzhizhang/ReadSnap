//
//  PaywallSheet.swift
//  ReadSnap — 方案 A「纸感金印」付费墙（与高级版状态页同气质）
//  主按钮 / 恢复购买固定底部，避免被安全区裁切
//

import SwiftUI
import ReadSnapKit
import ReadSnapShareSupport

struct PaywallSheet: View {
    var reason: PaywallReason?
    @Bindable var license: LicenseStore
    var onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PremiumPaperHeader(
                        title: String(localized: "license.status.title"),
                        subtitle: String(localized: "license.paper.unlockSub"),
                        onClose: onClose
                    )

                    if let reason, let why = whyText(reason) {
                        Text(why)
                            .font(AppTheme.sans(12.5))
                            .foregroundStyle(Color(hex: 0x9C3B1E))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(hex: 0xFBEDE6))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .padding(.top, 14)
                            .padding(.bottom, 4)
                    }

                    PremiumBenefitList()
                }
                .padding(.horizontal, 26)
                .padding(.top, 8)
                .padding(.bottom, 12)
            }

            VStack(spacing: 0) {
                Button {
                    Task {
                        if await license.purchase() {
                            onClose()
                        }
                    }
                } label: {
                    Group {
                        if license.isBusy {
                            ProgressView()
                                .tint(AppTheme.premiumPaper)
                        } else {
                            Text(String(localized: "license.paywall.buy \(license.displayPrice)"))
                                .font(AppTheme.sans(15, weight: .semibold))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundStyle(AppTheme.premiumPaper)
                    .background(AppTheme.premiumInk)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(license.isBusy)

                Text("license.paper.noSubscription")
                    .font(AppTheme.sans(12))
                    .foregroundStyle(Color(hex: 0x8C8A83))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)

                PremiumRestoreLink(isBusy: license.isBusy) {
                    Task {
                        await license.restore()
                        if license.status == .premium { onClose() }
                    }
                }
                .padding(.top, 8)

                Button {
                    Task {
                        await license.presentOfferCodeRedeem()
                        if license.status == .premium { onClose() }
                    }
                } label: {
                    Text("license.redeem")
                        .font(AppTheme.sans(13))
                        .tracking(0.8)
                        .foregroundStyle(Color(hex: 0x8C8A83))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 2)
                        .padding(.bottom, 4)
                }
                .buttonStyle(.plain)
                .disabled(license.isBusy)
            }
            .padding(.horizontal, 26)
            .padding(.top, 8)
            .padding(.bottom, 10)
            .background(AppTheme.premiumPaper)
        }
        .background(AppTheme.premiumPaper)
        .onChange(of: license.status) { _, new in
            if new == .premium { onClose() }
        }
    }

    private func whyText(_ reason: PaywallReason) -> String? {
        switch reason {
        case .freeLimit:
            String(localized: "license.why.freeLimit \(LicenseGate.freeNoteLimit)")
        case .export:
            String(localized: "license.why.export")
        case .screenRec:
            String(localized: "license.why.screenRec")
        }
    }
}
