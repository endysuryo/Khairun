import AppKit
import CoreText
import Foundation
import SwiftUI

/// Kind of custom icon assigned to a project or group.
enum CustomIconKind: String, Codable, Hashable, CaseIterable, Identifiable {
    case sfSymbol
    case emoji

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sfSymbol: return "SF Symbols"
        case .emoji: return "Emoji"
        }
    }
}

/// Optional tint color for custom SF Symbol icons.
enum CustomIconColor: String, Codable, Hashable, CaseIterable, Identifiable {
    case blue
    case indigo
    case purple
    case pink
    case red
    case orange
    case yellow
    case green
    case teal
    case gray

    var id: String { rawValue }

    var displayName: String {
        rawValue.capitalized
    }

    func swiftUIColor(for colorScheme: ColorScheme) -> Color {
        switch self {
        case .blue:
            return colorScheme == .dark
                ? Color(red: 0.36, green: 0.67, blue: 1.0)
                : Color(red: 0.08, green: 0.45, blue: 0.90)
        case .indigo:
            return colorScheme == .dark
                ? Color(red: 0.56, green: 0.60, blue: 1.0)
                : Color(red: 0.32, green: 0.34, blue: 0.88)
        case .purple:
            return colorScheme == .dark
                ? Color(red: 0.76, green: 0.54, blue: 1.0)
                : Color(red: 0.56, green: 0.27, blue: 0.84)
        case .pink:
            return colorScheme == .dark
                ? Color(red: 1.0, green: 0.48, blue: 0.68)
                : Color(red: 0.88, green: 0.18, blue: 0.47)
        case .red:
            return colorScheme == .dark
                ? Color(red: 1.0, green: 0.46, blue: 0.44)
                : Color(red: 0.85, green: 0.19, blue: 0.17)
        case .orange:
            return colorScheme == .dark
                ? Color(red: 1.0, green: 0.65, blue: 0.30)
                : Color(red: 0.90, green: 0.42, blue: 0.06)
        case .yellow:
            return colorScheme == .dark
                ? Color(red: 0.98, green: 0.82, blue: 0.28)
                : Color(red: 0.76, green: 0.56, blue: 0.02)
        case .green:
            return colorScheme == .dark
                ? Color(red: 0.32, green: 0.84, blue: 0.48)
                : Color(red: 0.13, green: 0.60, blue: 0.28)
        case .teal:
            return colorScheme == .dark
                ? Color(red: 0.30, green: 0.82, blue: 0.84)
                : Color(red: 0.04, green: 0.58, blue: 0.62)
        case .gray:
            return colorScheme == .dark
                ? Color(red: 0.72, green: 0.74, blue: 0.78)
                : Color(red: 0.42, green: 0.44, blue: 0.48)
        }
    }
}

/// Custom icon override (SF Symbol or Emoji) for a `Project` or `ProjectGroup`.
struct CustomIcon: Codable, Hashable {
    var kind: CustomIconKind
    var value: String
    var color: CustomIconColor?

    init(kind: CustomIconKind, value: String, color: CustomIconColor? = nil) {
        self.kind = kind
        self.value = value
        self.color = kind == .sfSymbol ? color : nil
    }

    var isRenderable: Bool {
        switch kind {
        case .sfSymbol:
            return Self.isValidSFSymbol(value)
        case .emoji:
            return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// Returns true if the given name resolves to a system SF Symbol on this macOS version.
    static func isValidSFSymbol(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return NSImage(systemSymbolName: trimmed, accessibilityDescription: nil) != nil
    }

    /// Extracts the first extended grapheme cluster (`Character`), preserving ZWJ emojis,
    /// skin-tone modifiers, and variation selectors.
    static func extractFirstEmojiOrGrapheme(from input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return nil }
        return String(first)
    }

    /// Returns true if the leading grapheme of `input` looks like an emoji character
    /// (as opposed to plain ASCII search text like "rocket").
    static func isEmojiInput(_ input: String) -> Bool {
        guard let grapheme = extractFirstEmojiOrGrapheme(from: input) else { return false }
        return grapheme.unicodeScalars.contains { scalar in
            scalar.properties.isEmojiPresentation ||
                (scalar.properties.isEmoji && grapheme.unicodeScalars.count > 1)
        }
    }

    static func sfSymbol(_ name: String, color: CustomIconColor? = nil) -> CustomIcon? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidSFSymbol(trimmed) else { return nil }
        return CustomIcon(kind: .sfSymbol, value: trimmed, color: color)
    }

