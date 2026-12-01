import AppKit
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

    static func openTarget(_ target: String, browser: String, profile: String, completion: (() -> Void)? = nil) {
        let targetBrowser = browser.trimmingCharacters(in: .whitespaces).isEmpty ? "Safari" : browser
        let targetProfile = profile.trimmingCharacters(in: .whitespaces)
        let appURL = resolveApplicationURL(for: targetBrowser)

        if !targetProfile.isEmpty {
            openWithProfile(
                target: target,
                targetBrowser: targetBrowser,
                targetProfile: targetProfile,
                appURL: appURL,
                completion: completion
            )
            return
        }

        if let appURL, let targetURL = makeTargetURL(from: target) {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            config.createsNewApplicationInstance = false
            NSWorkspace.shared.open([targetURL], withApplicationAt: appURL, configuration: config) { runningApp, error in
                DispatchQueue.main.async {
                    if let error {
                        NSLog("LinkRouter: NSWorkspace open failed for '%@': %@", targetBrowser, error.localizedDescription)
                        fallbackOpen(arguments: ["-a", targetBrowser, target])
                    } else if let runningApp {
                        activateRunningApplication(runningApp, appURL: nil)
                    }
                    completion?()
                }
            }
            return
        }

        fallbackOpen(arguments: ["-a", targetBrowser, target])
        if let appURL, let runningApp = findRunningApplication(appURL: appURL, browserName: targetBrowser) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                activateRunningApplication(runningApp, appURL: appURL)
                completion?()
            }
        } else {
            DispatchQueue.main.async { completion?() }
        }
    }

    private static func openWithProfile(
        target: String,
        targetBrowser: String,
        targetProfile: String,
        appURL: URL?,
        completion: (() -> Void)?
    ) {
        let profileArg = "--profile-directory=\(targetProfile)"
        let runningApp = findRunningApplication(appURL: appURL, browserName: targetBrowser)

        // When the browser is already running, invoke its executable directly instead of `open -na`
        // so macOS does not spawn a duplicate Dock/WindowServer app instance that flashes and steals focus.
        if let runningApp,
           let bundleURL = appURL ?? runningApp.bundleURL,
           let executableURL = Bundle(url: bundleURL)?.executableURL {
            let process = Process()
            process.executableURL = executableURL
            process.arguments = [profileArg, target]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice

            var didFinish = false
            let finishAndActivate: () -> Void = {
                DispatchQueue.main.async {
                    guard !didFinish else { return }
                    didFinish = true
                    // Brief delay lets Chromium finish selecting/raising the target profile window before activation
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                        activateRunningApplication(runningApp, appURL: bundleURL)
                        completion?()
                    }
                }
            }

            process.terminationHandler = { _ in
                finishAndActivate()
            }

            do {
                try process.run()
                // Safety fallback if the helper process takes longer than expected to exit
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    finishAndActivate()
                }
                return
            } catch {
                NSLog("LinkRouter: Direct executable launch failed for '%@': %@", targetBrowser, error.localizedDescription)
            }
        }

        // Cold launch (browser not running yet): launch cleanly via LaunchServices with profile arguments
        if let appURL {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            config.createsNewApplicationInstance = false
            config.arguments = [profileArg, target]
            NSWorkspace.shared.openApplication(at: appURL, configuration: config) { launchedApp, error in
                DispatchQueue.main.async {
                    if let error {
                        NSLog("LinkRouter: NSWorkspace openApplication failed for '%@': %@", targetBrowser, error.localizedDescription)
                        fallbackOpen(arguments: ["-na", targetBrowser, "--args", profileArg, target])
                    } else if let launchedApp {
                        activateRunningApplication(launchedApp, appURL: nil)
                    }
                    completion?()
                }
            }
            return
        }

        fallbackOpen(arguments: ["-na", targetBrowser, "--args", profileArg, target])
        DispatchQueue.main.async { completion?() }
    }

    private static func fallbackOpen(arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = arguments
        do {
            try process.run()
        } catch {
            NSLog("LinkRouter: Failed to run /usr/bin/open %@: %@", arguments.joined(separator: " "), error.localizedDescription)
        }
    }

    private static func makeTargetURL(from target: String) -> URL? {
        if target.hasPrefix("/") {
            return URL(fileURLWithPath: target)
        }
        return URL(string: target)
    }

    private static func resolveApplicationURL(for browser: String) -> URL? {
        let fm = FileManager.default
        if browser.hasPrefix("/"), fm.fileExists(atPath: browser) {
            return URL(fileURLWithPath: browser)
        }

        let appFileName = browser.hasSuffix(".app") ? browser : "\(browser).app"
        let searchDirs = [
            "/Applications",
            "/System/Applications",
            (NSHomeDirectory() as NSString).appendingPathComponent("Applications"),
            "/Applications/Utilities"
        ]
        for dir in searchDirs {
            let candidate = (dir as NSString).appendingPathComponent(appFileName)
            if fm.fileExists(atPath: candidate) {
                return URL(fileURLWithPath: candidate)
            }
        }

        if let byBundleID = NSWorkspace.shared.urlForApplication(withBundleIdentifier: browser) {
            return byBundleID
        }

        if let running = NSWorkspace.shared.runningApplications.first(where: { app in
            matchesBrowserName(app: app, browserName: browser)
        }) {
            return running.bundleURL
        }

        return nil
    }

    private static func findRunningApplication(appURL: URL?, browserName: String) -> NSRunningApplication? {
        if let appURL, let bundleID = Bundle(url: appURL)?.bundleIdentifier {
            if let match = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first(where: { !$0.isTerminated }) {
                return match
            }
        }

        return NSWorkspace.shared.runningApplications.first { app in
            !app.isTerminated && matchesBrowserName(app: app, browserName: browserName)
        }
    }

    private static func matchesBrowserName(app: NSRunningApplication, browserName: String) -> Bool {
        let normalized = browserName.hasSuffix(".app") ? String(browserName.dropLast(4)) : browserName
        if let localized = app.localizedName, localized.caseInsensitiveCompare(normalized) == .orderedSame {
            return true
        }
        if let bundleName = app.bundleURL?.deletingPathExtension().lastPathComponent,
           bundleName.caseInsensitiveCompare(normalized) == .orderedSame {
            return true
        }
        return false
    }

    private static func activateRunningApplication(_ app: NSRunningApplication, appURL: URL?) {
        if app.isHidden {
            app.unhide()
        }
        if #available(macOS 14.0, *) {
            NSApp.yieldActivation(to: app)
        }
        app.activate(options: [.activateIgnoringOtherApps])

        // Ask LaunchServices to activate as well so macOS reliably switches Spaces / brings it forward
        if let appURL {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            config.createsNewApplicationInstance = false
            NSWorkspace.shared.openApplication(at: appURL, configuration: config, completionHandler: nil)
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
