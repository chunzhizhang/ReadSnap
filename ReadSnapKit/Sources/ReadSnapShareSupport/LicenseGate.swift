import Foundation

/// 授权状态：试用 / 免费 / 高级（买断）
public enum LicenseStatus: String, Sendable {
    case trial
    case free
    case premium
}

/// 付费墙情境原因（横幅主动点开时可为 nil）
public enum PaywallReason: String, Sendable {
    case freeLimit = "free-limit"
    case export = "export"
    case screenRec = "screen-rec"
}

/// App Group 共享的授权快照与门控（主 App 写 StoreKit 结果，Extension 只读）
public enum LicenseGate {
    public static let freeNoteLimit = 30
    public static let trialDays = 7
    /// 录屏转长图每日额度（实时 + 导入视频共用；仅试用期内不限，试用结束后含高级版均为每日限额）
    public static let freeScreenRecDailyLimit = 3
    public static let productID = "chriszhang.ReadSnap.fullVersion"

    /// 首个「免费下载 + 试用 + IAP」版本的 `CFBundleVersion`（iOS 上 `AppTransaction.originalAppVersion` 对应 build）
    /// 原先付费下载的用户：originalAppVersion < 此值 → 自动视为高级版
    public static let freemiumSinceBuild = "5"

    private static let trialStartedAtKey = "license.trialStartedAt"
    private static let premiumUnlockedKey = "license.premiumUnlocked"
    private static let premiumPurchasedAtKey = "license.premiumPurchasedAt"
    private static let legacyPaidUnlockKey = "license.legacyPaidUnlock"
    private static let cachedNoteCountKey = "license.cachedNoteCount"
    private static let pendingPaywallKey = "license.pendingPaywallWhy"
    private static let screenRecDayKey = "license.screenRec.day"
    private static let screenRecCountKey = "license.screenRec.count"

    // MARK: - Snapshot

    /// 首次启动写入试用起点；之后只读
    public static func ensureTrialStarted(now: Date = Date()) {
        let defaults = AppGroup.sharedDefaults
        guard defaults.object(forKey: trialStartedAtKey) == nil else { return }
        defaults.set(now.timeIntervalSince1970, forKey: trialStartedAtKey)
        defaults.synchronize()
    }

    public static var trialStartedAt: Date? {
        let raw = AppGroup.sharedDefaults.double(forKey: trialStartedAtKey)
        guard raw > 0 else { return nil }
        return Date(timeIntervalSince1970: raw)
    }

    public static var isPremiumUnlocked: Bool {
        AppGroup.sharedDefaults.bool(forKey: premiumUnlockedKey)
    }

    public static func setPremiumUnlocked(_ unlocked: Bool) {
        AppGroup.sharedDefaults.set(unlocked, forKey: premiumUnlockedKey)
        if !unlocked {
            AppGroup.sharedDefaults.removeObject(forKey: premiumPurchasedAtKey)
            AppGroup.sharedDefaults.set(false, forKey: legacyPaidUnlockKey)
        }
        AppGroup.sharedDefaults.synchronize()
    }

    /// 买断成交时间（StoreKit `purchaseDate` / 付费下载的 originalPurchaseDate）；未记录则为 nil
    public static var premiumPurchasedAt: Date? {
        let raw = AppGroup.sharedDefaults.double(forKey: premiumPurchasedAtKey)
        guard raw > 0 else { return nil }
        return Date(timeIntervalSince1970: raw)
    }

    public static func setPremiumPurchasedAt(_ date: Date?) {
        if let date {
            AppGroup.sharedDefaults.set(date.timeIntervalSince1970, forKey: premiumPurchasedAtKey)
        } else {
            AppGroup.sharedDefaults.removeObject(forKey: premiumPurchasedAtKey)
        }
        AppGroup.sharedDefaults.synchronize()
    }

    /// 因「付费下载时代」购入 App 而解锁（非 IAP）
    public static var isLegacyPaidUnlock: Bool {
        AppGroup.sharedDefaults.bool(forKey: legacyPaidUnlockKey)
    }

    public static func setLegacyPaidUnlock(_ unlocked: Bool) {
        AppGroup.sharedDefaults.set(unlocked, forKey: legacyPaidUnlockKey)
        AppGroup.sharedDefaults.synchronize()
    }

