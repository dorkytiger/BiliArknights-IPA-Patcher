#!/usr/bin/env bash
#
# prepare-kit.sh — 从官方未签名 patcher IPA 中恢复内置补丁底座（carrier kit）。
#
# 背景：`payload.zip` 是第三方闭源 SDK 载体，不随仓库分发（见 .gitignore）。
# 但它完整存在于官方 Release 的未签名 App 包内，本脚本负责按哈希校验后还原：
#
#   ArknightsPatcher-<ver>-unsigned.ipa
#   └─ <...>/IPAPatcherCore_IPAPatcherCore.bundle/Kits/carrier-2.7.91/
#      ├─ manifest.json
#      └─ payload.zip
#
# 契约（fail-closed）：
#   1. 校验来源 manifest 的 SHA-256 与 PatchKitModels.swift 中的 lockedManifestSHA256 一致；
#   2. 校验来源 payload.zip 的 SHA-256 与 manifest.json 声明的 payload_sha256 一致；
#   3. 任一校验失败立即非 0 退出，绝不把未校验的文件写入仓库；
#   4. 幂等：目标已存在且哈希一致时不重复写入。
#
# 用法：
#   scripts/prepare-kit.sh <ArknightsPatcher-*-unsigned.ipa>
#
set -euo pipefail

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly PACKAGE_ROOT="${REPO_ROOT}/Packages/IPAPatcherCore"
readonly KIT_REL="Kits/carrier-2.7.91"
readonly KIT_DIR="${PACKAGE_ROOT}/Sources/IPAPatcherCore/Resources/${KIT_REL}"
readonly MODELS_FILE="${PACKAGE_ROOT}/Sources/IPAPatcherCore/Models/PatchKitModels.swift"
readonly BUNDLE_REL="IPAPatcherCore_IPAPatcherCore.bundle/${KIT_REL}"

die() { printf 'error: %s\n' "$*" >&2; exit 1; }
info() { printf '%s\n' "$*"; }

sha256_of() { shasum -a 256 "$1" | awk '{print $1}'; }

usage() {
    printf 'usage: %s <ArknightsPatcher-*-unsigned.ipa>\n\n' "${0##*/}" >&2
    printf '  从官方未签名 patcher IPA 中恢复 %s/{manifest.json,payload.zip}。\n' "${KIT_REL}" >&2
    printf '  下载地址: https://github.com/MiohalationM/BiliArknights-IPA-Patcher/releases/latest\n' >&2
}

