#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

APP_NAME="LinkRouter"
BUNDLE_ID="com.linkrouter.app"
APP_VERSION="2.0.0"
APP_BUILD="2"
MIN_MACOS="13.0"

SRC_DIR="${ROOT_DIR}/src"
DIST_DIR="${ROOT_DIR}/dist"
DIST_APP="${DIST_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${DIST_APP}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"
INFO_PLIST="${CONTENTS_DIR}/Info.plist"
INSTALL_APP="/Applications/${APP_NAME}.app"

EXAMPLE_CONFIG="${ROOT_DIR}/config.example.json"
APP_ICON_SRC="${ROOT_DIR}/assets/AppIcon.png"
LEGACY_LOCAL_CONFIG="${ROOT_DIR}/config.local.applescript"
USER_CONFIG_DIR="${HOME}/Library/Application Support/${APP_NAME}"
USER_CONFIG_FILE="${USER_CONFIG_DIR}/config.json"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

BUILD_ONLY=false
MIGRATE_FORCE=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --build-only)
      BUILD_ONLY=true
      shift
      ;;
    --migrate)
      MIGRATE_FORCE=true
      shift
      ;;
    -h|--help)
      echo "Usage: $0 [--build-only] [--migrate]"
      echo "  --build-only   dist/${APP_NAME}.app 빌드까지만 수행하고 /Applications 배포를 건너뜁니다."
      echo "  --migrate      config.local.applescript 내용을 ${USER_CONFIG_FILE}로 다시 마이그레이션합니다."
      exit 0
      ;;
    *)
      echo "알 수 없는 옵션입니다: $1" >&2
      exit 1
      ;;
  esac
done