    /// iOS：`originalAppVersion` 是购入时的 CFBundleVersion；小于 freemiumSinceBuild 即为老付费用户
    public static func isLegacyPaidAppVersion(_ originalAppVersion: String) -> Bool {
        originalAppVersion.compare(freemiumSinceBuild, options: .numeric) == .orderedAscending
    }

    public static var cachedNoteCount: Int {
        AppGroup.sharedDefaults.integer(forKey: cachedNoteCountKey)
    }

    public static func setCachedNoteCount(_ count: Int) {
        AppGroup.sharedDefaults.set(max(0, count), forKey: cachedNoteCountKey)
        AppGroup.sharedDefaults.synchronize()
    }

    public static var status: LicenseStatus {
        ensureTrialStarted()
        if isPremiumUnlocked { return .premium }
        if remainingTrialDays > 0 { return .trial }
        return .free
    }

    /// 剩余试用整天数（向上取整天感：未到期至少显示 1，已到期 0）
    public static var remainingTrialDays: Int {
        ensureTrialStarted()
        guard let start = trialStartedAt else { return trialDays }
        let end = Calendar.current.date(byAdding: .day, value: trialDays, to: start) ?? start
        let seconds = end.timeIntervalSinceNow
        if seconds <= 0 { return 0 }
        return max(1, Int(ceil(seconds / 86_400)))
    }

    public static var isFullyUnlocked: Bool {
        let s = status
        return s == .trial || s == .premium
    }

    // MARK: - Gates

    public static func canCreateNote(currentCount: Int? = nil) -> Bool {
        switch status {
        case .trial, .premium:
            return true
        case .free:
            let count = currentCount ?? cachedNoteCount
            return count < freeNoteLimit
        }
    }

    public static var canBatchExport: Bool {
        isFullyUnlocked
    }

    /// 录屏转长图（实时 Broadcast + 相册导入视频）：试用期内不限；试用结束后每日额度内可用（高级版同样限额）
    public static var canUseScreenRec: Bool {
        if status == .trial { return true }
        return remainingScreenRecQuota > 0
    }

    /// 今日剩余录屏次数；试用期内返回较大值表示不限
    public static var remainingScreenRecQuota: Int {
        if status == .trial { return .max }
        refreshScreenRecDayIfNeeded()
        let used = AppGroup.sharedDefaults.integer(forKey: screenRecCountKey)
        return max(0, freeScreenRecDailyLimit - used)
    }

    /// 消耗一次录屏额度（试用期不计数）；额度不足返回 false
    @discardableResult
    public static func consumeScreenRecQuota() -> Bool {
        if status == .trial { return true }
        refreshScreenRecDayIfNeeded()
        let defaults = AppGroup.sharedDefaults
        let used = defaults.integer(forKey: screenRecCountKey)
        guard used < freeScreenRecDailyLimit else { return false }
        defaults.set(used + 1, forKey: screenRecCountKey)
        defaults.synchronize()
        return true
    }

    private static func refreshScreenRecDayIfNeeded() {
        let defaults = AppGroup.sharedDefaults
        let today = dayStamp(Date())
        let stored = defaults.string(forKey: screenRecDayKey) ?? ""
        if stored != today {
            defaults.set(today, forKey: screenRecDayKey)
            defaults.set(0, forKey: screenRecCountKey)
            defaults.synchronize()
        }
    }

    private static func dayStamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar.current
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    public static func remainingFreeSlots(currentCount: Int) -> Int {
        max(0, freeNoteLimit - currentCount)
    }

    // MARK: - Pending paywall (主 App 消费分享队列后弹出)

    public static func markPendingPaywall(_ reason: PaywallReason) {
        AppGroup.sharedDefaults.set(reason.rawValue, forKey: pendingPaywallKey)
        AppGroup.sharedDefaults.synchronize()
    }

    public static func consumePendingPaywall() -> PaywallReason? {
        let defaults = AppGroup.sharedDefaults
        guard let raw = defaults.string(forKey: pendingPaywallKey) else { return nil }
        defaults.removeObject(forKey: pendingPaywallKey)
        defaults.synchronize()
        return PaywallReason(rawValue: raw)
    }
}
