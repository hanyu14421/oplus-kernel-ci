# 补丁目录

把 `*.patch` 放这里，`scripts/apply-config.sh` 会按文件名顺序 `git apply`。

- 路径要相对仓库根，即 `kernel_platform/msm-kernel/` 或 `kernel_platform/common/` 的 `a/ b/` 前缀
- 生成方式：在源码树改完 `git diff > xxx.patch`
- 打不上的补丁会直接让构建失败（不会静默跳过），避免“配置没生效但构建成功”
- 补丁是在干净 sync 后应用的，不要先把改动提交进源码仓库
