//
//  AppTheme.swift
//  ReadSnap
//

import SwiftUI

enum AppTheme {
    // MARK: - Surfaces
    static let listBackground = Color(hex: 0xFFFDF7)
    static let detailBackground = Color(hex: 0xFBF4DE)
    static let cardBackground = Color.white
    static let sheetBackground = Color(hex: 0xFFFDF7)
    static let sourceBlockBackground = Color.white.opacity(0.85)
    static let shotBackground = Color(hex: 0xFFF9EA)

    // MARK: - Ink
    static let ink = Color(hex: 0x2C2C2A)
    static let inkSecondary = Color(hex: 0x5F5E5A)
    static let inkMuted = Color(hex: 0x888780)
    static let inkFaint = Color(hex: 0xB4B2A9)
    static let excerpt = Color(hex: 0x3A3A36)
    static let sourceText = Color(hex: 0x3A3222)
    static let thoughtText = Color(hex: 0x55524A)
    static let shotText = Color(hex: 0x4A4128)

    // MARK: - Accents
    static let gold = Color(hex: 0xD9A72E)
    static let goldSoft = Color(hex: 0xD9C58A)
    static let goldInk = Color(hex: 0x633806)
    static let goldMuted = Color(hex: 0xB49A5E)
    static let cream = Color(hex: 0xFAEEDA)
    static let chipFill = Color(hex: 0xF5EDD6)
    static let chipInk = Color(hex: 0x854F0B)
    static let chipGrayFill = Color(hex: 0xF1EFE8)
    static let detailChipFill = Color(hex: 0xF3E5BC)
    static let cardBorder = Color(hex: 0xE8E5DB)
    static let selectBorder = Color(hex: 0xD9A72E)
    static let buttonBorder = Color(hex: 0xD3D1C7)
    static let voiceIconFill = Color(hex: 0xE1F0E4)
    static let voiceIconInk = Color(hex: 0x0F6E56)
    static let ocrBorder = Color(hex: 0xE3D6AC)
    static let ocrHint = Color(hex: 0xC9B98A)
    static let dividerGold = Color(hex: 0xC9A94E)
    static let dockBackground = Color(hex: 0x2C2C2A).opacity(0.92)

    // MARK: - Typography
    static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func sans(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

enum DateFormatters {
    static let monthHeader: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月"
        return f
    }()

    static let noteCard: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日 HH:mm"
        return f
    }()

    static let thoughtSource: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f
    }()

    static let timeOnly: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm"
        return f
    }()
}
