#!/bin/zsh

set -euo pipefail

SCRIPT_DIR="${0:A:h}"
PROJECT_ROOT="${SCRIPT_DIR:h}"
VERSION="0.1.0"
WORK_ROOT="${PROJECT_ROOT}/.build/Delivery"
DELIVERY_NAME="PromptDock_v${VERSION}_delivery"
DELIVERY_DIR="${WORK_ROOT}/${DELIVERY_NAME}"
SOURCE_STAGE="${DELIVERY_DIR}/PromptDock"
OUTPUT_DIR="${PROJECT_ROOT}/delivery"
OUTPUT_ZIP="${OUTPUT_DIR}/${DELIVERY_NAME}.zip"
SOURCE_ZIP="${DELIVERY_DIR}/PromptDock_v${VERSION}_source.zip"

"${SCRIPT_DIR}/build_release.command"

rm -rf "${WORK_ROOT}"
mkdir -p "${DELIVERY_DIR}" "${SOURCE_STAGE}" "${OUTPUT_DIR}"

rsync -a \
  --exclude '.build' \
  --exclude 'dist' \
  --exclude 'delivery' \
  --exclude '.DS_Store' \
  "${PROJECT_ROOT}/" "${SOURCE_STAGE}/"

ditto "${PROJECT_ROOT}/dist/PromptDock.app" "${DELIVERY_DIR}/PromptDock.app"
cp -p "${PROJECT_ROOT}/INSTALL_TO_MAC.command" "${DELIVERY_DIR}/INSTALL_TO_MAC.command"
cp -p "${PROJECT_ROOT}/FIRST_README.txt" "${DELIVERY_DIR}/FIRST_README.txt"

ditto -c -k --sequesterRsrc --keepParent "${SOURCE_STAGE}" "${SOURCE_ZIP}"

(
  cd "${DELIVERY_DIR}"
  shasum -a 256 "PromptDock.app/Contents/MacOS/PromptDock" "PromptDock_v${VERSION}_source.zip" > SHA256SUMS.txt
)

rm -f "${OUTPUT_ZIP}" "${OUTPUT_ZIP}.sha256"
ditto -c -k --sequesterRsrc --keepParent "${DELIVERY_DIR}" "${OUTPUT_ZIP}"
shasum -a 256 "${OUTPUT_ZIP}" > "${OUTPUT_ZIP}.sha256"

print ""
print "交付包已生成："
print "${OUTPUT_ZIP}"
print "${OUTPUT_ZIP}.sha256"
