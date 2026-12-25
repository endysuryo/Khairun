import Foundation

/// Represents an ANSI SGR color independent of AppKit/SwiftUI.
enum ANSIColor: Equatable, Hashable {
    case standard(UInt8) // 0...7
    case bright(UInt8)   // 0...7
    case indexed(UInt8)  // 0...255
    case rgb(UInt8, UInt8, UInt8)
}

/// Active text styling parsed from ANSI SGR escape sequences.
struct ANSIStyle: Equatable, Hashable {
    var foreground: ANSIColor?
    var background: ANSIColor?
    var isBold: Bool = false
    var isDim: Bool = false
    var isItalic: Bool = false
    var isUnderline: Bool = false

    static let `default` = ANSIStyle()

    var isDefault: Bool {
        self == .default
    }
}

/// A contiguous styled text run inside a single log line.
struct ANSISegment: Equatable, Hashable {
    let text: String
    let style: ANSIStyle
}

/// Heuristic severity level used for quick log filtering.
enum LogSeverity: String, CaseIterable, Equatable, Hashable {
    case normal
    case warning
    case error
}

/// Structured log line stored in a session's ring buffer.
struct LogEntry: Identifiable, Equatable {
    let id: UInt64
    let timestamp: Date
    let projectID: UUID
    let plainText: String
    let segments: [ANSISegment]
    let severity: LogSeverity

    init(
        id: UInt64,
        timestamp: Date = Date(),
        projectID: UUID,
        plainText: String,
        segments: [ANSISegment],
        severity: LogSeverity
    ) {
        self.id = id
        self.timestamp = timestamp
        self.projectID = projectID
        self.plainText = plainText
        self.segments = segments
        self.severity = severity
    }
}
