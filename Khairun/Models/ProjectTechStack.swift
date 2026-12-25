import Foundation
import SwiftUI

/// Detected framework or programming language for visual project badges.
enum ProjectTechStack: String, CaseIterable {
    case reactNative
    case expo
    case flutter
    case swift
    case nextjs
    case vite
    case astro
    case nuxt
    case vue
    case svelte
    case angular
    case react
    case nestjs
    case node
    case typescript
    case go
    case rust
    case django
    case fastapi
    case python
    case laravel
    case php
    case ruby
    case java
    case docker
    case makefile
    case shell

    var displayName: String {
        switch self {
        case .reactNative: return "React Native"
        case .expo: return "Expo"
        case .flutter: return "Flutter"
        case .swift: return "Swift"
        case .nextjs: return "Next.js"
        case .vite: return "Vite"
        case .astro: return "Astro"
        case .nuxt: return "Nuxt"
        case .vue: return "Vue"
        case .svelte: return "Svelte"
        case .angular: return "Angular"
        case .react: return "React"
        case .nestjs: return "NestJS"
        case .node: return "Node.js"
        case .typescript: return "TypeScript"
        case .go: return "Go"
        case .rust: return "Rust"
        case .django: return "Django"
        case .fastapi: return "FastAPI"
        case .python: return "Python"
        case .laravel: return "Laravel"
        case .php: return "PHP"
        case .ruby: return "Ruby"
        case .java: return "Java"
        case .docker: return "Docker"
        case .makefile: return "Makefile"
        case .shell: return "Shell"
        }
    }

    var assetName: String? {
        switch self {
        case .reactNative, .react: return "tech_react"
        case .expo: return "tech_expo"
        case .flutter: return "tech_flutter"
        case .swift: return "tech_swift"
        case .nextjs: return "tech_nextjs"
        case .vite: return "tech_vite"
        case .astro: return "tech_astro"
        case .nuxt: return "tech_nuxt"
        case .vue: return "tech_vue"
        case .svelte: return "tech_svelte"
        case .angular: return "tech_angular"
        case .nestjs: return "tech_nestjs"
        case .node: return "tech_node"
        case .typescript: return "tech_typescript"
        case .go: return "tech_go"
        case .rust: return "tech_rust"
        case .django: return "tech_django"
        case .fastapi: return "tech_fastapi"
        case .python: return "tech_python"
        case .laravel: return "tech_laravel"
        case .php: return "tech_php"
        case .ruby: return "tech_ruby"
        case .java: return "tech_java"
        case .docker: return "tech_docker"
        case .makefile, .shell: return nil
        }
    }

    var symbolName: String? {
        switch self {
        case .reactNative, .react: return "atom"
        case .expo: return "chevron.up.chevron.down"
        case .flutter: return "bird.fill"
        case .swift: return "swift"
        case .vite: return "bolt.fill"
        case .astro: return "sparkles"
        case .rust: return "gearshape.2.fill"
        case .fastapi: return "bolt.horizontal.fill"
        case .ruby: return "diamond.fill"
        case .java: return "cup.and.saucer.fill"
        case .docker: return "shippingbox.fill"
        case .makefile: return "hammer.fill"
        case .shell: return "terminal.fill"
        default: return nil
        }
    }

    var monogram: String? {
        switch self {
        case .nextjs: return "N"
        case .nuxt: return "Nx"
        case .vue: return "V"
        case .svelte: return "S"
        case .angular: return "A"
        case .nestjs: return "Ns"
        case .node: return "JS"
        case .typescript: return "TS"
        case .go: return "Go"
        case .django: return "Dj"
        case .python: return "Py"
        case .laravel: return "Lv"
        case .php: return "PHP"
        default: return nil
        }
    }

