import Foundation

/// Pure-Foundation ANSI SGR parser that converts raw terminal output lines into
/// structured `ANSISegment` runs while stripping non-color control sequences.
enum ANSILogParser {
    /// Matches CSI sequences (`ESC [ ... final`), OSC sequences (`ESC ] ... BEL/ST`),
    /// and 2-byte ESC sequences.
    private static let escapeRegex: NSRegularExpression = {
        let pattern = "\u{001B}(?:\\[([0-9;?]*)([ -/]*[@-~])|\\][^\u{0007}\u{001B}]*(?:\u{0007}|\u{001B}\\\\)|[@-Z\\\\-_])"
        return try! NSRegularExpression(pattern: pattern, options: [])
    }()

    /// Strips all ANSI escape sequences from `text`.
    static func stripANSI(from text: String) -> String {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        return escapeRegex.stringByReplacingMatches(in: text, options: [], range: nsRange, withTemplate: "")
    }

    /// Parses a single line with ANSI escape codes, updating `style` in place so
    /// styling can carry over across multi-line terminal output.
    static func parseLine(
        _ rawLine: String,
        style: inout ANSIStyle
    ) -> (plainText: String, segments: [ANSISegment], severity: LogSeverity) {
        let fullNSRange = NSRange(rawLine.startIndex..<rawLine.endIndex, in: rawLine)
        let matches = escapeRegex.matches(in: rawLine, options: [], range: fullNSRange)

        if matches.isEmpty {
            let segments = rawLine.isEmpty ? [] : [ANSISegment(text: rawLine, style: style)]
            let severity = inferSeverity(plainText: rawLine, segments: segments)
            return (rawLine, segments, severity)
        }

        var segments: [ANSISegment] = []
        var plainParts: [String] = []
        var cursor = rawLine.startIndex

        for match in matches {
            guard let matchRange = Range(match.range, in: rawLine) else { continue }

            if cursor < matchRange.lowerBound {
                let textChunk = String(rawLine[cursor..<matchRange.lowerBound])
                if !textChunk.isEmpty {
                    plainParts.append(textChunk)
                    appendSegment(textChunk, style: style, to: &segments)
                }
            }

            // Check if this is an SGR sequence: `ESC [ <params> m`
            if match.numberOfRanges >= 3,
               let finalRange = Range(match.range(at: 2), in: rawLine),
               rawLine[finalRange] == "m" {
                let paramsString: String
                if let paramRange = Range(match.range(at: 1), in: rawLine) {
                    paramsString = String(rawLine[paramRange])
                } else {
                    paramsString = ""
                }
                applySGR(paramsString, to: &style)
            }

            cursor = matchRange.upperBound
        }

        if cursor < rawLine.endIndex {
            let tail = String(rawLine[cursor..<rawLine.endIndex])
            if !tail.isEmpty {
                plainParts.append(tail)
                appendSegment(tail, style: style, to: &segments)
            }
        }

        let plainText = plainParts.joined()
        let severity = inferSeverity(plainText: plainText, segments: segments)
        return (plainText, segments, severity)
    }

    /// Parses a single line without carrying style state to subsequent lines.
    static func parseLine(_ rawLine: String) -> (plainText: String, segments: [ANSISegment], severity: LogSeverity) {
        var style = ANSIStyle.default
        return parseLine(rawLine, style: &style)
    }

    // MARK: - SGR Application

    private static func appendSegment(_ text: String, style: ANSIStyle, to segments: inout [ANSISegment]) {
        if let last = segments.last, last.style == style {
            segments[segments.count - 1] = ANSISegment(text: last.text + text, style: style)
        } else {
            segments.append(ANSISegment(text: text, style: style))
        }
    }

    private static func applySGR(_ paramsString: String, to style: inout ANSIStyle) {
        if paramsString.isEmpty {
            style = .default
            return
        }

        let codes: [Int] = paramsString.split(separator: ";", omittingEmptySubsequences: false).map { token in
            token.isEmpty ? 0 : (Int(token) ?? 0)
        }

        var idx = 0
        while idx < codes.count {
            let code = codes[idx]
            switch code {
            case 0:
                style = .default
            case 1:
                style.isBold = true
            case 2:
                style.isDim = true
            case 3:
                style.isItalic = true
            case 4:
                style.isUnderline = true
            case 22:
                style.isBold = false
                style.isDim = false
            case 23:
                style.isItalic = false
            case 24:
                style.isUnderline = false
            case 30...37:
                style.foreground = .standard(UInt8(code - 30))
            case 39:
                style.foreground = nil
            case 40...47:
                style.background = .standard(UInt8(code - 40))
            case 49:
                style.background = nil
            case 90...97:
                style.foreground = .bright(UInt8(code - 90))
            case 100...107:
                style.background = .bright(UInt8(code - 100))
            case 38, 48:
                let isForeground = (code == 38)
                if idx + 1 < codes.count {
                    let mode = codes[idx + 1]
                    if mode == 5, idx + 2 < codes.count {
                        let colorIndex = UInt8(clamping: codes[idx + 2])
                        if isForeground {
                            style.foreground = .indexed(colorIndex)
                        } else {
                            style.background = .indexed(colorIndex)
                        }
                        idx += 2
                    } else if mode == 2, idx + 4 < codes.count {
                        let r = UInt8(clamping: codes[idx + 2])
                        let g = UInt8(clamping: codes[idx + 3])
                        let b = UInt8(clamping: codes[idx + 4])
                        if isForeground {
                            style.foreground = .rgb(r, g, b)
                        } else {
                            style.background = .rgb(r, g, b)
                        }
                        idx += 4
                    }
                }
            default:
                break
            }
            idx += 1
        }
    }

    // MARK: - Severity Heuristics

    private static func inferSeverity(plainText: String, segments: [ANSISegment]) -> LogSeverity {
        let lower = plainText.lowercased()

        // Strong error indicators
        if lower.contains("[khairun error]")
            || lower.contains("error:")
            || lower.contains("err!")
            || lower.contains("fatal")
            || lower.contains("panic:")
            || lower.contains("traceback (most recent call last)")
            || lower.contains("unhandledpromiserejection")
            || lower.contains("syntaxerror")
            || lower.contains("referenceerror")
            || lower.contains("typeerror")
            || lower.contains("failed to compile")
            || lower.hasPrefix("error ")
            || lower.contains(" [error]")
            || lower.contains(" level=error") {
            return .error
        }

        // Strong warning indicators
        if lower.contains("warn:")
            || lower.contains("warning:")
            || lower.contains(" [warn]")
            || lower.contains(" [warning]")
            || lower.contains("deprecated")
            || lower.hasPrefix("warn ")
            || lower.hasPrefix("warning ") {
            return .warning
        }

        // ANSI red/yellow foreground hint when line has non-whitespace text
        if !plainText.trimmingCharacters(in: .whitespaces).isEmpty {
            let hasRed = segments.contains { seg in
                guard !seg.text.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
                switch seg.style.foreground {
                case .standard(1), .bright(1), .indexed(1), .indexed(9), .indexed(196):
                    return true
                default:
                    return false
                }
            }
            if hasRed {
                return .error
            }
        }

        return .normal
    }
}
