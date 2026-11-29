(*
  LinkRouter 설정 예시 파일
  이 파일을 config.local.applescript로 복사한 뒤 본인 환경에 맞게 수정하세요.
    cp config.example.applescript config.local.applescript
  (config.local.applescript는 .gitignore에 등록되어 Git에 커밋되지 않습니다.)
*)

-- ============================================================================
-- 1. 기본 브라우저 설정 (일치하는 규칙이 없을 때 사용)
-- ============================================================================
property defaultBrowser : "Safari"
property defaultProfile : ""

-- ============================================================================
-- 2. 출처 앱 라우팅 규칙 (해당 앱에서 연 모든 링크에 최우선 적용)
--    - app: 앱 이름, .app 번들 경로 일부, 또는 번들 ID (대소문자 구분 없음)
--    - 예: 사내 메신저에서 여는 Google Drive/Docs 링크를 모두 업무용 Chrome으로 열기
-- ============================================================================
property sourceAppRules : { ¬
	{app:"Slack", browser:"Google Chrome", profile:"Profile 1"} ¬
}

-- ============================================================================
-- 3. URL 라우팅 규칙 목록 (위에서부터 우선 적용)
--    - 정확한 도메인: "company.atlassian.net" (해당 도메인 및 하위 도메인 매칭)
--    - 와일드카드:    "*.corp.example.com" (모든 서브도메인 및 루트 도메인 매칭)
--    - 경로 포함:     "github.com/my-org" (URL 전체에서 부분 문자열 매칭)
-- ============================================================================
property routingRules : { ¬
	{pattern:"company.atlassian.net", browser:"Google Chrome", profile:"Profile 1"}, ¬
	{pattern:"*.corp.example.com", browser:"Google Chrome", profile:"Profile 1"}, ¬
	{pattern:"github.com/my-org", browser:"Google Chrome", profile:"Profile 1"}, ¬
	{pattern:"naver.com", browser:"Whale", profile:""} ¬
}

-- ============================================================================
-- 4. 로컬 임시 HTML 파일 규칙 (VPN SAML 로그인 등)
--    - 로컬 .html 파일 경로 또는 내용(상위 32KB)에 키워드가 포함되면 매칭
-- ============================================================================
property localFileRules : { ¬
	{keyword:"GlobalProtect", browser:"Google Chrome", profile:"Profile 1"}, ¬
	{keyword:"PaloAltoNetworks", browser:"Google Chrome", profile:"Profile 1"}, ¬
	{keyword:"SAMLRequest", browser:"Google Chrome", profile:"Profile 1"} ¬
}
