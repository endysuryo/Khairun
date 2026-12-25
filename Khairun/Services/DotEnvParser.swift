import Foundation

/// Pure-Foundation `.env` parser and live-loader for project environment files.
enum DotEnvParser {
    struct LoadResult: Equatable {
        var values: [String: String]
        /// Maps each loaded key to the `.env` file path that supplied its final value.
        var sources: [String: String]
        var warnings: [String]
    }

    private static let ignoredTemplateSuffixes = [
        ".example",
        ".sample",
        ".template",
        ".dist"
    ]

    /// Parses `.env` file contents into ordered `(key, value)` pairs.
    /// Supports `#` comments, optional `export ` prefix, single/double quotes, and escaped sequences.
    static func parse(content: String) -> [(key: String, value: String)] {
        var result: [(key: String, value: String)] = []
        let lines = content
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")

        for rawLine in lines {
            var line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") {
                continue
            }

            if line.hasPrefix("export "), line.count > 7 {
                line = String(line.dropFirst(7)).trimmingCharacters(in: .whitespaces)
            }

            guard let eqIndex = line.firstIndex(of: "=") else {
                continue
            }

            let key = String(line[..<eqIndex]).trimmingCharacters(in: .whitespaces)
            guard isValidEnvKey(key) else { continue }

            let rawValue = String(line[line.index(after: eqIndex)...]).trimmingCharacters(in: .whitespaces)
            let value = parseValue(rawValue)
            result.append((key: key, value: value))
        }

        return result
    }

    /// Resolves an entry from `project.envFiles` relative to `projectPath` (or expands `~` / absolute path).
    static func resolveFileURL(for entry: String, projectPath: String) -> URL? {
        let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.hasPrefix("/") || trimmed.hasPrefix("~") {
            let expanded = (trimmed as NSString).expandingTildeInPath
            return URL(fileURLWithPath: expanded).standardizedFileURL
        }

        let baseURL = URL(fileURLWithPath: projectPath, isDirectory: true).standardizedFileURL
        return baseURL.appendingPathComponent(trimmed).standardizedFileURL
    }

    /// Reads and merges `envFiles` in order (later files override earlier ones).
    static func loadMerged(envFiles: [String], projectPath: String) -> LoadResult {
        var values: [String: String] = [:]
        var sources: [String: String] = [:]
        var warnings: [String] = []
        let fm = FileManager.default

        for entry in envFiles {
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            guard let url = resolveFileURL(for: trimmed, projectPath: projectPath) else {
                warnings.append("Invalid env file path: \(trimmed)")
                continue
            }

            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else {
                warnings.append("Env file not found: \(trimmed)")
                continue
            }

            guard let content = try? String(contentsOf: url, encoding: .utf8) else {
                warnings.append("Unable to read env file: \(trimmed)")
                continue
            }

            for (key, value) in parse(content: content) {
                values[key] = value
                sources[key] = trimmed
            }
        }

        return LoadResult(values: values, sources: sources, warnings: warnings)
    }

    /// Discovers candidate `.env*` files directly inside `projectPath`, excluding template/example files.
    static func discoverDotEnvFiles(in projectPath: String) -> [String] {
        let trimmed = projectPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(atPath: trimmed) else { return [] }

        let candidates = items.filter { name in
            guard name == ".env" || name.hasPrefix(".env.") else { return false }
            let lower = name.lowercased()
            if ignoredTemplateSuffixes.contains(where: { lower.hasSuffix($0) }) {
                return false
            }
            var isDir: ObjCBool = false
            let fullPath = URL(fileURLWithPath: trimmed, isDirectory: true).appendingPathComponent(name).path
            return fm.fileExists(atPath: fullPath, isDirectory: &isDir) && !isDir.boolValue
        }

        // Order: `.env`, `.env.development`, `.env.local`, `.env.development.local`, then alphabetical
        let priority = [".env", ".env.development", ".env.local", ".env.development.local"]
        return candidates.sorted { lhs, rhs in
            let lIdx = priority.firstIndex(of: lhs) ?? Int.max
            let rIdx = priority.firstIndex(of: rhs) ?? Int.max
            if lIdx != rIdx { return lIdx < rIdx }
            return lhs < rhs
        }
    }

    /// Returns `true` if `key` likely contains sensitive credentials and should be masked in UI previews.
    static func isSensitiveKey(_ key: String) -> Bool {
        let filtered = ProjectConfigService.filterSafeEnv([key: ""])
        return !filtered.excludedKeys.isEmpty
    }

    // MARK: - Helpers

    private static func isValidEnvKey(_ key: String) -> Bool {
        guard let first = key.first else { return false }
        guard first.isLetter || first == "_" else { return false }
        return key.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    private static func parseValue(_ raw: String) -> String {
        guard !raw.isEmpty else { return "" }

        if raw.hasPrefix("\"") {
            return parseDoubleQuoted(raw)
        }
        if raw.hasPrefix("'") {
            return parseSingleQuoted(raw)
        }

        // Unquoted value: strip inline comment preceded by whitespace (` # ...`)
        var result = ""
        var prevWasWhitespace = false
        for ch in raw {
            if ch == "#" && prevWasWhitespace {
                break
            }
            result.append(ch)
            prevWasWhitespace = ch.isWhitespace
        }
        return result.trimmingCharacters(in: .whitespaces)
    }

    private static func parseSingleQuoted(_ raw: String) -> String {
        let inner = raw.dropFirst()
        if let endIdx = inner.firstIndex(of: "'") {
            return String(inner[..<endIdx])
        }
        return String(inner)
    }

    private static func parseDoubleQuoted(_ raw: String) -> String {
        var result = ""
        var idx = raw.index(after: raw.startIndex)
        while idx < raw.endIndex {
            let ch = raw[idx]
            if ch == "\\" {
                let nextIdx = raw.index(after: idx)
                if nextIdx < raw.endIndex {
                    let escaped = raw[nextIdx]
                    switch escaped {
                    case "n": result.append("\n")
                    case "r": result.append("\r")
                    case "t": result.append("\t")
                    case "\"": result.append("\"")
                    case "\\": result.append("\\")
                    default:
                        result.append("\\")
                        result.append(escaped)
                    }
                    idx = raw.index(after: nextIdx)
                    continue
                }
            } else if ch == "\"" {
                break
            }
            result.append(ch)
            idx = raw.index(after: idx)
        }
        return result
    }
}
