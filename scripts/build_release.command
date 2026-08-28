#!/bin/zsh

set -euo pipefail

SCRIPT_DIR="${0:A:h}"
PROJECT_ROOT="${SCRIPT_DIR:h}"
DERIVED_DATA="${PROJECT_ROOT}/.build/ReleaseDerivedData"
DIST_DIR="${PROJECT_ROOT}/dist"
BUILT_APP="${DERIVED_DATA}/Build/Products/Release/PromptDock.app"
DIST_APP="${DIST_DIR}/PromptDock.app"

mkdir -p "${DERIVED_DATA}" "${DIST_DIR}"

xcodebuild \
  -project "${PROJECT_ROOT}/PromptDock.xcodeproj" \
  -scheme PromptDock \
  -configuration Release \
  -destination "generic/platform=macOS" \
  -derivedDataPath "${DERIVED_DATA}" \
  ARCHS="arm64 x86_64" \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_ALLOWED=NO \
  build

if [[ ! -d "${BUILT_APP}" ]]; then
  print -u2 "未找到构建产物：${BUILT_APP}"
  exit 1
fi

if [[ -e "${DIST_APP}" ]]; then
  rm -rf "${DIST_APP}"
fi

ditto "${BUILT_APP}" "${DIST_APP}"
codesign --force --deep --sign - --options runtime "${DIST_APP}"
codesign --verify --deep --strict --verbose=2 "${DIST_APP}"
plutil -lint "${DIST_APP}/Contents/Info.plist"

print ""
print "PromptDock Release 构建完成："
print "${DIST_APP}"
file "${DIST_APP}/Contents/MacOS/PromptDock"
