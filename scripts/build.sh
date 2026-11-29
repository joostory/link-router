#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

APP_NAME="LinkRouter"
BUNDLE_ID="com.linkrouter.app"
APP_VERSION="1.0.0"

LOCAL_CONFIG="${ROOT_DIR}/config.local.applescript"
EXAMPLE_CONFIG="${ROOT_DIR}/config.example.applescript"
SRC_SCRIPT="${ROOT_DIR}/src/router.applescript"
DIST_DIR="${ROOT_DIR}/dist"
DIST_APP="${DIST_DIR}/${APP_NAME}.app"
INFO_PLIST="${DIST_APP}/Contents/Info.plist"
INSTALL_APP="/Applications/${APP_NAME}.app"

PLIST_BUDDY="/usr/libexec/PlistBuddy"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

BUILD_ONLY=false
CONFIG_FILE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --build-only)
      BUILD_ONLY=true
      shift
      ;;
    --config)
      if [[ $# -lt 2 ]]; then
        echo "오류: --config 옵션에 파일 경로를 지정해 주세요." >&2
        exit 1
      fi
      CONFIG_FILE="$2"
      shift 2
      ;;
    -h|--help)
      echo "Usage: $0 [--build-only] [--config <path>]"
      echo "  --build-only      dist/${APP_NAME}.app 빌드까지만 수행하고 /Applications 배포를 건너뜁니다."
      echo "  --config <path>   사용할 설정 파일 경로를 직접 지정합니다."
      exit 0
      ;;
    *)
      echo "알 수 없는 옵션입니다: $1" >&2
      exit 1
      ;;
  esac
done

if [[ -z "${CONFIG_FILE}" ]]; then
  if [[ -f "${LOCAL_CONFIG}" ]]; then
    CONFIG_FILE="${LOCAL_CONFIG}"
  elif [[ -f "${EXAMPLE_CONFIG}" ]]; then
    CONFIG_FILE="${EXAMPLE_CONFIG}"
    echo "안내: config.local.applescript가 없어 config.example.applescript로 빌드합니다."
    echo "      개인 설정을 사용하려면 'cp config.example.applescript config.local.applescript' 후 수정하세요."
  else
    echo "오류: 설정 파일을 찾을 수 없습니다." >&2
    exit 1
  fi
fi

if [[ ! -f "${CONFIG_FILE}" ]]; then
  echo "오류: 설정 파일을 찾을 수 없습니다: ${CONFIG_FILE}" >&2
  exit 1
fi

if [[ ! -f "${SRC_SCRIPT}" ]]; then
  echo "오류: 소스 파일을 찾을 수 없습니다: ${SRC_SCRIPT}" >&2
  exit 1
fi

MERGED_SCRIPT="$(mktemp -t linkrouter.XXXXXX.applescript)"
cleanup() {
  rm -f "${MERGED_SCRIPT}"
}
trap cleanup EXIT

cat "${CONFIG_FILE}" > "${MERGED_SCRIPT}"
printf '\n\n' >> "${MERGED_SCRIPT}"
cat "${SRC_SCRIPT}" >> "${MERGED_SCRIPT}"

set_plist_string() {
  local key="$1"
  local value="$2"
  if "${PLIST_BUDDY}" -c "Print :${key}" "${INFO_PLIST}" >/dev/null 2>&1; then
    "${PLIST_BUDDY}" -c "Set :${key} ${value}" "${INFO_PLIST}"
  else
    "${PLIST_BUDDY}" -c "Add :${key} string ${value}" "${INFO_PLIST}"
  fi
}

echo "[1/4] AppleScript 컴파일 중 (설정: $(basename "${CONFIG_FILE}")) -> ${DIST_APP}"
mkdir -p "${DIST_DIR}"
rm -rf "${DIST_APP}"
osacompile -o "${DIST_APP}" "${MERGED_SCRIPT}"

echo "[2/4] Info.plist에 브라우저 권한(http/https, HTML) 및 메타데이터 주입 중"
set_plist_string "CFBundleIdentifier" "${BUNDLE_ID}"
set_plist_string "CFBundleName" "${APP_NAME}"
set_plist_string "CFBundleDisplayName" "${APP_NAME}"
set_plist_string "CFBundleShortVersionString" "${APP_VERSION}"
set_plist_string "CFBundleVersion" "${APP_VERSION}"
# LSUIElement=true이면 macOS '기본 웹 브라우저' 목록에서 제외되므로 제거
"${PLIST_BUDDY}" -c "Delete :LSUIElement" "${INFO_PLIST}" >/dev/null 2>&1 || true

# 기존 CFBundleURLTypes 제거 후 http, https 스킴 등록
"${PLIST_BUDDY}" -c "Delete :CFBundleURLTypes" "${INFO_PLIST}" >/dev/null 2>&1 || true
"${PLIST_BUDDY}" -c "Add :CFBundleURLTypes array" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleURLTypes:0 dict" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleURLTypes:0:CFBundleURLName string Web site URL" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleURLTypes:0:CFBundleTypeRole string Viewer" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes array" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes:0 string http" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleURLTypes:0:CFBundleURLSchemes:1 string https" "${INFO_PLIST}"

# HTML 문서 타입 등록 (macOS가 정식 웹 브라우저로 인식하기 위해 필요)
"${PLIST_BUDDY}" -c "Delete :CFBundleDocumentTypes" "${INFO_PLIST}" >/dev/null 2>&1 || true
"${PLIST_BUDDY}" -c "Add :CFBundleDocumentTypes array" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleDocumentTypes:0 dict" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleDocumentTypes:0:CFBundleTypeName string HTML document" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleDocumentTypes:0:CFBundleTypeRole string Viewer" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleDocumentTypes:0:LSHandlerRank string Alternate" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleDocumentTypes:0:LSItemContentTypes array" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleDocumentTypes:0:LSItemContentTypes:0 string public.html" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleDocumentTypes:0:LSItemContentTypes:1 string public.xhtml" "${INFO_PLIST}"
"${PLIST_BUDDY}" -c "Add :CFBundleDocumentTypes:0:LSItemContentTypes:2 string public.url" "${INFO_PLIST}"

# Info.plist 수정 후 ad-hoc 코드 서명 갱신
codesign --force --deep --sign - "${DIST_APP}" >/dev/null 2>&1 || true

if [[ "${BUILD_ONLY}" == "true" ]]; then
  echo "빌드 완료 (--build-only): ${DIST_APP}"
  exit 0
fi

echo "[3/4] /Applications 배포 중: ${INSTALL_APP}"
rm -rf "${INSTALL_APP}"
cp -R "${DIST_APP}" "${INSTALL_APP}"

echo "[4/4] LaunchServices 캐시 갱신 중 (lsregister)"
if [[ -x "${LSREGISTER}" ]]; then
  "${LSREGISTER}" -f "${INSTALL_APP}"
else
  echo "경고: lsregister를 찾을 수 없습니다 (${LSREGISTER})." >&2
fi

echo ""
echo "완료! ${INSTALL_APP} 배포 및 등록이 끝났습니다."
echo "macOS '시스템 설정 > 데스크탑 및 Dock > 기본 웹 브라우저'에서 ${APP_NAME}를 선택하세요."