    var foregroundColor: Color {
        switch self {
        case .reactNative, .react: return Color(red: 0.14, green: 0.65, blue: 0.88)
        case .expo: return Color(red: 0.32, green: 0.34, blue: 0.90)
        case .flutter: return Color(red: 0.08, green: 0.56, blue: 0.95)
        case .swift: return Color(red: 0.94, green: 0.34, blue: 0.22)
        case .nextjs: return .primary
        case .vite: return Color(red: 0.58, green: 0.35, blue: 0.96)
        case .astro: return Color(red: 0.96, green: 0.38, blue: 0.22)
        case .nuxt: return Color(red: 0.05, green: 0.72, blue: 0.45)
        case .vue: return Color(red: 0.22, green: 0.70, blue: 0.48)
        case .svelte: return Color(red: 0.95, green: 0.29, blue: 0.16)
        case .angular: return Color(red: 0.85, green: 0.14, blue: 0.22)
        case .nestjs: return Color(red: 0.88, green: 0.15, blue: 0.33)
        case .node: return Color(red: 0.22, green: 0.64, blue: 0.26)
        case .typescript: return Color(red: 0.19, green: 0.47, blue: 0.80)
        case .go: return Color(red: 0.04, green: 0.67, blue: 0.82)
        case .rust: return Color(red: 0.82, green: 0.37, blue: 0.16)
        case .django: return Color(red: 0.13, green: 0.55, blue: 0.36)
        case .fastapi: return Color(red: 0.04, green: 0.65, blue: 0.58)
        case .python: return Color(red: 0.22, green: 0.48, blue: 0.72)
        case .laravel: return Color(red: 0.94, green: 0.26, blue: 0.20)
        case .php: return Color(red: 0.45, green: 0.48, blue: 0.74)
        case .ruby: return Color(red: 0.82, green: 0.15, blue: 0.20)
        case .java: return Color(red: 0.85, green: 0.42, blue: 0.14)
        case .docker: return Color(red: 0.13, green: 0.58, blue: 0.92)
        case .makefile: return Color(red: 0.56, green: 0.45, blue: 0.32)
        case .shell: return Color.secondary
        }
    }

    func foregroundColor(for colorScheme: ColorScheme) -> Color {
        guard colorScheme == .dark else { return foregroundColor }
        switch self {
        case .expo: return Color(red: 0.56, green: 0.60, blue: 1.0)
        case .typescript: return Color(red: 0.42, green: 0.70, blue: 1.0)
        case .django: return Color(red: 0.32, green: 0.82, blue: 0.58)
        case .python: return Color(red: 0.44, green: 0.72, blue: 0.96)
        case .php: return Color(red: 0.68, green: 0.72, blue: 0.96)
        case .makefile: return Color(red: 0.80, green: 0.68, blue: 0.54)
        case .angular, .nestjs, .ruby: return Color(red: 1.0, green: 0.46, blue: 0.52)
        default: return foregroundColor
        }
    }

    var backgroundColor: Color {
        foregroundColor.opacity(0.14)
    }

    // MARK: - Detection & Cache

    private static let cacheLock = NSLock()
    private static var cache: [String: ProjectTechStack] = [:]

    static func clearCache() {
        cacheLock.lock()
        cache.removeAll()
        cacheLock.unlock()
    }

    static func detect(for project: Project) -> ProjectTechStack {
        let key = "\(project.path)|\(project.effectiveCommandTemplate)|\(project.runnerType.rawValue)"
        cacheLock.lock()
        if let cached = cache[key] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let resolved = computeStack(for: project)
        cacheLock.lock()
        cache[key] = resolved
        cacheLock.unlock()
        return resolved
    }

    private static func computeStack(for project: Project) -> ProjectTechStack {
        let fm = FileManager.default
        let trimmedPath = project.path.trimmingCharacters(in: .whitespacesAndNewlines)

        if !trimmedPath.isEmpty {
            let dirURL = URL(fileURLWithPath: trimmedPath, isDirectory: true)
            if let pkgStack = detectFromPackageJSON(in: dirURL, fm: fm) {
                return pkgStack
            }
            if let manifestStack = detectFromManifests(in: dirURL, fm: fm) {
                return manifestStack
            }
        }

        if let cmdStack = detectFromCommand(project.effectiveCommandTemplate) {
            return cmdStack
        }
        return project.runnerType == .nodeScript ? .node : .shell
    }

