import AppKit
import Foundation
import UniformTypeIdentifiers

/// Filter modes for log viewers.
enum LogFilterMode: String, CaseIterable, Identifiable {
    case all = "All"
    case warningsAndErrors = "Warn / Error"
    case errorsOnly = "Errors"

    var id: String { rawValue }

    func matches(_ entry: LogEntry) -> Bool {
        switch self {
        case .all:
            return true
        case .warningsAndErrors:
            return entry.severity == .warning || entry.severity == .error
        case .errorsOnly:
            return entry.severity == .error
        }
    }
}

/// Converts `LogEntry` ANSI segments into styled `NSAttributedString` instances
/// with clickable URLs and adaptive macOS light/dark colors.
enum LogAttributedStringBuilder {
    private static let urlRegex: NSRegularExpression = {
        let pattern = #"https?://[^\s"'<>)\]]+"#
        return try! NSRegularExpression(pattern: pattern, options: [])
    }()

    static func attributedString(
        for entry: LogEntry,
        baseFont: NSFont,
        prefix: NSAttributedString? = nil
    ) -> NSMutableAttributedString {
        let result = NSMutableAttributedString()
        if let prefix {
            result.append(prefix)
        }

        let contentStart = result.length
        if entry.segments.isEmpty {
            if !entry.plainText.isEmpty {
                result.append(NSAttributedString(
                    string: entry.plainText,
                    attributes: [
                        .font: baseFont,
                        .foregroundColor: NSColor.labelColor
                    ]
                ))
            }
        } else {
            for segment in entry.segments {
                let attrs = attributes(for: segment.style, baseFont: baseFont)
                result.append(NSAttributedString(string: segment.text, attributes: attrs))
            }
        }

        applyClickableLinks(in: result, plainText: entry.plainText, offset: contentStart)
        return result
    }

    static func attributes(for style: ANSIStyle, baseFont: NSFont) -> [NSAttributedString.Key: Any] {
        var font = baseFont
        if style.isBold || style.isItalic {
            var traits: NSFontTraitMask = []
            if style.isBold { traits.insert(.boldFontMask) }
            if style.isItalic { traits.insert(.italicFontMask) }
            font = NSFontManager.shared.convert(baseFont, toHaveTrait: traits)
        }

        var fgColor = style.foreground.map(nsColor(for:)) ?? NSColor.labelColor
        if style.isDim {
            fgColor = fgColor.withAlphaComponent(0.62)
        }

        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: fgColor
        ]

        if let bg = style.background {
            attrs[.backgroundColor] = nsColor(for: bg)
        }
        if style.isUnderline {
            attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }

