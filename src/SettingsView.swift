import AppKit
import SwiftUI

enum SettingsTab: String, CaseIterable, Identifiable {
    case general = "일반"
    case sourceApps = "출처 앱 규칙"
    case urlRules = "URL 규칙"
    case localFiles = "로컬 HTML 규칙"
    case test = "규칙 테스트"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .general: return "gearshape"
        case .sourceApps: return "app.badge"
        case .urlRules: return "globe"
        case .localFiles: return "doc.text"
        case .test: return "play.circle"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: ConfigStore
    @State private var selectedTab: SettingsTab = .general
    @State private var installedBrowsers: [DetectedBrowser] = BrowserDetector.detectInstalledBrowsers()
    @State private var isDefaultBrowser: Bool = BrowserDetector.isLinkRouterDefaultBrowser()

    var body: some View {
        NavigationSplitView {
            List(SettingsTab.allCases, selection: $selectedTab) { tab in
                Label(tab.rawValue, systemImage: tab.systemImage)
                    .tag(tab)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 170, ideal: 185, max: 220)
        } detail: {
            VStack(spacing: 0) {
                if let err = store.lastError {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.yellow)
                        Text(err)
                            .font(.callout)
                        Spacer()
                        Button("닫기") { store.lastError = nil }
                            .buttonStyle(.borderless)
                    }
                    .padding(10)
                    .background(Color.red.opacity(0.12))
                }

                Group {
                    switch selectedTab {
                    case .general:
                        GeneralSettingsTab(
                            store: store,
                            installedBrowsers: installedBrowsers,
                            isDefaultBrowser: $isDefaultBrowser,
                            onRefreshBrowsers: {
                                installedBrowsers = BrowserDetector.detectInstalledBrowsers()
                                isDefaultBrowser = BrowserDetector.isLinkRouterDefaultBrowser()
                            }
                        )
                    case .sourceApps:
                        SourceAppRulesTab(store: store, installedBrowsers: installedBrowsers)
                    case .urlRules:
                        URLRulesTab(store: store, installedBrowsers: installedBrowsers)
                    case .localFiles:
                        LocalFileRulesTab(store: store, installedBrowsers: installedBrowsers)
                    case .test:
                        RuleTesterTab(store: store)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 740, minHeight: 500)
        .onAppear {
            installedBrowsers = BrowserDetector.detectInstalledBrowsers()
            isDefaultBrowser = BrowserDetector.isLinkRouterDefaultBrowser()
        }
    }
}

// MARK: - Browser & Profile Picker Component

struct BrowserProfilePicker: View {
    @Binding var browser: String
    @Binding var profile: String
    let installedBrowsers: [DetectedBrowser]
    var onChange: () -> Void = {}

    @State private var customBrowserMode = false
    @State private var customProfileMode = false

    private var profiles: [BrowserProfile] {
        BrowserDetector.detectProfiles(for: browser)
    }

    private var browserNames: [String] {
        var list = installedBrowsers.map { $0.name }
        if !browser.isEmpty && !list.contains(browser) {
            list.insert(browser, at: 0)
        }
        if list.isEmpty {
            list = ["Safari", "Google Chrome", "Firefox"]
        }
        return list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("브라우저")
                    .frame(width: 80, alignment: .leading)
                if customBrowserMode {
                    TextField("앱 이름 (예: Google Chrome)", text: $browser)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: browser) { _ in onChange() }
                    Button("목록 선택") { customBrowserMode = false }
                        .buttonStyle(.link)
                } else {
                    Picker("", selection: $browser) {
                        ForEach(browserNames, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                    .labelsHidden()
                    .onChange(of: browser) { newBrowser in
                        let newProfiles = BrowserDetector.detectProfiles(for: newBrowser)
                        if newProfiles.isEmpty {
                            profile = ""
                        } else if !newProfiles.contains(where: { $0.directory == profile }) {
                            profile = ""
                        }
                        onChange()
                    }
                    Button("직접 입력") { customBrowserMode = true }
                        .buttonStyle(.link)
                }
            }

            HStack {
                Text("프로필")
                    .frame(width: 80, alignment: .leading)
                if !profiles.isEmpty && !customProfileMode {
                    Picker("", selection: $profile) {
                        Text("지정 안 함 (기본)").tag("")
                        ForEach(profiles) { item in
                            Text(item.displayLabel).tag(item.directory)
                        }
                        if !profile.isEmpty && !profiles.contains(where: { $0.directory == profile }) {
                            Text("\(profile) (직접 지정)").tag(profile)
                        }
                    }
                    .labelsHidden()
                    .onChange(of: profile) { _ in onChange() }
                    Button("직접 입력") { customProfileMode = true }
                        .buttonStyle(.link)
                } else {
                    TextField("비워두면 기본 프로필 (예: Default, Profile 1)", text: $profile)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: profile) { _ in onChange() }
                    if !profiles.isEmpty {
                        Button("목록 선택") { customProfileMode = false }
                            .buttonStyle(.link)
                    }
                }
            }
        }
    }
}

