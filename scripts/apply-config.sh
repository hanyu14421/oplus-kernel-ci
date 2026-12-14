#!/usr/bin/env bash
# 把 CI 仓库里的自定义配置注入 OnePlus/AOSP 内核源码树。
# 必须在 repo sync 后的工作区根目录（含 kernel_platform/）执行。
#
# 三种注入方式，按顺序生效（后者覆盖前者）：
#   1. patches/*.patch          —— 任意补丁，可改驱动代码、Kconfig、defconfig
#   2. config/defconfig.arm64   —— 整份替换被注入的 defconfig 文件
#   3. config/fragment.config   —— CONFIG 片段合并进 defconfig（最常用）
#
# 目标文件判定顺序（OnePlus QCOM GKI 结构）：
#   vendor/${PLATFORM}_GKI.config（gki）或 vendor/${PLATFORM}_consolidate.config（consolidate）
#   → build.config* 里 DEFCONFIG= / apply_defconfig_fragment 指向的文件
#   → gki_defconfig
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KP="kernel_platform"
MSM="$KP/msm-kernel"
COMMON="$KP/common"

PLATFORM="${PLATFORM:-${1:-}}"
VARIANT="${VARIANT:-gki}"
PATCH_DIR="${PATCH_DIR:-}"   # 可额外指定一个补丁目录（如 CI 里拉下来的 dp-patches）
FULL_DEFCONFIG="${FULL_DEFCONFIG:-$HERE/config/defconfig.arm64}"
FRAGMENT="${FRAGMENT:-$HERE/config/fragment.config}"

log()  { printf '\033[1;32m[config]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[config]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[config]\033[0m %s\n' "$*" >&2; exit 1; }
abs()  { [ -n "$1" ] && (cd "$(dirname "$1")" 2>/dev/null && echo "$(pwd)/$(basename "$1")"); }

[ -d "$KP" ] || die "当前目录没有 $KP/，请先 repo sync 并在工作区根目录执行"

