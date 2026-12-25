import Foundation

/// Pendeteksi konfigurasi project otomatis berdasarkan file manifest dan lockfile.
enum ProjectDetector {
    struct DetectedConfig: Equatable {
        let command: String
        let suggestedPort: Int?
        let detectedKind: String
    }

    static func detectConfigFile(at path: String) -> (fileURL: URL, config: ProjectConfigFile)? {
        guard let fileURL = ProjectConfigService.findConfigFile(in: path),
              let config = try? ProjectConfigService.load(from: fileURL) else {
            return nil
        }
        return (fileURL, config)
    }

    static func detect(at path: String) -> DetectedConfig? {
        let dirURL = URL(fileURLWithPath: path, isDirectory: true)
        let fm = FileManager.default

        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: dirURL.path, isDirectory: &isDir), isDir.boolValue else {
            return nil
        }

        if let node = detectNode(in: dirURL, fm: fm) {
            return node
        }
        if fm.fileExists(atPath: dirURL.appendingPathComponent("go.mod").path) {
            return DetectedConfig(command: "go run .", suggestedPort: 8080, detectedKind: "Go")
        }
        if fm.fileExists(atPath: dirURL.appendingPathComponent("Cargo.toml").path) {
            return DetectedConfig(command: "cargo run", suggestedPort: 8080, detectedKind: "Rust (Cargo)")
        }
        if fm.fileExists(atPath: dirURL.appendingPathComponent("manage.py").path) {
            return DetectedConfig(command: "python3 manage.py runserver", suggestedPort: 8000, detectedKind: "Django (Python)")
        }
        for composeFile in ["docker-compose.yml", "docker-compose.yaml", "compose.yml", "compose.yaml"] {
            if fm.fileExists(atPath: dirURL.appendingPathComponent(composeFile).path) {
                return DetectedConfig(command: "docker compose up", suggestedPort: nil, detectedKind: "Docker Compose")
            }
        }
        if let makeConfig = detectMakefile(in: dirURL, fm: fm) {
            return makeConfig
        }

        return nil
    }

    private static func detectNode(in dirURL: URL, fm: FileManager) -> DetectedConfig? {
        let pkgURL = dirURL.appendingPathComponent("package.json")
        guard fm.fileExists(atPath: pkgURL.path),
              let data = try? Data(contentsOf: pkgURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let pm: String
        if fm.fileExists(atPath: dirURL.appendingPathComponent("pnpm-lock.yaml").path) {
            pm = "pnpm"
        } else if fm.fileExists(atPath: dirURL.appendingPathComponent("yarn.lock").path) {
            pm = "yarn"
        } else if fm.fileExists(atPath: dirURL.appendingPathComponent("bun.lockb").path) ||
                    fm.fileExists(atPath: dirURL.appendingPathComponent("bun.lock").path) {
            pm = "bun"
        } else {
            pm = "npm"
        }

        let scripts = json["scripts"] as? [String: String] ?? [:]
        let chosenScript = ["dev", "start", "serve"].first { scripts[$0] != nil }

        let command: String
        if let script = chosenScript {
            if pm == "npm" {
                command = (script == "start") ? "npm start" : "npm run \(script)"
            } else {
                command = "\(pm) \(script)"
            }
        } else {
            command = (pm == "npm") ? "npm start" : "\(pm) dev"
        }

        let deps = (json["dependencies"] as? [String: Any] ?? [:])
            .merging(json["devDependencies"] as? [String: Any] ?? [:]) { a, _ in a }
        let scriptBody = chosenScript.flatMap { scripts[$0] } ?? ""

        let suggestedPort: Int?
        if deps["expo"] != nil || deps["react-native"] != nil || scriptBody.contains("expo") || scriptBody.contains("react-native") {
            suggestedPort = 8081
        } else if deps["vite"] != nil || scriptBody.contains("vite") {
            suggestedPort = 5173
        } else if deps["astro"] != nil || scriptBody.contains("astro") {
            suggestedPort = 4321
        } else {
            suggestedPort = 3000
        }

        return DetectedConfig(
            command: command,
            suggestedPort: suggestedPort,
            detectedKind: "Node (\(pm))"
        )
    }

    private static func detectMakefile(in dirURL: URL, fm: FileManager) -> DetectedConfig? {
        let makeURL = dirURL.appendingPathComponent("Makefile")
        guard fm.fileExists(atPath: makeURL.path),
              let content = try? String(contentsOf: makeURL, encoding: .utf8) else {
            return nil
        }

        var targets = Set<String>()
        for line in content.split(whereSeparator: \.isNewline) {
            let str = String(line)
            if str.hasPrefix("\t") || str.hasPrefix("#") || str.hasPrefix(".") {
                continue
            }
            if let colonIndex = str.firstIndex(of: ":") {
                let candidate = str[..<colonIndex].trimmingCharacters(in: .whitespaces)
                if !candidate.isEmpty && !candidate.contains(" ") && !candidate.contains("=") {
                    targets.insert(candidate)
                }
            }
        }

        let preferred = ["dev", "run", "serve", "start"].first { targets.contains($0) }
        guard let target = preferred else {
            return DetectedConfig(command: "make", suggestedPort: nil, detectedKind: "Makefile")
        }
        return DetectedConfig(command: "make \(target)", suggestedPort: nil, detectedKind: "Makefile")
    }
}