    private static func detectFromPackageJSON(in dirURL: URL, fm: FileManager) -> ProjectTechStack? {
        let pkgURL = dirURL.appendingPathComponent("package.json")
        guard fm.fileExists(atPath: pkgURL.path),
              let data = try? Data(contentsOf: pkgURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let deps = (json["dependencies"] as? [String: Any] ?? [:])
            .merging(json["devDependencies"] as? [String: Any] ?? [:]) { a, _ in a }
        let scripts = (json["scripts"] as? [String: String] ?? [:]).values.joined(separator: " ").lowercased()

        let orderedChecks: [(keys: [String], stack: ProjectTechStack)] = [
            (["expo"], .expo),
            (["react-native"], .reactNative),
            (["next"], .nextjs),
            (["nuxt", "nuxt3"], .nuxt),
            (["astro"], .astro),
            (["@sveltejs/kit", "svelte"], .svelte),
            (["@angular/core"], .angular),
            (["@nestjs/core"], .nestjs),
            (["vue"], .vue),
            (["vite"], .vite),
            (["react"], .react),
            (["typescript"], .typescript)
        ]

        for check in orderedChecks {
            if check.keys.contains(where: { deps[$0] != nil }) {
                return check.stack
            }
        }

        if scripts.contains("expo") { return .expo }
        if scripts.contains("react-native") { return .reactNative }
        if scripts.contains("next ") || scripts == "next" { return .nextjs }
        if scripts.contains("vite") { return .vite }
        if scripts.contains("astro") { return .astro }
        if scripts.contains("nuxt") { return .nuxt }
        if scripts.contains("nest ") { return .nestjs }

        return .node
    }

    private static func detectFromManifests(in dirURL: URL, fm: FileManager) -> ProjectTechStack? {
        if fm.fileExists(atPath: dirURL.appendingPathComponent("pubspec.yaml").path) {
            return .flutter
        }
        if fm.fileExists(atPath: dirURL.appendingPathComponent("go.mod").path) {
            return .go
        }
        if fm.fileExists(atPath: dirURL.appendingPathComponent("Cargo.toml").path) {
            return .rust
        }
        if fm.fileExists(atPath: dirURL.appendingPathComponent("manage.py").path) {
            return .django
        }
        if let pyStack = detectPythonManifest(in: dirURL, fm: fm) {
            return pyStack
        }
        if fm.fileExists(atPath: dirURL.appendingPathComponent("artisan").path) {
            return .laravel
        }
        if fm.fileExists(atPath: dirURL.appendingPathComponent("composer.json").path) {
            return .php
        }
        if fm.fileExists(atPath: dirURL.appendingPathComponent("Gemfile").path) {
            return .ruby
        }
        if fm.fileExists(atPath: dirURL.appendingPathComponent("Package.swift").path) {
            return .swift
        }
        for javaFile in ["pom.xml", "build.gradle", "build.gradle.kts"] {
            if fm.fileExists(atPath: dirURL.appendingPathComponent(javaFile).path) {
                return .java
            }
        }
        for composeFile in ["docker-compose.yml", "docker-compose.yaml", "compose.yml", "compose.yaml"] {
            if fm.fileExists(atPath: dirURL.appendingPathComponent(composeFile).path) {
                return .docker
            }
        }
        if fm.fileExists(atPath: dirURL.appendingPathComponent("Makefile").path) {
            return .makefile
        }
        return nil
    }

    private static func detectPythonManifest(in dirURL: URL, fm: FileManager) -> ProjectTechStack? {
        let candidates = ["pyproject.toml", "requirements.txt"]
        for fileName in candidates {
            let url = dirURL.appendingPathComponent(fileName)
            guard fm.fileExists(atPath: url.path) else { continue }
            let content = (try? String(contentsOf: url, encoding: .utf8))?.lowercased() ?? ""
            if content.contains("fastapi") { return .fastapi }
            if content.contains("django") { return .django }
            return .python
        }
        return nil
    }

    private static func detectFromCommand(_ command: String) -> ProjectTechStack? {
        let cmd = command.lowercased()
        let rules: [(tokens: [String], stack: ProjectTechStack)] = [
            (["expo"], .expo),
            (["react-native"], .reactNative),
            (["flutter"], .flutter),
            (["next"], .nextjs),
            (["vite"], .vite),
            (["astro"], .astro),
            (["nuxt"], .nuxt),
            (["svelte"], .svelte),
            (["go run", "go build"], .go),
            (["cargo "], .rust),
            (["uvicorn", "fastapi"], .fastapi),
            (["manage.py", "django"], .django),
            (["python", "pytest"], .python),
            (["artisan", "laravel"], .laravel),
            (["php "], .php),
            (["rails", "ruby ", "bundle exec"], .ruby),
            (["swift "], .swift),
            (["java ", "./gradlew", "mvn "], .java),
            (["docker"], .docker),
            (["make "], .makefile),
            (["node ", "npm ", "yarn ", "pnpm ", "bun "], .node)
        ]

        for rule in rules {
            if rule.tokens.contains(where: { cmd.contains($0) }) {
                return rule.stack
            }
        }
        return nil
    }
}

/// Compact rounded badge rendering an official framework or language icon.
struct TechStackIconView: View {
    let stack: ProjectTechStack
    var size: CGFloat = 24
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let fg = stack.foregroundColor(for: colorScheme)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(fg.opacity(colorScheme == .dark ? 0.18 : 0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .stroke(fg.opacity(0.28), lineWidth: 1)
                )

            if let assetName = stack.assetName {
                Image(assetName)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(.primary)
                    .frame(width: size * 0.66, height: size * 0.66)
            } else if let symbol = stack.symbolName {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.48, weight: .semibold))
                    .foregroundColor(fg)
            } else if let monogram = stack.monogram {
                Text(monogram)
                    .font(.system(size: monogram.count >= 3 ? size * 0.34 : size * 0.43, weight: .bold, design: .rounded))
                    .foregroundColor(fg)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(stack.displayName)
    }
}
