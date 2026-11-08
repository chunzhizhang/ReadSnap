import UIKit
import UserNotifications
import ReadSnapShareSupport

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // 清掉旧版 handoff token
        AppGroup.sharedDefaults.removeObject(forKey: "voiceHandoffOneShotID")
        AppGroup.sharedDefaults.synchronize()

        let center = UNUserNotificationCenter.current()
        center.delegate = self

        let transcription = UNNotificationCategory(
            identifier: ShareInbox.transcriptionDoneCategory,
            actions: [],
            intentIdentifiers: [],
            options: []
        )
        let voicePending = UNNotificationCategory(
            identifier: ShareInbox.voicePendingCategory,
            actions: [],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([transcription, voicePending])

        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            ShareInbox.appendDebug(
                "notification auth granted=\(granted) error=\(error?.localizedDescription ?? "nil")"
            )
        }
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