    static func emoji(_ raw: String) -> CustomIcon? {
        guard let grapheme = extractFirstEmojiOrGrapheme(from: raw), !grapheme.isEmpty else {
            return nil
        }
        return CustomIcon(kind: .emoji, value: grapheme, color: nil)
    }
}

/// Curated macOS 13+ compatible SF Symbols and Emoji presets for the icon picker.
enum CustomIconCatalog {
    struct SFSymbolCategory: Identifiable {
        let id: String
        let title: String
        let symbols: [String]
    }

    struct EmojiPreset: Identifiable {
        let emoji: String
        let name: String
        let keywords: String
        var id: String { emoji }
    }

    struct EmojiCategory: Identifiable {
        let id: String
        let title: String
        let tabIcon: String
        let emojis: [EmojiPreset]
    }

    private static let rawSymbolCategories: [SFSymbolCategory] = [
        SFSymbolCategory(
            id: "dev",
            title: "Development & Terminal",
            symbols: [
                "terminal.fill",
                "chevron.left.forwardslash.chevron.right",
                "curlybraces",
                "hammer.fill",
                "wrench.and.screwdriver.fill",
                "ladybug.fill",
                "cpu.fill",
                "memorychip.fill",
                "command",
                "ant.fill",
                "testtube.2",
                "puzzlepiece.fill"
            ]
        ),
        SFSymbolCategory(
            id: "servers",
            title: "Servers & Cloud",
            symbols: [
                "server.rack",
                "externaldrive.connected.to.line.below.fill",
                "cylinder.split.1x2.fill",
                "cloud.fill",
                "bolt.fill",
                "bolt.horizontal.fill",
                "flame.fill",
                "gearshape.fill",
                "gearshape.2.fill",
                "waveform.path.ecg",
                "chart.bar.fill",
                "gauge.medium"
            ]
        ),
        SFSymbolCategory(
            id: "web",
            title: "Web & Network",
            symbols: [
                "network",
                "globe",
                "safari.fill",
                "antenna.radiowaves.left.and.right",
                "wifi",
                "link",
                "paperplane.fill",
                "sparkles",
                "atom",
                "wand.and.stars",
                "paintbrush.fill",
                "photo.fill"
            ]
        ),
        SFSymbolCategory(
            id: "devices",
            title: "Mobile & Devices",
            symbols: [
                "iphone",
                "ipad",
                "laptopcomputer",
                "desktopcomputer",
                "applewatch",
                "gamecontroller.fill",
                "headphones",
                "tv.fill",
                "cube.fill",
                "shippingbox.fill",
                "cart.fill",
                "creditcard.fill"
            ]
        ),
        SFSymbolCategory(
            id: "groups",
            title: "Groups & Folders",
            symbols: [
                "square.stack.3d.up.fill",
                "square.grid.2x2.fill",
                "rectangle.3.group.fill",
                "folder.fill",
                "tray.full.fill",
                "doc.text.fill",
                "book.closed.fill",
                "building.2.fill",
                "person.2.fill",
                "archivebox.fill",
                "briefcase.fill",
                "bookmark.fill"
            ]
        ),
        SFSymbolCategory(
            id: "status",
            title: "Status & Shapes",
            symbols: [
                "lock.shield.fill",
                "key.fill",
                "bell.fill",
                "star.fill",
                "heart.fill",
                "flag.fill",
                "tag.fill",
                "leaf.fill",
                "tortoise.fill",
                "hare.fill",
                "bird.fill",
                "cup.and.saucer.fill",
                "diamond.fill",
                "crown.fill",
                "shield.fill",
                "checkmark.seal.fill"
            ]
        )
    ]

