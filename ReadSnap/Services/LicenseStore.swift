//
//  LicenseStore.swift
//  ReadSnap — v7.4 试用 / 免费 / 买断（StoreKit 2）
//
//  解锁契约：
//  1. 验单成功的购买 / 兑换 / Transaction.updates → 立刻 grantPremium（写 App Group + 刷新 UI）
//  2. 冷启动用 currentEntitlements 对齐；已是高级版则绝不被「瞬时读空」冲掉
//  3. 只有「恢复购买确认无权益」或「交易被撤销」才会收回高级版
//

import Foundation
import StoreKit
import UIKit
import Observation
import ReadSnapShareSupport

@MainActor
@Observable
final class LicenseStore {
    static let shared = LicenseStore()

    private(set) var status: LicenseStatus = .trial
    private(set) var product: Product?
    private(set) var purchaseDate: Date?
    private(set) var isBusy = false
    private(set) var lastErrorMessage: String?
    private(set) var toastMessage: String?

    private var updatesTask: Task<Void, Never>?

    private init() {
        LicenseGate.ensureTrialStarted()
        purchaseDate = LicenseGate.premiumPurchasedAt
        applyStatusFromGate()
    }

    var displayPrice: String {
        product?.displayPrice ?? "¥12"
    }

    var remainingTrialDays: Int { LicenseGate.remainingTrialDays }
    var freeNoteLimit: Int { LicenseGate.freeNoteLimit }

    func canCreateNote(currentCount: Int) -> Bool {
        LicenseGate.canCreateNote(currentCount: currentCount)
    }

    var canBatchExport: Bool { LicenseGate.canBatchExport }

    func remainingFreeSlots(currentCount: Int) -> Int {
        LicenseGate.remainingFreeSlots(currentCount: currentCount)
    }

    // MARK: - Lifecycle

    func start() {
        LicenseGate.ensureTrialStarted()
        updatesTask?.cancel()
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                await self?.handleTransactionUpdate(result)
            }
        }
        Task { await refresh() }
    }

    /// 启动 / 回前台：发现权益则解锁；已解锁则保持，避免读空冲掉
    func refresh() async {
        await loadProduct()
        if let transaction = await activePremiumTransaction() {
            grantPremium(using: transaction)
        } else {
            // 不在这里收回：购买弹窗关闭时 entitlements 可能短暂为空
            purchaseDate = LicenseGate.premiumPurchasedAt
            applyStatusFromGate()
        }
    }

    func updateCachedNoteCount(_ count: Int) {
        LicenseGate.setCachedNoteCount(count)
    }

    // MARK: - Purchase

    @discardableResult
    func purchase() async -> Bool {
        guard !isBusy else { return status == .premium }
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            if product == nil {
                await loadProduct()
            }
            guard let product else {
                lastErrorMessage = String(localized: "license.error.noProduct")
                return false
            }
            // 防御商品 ID，避免买错品却显示成功
            guard product.id == LicenseGate.productID else {
                lastErrorMessage = String(localized: "license.error.noProduct")
                return false
            }

            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                guard transaction.productID == LicenseGate.productID else {
                    lastErrorMessage = String(localized: "license.error.noProduct")
                    return false
                }
                guard transaction.revocationDate == nil else {
                    lastErrorMessage = String(localized: "license.error.noPurchase")
                    return false
                }
                await finishAndGrant(transaction)
                toastMessage = String(localized: "license.toast.unlocked")
                return true

            case .userCancelled, .pending:
                return false

            @unknown default:
                return false
            }
        } catch {
            lastErrorMessage = error.localizedDescription
            return false
        }
    }

    func restore() async {
        guard !isBusy else { return }
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            try await AppStore.sync()
            if let transaction = await activePremiumTransaction() {
                grantPremium(using: transaction)
                toastMessage = String(localized: "license.toast.restored")
            } else {
                // 恢复购买是用户主动对齐：确认无权益才收回
                revokePremiumLocally()
                lastErrorMessage = String(localized: "license.error.noPurchase")
            }
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    func presentOfferCodeRedeem() async {
        guard !isBusy else { return }
        isBusy = true
        lastErrorMessage = nil
        defer { isBusy = false }

        do {
            let scene = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .first(where: { $0.activationState == .foregroundActive })
                ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
            guard let scene else { return }

            try await AppStore.presentOfferCodeRedeemSheet(in: scene)

            // 兑换结果走 Transaction.updates；这里再扫一遍权益兜底
            if let transaction = await activePremiumTransaction() {
                grantPremium(using: transaction)
                toastMessage = String(localized: "license.toast.redeemed")
            }
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    func clearToast() {
        toastMessage = nil
    }

    func clearError() {
        lastErrorMessage = nil
    }

    // MARK: - Grant / revoke（唯一写入口）

    private func finishAndGrant(_ transaction: Transaction) async {
        await transaction.finish()
        grantPremium(using: transaction)
    }

    private func grantPremium(using transaction: Transaction) {
        LicenseGate.setPremiumPurchasedAt(transaction.purchaseDate)
        LicenseGate.setPremiumUnlocked(true)
        purchaseDate = transaction.purchaseDate
        status = .premium
    }

    private func revokePremiumLocally() {
        LicenseGate.setPremiumUnlocked(false)
        purchaseDate = nil
        applyStatusFromGate()
    }

    private func applyStatusFromGate() {
        status = LicenseGate.status
    }

    // MARK: - StoreKit reads

    private func loadProduct() async {
        do {
            let products = try await Product.products(for: [LicenseGate.productID])
            product = products.first { $0.id == LicenseGate.productID }
        } catch {
            product = nil
        }
    }

    private func activePremiumTransaction() async -> Transaction? {
        for await result in Transaction.currentEntitlements {
            if let transaction = activePremium(from: result) {
                return transaction
            }
        }
        for await result in Transaction.unfinished {
            if let transaction = activePremium(from: result) {
                await transaction.finish()
                return transaction
            }
        }
        return nil
    }

    private func activePremium(from result: VerificationResult<Transaction>) -> Transaction? {
        guard let transaction = try? checkVerified(result) else { return nil }
        guard transaction.productID == LicenseGate.productID,
              transaction.revocationDate == nil else { return nil }
        return transaction
    }

    private func handleTransactionUpdate(_ result: VerificationResult<Transaction>) async {
        guard let transaction = try? checkVerified(result) else { return }
        guard transaction.productID == LicenseGate.productID else { return }

        if transaction.revocationDate != nil {
            revokePremiumLocally()
            await transaction.finish()
            return
        }

        await finishAndGrant(transaction)
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified(_, let error):
            throw error
        case .verified(let value):
            return value
        }
    }
}
