#!/usr/bin/env bash
# 从 src/ 重新编译 apple-ibridge + apple-ib-tb（内核升级后需要重跑一次）。
#
# 用法：./build.sh <内核构建树>/lib/modules/$(uname -r)/build
#   构建树怎么拿到见 README「重新编译」；KDIR 也可以用环境变量给。
#
# 产物：build/*.ko（中间文件，不入库）→ 复制到本目录，覆盖随配置一起管理的那两个 .ko。
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
KDIR=${1:-${KDIR:-}}

if [ -z "$KDIR" ]; then
  echo "需要内核构建树：$0 /path/to/lib/modules/$(uname -r)/build" >&2
  echo "（或 export KDIR=...；构建树要有 include/config/auto.conf 和 scripts/mod/modpost）" >&2
  exit 1
fi
[ -f "$KDIR/include/config/auto.conf" ] && [ -x "$KDIR/scripts/mod/modpost" ] || {
  echo "KDIR 不是『配好的』内核构建树: $KDIR" >&2
  exit 1
}

# CONFIG_DEBUG_INFO_BTF=y：modfinal 阶段会调 pahole，缺了要到 make 最后一步才报错 127
command -v pahole >/dev/null || \
  echo "提示: 没找到 pahole —— BTF 步骤会失败（见 README「重新编译」）" >&2

out="$here/build"
rm -rf "$out"
mkdir -p "$out"

# 只编这两个：applespi 会遮蔽内核 in-tree 版（键盘/触控板在用），apple-ib-als 撞新 IIO API
make -C "$KDIR" M="$here/src" MO="$out" obj-m="apple-ibridge.o apple-ib-tb.o" modules

modinfo "$out/apple-ib-tb.ko" | grep -q "vermagic:[[:space:]]*$(uname -r) " || {
  echo "vermagic 与当前内核 $(uname -r) 不符，加载会被拒" >&2
  exit 1
}

cp "$out/apple-ibridge.ko" "$out/apple-ib-tb.ko" "$here"/
echo "OK: 已更新 $here/apple-ibridge.ko 与 $here/apple-ib-tb.ko"
modinfo "$here/apple-ib-tb.ko" | grep -E "vermagic|filename"
