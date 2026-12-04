import Foundation
import UIKit
import ReadSnapKit

enum NoteExporter {
    enum ExportError: Error {
        case empty
        case encodeFailed
        case writeFailed
    }

    // MARK: - Public

    /// 按格式生成可分享的文件。Markdown 会同时给出「预览 HTML」和「md+图片 zip」。
    static func exportFiles(format: ExportFormat, notes: [Note]) throws -> [URL] {
        guard !notes.isEmpty else { throw ExportError.empty }
        switch format {
        case .markdown:
            return try makeMarkdownPackage(notes: notes)
        case .plain:
            return [try makePlainTextFile(notes: notes)]
        case .image:
            return [try makeLongImageFile(notes: notes)]
        }
    }

    /// 兼容单文件分享；Markdown 优先返回可直接打开看图的 HTML
    static func exportFile(format: ExportFormat, notes: [Note]) throws -> URL {
        try exportFiles(format: format, notes: notes)[0]
    }

    // MARK: - Markdown 包（预览 HTML + notes.md + images/）

    /// 返回 [预览.html, 完整.zip]。快速查看/双击请开 HTML；zip 里仍有 md 与图片文件夹。
    private static func makeMarkdownPackage(notes: [Note]) throws -> [URL] {
        let stamp = fileStamp()
        let rootName = "ReadSnap-\(stamp)"
        var entries: [(path: String, data: Data)] = []
        var imageIndex = 0
        var mdParts: [String] = []
        var htmlSections: [String] = []

        for note in notes {
            var imageRelatives: [String] = []
            var imageJPEGs: [Data] = []
            for path in note.allImagePaths {
                guard let image = ImageStore.load(relativePath: path),
                      let data = image.jpegData(compressionQuality: 0.92)
                else { continue }
                imageIndex += 1
                let name = String(format: "shot-%03d.jpg", imageIndex)
                let relative = "images/\(name)"
                imageRelatives.append(relative)
                imageJPEGs.append(data)
                entries.append((path: "\(rootName)/\(relative)", data: data))
            }
            mdParts.append(markdownBlock(for: note, imageRelativePaths: imageRelatives))
            htmlSections.append(htmlBlock(for: note, imageJPEGs: imageJPEGs))
        }

        let markdown = mdParts.joined(separator: "\n\n---\n\n") + "\n"
        guard let mdData = markdown.data(using: .utf8) else { throw ExportError.encodeFailed }
        entries.insert((path: "\(rootName)/notes.md", data: mdData), at: 0)

        let html = htmlDocument(sections: htmlSections, stamp: stamp)
        guard let htmlData = html.data(using: .utf8) else { throw ExportError.encodeFailed }
        let previewName = String(localized: "打开预览.html")
        entries.insert((path: "\(rootName)/\(previewName)", data: htmlData), at: 0)

        let htmlURL = try tempURL(named: String(localized: "ReadSnap-\(stamp)-预览.html"))
        try htmlData.write(to: htmlURL, options: .atomic)

        let zipURL = try tempURL(named: "ReadSnap-\(stamp).zip")
        try SimpleZip.write(entries: entries, to: zipURL)

        // 分享时 HTML 在前：快速查看 / 双击即可看到截图；zip 仍带 md+images
        return [htmlURL, zipURL]
    }

