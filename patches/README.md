# 补丁目录

这里可以放自己的 `*.patch`，`scripts/apply-config.sh` 会按文件名顺序 `git apply`。

- 路径相对仓库根（`kernel_platform/msm-kernel/` 或 `kernel_platform/common/`，带 `a/ b/` 前缀）
- 生成方式：源码树改完 `git diff > xxx.patch`
- 打不上会直接让构建失败（不静默跳过）
- 构建是在干净 sync 后应用的，别先把改动提交进源码仓库

## Droidspaces 补丁不在这里

Droidspaces / NTsync 那六个补丁由 `scripts/fetch-patches.sh` 从
[Goldzxcbug/Droidspaces_Kernel_patch](https://github.com/Goldzxcbug/Droidspaces_Kernel_patch)
拉取，版本钉在 commit `dc0f76b`，不在本目录存副本。

| 文件 | 作用 |
|---|---|
| 01-disable-crc-checks-for-lkms.patch | 忽略模块 symbol CRC 不匹配（自编内核 + 官方 LKM） |
| 02-cgroup-file-prefix.patch | 恢复 cgroup 文件名前缀，容器兼容 |
| 03-sysvipc-task-struct-abi.patch | SYSVIPC 字段塞进 Android ABI padding，不破坏 KMI |
| 04-ntsync-core.patch | NTsync 核心实现 |
| 05-ntsync-kconfig-6.1.patch | NTsync 的 Kconfig/Makefile（Android 14 / 6.1） |
| 06-rtmutex-cve-2026-43499.patch | USER_NS 提权漏洞修复 |