        return attrs
    }

    static func nsColor(for color: ANSIColor) -> NSColor {
        switch color {
        case .standard(let idx):
            return standardColor(idx, bright: false)
        case .bright(let idx):
            return standardColor(idx, bright: true)
        case .indexed(let idx):
            return indexedColor(idx)
        case .rgb(let r, let g, let b):
            return NSColor(
                srgbRed: CGFloat(r) / 255.0,
                green: CGFloat(g) / 255.0,
                blue: CGFloat(b) / 255.0,
                alpha: 1.0
            )
        }
    }

    private static func adaptiveColor(light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let (r, g, b) = isDark ? dark : light
            return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
        }
    }

    private static func standardColor(_ idx: UInt8, bright: Bool) -> NSColor {
        switch (idx, bright) {
        case (0, false): return adaptiveColor(light: (0.14, 0.16, 0.18), dark: (0.48, 0.52, 0.58))
        case (0, true):  return adaptiveColor(light: (0.34, 0.38, 0.42), dark: (0.60, 0.65, 0.70))
        case (1, false): return adaptiveColor(light: (0.76, 0.14, 0.16), dark: (0.98, 0.46, 0.44))
        case (1, true):  return adaptiveColor(light: (0.82, 0.18, 0.20), dark: (1.00, 0.56, 0.52))
        case (2, false): return adaptiveColor(light: (0.09, 0.47, 0.22), dark: (0.34, 0.83, 0.44))
        case (2, true):  return adaptiveColor(light: (0.07, 0.52, 0.24), dark: (0.45, 0.90, 0.54))
        case (3, false): return adaptiveColor(light: (0.58, 0.38, 0.00), dark: (0.94, 0.76, 0.30))
        case (3, true):  return adaptiveColor(light: (0.62, 0.40, 0.00), dark: (0.98, 0.84, 0.40))
        case (4, false): return adaptiveColor(light: (0.08, 0.35, 0.78), dark: (0.44, 0.70, 1.00))
        case (4, true):  return adaptiveColor(light: (0.12, 0.42, 0.86), dark: (0.56, 0.78, 1.00))
        case (5, false): return adaptiveColor(light: (0.52, 0.18, 0.72), dark: (0.82, 0.58, 0.98))
        case (5, true):  return adaptiveColor(light: (0.62, 0.18, 0.64), dark: (0.92, 0.64, 0.96))
        case (6, false): return adaptiveColor(light: (0.05, 0.44, 0.52), dark: (0.34, 0.82, 0.88))
        case (6, true):  return adaptiveColor(light: (0.04, 0.48, 0.56), dark: (0.48, 0.89, 0.95))
        case (7, false): return adaptiveColor(light: (0.28, 0.32, 0.36), dark: (0.84, 0.88, 0.92))
        case (7, true):  return NSColor.labelColor
        default:         return NSColor.labelColor
        }
    }

    private static func indexedColor(_ idx: UInt8) -> NSColor {
        if idx < 8 {
            return standardColor(idx, bright: false)
        }
        if idx < 16 {
            return standardColor(idx - 8, bright: true)
        }
        if idx < 232 {
            let cube = Int(idx) - 16
            let rIdx = cube / 36
            let gIdx = (cube % 36) / 6
            let bIdx = cube % 6
            let levels: [CGFloat] = [0, 95, 135, 175, 215, 255]
            return NSColor(
                srgbRed: levels[rIdx] / 255.0,
                green: levels[gIdx] / 255.0,
                blue: levels[bIdx] / 255.0,
                alpha: 1.0
            )
        }
        let gray = CGFloat(8 + (Int(idx) - 232) * 10) / 255.0
        return NSColor(srgbRed: gray, green: gray, blue: gray, alpha: 1.0)
    }

    private static func applyClickableLinks(
        in attributed: NSMutableAttributedString,
        plainText: String,
        offset: Int
    ) {
        guard plainText.contains("http://") || plainText.contains("https://") else { return }
        let fullRange = NSRange(plainText.startIndex..<plainText.endIndex, in: plainText)
        let matches = urlRegex.matches(in: plainText, options: [], range: fullRange)
        for match in matches {
            guard let swiftRange = Range(match.range, in: plainText) else { continue }
            var rawURL = String(plainText[swiftRange])
            while let last = rawURL.last, ".,;:!?".contains(last) {
                rawURL.removeLast()
            }
            guard let url = URL(string: rawURL) else { continue }
            let adjustedLength = rawURL.utf16.count
            let targetRange = NSRange(location: offset + match.range.location, length: adjustedLength)
            if NSMaxRange(targetRange) <= attributed.length {
                attributed.addAttribute(.link, value: url, range: targetRange)
                attributed.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: targetRange)
            }
        }
    }
}

/// Safe search matcher for log text supporting substring and regex queries.
enum LogSearchMatcher {
    static func matchRanges(in text: String, query: String, isRegex: Bool) -> (ranges: [NSRange], error: String?) {
        guard !query.isEmpty, !text.isEmpty else {
            return ([], nil)
        }

        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)

        if isRegex {
            do {
                let regex = try NSRegularExpression(pattern: query, options: [.caseInsensitive])
                let matches = regex.matches(in: text, options: [], range: fullRange)
                    .map(\.range)
                    .filter { $0.length > 0 }
                return (matches, nil)
            } catch {
                return ([], "Invalid regex")
            }
        } else {
            var ranges: [NSRange] = []
            var searchStart = 0
            while searchStart < nsText.length {
                let searchRange = NSRange(location: searchStart, length: nsText.length - searchStart)
                let found = nsText.range(of: query, options: [.caseInsensitive], range: searchRange)
                if found.location == NSNotFound || found.length == 0 {
                    break
                }
                ranges.append(found)
                searchStart = NSMaxRange(found)
            }
            return (ranges, nil)
        }
    }
}

/// Exports plain-text logs to a `.log` file via `NSSavePanel`.
enum LogExporter {
    static func export(title: String, lines: [String]) {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.plainText]

        let slug = title
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let timestamp = formatter.string(from: Date())
        panel.nameFieldStringValue = "\(slug.isEmpty ? "khairun" : slug)-\(timestamp).log"

        guard panel.runModal() == .OK, let url = panel.url else { return }

        let header = "# Khairun Log Export — \(title)\n# Exported: \(ISO8601DateFormatter().string(from: Date()))\n# Lines: \(lines.count)\n\n"
        let body = header + lines.joined(separator: "\n") + "\n"
        try? body.write(to: url, atomically: true, encoding: .utf8)
    }
}
