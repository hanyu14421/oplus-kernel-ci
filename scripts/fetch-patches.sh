#!/usr/bin/env bash
# 从 Goldzxcbug/Droidspaces_Kernel_patch 拉取指定版本的 Droidspaces 补丁集
# 版本钉死，避免上游改动导致构建结果漂移
set -euo pipefail
REF_REPO="https://github.com/Goldzxcbug/Droidspaces_Kernel_patch"
REF_SHA="dc0f76bedd790b7738e5695509297ee71ca4a2c2"
OUT="${1:-./dp-patches}"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
echo "克隆补丁仓库…"
git clone --quiet --no-checkout "$REF_REPO" "$TMP/ref"
if ! git -C "$TMP/ref" checkout --quiet "$REF_SHA" 2>/dev/null; then
  echo "WARN: 无法检出 $REF_SHA，回退到默认分支 HEAD" >&2
  git -C "$TMP/ref" checkout --quiet "$(git -C "$TMP/ref" rev-parse HEAD)"
fi
echo "补丁源版本: $(git -C "$TMP/ref" rev-parse HEAD)"
mkdir -p "$OUT"
cp_one() {
  local src="$1" dst="$2"
  if [ -f "$TMP/ref/$src" ]; then cp "$TMP/ref/$src" "$OUT/$dst"; echo "  OK $dst"
  else echo "  MISSING $src" >&2; return 1; fi
}
# OKI 6.1（一加12）：CRC 校验 / cgroup 前缀 / SYSVIPC ABI
cp_one "OKI/6.1/01.6.1+_disable_crc_checks_for_lkms.patch"      "01-disable-crc-checks-for-lkms.patch"
cp_one "OKI/6.1/02.fix_restore cgroup file prefix handling .patch" "02-cgroup-file-prefix.patch"
cp_one "OKI/6.1/04.sysvipc_task_struct.patch"                    "03-sysvipc-task-struct-abi.patch"
# NTsync：核心 + Android 14/6.1 Kconfig
cp_one "NTsync/ntsync_base.patch"                                "04-ntsync-core.patch"
cp_one "NTsync/ntsync_compat_android14-6.1.patch"                "05-ntsync-kconfig-6.1.patch"
# USER_NS 提权漏洞修复
cp_one "CVE-UserNS/cve-2026-43499-rtmutex-6.1.patch"             "06-rtmutex-cve-2026-43499.patch"
echo "补丁已就位: $OUT"
