import Foundation

struct SourceAppRule: Codable, Identifiable, Equatable {
    var id: UUID
    var app: String
    var browser: String
    var profile: String
    var enabled: Bool

    init(id: UUID = UUID(), app: String, browser: String, profile: String = "", enabled: Bool = true) {
        self.id = id
        self.app = app
        self.browser = browser
        self.profile = profile
        self.enabled = enabled
    }

    enum CodingKeys: String, CodingKey {
        case id, app, browser, profile, enabled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(UUID.self, forKey: .id)) ?? UUID()
        self.app = try container.decodeIfPresent(String.self, forKey: .app) ?? ""
        self.browser = try container.decodeIfPresent(String.self, forKey: .browser) ?? "Safari"
        self.profile = try container.decodeIfPresent(String.self, forKey: .profile) ?? ""
        self.enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }
}

struct URLRoutingRule: Codable, Identifiable, Equatable {
    var id: UUID
    var pattern: String
    var browser: String
    var profile: String
    var enabled: Bool

    init(id: UUID = UUID(), pattern: String, browser: String, profile: String = "", enabled: Bool = true) {
        self.id = id
        self.pattern = pattern
        self.browser = browser
        self.profile = profile
        self.enabled = enabled
    }

    enum CodingKeys: String, CodingKey {
        case id, pattern, browser, profile, enabled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(UUID.self, forKey: .id)) ?? UUID()
        self.pattern = try container.decodeIfPresent(String.self, forKey: .pattern) ?? ""
        self.browser = try container.decodeIfPresent(String.self, forKey: .browser) ?? "Safari"
        self.profile = try container.decodeIfPresent(String.self, forKey: .profile) ?? ""
        self.enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }
}

struct LocalFileRule: Codable, Identifiable, Equatable {
    var id: UUID
    var keyword: String
    var browser: String
    var profile: String
    var enabled: Bool

    init(id: UUID = UUID(), keyword: String, browser: String, profile: String = "", enabled: Bool = true) {
        self.id = id
        self.keyword = keyword
        self.browser = browser
        self.profile = profile
        self.enabled = enabled
    }

    enum CodingKeys: String, CodingKey {
        case id, keyword, browser, profile, enabled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(UUID.self, forKey: .id)) ?? UUID()
        self.keyword = try container.decodeIfPresent(String.self, forKey: .keyword) ?? ""
        self.browser = try container.decodeIfPresent(String.self, forKey: .browser) ?? "Safari"
        self.profile = try container.decodeIfPresent(String.self, forKey: .profile) ?? ""
        self.enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }
}

struct RouterConfig: Codable, Equatable {
    var defaultBrowser: String
    var defaultProfile: String
    var sourceAppRules: [SourceAppRule]
    var routingRules: [URLRoutingRule]
    var localFileRules: [LocalFileRule]

    static let `default` = RouterConfig(
        defaultBrowser: "Safari",
        defaultProfile: "",
        sourceAppRules: [],
        routingRules: [],
        localFileRules: []
    )

    init(
        defaultBrowser: String = "Safari",
        defaultProfile: String = "",
        sourceAppRules: [SourceAppRule] = [],
        routingRules: [URLRoutingRule] = [],
        localFileRules: [LocalFileRule] = []
    ) {
        self.defaultBrowser = defaultBrowser
        self.defaultProfile = defaultProfile
        self.sourceAppRules = sourceAppRules
        self.routingRules = routingRules
        self.localFileRules = localFileRules
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.defaultBrowser = try container.decodeIfPresent(String.self, forKey: .defaultBrowser) ?? "Safari"
        self.defaultProfile = try container.decodeIfPresent(String.self, forKey: .defaultProfile) ?? ""
        self.sourceAppRules = try container.decodeIfPresent([SourceAppRule].self, forKey: .sourceAppRules) ?? []
        self.routingRules = try container.decodeIfPresent([URLRoutingRule].self, forKey: .routingRules) ?? []
        self.localFileRules = try container.decodeIfPresent([LocalFileRule].self, forKey: .localFileRules) ?? []
    }
}

final class ConfigStore: ObservableObject {
    @Published var config: RouterConfig
    @Published var lastError: String?

    let configURL: URL

    static var defaultConfigURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport
            .appendingPathComponent("LinkRouter", isDirectory: true)
            .appendingPathComponent("config.json")
    }

    init(configURL: URL = ConfigStore.defaultConfigURL) {
        self.configURL = configURL
        self.config = ConfigStore.loadOrCreate(at: configURL)
    }

    static func loadOrCreate(at url: URL) -> RouterConfig {
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            if let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode(RouterConfig.self, from: data) {
                return decoded
            }
        }

        // Seed from bundled config.example.json if available
        if let bundledURL = Bundle.main.url(forResource: "config.example", withExtension: "json"),
           let data = try? Data(contentsOf: bundledURL),
           let decoded = try? JSONDecoder().decode(RouterConfig.self, from: data) {
            try? persist(decoded, to: url)
            return decoded
        }

        let fallback = RouterConfig.default
        try? persist(fallback, to: url)
        return fallback
    }

    static func persist(_ config: RouterConfig, to url: URL) throws {
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(config)
        try data.write(to: url, options: .atomic)
    }

    func save() {
        do {
            try ConfigStore.persist(config, to: configURL)
            lastError = nil
        } catch {
            lastError = "설정 저장 실패: \(error.localizedDescription)"
        }
    }

    func reload() {
        do {
            let data = try Data(contentsOf: configURL)
            let decoded = try JSONDecoder().decode(RouterConfig.self, from: data)
            self.config = decoded
            lastError = nil
        } catch {
            lastError = "설정 불러오기 실패: \(error.localizedDescription)"
        }
    }
}