ARCH="$(uname -m)"
SWIFT_FILES=("${SRC_DIR}"/*.swift)
if [[ ${#SWIFT_FILES[@]} -eq 0 ]]; then
  echo "오류: ${SRC_DIR}에 Swift 소스 파일이 없습니다." >&2
  exit 1
fi

echo "[1/4] Swift 네이티브 앱 컴파일 중 (${ARCH}, macOS ${MIN_MACOS}+) -> ${DIST_APP}"
mkdir -p "${DIST_DIR}"
rm -rf "${DIST_APP}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

swiftc \
  -O \
  -target "${ARCH}-apple-macos${MIN_MACOS}" \
  -framework AppKit \
  -framework SwiftUI \
  -o "${MACOS_DIR}/${APP_NAME}" \
  "${SWIFT_FILES[@]}"

if [[ -f "${EXAMPLE_CONFIG}" ]]; then
  cp "${EXAMPLE_CONFIG}" "${RESOURCES_DIR}/config.example.json"
fi

if [[ -f "${APP_ICON_SRC}" ]]; then
  ICONSET_DIR="$(mktemp -d -t linkrouter_icon.XXXXXX)/AppIcon.iconset"
  mkdir -p "${ICONSET_DIR}"
  sips -z 16 16     "${APP_ICON_SRC}" --out "${ICONSET_DIR}/icon_16x16.png" >/dev/null
  sips -z 32 32     "${APP_ICON_SRC}" --out "${ICONSET_DIR}/icon_16x16@2x.png" >/dev/null
  sips -z 32 32     "${APP_ICON_SRC}" --out "${ICONSET_DIR}/icon_32x32.png" >/dev/null
  sips -z 64 64     "${APP_ICON_SRC}" --out "${ICONSET_DIR}/icon_32x32@2x.png" >/dev/null
  sips -z 128 128   "${APP_ICON_SRC}" --out "${ICONSET_DIR}/icon_128x128.png" >/dev/null
  sips -z 256 256   "${APP_ICON_SRC}" --out "${ICONSET_DIR}/icon_128x128@2x.png" >/dev/null
  sips -z 256 256   "${APP_ICON_SRC}" --out "${ICONSET_DIR}/icon_256x256.png" >/dev/null
  sips -z 512 512   "${APP_ICON_SRC}" --out "${ICONSET_DIR}/icon_256x256@2x.png" >/dev/null
  sips -z 512 512   "${APP_ICON_SRC}" --out "${ICONSET_DIR}/icon_512x512.png" >/dev/null
  cp "${APP_ICON_SRC}" "${ICONSET_DIR}/icon_512x512@2x.png"
  iconutil -c icns "${ICONSET_DIR}" -o "${RESOURCES_DIR}/AppIcon.icns"
  rm -rf "$(dirname "${ICONSET_DIR}")"
fi

echo "[2/4] Info.plist 생성 및 브라우저 권한(http/https, HTML) 등록 중"
cat > "${INFO_PLIST}" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>ko</string>
	<key>CFBundleDisplayName</key>
	<string>${APP_NAME}</string>
	<key>CFBundleExecutable</key>
	<string>${APP_NAME}</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleIdentifier</key>
	<string>${BUNDLE_ID}</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>${APP_NAME}</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>${APP_VERSION}</string>
	<key>CFBundleVersion</key>
	<string>${APP_BUILD}</string>
	<key>LSMinimumSystemVersion</key>
	<string>${MIN_MACOS}</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>CFBundleURLTypes</key>
	<array>
		<dict>
			<key>CFBundleTypeRole</key>
			<string>Viewer</string>
			<key>CFBundleURLName</key>
			<string>Web site URL</string>
			<key>CFBundleURLSchemes</key>
			<array>
				<string>http</string>
				<string>https</string>
			</array>
		</dict>
	</array>
	<key>CFBundleDocumentTypes</key>
	<array>
		<dict>
			<key>CFBundleTypeName</key>
			<string>HTML document</string>
			<key>CFBundleTypeRole</key>
			<string>Viewer</string>
			<key>LSHandlerRank</key>
			<string>Alternate</string>
			<key>LSItemContentTypes</key>
			<array>
				<string>public.html</string>
				<string>public.xhtml</string>
				<string>public.url</string>
			</array>
		</dict>
	</array>
</dict>
</plist>
EOF

codesign --force --deep --sign - "${DIST_APP}" >/dev/null 2>&1 || true

migrate_legacy_config() {
  local src="$1"
  local dst="$2"
  mkdir -p "$(dirname "${dst}")"
  python3 - "$src" "$dst" <<'PY'
import json, re, sys, uuid

src_path, dst_path = sys.argv[1], sys.argv[2]
text = open(src_path, encoding="utf-8").read()

def extract_prop_string(name, default=""):
    m = re.search(rf'property\s+{name}\s*:\s*"([^"]*)"', text)
    return m.group(1) if m else default

def extract_block(name):
    m = re.search(rf'property\s+{name}\s*:\s*\{{(.*?)\n\}}', text, re.S)
    return m.group(1) if m else ""

def extract_records(block, key_name):
    rules = []
    pattern = re.compile(
        rf'\{{\s*{key_name}\s*:\s*"([^"]*)"\s*,\s*browser\s*:\s*"([^"]*)"\s*,\s*profile\s*:\s*"([^"]*)"\s*\}}'
    )
    for k, browser, profile in pattern.findall(block):
        rules.append({
            "id": str(uuid.uuid4()).upper(),
            key_name: k,
            "browser": browser,
            "profile": profile,
            "enabled": True,
        })
    return rules

config = {
    "defaultBrowser": extract_prop_string("defaultBrowser", "Safari"),
    "defaultProfile": extract_prop_string("defaultProfile", ""),
    "sourceAppRules": extract_records(extract_block("sourceAppRules"), "app"),
    "routingRules": extract_records(extract_block("routingRules"), "pattern"),
    "localFileRules": extract_records(extract_block("localFileRules"), "keyword"),
}

with open(dst_path, "w", encoding="utf-8") as f:
    json.dump(config, f, ensure_ascii=False, indent=2, sort_keys=True)
    f.write("\n")
PY
}

if [[ "${BUILD_ONLY}" == "true" ]]; then
  echo "빌드 완료 (--build-only): ${DIST_APP}"
  exit 0
fi

echo "[3/4] /Applications 배포 중: ${INSTALL_APP}"
rm -rf "${INSTALL_APP}"
cp -R "${DIST_APP}" "${INSTALL_APP}"
touch "${INSTALL_APP}"

echo "[4/4] LaunchServices 캐시 갱신 및 초기 설정 확인 중"
if [[ -x "${LSREGISTER}" ]]; then
  "${LSREGISTER}" -f "${INSTALL_APP}"
else
  echo "경고: lsregister를 찾을 수 없습니다 (${LSREGISTER})." >&2
fi

if [[ "${MIGRATE_FORCE}" == "true" || ! -f "${USER_CONFIG_FILE}" ]]; then
  if [[ -f "${LEGACY_LOCAL_CONFIG}" ]]; then
    migrate_legacy_config "${LEGACY_LOCAL_CONFIG}" "${USER_CONFIG_FILE}"
    echo "기존 config.local.applescript 설정을 ${USER_CONFIG_FILE}로 자동 마이그레이션했습니다."
  elif [[ -f "${EXAMPLE_CONFIG}" ]]; then
    mkdir -p "${USER_CONFIG_DIR}"
    cp "${EXAMPLE_CONFIG}" "${USER_CONFIG_FILE}"
    echo "초기 설정 파일을 생성했습니다: ${USER_CONFIG_FILE}"
  fi
fi

echo ""
echo "완료! ${INSTALL_APP} 배포 및 등록이 끝났습니다."
echo "앱을 직접 실행하면 네이티브 설정 창에서 규칙을 편집할 수 있습니다."