// MARK: - 1. General Tab

struct GeneralSettingsTab: View {
    @ObservedObject var store: ConfigStore
    let installedBrowsers: [DetectedBrowser]
    @Binding var isDefaultBrowser: Bool
    let onRefreshBrowsers: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("일반 설정")
                    .font(.title2.bold())

                // Default web browser status
                GroupBox("macOS 기본 웹 브라우저 상태") {
                    HStack(spacing: 12) {
                        Image(systemName: isDefaultBrowser ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .font(.title2)
                            .foregroundColor(isDefaultBrowser ? .green : .orange)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(isDefaultBrowser ? "LinkRouter가 기본 웹 브라우저로 등록되어 있습니다." : "LinkRouter가 기본 웹 브라우저로 등록되어 있지 않습니다.")
                                .fontWeight(.medium)
                            Text("시스템 설정 > 데스크탑 및 Dock > 기본 웹 브라우저에서 LinkRouter를 선택하세요.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button("상태 확인") {
                            onRefreshBrowsers()
                        }
                        Button("시스템 설정 열기") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                    .padding(6)
                }

                // Fallback browser
                GroupBox("기본 브라우저 (일치하는 규칙이 없을 때)") {
                    VStack(alignment: .leading, spacing: 8) {
                        BrowserProfilePicker(
                            browser: $store.config.defaultBrowser,
                            profile: $store.config.defaultProfile,
                            installedBrowsers: installedBrowsers,
                            onChange: { store.save() }
                        )
                    }
                    .padding(8)
                }

                // Priority summary
                GroupBox("라우팅 우선순위") {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("1순위: 출처 앱 규칙 (\(store.config.sourceAppRules.filter(\.enabled).count)개 활성)", systemImage: "1.circle")
                        Label("2순위: URL 패턴 규칙 (\(store.config.routingRules.filter(\.enabled).count)개 활성)", systemImage: "2.circle")
                        Label("3순위: 기본 브라우저 (\(store.config.defaultBrowser))", systemImage: "3.circle")
                    }
                    .font(.callout)
                    .padding(8)
                }

                // Config file actions
                GroupBox("설정 파일 (변경 시 자동 저장 및 즉시 반영)") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(store.configURL.path)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)

                        HStack {
                            Button("Finder에서 보기") {
                                NSWorkspace.shared.activateFileViewerSelecting([store.configURL])
                            }
                            Button("JSON 파일 열기") {
                                NSWorkspace.shared.open(store.configURL)
                            }
                            Button("다시 불러오기") {
                                store.reload()
                            }
                        }
                    }
                    .padding(8)
                }
            }
            .padding(24)
        }
    }
}

// MARK: - 2. Source App Rules Tab

struct SourceAppRulesTab: View {
    @ObservedObject var store: ConfigStore
    let installedBrowsers: [DetectedBrowser]

