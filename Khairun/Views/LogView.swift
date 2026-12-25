import AppKit
import SwiftUI

struct LogView: View {
    @ObservedObject var session: RunnerSession

    @State private var isAutoScrollPaused = false
    @State private var scrollToBottomTrigger = UUID()
    @State private var isTerminalFocused = false
    @State private var commandInput = ""

    // Search & filter state
    @State private var isSearchVisible = false
    @State private var searchQuery = ""
    @State private var debouncedSearchQuery = ""
    @State private var searchDebounceWorkItem: DispatchWorkItem?
    @State private var isRegexSearch = false
    @State private var filterMode: LogFilterMode = .all
    @State private var onlyMatchingLines = false
    @State private var currentMatchIndex = 0
    @State private var totalMatchCount = 0
    @State private var searchRegexError: String?
    @State private var jumpToMatchTrigger = UUID()
    @FocusState private var isSearchFieldFocused: Bool

    private var filteredEntries: [LogEntry] {
        let byLevel = filterMode == .all
            ? session.logEntries
            : session.logEntries.filter { filterMode.matches($0) }

        guard onlyMatchingLines, !debouncedSearchQuery.isEmpty else {
            return byLevel
        }

        return byLevel.filter { entry in
            let result = LogSearchMatcher.matchRanges(in: entry.plainText, query: debouncedSearchQuery, isRegex: isRegexSearch)
            return !result.ranges.isEmpty
        }
    }

    private var visiblePartialEntry: LogEntry? {
        guard filterMode == .all, !onlyMatchingLines else { return nil }
        return session.partialLogEntry
    }

