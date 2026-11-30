# LinkRouter

외부 앱(Slack, 메신저, 터미널, VPN 등)에서 링크를 클릭할 때 **출처 앱**이나 **URL 패턴**에 따라 **Google Chrome의 특정 프로필** 또는 **다른 브라우저(Firefox, Safari, Whale 등)**로 자동 라우팅해 주는 macOS 전용 경량 네이티브 `.app` 번들입니다.

## 주요 기능

- **네이티브 설정 UI**: `LinkRouter.app`을 직접 실행하면 macOS 설정 창이 열리며, **재빌드 없이** 모든 규칙을 추가·수정·삭제·순서 변경하고 즉시 반영할 수 있습니다.
- **브라우저 및 Chromium 프로필 자동 감지**: 설치된 브라우저 목록과 Chrome / Edge / Brave / Whale / Vivaldi / Arc 등의 프로필 이름(`Default`, `Profile 1` 등)을 자동으로 불러와 드롭다운으로 선택할 수 있습니다.
- **출처 앱 기반 라우팅 (`sourceAppRules`)**: `lsappinfo`로 링크를 클릭한 직전 활성 앱을 판별합니다. Google Drive/Docs처럼 난수 URL을 쓰는 링크도 사내 메신저에서 클릭하면 업무용 브라우저로, 개인 앱에서 클릭하면 개인 브라우저로 분리할 수 있습니다. (별도 손쉬운 사용/자동화 권한 불필요)
- **URL 패턴 라우팅 (`routingRules`)**: 정확한 도메인, 서브도메인 와일드카드(`*.corp.example.com`), 경로 포함 패턴(`github.com/my-org`)을 지원합니다.
- **로컬 HTML / VPN SAML 지원 (`localFileRules`)**: GlobalProtect 같은 VPN 클라이언트가 SAML 로그인 시 임시 `.html` 파일을 여는 경우에도 경로 및 내용을 검사해 지정 브라우저로 라우팅합니다.
- **규칙 테스트**: 설정 창 내 **규칙 테스트** 탭에서 URL과 출처 앱을 입력해 어느 브라우저로 열릴지 미리 검증할 수 있습니다.

## 디렉토리 구조

```text
link-router/
├── README.md
├── config.example.json          # 공개용 예시 설정
├── src/
│   ├── Models.swift             # 설정 모델 및 JSON 저장소
│   ├── BrowserDetector.swift    # 설치된 브라우저 및 Chromium 프로필 자동 감지
│   ├── RouterEngine.swift       # 출처 앱 / URL / 로컬 파일 라우팅 엔진
│   ├── SettingsView.swift       # SwiftUI 네이티브 설정 창 UI
│   └── main.swift               # AppKit 진입점 및 URL/파일 이벤트 핸들러
└── scripts/
    └── build.sh                 # swiftc 컴파일 -> .app 번들 조립 -> /Applications 배포 -> lsregister
```

## 빠른 시작

### 1. 빌드 및 `/Applications` 배포

```bash
./scripts/build.sh
```

- Xcode 프로젝트 없이 macOS 기본 `swiftc`만으로 경량 네이티브 앱(`dist/LinkRouter.app`)을 빌드하고 `/Applications/LinkRouter.app`에 배포합니다.
- 최초 실행 시 설정 파일(`~/Library/Application Support/LinkRouter/config.json`)이 없으면 자동 생성되며, 기존 `config.local.applescript`가 있는 경우 자동으로 마이그레이션됩니다.
- 배포 없이 빌드만 확인하려면 `./scripts/build.sh --build-only`를 사용하세요.

### 2. 기본 웹 브라우저로 등록

1. macOS **시스템 설정**을 엽니다. (또는 LinkRouter 설정 창 > **일반** > **시스템 설정 열기** 버튼 클릭)
2. **데스크탑 및 Dock** > **기본 웹 브라우저**에서 **LinkRouter**를 선택합니다.

### 3. 설정 UI에서 규칙 편집

