import UIKit
import ReadSnapShareSupport

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // 清掉旧版 handoff token
        AppGroup.sharedDefaults.removeObject(forKey: "voiceHandoffOneShotID")
        AppGroup.sharedDefaults.synchronize()
        BroadcastDarwinBridge.installIfNeeded()
        return true
    }
}
