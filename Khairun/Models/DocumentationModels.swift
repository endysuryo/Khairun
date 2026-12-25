import Foundation

/// Eyebrow category label displayed at the top of a documentation article (DocC style).
enum DocCategoryKind: String, CaseIterable, Equatable {
    case overview = "OVERVIEW"
    case guide = "ARTICLE"
    case reference = "REFERENCE"
    case troubleshooting = "TROUBLESHOOTING"

    var badgeTitle: String { rawValue }
}

/// Semantic callout box style inside a documentation article.
enum DocCalloutKind: String, CaseIterable, Equatable {
    case note
    case tip
    case important
    case warning

    var defaultTitle: String {
        switch self {
        case .note: return "Note"
        case .tip: return "Tip"
        case .important: return "Important"
        case .warning: return "Warning"
        }
    }

    var symbolName: String {
        switch self {
        case .note: return "info.circle.fill"
        case .tip: return "lightbulb.fill"
        case .important: return "exclamationmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        }
    }
}

/// One numbered step inside a step-by-step tutorial block.
struct DocStep: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let code: String?

    init(id: String? = nil, title: String, detail: String, code: String? = nil) {
        self.id = id ?? title
        self.title = title
        self.detail = detail
        self.code = code
    }
}

/// One key-value definition pair inside a structured list block.
struct DocKeyValue: Identifiable, Equatable {
    let id: String
    let key: String
    let value: String

    init(key: String, value: String) {
        self.id = key
        self.key = key
        self.value = value
    }
}

/// Anchor item rendered in the "On This Page" right-hand outline.
struct DocHeadingItem: Identifiable, Equatable {
    let id: String
    let level: Int
    let text: String
}

/// Rich structured content block rendered natively in `DocumentationView`.
enum DocBlock: Equatable {
    case heading(id: String, level: Int, text: String)
    case paragraph(String)
    case callout(kind: DocCalloutKind, title: String, body: String)
    case codeBlock(language: String?, title: String?, code: String)
    case bulletList([String])
    case numberedSteps([DocStep])
    case table(headers: [String], rows: [[String]])
    case keyValueList([DocKeyValue])
    case topicLinks(title: String, articleIDs: [String])

    /// Plain-text projection used by full-text search and snippet extraction.
    var searchableText: String {
        switch self {
        case .heading(_, _, let text):
            return text
        case .paragraph(let text):
            return Self.stripInlineMarkdown(text)
        case .callout(_, let title, let body):
            return "\(title) \(Self.stripInlineMarkdown(body))"
        case .codeBlock(let language, let title, let code):
            return [language, title, code].compactMap { $0 }.joined(separator: " ")
        case .bulletList(let items):
            return items.map(Self.stripInlineMarkdown).joined(separator: " ")
        case .numberedSteps(let steps):
            return steps.map { "\($0.title) \(Self.stripInlineMarkdown($0.detail)) \($0.code ?? "")" }
                .joined(separator: " ")
        case .table(let headers, let rows):
            let headerLine = headers.map(Self.stripInlineMarkdown).joined(separator: " ")
            let rowLines = rows.flatMap { $0 }.map(Self.stripInlineMarkdown).joined(separator: " ")
            return "\(headerLine) \(rowLines)"
        case .keyValueList(let items):
            return items.map { "\($0.key) \(Self.stripInlineMarkdown($0.value))" }.joined(separator: " ")
        case .topicLinks(let title, _):
            return title
        }
    }

    static func stripInlineMarkdown(_ input: String) -> String {
        input
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "**", with: "")
    }
}

/// One documentation page within a section.
struct DocArticle: Identifiable, Equatable, Hashable {
    let id: String
    let sectionID: String
    let title: String
    let summary: String
    let kind: DocCategoryKind
    let symbolName: String
    let keywords: [String]
    let blocks: [DocBlock]

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: DocArticle, rhs: DocArticle) -> Bool {
        lhs.id == rhs.id
    }

    /// Extracted H2/H3 headings for the "On This Page" table of contents.
    var tableOfContents: [DocHeadingItem] {
        blocks.compactMap { block in
            if case .heading(let id, let level, let text) = block {
                return DocHeadingItem(id: id, level: level, text: text)
            }
            return nil
        }
    }

    /// Concatenated plain text of all blocks in the article.
    var plainBodyText: String {
        blocks.map(\.searchableText).joined(separator: "\n")
    }
}

/// Sidebar documentation section grouping related articles.
struct DocSection: Identifiable, Equatable {
    let id: String
    let title: String
    let symbolName: String
    let articles: [DocArticle]
}

/// Ranked search hit returned by `DocSearchEngine`.
struct DocSearchResult: Identifiable, Equatable {
    let article: DocArticle
    let sectionTitle: String
    let score: Int
    let snippet: String

    var id: String { article.id }
}

