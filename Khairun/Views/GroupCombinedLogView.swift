import AppKit
import Combine
import SwiftUI

struct GroupCombinedLogView: View {
    let group: ProjectGroup
    let projects: [Project]

    @EnvironmentObject private var processManager: ProcessManager

    @State private var hiddenProjectIDs: Set<UUID> = []
    @State private var filterMode: LogFilterMode = .all
    @State private var isSearchVisible = false
    @State private var searchQuery = ""
    @State private var debouncedSearchQuery = ""
    @State private var searchDebounceWorkItem: DispatchWorkItem?
    @State private var isRegexSearch = false
    @State private var onlyMatchingLines = false
    @State private var currentMatchIndex = 0
    @State private var totalMatchCount = 0
    @State private var searchRegexError: String?
    @State private var jumpToMatchTrigger = UUID()
    @State private var isAutoScrollPaused = false
    @State private var scrollToBottomTrigger = UUID()
    @State private var mergedEntries: [CombinedLogItem] = []
    @State private var mergeGeneration: UInt64 = 0
    @State private var cancellable: AnyCancellable?
    @FocusState private var isSearchFieldFocused: Bool

    private static let mergeQueue = DispatchQueue(label: "com.khairun.combinedlog.merge", qos: .userInitiated)
    static let maxCombinedLines = 5_000

    private static let palette: [(swiftUI: Color, nsColor: NSColor)] = [
        (.blue, .systemBlue),
        (.green, .systemGreen),
        (.orange, .systemOrange),
        (.purple, .systemPurple),
        (.teal, .systemTeal),
        (.pink, .systemPink),
        (.indigo, .systemIndigo),
        (.brown, .systemBrown)
    ]

    struct CombinedLogKey: Hashable {
        let projectID: UUID
        let entryID: UInt64
    }

    struct CombinedLogItem: Identifiable, Equatable {
        let id: CombinedLogKey
        let projectName: String
        let projectColorIndex: Int
        let entry: LogEntry
    }

    private var visibleItems: [CombinedLogItem] {
        let byProject = mergedEntries.filter { !hiddenProjectIDs.contains($0.entry.projectID) }
        let byLevel = filterMode == .all ? byProject : byProject.filter { filterMode.matches($0.entry) }

        guard onlyMatchingLines, !debouncedSearchQuery.isEmpty else {
            return byLevel
        }
        return byLevel.filter { item in
            let line = "[\(item.projectName)] \(item.entry.plainText)"
            let res = LogSearchMatcher.matchRanges(in: line, query: debouncedSearchQuery, isRegex: isRegexSearch)
            return !res.ranges.isEmpty
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            projectFilterStrip
            toolbarRow

            if isSearchVisible {
                searchBar
            }

            ZStack {
                CombinedLogTextView(
                    items: visibleItems,
                    palette: Self.palette.map(\.nsColor),
                    searchQuery: isSearchVisible ? debouncedSearchQuery : "",
                    isRegexSearch: isRegexSearch,
                    currentMatchIndex: currentMatchIndex,
                    jumpToMatchTrigger: jumpToMatchTrigger,
                    isAutoScrollPaused: $isAutoScrollPaused,
                    totalMatchCount: $totalMatchCount,
                    searchRegexError: $searchRegexError,
                    scrollToBottomTrigger: scrollToBottomTrigger
                )

                if visibleItems.isEmpty {
                    Text(mergedEntries.isEmpty ? "No logs from projects in this group yet." : "No log lines match the active filter.")
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                        .allowsHitTesting(false)
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
            )
        }
        .padding(16)
        .onAppear {
            subscribeToSessions()
            rebuildMergedEntries()
        }
        .onDisappear {
            cancellable?.cancel()
            cancellable = nil
            searchDebounceWorkItem?.cancel()
        }
        .onChange(of: group.id) { _ in
            hiddenProjectIDs.removeAll()
            subscribeToSessions()
            rebuildMergedEntries()
        }
        .onChange(of: projects.map(\.id)) { _ in
            subscribeToSessions()
            rebuildMergedEntries()
        }
        .onChange(of: searchQuery) { newQuery in
            searchDebounceWorkItem?.cancel()
            if newQuery.isEmpty {
                debouncedSearchQuery = ""
                currentMatchIndex = 0
                jumpToMatchTrigger = UUID()
                return
            }
            let item = DispatchWorkItem {
                debouncedSearchQuery = newQuery
                currentMatchIndex = 0
                jumpToMatchTrigger = UUID()
            }
            searchDebounceWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: item)
        }
        .onChange(of: isRegexSearch) { _ in
            currentMatchIndex = 0
            jumpToMatchTrigger = UUID()
        }
        .onChange(of: totalMatchCount) { newCount in
            if newCount == 0 {
                currentMatchIndex = 0
            } else if currentMatchIndex >= newCount {
                currentMatchIndex = newCount - 1
            }
        }
    }