    private var isFilteredView: Bool {
        filterMode != .all || (onlyMatchingLines && !debouncedSearchQuery.isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            toolbarRow

            if isSearchVisible {
                searchBar
            }

            ZStack {
                LogTextView(
                    sessionID: session.project.id,
                    entries: filteredEntries,
                    partialEntry: visiblePartialEntry,
                    baseIndex: session.logBaseIndex,
                    isFiltered: isFilteredView,
                    isInteractive: session.state.isActive,
                    searchQuery: isSearchVisible ? debouncedSearchQuery : "",
                    isRegexSearch: isRegexSearch,
                    currentMatchIndex: currentMatchIndex,
                    jumpToMatchTrigger: jumpToMatchTrigger,
                    isAutoScrollPaused: $isAutoScrollPaused,
                    isTerminalFocused: $isTerminalFocused,
                    totalMatchCount: $totalMatchCount,
                    searchRegexError: $searchRegexError,
                    scrollToBottomTrigger: scrollToBottomTrigger,
                    onSendBytes: { data in
                        session.sendBytes(data)
                    },
                    onResize: { cols, rows in
                        session.resizeTerminal(cols: cols, rows: rows)
                    }
                )

                if filteredEntries.isEmpty && visiblePartialEntry == nil {
                    Text(session.logEntries.isEmpty ? "No logs yet." : "No log lines match the active filter.")
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                        .allowsHitTesting(false)
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(
                        (session.state.isActive && isTerminalFocused)
                            ? Color.accentColor.opacity(0.7)
                            : Color.secondary.opacity(0.2),
                        lineWidth: (session.state.isActive && isTerminalFocused) ? 1.5 : 1
                    )
            )

            if session.state.isActive {
                HStack(spacing: 8) {
                    TextField("Send input + Enter (or click terminal above for raw keys like a, i, r)…", text: $commandInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .onSubmit {
                            sendLineInput()
                        }

                    Button("Send") {
                        sendLineInput()
                    }
                    .controlSize(.small)

                    Button("Ctrl+C") {
                        session.sendInterrupt()
                    }
                    .controlSize(.small)
                    .help("Send SIGINT (Ctrl+C) to terminal")
                }
            }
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
        .onDisappear {
            searchDebounceWorkItem?.cancel()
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

    private var toolbarRow: some View {
        HStack(spacing: 8) {
            if isFilteredView {
                Text("Log Output (\(filteredEntries.count) / \(session.logEntries.count) lines)")
                    .font(.caption.weight(.medium))
                    .foregroundColor(.secondary)
            } else {
                Text("Log Output (\(session.logEntries.count) \(session.logEntries.count == 1 ? "line" : "lines"))")
                    .font(.caption.weight(.medium))
                    .foregroundColor(.secondary)
            }

            if session.state.isActive {
                HStack(spacing: 4) {
                    Circle()
                        .fill(isTerminalFocused ? Color.green : Color.secondary.opacity(0.6))
                        .frame(width: 6, height: 6)
                    Text(isTerminalFocused ? "Interactive" : "Click to type")
                        .font(.caption2.weight(.medium))
                }
                .foregroundColor(isTerminalFocused ? .primary : .secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(isTerminalFocused ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.1))
                .clipShape(Capsule())
                .help("Click inside the terminal output to send raw keystrokes (e.g. a, i, r, Ctrl+C)")
            }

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
            .help("Find in Logs (Cmd+F)")
            .accessibilityLabel(isSearchVisible ? "Hide Log Search" : "Find in Logs")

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
                exportLogs()
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
            }
            .controlSize(.small)
            .disabled(session.logEntries.isEmpty && session.partialLine.isEmpty)
            .help("Export logs to .log file")

            Button {
                copyAllLogs()
            } label: {
                Label("Copy", systemImage: "doc.on.doc")
            }
            .controlSize(.small)
            .disabled(session.logEntries.isEmpty && session.partialLine.isEmpty)

            Button {
                session.clearLogs()
                isAutoScrollPaused = false
            } label: {
                Label("Clear", systemImage: "trash")
            }
            .controlSize(.small)
            .keyboardShortcut("k", modifiers: .command)
            .disabled(session.logEntries.isEmpty && session.partialLine.isEmpty)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
                .font(.caption)
                .accessibilityHidden(true)

            TextField("Find in logs…", text: $searchQuery)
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
                .help("Use regular expression")

            Toggle("Filter", isOn: $onlyMatchingLines)
                .toggleStyle(.button)
                .controlSize(.mini)
                .help("Show only matching lines")

            Button {
                jumpToPreviousMatch()
            } label: {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.borderless)
            .disabled(totalMatchCount == 0)
            .keyboardShortcut("g", modifiers: [.command, .shift])
            .help("Previous Match (Cmd+Shift+G)")
            .accessibilityLabel("Previous Match")

            Button {
                jumpToNextMatch()
            } label: {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.borderless)
            .disabled(totalMatchCount == 0)
            .keyboardShortcut("g", modifiers: .command)
            .help("Next Match (Cmd+G)")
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

    private func sendLineInput() {
        let payload = commandInput + "\r"
        commandInput = ""
        session.sendInput(payload)
    }

    private func copyAllLogs() {
        var content = filteredEntries.map(\.plainText).joined(separator: "\n")
        if let partial = visiblePartialEntry, !partial.plainText.isEmpty {
            content = content.isEmpty ? partial.plainText : "\(content)\n\(partial.plainText)"
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
    }

    private func exportLogs() {
        var lines = filteredEntries.map(\.plainText)
        if let partial = visiblePartialEntry, !partial.plainText.isEmpty {
            lines.append(partial.plainText)
        }
        LogExporter.export(title: session.project.name, lines: lines)
    }
}

private final class InteractiveLogTextView: NSTextView {
    var isInteractive = false
    var onSendBytes: ((Data) -> Void)?
    var onFocusChange: ((Bool) -> Void)?

    override var acceptsFirstResponder: Bool {
        true
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            onFocusChange?(true)
        }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned {
            onFocusChange?(false)
        }
        return resigned
    }

    override func mouseDown(with event: NSEvent) {
        if window?.firstResponder !== self {
            window?.makeFirstResponder(self)
        }
        super.mouseDown(with: event)
    }

    override func keyDown(with event: NSEvent) {
        guard isInteractive else {
            super.keyDown(with: event)
            return
        }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) {
            super.keyDown(with: event)
            return
        }

        if flags.contains(.control),
           let raw = event.charactersIgnoringModifiers?.lowercased(),
           let scalar = raw.unicodeScalars.first,
           scalar.value >= 97 && scalar.value <= 122 {
            let ctrlByte = UInt8(scalar.value - 96)
            onSendBytes?(Data([ctrlByte]))
            return
        }

        switch event.keyCode {
        case 36, 76: // Return, Keypad Enter
            onSendBytes?(Data([0x0D]))
        case 51: // Delete / Backspace
            onSendBytes?(Data([0x7F]))
        case 53: // Escape
            onSendBytes?(Data([0x1B]))
        case 48: // Tab
            onSendBytes?(Data([0x09]))
        case 126: // Up arrow
            onSendBytes?(Data("\u{001B}[A".utf8))
        case 125: // Down arrow
            onSendBytes?(Data("\u{001B}[B".utf8))
        case 123: // Left arrow
            onSendBytes?(Data("\u{001B}[D".utf8))
        case 124: // Right arrow
            onSendBytes?(Data("\u{001B}[C".utf8))
        default:
            if let chars = event.characters, !chars.isEmpty {
                onSendBytes?(Data(chars.utf8))
            } else {
                super.keyDown(with: event)
            }
        }
    }
}

private struct LogTextView: NSViewRepresentable {
    let sessionID: UUID
    let entries: [LogEntry]
    let partialEntry: LogEntry?
    let baseIndex: Int
    let isFiltered: Bool
    let isInteractive: Bool
    let searchQuery: String
    let isRegexSearch: Bool
    let currentMatchIndex: Int
    let jumpToMatchTrigger: UUID
    @Binding var isAutoScrollPaused: Bool
    @Binding var isTerminalFocused: Bool
    @Binding var totalMatchCount: Int
    @Binding var searchRegexError: String?
    let scrollToBottomTrigger: UUID
    let onSendBytes: (Data) -> Void
    let onResize: (UInt16, UInt16) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            isAutoScrollPaused: $isAutoScrollPaused,
            isTerminalFocused: $isTerminalFocused,
            totalMatchCount: $totalMatchCount,
            searchRegexError: $searchRegexError,
            onSendBytes: onSendBytes,
            onResize: onResize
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
        let textView = InteractiveLogTextView()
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
        textView.setAccessibilityLabel("Process Log Output")
        textView.isInteractive = isInteractive
        textView.onSendBytes = { data in
            context.coordinator.onSendBytes(data)
        }
        textView.onFocusChange = { focused in
            DispatchQueue.main.async {
                context.coordinator.isTerminalFocused.wrappedValue = focused
            }
        }

        scrollView.documentView = textView
        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.contentView.postsFrameChangedNotifications = true

        context.coordinator.scrollView = scrollView
        context.coordinator.textView = textView
        context.coordinator.installObservers()

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.isAutoScrollPaused = $isAutoScrollPaused
        context.coordinator.isTerminalFocused = $isTerminalFocused
        context.coordinator.totalMatchCount = $totalMatchCount
        context.coordinator.searchRegexError = $searchRegexError
        context.coordinator.onSendBytes = onSendBytes
        context.coordinator.onResize = onResize

        if let textView = context.coordinator.textView {
            textView.isInteractive = isInteractive
        }

        context.coordinator.update(
            sessionID: sessionID,
            entries: entries,
            partialEntry: partialEntry,
            baseIndex: baseIndex,
            isFiltered: isFiltered,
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
        var isTerminalFocused: Binding<Bool>
        var totalMatchCount: Binding<Int>
        var searchRegexError: Binding<String?>
        var onSendBytes: (Data) -> Void
        var onResize: (UInt16, UInt16) -> Void
        weak var scrollView: NSScrollView?
        weak var textView: InteractiveLogTextView?

        private var lastSessionID: UUID?
        private var lastBaseIndex: Int = 0
        private var lastWasFiltered: Bool = false
        private var renderedCount: Int = 0
        private var lastRenderedEntryID: UInt64 = 0
        private var renderedPartialLength: Int = 0
        private var lastPartialEntry: LogEntry?
        private var lastTrigger: UUID?
        private var lastSearchQuery: String = ""
        private var lastIsRegex: Bool = false
        private var lastMatchIndex: Int = -1
        private var lastJumpTrigger: UUID?
        private var highlightedRanges: [NSRange] = []
        private var isProgrammaticScroll = false
        private var boundsObserver: NSObjectProtocol?
        private var frameObserver: NSObjectProtocol?
        private var lastCols: UInt16 = 0
        private var lastRows: UInt16 = 0

        private let logFont = NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        private lazy var newlineAttributed = NSAttributedString(
            string: "\n",
            attributes: [.font: logFont, .foregroundColor: NSColor.labelColor]
        )

        init(
            isAutoScrollPaused: Binding<Bool>,
            isTerminalFocused: Binding<Bool>,
            totalMatchCount: Binding<Int>,
            searchRegexError: Binding<String?>,
            onSendBytes: @escaping (Data) -> Void,
            onResize: @escaping (UInt16, UInt16) -> Void
        ) {
            self.isAutoScrollPaused = isAutoScrollPaused
            self.isTerminalFocused = isTerminalFocused
            self.totalMatchCount = totalMatchCount
            self.searchRegexError = searchRegexError
            self.onSendBytes = onSendBytes
            self.onResize = onResize
        }

        deinit {
            if let boundsObserver {
                NotificationCenter.default.removeObserver(boundsObserver)
            }
            if let frameObserver {
                NotificationCenter.default.removeObserver(frameObserver)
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
            frameObserver = NotificationCenter.default.addObserver(
                forName: NSView.frameDidChangeNotification,
                object: contentView,
                queue: .main
            ) { [weak self] _ in
                self?.reportTerminalSizeIfChanged()
            }
        }

        private func reportTerminalSizeIfChanged() {
            guard let contentView = scrollView?.contentView else { return }
            let size = contentView.bounds.size
            guard size.width > 40, size.height > 40 else { return }

            let charWidth = max(6.0, "W".size(withAttributes: [.font: logFont]).width)
            let lineHeight = max(12.0, logFont.ascender - logFont.descender + logFont.leading)
            let cols = UInt16(max(20, min(500, Int((size.width - 20) / charWidth))))
            let rows = UInt16(max(5, min(200, Int((size.height - 16) / lineHeight))))

            if cols != lastCols || rows != lastRows {
                lastCols = cols
                lastRows = rows
                onResize(cols, rows)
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
            sessionID: UUID,
            entries: [LogEntry],
            partialEntry: LogEntry?,
            baseIndex: Int,
            isFiltered: Bool,
            searchQuery: String,
            isRegexSearch: Bool,
            currentMatchIndex: Int,
            jumpToMatchTrigger: UUID,
            paused: Bool,
            scrollToBottomTrigger: UUID
        ) {
            guard let textView, let storage = textView.textStorage else { return }

            let forceScroll = (lastTrigger != scrollToBottomTrigger)
            lastTrigger = scrollToBottomTrigger

            let filterStateChanged = (lastWasFiltered != isFiltered)
            let firstEntryMatchesIncremental = !isFiltered
                && lastSessionID == sessionID
                && baseIndex == lastBaseIndex
                && entries.count >= renderedCount
                && (renderedCount == 0 || (renderedCount <= entries.count && entries[renderedCount - 1].id == lastRenderedEntryID))

            let needsFullReset = filterStateChanged
                || !firstEntryMatchesIncremental
                || (isFiltered && (entries.count != renderedCount || entries.last?.id != lastRenderedEntryID))

            var contentChanged = false
            var incrementalAppendStart: Int?

            if needsFullReset {
                lastSessionID = sessionID
                lastBaseIndex = baseIndex
                lastWasFiltered = isFiltered
                renderedCount = entries.count
                lastRenderedEntryID = entries.last?.id ?? 0
                renderedPartialLength = 0
                lastPartialEntry = nil
                highlightedRanges.removeAll()

                let combined = NSMutableAttributedString()
                for (index, entry) in entries.enumerated() {
                    if index > 0 {
                        combined.append(newlineAttributed)
                    }
                    combined.append(LogAttributedStringBuilder.attributedString(for: entry, baseFont: logFont))
                }
                storage.beginEditing()
                storage.setAttributedString(combined)
                storage.endEditing()
                contentChanged = true
            } else if entries.count > renderedCount {
                removeTrailingPartial(from: storage)
                let appendOrigin = storage.length
                let delta = entries[renderedCount..<entries.count]
                let chunk = NSMutableAttributedString()
                for (offset, entry) in delta.enumerated() {
                    if renderedCount > 0 || offset > 0 {
                        chunk.append(newlineAttributed)
                    }
                    chunk.append(LogAttributedStringBuilder.attributedString(for: entry, baseFont: logFont))
                }
                storage.beginEditing()
                storage.append(chunk)
                storage.endEditing()
                renderedCount = entries.count
                lastRenderedEntryID = entries.last?.id ?? lastRenderedEntryID
                incrementalAppendStart = appendOrigin
                contentChanged = true
            }

            if contentChanged || partialEntry != lastPartialEntry {
                removeTrailingPartial(from: storage)
                if let partialEntry, !partialEntry.plainText.isEmpty {
                    let partialAttr = NSMutableAttributedString()
                    if renderedCount > 0 {
                        partialAttr.append(newlineAttributed)
                    }
                    partialAttr.append(LogAttributedStringBuilder.attributedString(for: partialEntry, baseFont: logFont))
                    storage.beginEditing()
                    storage.append(partialAttr)
                    storage.endEditing()
                    renderedPartialLength = partialAttr.length
                }
                lastPartialEntry = partialEntry
                contentChanged = true
            }

            let searchChanged = (searchQuery != lastSearchQuery)
                || (isRegexSearch != lastIsRegex)
                || (currentMatchIndex != lastMatchIndex)
                || (jumpToMatchTrigger != lastJumpTrigger)

            if contentChanged || searchChanged {
                let shouldScrollToMatch = (jumpToMatchTrigger != lastJumpTrigger) && !searchQuery.isEmpty
                let canIncrementalSearch = !searchChanged && !needsFullReset && (incrementalAppendStart != nil) && partialEntry == nil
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

            if searchQuery.isEmpty && (!paused || forceScroll) && (!entries.isEmpty || partialEntry != nil) && (contentChanged || forceScroll) {
                isProgrammaticScroll = true
                textView.scrollToEndOfDocument(nil)
                DispatchQueue.main.async { [weak self] in
                    self?.isProgrammaticScroll = false
                }
            }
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

        private func removeTrailingPartial(from storage: NSTextStorage) {
            guard renderedPartialLength > 0 else { return }
            let totalLen = storage.length
            let removeLen = min(renderedPartialLength, totalLen)
            if removeLen > 0 {
                storage.beginEditing()
                storage.deleteCharacters(in: NSRange(location: totalLen - removeLen, length: removeLen))
                storage.endEditing()
            }
            renderedPartialLength = 0
        }
    }
}
