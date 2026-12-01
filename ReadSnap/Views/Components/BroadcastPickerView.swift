import SwiftUI
import ReplayKit
import ReadSnapKit
import ReadSnapShareSupport

/// 系统「开始直播」按钮：preferredExtension 指向本 App 的 Broadcast Upload
struct BroadcastPickerView: UIViewRepresentable {
    var preferredExtension: String = BroadcastInbox.extensionBundleID
    var showsMicrophoneButton: Bool = false

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: .zero)
        picker.preferredExtension = preferredExtension
        picker.showsMicrophoneButton = showsMicrophoneButton
        picker.backgroundColor = .clear
        context.coordinator.expandHitArea(on: picker)
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        uiView.preferredExtension = preferredExtension
        uiView.showsMicrophoneButton = showsMicrophoneButton
        context.coordinator.expandHitArea(on: uiView)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        func expandHitArea(on picker: RPSystemBroadcastPickerView) {
            DispatchQueue.main.async {
                for view in picker.subviews {
                    guard let button = view as? UIButton else { continue }
                    button.setImage(nil, for: .normal)
                    button.setTitle(nil, for: .normal)
                    button.tintColor = .clear
                    button.backgroundColor = .clear
                    button.frame = picker.bounds
                    button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                }
            }
        }
    }
}

/// 金色「实时录屏转长图」卡：整卡可点，内部叠透明 BroadcastPicker
struct LiveBroadcastCard: View {
    var onPaywall: (() -> Void)?
    var unlocked: Bool

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 6) {
                Text("compose.stitch.liveTitle")
                    .font(AppTheme.sans(15, weight: .semibold))
                    .foregroundStyle(AppTheme.premiumInk)
                Text("compose.stitch.liveSub")
                    .font(AppTheme.sans(12))
                    .foregroundStyle(AppTheme.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AppTheme.premiumGoldFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(AppTheme.premiumGoldStroke, lineWidth: 1)
            )

            if unlocked {
                BroadcastPickerView()
                    .allowsHitTesting(true)
            } else {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { onPaywall?() }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 72)
    }
}
