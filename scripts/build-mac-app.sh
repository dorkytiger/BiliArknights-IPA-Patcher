#!/usr/bin/env bash
#
# build-mac-app.sh — 构建 macOS 版「方舟补丁工具」并打包到 dist/。
#
# 前置：内置补丁底座必须是就绪状态（payload.zip 不入库）：
#   scripts/prepare-kit.sh <ArknightsPatcher-*-unsigned.ipa>
#
# 产物：
#   dist/ArknightsPatcher.app            ad-hoc 签名的可运行 App
#   dist/ArknightsPatcher-<ver>.zip      App 压缩包（分发/备份用）
#   dist/ArknightsPatcher-<ver>.zip.sha256
#
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly KIT_DIR="${ROOT}/Packages/IPAPatcherCore/Sources/IPAPatcherCore/Resources/Kits/carrier-2.7.91"
readonly DERIVED="${ROOT}/.build/DerivedData"
readonly DIST="${ROOT}/dist"
readonly APP_NAME="ArknightsPatcher"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }
info() { printf '%s\n' "$*"; }

command -v xcodegen >/dev/null || die "缺少 xcodegen（brew install xcodegen）"
command -v xcodebuild >/dev/null || die "缺少 xcodebuild（需安装 Xcode）"

if [[ ! -f "${KIT_DIR}/payload.zip" ]]; then
    die "缺少内置补丁底座 ${KIT_DIR}/payload.zip。
       先执行：scripts/prepare-kit.sh <ArknightsPatcher-*-unsigned.ipa>"
fi

info "1/4 生成 Xcode 工程…"
(cd "${ROOT}" && xcodegen generate >/dev/null)

info "2/4 构建 Release…"
xcodebuild \
    -project "${ROOT}/ArknightsPatcher.xcodeproj" \
    -scheme ArknightsPatcherMac \
    -configuration Release \
    -destination 'platform=macOS' \
    -derivedDataPath "${DERIVED}" \
    build > "${DERIVED}/build.log" 2>&1 \
    || { tail -40 "${DERIVED}/build.log"; die "构建失败（完整日志：${DERIVED}/build.log）"; }

readonly BUILT_APP="${DERIVED}/Build/Products/Release/${APP_NAME}.app"
[[ -d "${BUILT_APP}" ]] || die "未找到构建产物：${BUILT_APP}"

info "3/4 复制到 dist/ 并校验签名…"
mkdir -p "${DIST}"
rm -rf "${DIST}/${APP_NAME}.app"
cp -R "${BUILT_APP}" "${DIST}/${APP_NAME}.app"
codesign --verify --strict "${DIST}/${APP_NAME}.app" || die "ad-hoc 签名校验失败"

readonly VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${DIST}/${APP_NAME}.app/Contents/Info.plist")"
readonly BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "${DIST}/${APP_NAME}.app/Contents/Info.plist")"
readonly ZIP="${DIST}/${APP_NAME}-${VERSION}.zip"

info "4/4 打包 zip 并计算校验和…"
rm -f "${ZIP}" "${ZIP}.sha256"
ditto -c -k --keepParent "${DIST}/${APP_NAME}.app" "${ZIP}"
( cd "${DIST}" && shasum -a 256 "$(basename "${ZIP}")" > "$(basename "${ZIP}").sha256" )

info ""
info "完成：${DIST}/${APP_NAME}.app （版本 ${VERSION} (Build ${BUILD})，ad-hoc 签名）"
info "压缩包：${ZIP}"
cat "${ZIP}.sha256"