    @State private var editingRule: SourceAppRule?
    @State private var isAdding = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("출처 앱 규칙 (1순위)")
                        .font(.title2.bold())
                    Text("링크를 클릭한 직전 활성 앱(앱 이름, 번들 경로, 번들 ID)과 일치하면 최우선으로 라우팅합니다.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button {
                    isAdding = true
                } label: {
                    Label("규칙 추가", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding([.top, .horizontal], 20)

            if store.config.sourceAppRules.isEmpty {
                emptyPlaceholder("등록된 출처 앱 규칙이 없습니다.", hint: "예: Slack이나 사내 메신저에서 클릭한 모든 링크를 업무용 Chrome으로 열기")
            } else {
                List {
                    ForEach(Array(store.config.sourceAppRules.enumerated()), id: \.element.id) { index, rule in
                        RuleRowView(
                            enabled: Binding(
                                get: { store.config.sourceAppRules[index].enabled },
                                set: {
                                    store.config.sourceAppRules[index].enabled = $0
                                    store.save()
                                }
                            ),
                            primaryText: rule.app,
                            browser: rule.browser,
                            profile: rule.profile,
                            canMoveUp: index > 0,
                            canMoveDown: index < store.config.sourceAppRules.count - 1,
                            onMoveUp: {
                                store.config.sourceAppRules.swapAt(index, index - 1)
                                store.save()
                            },
                            onMoveDown: {
                                store.config.sourceAppRules.swapAt(index, index + 1)
                                store.save()
                            },
                            onEdit: { editingRule = rule },
                            onDelete: {
                                store.config.sourceAppRules.remove(at: index)
                                store.save()
                            }
                        )
                    }
                }
                .listStyle(.inset)
            }
        }
        .sheet(isPresented: $isAdding) {
            SourceAppRuleEditorSheet(
                title: "출처 앱 규칙 추가",
                rule: SourceAppRule(app: "", browser: store.config.defaultBrowser, profile: store.config.defaultProfile),
                installedBrowsers: installedBrowsers
            ) { newRule in
                store.config.sourceAppRules.append(newRule)
                store.save()
            }
        }
        .sheet(item: $editingRule) { rule in
            SourceAppRuleEditorSheet(
                title: "출처 앱 규칙 수정",
                rule: rule,
                installedBrowsers: installedBrowsers
            ) { updated in
                if let idx = store.config.sourceAppRules.firstIndex(where: { $0.id == updated.id }) {
                    store.config.sourceAppRules[idx] = updated
                    store.save()
                }
            }
        }
    }
}

struct SourceAppRuleEditorSheet: View {
    let title: String
    @State var rule: SourceAppRule
    let installedBrowsers: [DetectedBrowser]
    let onSave: (SourceAppRule) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var installedApps: [String] = BrowserDetector.detectInstalledApps()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.headline)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("앱 키워드")
                        .frame(width: 80, alignment: .leading)
                    TextField("예: Slack, Kakao Work", text: $rule.app)
                        .textFieldStyle(.roundedBorder)
                    Menu("앱 선택") {
                        ForEach(installedApps, id: \.self) { appName in
                            Button(appName) {
                                rule.app = appName
                            }
                        }
                    }
                    .frame(width: 90)
                }
                Text("앱 이름, .app 번들 경로 일부, 또는 번들 ID를 입력할 수 있습니다 (대소문자 구분 없음).")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.leading, 88)

                Divider()

                BrowserProfilePicker(
                    browser: $rule.browser,
                    profile: $rule.profile,
                    installedBrowsers: installedBrowsers
                )
            }

            HStack {
                Spacer()
                Button("취소") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("저장") {
                    onSave(rule)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(rule.app.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 500)
    }
}

// MARK: - 3. URL Rules Tab

struct URLRulesTab: View {
    @ObservedObject var store: ConfigStore
    let installedBrowsers: [DetectedBrowser]

    @State private var editingRule: URLRoutingRule?
    @State private var isAdding = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("URL 패턴 규칙 (2순위)")
                        .font(.title2.bold())
                    Text("위에서부터 순서대로 매칭됩니다. 도메인(example.com), 와일드카드(*.corp.com), 경로(github.com/my-org)를 지원합니다.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button {
                    isAdding = true
                } label: {
                    Label("규칙 추가", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding([.top, .horizontal], 20)

            if store.config.routingRules.isEmpty {
                emptyPlaceholder("등록된 URL 규칙이 없습니다.", hint: "예: *.corp.example.com -> 업무용 Chrome 프로필")
            } else {
                List {
                    ForEach(Array(store.config.routingRules.enumerated()), id: \.element.id) { index, rule in
                        RuleRowView(
                            enabled: Binding(
                                get: { store.config.routingRules[index].enabled },
                                set: {
                                    store.config.routingRules[index].enabled = $0
                                    store.save()
                                }
                            ),
                            primaryText: rule.pattern,
                            browser: rule.browser,
                            profile: rule.profile,
                            canMoveUp: index > 0,
                            canMoveDown: index < store.config.routingRules.count - 1,
                            onMoveUp: {
                                store.config.routingRules.swapAt(index, index - 1)
                                store.save()
                            },
                            onMoveDown: {
                                store.config.routingRules.swapAt(index, index + 1)
                                store.save()
                            },
                            onEdit: { editingRule = rule },
                            onDelete: {
                                store.config.routingRules.remove(at: index)
                                store.save()
                            }
                        )
                    }
                }
                .listStyle(.inset)
            }
        }
        .sheet(isPresented: $isAdding) {
            URLRuleEditorSheet(
                title: "URL 규칙 추가",
                rule: URLRoutingRule(pattern: "", browser: store.config.defaultBrowser, profile: store.config.defaultProfile),
                installedBrowsers: installedBrowsers
            ) { newRule in
                store.config.routingRules.append(newRule)
                store.save()
            }
        }
        .sheet(item: $editingRule) { rule in
            URLRuleEditorSheet(
                title: "URL 규칙 수정",
                rule: rule,
                installedBrowsers: installedBrowsers
            ) { updated in
                if let idx = store.config.routingRules.firstIndex(where: { $0.id == updated.id }) {
                    store.config.routingRules[idx] = updated
                    store.save()
                }
            }
        }
    }
}

