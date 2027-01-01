#!/usr/bin/env bash
# 构建 NixOS 配置（/etc/nixos flake）。默认只 build（验证并对比差异，不生效），加 --switch 才真正切换。
set -euo pipefail

usage() {
  cat <<'EOF'
用法：nixos-build.sh [选项]

构建 /etc/nixos 里的 NixOS 配置（flake 就是一个 git 树）。

不加 --switch 时只做验证构建，不动正在运行的系统：
  1. nixos-rebuild build --flake /etc/nixos#<host>
  2. 产物软链到 $OUTDIR/result（默认 ~/build/result）
  3. nix store diff-closures /run/current-system $OUTDIR/result
     → 列出这次改动到底换了哪些包（版本变化/新增/删除）

选项：
  -s, --switch        真正切换：sudo nixos-rebuild switch --flake /etc/nixos#<host>
                      切换后打印 /run/current-system 指向和最后 5 个系统代
  -H, --host <主机>   要构建的 flake 主机名，默认从 /etc/hostname 读
                      （内核/systemd 会吃掉下划线：/etc/hostname 是 nixos_nuc，
                        uname -n 却是 nixosnuc，所以不取 uname）
                      当前 flake 里有：nixos_nuc / nixos_zn / nixos_mbp
      --check         构建前先单独跑一次 nix eval --raw ...toplevel.drvPath，
                      只验证能不能求值（语法/选项写错在这一步就暴露，比整轮构建快）
      --no-proxy      不设代理。默认会探测 127.0.0.1:7890，通了就 export 三个代理变量。
                      注意下载/构建是 nix-daemon 做的，客户端代理只管 flake 输入解包和求值。
  -h, --help          显示本帮助

环境变量：
  OUTDIR              result 软链放哪，默认 ~/build

运行时会主动提醒两件事：
  * 127.0.0.1:7890 没监听（mihomo 没起？）→ 警告，直连 github 拉 flake 输入会超时
  * /etc/nixos 里有未 git add 的新文件 → 警告，flake 是 git 树，求值器看不到未追踪文件

例子：
  nixos-build.sh                    # 验证当前主机的配置并看差异
  nixos-build.sh --check            # 只求值 drvPath，不构建
  nixos-build.sh --switch           # 构建并切换生效
  nixos-build.sh --host nixos_zn    # 构建别的主机（在对应机器上）
  nixos-build.sh --no-proxy         # 强制直连
  OUTDIR=/tmp/b nixos-build.sh      # result 放到 /tmp/b/result

退出码：0 成功；1 找不到 /etc/nixos；2 参数错误或主机名不在 flake.nix 里；
        其余为 nix / nixos-rebuild 自身的非零退出码
EOF
}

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
    -H|--host) [ $# -ge 2 ] || { echo "--host 需要一个主机名" >&2; exit 2; }; HOST="$2"; shift 2 ;;
    --check) CHECK=1; shift ;;
    --no-proxy) USE_PROXY=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "未知参数: $1（--help 看用法）" >&2; exit 2 ;;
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