    private var projectFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(Array(projects.enumerated()), id: \.element.id) { idx, project in
                    let isVisible = Binding<Bool>(
                        get: { !hiddenProjectIDs.contains(project.id) },
                        set: { show in
                            if show {
                                hiddenProjectIDs.remove(project.id)
                            } else {
                                hiddenProjectIDs.insert(project.id)
                            }
                        }
                    )
                    let color = Self.palette[idx % Self.palette.count].swiftUI
                    Toggle(isOn: isVisible) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(isVisible.wrappedValue ? color : Color.secondary.opacity(0.35))
                                .frame(width: 7, height: 7)
                                .accessibilityHidden(true)
                            Text(project.name)
                                .font(.caption)
                                .foregroundColor(isVisible.wrappedValue ? .primary : .secondary)
                        }
                    }
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                }
            }
            .padding(.vertical, 1)
        }
    }

    private var toolbarRow: some View {
        HStack(spacing: 8) {
            Text("Combined Logs (\(visibleItems.count) \(visibleItems.count == 1 ? "line" : "lines"))")
                .font(.caption.weight(.medium))
                .foregroundColor(.secondary)

            Spacer()

            Picker("Filter", selection: $filterMode) {
                ForEach(LogFilterMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            .fixedSize()

            Divider()
                .frame(height: 16)
                .padding(.horizontal, 2)

            Button {
                isSearchVisible.toggle()
                if isSearchVisible {
                    isSearchFieldFocused = true
                } else {
                    searchQuery = ""
                    debouncedSearchQuery = ""
                    onlyMatchingLines = false
                }
            } label: {
                Image(systemName: "magnifyingglass")
            }
            .controlSize(.small)
            .buttonStyle(.bordered)
            .tint(isSearchVisible ? .accentColor : nil)
            .keyboardShortcut("f", modifiers: .command)
            .help("Find in Combined Logs (Cmd+F)")
            .accessibilityLabel(isSearchVisible ? "Hide Combined Log Search" : "Find in Combined Logs")

            if isAutoScrollPaused {
                Button {
                    isAutoScrollPaused = false
                    scrollToBottomTrigger = UUID()
                } label: {
                    Label("Resume", systemImage: "arrow.down.to.line")
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
            }

            Button {
                let lines = visibleItems.map { "[\($0.projectName)] \($0.entry.plainText)" }
                LogExporter.export(title: "\(group.name)-combined", lines: lines)
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
            }
            .controlSize(.small)
            .disabled(visibleItems.isEmpty)

            Button {
                let content = visibleItems.map { "[\($0.projectName)] \($0.entry.plainText)" }.joined(separator: "\n")
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(content, forType: .string)
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
            .controlSize(.small)
            .disabled(visibleItems.isEmpty)

            Button {
                for project in projects {
                    processManager.session(for: project).clearLogs()
                }
                isAutoScrollPaused = false
            } label: {
                Label("Clear All", systemImage: "trash")
            }
            .controlSize(.small)
            .keyboardShortcut("k", modifiers: .command)
            .disabled(mergedEntries.isEmpty)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
                .font(.caption)
                .accessibilityHidden(true)

            TextField("Find across group logs…", text: $searchQuery)
                .textFieldStyle(.plain)
                .font(.caption.monospaced())
                .focused($isSearchFieldFocused)
                .onSubmit {
                    jumpToNextMatch()
                }

            if let searchRegexError {
                Text(searchRegexError)
                    .font(.caption2)
                    .foregroundColor(.red)
            } else if !searchQuery.isEmpty {
                Text(totalMatchCount == 0 ? "0 matches" : "\(currentMatchIndex + 1) of \(totalMatchCount)")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)
            }

            Toggle("Regex", isOn: $isRegexSearch)
                .toggleStyle(.button)
                .controlSize(.mini)

            Toggle("Filter", isOn: $onlyMatchingLines)
                .toggleStyle(.button)
                .controlSize(.mini)

            Button {
                jumpToPreviousMatch()
            } label: {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.borderless)
            .disabled(totalMatchCount == 0)
            .help("Previous Match")
            .accessibilityLabel("Previous Match")

            Button {
                jumpToNextMatch()
            } label: {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.borderless)
            .disabled(totalMatchCount == 0)
            .help("Next Match")
            .accessibilityLabel("Next Match")

            Button {
                isSearchVisible = false
                searchQuery = ""
                debouncedSearchQuery = ""
                onlyMatchingLines = false
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.borderless)
            .keyboardShortcut(.escape, modifiers: [])
            .help("Close Search")
            .accessibilityLabel("Close Search")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
        )
    }

    private func jumpToNextMatch() {
        guard totalMatchCount > 0 else { return }
        currentMatchIndex = (currentMatchIndex + 1) % totalMatchCount
        jumpToMatchTrigger = UUID()
    }

    private func jumpToPreviousMatch() {
        guard totalMatchCount > 0 else { return }
        currentMatchIndex = (currentMatchIndex - 1 + totalMatchCount) % totalMatchCount
        jumpToMatchTrigger = UUID()
    }

    private func subscribeToSessions() {
        cancellable?.cancel()
        let publishers = projects.map { project in
            processManager.session(for: project).$logEntries
                .map { _ in () }
                .eraseToAnyPublisher()
        }
        guard !publishers.isEmpty else {
            cancellable = nil
            return
        }
        cancellable = Publishers.MergeMany(publishers)
            .throttle(for: .milliseconds(100), scheduler: RunLoop.main, latest: true)
            .sink { _ in
                rebuildMergedEntries()
            }
    }

    private func rebuildMergedEntries() {
        let snapshots: [(projectName: String, colorIndex: Int, entries: [LogEntry])] = projects.enumerated().map { idx, project in
            (project.name, idx, processManager.session(for: project).logEntries)
        }
        let nextGen = mergeGeneration &+ 1
        mergeGeneration = nextGen

        Self.mergeQueue.async {
            var collected: [CombinedLogItem] = []
            let totalHint = snapshots.reduce(0) { $0 + $1.entries.count }
            collected.reserveCapacity(min(totalHint, Self.maxCombinedLines * 2))

            for snap in snapshots {
                for entry in snap.entries {
                    collected.append(CombinedLogItem(
                        id: CombinedLogKey(projectID: entry.projectID, entryID: entry.id),
                        projectName: snap.projectName,
                        projectColorIndex: snap.colorIndex,
                        entry: entry
                    ))
                }
            }

            collected.sort { lhs, rhs in
                if lhs.entry.timestamp != rhs.entry.timestamp {
                    return lhs.entry.timestamp < rhs.entry.timestamp
                }
                return lhs.entry.id < rhs.entry.id
            }

            if collected.count > Self.maxCombinedLines {
                collected.removeFirst(collected.count - Self.maxCombinedLines)
            }

            DispatchQueue.main.async {
                guard mergeGeneration == nextGen else { return }
                mergedEntries = collected
            }
        }
    }
}

private struct CombinedLogTextView: NSViewRepresentable {
    let items: [GroupCombinedLogView.CombinedLogItem]
    let palette: [NSColor]
    let searchQuery: String
    let isRegexSearch: Bool
    let currentMatchIndex: Int
    let jumpToMatchTrigger: UUID
    @Binding var isAutoScrollPaused: Bool
    @Binding var totalMatchCount: Int
    @Binding var searchRegexError: String?
    let scrollToBottomTrigger: UUID

    func makeCoordinator() -> Coordinator {
        Coordinator(
            isAutoScrollPaused: $isAutoScrollPaused,
            totalMatchCount: $totalMatchCount,
            searchRegexError: $searchRegexError
        )
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .textBackgroundColor

        let logFont = NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        let textView = NSTextView()
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = true
        textView.importsGraphics = false
        textView.allowsUndo = false
        textView.drawsBackground = true
        textView.backgroundColor = .textBackgroundColor
        textView.textColor = .labelColor
        textView.font = logFont
        textView.linkTextAttributes = [
            .foregroundColor: NSColor.linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .cursor: NSCursor.pointingHand
        ]
        textView.textContainerInset = NSSize(width: 8, height: 8)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true

        scrollView.documentView = textView
        scrollView.contentView.postsBoundsChangedNotifications = true

        context.coordinator.scrollView = scrollView
        context.coordinator.textView = textView
        context.coordinator.installObservers()

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.isAutoScrollPaused = $isAutoScrollPaused
        context.coordinator.totalMatchCount = $totalMatchCount
        context.coordinator.searchRegexError = $searchRegexError

        context.coordinator.update(
            items: items,
            palette: palette,
            searchQuery: searchQuery,
            isRegexSearch: isRegexSearch,
            currentMatchIndex: currentMatchIndex,
            jumpToMatchTrigger: jumpToMatchTrigger,
            paused: isAutoScrollPaused,
            scrollToBottomTrigger: scrollToBottomTrigger
        )
    }

    final class Coordinator: NSObject {
        var isAutoScrollPaused: Binding<Bool>
        var totalMatchCount: Binding<Int>
        var searchRegexError: Binding<String?>
        weak var scrollView: NSScrollView?
        weak var textView: NSTextView?

        private var renderedCount: Int = 0
        private var firstRenderedKey: GroupCombinedLogView.CombinedLogKey?
        private var lastRenderedKey: GroupCombinedLogView.CombinedLogKey?
        private var lastSearchQuery: String = ""
        private var lastIsRegex: Bool = false
        private var lastMatchIndex: Int = -1
        private var lastJumpTrigger: UUID?
        private var lastScrollTrigger: UUID?
        private var highlightedRanges: [NSRange] = []
        private var isProgrammaticScroll = false
        private var boundsObserver: NSObjectProtocol?

        private let logFont = NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        private lazy var boldLogFont = NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        private lazy var newlineAttributed = NSAttributedString(
            string: "\n",
            attributes: [.font: logFont, .foregroundColor: NSColor.labelColor]
        )

        init(
            isAutoScrollPaused: Binding<Bool>,
            totalMatchCount: Binding<Int>,
            searchRegexError: Binding<String?>
        ) {
            self.isAutoScrollPaused = isAutoScrollPaused
            self.totalMatchCount = totalMatchCount
            self.searchRegexError = searchRegexError
        }

        deinit {
            if let boundsObserver {
                NotificationCenter.default.removeObserver(boundsObserver)
            }
        }

        func installObservers() {
            guard let contentView = scrollView?.contentView else { return }
            boundsObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: contentView,
                queue: .main
            ) { [weak self] _ in
                self?.handleScrollChange()
            }
        }

        private func handleScrollChange() {
            guard !isProgrammaticScroll,
                  let scrollView,
                  let documentView = scrollView.documentView else {
                return
            }
            let visibleMaxY = scrollView.contentView.bounds.maxY
            let contentMaxY = documentView.bounds.maxY
            let isAtBottom = (contentMaxY - visibleMaxY) <= 24.0

            if isAtBottom && isAutoScrollPaused.wrappedValue {
                isAutoScrollPaused.wrappedValue = false
            } else if !isAtBottom && !isAutoScrollPaused.wrappedValue && contentMaxY > scrollView.contentView.bounds.height {
                isAutoScrollPaused.wrappedValue = true
            }
        }

        func update(
            items: [GroupCombinedLogView.CombinedLogItem],
            palette: [NSColor],
            searchQuery: String,
            isRegexSearch: Bool,
            currentMatchIndex: Int,
            jumpToMatchTrigger: UUID,
            paused: Bool,
            scrollToBottomTrigger: UUID
        ) {
            guard let textView, let storage = textView.textStorage else { return }

            let forceScroll = (lastScrollTrigger != scrollToBottomTrigger)
            lastScrollTrigger = scrollToBottomTrigger

            let newFirstKey = items.first?.id
            let newLastKey = items.last?.id
            let isUnchanged = (items.count == renderedCount)
                && (newFirstKey == firstRenderedKey)
                && (newLastKey == lastRenderedKey)

            var contentChanged = false
            var incrementalAppendStart: Int?

            if !isUnchanged {
                let canAppendOnly = renderedCount > 0
                    && items.count > renderedCount
                    && newFirstKey == firstRenderedKey
                    && items[renderedCount - 1].id == lastRenderedKey

                if canAppendOnly {
                    let appendOrigin = storage.length
                    let delta = items[renderedCount..<items.count]
                    let chunk = NSMutableAttributedString()
                    for item in delta {
                        chunk.append(newlineAttributed)
                        chunk.append(buildAttributedLine(for: item, palette: palette))
                    }
                    storage.beginEditing()
                    storage.append(chunk)
                    storage.endEditing()
                    incrementalAppendStart = appendOrigin
                } else {
                    let combined = NSMutableAttributedString()
                    for (idx, item) in items.enumerated() {
                        if idx > 0 {
                            combined.append(newlineAttributed)
                        }
                        combined.append(buildAttributedLine(for: item, palette: palette))
                    }
                    highlightedRanges.removeAll()
                    storage.beginEditing()
                    storage.setAttributedString(combined)
                    storage.endEditing()
                }

                renderedCount = items.count
                firstRenderedKey = newFirstKey
                lastRenderedKey = newLastKey
                contentChanged = true
            }

            let searchChanged = (searchQuery != lastSearchQuery)
                || (isRegexSearch != lastIsRegex)
                || (currentMatchIndex != lastMatchIndex)
                || (jumpToMatchTrigger != lastJumpTrigger)

            if contentChanged || searchChanged {
                let shouldScrollToMatch = (jumpToMatchTrigger != lastJumpTrigger) && !searchQuery.isEmpty
                let canIncrementalSearch = !searchChanged && (incrementalAppendStart != nil)
                lastSearchQuery = searchQuery
                lastIsRegex = isRegexSearch
                lastMatchIndex = currentMatchIndex
                lastJumpTrigger = jumpToMatchTrigger
                updateSearchHighlights(
                    in: textView,
                    query: searchQuery,
                    isRegex: isRegexSearch,
                    activeIndex: currentMatchIndex,
                    scrollToActive: shouldScrollToMatch,
                    incrementalStartLocation: canIncrementalSearch ? incrementalAppendStart : nil
                )
            }

            if searchQuery.isEmpty && (!paused || forceScroll) && !items.isEmpty && (contentChanged || forceScroll) {
                isProgrammaticScroll = true
                textView.scrollToEndOfDocument(nil)
                DispatchQueue.main.async { [weak self] in
                    self?.isProgrammaticScroll = false
                }
            }
        }

        private func buildAttributedLine(
            for item: GroupCombinedLogView.CombinedLogItem,
            palette: [NSColor]
        ) -> NSMutableAttributedString {
            let color = palette[item.projectColorIndex % max(1, palette.count)]
            let prefix = NSAttributedString(
                string: "[\(item.projectName)] ",
                attributes: [
                    .font: boldLogFont,
                    .foregroundColor: color
                ]
            )
            return LogAttributedStringBuilder.attributedString(
                for: item.entry,
                baseFont: logFont,
                prefix: prefix
            )
        }

        private func updateSearchHighlights(
            in textView: NSTextView,
            query: String,
            isRegex: Bool,
            activeIndex: Int,
            scrollToActive: Bool,
            incrementalStartLocation: Int? = nil
        ) {
            guard let layoutManager = textView.layoutManager else { return }

            let passiveHighlight = NSColor.systemYellow.withAlphaComponent(0.32)
            let activeHighlight = NSColor.systemOrange.withAlphaComponent(0.65)

            if let startLoc = incrementalStartLocation, !query.isEmpty {
                let nsText = textView.string as NSString
                if startLoc >= 0 && startLoc < nsText.length {
                    let tail = nsText.substring(from: startLoc)
                    let result = LogSearchMatcher.matchRanges(in: tail, query: query, isRegex: isRegex)
                    let shifted = result.ranges.map { NSRange(location: $0.location + startLoc, length: $0.length) }
                    for range in shifted {
                        layoutManager.addTemporaryAttribute(.backgroundColor, value: passiveHighlight, forCharacterRange: range)
                    }
                    highlightedRanges.append(contentsOf: shifted)
                    DispatchQueue.main.async { [weak self] in
                        self?.totalMatchCount.wrappedValue = self?.highlightedRanges.count ?? 0
                        self?.searchRegexError.wrappedValue = result.error
                    }
                }
                return
            }

            for range in highlightedRanges {
                if NSMaxRange(range) <= (textView.string as NSString).length {
                    layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: range)
                }
            }
            highlightedRanges.removeAll()

            guard !query.isEmpty else {
                DispatchQueue.main.async { [weak self] in
                    self?.totalMatchCount.wrappedValue = 0
                    self?.searchRegexError.wrappedValue = nil
                }
                return
            }

            let result = LogSearchMatcher.matchRanges(in: textView.string, query: query, isRegex: isRegex)
            highlightedRanges = result.ranges

            for (idx, range) in result.ranges.enumerated() {
                let color = (idx == activeIndex) ? activeHighlight : passiveHighlight
                layoutManager.addTemporaryAttribute(.backgroundColor, value: color, forCharacterRange: range)
            }

            DispatchQueue.main.async { [weak self] in
                self?.totalMatchCount.wrappedValue = result.ranges.count
                self?.searchRegexError.wrappedValue = result.error
            }

            if scrollToActive, !result.ranges.isEmpty {
                let safeIdx = min(max(0, activeIndex), result.ranges.count - 1)
                let targetRange = result.ranges[safeIdx]
                isProgrammaticScroll = true
                textView.scrollRangeToVisible(targetRange)
                DispatchQueue.main.async { [weak self] in
                    self?.isProgrammaticScroll = false
                }
            }
        }
    }
}
