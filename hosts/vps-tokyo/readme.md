# vps-tokyo（Vultr 东京代理 VPS）

## 现状

- 实例 IP / id 不入库，见本机 `~/net.md` 的 ZN-TYO 段
- 套餐：Vultr `vc2-1c-1gb`（1 vCPU / 1 GB / 25 GB SSD，$5/mo），region nrt（东京 Ebara）
- 系统：NixOS 26.11，flake host `vps-tokyo`，systemd-boot，磁盘 512M ESP + 24.5G root（/dev/vda）
- Xray：1.8.24（pkgs/xray-1.8.24.nix，不能升级到 26.x，mihomo REALITY 握手不兼容），active 监听 443，BBR 开启
- Xray 配置：`/var/lib/xray/config.json`（root 0600，不在 git / nix store；本机备份 `~/.config/xray-backup/config.json`）

## SSH

- 仅密钥登录：`PermitRootLogin prohibit-password`、`PasswordAuthentication no`、`KbdInteractiveAuthentication no`
- 允许的密钥是本机 `~/.ssh/id_ed25519`；其他机器要登录，先把公钥追加到 `/root/.ssh/authorized_keys`

## Vultr API key

- 之前用的 API key 已撤销（2026-12-31），不要再使用旧 key。
- 以后需要用 API 做快照/换机时，去 Vultr 面板 Account → API 新建一个，用完再撤销。

## IP 被封需要换机器

不用重装 NixOS，直接快照换机（当前 25G 盘与 $5 的 25G 套餐一致，可快照还原）：

1. Vultr 面板给当前实例创建 Snapshot（按存储计费，约 $0.05/GB/月，换完删掉）。
2. 新建实例：可选东京/大阪/首尔，套餐仍选 `vc2-1c-1gb`（盘 >= 25G），Image 选该 Snapshot。启动后拿到新 IP；NixOS、xray 配置、`/var/lib/xray/config.json` 都在快照里。
3. 新机 SSH 验证 `systemctl is-active xray` 和 443 监听正常后，在本机改客户端 IP：
   - `~/.config/clash/config.yaml`
   - `~/Downloads/config-mobile.yaml`
   把旧 IP 全量替换成新 IP，然后 `systemctl --user restart mihomo`，验收：
   - `curl -x http://127.0.0.1:7890 https://ipinfo.io/json` 出口为新 IP
   - `curl -x http://127.0.0.1:7890 -o /dev/null -w '%{http_code}\n' https://www.google.com/generate_204` 返回 204
   - `curl -x socks5h://127.0.0.1:7891 -o /dev/null -w '%{http_code}\n' https://www.google.com/generate_204` 返回 204
   手机端重新导入改好的 `config-mobile.yaml`。
4. 验证通过后 Destroy 旧机、删除快照。
5. 更新 `~/net.md` 的 ZN-TYO 段和本文件里的 IP/实例 id。

## 兜底：Custom ISO 重装

1GB 内存跑不动 nixos-anywhere 的 kexec 安装器。若不能用快照，Vultr 没有 NixOS 公共镜像，需要走 Custom ISO：挂官方 NixOS minimal ISO 启动 live，保留 /nix store、清掉 Ubuntu 残留、chroot 重新激活并装 systemd-boot。完整步骤和坑见 `~/.hermes/skills/devops/vps-xray-reality-deploy/references/nixos-reinstall.md` §7。