    /// Runtime-filtered categories containing only symbols available on the running macOS version.
    static let symbolCategories: [SFSymbolCategory] = rawSymbolCategories.compactMap { category in
        let available = category.symbols.filter { CustomIcon.isValidSFSymbol($0) }
        guard !available.isEmpty else { return nil }
        return SFSymbolCategory(id: category.id, title: category.title, symbols: available)
    }

    /// Complete macOS system Unicode emoji catalog ordered like macOS Character Viewer (`⌃⌘Space`).
    static let emojiCategories: [EmojiCategory] = buildAllEmojiCategories()

    /// Flat list of all system emojis across every category.
    static let emojiPresets: [EmojiPreset] = emojiCategories.flatMap(\.emojis)

    // MARK: - Full System Emoji Builder (macOS Character Viewer Order)

    private static let extraAliasesByScalar: [UInt32: String] = [
        0x1F680: "launch deploy start ship roket",
        0x26A1: "bolt lightning fast vite energy petir kilat",
        0x1F310: "globe web internet frontend site nextjs dunia",
        0x1F4BB: "laptop computer dev code macbook komputer",
        0x1F5A5: "desktop monitor screen dashboard komputer",
        0x1F4F1: "phone mobile ios android app hp",
        0x1F4E6: "package box bundle npm container paket",
        0x1F433: "docker whale container service paus",
        0x1F525: "fire flame hot firebase live api panas",
        0x2728: "sparkles magic new feature astro bintang",
        0x1F6E0: "tools build wrench hammer dev alat",
        0x2699: "gear config settings worker pengaturan",
        0x1F9EA: "test lab experiment tube qa",
        0x1F916: "robot bot ai agent automation",
        0x1F9E0: "brain ai ml intelligence model otak",
        0x1F5C4: "database db cabinet storage sql",
        0x1F4CA: "chart analytics metrics dashboard grafik",
        0x1F510: "lock auth security encrypted kunci",
        0x1F511: "key token secret auth oauth kunci",
        0x1F6E1: "shield security guard firewall perisai",
        0x2601: "cloud infra aws gcp server awan",
        0x1F9E9: "puzzle plugin module extension",
        0x1F980: "crab rust cargo kepiting",
        0x1F40D: "snake python django fastapi ular",
        0x1F418: "elephant postgres php gajah",
        0x2615: "coffee java spring cafe kopi",
        0x1F426: "bird flutter dart swift burung",
        0x1F419: "octopus github git gurita",
        0x1F98A: "fox gitlab rubah",
        0x1F41E: "bug debug fix kutu",
        0x1F34E: "apple macos ios swift apel",
        0x1F431: "cat kitty kucing",
        0x1F436: "dog puppy anjing",
        0x1F3E0: "home house rumah",
        0x1F697: "car auto mobil",
        0x1F4DA: "books docs documentation wiki buku",
        0x1F4C1: "folder directory group project",
        0x2B50: "star favorite pinned bintang",
        0x2764: "heart love hati cinta"
    ]