    private static func markdownBlock(for note: Note, imageRelativePaths: [String]) -> String {
        let title = note.title?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? note.displayTitle.nilIfEmpty
            ?? String(localized: "未命名")
        let tags = note.userTags.isEmpty
            ? "—"
            : note.userTags.map { "#\(L10n.displayTag($0))" }.joined(separator: " ")
        let time = DateFormatters.noteCard.string(from: note.createdAt)
        let shotLabel = String(localized: "截图")

        var lines: [String] = []
        lines.append("# \(title)")
        lines.append(String(localized: "标签：\(tags)"))
        lines.append(String(localized: "时间：\(time)"))
        if !note.source.isEmpty {
            lines.append(String(localized: "来源：\(L10n.displayTag(note.source))"))
        }
        lines.append("")
        lines.append("## \(String(localized: "原文/截图"))")
        // 与详情页一致：先全部截图，再 OCR 文字
        for (idx, imageRelativePath) in imageRelativePaths.enumerated() {
            let alt = imageRelativePaths.count > 1
                ? "\(shotLabel) \(idx + 1)"
                : shotLabel
            lines.append("![\(alt)](./\(imageRelativePath))")
            lines.append("")
        }
        if let text = note.sourceText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            lines.append(text)
        } else if imageRelativePaths.isEmpty {
            lines.append(String(localized: "（无文字）"))
        }
        lines.append("")
        lines.append("## \(String(localized: "我的想法"))")
        let thoughts = note.sortedThoughts
        if thoughts.isEmpty {
            lines.append(String(localized: "（暂无想法）"))
        } else {
            for thought in thoughts {
                let t = DateFormatters.timeOnly.string(from: thought.createdAt)
                lines.append("- [\(t)] \(thought.text)")
            }
        }
        return lines.joined(separator: "\n")
    }

    private static func htmlBlock(for note: Note, imageJPEGs: [Data]) -> String {
        let title = (note.title?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? note.displayTitle.nilIfEmpty
            ?? String(localized: "未命名")).htmlEscaped
        let tags = note.userTags.isEmpty
            ? "—"
            : note.userTags.map { "#\(L10n.displayTag($0))" }.joined(separator: " ")
        let time = DateFormatters.noteCard.string(from: note.createdAt)
        let source = L10n.displayTag(note.source).htmlEscaped
        let shotLabel = String(localized: "截图")

        var body = ""
        body += "<article>\n"
        body += "<h1>\(title)</h1>\n"
        var meta = String(localized: "标签：\(tags) · 时间：\(time)")
        if !note.source.isEmpty {
            meta += String(localized: " · 来源：\(source)")
        }
        body += "<p class=\"meta\">\(meta.htmlEscaped)</p>\n"
        body += "<h2>\(String(localized: "原文/截图").htmlEscaped)</h2>\n"
        // 与详情页一致：先全部截图，再 OCR 文字
        for (idx, imageJPEG) in imageJPEGs.enumerated() {
            let b64 = imageJPEG.base64EncodedString()
            let alt = imageJPEGs.count > 1
                ? "\(shotLabel) \(idx + 1)"
                : shotLabel
            body += "<img class=\"shot\" alt=\"\(alt.htmlEscaped)\" src=\"data:image/jpeg;base64,\(b64)\">\n"
        }
        if let text = note.sourceText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            body += "<p class=\"body\">\(text.htmlEscaped.replacingOccurrences(of: "\n", with: "<br>"))</p>\n"
        } else if imageJPEGs.isEmpty {
            body += "<p class=\"muted\">\(String(localized: "（无文字）").htmlEscaped)</p>\n"
        }
        body += "<h2>\(String(localized: "我的想法").htmlEscaped)</h2>\n"
        let thoughts = note.sortedThoughts
        if thoughts.isEmpty {
            body += "<p class=\"muted\">\(String(localized: "（暂无想法）").htmlEscaped)</p>\n"
        } else {
            body += "<ul>\n"
            for thought in thoughts {
                let t = DateFormatters.timeOnly.string(from: thought.createdAt)
                body += "<li><span class=\"tag\">[\(t)]</span> \(thought.text.htmlEscaped)</li>\n"
            }
            body += "</ul>\n"
        }
        body += "</article>\n"
        return body
    }

    private static func htmlDocument(sections: [String], stamp: String) -> String {
        let lang = L10n.language.rawValue
        let tip = String(localized: "这是可直接查看截图的预览页。同目录（或压缩包内）的 notes.md + images/ 可用于导入笔记软件。")
        return """
        <!DOCTYPE html>
        <html lang="\(lang)">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>ReadSnap \(stamp)</title>
        <style>
          :root { color-scheme: light; }
          body { margin: 0; padding: 28px 20px 48px; font: 16px/1.65 -apple-system, BlinkMacSystemFont, "PingFang SC", "Hiragino Sans", sans-serif; color: #2c2c2a; background: #fbf4de; }
          article { max-width: 720px; margin: 0 auto 36px; padding-bottom: 28px; border-bottom: 1px dashed #d9c58a; }
          article:last-child { border-bottom: 0; }
          h1 { font-size: 22px; margin: 0 0 8px; }
          h2 { font-size: 15px; margin: 22px 0 10px; color: #55524a; }
          .meta { margin: 0; font-size: 13px; color: #888780; }
          .body { margin: 0; white-space: pre-wrap; }
          .muted { color: #888780; }
          .shot { display: block; width: 100%; height: auto; margin: 12px 0; border-radius: 12px; }
          ul { padding-left: 1.2em; margin: 0; }
          li { margin: 8px 0; }
          .tag { color: #888780; font-size: 13px; }
          .tip { max-width: 720px; margin: 0 auto 24px; padding: 12px 14px; font-size: 13px; color: #55524a; background: rgba(255,255,255,.55); border-radius: 10px; }
        </style>
        </head>
        <body>
        <p class="tip">\(tip.htmlEscaped)</p>
        \(sections.joined(separator: "\n"))
        </body>
        </html>
        """
    }

    // MARK: - Plain text file

    private static func makePlainTextFile(notes: [Note]) throws -> URL {
        let body = notes.map { note -> String in
            var lines: [String] = []
            let book = note.bookTitle
                ?? (note.displayTitle.isEmpty ? String(localized: "纯图片") : note.displayTitle)
            let when = DateFormatters.noteCard.string(from: note.createdAt)
            let source = L10n.displayTag(note.source)
            lines.append(String(localized: "\(when) · \(book) · 来自 \(source)"))
            lines.append(String(repeating: "—", count: 24))
            if let text = note.sourceText, !text.isEmpty {
                lines.append(text)
            }
            for thought in note.sortedThoughts {
                lines.append(thought.text)
            }
            return lines.joined(separator: "\n")
        }
        .joined(separator: "\n\n")

        guard let data = body.data(using: .utf8) else { throw ExportError.encodeFailed }
        let url = try tempURL(named: "ReadSnap-\(fileStamp()).txt")
        try data.write(to: url, options: .atomic)
        return url
    }

    // MARK: - Long image PNG

    private static func makeLongImageFile(notes: [Note]) throws -> URL {
        let width: CGFloat = 780
        let padding: CGFloat = 36
        let contentWidth = width - padding * 2

        // 先估算高度
        var cursor: CGFloat = padding
        for (i, note) in notes.enumerated() {
            cursor += measureNoteHeight(note, contentWidth: contentWidth)
            if i < notes.count - 1 { cursor += 28 }
        }
        cursor += padding
        let height = max(cursor, 200)
        // 超长图降低 scale，避免纹理尺寸上限导致空白/失败
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = height > 6000 ? 1 : 2
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        let image = renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor(red: 0xFB / 255, green: 0xF4 / 255, blue: 0xDE / 255, alpha: 1).setFill()
            cg.fill(CGRect(x: 0, y: 0, width: width, height: height))

            var y = padding
            for (i, note) in notes.enumerated() {
                y = drawNote(note, at: y, x: padding, width: contentWidth, context: cg)
                if i < notes.count - 1 {
                    y += 12
                    UIColor(red: 0xD9 / 255, green: 0xC5 / 255, blue: 0x8A / 255, alpha: 0.7).setStroke()
                    cg.setLineWidth(1)
                    cg.setLineDash(phase: 0, lengths: [4, 3])
                    cg.move(to: CGPoint(x: padding, y: y))
                    cg.addLine(to: CGPoint(x: padding + contentWidth, y: y))
                    cg.strokePath()
                    cg.setLineDash(phase: 0, lengths: [])
                    y += 16
                }
            }
        }

        guard let data = image.pngData() else { throw ExportError.encodeFailed }
        let url = try tempURL(named: "ReadSnap-\(fileStamp()).png")
        try data.write(to: url, options: .atomic)
        return url
    }

    private static func measureNoteHeight(_ note: Note, contentWidth: CGFloat) -> CGFloat {
        var h: CGFloat = 0
        let title = displayTitle(note)
        h += ceil(title.height(width: contentWidth, font: .systemFont(ofSize: 22, weight: .semibold)))
        h += 8
        h += 16 // meta
        h += 14
        // 按内容宽度等比完整显示全部图片，不裁切；顺序与详情页一致：图在前
        for path in note.allImagePaths {
            guard let img = ImageStore.load(relativePath: path) else { continue }
            let ratio = img.size.height / max(img.size.width, 1)
            h += contentWidth * ratio + 12
        }
        if let text = note.sourceText, !text.isEmpty {
            h += ceil(text.height(width: contentWidth, font: .systemFont(ofSize: 16)))
            h += 12
        }
        for thought in note.sortedThoughts {
            h += ceil(thought.text.height(width: contentWidth - 12, font: .systemFont(ofSize: 15))) + 18
        }
        h += 8
        return h
    }

    @discardableResult
    private static func drawNote(
        _ note: Note,
        at startY: CGFloat,
        x: CGFloat,
        width: CGFloat,
        context: CGContext
    ) -> CGFloat {
        var y = startY
        let title = displayTitle(note)
        y = drawText(
            title,
            at: CGPoint(x: x, y: y),
            width: width,
            font: .systemFont(ofSize: 22, weight: .semibold),
            color: UIColor(red: 0x2C / 255, green: 0x2C / 255, blue: 0x2A / 255, alpha: 1)
        )

        let tags = note.userTags.map { "#\($0)" }.joined(separator: " ")
        let meta = "\(tags.isEmpty ? "" : tags + " · ")\(DateFormatters.noteCard.string(from: note.createdAt))"
        y = drawText(
            meta,
            at: CGPoint(x: x, y: y + 6),
            width: width,
            font: .systemFont(ofSize: 12),
            color: UIColor(red: 0x88 / 255, green: 0x87 / 255, blue: 0x80 / 255, alpha: 1)
        ) + 10

        for path in note.allImagePaths {
            guard let img = ImageStore.load(relativePath: path) else { continue }
            let ratio = img.size.height / max(img.size.width, 1)
            let drawH = width * ratio
            let rect = CGRect(x: x, y: y, width: width, height: drawH)
            context.saveGState()
            // 圆角仅装饰，不裁切内容（路径与绘制区域同高）
            let pathClip = UIBezierPath(roundedRect: rect, cornerRadius: 12)
            pathClip.addClip()
            // 等比完整绘制整张原图
            img.draw(in: rect)
            context.restoreGState()
            y += drawH + 12
        }

        if let text = note.sourceText, !text.isEmpty {
            y = drawText(
                text,
                at: CGPoint(x: x, y: y),
                width: width,
                font: .systemFont(ofSize: 16),
                color: UIColor(red: 0x3A / 255, green: 0x32 / 255, blue: 0x22 / 255, alpha: 1)
            ) + 10
        }

        for thought in note.sortedThoughts {
            let line = thought.text
            y = drawText(
                line,
                at: CGPoint(x: x + 6, y: y),
                width: width - 12,
                font: .systemFont(ofSize: 15),
                color: UIColor(red: 0x55 / 255, green: 0x52 / 255, blue: 0x4A / 255, alpha: 1)
            ) + 8
        }
        return y
    }

    private static func drawText(
        _ text: String,
        at point: CGPoint,
        width: CGFloat,
        font: UIFont,
        color: UIColor
    ) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
        ]
        let bounding = (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs,
            context: nil
        )
        let rect = CGRect(x: point.x, y: point.y, width: width, height: ceil(bounding.height))
        (text as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attrs, context: nil)
        return point.y + ceil(bounding.height)
    }

    private static func displayTitle(_ note: Note) -> String {
        note.title?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? note.displayTitle.nilIfEmpty
            ?? String(localized: "纯图片")
    }

    // MARK: - Temp files

    private static func tempURL(named name: String) throws -> URL {
        // 用 Caches 而不是 tmp：分享面板打开期间更不容易被系统清掉
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("ReadSnapExport", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        return url
    }

    private static func fileStamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: Date())
    }
}

private extension String {
    var nilIfEmpty: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    var htmlEscaped: String {
        replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    func height(width: CGFloat, font: UIFont) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        let rect = (self as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attrs,
            context: nil
        )
        return ceil(rect.height)
    }
}