`/Applications/LinkRouter.app`을 직접 실행하면 네이티브 설정 창이 열립니다.

- **일반**: 기본 브라우저 등록 상태 확인, 기본 브라우저/프로필 설정, `config.json` 위치 열기
- **출처 앱 규칙 (1순위)**: 특정 앱에서 클릭한 링크를 지정 브라우저/프로필로 라우팅
- **URL 규칙 (2순위)**: 도메인, `*.서브도메인`, `도메인/경로` 패턴 매칭 (위에서부터 우선 적용)
- **로컬 HTML 규칙**: 임시 `.html` 파일 경로/내용 키워드 매칭
- **규칙 테스트**: URL 및 출처 앱을 입력해 매칭 결과 미리 확인

설정 창에서 변경한 내용은 `~/Library/Application Support/LinkRouter/config.json`에 즉시 저장되며, **재빌드 없이 다음 링크 클릭부터 바로 적용**됩니다.

## JSON 설정 구조 (`~/Library/Application Support/LinkRouter/config.json`)

UI 대신 JSON 파일을 직접 편집할 수도 있습니다. (`config.example.json` 참고)

```json
{
  "defaultBrowser": "Safari",
  "defaultProfile": "",
  "sourceAppRules": [
    {
      "app": "Slack",
      "browser": "Google Chrome",
      "profile": "Profile 1",
      "enabled": true
    }
  ],
  "routingRules": [
    {
      "pattern": "company.atlassian.net",
      "browser": "Google Chrome",
      "profile": "Profile 1",
      "enabled": true
    },
    {
      "pattern": "*.corp.example.com",
      "browser": "Google Chrome",
      "profile": "Profile 1",
      "enabled": true
    },
    {
      "pattern": "github.com/my-org",
      "browser": "Google Chrome",
      "profile": "Profile 1",
      "enabled": true
    }
  ],
  "localFileRules": [
    {
      "keyword": "GlobalProtect",
      "browser": "Google Chrome",
      "profile": "Profile 1",
      "enabled": true
    }
  ]
}
```

- **우선순위**: `sourceAppRules` → `routingRules` → `defaultBrowser`
- **`app`**: 앱 표시 이름, `.app` 번들 경로 일부, 또는 번들 ID (대소문자 구분 없음)
- **`pattern`**: 매칭할 도메인 또는 경로 패턴 (대소문자 구분 없음)
  - 도메인 (`"company.atlassian.net"`): 호스트가 일치하거나 하위 도메인일 때 매칭
  - 와일드카드 (`"*.corp.example.com"`): 모든 서브도메인 및 루트 도메인 매칭
  - 경로 포함 (`"github.com/my-org"`): URL 전체에서 부분 문자열 매칭
- **`browser`**: `/Applications`에 설치된 브라우저 앱 이름 (`"Firefox"`, `"Google Chrome"`, `"Safari"`, `"Whale"`, `"Brave Browser"`, `"Arc"` 등)
- **`profile`**: Chromium 계열 브라우저의 프로필 폴더명 (`"Default"`, `"Profile 1"` 등). 프로필 인자가 필요 없는 브라우저는 `""`로 비워둡니다.

## 테스트 방법

```bash
# 설정 창 열기
open /Applications/LinkRouter.app

# URL 라우팅 테스트
open -a /Applications/LinkRouter.app "https://company.atlassian.net"
open -a /Applications/LinkRouter.app "https://github.com"
```

## 문제 해결

- **기본 웹 브라우저 목록에 LinkRouter가 보이지 않는 경우**:
  `./scripts/build.sh`를 다시 실행해 `lsregister -f /Applications/LinkRouter.app`이 수행되었는지 확인한 뒤, 시스템 설정 앱을 완전히 종료(`⌘Q`)했다가 다시 열어보세요.
- **기존 `config.local.applescript`를 다시 가져오고 싶은 경우**:
  `./scripts/build.sh --migrate`를 실행하면 `config.local.applescript` 내용으로 `config.json`을 다시 생성합니다.
