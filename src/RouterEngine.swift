import Foundation

struct RouteDecision: Equatable {
    let browser: String
    let profile: String
    let reason: String
}

enum RouterEngine {
    // MARK: - Public Routing Entry Points

    static func routeURL(_ urlString: String, config: RouterConfig, sourceAppOverride: String? = nil) -> RouteDecision {
        if urlString.lowercased().hasPrefix("file://") {
            let filePath: String
            if let url = URL(string: urlString), url.isFileURL {
                filePath = url.path
            } else {
                filePath = String(urlString.dropFirst("file://".count))
            }
            return routeLocalFile(filePath, config: config)
        }

        // 1) Source app rules
        let enabledSourceRules = config.sourceAppRules.filter { $0.enabled && !$0.app.trimmingCharacters(in: .whitespaces).isEmpty }
        if !enabledSourceRules.isEmpty {
            let sourceInfo = sourceAppOverride ?? getSourceAppInfo()
            if !sourceInfo.isEmpty {
                for rule in enabledSourceRules {
                    if sourceInfo.localizedCaseInsensitiveContains(rule.app) {
                        return RouteDecision(
                            browser: rule.browser,
                            profile: rule.profile,
                            reason: "출처 앱 규칙 일치: \(rule.app)"
                        )
                    }
                }
            }
        }

        // 2) URL pattern rules
        let urlHost = extractHost(from: urlString)
        for rule in config.routingRules where rule.enabled {
            let pattern = rule.pattern.trimmingCharacters(in: .whitespaces)
            if matchesURLRule(urlString: urlString, urlHost: urlHost, pattern: pattern) {
                return RouteDecision(
                    browser: rule.browser,
                    profile: rule.profile,
                    reason: "URL 규칙 일치: \(pattern)"
                )
            }
        }

        // 3) Default browser
        return RouteDecision(
            browser: config.defaultBrowser,
            profile: config.defaultProfile,
            reason: "기본 브라우저"
        )
    }

    static func routeLocalFile(_ filePath: String, config: RouterConfig) -> RouteDecision {
        let fileContent = readFilePrefix(atPath: filePath, maxBytes: 32768)

        for rule in config.routingRules where rule.enabled {
            let pattern = rule.pattern.trimmingCharacters(in: .whitespaces)
            if matchesLocalFilePattern(filePath: filePath, fileContent: fileContent, pattern: pattern) {
                return RouteDecision(
                    browser: rule.browser,
                    profile: rule.profile,
                    reason: "URL 규칙(로컬 파일) 일치: \(pattern)"
                )
            }
        }

        for rule in config.localFileRules where rule.enabled {
            let keyword = rule.keyword.trimmingCharacters(in: .whitespaces)
            if !keyword.isEmpty &&
                (filePath.localizedCaseInsensitiveContains(keyword) ||
                 fileContent.localizedCaseInsensitiveContains(keyword)) {
                return RouteDecision(
                    browser: rule.browser,
                    profile: rule.profile,
                    reason: "로컬 파일 규칙 일치: \(keyword)"
                )
            }
        }

        return RouteDecision(
            browser: config.defaultBrowser,
            profile: config.defaultProfile,
            reason: "기본 브라우저"
        )
    }

    // MARK: - Open Browser

    static func openTarget(_ target: String, browser: String, profile: String) {
        let targetBrowser = browser.trimmingCharacters(in: .whitespaces).isEmpty ? "Safari" : browser
        let targetProfile = profile.trimmingCharacters(in: .whitespaces)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        if !targetProfile.isEmpty {
            process.arguments = ["-na", targetBrowser, "--args", "--profile-directory=\(targetProfile)", target]
        } else {
            process.arguments = ["-a", targetBrowser, target]
        }

        do {
            try process.run()
        } catch {
            NSLog("LinkRouter: Failed to launch browser '%@': %@", targetBrowser, error.localizedDescription)
        }
    }

    // MARK: - Helpers

    static func getSourceAppInfo() -> String {
        let script = """
        asn=$(lsappinfo visibleProcessList | grep -oE 'ASN:0x[0-9a-fA-F]+-0x[0-9a-fA-F]+-"[^"]+"' | grep -vE '"(LinkRouter|applet)"' | head -n 1 | cut -d'"' -f1 | sed 's/-$//')
        [ -n "$asn" ] && lsappinfo info -only name -only bundleID -only bundlepath "$asn"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return ""
        }
    }

    static func extractHost(from urlString: String) -> String {
        if let components = URLComponents(string: urlString), let host = components.host, !host.isEmpty {
            return host.lowercased()
        }

        var text = urlString
        if let range = text.range(of: "://") {
            text = String(text[range.upperBound...])
        }
        for delimiter in ["/", "?", "#", ":"] {
            if let range = text.range(of: delimiter) {
                text = String(text[..<range.lowerBound])
            }
        }
        return text.lowercased()
    }

    static func matchesURLRule(urlString: String, urlHost: String, pattern: String) -> Bool {
        if pattern.isEmpty { return false }
        let lowerPattern = pattern.lowercased()
        let lowerHost = urlHost.lowercased()

        if lowerPattern.hasPrefix("*.") {
            let suffix = String(lowerPattern.dropFirst(1))     // ".corp.example.com"
            let rootDomain = String(lowerPattern.dropFirst(2)) // "corp.example.com"
            return lowerHost.hasSuffix(suffix) || lowerHost == rootDomain
        } else if lowerPattern.contains("/") {
            return urlString.lowercased().contains(lowerPattern)
        } else {
            return lowerHost == lowerPattern || lowerHost.hasSuffix("." + lowerPattern)
        }
    }

    static func matchesLocalFilePattern(filePath: String, fileContent: String, pattern: String) -> Bool {
        if pattern.isEmpty { return false }
        var token = pattern
        if token.hasPrefix("*.") {
            token = String(token.dropFirst(1))
        }
        return filePath.localizedCaseInsensitiveContains(token) ||
            fileContent.localizedCaseInsensitiveContains(token)
    }

    private static func readFilePrefix(atPath path: String, maxBytes: Int) -> String {
        guard let handle = FileHandle(forReadingAtPath: path) else { return "" }
        defer { try? handle.close() }
        let data = (try? handle.read(upToCount: maxBytes)) ?? Data()
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }
}
