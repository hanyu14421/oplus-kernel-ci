# OnePlus 12 内核 GitHub 云编译（Droidspaces + NTsync）

在 GitHub Actions 托管 runner 上编 OnePlus 开源内核，产物回传 artifact。
源码在 runner 上临时 `repo sync`（约 12 GB），跑完即销毁。

## 当前配置

| 项 | 值 |
|---|---|
| 机型 | OnePlus 12（PJD110 / OP5929L1），OOS 15.0.0.860(CN01) |
| manifest | `hanyu14421/kernel_manifest`（fork，三个内核项目指向自己）|
| 源码 | `oneplus/sm8650` + `oneplus_12_v.xml`，内核 6.1.118，clang r487747c |
| 补丁 | Droidspaces 官方补丁集（钉 commit `dc0f76b`）|
| 配置 | 21 项，见 `config/fragment.config` |
| 目标 defconfig | `msm-kernel/arch/arm64/configs/vendor/pineapple_GKI.config` |

fork 布局与“改了代码怎么进 CI”见 `docs/fork.md`。

## 补丁（自动拉取，不在仓库里存副本）

`scripts/fetch-patches.sh` 从 Goldzxcbug/Droidspaces_Kernel_patch 按钉死 SHA 取 6 个补丁：

| 文件 | 作用 |
|---|---|
| 01-disable-crc-checks-for-lkms | 忽略模块 symbol CRC 不匹配 |
| 02-cgroup-file-prefix | 恢复 cgroup 文件名前缀 |
| 03-sysvipc-task-struct-abi | SYSVIPC 字段进 Android ABI padding |
| 04-ntsync-core | NTsync 核心实现 |
| 05-ntsync-kconfig-6.1 | NTsync Kconfig/Makefile（Android 14 / 6.1）|
| 06-rtmutex-cve-2026-43499 | USER_NS 提权漏洞修复 |

**本地已实测**：六个补丁在 `oneplus/sm8650` 源码树上全部 `git apply` 成功；21 项配置合并后过 `olddefconfig` 无一项被依赖关系丢弃。

## 改配置

1. **fragment（常用）**：编辑 `config/fragment.config`，一行一个 `CONFIG_XXX=y`
2. **整份 defconfig**：放成 `config/defconfig.arm64`，直接覆盖目标文件
3. **自己的补丁**：放 `patches/*.patch`（相对仓库根、带 `a/ b/` 前缀）
4. **直接改源码**：在 fork 里改并推分支，再改 fork manifest 的 revision

改完 push 就会自动触发；也可在 Actions 页手动 Run workflow。

## 产物

- `dist/` 下的 `Image`、`dtbo.img`、`Image.lz4-dtb`、各分区镜像和 `.ko`
- 完整编译日志
- `package`：`images`（默认）/ `bootimg`（需先把原机 boot.img 放 `boot/original_boot.img`）/ `anykernel`（实验性）

## 四个必须知道的坑

1. **磁盘**：runner 根分区只有约 14 GB，`/mnt` 有 75 GB；工作区建在 `/mnt/kp`，别改回 `$GITHUB_WORKSPACE`。
2. **签名**：官方 boot.img 是 OPPO 发布私钥（SHA256_RSA4096），伪造不了；未签名镜像只能在解锁并关闭校验的机器上刷。
3. **vermagic**：官方版本串带 `-o-g06ac81e30674`（git describe 后缀），`--depth=1` 克隆没 tag，编出来的后缀会变 → 官方 `vendor_boot` 里 456 个 `.ko` 会加载失败。补丁 01 只忽略 symbol CRC，不解决 vermagic，两者都要考虑。
4. **KMI**：上了 SYSVIPC/USER_NS 后会改变部分内核 ABI，补丁 03 用 Android 保留字段规避；但仍建议首次先用 `fastboot boot` 不落盘试启动，别直接 flash。

## 首次验证流程

1. Run workflow（默认参数）→ 等待 40–90 分钟
2. 下载 artifact，确认 `dist/Image` 存在
3. 本地用 `repack_boot.sh` 打未签名 boot，`fastboot boot boot.img` 试启动
4. 能开机后，进系统跑 Droidspaces 检查项，再考虑持久化
