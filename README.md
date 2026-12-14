# OnePlus 12 内核 GitHub 云编译

用 GitHub Actions 托管 runner 编 OnePlus 开源内核（`OnePlusOSS/kernel_manifest`），产物回传 artifact。
源码在 runner 上临时 `repo sync`（约 12 GB），跑完即销毁，不在仓库里存源码。

## 当前状态

- 机型：**OnePlus 12（PJD110）**，OOS 15.0.0.860(CN01)，`AP3A.240617.008`
- 源码：`oneplus/sm8650` + `oneplus_12_v.xml`，内核 6.1.118，clang r487747c
- 官方镜像已分析：boot 只有 kernel（ramdisk 0 字节），通用 ramdisk 在 init_boot，vendor_boot 内含 456 个 `.ko` + dtb 4 MB
- 默认参数已按本机填好，可直接 Run workflow

## 目录结构

```
.github/workflows/build-kernel.yml   # 主流程
scripts/apply-config.sh              # 把自定义配置注入源码树
config/fragment.config               # ★ 平时改配置就改这里
config/defconfig.arm64               # 可选：整份替换 defconfig（优先级更高）
patches/*.patch                      # 可选：任意补丁（可改驱动代码、Kconfig）
boot/original_boot.img               # 可选：原机 boot.img，用于重打包
```

## 改配置的三种方式

1. **fragment（最常用）**：编辑 `config/fragment.config`，`CONFIG_XXX=y` 一行一个。脚本自动定位构建真正用的 defconfig（OnePlus 12 是 `msm-kernel/arch/arm64/configs/vendor/pineapple_GKI.config`）再合并。
2. **整份 defconfig**：放成 `config/defconfig.arm64`，直接覆盖上面那个文件。适合大规模翻配置。
3. **打补丁**：`patches/xxx.patch`（相对 `kernel_platform/msm-kernel` 或 `kernel_platform/common` 的 `a/ b/` 路径），可改驱动、Kconfig、defconfig 任意内容。

改完 push 到 `config/` 或 `patches/` 会自动触发；也可以在 Actions 页面手动 Run workflow 并临时改参数。

## 产物

- `kernel_platform/out/msm-kernel-<platform>-<variant>/dist/` 下的 `Image`、`dtbo.img`、各分区镜像和 `.ko`
- 完整编译日志
- `package` 选项：
  - `images`（默认）：只出镜像和日志
  - `bootimg`：用官方脚本把「新 kernel + 原机 ramdisk」重组成 boot.img，需先把原机 boot.img 放到 `boot/original_boot.img`
  - `anykernel`（实验性）：把 `Image` 塞进 AnyKernel3 打 zip，只换 boot 里的 kernel，`vendor_boot` / `vendor_dlkm` 里的模块不会跟着换

## 三个必须知道的坑

1. **磁盘**：托管 runner 根分区只有约 14 GB 可用，`/mnt` 有 75 GB。workflow 已把工作区建在 `/mnt/kp`，别改回 `$GITHUB_WORKSPACE`，否则 sync 到一半就 “No space left on device”。
2. **签名**：官方 boot.img 是 OPPO 发布私钥（SHA256_RSA4096）签名，伪造不了。未签名镜像只能在解锁并关闭校验的机器上刷，或自建 key 重签 + 配套 vbmeta。
3. **vermagic**：官方版本串带 `-o-g06ac81e30674`（git describe 后缀）。`--depth=1` 克隆没有 tag，编出来的后缀会变，于是 `vermagic` 不同，vendor_boot 里 456 个官方 `.ko` 会全部加载失败 —— 动了影响模块的配置就必须连自编模块一起刷。

## 首次验证建议

1. 先跑 `images`，确认能编过、拿到 `Image`
2. 用本地 `repack_boot.sh`（见随附分析）打一个未签名 boot，`fastboot boot` 不落盘试启动
3. 确认无误再考虑整套替换
