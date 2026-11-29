//
//  LicenseDebugSim.swift
//  ReadSnap — 仅 DEBUG：真机模拟「付费下载老用户 / 新免费用户」
//
//  用法（Xcode Run 到真机，Configuration = Debug）：
//  1. simulateLegacyPaidUser = true  → 启动即高级版（假装买过付费 App）
//  2. forceNewFreeUser = true       → 走试用/免费（忽略旧买家逻辑；优先于上面）
//  上架 / Archive（Release）不会编译进这些开关。
//

import Foundation

enum LicenseDebugSim {
    #if DEBUG
    /// 模拟：付费下载时代的老用户 → 应自动高级版
    static let simulateLegacyPaidUser = true
    /// 模拟：从未付费下载的新用户 → 应试用/免费（设 true 时忽略 simulateLegacyPaidUser）
    static let forceNewFreeUser = false
    #else
    static let simulateLegacyPaidUser = false
    static let forceNewFreeUser = false
    #endif
}
