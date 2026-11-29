import SwiftUI

public enum AppTheme {
    // MARK: - Surfaces
    public static let listBackground = Color(hex: 0xFFFDF7)
    public static let detailBackground = Color(hex: 0xFBF4DE)
    public static let cardBackground = Color.white
    public static let sheetBackground = Color(hex: 0xFFFDF7)
    /// 付费墙 / 高级版状态页纸白（方案 A）
    public static let premiumPaper = Color(hex: 0xFCFBF8)
    public static let sourceBlockBackground = Color.white.opacity(0.85)
    public static let shotBackground = Color(hex: 0xFFF9EA)

    // MARK: - Ink
    public static let ink = Color(hex: 0x2C2C2A)
    /// 纸感金印标题墨色
    public static let premiumInk = Color(hex: 0x26241F)
    public static let inkSecondary = Color(hex: 0x5F5E5A)
    public static let inkMuted = Color(hex: 0x888780)
    public static let inkFaint = Color(hex: 0xB4B2A9)
    public static let premiumDesc = Color(hex: 0x9A988F)
    public static let premiumHairline = Color(hex: 0xF2F0EA)
    public static let excerpt = Color(hex: 0x3A3A36)
    public static let sourceText = Color(hex: 0x3A3222)
    public static let thoughtText = Color(hex: 0x55524A)
    public static let shotText = Color(hex: 0x4A4128)

    // MARK: - Accents
    public static let gold = Color(hex: 0xD9A72E)
    public static let goldSoft = Color(hex: 0xD9C58A)
    public static let goldInk = Color(hex: 0x633806)
    public static let goldMuted = Color(hex: 0xB49A5E)
    /// 纸感金印主色 #A9894F
    public static let premiumGold = Color(hex: 0xA9894F)
    public static let premiumGoldFill = Color(hex: 0xF6EFE2)
    public static let premiumGoldStroke = Color(hex: 0xE5D9BF)
    public static let premiumCloseFill = Color(hex: 0xF1EFE9)
    public static let cream = Color(hex: 0xFAEEDA)
    public static let chipFill = Color(hex: 0xF5EDD6)
    public static let chipInk = Color(hex: 0x854F0B)
    public static let chipGrayFill = Color(hex: 0xF1EFE8)
    public static let detailChipFill = Color(hex: 0xF3E5BC)
    public static let cardBorder = Color(hex: 0xE8E5DB)
    public static let selectBorder = Color(hex: 0xD9A72E)
    public static let buttonBorder = Color(hex: 0xD3D1C7)
    public static let voiceIconFill = Color(hex: 0xE1F0E4)
    public static let voiceIconInk = Color(hex: 0x0F6E56)
    public static let ocrBorder = Color(hex: 0xE3D6AC)
    public static let ocrHint = Color(hex: 0xC9B98A)
    public static let dividerGold = Color(hex: 0xC9A94E)
    public static let dockBackground = Color(hex: 0x2C2C2A).opacity(0.92)

    // MARK: - Typography
    public static func serif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    public static func sans(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
}

public extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

public enum DateFormatters {
    /// 跟随系统偏好语言与地区，不用写死 zh_CN
    private static func make(_ template: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = .autoupdatingCurrent
        f.setLocalizedDateFormatFromTemplate(template)
        return f
    }

    public static let monthHeader: DateFormatter = make("yMMMM")
    public static let noteCard: DateFormatter = make("yMMMdjm")
    public static let thoughtSource: DateFormatter = make("MMMdjm")
    public static let timeOnly: DateFormatter = make("jm")
}
