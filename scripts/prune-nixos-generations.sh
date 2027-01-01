#!/usr/bin/env bash
# 清理 NixOS 系统代：只保留最新 N 个（默认 3），并清掉指向被删代的启动项，最后跑普通 GC。
# 用法：./prune-nixos-generations.sh [--keep N] [--dry-run] [--no-gc]
# 普通用户运行即可，脚本内部用 sudo（会交互式问密码）。
set -euo pipefail

KEEP=3
DRY=0
GC=1

while [ $# -gt 0 ]; do
  case "$1" in
    -n|--keep) KEEP="$2"; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    --no-gc) GC=0; shift ;;
    -h|--help) sed -n '2,5p' "$0"; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

PROFILE=/nix/var/nix/profiles/system
ENTRY_DIR=/boot/loader/entries
LOADER_CONF=/boot/loader/loader.conf

# 直接读 profile 目录（普通用户无权给 system.lock 加锁，nix-env 会报 Permission denied）
mapfile -t GENS < <(ls -1 "$(dirname "$PROFILE")" | sed -n "s/^$(basename "$PROFILE")-\([0-9]\+\)-link$/\1/p" | sort -n)
if [ "${#GENS[@]}" -eq 0 ]; then
  echo "没找到任何系统代" >&2
  exit 1
fi
if [ "${#GENS[@]}" -le "$KEEP" ]; then
  echo "只有 ${#GENS[@]} 代（${GENS[*]}），无需清理。"
  exit 0
fi

KEEP_GENS=("${GENS[@]: -$KEEP}")
DROP_GENS=("${GENS[@]:0:${#GENS[@]}-$KEEP}")
echo "现有代: ${GENS[*]}"
echo "保留:   ${KEEP_GENS[*]}"
echo "删除:   ${DROP_GENS[*]}"
echo

# 默认启动项（loader.conf 的 default）必须指向保留的代
DEFAULT_ENTRY=$(awk '$1=="default"{print $2}' "$LOADER_CONF" 2>/dev/null || true)
DEFAULT_INIT=""
if [ -n "$DEFAULT_ENTRY" ] && [ -f "$ENTRY_DIR/$DEFAULT_ENTRY" ]; then
  DEFAULT_INIT=$(grep -o 'init=[^ ]*' "$ENTRY_DIR/$DEFAULT_ENTRY" | head -1 | cut -d= -f2 || true)
fi

# 找出指向被删代的启动项（本机是 nixos-<hash>.conf）
DROP_CONF=()
for g in "${DROP_GENS[@]}"; do
  tgt=$(readlink -f "$PROFILE-$g-link" || true)
  init="$tgt/init"
  if [ -n "$DEFAULT_INIT" ] && [ "$init" = "$DEFAULT_INIT" ]; then
    echo "拒绝：默认启动项 $DEFAULT_ENTRY 指向要删的第 $g 代（$tgt）" >&2
    exit 1
  fi
  for f in "$ENTRY_DIR"/nixos-*.conf; do
    [ -f "$f" ] || continue
    if grep -q "init=$init" "$f"; then
      DROP_CONF+=("$f")
    fi
  done
done
# 去重
if [ "${#DROP_CONF[@]}" -gt 0 ]; then
  mapfile -t DROP_CONF < <(printf '%s\n' "${DROP_CONF[@]}" | sort -u)
fi

echo "将删除启动项: ${DROP_CONF[*]:-无}"
echo

if [ "$DRY" = 1 ]; then
  echo "[dry-run] 会执行：sudo nix-env -p $PROFILE --delete-generations ${DROP_GENS[*]}"
  [ "${#DROP_CONF[@]}" -gt 0 ] && echo "[dry-run] 会执行：sudo rm -f ${DROP_CONF[*]}"
  [ "$GC" = 1 ] && echo "[dry-run] 会执行：sudo nix-collect-garbage"
  exit 0
fi

read -r -p "确认删除？[y/N] " ans
case "$ans" in y|Y|yes) ;; *) echo "已取消"; exit 0 ;; esac

sudo nix-env -p "$PROFILE" --delete-generations "${DROP_GENS[@]}"
if [ "${#DROP_CONF[@]}" -gt 0 ]; then
  sudo rm -f "${DROP_CONF[@]}"
fi

if [ "$GC" = 1 ]; then
  echo "== 运行 nix-collect-garbage（可能需要几分钟）…"
  sudo nix-collect-garbage
fi

# GC 后兜底：清掉 init 目标已不存在的 NixOS 启动项
for f in "$ENTRY_DIR"/nixos-*.conf; do
  [ -f "$f" ] || continue
  [ "$f" = "$ENTRY_DIR/$DEFAULT_ENTRY" ] && continue
  init=$(grep -o 'init=[^ ]*' "$f" | head -1 | cut -d= -f2 || true)
  if [ -n "$init" ] && [ ! -e "$init" ]; then
    echo "清理失效启动项: $(basename "$f")"
    sudo rm -f "$f"
  fi
done

echo
echo "== 剩余代 =="
sudo nix-env -p "$PROFILE" --list-generations | tail -n "$((KEEP + 1))"
echo "== 启动项 =="
ls -1 "$ENTRY_DIR"
echo "== 空间 =="
df -h /nix /boot; du -sh /nix/store 2>/dev/null || true
