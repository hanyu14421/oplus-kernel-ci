# 把原机 boot.img 放这里

文件名必须是 `original_boot.img`，只在 `package: bootimg` 时使用。

## 已实测的 OnePlus 12 参数

| 项 | 值 |
|---|---|
| boot 分区大小 | 201326592（0xC000000） |
| 原始镜像大小 | 35831808 |
| header_version | 4 |
| os_version / patch | 14.0.0 / 2025-09 |
| cmdline | 空 |
| ramdisk | 0 字节（通用 ramdisk 在 init_boot） |

重打包命令：

```
python3 kernel_platform/tools/mkbootimg/mkbootimg.py --header_version 4 \
  --kernel Image --ramdisk empty \
  --os_version 14.0.0 --os_patch_level 2025-09 -o boot.img
```

注意：官方 boot.img 由 OPPO 发布私钥做 AVB（SHA256_RSA4096），无法伪造；未签名镜像只能在已解锁并关闭校验的机器上刷。
