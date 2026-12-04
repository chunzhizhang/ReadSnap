//
//  LiveBroadcastGuideSheet.swift
//  ReadSnap — 首次「实时录屏转长图」三步引导（DEV-SPEC §10.4 / 原型 live-guide）
//

import SwiftUI
import ReadSnapKit

/// 首次点实时录屏时弹出的底部引导卡；纸张质感 + 金色编号，与拼长图动作面板同层。
struct LiveBroadcastGuideSheet: View {
    var onDismissMask: () -> Void
    /// 「开始录制」：仅收起引导并开录，下次仍会再提示
    var onStartRecording: () -> Void
    /// 「直接开始，不再显示」：永久不再提示，并开录
    var onDontShowAgain: () -> Void
    var onOpenTutorial: () -> Void

    static let seenKey = "compose.liveGuide.seen"

    /// 系统语言为中文 → 中文教程；其他语言 → 英文教程
    static var tutorialURL: URL {
        let lang = Locale.preferredLanguages.first ?? Locale.current.identifier
        let isChinese = lang.hasPrefix("zh")
        let path = isChinese ? "https://readsnap.dopabits.com/record" : "https://readsnap.dopabits.com/en/record"
        return URL(string: path)!
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.38)
                .ignoresSafeArea()
                .onTapGesture(perform: onDismissMask)

            VStack(alignment: .leading, spacing: 0) {
                Text("compose.liveGuide.title")
                    .font(AppTheme.sans(16, weight: .bold))
                    .foregroundStyle(AppTheme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text("compose.liveGuide.sub")
                    .font(AppTheme.sans(11.5))
                    .foregroundStyle(Color(hex: 0x9C9585))
                    .padding(.top, 3)
                    .padding(.bottom, 10)

                guideStep(
                    number: "1",
                    title: String(localized: "compose.liveGuide.step1.title"),
                    body: String(localized: "compose.liveGuide.step1.body")
                )
                guideStep(
                    number: "2",
                    title: String(localized: "compose.liveGuide.step2.title"),
                    body: String(localized: "compose.liveGuide.step2.body")
                )
                guideStep(
                    number: "3",
                    title: String(localized: "compose.liveGuide.step3.title"),
                    body: String(localized: "compose.liveGuide.step3.body")
                )

                Text("compose.liveGuide.note")
                    .font(AppTheme.sans(10.5))
                    .foregroundStyle(Color(hex: 0x9C9585))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: 0xFBFAF6))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .padding(.top, 4)
                    .padding(.bottom, 12)

                ZStack {
                    Text("compose.liveGuide.start")
                        .font(AppTheme.sans(15, weight: .semibold))
                        .foregroundStyle(AppTheme.cream)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(AppTheme.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    BroadcastPickerView(onActivate: onStartRecording)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 8)

                HStack {
                    ZStack {
                        Text("compose.liveGuide.skip")
                            .font(AppTheme.sans(12))
                            .foregroundStyle(Color(hex: 0x8C887D))
                            .padding(.vertical, 8)
                            .padding(.horizontal, 4)

                        BroadcastPickerView(onActivate: onDontShowAgain)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)

                    Button(action: onOpenTutorial) {
                        Text("compose.liveGuide.tutorial")
                            .font(AppTheme.sans(12, weight: .semibold))
                            .foregroundStyle(AppTheme.chipInk)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 4)
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(Color(hex: 0xF6F4EE))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(10)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func guideStep(number: String, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 11) {
            Text(number)
                .font(AppTheme.sans(12, weight: .bold))
                .foregroundStyle(Color.white)
                .frame(width: 22, height: 22)
                .background(AppTheme.chipInk)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AppTheme.sans(13.5, weight: .semibold))
                    .foregroundStyle(AppTheme.ink)
                Text(body)
                    .font(AppTheme.sans(11.5))
                    .foregroundStyle(Color(hex: 0x8C887D))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 9)
    }
}
