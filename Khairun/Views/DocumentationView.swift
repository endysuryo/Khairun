import AppKit
import SwiftUI

/// Native macOS Developer Documentation window inspired by Xcode's DocC viewer (`⇧⌘0`).
struct DocumentationView: View {
    @State private var history = DocNavigationHistory(initialArticleID: DocumentationCatalog.defaultArticleID)
    @State private var selectedArticleID: String? = DocumentationCatalog.defaultArticleID
    @State private var expandedSectionIDs: Set<String> = Set(DocumentationCatalog.sections.map(\.id))
    @State private var searchQuery = ""
    @State private var isOutlineVisible = true
    @State private var requestedHeadingAnchor: String?
    @FocusState private var isSearchFieldFocused: Bool

    private var activeArticle: DocArticle {
        DocumentationCatalog.article(withID: history.currentArticleID)
            ?? DocumentationCatalog.allArticles[0]
    }

    private var activeSection: DocSection? {
        DocumentationCatalog.section(forArticleID: activeArticle.id)
    }

    private var isSearching: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var searchResults: [DocSearchResult] {
        DocSearchEngine.search(query: searchQuery, in: DocumentationCatalog.sections)
    }

    var body: some View {
        NavigationSplitView {
            sidebarNavigator
                .navigationSplitViewColumnWidth(min: 245, ideal: 275, max: 340)
        } detail: {
            VStack(spacing: 0) {
                breadcrumbBar
                Divider()
                HStack(spacing: 0) {
                    articleCanvas
                    if isOutlineVisible && !activeArticle.tableOfContents.isEmpty {
                        Divider()
                        onThisPagePane
                            .frame(width: 215)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
        }
        .navigationTitle(activeArticle.title)
        .navigationSubtitle("Khairun Documentation")
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button {
                    if let target = history.goBack() {
                        selectedArticleID = target
                    }
                } label: {
                    Image(systemName: "chevron.left")
                }
                .help("Back (⌘[)")
                .keyboardShortcut("[", modifiers: .command)
                .disabled(!history.canGoBack)

                Button {
                    if let target = history.goForward() {
                        selectedArticleID = target
                    }
                } label: {
                    Image(systemName: "chevron.right")
                }
                .help("Forward (⌘])")
                .keyboardShortcut("]", modifiers: .command)
                .disabled(!history.canGoForward)
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    isSearchFieldFocused = true
                } label: {
                    Label("Filter Documentation", systemImage: "magnifyingglass")
                }
                .help("Filter Documentation (⌘F)")
                .keyboardShortcut("f", modifiers: .command)

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        isOutlineVisible.toggle()
                    }
                } label: {
                    Label("On This Page", systemImage: "sidebar.right")
                }
                .help(isOutlineVisible ? "Hide On This Page" : "Show On This Page")
            }
        }
        .onChange(of: selectedArticleID) { newValue in
            guard let newValue, newValue != history.currentArticleID else { return }
            history.navigate(to: newValue)
        }
    }

    // MARK: - Navigation Helper

    private func navigate(to articleID: String) {
        guard DocumentationCatalog.article(withID: articleID) != nil else { return }
        history.navigate(to: articleID)
        selectedArticleID = articleID
    }

    // MARK: - Left Sidebar Navigator

    private var sidebarNavigator: some View {
        VStack(spacing: 0) {
            sidebarFilterHeader
            Divider()

            if isSearching {
                searchResultsList
            } else {
                catalogTreeList
            }
        }
    }

    private var sidebarFilterHeader: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundColor(.secondary)

            TextField("Filter documentation…", text: $searchQuery)
                .textFieldStyle(.plain)
                .font(.callout)
                .focused($isSearchFieldFocused)

            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear Filter")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.65))
        .cornerRadius(7)
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
        )
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private var catalogTreeList: some View {
        List(selection: $selectedArticleID) {
            ForEach(DocumentationCatalog.sections) { section in
                Section {
                    if expandedSectionIDs.contains(section.id) {
                        ForEach(section.articles) { article in
                            DocSidebarArticleRow(article: article)
                                .tag(Optional(article.id))
                        }
                    }
                } header: {
                    Button {
                        toggleSection(section.id)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: expandedSectionIDs.contains(section.id) ? "chevron.down" : "chevron.right")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.secondary)
                                .frame(width: 10)

                            Image(systemName: section.symbolName)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.accentColor)

                            Text(section.title)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.secondary)

                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .listStyle(.sidebar)
    }

    private var searchResultsList: some View {
        Group {
            if searchResults.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 28))
                        .foregroundColor(.secondary)
                    Text("No Matching Topics")
                        .font(.headline)
                    Text("Try searching for keywords like \"khairun.json\", \"DAG\", \"PTY\", or \"PATH\".")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                    Button("Clear Filter") {
                        searchQuery = ""
                    }
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                List(selection: $selectedArticleID) {
                    Section {
                        ForEach(searchResults) { result in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(result.sectionTitle.uppercased())
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(.secondary)

                                HStack(spacing: 6) {
                                    DocKindIconBadge(kind: result.article.kind, symbolName: result.article.symbolName, size: 16)
                                    Text(result.article.title)
                                        .font(.callout.weight(.semibold))
                                        .lineLimit(1)
                                }

                                Text(result.snippet)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                            }
                            .padding(.vertical, 3)
                            .tag(Optional(result.article.id))
                        }
                    } header: {
                        Text("\(searchResults.count) \(searchResults.count == 1 ? "Result" : "Results")")
                            .font(.caption.weight(.semibold))
                    }
                }
                .listStyle(.sidebar)
            }
        }
    }

    private func toggleSection(_ id: String) {
        if expandedSectionIDs.contains(id) {
            expandedSectionIDs.remove(id)
        } else {
            expandedSectionIDs.insert(id)
        }
    }

    // MARK: - Breadcrumb Header Bar

    private var breadcrumbBar: some View {
        HStack(spacing: 6) {
            Button {
                navigate(to: DocumentationCatalog.defaultArticleID)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "book.closed.fill")
                        .font(.caption)
                    Text("Khairun")
                        .font(.caption.weight(.medium))
                }
                .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)

            if let section = activeSection {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(.secondary.opacity(0.7))

                Button {
                    if let first = section.articles.first {
                        navigate(to: first.id)
                    }
                } label: {
                    Text(section.title)
                        .font(.caption.weight(.medium))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(.secondary.opacity(0.7))

            Text(activeArticle.title)
                .font(.caption.weight(.semibold))
                .foregroundColor(.primary)
                .lineLimit(1)

            Spacer()

            Text(activeArticle.kind.badgeTitle)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(DocTheme.color(for: activeArticle.kind))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(DocTheme.color(for: activeArticle.kind).opacity(0.12))
                .clipShape(Capsule())
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.92))
    }

    // MARK: - Center DocC Article Canvas

    private var articleCanvas: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    articleHeroHeader
                        .id("article-top")

                    Divider()

                    ForEach(Array(activeArticle.blocks.enumerated()), id: \.offset) { _, block in
                        DocBlockView(block: block) { targetArticleID in
                            navigate(to: targetArticleID)
                        }
                    }

                    articlePrevNextFooter
                }
                .frame(maxWidth: 760, alignment: .leading)
                .padding(.horizontal, 40)
                .padding(.vertical, 32)
                .frame(maxWidth: .infinity, alignment: .top)
            }
            .onChange(of: activeArticle.id) { _ in
                proxy.scrollTo("article-top", anchor: .top)
            }
            .onChange(of: requestedHeadingAnchor) { targetAnchor in
                guard let targetAnchor else { return }
                withAnimation(.easeInOut(duration: 0.22)) {
                    proxy.scrollTo(targetAnchor, anchor: .top)
                }
                requestedHeadingAnchor = nil
            }
        }
    }

    private var articleHeroHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                DocKindIconBadge(kind: activeArticle.kind, symbolName: activeArticle.symbolName, size: 22)
                Text(activeArticle.kind.badgeTitle)
                    .font(.system(size: 11, weight: .bold))
                    .tracking(0.8)
                    .foregroundColor(DocTheme.color(for: activeArticle.kind))
            }

            Text(activeArticle.title)
                .font(.system(size: 30, weight: .bold))
                .foregroundColor(.primary)
                .textSelection(.enabled)

            DocInlineMarkdownText(
                activeArticle.summary,
                font: .system(size: 16, weight: .regular),
                color: .secondary
            )
            .lineSpacing(3)
        }
    }

    private var articlePrevNextFooter: some View {
        let adjacent = DocumentationCatalog.adjacentArticles(for: activeArticle.id)
        return VStack(alignment: .leading, spacing: 16) {
            Divider()
                .padding(.top, 12)

            HStack(alignment: .top, spacing: 14) {
                if let previous = adjacent.previous {
                    DocAdjacentNavCard(
                        directionLabel: "Previous",
                        systemImage: "arrow.left",
                        article: previous,
                        alignment: .leading
                    ) {
                        navigate(to: previous.id)
                    }
                } else {
                    Spacer(minLength: 0)
                }

                if let next = adjacent.next {
                    DocAdjacentNavCard(
                        directionLabel: "Next",
                        systemImage: "arrow.right",
                        article: next,
                        alignment: .trailing
                    ) {
                        navigate(to: next.id)
                    }
                } else {
                    Spacer(minLength: 0)
                }
            }
        }
    }

    // MARK: - Right "On This Page" Outline

    private var onThisPagePane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "list.bullet.indent")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    Text("On This Page")
                        .font(.caption.weight(.bold))
                        .foregroundColor(.secondary)
                }
                .padding(.bottom, 4)

                ForEach(activeArticle.tableOfContents) { item in
                    Button {
                        requestedHeadingAnchor = item.id
                    } label: {
                        Text(item.text)
                            .font(.caption)
                            .foregroundColor(.primary.opacity(0.85))
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, item.level >= 3 ? 10 : 0)
                            .padding(.vertical, 3)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .background(Color(nsColor: .windowBackgroundColor).opacity(0.45))
    }
}