    private static func buildAllEmojiCategories() -> [EmojiCategory] {
        let emojiFont = CTFontCreateWithName("Apple Color Emoji" as CFString, 16, nil)
        let fontAttributes = [kCTFontAttributeName as NSAttributedString.Key: emojiFont]
        let idLocale = Locale(identifier: "id_ID")

        func isSupportedBySystemEmojiFont(_ emoji: String) -> Bool {
            let attr = NSAttributedString(string: emoji, attributes: fontAttributes)
            let line = CTLineCreateWithAttributedString(attr)
            let glyphCount = CTLineGetGlyphCount(line)
            guard glyphCount > 0,
                  let runs = CTLineGetGlyphRuns(line) as? [CTRun],
                  !runs.isEmpty else {
                return false
            }

            // Ensure every glyph run actually resolved to AppleColorEmoji (not LastResort / fallback)
            for run in runs {
                let count = CTRunGetGlyphCount(run)
                var glyphs = [CGGlyph](repeating: 0, count: count)
                CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
                if glyphs.contains(0) { return false }

                let attrs = CTRunGetAttributes(run) as NSDictionary
                if let runFont = attrs[kCTFontAttributeName as String] {
                    let psName = CTFontCopyPostScriptName(runFont as! CTFont) as String
                    if psName != "AppleColorEmoji" { return false }
                }
            }

            // Reject unsupported ZWJ sequences that split into unligated individual emojis
            let zwjCount = emoji.unicodeScalars.filter { $0.value == 0x200D }.count
            if zwjCount > 0 {
                let componentCount = zwjCount + 1
                return glyphCount < componentCount
            }
            return glyphCount == 1
        }

        func localizedFlagKeywords(for emoji: String) -> String {
            let scalars = Array(emoji.unicodeScalars)
            guard scalars.count == 2,
                  (0x1F1E6...0x1F1FF).contains(scalars[0].value),
                  (0x1F1E6...0x1F1FF).contains(scalars[1].value),
                  let c1 = Unicode.Scalar(0x41 + (scalars[0].value - 0x1F1E6)),
                  let c2 = Unicode.Scalar(0x41 + (scalars[1].value - 0x1F1E6)) else {
                return ""
            }
            let regionCode = "\(c1)\(c2)"
            let idName = idLocale.localizedString(forRegionCode: regionCode) ?? ""
            return "bendera \(regionCode.lowercased()) \(idName.lowercased())"
        }

        return EmojiCatalogData.categories.compactMap { rawCat in
            var presets: [EmojiPreset] = []
            presets.reserveCapacity(300)

            for line in rawCat.tsvRows.split(separator: "\n") {
                let parts = line.split(separator: "\t", maxSplits: 1)
                guard parts.count == 2 else { continue }
                let emoji = String(parts[0])
                guard isSupportedBySystemEmojiFont(emoji) else { continue }

                let name = String(parts[1])
                let firstScalar = emoji.unicodeScalars.first?.value ?? 0
                let extra = extraAliasesByScalar[firstScalar] ?? ""
                let flagExtra = rawCat.id == "flags" ? localizedFlagKeywords(for: emoji) : ""
                let keywords = "\(name.lowercased()) \(extra) \(flagExtra)"
                    .trimmingCharacters(in: .whitespacesAndNewlines)

                presets.append(EmojiPreset(emoji: emoji, name: name, keywords: keywords))
            }

            guard !presets.isEmpty else { return nil }
            return EmojiCategory(
                id: rawCat.id,
                title: rawCat.title,
                tabIcon: rawCat.tabIcon,
                emojis: presets
            )
        }
    }
}

// MARK: - Shared Icon Views

/// Renders a project's custom SF Symbol or Emoji icon inside a rounded badge,
/// falling back to the auto-detected `TechStackIconView` when unset or unavailable.
struct ProjectIconView: View {
    let customIcon: CustomIcon?
    let fallbackStack: ProjectTechStack
    var size: CGFloat = 24
    @Environment(\.colorScheme) private var colorScheme

    init(project: Project, size: CGFloat = 24) {
        self.customIcon = project.customIcon
        self.fallbackStack = ProjectTechStack.detect(for: project)
        self.size = size
    }

    init(customIcon: CustomIcon?, fallbackStack: ProjectTechStack, size: CGFloat = 24) {
        self.customIcon = customIcon
        self.fallbackStack = fallbackStack
        self.size = size
    }

    var body: some View {
        if let icon = customIcon, icon.isRenderable {
            switch icon.kind {
            case .sfSymbol:
                let fg = icon.color?.swiftUIColor(for: colorScheme) ?? fallbackStack.foregroundColor(for: colorScheme)
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .fill(fg.opacity(colorScheme == .dark ? 0.18 : 0.14))
                        .overlay(
                            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                                .stroke(fg.opacity(0.28), lineWidth: 1)
                        )
                    Image(systemName: icon.value)
                        .font(.system(size: size * 0.48, weight: .semibold))
                        .foregroundColor(fg)
                }
                .frame(width: size, height: size)
                .accessibilityLabel(icon.value)

            case .emoji:
                let glyph = CustomIcon.extractFirstEmojiOrGrapheme(from: icon.value) ?? icon.value
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .fill(Color.secondary.opacity(colorScheme == .dark ? 0.18 : 0.11))
                        .overlay(
                            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                                .stroke(Color.secondary.opacity(0.24), lineWidth: 1)
                        )
                    Text(glyph)
                        .font(.system(size: size * 0.56))
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                }
                .frame(width: size, height: size)
                .accessibilityLabel(glyph)
            }
        } else {
            TechStackIconView(stack: fallbackStack, size: size)
        }
    }
}

