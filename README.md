# LinkRouter

외부 앱(Slack, 메신저, 터미널, VPN 등)에서 링크를 클릭할 때 **출처 앱**이나 **URL 패턴**에 따라 **Google Chrome의 특정 프로필** 또는 **다른 브라우저(Firefox, Safari, Whale 등)**로 자동 라우팅해 주는 macOS 전용 경량 `.app` 번들입니다.

## 주요 기능

- **출처 앱 기반 라우팅 (`sourceAppRules`)**: `lsappinfo`로 링크를 클릭한 직전 활성 앱을 판별합니다. Google Drive/Docs처럼 난수 URL을 쓰는 링크도 사내 메신저에서 클릭하면 업무용 브라우저로, 개인 앱에서 클릭하면 개인 브라우저로 분리할 수 있습니다. (별도 손쉬운 사용/자동화 권한 불필요)
- **URL 패턴 라우팅 (`routingRules`)**: 정확한 도메인, 서브도메인 와일드카드(`*.corp.example.com`), 경로 포함 패턴(`github.com/my-org`)을 지원합니다.
- **Chrome 프로필 지정**: `open -na 'Google Chrome' --args --profile-directory=...`로 이미 실행 중인 Chrome과 무관하게 지정 프로필로 엽니다.
- **로컬 HTML / VPN SAML 지원 (`localFileRules`)**: GlobalProtect 같은 VPN 클라이언트가 SAML 로그인 시 임시 `.html` 파일을 여는 경우에도 경로 및 내용을 검사해 지정 브라우저로 라우팅합니다.
- **개인 설정 분리**: 개인/사내 도메인 규칙은 `.gitignore`에 등록된 `config.local.applescript`에서 관리해 안전하게 Git으로 관리할 수 있습니다.

## 디렉토리 구조

```text
link-router/
├── README.md
├── config.example.applescript   # 공개용 예시 설정
├── config.local.applescript     # 개인/사내 실제 설정 (.gitignore 대상)
├── src/
│   └── router.applescript       # 핵심 라우팅 엔진
└── scripts/
    └── build.sh                 # 설정 결합 -> 컴파일 -> Info.plist 수정 -> /Applications 배포 -> lsregister
```

## 빠른 시작

### 1. 개인 설정 파일 생성

```bash
cp config.example.applescript config.local.applescript
```

`config.local.applescript`를 열어 본인 환경에 맞게 브라우저와 규칙을 수정합니다.

### 2. 빌드 및 `/Applications` 배포

```bash
./scripts/build.sh
```

- `config.local.applescript`가 존재하면 자동으로 해당 설정을 사용해 빌드합니다. (없으면 `config.example.applescript` 사용)
- `/Applications`에 배포하지 않고 `dist/LinkRouter.app` 빌드만 확인하려면 `--build-only` 옵션을 사용하세요.

### 3. 기본 웹 브라우저로 등록

1. macOS **시스템 설정**을 엽니다. (이미 열려 있었다면 `⌘Q`로 종료 후 다시 열어주세요.)
2. **데스크탑 및 Dock** > **기본 웹 브라우저**에서 **LinkRouter**를 선택합니다.

## 규칙 설정 가이드 (`config.local.applescript`)

```applescript
-- 1. 일치하는 규칙이 없을 때 사용할 기본 브라우저
property defaultBrowser : "Safari"
property defaultProfile : ""

-- 2. 출처 앱 라우팅 규칙 (해당 앱에서 연 모든 링크에 최우선 적용)
property sourceAppRules : { ¬
	{app:"Slack", browser:"Google Chrome", profile:"Profile 1"} ¬
}

-- 3. URL 라우팅 규칙 목록 (위에서부터 우선 적용)
property routingRules : { ¬
	{pattern:"company.atlassian.net", browser:"Google Chrome", profile:"Profile 1"}, ¬
	{pattern:"*.corp.example.com", browser:"Google Chrome", profile:"Profile 1"}, ¬
	{pattern:"github.com/my-org", browser:"Google Chrome", profile:"Profile 1"}, ¬
	{pattern:"naver.com", browser:"Whale", profile:""} ¬
}

-- 4. 로컬 임시 HTML 파일 규칙 (VPN SAML 로그인 등)
property localFileRules : { ¬
	{keyword:"GlobalProtect", browser:"Google Chrome", profile:"Profile 1"}, ¬
	{keyword:"PaloAltoNetworks", browser:"Google Chrome", profile:"Profile 1"}, ¬
	{keyword:"SAMLRequest", browser:"Google Chrome", profile:"Profile 1"} ¬
}
```

- **우선순위**: `sourceAppRules` → `routingRules` → `defaultBrowser`
- **`app`**: 앱 표시 이름, `.app` 번들 경로 일부, 또는 번들 ID (대소문자 구분 없음)
- **`pattern`**: 매칭할 도메인 또는 경로 패턴 (대소문자 구분 없음)
  - 도메인 (`"company.atlassian.net"`): 호스트가 일치하거나 하위 도메인일 때 매칭
  - 와일드카드 (`"*.corp.example.com"`): 모든 서브도메인 및 루트 도메인 매칭
  - 경로 포함 (`"github.com/my-org"`): URL 전체에서 부분 문자열 매칭
- **`browser`**: `/Applications`에 설치된 브라우저 앱 이름 (`"Firefox"`, `"Google Chrome"`, `"Safari"`, `"Whale"`, `"Brave Browser"`, `"Arc"` 등)
- **`profile`**: Chromium 계열 브라우저의 프로필 폴더명 (`"Default"`, `"Profile 1"` 등). Firefox/Safari 등 프로필 인자가 필요 없는 브라우저는 `""`로 비워둡니다.
- AppleScript에서 여러 줄로 배열을 작성할 때는 줄 끝에 `¬` (`Option + Return`) 연속 문자를 유지해야 합니다.

### Chrome 프로필 폴더명 확인 방법

1. Chrome에서 해당 프로필 창을 열고 주소창에 `chrome://version`을 입력합니다.
2. **프로필 경로(Profile Path)** 항목의 마지막 폴더명(예: `Default`, `Profile 1`, `Profile 2`)을 확인합니다.

또는 터미널에서 전체 프로필 목록을 한 번에 확인할 수 있습니다.

```bash
python3 -c '
import json, os
p = os.path.expanduser("~/Library/Application Support/Google/Chrome/Local State")
data = json.load(open(p))
for k, v in data.get("profile", {}).get("info_cache", {}).items():
    print(f"{k:12s} -> {v.get(\"name\")} ({v.get(\"user_name\", \"\")})")
'
```

## 테스트 방법

```bash
open -a /Applications/LinkRouter.app "https://company.atlassian.net"
open -a /Applications/LinkRouter.app "https://github.com"
```

## 문제 해결

- **기본 웹 브라우저 목록에 LinkRouter가 보이지 않는 경우**:
  `./scripts/build.sh`를 다시 실행해 `lsregister -f /Applications/LinkRouter.app`이 수행되었는지 확인한 뒤, 시스템 설정 앱을 완전히 종료(`⌘Q`)했다가 다시 열어보세요.
- **규칙을 수정했는데 반영되지 않는 경우**:
  `config.local.applescript` 저장 후 반드시 `./scripts/build.sh`로 재빌드 및 재배포해야 합니다.
