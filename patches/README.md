# 补丁目录

这里可以放自己的 `*.patch`，`scripts/apply-config.sh` 会按文件名顺序 `git apply`。

- 路径相对仓库根（`kernel_platform/msm-kernel/` 或 `kernel_platform/common/`，带 `a/ b/` 前缀）
- 生成方式：源码树改完 `git diff > xxx.patch`
- 打不上会直接让构建失败（不静默跳过）
- 构建是在干净 sync 后应用的，别先把改动提交进源码仓库

## Droidspaces 补丁不在这里

Droidspaces / NTsync / cgroup 那七个补丁由 `scripts/fetch-patches.sh` 从
[Goldzxcbug/Droidspaces_Kernel_patch](https://github.com/Goldzxcbug/Droidspaces_Kernel_patch)
拉取，版本钉在 commit `dc0f76b`，逐个校验 SHA256，不在本目录存副本。

| 文件 | 上游路径 | 作用 |
|---|---|---|
| 01-cgroup-file-prefix.patch | `OKI/6.1/02.fix_restore cgroup file prefix handling .patch` | 恢复 cgroup 文件名前缀，容器兼容 |
| 02-posix-mqueue-abi-padding.patch | `OKI/6.1/03.5.15+_use_android_abi_padding_for_posix_mqueue.patch` | `mq_bytes` 借用 `user_struct` 的 `ANDROID_KABI_RESERVE(1)` |
| 03-sysvipc-task-struct-abi.patch | `OKI/6.1/04.sysvipc_task_struct.patch` | SYSVIPC 字段进 `ANDROID_KABI_RESERVE(7)/(8)` |
| 04-ntsync-core.patch | `NTsync/ntsync_base.patch` | NTsync 核心实现（新建 `drivers/misc/ntsync.c` + uapi 头） |
| 05-ntsync-kconfig-6.1.patch | `NTsync/ntsync_compat_android14-6.1.patch` | NTsync 的 Kconfig/Makefile 接入（Android 14 / 6.1） |
| 06-rtmutex-cve-2026-43499.patch | `CVE-UserNS/cve-2026-43499-rtmutex-6.1.patch` | `remove_waiter()` 锁错 owner 的提权修复 |
| 07-cgroup-limits-kabi.patch | `cgroup_limits/fix_cgroup_limits_kabi_6.1.141.patch` | CGROUP_PIDS / CFS_BANDWIDTH 的 KMI 兼容实现（小米 Pad 6 Max 内核提炼） |

## 刻意不打的补丁

| 补丁 | 原因 |
|---|---|
| `OKI/6.1/01.6.1+_disable_crc_checks_for_lkms.patch` | 强关 symbol CRC 校验。我们的补丁全部保持结构体布局零变化，genksyms 算出的 CRC 与原厂一致，不需要关校验 |
| `common/droidspaces/0001-Guard-USER_NS-for-non-root-users.patch` | 给 userns 加 `CAP_SYS_ADMIN` 门槛，会堵死非 root 用户跑 rootless 容器 |
| `common/IPv6_NAT_FIX.patch` | 只改 `/proc/config.gz` 里 `CONFIG_IP6_NF_NAT` 的显示值，内核行为不变，纯属障眼法 |
| `common/droidspaces/0001-Return-ghost-task-*.patch` | 容器场景防 `oplus_bsp_midas` 开机崩的护栏，暂未复现问题，留着以后二分用 |

## 为什么 07 必须有（不是可选优化）

原厂 KMI 是在 `CONFIG_CGROUP_PIDS=n`、`CONFIG_CFS_BANDWIDTH=n` 下冻结的
（可在官方 `Image` 里验证：`pids.max` / `pids.current` / `cpu.max` / `cpu.cfs_quota_us`
四个字符串出现次数均为 0）。直接在 `.config` 里打开这两项会让
`cgroup`、`css_set`、`cgroup_root`、`cfs_rq`、`task_group`、`rq` 的尺寸/偏移变化，
导出符号 CRC 随之改变，厂商预编译模块拒绝加载 → bootloop。

打上 07 之后，在上述原厂配置下 `clang -Xclang -fdump-record-layouts` 的输出
**逐字节一致**，CRC 不变，所以 01 那个强关校验的补丁也不需要了。
