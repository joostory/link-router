(*
  LinkRouter - macOS 경량 URL 라우터 (핵심 라우팅 엔진)

  이 파일은 빌드 시 config.local.applescript (없으면 config.example.applescript)와
  결합되어 컴파일됩니다. 개인/업무용 규칙은 config.local.applescript에서 관리하세요.

  [라우팅 우선순위]
  1. 출처 앱 규칙 (sourceAppRules): 링크를 클릭한 직전 활성 앱 기준 (앱 이름, 번들 경로, 번들 ID)
  2. URL 도메인 규칙 (routingRules): 호스트/와일드카드/경로 매칭
  3. 기본 브라우저 (defaultBrowser / defaultProfile)
*)

-- ============================================================================
-- 1. URL 라우팅 핸들러 (http://, https://, file://)
-- ============================================================================
on open location theURL
	set urlText to theURL as text
	if urlText starts with "file://" then
		set filePath to text 8 thru -1 of urlText
		my routeLocalFile(filePath, urlText)
		return
	end if

	set targetBrowser to defaultBrowser
	set targetProfile to defaultProfile
	set matched to false

	-- 1) 출처 앱 기준 매칭
	set sourceAppInfo to my getSourceAppInfo()
	if sourceAppInfo is not "" then
		repeat with sRule in sourceAppRules
			set appKeyword to app of sRule
			if appKeyword is not "" and sourceAppInfo contains appKeyword then
				set targetBrowser to browser of sRule
				set targetProfile to profile of sRule
				set matched to true
				exit repeat
			end if
		end repeat
	end if

	-- 2) URL 도메인/패턴 기준 매칭
	if not matched then
		set urlHost to my extractHost(urlText)
		repeat with aRule in routingRules
			set rulePattern to pattern of aRule
			if my matchesRule(urlText, urlHost, rulePattern) then
				set targetBrowser to browser of aRule
				set targetProfile to profile of aRule
				exit repeat
			end if
		end repeat
	end if

	my openURLWithBrowser(urlText, targetBrowser, targetProfile)
end open location

-- ============================================================================
-- 2. 로컬 파일 핸들러 (VPN SAML 임시 HTML 파일 등)
-- ============================================================================
on open theFiles
	repeat with aFile in theFiles
		set filePath to POSIX path of aFile
		my routeLocalFile(filePath, filePath)
	end repeat
end open

on routeLocalFile(filePath, openTarget)
	set targetBrowser to defaultBrowser
	set targetProfile to defaultProfile

	set fileContent to ""
	try
		set fileContent to do shell script "head -c 32768 " & quoted form of filePath
	end try

	set matched to false
	repeat with aRule in routingRules
		set rulePattern to pattern of aRule
		if my matchesLocalFile(filePath, fileContent, rulePattern) then
			set targetBrowser to browser of aRule
			set targetProfile to profile of aRule
			set matched to true
			exit repeat
		end if
	end repeat

	if not matched then
		repeat with fRule in localFileRules
			set kw to keyword of fRule
			if kw is not "" and ((filePath contains kw) or (fileContent contains kw)) then
				set targetBrowser to browser of fRule
				set targetProfile to profile of fRule
				exit repeat
			end if
		end repeat
	end if

	my openURLWithBrowser(openTarget, targetBrowser, targetProfile)
end routeLocalFile

-- ============================================================================
-- 3. 출처 앱 조회 및 패턴 매칭 헬퍼
-- ============================================================================
on getSourceAppInfo()
	try
		set cmd to "asn=$(lsappinfo visibleProcessList | grep -oE 'ASN:0x[0-9a-fA-F]+-0x[0-9a-fA-F]+-\"[^\"]+\"' | grep -vE '\"(LinkRouter|applet)\"' | head -n 1 | cut -d'\"' -f1 | sed 's/-$//'); [ -n \"$asn\" ] && lsappinfo info -only name -only bundleID -only bundlepath \"$asn\""
		return do shell script cmd
	on error
		return ""
	end try
end getSourceAppInfo

on extractHost(theURL)
	set urlText to theURL as text
	set prevTIDs to AppleScript's text item delimiters
	try
		if urlText contains "://" then
			set AppleScript's text item delimiters to "://"
			set urlText to text item 2 of urlText
		end if

		repeat with delim in {"/", "?", "#", ":"}
			if urlText contains (delim as text) then
				set AppleScript's text item delimiters to (delim as text)
				set urlText to text item 1 of urlText
			end if
		end repeat
	end try
	set AppleScript's text item delimiters to prevTIDs
	return urlText
end extractHost

on matchesRule(theURL, urlHost, rulePattern)
	if rulePattern is "" then return false

	if rulePattern starts with "*." then
		set suffix to text 2 thru -1 of rulePattern
		set rootDomain to text 3 thru -1 of rulePattern
		return (urlHost ends with suffix) or (urlHost is rootDomain)
	else if rulePattern contains "/" then
		return (theURL contains rulePattern)
	else
		return (urlHost is rulePattern) or (urlHost ends with ("." & rulePattern))
	end if
end matchesRule

on matchesLocalFile(filePath, fileContent, rulePattern)
	if rulePattern is "" then return false

	set token to rulePattern
	if token starts with "*." then
		set token to text 2 thru -1 of token
	end if

	return (filePath contains token) or (fileContent contains token)
end matchesLocalFile

-- ============================================================================
-- 4. 브라우저 실행 헬퍼
-- ============================================================================
on openURLWithBrowser(theTarget, browserApp, profileDir)
	if profileDir is not "" then
		set cmd to "open -na " & quoted form of browserApp & " --args --profile-directory=" & quoted form of profileDir & " " & quoted form of theTarget
	else
		set cmd to "open -a " & quoted form of browserApp & " " & quoted form of theTarget
	end if

	do shell script cmd
end openURLWithBrowser

-- ============================================================================
-- 5. 앱 직접 실행 시 안내
-- ============================================================================
on run
	display dialog "LinkRouter는 macOS URL 라우터입니다." & return & return & ¬
		"시스템 설정 > 데스크탑 및 Dock > 기본 웹 브라우저에서 LinkRouter를 선택해 사용하세요." & return & ¬
		"규칙을 변경하려면 config.local.applescript를 수정한 뒤 scripts/build.sh를 실행하세요." ¬
		buttons {"확인"} default button "확인" with title "LinkRouter"
end run
