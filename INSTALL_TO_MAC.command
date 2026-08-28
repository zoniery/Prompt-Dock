#!/bin/zsh

set -euo pipefail

DELIVERY_ROOT="${0:A:h}"
SOURCE_ROOT="${DELIVERY_ROOT}/PromptDock"
APP_SOURCE="${DELIVERY_ROOT}/PromptDock.app"
STAMP="$(date +%Y%m%d-%H%M%S)"

DEVELOPER_PARENT="${HOME}/Developer"
PROJECT_DESTINATION="${DEVELOPER_PARENT}/PromptDock"
DOCUMENTS_PARENT="${HOME}/Documents/PromptDock"
DOCUMENTATION_DESTINATION="${DOCUMENTS_PARENT}/Documentation"
ARCHIVE_DESTINATION="${HOME}/Downloads/PromptDock_Archive"
APPLICATIONS_PARENT="${HOME}/Applications"
APP_DESTINATION="${APPLICATIONS_PARENT}/PromptDock.app"

if [[ ! -d "${SOURCE_ROOT}" || ! -d "${APP_SOURCE}" ]]; then
  print -u2 "交付包不完整：缺少 PromptDock 源码或 PromptDock.app。"
  print -u2 "请完整解压 ZIP 后再运行此脚本。"
  exit 1
fi

backup_existing() {
  local target_path="$1"
  if [[ -e "${target_path}" ]]; then
    local backup_path="${target_path}.backup-${STAMP}"
    print "备份已有内容：${target_path}"
    mv "${target_path}" "${backup_path}"
  fi
}

mkdir -p "${DEVELOPER_PARENT}" "${DOCUMENTS_PARENT}" "${ARCHIVE_DESTINATION}" "${APPLICATIONS_PARENT}"

backup_existing "${PROJECT_DESTINATION}"
backup_existing "${DOCUMENTATION_DESTINATION}"
backup_existing "${APP_DESTINATION}"

ditto "${SOURCE_ROOT}" "${PROJECT_DESTINATION}"
ditto "${SOURCE_ROOT}/Documentation" "${DOCUMENTATION_DESTINATION}"
ditto "${APP_SOURCE}" "${APP_DESTINATION}"

for archive_file in \
  "${DELIVERY_ROOT}/PromptDock_v0.1.0_source.zip" \
  "${DELIVERY_ROOT}/SHA256SUMS.txt"; do
  if [[ -f "${archive_file}" ]]; then
    cp -p "${archive_file}" "${ARCHIVE_DESTINATION}/"
  fi
done

print ""
print "PromptDock 已放置完成："
print "  App：${APP_DESTINATION}"
print "  Xcode 项目：${PROJECT_DESTINATION}"
print "  文档：${DOCUMENTATION_DESTINATION}"
print "  归档：${ARCHIVE_DESTINATION}"
print ""
print "首次自动粘贴需要在 macOS 中授予辅助功能权限。"

open "${APP_DESTINATION}"
open "${PROJECT_DESTINATION}/PromptDock.xcodeproj"
