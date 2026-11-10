//
//  L10n.swift
//  ReadSnap — 展示层本地化辅助（入库哨兵值仍用中文原文匹配）
//

import Foundation

enum L10n {
    /// App 支持的界面语言。非中 / 日一律回落英文（与 String Catalog developmentRegion = en 一致）
    enum Language: String {
        case zh
        case en
        case ja
    }

    /// 解析当前应使用的界面语言：仅 zh / ja / en，其余 → en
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