struct URLRuleEditorSheet: View {
    let title: String
    @State var rule: URLRoutingRule
    let installedBrowsers: [DetectedBrowser]
    let onSave: (URLRoutingRule) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.headline)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("URL 패턴")
                        .frame(width: 80, alignment: .leading)
                    TextField("예: company.atlassian.net, *.corp.com, github.com/my-org", text: $rule.pattern)
                        .textFieldStyle(.roundedBorder)
                }
                Text("도메인만 적으면 하위 도메인까지 포함되며, '/'가 포함되면 전체 URL 부분 일치로 동작합니다.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.leading, 88)

                Divider()

                BrowserProfilePicker(
                    browser: $rule.browser,
                    profile: $rule.profile,
                    installedBrowsers: installedBrowsers
                )
            }

            HStack {
                Spacer()
                Button("취소") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("저장") {
                    onSave(rule)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(rule.pattern.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 500)
    }
}

// MARK: - 4. Local File Rules Tab

struct LocalFileRulesTab: View {
    @ObservedObject var store: ConfigStore
    let installedBrowsers: [DetectedBrowser]

    @State private var editingRule: LocalFileRule?
    @State private var isAdding = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("로컬 HTML 파일 규칙")
                        .font(.title2.bold())
                    Text("VPN SAML 로그인 등에서 임시 .html 파일을 열 때 파일 경로나 내용(상위 32KB)의 키워드로 매칭합니다.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button {
                    isAdding = true
                } label: {
                    Label("규칙 추가", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding([.top, .horizontal], 20)

            if store.config.localFileRules.isEmpty {
                emptyPlaceholder("등록된 로컬 파일 규칙이 없습니다.", hint: "예: GlobalProtect, SAMLRequest")
            } else {
                List {
                    ForEach(Array(store.config.localFileRules.enumerated()), id: \.element.id) { index, rule in
                        RuleRowView(
                            enabled: Binding(
                                get: { store.config.localFileRules[index].enabled },
                                set: {
                                    store.config.localFileRules[index].enabled = $0
                                    store.save()
                                }
                            ),
                            primaryText: rule.keyword,
                            browser: rule.browser,
                            profile: rule.profile,
                            canMoveUp: index > 0,
                            canMoveDown: index < store.config.localFileRules.count - 1,
                            onMoveUp: {
                                store.config.localFileRules.swapAt(index, index - 1)
                                store.save()
                            },
                            onMoveDown: {
                                store.config.localFileRules.swapAt(index, index + 1)
                                store.save()
                            },
                            onEdit: { editingRule = rule },
                            onDelete: {
                                store.config.localFileRules.remove(at: index)
                                store.save()
                            }
                        )
                    }
                }
                .listStyle(.inset)
            }
        }
        .sheet(isPresented: $isAdding) {
            LocalFileRuleEditorSheet(
                title: "로컬 파일 규칙 추가",
                rule: LocalFileRule(keyword: "", browser: store.config.defaultBrowser, profile: store.config.defaultProfile),
                installedBrowsers: installedBrowsers
            ) { newRule in
                store.config.localFileRules.append(newRule)
                store.save()
            }
        }
        .sheet(item: $editingRule) { rule in
            LocalFileRuleEditorSheet(
                title: "로컬 파일 규칙 수정",
                rule: rule,
                installedBrowsers: installedBrowsers
            ) { updated in
                if let idx = store.config.localFileRules.firstIndex(where: { $0.id == updated.id }) {
                    store.config.localFileRules[idx] = updated
                    store.save()
                }
            }
        }
    }
}