# ---------- 1. 补丁 ----------
# 注意：Droidspaces 那 7 个补丁已经**提交在源码 fork** 里，这里通常没有补丁可打。
# 本段只用于临时试验：把 *自己* 的 .patch 丢进 patches/ 或 PATCH_DIR。
# 应用顺序：先 common（我们真正编译的主体），失败再试 msm-kernel；
# git apply 默认零容忍，这里退化到 -C1，再退化到 patch(1) -F3。
PATCH_DIRS=("$HERE/patches")
if [ -n "$PATCH_DIR" ] && [ "$PATCH_DIR" != "$HERE/patches" ]; then PATCH_DIRS+=("$PATCH_DIR"); fi
shopt -s nullglob
patches=()
for d in "${PATCH_DIRS[@]}"; do patches+=("$d"/*.patch); done
shopt -u nullglob
if [ "${#patches[@]}" -eq 0 ]; then
  log "没有补丁，跳过（Droidspaces 补丁已在源码 fork 中）"
else
  for p in "${patches[@]}"; do
    log "应用补丁 $(basename "$p")"
    applied=0
    for repo in "$COMMON" "$MSM"; do
      [ -d "$repo" ] || continue
      if git -C "$repo" apply --reverse --check "$p" 2>/dev/null; then
        warn "  已应用过，跳过"; applied=1; break
      fi
      if git -C "$repo" apply --check "$p" 2>/dev/null; then
        git -C "$repo" apply "$p"; applied=1
      elif git -C "$repo" apply --check -C1 "$p" 2>/dev/null; then
        warn "  需要放宽上下文，用 -C1"
        git -C "$repo" apply -C1 "$p"; applied=1
      elif ( cd "$repo" && patch -p1 -N -F3 --no-backup-if-mismatch < "$p" >/dev/null 2>&1 ); then
        warn "  git apply 失败，已用 patch -F3 强制落地，请核对 diff"
        applied=1
      fi
      [ "$applied" = 1 ] && { log "  -> 应用到 $(basename "$repo")"; break; }
    done
    [ "$applied" = 1 ] || die "补丁 $(basename "$p") 在 common / msm-kernel 都打不上（路径需相对仓库根，a/ b/ 前缀）"
  done
fi

# ---------- 2. 定位目标 defconfig ----------
cands=()
if [ -n "$PLATFORM" ]; then
  case "$VARIANT" in
    consolidate) cands+=("$MSM/arch/arm64/configs/vendor/${PLATFORM}_consolidate.config") ;;
    *)           cands+=("$MSM/arch/arm64/configs/vendor/${PLATFORM}_GKI.config") ;;
  esac
fi

# 从 build.config 里解析（去引号），按出现顺序作为后备候选
while IFS= read -r f; do
  case "$f" in arch/arm64/configs/*|*/arch/arm64/configs/*) cands+=("$MSM/$f") ;; esac
done < <(
  cat "$MSM"/build.config* 2>/dev/null \
    | grep -hoE '(DEFCONFIG=|apply_defconfig_fragment )[^ ]*' \
    | sed -E 's/^(DEFCONFIG=|apply_defconfig_fragment )//; s/"//g' \
    | grep -E 'arch/arm64/configs/|_defconfig$' | sort -u
)
cands+=("$MSM/arch/arm64/configs/gki_defconfig" "$COMMON/arch/arm64/configs/gki_defconfig")

TARGET=""
for c in "${cands[@]}"; do
  [ -f "$c" ] && { TARGET="$c"; break; }
done
[ -n "$TARGET" ] || die "找不到可用的 defconfig，检查 PLATFORM 参数或 build.config*"
TARGET_ABS="$(abs "$TARGET")"
log "平台=${PLATFORM:-未指定} 变体=$VARIANT"
log "目标 defconfig: $TARGET"

# ---------- 3. 整份 defconfig 替换 ----------
if [ -s "$FULL_DEFCONFIG" ]; then
  warn "检测到 config/defconfig.arm64，整份覆盖 $TARGET"
  cp "$FULL_DEFCONFIG" "$TARGET_ABS"
  log "已覆盖（$(wc -l < "$TARGET_ABS") 行）"
fi

# ---------- 4. fragment 合并 ----------
if [ ! -s "$FRAGMENT" ] || ! grep -qE '^\s*(CONFIG_|# CONFIG_)' "$FRAGMENT"; then
  log "config/fragment.config 无有效 CONFIG 行，跳过合并"
  exit 0
fi

MERGE_TOOL=""
for c in "$MSM/scripts/kconfig/merge_config.sh" "$COMMON/scripts/kconfig/merge_config.sh"; do
  [ -x "$c" ] && { MERGE_TOOL="$(abs "$c")"; break; }
done

if [ -n "$MERGE_TOOL" ]; then
  log "使用 merge_config.sh 合并"
  TMPD="$(mktemp -d)"
  MERGE_ROOT="$(cd "$(dirname "$MERGE_TOOL")/../.." && pwd)"
  ( cd "$MERGE_ROOT" && "$MERGE_TOOL" -m -O "$TMPD" "$TARGET_ABS" "$FRAGMENT" ) 2>&1 | sed 's/^/  /' || true
  if [ -s "$TMPD/.config" ]; then
    cp "$TMPD/.config" "$TARGET_ABS"
    log "已合并 $(grep -cE '^\s*(CONFIG_|# CONFIG_)' "$FRAGMENT") 项"
  else
    warn "merge_config.sh 未产出 .config，改用追加方式"
    MERGE_TOOL=""
  fi
  rm -rf "$TMPD"
fi

if [ -z "$MERGE_TOOL" ]; then
  BEGIN="# >>> ci fragment begin"; END="# <<< ci fragment end"
  python3 - "$TARGET_ABS" "$FRAGMENT" "$BEGIN" "$END" <<'PY'
import sys
target, frag, begin, end = sys.argv[1:5]
lines = open(target, encoding='utf-8', errors='replace').read().splitlines()
out, skip = [], False
for l in lines:
    if l.strip() == begin: skip = True; continue
    if l.strip() == end:   skip = False; continue
    if not skip: out.append(l)
frag_lines = [l.strip() for l in open(frag, encoding='utf-8', errors='replace')]
keep = lambda s: s.startswith('CONFIG_') or s.startswith('# CONFIG_')
out += [begin] + [s for s in frag_lines if keep(s)] + [end, '']
open(target, 'w', encoding='utf-8').write('\n'.join(out))
PY
  warn "已按追加方式写入（带 marker，可重复执行）"
fi

log "最终要生效的自定义项:"
grep -E '^\s*(CONFIG_|# CONFIG_)' "$FRAGMENT" | sed 's/^/  /'

# ---------- 5. 钉死 scmversion ----------
# fragment 里的 CONFIG_LOCALVERSION 要生效且不被追加，必须有一个**存在但为空**的 .scmversion：
#   scripts/setlocalversion 的 scm_version() 先看 .scmversion，读到空串直接返回，
#   于是不再追加 "-g<当前HEAD>"。
# 没有这个文件时版本串会变成 "-android14-11-o-g06ac81e30674-ge39bf7032e38"（双尾巴）。
# kleaf 只在 .scmversion 不存在时才覆盖它，所以建好就不会被冲掉。
if grep -qE '^CONFIG_LOCALVERSION=' "$FRAGMENT"; then
  : > "$MSM/.scmversion"
  log "已建空 .scmversion（抑制 -g<HEAD> 尾巴）"
fi
