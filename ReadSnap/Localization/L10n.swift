//
//  L10n.swift
//  ReadSnap — 展示层本地化辅助（入库哨兵值仍用中文原文匹配）
//

import Foundation

enum L10n {
    /// 站点文档 / 示例数据用的粗粒度语言；UI 文案由 String Catalog 按系统语言解析
    enum Language: String {
        case zh
        case en
        case ja
    }

    /// 简中/繁中 → zh（站点暂用简中页）；日 → ja；其余 → en
    static var language: Language {
        let candidates = Bundle.main.preferredLocalizations
            + [Locale.current.language.languageCode?.identifier].compactMap { $0 }
        for raw in candidates {
            let code = raw.lowercased()
            if code.hasPrefix("zh") { return .zh }
            if code.hasPrefix("ja") { return .ja }
            if code.hasPrefix("en") { return .en }
        }
        return .en
    }

    /// 把已知系统标签译成当前界面语言；书名/用户标签原样返回
    static func displayTag(_ tag: String) -> String {
        switch tag {
        case "截图":
            String(localized: "截图")
        case "教程":
            String(localized: "教程")
        case "手动创建":
            String(localized: "手动创建")
        case "随手记":
            String(localized: "随手记")
        case "剪贴板":
            String(localized: "剪贴板")
        case "选中文本":
            String(localized: "选中文本")
        case "备忘录":
            String(localized: "备忘录")
        default:
            tag
        }
    }
}