// MARK: - Theme & Small Subviews

private enum DocTheme {
    static func color(for kind: DocCategoryKind) -> Color {
        switch kind {
        case .overview:
            return .indigo
        case .guide:
            return .blue
        case .reference:
            return .teal
        case .troubleshooting:
            return .orange
        }
    }

    static func color(for callout: DocCalloutKind) -> Color {
        switch callout {
        case .note:
            return .blue
        case .tip:
            return .green
        case .important:
            return .purple
        case .warning:
            return .orange
        }
    }
}

private struct DocKindIconBadge: View {
    let kind: DocCategoryKind
    let symbolName: String
    let size: CGFloat

    var body: some View {
        let tint = DocTheme.color(for: kind)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.25)
                .fill(tint.opacity(0.15))
                .frame(width: size, height: size)
            Image(systemName: symbolName)
                .font(.system(size: size * 0.54, weight: .semibold))
                .foregroundColor(tint)
        }
    }
}

private struct DocSidebarArticleRow: View {
    let article: DocArticle

    var body: some View {
        HStack(spacing: 8) {
            DocKindIconBadge(kind: article.kind, symbolName: article.symbolName, size: 18)
            Text(article.title)
                .font(.callout)
                .lineLimit(1)
        }
        .padding(.vertical, 1)
    }
}

