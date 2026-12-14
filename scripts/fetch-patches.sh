#!/usr/bin/env bash
# 从 Goldzxcbug/Droidspaces_Kernel_patch 拉取指定版本的 Droidspaces 补丁集
# 版本钉死 + SHA256 校验，避免上游改动导致构建结果漂移
set -euo pipefail
REF_REPO="https://github.com/Goldzxcbug/Droidspaces_Kernel_patch"
REF_SHA="dc0f76bedd790b7738e5695509297ee71ca4a2c2"
OUT="${1:-./dp-patches}"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
echo "克隆补丁仓库…"
git clone --quiet --no-checkout "$REF_REPO" "$TMP/ref"
if ! git -C "$TMP/ref" checkout --quiet "$REF_SHA" 2>/dev/null; then
  echo "ERROR: 无法检出固定版本 $REF_SHA，拒绝用浮动 HEAD 构建" >&2
  exit 1
fi
echo "补丁源版本: $(git -C "$TMP/ref" rev-parse HEAD)"
mkdir -p "$OUT"

cp_one() {
  local src="$1" dst="$2" want="$3"
  if [ ! -f "$TMP/ref/$src" ]; then
    echo "  MISSING $src" >&2
    return 1
  fi
  cp "$TMP/ref/$src" "$OUT/$dst"
  local got
  got="$(sha256sum "$OUT/$dst" | cut -d' ' -f1)"
  if [ "$got" != "$want" ]; then
    echo "  SHA256 不匹配 $dst" >&2
    echo "    期望 $want" >&2
    echo "    实际 $got" >&2
    return 1
  fi
  echo "  OK $dst"
}

# ---- OKI 6.1（一加12 / android14-6.1）----
# 01 disable_crc_checks 不打：保留 symbol CRC 校验，靠结构体布局零变化来保证兼容
cp_one "OKI/6.1/02.fix_restore cgroup file prefix handling .patch" \
       "01-cgroup-file-prefix.patch" \
       "2f5976905ed2bbb7e10291f6d779cc388e4268d4b4e2208462df16e3858cb481"
cp_one "OKI/6.1/03.5.15+_use_android_abi_padding_for_posix_mqueue.patch" \
       "02-posix-mqueue-abi-padding.patch" \
       "3a81d745a192b4dd1a3730ef2f70d6326f6323566250d15db7703df23c72cdba"
cp_one "OKI/6.1/04.sysvipc_task_struct.patch" \
       "03-sysvipc-task-struct-abi.patch" \
       "73dd378b91243e2c63e1025d2a106f4885b66eb94a1d510bfad82c471a0a2ae6"

# ---- NTsync：核心 + Android 14/6.1 Kconfig ----
cp_one "NTsync/ntsync_base.patch" \
       "04-ntsync-core.patch" \
       "3f43fff167ecbfdd4ef01321db41e042e33db01b2c645c7d8e01bb4abf1ccdd3"
cp_one "NTsync/ntsync_compat_android14-6.1.patch" \
       "05-ntsync-kconfig-6.1.patch" \
       "e03598f2e1f669e697957fb940be2248fd36171d2235468497bdd8cdbfde1e8e"

# ---- USER_NS 提权漏洞修复（rtmutex）----
cp_one "CVE-UserNS/cve-2026-43499-rtmutex-6.1.patch" \
       "06-rtmutex-cve-2026-43499.patch" \
       "6e9dc91d68b94e9bd5230bd1099e427bde744bc7337ba26d79d2a053640a211e"

# ---- CGROUP_PIDS / CFS_BANDWIDTH 的 KMI 兼容实现（小米 Pad 6 Max 内核提炼）----
# 前提：原厂 KMI 冻结时这两项为 n。补丁把 pids 移出枚举、带宽状态移到尾部多分配，
# 使开关打开后 cgroup/css_set/cgroup_root/cfs_rq/task_group/rq 的布局与冻结版本逐字节一致。
cp_one "cgroup_limits/fix_cgroup_limits_kabi_6.1.141.patch" \
       "07-cgroup-limits-kabi.patch" \
       "a1a23fe54d5f4f25f9bade536ab33d729999ef09925dcdce7937a441a5a862c5"

echo "补丁已就位: $OUT"
