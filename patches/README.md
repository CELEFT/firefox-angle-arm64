# 补丁目录

构建工作流在 `patches/*.patch` 为空时会主动拒绝完整构建。

当前补丁按文件名排序后依次以 `patch --fuzz=0 -p1` 应用：

```text
0001-angle-linux-vulkan-build.patch
0002-gecko-isolated-angle-loader.patch
0003-webgl-angle-provider.patch
```

`0001` 还会新增 `gfx/angle/patches/0019-angle-linux-shared-library-suffix.patch`。
该补丁在 ANGLE vendoring 时生效，使 Linux 构建产物使用
`libEGL_angle.so` / `libGLESv2_angle.so`，避免覆盖系统 EGL/GLESv2。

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