/// Full-text search and ranking utility across the documentation catalog.
enum DocSearchEngine {
    static func search(query rawQuery: String, in sections: [DocSection]) -> [DocSearchResult] {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let normalizedQuery = trimmed.lowercased()
        let tokens = normalizedQuery
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .filter { !$0.isEmpty }

        guard !tokens.isEmpty else { return [] }

        var results: [DocSearchResult] = []

        for section in sections {
            for article in section.articles {
                let titleLower = article.title.lowercased()
                let summaryLower = DocBlock.stripInlineMarkdown(article.summary).lowercased()
                let keywordsLower = article.keywords.map { $0.lowercased() }
                let headingsText = article.tableOfContents.map(\.text).joined(separator: " ")
                let headingsLower = headingsText.lowercased()
                let bodyPlain = article.plainBodyText
                let bodyLower = bodyPlain.lowercased()

                let combinedLower = [
                    titleLower,
                    summaryLower,
                    keywordsLower.joined(separator: " "),
                    headingsLower,
                    bodyLower
                ].joined(separator: "\n")

                // Every query token must match somewhere in the article.
                let allTokensMatch = tokens.allSatisfy { combinedLower.contains($0) }
                guard allTokensMatch else { continue }

                var score = 0

                if titleLower == normalizedQuery {
                    score += 140
                } else if titleLower.hasPrefix(normalizedQuery) {
                    score += 100
                } else if titleLower.contains(normalizedQuery) {
                    score += 75
                }

                if keywordsLower.contains(where: { $0 == normalizedQuery }) {
                    score += 65
                } else if keywordsLower.contains(where: { $0.contains(normalizedQuery) }) {
                    score += 45
                }

                if summaryLower.contains(normalizedQuery) {
                    score += 35
                }
                if headingsLower.contains(normalizedQuery) {
                    score += 30
                }
                if bodyLower.contains(normalizedQuery) {
                    score += 15
                }

                for token in tokens {
                    if titleLower.contains(token) { score += 25 }
                    if keywordsLower.contains(where: { $0.contains(token) }) { score += 18 }
                    if headingsLower.contains(token) { score += 12 }
                    if summaryLower.contains(token) { score += 10 }
                    if bodyLower.contains(token) { score += 5 }
                }

                let snippet = buildSnippet(
                    article: article,
                    normalizedQuery: normalizedQuery,
                    firstToken: tokens[0]
                )

                results.append(
                    DocSearchResult(
                        article: article,
                        sectionTitle: section.title,
                        score: score,
                        snippet: snippet
                    )
                )
            }
        }

        return results.sorted { lhs, rhs in
            if lhs.score != rhs.score {
                return lhs.score > rhs.score
            }
            return lhs.article.title < rhs.article.title
        }
    }

    private static func buildSnippet(
        article: DocArticle,
        normalizedQuery: String,
        firstToken: String
    ) -> String {
        let cleanSummary = DocBlock.stripInlineMarkdown(article.summary)
        if cleanSummary.lowercased().contains(normalizedQuery) {
            return cleanSummary
        }

        for block in article.blocks {
            let text = block.searchableText
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let lower = text.lowercased()

            if let range = lower.range(of: normalizedQuery) ?? lower.range(of: firstToken) {
                return extractWindow(in: text, around: range, maxRadius: 72)
            }
        }

        return cleanSummary
    }

    private static func extractWindow(
        in text: String,
        around matchLowerRange: Range<String.Index>,
        maxRadius: Int
    ) -> String {
        let lowerText = text.lowercased()
        let startOffset = lowerText.distance(from: lowerText.startIndex, to: matchLowerRange.lowerBound)
        let matchLength = lowerText.distance(from: matchLowerRange.lowerBound, to: matchLowerRange.upperBound)

        let windowStartOffset = max(0, startOffset - maxRadius)
        let windowEndOffset = min(text.count, startOffset + matchLength + maxRadius)

        guard windowStartOffset <= text.count,
              windowEndOffset <= text.count,
              windowStartOffset <= windowEndOffset else {
            return String(text.prefix(140))
        }

        let startIdx = text.index(text.startIndex, offsetBy: windowStartOffset)
        let endIdx = text.index(text.startIndex, offsetBy: windowEndOffset)
        var slice = String(text[startIdx..<endIdx]).trimmingCharacters(in: .whitespacesAndNewlines)

        if windowStartOffset > 0 {
            slice = "…" + slice
        }
        if windowEndOffset < text.count {
            slice += "…"
        }
        return slice
    }
}

/// Browser-like Back / Forward navigation history stack for the Documentation window.
struct DocNavigationHistory: Equatable {
    private(set) var currentArticleID: String
    private(set) var backStack: [String] = []
    private(set) var forwardStack: [String] = []

    init(initialArticleID: String) {
        self.currentArticleID = initialArticleID
    }

    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }

    mutating func navigate(to articleID: String) {
        guard articleID != currentArticleID else { return }
        backStack.append(currentArticleID)
        currentArticleID = articleID
        forwardStack.removeAll()
    }

    @discardableResult
    mutating func goBack() -> String? {
        guard let previous = backStack.popLast() else { return nil }
        forwardStack.append(currentArticleID)
        currentArticleID = previous
        return previous
    }

    @discardableResult
    mutating func goForward() -> String? {
        guard let next = forwardStack.popLast() else { return nil }
        backStack.append(currentArticleID)
        currentArticleID = next
        return next
    }
}