private struct DocInlineMarkdownText: View {
    let raw: String
    var font: Font = .body
    var color: Color = .primary

    init(_ raw: String, font: Font = .body, color: Color = .primary) {
        self.raw = raw
        self.font = font
        self.color = color
    }

    var body: some View {
        if let attributed = try? AttributedString(
            markdown: raw,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            Text(attributed)
                .font(font)
                .foregroundColor(color)
                .textSelection(.enabled)
        } else {
            Text(raw)
                .font(font)
                .foregroundColor(color)
                .textSelection(.enabled)
        }
    }
}

// MARK: - Rich Block Renderer

private struct DocBlockView: View {
    let block: DocBlock
    let onNavigateArticle: (String) -> Void

    var body: some View {
        switch block {
        case .heading(let id, let level, let text):
            headingView(id: id, level: level, text: text)

        case .paragraph(let text):
            DocInlineMarkdownText(text)
                .lineSpacing(4)

        case .callout(let kind, let title, let bodyText):
            DocCalloutCard(kind: kind, title: title, bodyText: bodyText)

        case .codeBlock(let language, let title, let code):
            DocCodeBlockCard(language: language, title: title, code: code)

        case .bulletList(let items):
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle()
                            .fill(Color.accentColor.opacity(0.8))
                            .frame(width: 5.5, height: 5.5)
                            .padding(.top, 5)
                        DocInlineMarkdownText(item)
                            .lineSpacing(3)
                    }
                }
            }

        case .numberedSteps(let steps):
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.white)
                            .frame(width: 22, height: 22)
                            .background(Color.accentColor)
                            .clipShape(Circle())
                            .padding(.top, 1)

                        VStack(alignment: .leading, spacing: 5) {
                            Text(step.title)
                                .font(.headline)
                                .textSelection(.enabled)
                            DocInlineMarkdownText(step.detail, color: .secondary)
                                .lineSpacing(3)
                            if let code = step.code {
                                DocCodeBlockCard(language: "zsh", title: nil, code: code)
                                    .padding(.top, 4)
                            }
                        }
                    }
                }
            }

        case .table(let headers, let rows):
            DocTableView(headers: headers, rows: rows)

        case .keyValueList(let items):
            VStack(alignment: .leading, spacing: 10) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 3) {
                        DocInlineMarkdownText(item.key, font: .callout.weight(.semibold))
                        DocInlineMarkdownText(item.value, font: .callout, color: .secondary)
                            .lineSpacing(2)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
                    )
                }
            }

        case .topicLinks(let title, let articleIDs):
            DocTopicLinksSection(
                title: title,
                articleIDs: articleIDs,
                onSelect: onNavigateArticle
            )
        }
    }

    @ViewBuilder
    private func headingView(id: String, level: Int, text: String) -> some View {
        if level <= 2 {
            VStack(alignment: .leading, spacing: 6) {
                Text(text)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundColor(.primary)
                    .textSelection(.enabled)
                Divider()
            }
            .padding(.top, 8)
            .id(id)
        } else {
            Text(text)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.primary)
                .padding(.top, 4)
                .textSelection(.enabled)
                .id(id)
        }
    }
}

