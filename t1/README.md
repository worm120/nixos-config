# T1（iBridge）相关资产的归置

这台机器（MacBookPro14,3，iBridge `05ac:8600`）为触摸条/固件做的事，文件分两处：

- **`/etc/nixos/`**：配置、脚本、文档、驱动源码 → 进 git，可复现
- **`/var/lib/macbook-t1/`**：大件与机器私有数据 → 不进 git，容器目录而已

## /etc/nixos

```
apple-touchbar.nix              触摸条服务 + environment.etc（NixOS 模块）
apple-touchbar/                 驱动：src/ 源码、build.sh、0001-kernel-7.x.patch、两个 .ko、README.md
t1/README.md                    本文件
t1/t1-shell.nix                 t1-revive 的构建 devshell（autoconf/libtatsu/libplist…）
t1/touchbar-recovery.md         固件恢复全程记录（t1-revive 实操 + 备份校验和）
```

## /var/lib/macbook-t1

| 路径 | 是什么 | 多大 |
|---|---|---|
| `kernel-build-tree-7.2.6/` | 内核 7.2.6 的「配好的」构建树，编 apple-ibridge 用（`apple-touchbar/build.sh <tree>/lib/modules/$(uname -r)/build`） | 712M |
| `t1-revive/` | 固件恢复工具（源码 + 已构建的 `prefix/bin`） | 84M |
| `backups/` | `EFI/APPLE` 与 T1 固件的离线 tar（Apple 停签后唯一的救命副本） | 30M |
| `certs/` | Apple TSS 证书链 bundle（`gs.apple.com` 走直连时要自带） | 0.5M |

## 为什么这么分

- 内核构建树 712M、t1-revive 84M：git 里放二进制/第三方树没意义，但删了要重新下载
  （cache.nixos.org 直连 ~40 KB/s，拉 242 MiB 要一小时）。
- `backups/` 是机器私有数据（含 FDRData 可能），不进仓库、也不发到任何地方。
- 驱动源码只有 208K，进 git 换来的好处是：内核升级后照着 README 一条命令重编 + 审阅补丁。

## 固件恢复怎么再跑一次

```bash
cd /var/lib/macbook-t1/t1-revive
nix develop --impure -f /etc/nixos/t1/t1-shell.nix -c ./bin/t1-revive status
```

注意事项（`gs.apple.com` 必须直连、acpi_call 要 insmod、ESP 备份先做）见
`/etc/nixos/t1/touchbar-recovery.md`，以及 Hermes 的 `apple-t1-macbook-linux` skill。
