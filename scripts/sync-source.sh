#!/usr/bin/env bash
# 按 source.lock 精确还原 OnePlus 12 内核源码树。
#
#   sync-source.sh [source.lock] [目标目录]      # 拉取并检出到锁定提交
#   sync-source.sh --verify [source.lock]        # 只校验，不拉取
#
# repo init --depth=1 只能拿到分支尖端，锁定表的价值在于：
# 上游 rebase / 强推 / 换 tag 之后，你仍能还原出"当初编过的那棵树"。
set -euo pipefail

MODE="sync"
if [ "${1:-}" = "--verify" ]; then MODE="verify"; shift; fi
LOCK="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/source.lock}"
DEST="${2:-.}"

[ -f "$LOCK" ] || { echo "找不到锁定表 $LOCK" >&2; exit 1; }

MANIFEST_URL="https://github.com/OnePlusOSS/kernel_manifest"
MANIFEST_BRANCH=""
MANIFEST_FILE=""
paths=(); shas=()

while IFS= read -r line; do
  case "$line" in ''|'#'*) continue ;; esac
  case "$line" in
    manifest_url=*)    MANIFEST_URL="${line#*=}" ;;
    manifest_branch=*) MANIFEST_BRANCH="${line#*=}" ;;
    manifest_file=*)   MANIFEST_FILE="${line#*=}" ;;
    *'|'*)             paths+=("${line%%|*}"); shas+=("${line##*|}") ;;
  esac
done < "$LOCK"

echo "锁定表: $(basename "$LOCK")"
echo "  manifest: $MANIFEST_URL -b $MANIFEST_BRANCH -m $MANIFEST_FILE"
echo "  项目数:   ${#paths[@]}"

check_all() {
  local i bad=0
  for i in "${!paths[@]}"; do
    local p="${paths[$i]}" want="${shas[$i]}" have
    have=$(git -C "$p" rev-parse HEAD 2>/dev/null || echo "MISSING")
    if [ "$have" != "$want" ]; then
      printf '  ! %s\n      want %s\n      have %s\n' "$p" "$want" "$have"
      bad=$((bad + 1))
    fi
  done
  echo "  校验: $(( ${#paths[@]} - bad ))/${#paths[@]} 个提交匹配"
}

if [ "$MODE" = "verify" ]; then
  check_all
  exit 0
fi

mkdir -p "$DEST"
cd "$DEST"
export PATH="$HOME/bin:$PATH"

if [ ! -d .repo ]; then
  repo init -u "$MANIFEST_URL" -b "$MANIFEST_BRANCH" -m "$MANIFEST_FILE" \
       --depth=1 --no-clone-bundle
fi
repo sync -c -j4 --no-tags --no-clone-bundle --force-sync --optimized-fetch

for i in "${!paths[@]}"; do
  p="${paths[$i]}"; want="${shas[$i]}"
  have=$(git -C "$p" rev-parse HEAD 2>/dev/null || echo "")
  [ "$have" = "$want" ] && continue
  echo "  检出 $p -> $want"
  if ! git -C "$p" checkout -q "$want" 2>/dev/null; then
    # 浅克隆里没有该提交时，单独加深再取
    git -C "$p" fetch -q --depth=200 origin "$want" 2>/dev/null \
      || git -C "$p" fetch -q --unshallow 2>/dev/null || true
    git -C "$p" checkout -q "$want" || echo "  ! $p 无法检出 $want" >&2
  fi
done

echo "完成："
check_all
exit 0
