# 改用自己的 fork（已配好）

## 现在的 fork 结构

```
hanyu14421/kernel_manifest                              ← manifest 仓库（已改好）
hanyu14421/android_kernel_oneplus_sm8650               ← msm-kernel（主内核代码）
hanyu14421/android_kernel_common_oneplus_sm8650        ← common（GKI 公共部分）
hanyu14421/android_kernel_modules_and_devicetree_oneplus_sm8650  ← vendor / dts
```

其余 14 个项目（clang、ndk、bazel、build-tools、jdk、dtc、mkbootimg…）
全在 CodeLinaro，体积 6.7 GB 且从不改，**没有 fork**，manifest 里继续指向 `git.codelinaro.org`。

## manifest 里改了什么

只改了一行：

```diff
- <remote fetch="https://github.com/OnePlusOSS" name="origin"/>
+ <remote fetch="https://github.com/hanyu14421" name="origin"/>
```

因为三个 fork 保持了**同名**（owner 变了、源码名不变），`<project name=...>` 不用动。

默认分支仍是 `oneplus/sm8650_v_15.0.0_oneplus12`，与官方一致。

## 拉源码

```
repo init -u https://github.com/hanyu14421/kernel_manifest \
     -b oneplus/sm8650 -m oneplus_12_v.xml --depth=1 --no-clone-bundle
repo sync -c -j4 --no-tags --no-clone-bundle --optimized-fetch
```

或直接 `scripts/sync-source.sh source.lock /mnt/kp`（带 SHA 锁定校验）。

## 改内核代码怎么进 CI

1. 在 `kernel_platform/msm-kernel` 里建分支改代码，`git push origin HEAD:droidspaces` 推到自己的 fork
2. 把 fork manifest 里对应 project 的 `revision` 改成 `droidspaces`
3. CI 跑一次即可（它默认就从你的 fork 拉），钉死的 SHA 会在“校验源码版本”那一步列出偏差

## 为什么不存源码副本

- 全树 12 GB（含 prebuilts 6.7 GB），GitHub 单文件 100 MB 硬限、仓库 >1 GB 告警、单次 push >2 GB 易超时
- CI 本身每次 `repo sync`，仓库里存一份不会加速，只会让仓库变成没法 review 的巨型快照
- fork 是**服务器端引用复制**，不占你的带宽，且保留完整历史（这是它比“push 一份源码”强的地方）
