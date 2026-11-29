//
//  SisterApps.swift
//  ReadSnap — 自家小工具互推（App Store 产品页，无评分引导）
//

import Foundation

enum SisterApps {
    struct Item: Identifiable {
        let id: String
        let nameKey: String
        let tagKey: String
        let blurbKey: String
        let iconAsset: String
        /// App Store Connect Apple ID；未上架时可为空，回落搜索页
        let appleID: String?
        let searchTerm: String

        var storeURL: URL {
            if let appleID, !appleID.isEmpty {
                return URL(string: "https://apps.apple.com/app/id\(appleID)")!
            }
            let encoded = searchTerm.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? searchTerm
            return URL(string: "https://apps.apple.com/search?term=\(encoded)")!
        }
    }

    /// 帧选（已上架）
    static let framePickerAppleID = "6739780350"

    /// 宏观罗盘：ASC 产品页 ID，上架后填入即可直达
    static let macroLensAppleID: String? = nil

    static var catalog: [Item] {
        var items: [Item] = [
            Item(
                id: "framepicker",
                nameKey: "moreApps.app.framePicker.name",
                tagKey: "moreApps.app.framePicker.tag",
                blurbKey: "moreApps.app.framePicker.blurb",
                iconAsset: "CrossPromoFramePicker",
                appleID: framePickerAppleID,
                searchTerm: "帧选"
            ),
        ]
        // 宏观罗盘未上架：填入 appleID 后再展示
        if let macroLensAppleID, !macroLensAppleID.isEmpty {
            items.append(
                Item(
                    id: "macrolens",
                    nameKey: "moreApps.app.macroLens.name",
                    tagKey: "moreApps.app.macroLens.tag",
                    blurbKey: "moreApps.app.macroLens.blurb",
                    iconAsset: "CrossPromoMacroLens",
                    appleID: macroLensAppleID,
                    searchTerm: "宏观罗盘"
                )
            )
        }
        return items
    }
}