private struct DocCalloutCard: View {
    let kind: DocCalloutKind
    let title: String
    let bodyText: String

    var body: some View {
        let accent = DocTheme.color(for: kind)
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: kind.symbolName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(accent)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 4) {
                Text(title.isEmpty ? kind.defaultTitle : title)
                    .font(.callout.weight(.bold))
                    .foregroundColor(accent)
                DocInlineMarkdownText(bodyText, font: .callout)
                    .lineSpacing(3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(accent.opacity(0.08))
        .cornerRadius(10)
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(accent.opacity(0.32), lineWidth: 1)
        )
    }
}

private struct DocCodeBlockCard: View {
    let language: String?
    let title: String?
    let code: String

    @State private var didCopy = false

    private var headerLabel: String {
        if let title, !title.isEmpty {
            return title
        }
        if let language, !language.isEmpty {
            return language.uppercased()
        }
        return "CODE"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(headerLabel)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundColor(.secondary)

                Spacer()

                Button {
                    copyToPasteboard()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                        Text(didCopy ? "Copied" : "Copy")
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundColor(didCopy ? .green : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.12))
                    .cornerRadius(5)
                }
                .buttonStyle(.plain)
                .help("Copy code to clipboard")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Color.secondary.opacity(0.08))

            Divider()

            ScrollView(.horizontal, showsIndicators: true) {
                Text(code)
                    .font(.system(size: 12.5, design: .monospaced))
                    .foregroundColor(.primary)
                    .textSelection(.enabled)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
        .cornerRadius(9)
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
        )
    }

    private func copyToPasteboard() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(code, forType: .string)
        didCopy = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            didCopy = false
        }
    }
}

private struct DocTableView: View {
    let headers: [String]
    let rows: [[String]]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header Row
            HStack(alignment: .top, spacing: 12) {
                ForEach(Array(headers.enumerated()), id: \.offset) { colIndex, header in
                    DocInlineMarkdownText(header, font: .caption.weight(.bold), color: .secondary)
                        .frame(
                            maxWidth: colIndex == 0 ? 220 : .infinity,
                            alignment: .leading
                        )
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Color.secondary.opacity(0.1))

            Divider()

            ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(row.enumerated()), id: \.offset) { colIndex, cell in
                        DocInlineMarkdownText(cell, font: .callout)
                            .lineSpacing(2)
                            .frame(
                                maxWidth: colIndex == 0 ? 220 : .infinity,
                                alignment: .leading
                            )
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(rowIndex.isMultiple(of: 2) ? Color.clear : Color.secondary.opacity(0.04))

                if rowIndex < rows.count - 1 {
                    Divider()
                }
            }
        }
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.35))
        .cornerRadius(9)
        .overlay(
            RoundedRectangle(cornerRadius: 9)
                .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
        )
    }
}

private struct DocTopicLinksSection: View {
    let title: String
    let articleIDs: [String]
    let onSelect: (String) -> Void

    private var resolvedArticles: [DocArticle] {
        articleIDs.compactMap { DocumentationCatalog.article(withID: $0) }
    }

    var body: some View {
        if !resolvedArticles.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.system(size: 18, weight: .bold))
                    .padding(.top, 8)

                ForEach(resolvedArticles) { target in
                    Button {
                        onSelect(target.id)
                    } label: {
                        HStack(spacing: 12) {
                            DocKindIconBadge(kind: target.kind, symbolName: target.symbolName, size: 28)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(target.title)
                                    .font(.callout.weight(.semibold))
                                    .foregroundColor(.accentColor)
                                Text(DocBlock.stripInlineMarkdown(target.summary))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.secondary)
                        }
                        .padding(12)
                        .background(Color(nsColor: .controlBackgroundColor).opacity(0.5))
                        .cornerRadius(9)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9)
                                .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct DocAdjacentNavCard: View {
    let directionLabel: String
    let systemImage: String
    let article: DocArticle
    let alignment: HorizontalAlignment
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: alignment, spacing: 4) {
                HStack(spacing: 4) {
                    if alignment == .leading {
                        Image(systemName: systemImage)
                    }
                    Text(directionLabel.uppercased())
                    if alignment == .trailing {
                        Image(systemName: systemImage)
                    }
                }
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(.secondary)

                Text(article.title)
                    .font(.callout.weight(.semibold))
                    .foregroundColor(.accentColor)
                    .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .trailing)
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.45))
            .cornerRadius(9)
            .overlay(
                RoundedRectangle(cornerRadius: 9)
                    .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
