import AppKit
import Foundation

struct BrowserProfile: Identifiable, Hashable {
    var id: String { directory }
    let directory: String
    let name: String
    let userName: String

    var displayLabel: String {
        if userName.isEmpty {
            return "\(name) (\(directory))"
        }
        return "\(name) — \(userName) (\(directory))"
    }
}

struct DetectedBrowser: Identifiable, Hashable {
    var id: String { name }
    let name: String
    let bundleID: String
    let path: String
}

enum BrowserDetector {
    private static let chromiumLocalStatePaths: [String: String] = [
        "Google Chrome": "Library/Application Support/Google/Chrome/Local State",
        "Google Chrome Beta": "Library/Application Support/Google/Chrome Beta/Local State",
        "Google Chrome Canary": "Library/Application Support/Google/Chrome Canary/Local State",
        "Brave Browser": "Library/Application Support/BraveSoftware/Brave-Browser/Local State",
        "Microsoft Edge": "Library/Application Support/Microsoft Edge/Local State",
        "Whale": "Library/Application Support/Naver/Whale/Local State",
        "Vivaldi": "Library/Application Support/Vivaldi/Local State",
        "Arc": "Library/Application Support/Arc/User Data/Local State",
        "Chromium": "Library/Application Support/Chromium/Local State"
    ]

    static func detectInstalledBrowsers() -> [DetectedBrowser] {
        let searchDirs = [
            "/Applications",
            "/System/Applications",
            (NSHomeDirectory() as NSString).appendingPathComponent("Applications")
        ]

        let fm = FileManager.default
        var seen = Set<String>()
        var browsers: [DetectedBrowser] = []

        for dir in searchDirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where item.hasSuffix(".app") {
                let appPath = (dir as NSString).appendingPathComponent(item)
                let appName = (item as NSString).deletingPathExtension
                if appName == "LinkRouter" || seen.contains(appName) {
                    continue
                }

                let plistPath = (appPath as NSString).appendingPathComponent("Contents/Info.plist")
                guard let plist = NSDictionary(contentsOfFile: plistPath) else { continue }

                if handlesHTTPS(plist: plist) {
                    let bundleID = (plist["CFBundleIdentifier"] as? String) ?? ""
                    seen.insert(appName)
                    browsers.append(DetectedBrowser(name: appName, bundleID: bundleID, path: appPath))
                }
            }
        }

        return browsers.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func detectProfiles(for browserName: String) -> [BrowserProfile] {
        guard let relPath = chromiumLocalStatePaths[browserName] else { return [] }
        let fullPath = (NSHomeDirectory() as NSString).appendingPathComponent(relPath)
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: fullPath)),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let profileDict = root["profile"] as? [String: Any],
              let infoCache = profileDict["info_cache"] as? [String: [String: Any]] else {
            return []
        }

        var profiles: [BrowserProfile] = []
        for (dirKey, info) in infoCache {
            let name = (info["name"] as? String) ?? dirKey
            let userName = (info["user_name"] as? String) ?? ""
            profiles.append(BrowserProfile(directory: dirKey, name: name, userName: userName))
        }

        return profiles.sorted { lhs, rhs in
            if lhs.directory == "Default" { return true }
            if rhs.directory == "Default" { return false }
            return lhs.directory.localizedStandardCompare(rhs.directory) == .orderedAscending
        }
    }

    static func detectInstalledApps() -> [String] {
        let searchDirs = [
            "/Applications",
            (NSHomeDirectory() as NSString).appendingPathComponent("Applications")
        ]
        let fm = FileManager.default
        var names = Set<String>()

        for dir in searchDirs {
            guard let items = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for item in items where item.hasSuffix(".app") {
                let appName = (item as NSString).deletingPathExtension
                if appName != "LinkRouter" {
                    names.insert(appName)
                }
            }
        }

        for app in NSWorkspace.shared.runningApplications {
            if app.activationPolicy == .regular, let name = app.localizedName, name != "LinkRouter" {
                names.insert(name)
            }
        }

        return names.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    static func isLinkRouterDefaultBrowser() -> Bool {
        guard let testURL = URL(string: "https://example.com"),
              let appURL = NSWorkspace.shared.urlForApplication(toOpen: testURL) else {
            return false
        }
        let bundle = Bundle(url: appURL)
        return bundle?.bundleIdentifier == "com.linkrouter.app" ||
            appURL.deletingPathExtension().lastPathComponent == "LinkRouter"
    }

    private static func handlesHTTPS(plist: NSDictionary) -> Bool {
        guard let urlTypes = plist["CFBundleURLTypes"] as? [[String: Any]] else { return false }
        for entry in urlTypes {
            if let schemes = entry["CFBundleURLSchemes"] as? [String] {
                let lower = schemes.map { $0.lowercased() }
                if lower.contains("https") && lower.contains("http") {
                    return true
                }
            }
        }
        return false
    }
}
