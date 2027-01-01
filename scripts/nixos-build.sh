#!/usr/bin/env bash
# 构建 NixOS 配置（/etc/nixos flake）。
# 默认只 build（验证并对比差异，不生效），加 --switch 才真正切换。
# 用法：nixos-build.sh [--switch|-s] [--host 主机] [--check] [--no-proxy]
set -euo pipefail

FLAKE=/etc/nixos
# 注意：内核/systemd 会把主机名里的下划线去掉（/etc/hostname 是 nixos_nuc，uname -n 是 nixosnuc），
# 所以主机名以 /etc/hostname 为准。
HOST=$(cat /etc/hostname 2>/dev/null || hostname)
ACTION=build
CHECK=0
USE_PROXY=1
PROXY=http://127.0.0.1:7890
OUTDIR=${OUTDIR:-$HOME/build}

while [ $# -gt 0 ]; do
  case "$1" in
    -s|--switch) ACTION=switch; shift ;;
    -H|--host) HOST="$2"; shift 2 ;;
    --check) CHECK=1; shift ;;
    --no-proxy) USE_PROXY=0; shift ;;
    -h|--help) sed -n '2,3p' "$0"; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

if [ ! -d "$FLAKE" ]; then
  echo "找不到 $FLAKE" >&2
  exit 1
fi

# 主机名必须在 flake.nix 里有对应的 nixosConfigurations.<host>
if ! grep -qE "^[[:space:]]*$HOST[[:space:]]*=" "$FLAKE/flake.nix"; then
  echo "flake.nix 里没有主机 $HOST，可用：$(grep -oE '^[[:space:]]+nixos_[a-z]+' "$FLAKE/flake.nix" | tr -d ' ' | tr '\n' ' ')" >&2
  exit 2
fi

# 代理：nix-daemon 不受客户端环境变量影响（那是 release 升级时的大下载），
# 但 flake 输入解包、drvPath 求值等在客户端做，仍需代理才能访问 github。
if [ "$USE_PROXY" = 1 ]; then
  if (exec 3<>/dev/tcp/127.0.0.1/7890) 2>/dev/null; then
    export HTTPS_PROXY=$PROXY HTTP_PROXY=$PROXY ALL_PROXY=socks5://127.0.0.1:7891
    echo "代理: $PROXY"
  else
    echo "警告: 127.0.0.1:7890 未监听（mihomo 没启动？），直连 github 可能超时" >&2
  fi
fi

# flake 输入是 git 树：未 git add 的新文件对求值器不存在
UNTRACKED=$(git -C "$FLAKE" status --porcelain --untracked-files=normal 2>/dev/null | grep '^??' || true)
if [ -n "$UNTRACKED" ]; then
  echo "警告: 以下新文件还没 git add，flake 求值看不到它们：" >&2
  echo "$UNTRACKED" >&2
fi

if [ "$CHECK" = 1 ]; then
  echo "== 先求值 drvPath（只验证能 evaluate，不构建）"
  nix eval --raw "$FLAKE#nixosConfigurations.$HOST.config.system.build.toplevel.drvPath"
  echo
fi

mkdir -p "$OUTDIR"
cd "$OUTDIR"

if [ "$ACTION" = "switch" ]; then
  echo "== nixos-rebuild switch --flake $FLAKE#$HOST"
  # 代理显式传给 sudo 内层，因为 sudo 默认清环境
  if [ "$USE_PROXY" = 1 ] && [ -n "${HTTPS_PROXY:-}" ]; then
    sudo env HTTPS_PROXY="$HTTPS_PROXY" HTTP_PROXY="$HTTP_PROXY" ALL_PROXY="$ALL_PROXY" \
      nixos-rebuild switch --flake "$FLAKE#$HOST"
  else
    sudo nixos-rebuild switch --flake "$FLAKE#$HOST"
  fi
  echo
  echo "== 已切换到 /run/current-system"
  readlink -f /run/current-system
  echo "== 剩余代"
  sudo nix-env -p /nix/var/nix/profiles/system --list-generations | tail -n 5
else
  echo "== nixos-rebuild build --flake $FLAKE#$HOST（不生效）"
  nixos-rebuild build --flake "$FLAKE#$HOST"
  echo
  echo "== 与当前系统的差异（nix store diff-closures）"
  nix store diff-closures /run/current-system "$OUTDIR/result" || true
  echo
  echo "结果软链: $OUTDIR/result"
  echo "确认无误后运行：nixos-build.sh --switch"
fi
