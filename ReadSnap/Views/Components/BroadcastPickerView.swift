import SwiftUI
import ReplayKit
import ReadSnapKit
import ReadSnapShareSupport

/// 系统「开始直播」按钮：preferredExtension 指向本 App 的 Broadcast Upload。
/// 视觉完全透明，铺满父视图作为热区（动作面板自定义文案在下层）。
struct BroadcastPickerView: UIViewRepresentable {
    var preferredExtension: String = BroadcastInbox.extensionBundleID
    var showsMicrophoneButton: Bool = false
    /// 用户点到系统共享按钮时回调（用于立刻收起拼长图菜单，避免录完后菜单还挂着）
    var onActivate: (() -> Void)? = nil

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: .zero)
        picker.preferredExtension = preferredExtension
        picker.showsMicrophoneButton = showsMicrophoneButton
        picker.backgroundColor = .clear
        // 压低固有尺寸，避免撑破外层 ZStack / 动作面板行高
        picker.setContentHuggingPriority(.defaultLow, for: .horizontal)
        picker.setContentHuggingPriority(.defaultLow, for: .vertical)
        picker.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        picker.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        context.coordinator.onActivate = onActivate
        context.coordinator.cloak(picker)
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        uiView.preferredExtension = preferredExtension
        uiView.showsMicrophoneButton = showsMicrophoneButton
        context.coordinator.onActivate = onActivate
        context.coordinator.cloak(uiView)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: RPSystemBroadcastPickerView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
    }

    func makeCoordinator() -> Coordinator { Coordinator(onActivate: onActivate) }

    final class Coordinator: NSObject {
        var onActivate: (() -> Void)?

        init(onActivate: (() -> Void)? = nil) {
            self.onActivate = onActivate
        }

        @objc func handlePickerTouch() {
            onActivate?()
        }

        func cloak(_ picker: RPSystemBroadcastPickerView) {
            let apply = { [weak self, weak picker] in
                guard let self, let picker else { return }
                for view in picker.subviews {
                    guard let button = view as? UIButton else {
                        view.isHidden = true
                        continue
                    }
                    let blank = UIImage()
                    button.setImage(blank, for: .normal)
                    button.setImage(blank, for: .highlighted)
                    button.setImage(blank, for: .selected)
                    button.setBackgroundImage(blank, for: .normal)
                    button.setTitle(nil, for: .normal)
                    button.tintColor = .clear
                    button.backgroundColor = .clear
                    button.imageView?.isHidden = true
                    button.frame = picker.bounds
                    button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                    button.removeTarget(self, action: #selector(handlePickerTouch), for: .touchUpInside)
                    button.addTarget(self, action: #selector(handlePickerTouch), for: .touchUpInside)
                }
            }
            apply()
            DispatchQueue.main.async(execute: apply)
        }
    }
}

/// 金色「实时录屏转长图」卡：整卡可点，内部叠透明 BroadcastPicker
struct LiveBroadcastCard: View {
    var onPaywall: (() -> Void)?
    var unlocked: Bool
    var onBroadcastActivate: (() -> Void)? = nil

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 6) {
                Text("compose.stitch.liveTitle")
                    .font(AppTheme.sans(15, weight: .semibold))
                    .foregroundStyle(AppTheme.chipInk)
                Text("compose.stitch.liveSub")
                    .font(AppTheme.sans(12))
                    .foregroundStyle(Color(hex: 0x9C9585))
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
                BroadcastPickerView(onActivate: onBroadcastActivate)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(true)
            } else {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { onPaywall?() }
            }
        }
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
    }
}