# --- 0. 参数与运行环境 -------------------------------------------------------
[[ $# -eq 1 ]] || { usage; exit 2; }
readonly SOURCE_IPA="$1"

[[ -f "${SOURCE_IPA}" ]] || die "找不到 IPA：${SOURCE_IPA}"
[[ -r "${SOURCE_IPA}" ]] || die "无权读取 IPA：${SOURCE_IPA}"
command -v unzip >/dev/null || die "缺少 unzip"
command -v shasum >/dev/null || die "缺少 shasum"
command -v python3 >/dev/null || die "缺少 python3（用于解析 manifest.json）"

# --- 1. 锁定指纹：唯一真相来自源码 -------------------------------------------
[[ -f "${MODELS_FILE}" ]] || die "找不到 ${MODELS_FILE}"

readonly LOCKED_MANIFEST_SHA256="$(
    sed -n 's/.*lockedManifestSHA256 *= *"\([0-9a-f]\{64\}\)".*/\1/p' "${MODELS_FILE}" | head -1
)"
readonly LOCKED_REVISION="$(
    sed -n 's/.*activeRevision *= *"\([^"]*\)".*/\1/p' "${MODELS_FILE}" | head -1
)"
[[ ${#LOCKED_MANIFEST_SHA256} -eq 64 ]] || die "无法从 PatchKitModels.swift 解析 lockedManifestSHA256"
[[ -n "${LOCKED_REVISION}" ]] || die "无法从 PatchKitModels.swift 解析 activeRevision"

# --- 2. 在 IPA 内定位 kit 目录 ------------------------------------------------
readonly TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/prepare-kit.XXXXXX")"
trap 'rm -rf "${TMP_DIR}"' EXIT

unzip -Z1 "${SOURCE_IPA}" > "${TMP_DIR}/entries.txt" 2>/dev/null \
    || die "无法读取 IPA 目录结构：${SOURCE_IPA}"

readonly PREFIX="$(
    awk -v suffix="/${BUNDLE_REL}/manifest.json" '
        {
            # 必须显式要求 i > 0：短于 suffix 的行会算出 0，与 index() 的“未找到”返回值撞车。
            i = index($0, suffix)
            if (i > 0 && i == length($0) - length(suffix) + 1) {
                sub(/manifest\.json$/, "")
                print
                exit
            }
        }
    ' "${TMP_DIR}/entries.txt"
)"
[[ -n "${PREFIX}" && "${PREFIX}" == */ ]] \
    || die "该 IPA 内未找到 ${BUNDLE_REL}/manifest.json，请确认下载的是官方未签名 patcher 包"

readonly REMOTE_MANIFEST="${PREFIX}manifest.json"
readonly REMOTE_PAYLOAD="${PREFIX}payload.zip"

unzip -p "${SOURCE_IPA}" "${REMOTE_MANIFEST}" > "${TMP_DIR}/manifest.json" \
    || die "解包 manifest.json 失败"
unzip -p "${SOURCE_IPA}" "${REMOTE_PAYLOAD}" > "${TMP_DIR}/payload.zip" \
    || die "解包 payload.zip 失败"

# --- 3. 哈希校验（manifest 指纹 + payload 指纹 + 修订号） ----------------------
readonly ACTUAL_MANIFEST_SHA256="$(sha256_of "${TMP_DIR}/manifest.json")"
if [[ "${ACTUAL_MANIFEST_SHA256}" != "${LOCKED_MANIFEST_SHA256}" ]]; then
    die "manifest.json 指纹不匹配：期望 ${LOCKED_MANIFEST_SHA256}，实际 ${ACTUAL_MANIFEST_SHA256}（IPA 与源码版本不一致）"
fi

readonly MANIFEST_REVISION="$(
    python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("revision",""))' "${TMP_DIR}/manifest.json"
)"
[[ "${MANIFEST_REVISION}" == "${LOCKED_REVISION}" ]] \
    || die "manifest 修订号不匹配：期望 ${LOCKED_REVISION}，实际 ${MANIFEST_REVISION}"

readonly EXPECTED_PAYLOAD_SHA256="$(
    python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("payload_sha256",""))' "${TMP_DIR}/manifest.json"
)"
[[ ${#EXPECTED_PAYLOAD_SHA256} -eq 64 ]] || die "manifest.json 未声明合法的 payload_sha256"

readonly ACTUAL_PAYLOAD_SHA256="$(sha256_of "${TMP_DIR}/payload.zip")"
[[ "${ACTUAL_PAYLOAD_SHA256}" == "${EXPECTED_PAYLOAD_SHA256}" ]] \
    || die "payload.zip 指纹不匹配：期望 ${EXPECTED_PAYLOAD_SHA256}，实际 ${ACTUAL_PAYLOAD_SHA256}"

info "来源校验通过：revision=${MANIFEST_REVISION}"
info "  manifest=${ACTUAL_MANIFEST_SHA256}"
info "  payload =${ACTUAL_PAYLOAD_SHA256}"

# --- 4. 幂等安装 -------------------------------------------------------------
mkdir -p "${KIT_DIR}"

install_if_changed() {
    local src="$1" dst="$2"
    if [[ -f "${dst}" ]] && [[ "$(sha256_of "${dst}")" == "$(sha256_of "${src}")" ]]; then
        info "已就绪：${dst#${REPO_ROOT}/}"
        return 0
    fi
    cp "${src}" "${dst}"
    info "已写入：${dst#${REPO_ROOT}/}"
}

install_if_changed "${TMP_DIR}/manifest.json" "${KIT_DIR}/manifest.json"
install_if_changed "${TMP_DIR}/payload.zip" "${KIT_DIR}/payload.zip"

# --- 5. 安装后复核（防止写入过程被干扰） --------------------------------------
[[ "$(sha256_of "${KIT_DIR}/manifest.json")" == "${LOCKED_MANIFEST_SHA256}" ]] \
    || die "安装后 manifest.json 复核失败"
[[ "$(sha256_of "${KIT_DIR}/payload.zip")" == "${EXPECTED_PAYLOAD_SHA256}" ]] \
    || die "安装后 payload.zip 复核失败"

info "完成：内置补丁底座已就绪，可执行 swift test / xcodebuild"
