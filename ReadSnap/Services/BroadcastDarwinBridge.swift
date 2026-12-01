import Foundation
import ReadSnapShareSupport

extension Notification.Name {
    static let readSnapBroadcastFinished = Notification.Name("ReadSnap.BroadcastFinishedBridge")
}

/// Darwin 通知 → NotificationCenter（Broadcast 扩展结束时唤醒前台 App）
enum BroadcastDarwinBridge {
    private static var installed = false

    static func installIfNeeded() {
        guard !installed else { return }
        installed = true
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            nil,
            { _, _, _, _, _ in
                DispatchQueue.main.async {
                    NotificationCenter.default.post(name: .readSnapBroadcastFinished, object: nil)
                }
            },
            BroadcastInbox.darwinNotificationName,
            nil,
            .deliverImmediately
        )
    }
}
