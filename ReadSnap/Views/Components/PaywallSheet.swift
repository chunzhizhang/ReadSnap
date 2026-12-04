//
//  PaywallSheet.swift
//  ReadSnap — 付费墙（对齐原型 v7.18：紧凑三权益，一屏看完）
//

import SwiftUI
import ReadSnapKit
import ReadSnapShareSupport

struct PaywallSheet: View {
    var reason: PaywallReason?
    @Bindable var license: LicenseStore
    var onClose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    Text("license.paywall.title")
                        .font(AppTheme.sans(16, weight: .semibold))
                        .foregroundStyle(AppTheme.ink)
                    Spacer(minLength: 12)
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color(hex: 0x8C887D))
                            .frame(width: 28, height: 28)
                            .background(Color(hex: 0xF0EEE7))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 6)

                if let reason, let why = whyText(reason) {
                    Text(why)
                        .font(AppTheme.sans(12.5))
                        .foregroundStyle(Color(hex: 0x9C3B1E))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(hex: 0xFBEDE6))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .padding(.bottom, 10)
                }

                VStack(alignment: .leading, spacing: 11) {
                    ForEach(PremiumPaperCopy.benefits) { item in
                        PaywallBenefitRow(benefit: item)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 12)

                Text("license.paywall.shareFree")
                    .font(AppTheme.sans(10.5))
                    .foregroundStyle(Color(hex: 0xA9A69C))
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 12)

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
                    .padding(.vertical, 13)
                    .foregroundStyle(AppTheme.premiumPaper)
                    .background(AppTheme.premiumInk)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(license.isBusy)

                Text("license.paywall.family")
                    .font(AppTheme.sans(12))
                    .foregroundStyle(Color(hex: 0x8A8375))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)

                HStack(spacing: 18) {
                    Button {
                        Task {
                            await license.restore()
                            if license.status == .premium { onClose() }
                        }
                    } label: {
                        if license.isBusy {
                            ProgressView()
                        } else {
                            Text("legal.restore")
                                .font(AppTheme.sans(13))
                                .foregroundStyle(Color(hex: 0x8A8375))
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(license.isBusy)

                    Text("·")
                        .foregroundStyle(Color(hex: 0xD3D1C7))

                    Button {
                        Task {
                            await license.presentOfferCodeRedeem()
                            if license.status == .premium { onClose() }
                        }
                    } label: {
                        Text("license.redeem")
                            .font(AppTheme.sans(13))
                            .foregroundStyle(Color(hex: 0x8A8375))
                    }
                    .buttonStyle(.plain)
                    .disabled(license.isBusy)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
            .padding(.bottom, 18)
        }
        .scrollIndicators(.hidden)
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

private struct PaywallBenefitRow: View {
    let benefit: PremiumPaperCopy.Benefit

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(hex: 0xB98A2E))
                .frame(width: 17, height: 17)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(benefit.title)
                        .font(AppTheme.sans(13.5, weight: .semibold))
                        .foregroundStyle(Color(hex: 0x2A2620))
                    if let tag = benefit.tag {
                        Text(tag)
                            .font(AppTheme.sans(9, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color(hex: 0xB44A3C))
                            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
                            .offset(y: -1)
                    }
                }
                Text(benefit.subtitle)
                    .font(AppTheme.sans(11))
                    .foregroundStyle(Color(hex: 0x8A8375))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
