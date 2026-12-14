# 补丁目录

**Droidspaces 那 7 个补丁已经不在这里，也不在构建时临时打** ——
它们作为一次提交直接落在了源码 fork 里：

- 仓库 `hanyu14421/android_kernel_common_oneplus_sm8650`
- 分支 `oneplus/sm8650_v_15.0.0_oneplus12`
- 提交 `a483ce5d8b62a84affde69f18d2077b981b9d5a7`
- 提交信息：`Droidspaces/NTsync: 应用 7 个 KMI 兼容补丁`

要改补丁内容，直接在那个 fork 里改文件、commit、push 到同名分支即可，CI 下次 sync 就带上。
fork manifest 里 `kernel_platform/common` 的 revision 是分支名（不是固定 commit），所以推上去自动生效。

本目录只用于临时试验：丢一个 `*.patch` 进来，`scripts/apply-config.sh` 会按文件名顺序应用。
路径相对仓库根（`kernel_platform/common/` 或 `kernel_platform/msm-kernel/`，带 `a/ b/` 前缀）。
应用顺序是 **common 优先**，失败再试 msm-kernel；`git apply` 失败会退化到 `-C1`、再退化到 `patch -F3`。
**试验完记得删掉**，别留在仓库里重复打。

## 已经在 fork 里的 7 个补丁（记录用）

上游来源 [Goldzxcbug/Droidspaces_Kernel_patch](https://github.com/Goldzxcbug/Droidspaces_Kernel_patch) @ `dc0f76b`。

| 提交里的改动 | 上游路径 | 作用 |
|---|---|---|
| `kernel/cgroup/cgroup.c` 等 | `OKI/6.1/02.fix_restore cgroup file prefix handling .patch` | 恢复 cgroup 文件名前缀，容器兼容 |
| `include/linux/sched/user.h` | `OKI/6.1/03.5.15+_use_android_abi_padding_for_posix_mqueue.patch` | `mq_bytes` 借用 `user_struct` 的 `ANDROID_KABI_RESERVE(1)` |
| `include/linux/sched.h` | `OKI/6.1/04.sysvipc_task_struct.patch` | SYSVIPC 字段进 `ANDROID_KABI_RESERVE(7)/(8)` |
| `drivers/misc/ntsync.c` 等 | `NTsync/ntsync_base.patch` | NTsync 核心实现 |
| `drivers/misc/Kconfig`、`Makefile` | `NTsync/ntsync_compat_android14-6.1.patch` | NTsync 接入 Android 14 / 6.1 |
| `kernel/locking/rtmutex.c`、`rtmutex_api.c` | `CVE-UserNS/cve-2026-43499-rtmutex-6.1.patch` | `remove_waiter()` 锁错 owner 的提权修复 |
| `cgroup-defs.h`、`cgroup.c`、`sched/*` 等 | `cgroup_limits/fix_cgroup_limits_kabi_6.1.141.patch` | CGROUP_PIDS / CFS_BANDWIDTH 的 KMI 兼容实现 |

共 21 个文件、+1792 / −195 行。

## 刻意没打

| 补丁 | 原因 |
|---|---|
| `OKI/6.1/01.6.1+_disable_crc_checks_for_lkms.patch` | 强关 symbol CRC 校验。补丁全部保持结构体布局零变化，genksyms 算出的 CRC 与原厂一致，不需要关校验 |
| `common/droidspaces/0001-Guard-USER_NS-for-non-root-users.patch` | 给 userns 加 `CAP_SYS_ADMIN` 门槛，会堵死非 root 用户跑 rootless 容器 |
| `common/IPv6_NAT_FIX.patch` | 只改 `/proc/config.gz` 里 `CONFIG_IP6_NF_NAT` 的显示值，内核行为不变 |
| `common/droidspaces/0001-Return-ghost-task-*.patch` | 容器场景防 `oplus_bsp_midas` 开机崩的护栏，暂未复现，留作二分手段 |

## 为什么 cgroup_limits 那个必须有

原厂 KMI 是在 `CONFIG_CGROUP_PIDS=n`、`CONFIG_CFS_BANDWIDTH=n` 下冻结的
（可在官方 `Image` 里验证：`pids.max` / `pids.current` / `cpu.max` / `cpu.cfs_quota_us`
四个字符串出现次数均为 0）。直接在 `.config` 里打开这两项会让
`cgroup`、`css_set`、`cgroup_root`、`cfs_rq`、`task_group`、`rq` 的尺寸/偏移变化，
导出符号 CRC 随之改变，厂商预编译模块拒绝加载 → bootloop。

打上该补丁后，在原厂配置下 `clang -Xclang -fdump-record-layouts` 的输出
**逐字节一致**，CRC 不变，所以那个强关校验的补丁也就不需要了。
