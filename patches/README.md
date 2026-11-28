# 补丁目录

构建工作流在 `patches/*.patch` 为空时会主动拒绝完整构建。

补丁按文件名排序后依次以 `patch --fuzz=0 -p1` 应用。建议命名：

```text
0001-angle-linux-arm64-gn.patch
0002-gecko-angle-loader.patch
0003-webgl-angle-provider.patch
0004-about-support-renderer.patch
```

每个补丁必须包含：

- 目标文件路径（标准 unified diff，可由 `patch -p1` 应用）。
- 对应 Firefox 源码标签或 commit 的说明。
- 修改原因和验证方式。
- 不包含生成二进制、构建目录或无关格式化改动。

提交补丁前至少执行：

```bash
./scripts/preflight.sh --for-build
```

完整构建会再次校验补丁存在性；补丁能否无冲突应用则由 `scripts/prepare.sh` 在源码树上验证。
