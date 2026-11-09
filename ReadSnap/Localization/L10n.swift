//
//  L10n.swift
//  ReadSnap — 展示层本地化辅助（入库哨兵值仍用中文原文匹配）
//

import Foundation

enum L10n {
    /// 把已知系统标签译成当前界面语言；书名/用户标签原样返回
    static func displayTag(_ tag: String) -> String {
        switch tag {
        case "截图":
            String(localized: "截图")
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
