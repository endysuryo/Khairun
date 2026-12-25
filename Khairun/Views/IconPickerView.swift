import AppKit
import SwiftUI

/// Describes whether the icon picker is customizing a Project (with tech-stack fallback) or a Group.
enum IconPickerTarget {
    case project(fallbackStack: ProjectTechStack)
    case group
}

/// Reusable popover content for picking an SF Symbol (with optional tint) or Emoji,
/// or resetting back to the item's default icon.
struct IconPickerView: View {
    @Binding var selection: CustomIcon?
    let target: IconPickerTarget
    var onReset: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme

    @State private var activeTab: CustomIconKind
    @State private var symbolQuery: String = ""
    @State private var emojiQuery: String = ""
    @State private var selectedColor: CustomIconColor?

    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 8)

    init(
        selection: Binding<CustomIcon?>,
        target: IconPickerTarget,
        onReset: (() -> Void)? = nil
    ) {
        self._selection = selection
        self.target = target
        self.onReset = onReset
        let initial = selection.wrappedValue
        self._activeTab = State(initialValue: initial?.kind ?? .sfSymbol)
        self._selectedColor = State(initialValue: initial?.color)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            previewHeader

            Picker("Icon Type", selection: $activeTab) {
                ForEach(CustomIconKind.allCases) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Icon Type")

            if activeTab == .sfSymbol {
                sfSymbolsSection
            } else {
                emojiSection
            }
        }
        .padding(12)
        .frame(width: 344)
    }

    // MARK: - Header

    private var previewHeader: some View {
        HStack(spacing: 10) {
            previewBadge

            VStack(alignment: .leading, spacing: 2) {
                Text(headerTitle)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(headerSubtitle)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 4)

            Button("Reset to Default") {
                selection = nil
                selectedColor = nil
                onReset?()
            }
            .controlSize(.small)
            .disabled(selection == nil)
            .help("Reset back to the default icon")
        }
    }

    @ViewBuilder
    private var previewBadge: some View {
        switch target {
        case .project(let fallbackStack):
            ProjectIconView(customIcon: selection, fallbackStack: fallbackStack, size: 36)
        case .group:
            GroupIconView(customIcon: selection, style: .badge(size: 36))
        }
    }

    private var headerTitle: String {
        guard let selection else { return "Default Icon" }
        switch selection.kind {
        case .sfSymbol: return "Custom SF Symbol"
        case .emoji: return "Custom Emoji"
        }
    }

    private var headerSubtitle: String {
        guard let selection else {
            switch target {
            case .project(let stack): return "Auto-detected (\(stack.displayName))"
            case .group: return GroupIconView.defaultSymbolName
            }
        }
        switch selection.kind {
        case .sfSymbol:
            if let color = selection.color {
                return "\(selection.value) • \(color.displayName)"
            }
            return selection.value
        case .emoji:
            return selection.value
        }
    }

    // MARK: - SF Symbols Tab

    private var trimmedSymbolQuery: String {
        symbolQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredSymbolCategories: [CustomIconCatalog.SFSymbolCategory] {
        let query = trimmedSymbolQuery.lowercased()
        guard !query.isEmpty else { return CustomIconCatalog.symbolCategories }
        return CustomIconCatalog.symbolCategories.compactMap { category in
            let matches = category.symbols.filter {
                $0.lowercased().contains(query) || category.title.lowercased().contains(query)
            }
            guard !matches.isEmpty else { return nil }
            return CustomIconCatalog.SFSymbolCategory(id: category.id, title: category.title, symbols: matches)
        }
    }

    private var sfSymbolsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            searchField(
                placeholder: "Search or type SF Symbol name…",
                text: $symbolQuery,
                accessibilityLabel: "Search or enter SF Symbol name"
            )

            colorSwatchRow

            if !trimmedSymbolQuery.isEmpty && CustomIcon.isValidSFSymbol(trimmedSymbolQuery) {
                Button {
                    selection = CustomIcon.sfSymbol(trimmedSymbolQuery, color: selectedColor)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: trimmedSymbolQuery)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(activeSymbolTint)
                            .frame(width: 22, height: 22)
                        Text("Use \"\(trimmedSymbolQuery)\"")
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundColor(.accentColor)
                            .opacity(selection?.kind == .sfSymbol && selection?.value == trimmedSymbolQuery ? 1 : 0)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.accentColor.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if filteredSymbolCategories.isEmpty {
                        Text(CustomIcon.isValidSFSymbol(trimmedSymbolQuery)
                             ? "Click \"Use\" above to apply this custom symbol."
                             : "No matching SF Symbols found.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 20)
                    } else {
                        ForEach(filteredSymbolCategories) { category in
                            VStack(alignment: .leading, spacing: 5) {
                                Text(category.title)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundColor(.secondary)
                                LazyVGrid(columns: gridColumns, spacing: 6) {
                                    ForEach(category.symbols, id: \.self) { symbol in
                                        symbolTile(symbol)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(height: 230)
        }
    }

    private var activeSymbolTint: Color {
        if let selectedColor {
            return selectedColor.swiftUIColor(for: colorScheme)
        }
        switch target {
        case .project(let stack):
            return stack.foregroundColor(for: colorScheme)
        case .group:
            return .accentColor
        }
    }

    private var colorSwatchRow: some View {
        HStack(spacing: 6) {
            Button {
                selectedColor = nil
                if var current = selection, current.kind == .sfSymbol {
                    current.color = nil
                    selection = current
                }
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.secondary.opacity(0.16))
                        .frame(width: 18, height: 18)
                    Image(systemName: "line.diagonal")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary)
                    if selectedColor == nil {
                        Circle()
                            .stroke(Color.primary, lineWidth: 1.5)
                            .frame(width: 22, height: 22)
                    }
                }
                .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help("Default Color")
            .accessibilityLabel("Default tint color")

            ForEach(CustomIconColor.allCases) { color in
                let swatch = color.swiftUIColor(for: colorScheme)
                Button {
                    selectedColor = color
                    if var current = selection, current.kind == .sfSymbol {
                        current.color = color
                        selection = current
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(swatch)
                            .frame(width: 16, height: 16)
                        if selectedColor == color {
                            Circle()
                                .stroke(Color.primary, lineWidth: 1.5)
                                .frame(width: 22, height: 22)
                        }
                    }
                    .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help(color.displayName)
                .accessibilityLabel("\(color.displayName) tint color")
            }

            Spacer(minLength: 0)
        }
    }

    private func symbolTile(_ symbol: String) -> some View {
        let isSelected = selection?.kind == .sfSymbol && selection?.value == symbol
        return Button {
            selection = CustomIcon(kind: .sfSymbol, value: symbol, color: selectedColor)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? activeSymbolTint.opacity(0.2) : Color.secondary.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(isSelected ? activeSymbolTint : Color.clear, lineWidth: 1.5)
                    )
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(isSelected ? activeSymbolTint : .primary)
            }
            .frame(height: 32)
        }
        .buttonStyle(.plain)
        .help(symbol)
        .accessibilityLabel(symbol)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    }

    // MARK: - Emoji Tab

    private var trimmedEmojiQuery: String {
        emojiQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var customEmojiCandidate: String? {
        guard !trimmedEmojiQuery.isEmpty,
              CustomIcon.isEmojiInput(trimmedEmojiQuery),
              let grapheme = CustomIcon.extractFirstEmojiOrGrapheme(from: trimmedEmojiQuery) else {
            return nil
        }
        return grapheme
    }

    private var filteredEmojiCategories: [CustomIconCatalog.EmojiCategory] {
        let query = trimmedEmojiQuery.lowercased()
        guard !query.isEmpty else { return CustomIconCatalog.emojiCategories }
        return CustomIconCatalog.emojiCategories.compactMap { category in
            let matches = category.emojis.filter {
                $0.emoji.contains(query) ||
                $0.keywords.contains(query) ||
                category.title.lowercased().contains(query)
            }
            guard !matches.isEmpty else { return nil }
            return CustomIconCatalog.EmojiCategory(
                id: category.id,
                title: category.title,
                tabIcon: category.tabIcon,
                emojis: matches
            )
        }
    }

    private var shouldShowDirectEmojiButton: Bool {
        guard let candidate = customEmojiCandidate else { return false }
        let alreadyInGrid = filteredEmojiCategories.contains { category in
            category.emojis.contains { $0.emoji == candidate }
        }
        return !alreadyInGrid
    }

    private var emojiSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            searchField(
                placeholder: "Search emoji…",
                text: $emojiQuery,
                accessibilityLabel: "Search or paste emoji"
            )

            if shouldShowDirectEmojiButton, let candidate = customEmojiCandidate {
                Button {
                    selection = CustomIcon(kind: .emoji, value: candidate)
                } label: {
                    HStack(spacing: 8) {
                        Text(candidate)
                            .font(.system(size: 16))
                            .frame(width: 22, height: 22)
                        Text("Use \"\(candidate)\"")
                            .font(.caption.weight(.medium))
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundColor(.accentColor)
                            .opacity(selection?.kind == .emoji && selection?.value == candidate ? 1 : 0)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.accentColor.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            ScrollViewReader { proxy in
                VStack(spacing: 6) {
                    ScrollView {
                        if filteredEmojiCategories.isEmpty {
                            Text(customEmojiCandidate != nil
                                 ? "Click \"Use\" above to apply this emoji."
                                 : "No matching emojis.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 20)
                        } else {
                            LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 5) {
                                ForEach(filteredEmojiCategories) { category in
                                    Section {
                                        ForEach(category.emojis) { preset in
                                            emojiTile(preset)
                                        }
                                    } header: {
                                        Text(category.title)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(.secondary)
                                            .padding(.top, 4)
                                            .padding(.bottom, 2)
                                            .id("emoji-cat-\(category.id)")
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .frame(height: 256)

                    if trimmedEmojiQuery.isEmpty {
                        Divider()
                        HStack(spacing: 0) {
                            ForEach(CustomIconCatalog.emojiCategories) { category in
                                Button {
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        proxy.scrollTo("emoji-cat-\(category.id)", anchor: .top)
                                    }
                                } label: {
                                    Text(category.tabIcon)
                                        .font(.system(size: 14))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 2)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help(category.title)
                                .accessibilityLabel("Jump to \(category.title)")
                            }
                        }
                    }
                }
            }
        }
    }

    private func emojiTile(_ preset: CustomIconCatalog.EmojiPreset) -> some View {
        let isSelected = selection?.kind == .emoji && selection?.value == preset.emoji
        return Button {
            selection = CustomIcon(kind: .emoji, value: preset.emoji)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                    )
                Text(preset.emoji)
                    .font(.system(size: 17))
            }
            .frame(height: 32)
        }
        .buttonStyle(.plain)
        .help(preset.name)
        .accessibilityLabel(preset.name)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    }

    // MARK: - Search Field

    private func searchField(placeholder: String, text: Binding<String>, accessibilityLabel: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundColor(.secondary)
                .accessibilityHidden(true)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.caption)
                .accessibilityLabel(accessibilityLabel)
            if !text.wrappedValue.isEmpty {
                Button {
                    text.wrappedValue = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.secondary.opacity(0.22), lineWidth: 1)
        )
    }
}

/// Modal sheet wrapper around `IconPickerView` for sidebar context-menu actions.
struct IconPickerSheet: View {
    let title: String
    let target: IconPickerTarget
    let onSave: (CustomIcon?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draftIcon: CustomIcon?

    init(
        itemName: String,
        initialIcon: CustomIcon?,
        target: IconPickerTarget,
        onSave: @escaping (CustomIcon?) -> Void
    ) {
        self.title = "Icon for \"\(itemName)\""
        self.target = target
        self.onSave = onSave
        self._draftIcon = State(initialValue: initialIcon)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .padding(.horizontal, 12)
                .padding(.top, 12)

            IconPickerView(selection: $draftIcon, target: target)

            Divider()

            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("Save") {
                    onSave(draftIcon)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .frame(width: 368)
    }
}
