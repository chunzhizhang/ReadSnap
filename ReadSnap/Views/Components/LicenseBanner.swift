//
//  LicenseBanner.swift
//  ReadSnap — 列表顶部授权横幅（试用 / 免费 / 高级）
//

import SwiftUI
import ReadSnapKit
import ReadSnapShareSupport

struct LicenseBanner: View {
    let status: LicenseStatus
    let remainingTrialDays: Int
    let noteCount: Int
    let freeLimit: Int
    var onUpgrade: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(message)
                .font(AppTheme.sans(12))
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity, alignment: .leading)

            if status != .premium {
                Button(action: onUpgrade) {
                    Text(actionLabel)
                        .font(AppTheme.sans(12, weight: .semibold))
                        .foregroundStyle(ink)
                        .underline(true, color: ink)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .background(fill)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 14)
        .padding(.top, 2)
        .padding(.bottom, 10)
    }

    private var message: String {
        switch status {
        case .trial:
            String(localized: "license.banner.trial \(remainingTrialDays) \(freeLimit)")
        case .free:
            String(localized: "license.banner.free \(freeLimit) \(noteCount)")
        case .premium:
            String(localized: "license.banner.premium")
        }
    }

    private var actionLabel: String {
        switch status {
        case .trial:
            String(localized: "license.banner.learn")
        case .free:
            String(localized: "license.banner.upgrade")
        case .premium:
            ""
        }
    }

    private var fill: Color {
        switch status {
        case .trial: Color(hex: 0xF5EDD6)
        case .free: Color(hex: 0xFBEDE6)
        case .premium: Color(hex: 0xEDF3EA)
        }
    }

    private var ink: Color {
        switch status {
        case .trial: Color(hex: 0x854F0B)
        case .free: Color(hex: 0x9C3B1E)
        case .premium: Color(hex: 0x3F6B44)
        }
    }
}