struct LocalFileRuleEditorSheet: View {
    let title: String
    @State var rule: LocalFileRule
    let installedBrowsers: [DetectedBrowser]
    let onSave: (LocalFileRule) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.headline)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("키워드")
                        .frame(width: 80, alignment: .leading)
                    TextField("예: GlobalProtect, SAMLRequest", text: $rule.keyword)
                        .textFieldStyle(.roundedBorder)
                }

                Divider()

                BrowserProfilePicker(
                    browser: $rule.browser,
                    profile: $rule.profile,
                    installedBrowsers: installedBrowsers
                )
            }

            HStack {
                Spacer()
                Button("취소") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("저장") {
                    onSave(rule)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(rule.keyword.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 500)
    }
}

// MARK: - 5. Rule Tester Tab

struct RuleTesterTab: View {
    @ObservedObject var store: ConfigStore
    @State private var testURL: String = "https://example.com"
    @State private var testSourceApp: String = ""

    private var decision: RouteDecision {
        RouterEngine.routeURL(
            testURL.trimmingCharacters(in: .whitespaces),
            config: store.config,
            sourceAppOverride: testSourceApp.trimmingCharacters(in: .whitespaces)
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("규칙 테스트")
                    .font(.title2.bold())
                Text("입력한 URL과 출처 앱이 현재 규칙으로 어느 브라우저에 열릴지 미리 확인할 수 있습니다.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            GroupBox("테스트 입력") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("URL")
                            .frame(width: 80, alignment: .leading)
                        TextField("https://...", text: $testURL)
                            .textFieldStyle(.roundedBorder)
                    }
                    HStack {
                        Text("출처 앱")
                            .frame(width: 80, alignment: .leading)
                        TextField("(선택) 예: Slack", text: $testSourceApp)
                            .textFieldStyle(.roundedBorder)
                    }
                }
                .padding(8)
            }

            GroupBox("라우팅 결과") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("적용 규칙:").foregroundColor(.secondary)
                        Text(decision.reason).fontWeight(.medium)
                    }
                    HStack {
                        Text("브라우저:").foregroundColor(.secondary)
                        Text(decision.browser).fontWeight(.semibold)
                        if !decision.profile.isEmpty {
                            Text("(\(decision.profile))")
                                .foregroundColor(.secondary)
                        }
                    }
                    HStack {
                        Spacer()
                        Button("이 브라우저로 실제로 열기") {
                            let trimmed = testURL.trimmingCharacters(in: .whitespaces)
                            guard !trimmed.isEmpty else { return }
                            RouterEngine.openTarget(trimmed, browser: decision.browser, profile: decision.profile)
                        }
                        .disabled(testURL.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .padding(8)
            }

            Spacer()
        }
        .padding(24)
    }
}

// MARK: - Shared Row & Empty State

struct RuleRowView: View {
    @Binding var enabled: Bool
    let primaryText: String
    let browser: String
    let profile: String
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Toggle("", isOn: $enabled)
                .labelsHidden()
                .toggleStyle(.checkbox)

            VStack(alignment: .leading, spacing: 2) {
                Text(primaryText)
                    .font(.system(.body, design: .monospaced))
                    .foregroundColor(enabled ? .primary : .secondary)
                    .strikethrough(!enabled)
                HStack(spacing: 6) {
                    Image(systemName: "arrow.right")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    Text(browser)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    if !profile.isEmpty {
                        Text("· \(profile)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }

            Spacer()

            HStack(spacing: 4) {
                Button(action: onMoveUp) {
                    Image(systemName: "chevron.up")
                }
                .buttonStyle(.borderless)
                .disabled(!canMoveUp)
                .help("위로 이동")

                Button(action: onMoveDown) {
                    Image(systemName: "chevron.down")
                }
                .buttonStyle(.borderless)
                .disabled(!canMoveDown)
                .help("아래로 이동")

                Button("수정", action: onEdit)
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help("삭제")
            }
        }
        .padding(.vertical, 4)
    }
}

private func emptyPlaceholder(_ title: String, hint: String) -> some View {
    VStack(spacing: 8) {
        Spacer()
        Text(title)
            .font(.headline)
            .foregroundColor(.secondary)
        Text(hint)
            .font(.caption)
            .foregroundColor(.secondary)
        Spacer()
    }
    .frame(maxWidth: .infinity)
}