/// Renders a group's custom SF Symbol or Emoji icon, defaulting to `square.stack.3d.up.fill`.
struct GroupIconView: View {
    static let defaultSymbolName = "square.stack.3d.up.fill"

    enum Style {
        case inline(size: CGFloat = 16, idleColor: Color = .secondary)
        case badge(size: CGFloat = 38)
    }

    let customIcon: CustomIcon?
    let style: Style
    var isRunning: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    init(group: ProjectGroup, style: Style = .inline(), isRunning: Bool = false) {
        self.customIcon = group.customIcon
        self.style = style
        self.isRunning = isRunning
    }

    init(customIcon: CustomIcon?, style: Style = .inline(), isRunning: Bool = false) {
        self.customIcon = customIcon
        self.style = style
        self.isRunning = isRunning
    }

    var body: some View {
        switch style {
        case .inline(let size, let idleColor):
            if let icon = customIcon, icon.isRenderable {
                switch icon.kind {
                case .sfSymbol:
                    let fg = isRunning ? Color.green : (icon.color?.swiftUIColor(for: colorScheme) ?? idleColor)
                    Image(systemName: icon.value)
                        .font(.system(size: size * 0.9, weight: .medium))
                        .foregroundColor(fg)
                        .frame(width: size + 4, height: size + 4)
                        .accessibilityHidden(true)

                case .emoji:
                    let glyph = CustomIcon.extractFirstEmojiOrGrapheme(from: icon.value) ?? icon.value
                    Text(glyph)
                        .font(.system(size: size))
                        .frame(width: size + 4, height: size + 4)
                        .accessibilityHidden(true)
                }
            } else {
                Image(systemName: Self.defaultSymbolName)
                    .font(.system(size: size * 0.9, weight: .medium))
                    .foregroundColor(isRunning ? .green : idleColor)
                    .frame(width: size + 4, height: size + 4)
                    .accessibilityHidden(true)
            }

        case .badge(let size):
            if let icon = customIcon, icon.isRenderable, icon.kind == .emoji {
                let glyph = CustomIcon.extractFirstEmojiOrGrapheme(from: icon.value) ?? icon.value
                let baseColor: Color = isRunning ? .green : .secondary
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .fill(baseColor.opacity(colorScheme == .dark ? 0.18 : 0.12))
                        .overlay(
                            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                                .stroke(baseColor.opacity(0.28), lineWidth: 1)
                        )
                    Text(glyph)
                        .font(.system(size: size * 0.54))
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                }
                .frame(width: size, height: size)
                .accessibilityHidden(true)
            } else {
                let symbol: String = {
                    if let icon = customIcon, icon.kind == .sfSymbol, icon.isRenderable {
                        return icon.value
                    }
                    return Self.defaultSymbolName
                }()
                let fg: Color = {
                    if isRunning { return .green }
                    if let icon = customIcon, icon.kind == .sfSymbol, icon.isRenderable, let color = icon.color {
                        return color.swiftUIColor(for: colorScheme)
                    }
                    return .accentColor
                }()
                ZStack {
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .fill(fg.opacity(0.14))
                        .overlay(
                            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                                .stroke(fg.opacity(0.28), lineWidth: 1)
                        )
                    Image(systemName: symbol)
                        .font(.system(size: size * 0.47, weight: .semibold))
                        .foregroundColor(fg)
                }
                .frame(width: size, height: size)
                .accessibilityHidden(true)
            }
        }
    }
}
