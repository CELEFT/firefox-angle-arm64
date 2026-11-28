# Firefox 161 ARM64 · ANGLE Vulkan + Turnip

面向 **Debian 13 ARM64 / PRoot / Snapdragon 8s Gen 3 / Adreno 735 / Termux:X11** 的
Firefox WebGL ANGLE Vulkan 移植工程。

> **当前状态：移植补丁与 CI 构建流程已实现，ARM64 构建待验证。**
> 补丁会启用 ANGLE Vulkan 构建、隔离 ANGLE EGL Loader，并通过 `MOZ_WEBGL_ANGLE=1`
> 让 WebGL 选择 ANGLE，而不切换 WebRender 的默认原生 EGL。
> `push` 只运行轻量预检；完整构建需要手动触发。

## 目标

- 用 ANGLE 的 Vulkan 后端承载 Firefox WebGL，而不是全局替换系统 EGL。
- Vulkan 调用链保持为：ANGLE → Vulkan Loader → Mesa Turnip → Adreno 735。
- 首阶段保持 WebRender 走 Firefox 原生 EGL 路径，避免把 WebGL 问题扩大成整个浏览器兼容性问题。
- 在真实 ARM64 环境中验证 GLES 2/3、X11 Surface、SwapBuffers 和 WebGL 长时间稳定性。

## 仓库结构

```text
.
├── .github/workflows/
│   └── firefox-angle-arm64.yml   # 预检 + 手动 ARM64 构建
├── docs/
│   ├── firefox-161-angle-vulkan-design.md
│   └── implementation-status.md
├── patches/
│   ├── 0001-angle-linux-vulkan-build.patch
│   ├── 0002-gecko-isolated-angle-loader.patch
│   ├── 0003-webgl-angle-provider.patch
│   └── README.md
├── scripts/
│   ├── preflight.sh              # 仓库完整性检查
│   ├── prepare.sh                # 获取源码、应用补丁、vendoring ANGLE
│   ├── vendor-angle.sh           # 重新生成 Linux ARM64 ANGLE 构建配置
│   ├── build.sh                  # mach 构建
│   ├── package.sh                # 打包构建产物
│   └── verify-angle.sh           # 静态检查 ANGLE 运行库
├── mozconfig
└── README.md
```

## 当前完成度

| 项目 | 状态 |
|---|---|
| 架构与移植方案 | ✅ 已整理 |
| 仓库结构与构建脚本 | ✅ 已建立 |
| CI 预检 | ✅ 已建立 |
| Firefox/ANGLE 补丁 | ✅ 已实现，待构建验证 |
| `FIREFOX_161_0_RELEASE` 标签核验 | ✅ hg.mozilla.org 已确认 |
| ANGLE Linux ARM64 Vulkan 构建配置 | ✅ 由 vendoring 自动生成 |
| ARM64 完整构建 | ⏳ 待 CI 验证 |
| 真机 ANGLE/WebGL 验证 | ❌ 未运行 |

详见 [docs/implementation-status.md](docs/implementation-status.md)。

## 本地检查

```bash
./scripts/preflight.sh
```

构建前检查会更严格：没有 `patches/*.patch` 时会直接失败，避免把普通 Firefox 构建误认为
ANGLE 移植构建。

```bash
./scripts/preflight.sh --for-build
```

## 手动构建

执行：

```bash
export FIREFOX_TAG=FIREFOX_161_0_RELEASE
./scripts/prepare.sh   # 获取源码、应用补丁并执行 mach vendor
./scripts/build.sh
./scripts/package.sh
./scripts/verify-angle.sh firefox-src/obj-arm64/dist
```

`prepare.sh` 会解析 `gfx/angle/moz.yaml` 中的固定 revision，重新执行 ANGLE vendoring，
为 Linux ARM64 + X11 生成 `libEGL_angle.so` / `libGLESv2_angle.so` 的构建图。
vendoring 同时拉取 `VulkanMemoryAllocator` 依赖；Vulkan Loader 使用目标系统已有的
`libvulkan.so.1`，只补一个 GN 生成阶段所需的 loader target 占位。
CI 通过 `scripts/install-gn.sh` 下载并校验固定版本的 ARM64 GN。
Ubuntu 24.04 自带的 GN 1000 太旧，无法解析 Firefox 161 所 vendoring 的
Chromium build 文件。ANGLE vendoring 补丁 `0020` 同时保留旧 allowlist 变量名兼容。

产物位于 `artifacts/`。执行环境应为本机或 CI 的 **ARM64 Linux**；不建议使用 QEMU 完成
整个 Firefox 构建。

解包后请通过启动器运行：

```bash
./firefox/firefox-angle
```

启动器设置：

```bash
MOZ_WEBGL_ANGLE=1
ANGLE_DEFAULT_PLATFORM=vulkan
LD_LIBRARY_PATH=<firefox目录>:$LD_LIBRARY_PATH
```

WebRender 仍使用 Firefox 默认的原生 EGL 路径。

## GitHub Actions

工作流：`.github/workflows/firefox-angle-arm64.yml`

- `push` / `pull_request`：只运行 `preflight`，验证脚本、配置和 YAML。
- `workflow_dispatch` 且 `run_build=true`：在 `ubuntu-24.04-arm` 上执行完整构建。
- 构建任务会先检查补丁和 Linux ANGLE 构建配置。
- `prepare.sh` 在构建前重新 vendoring ANGLE，并验证生成的 `libEGL_gn` /
  `libGLESv2_gn` 包含 Linux 条件与 `_angle` 命名。
- 构建通过后会打包 `artifacts/*.tar.xz` 并上传，保留 14 天。

补丁就绪后，可手动触发：

```bash
gh workflow run firefox-angle-arm64.yml \
  -f firefox_tag=FIREFOX_161_0_RELEASE \
  -f build_jobs=4 \
  -f run_build=true
```

本轮补丁基于 hg.mozilla.org 上 `FIREFOX_161_0_RELEASE`
（`b00bde68873aedb80bea5c3ff8eba8344b50d3b4`）的以下文件制作：

```text
gfx/angle/gn-configs/angle.json
gfx/angle/moz.yaml
dom/canvas/WebGLContext.cpp
gfx/gl/GLContextProviderEGL.cpp
gfx/gl/GLLibraryEGL.cpp
gfx/gl/GLLibraryEGL.h
```

构建成功后仍必须在真机上检查 `about:support`、WebGL Renderer 和 Aquarium 稳定性。

## 重要边界

ANGLE 只负责 WebGL 并不会自动修复 WebRender 合成路径。即使 Aquarium 测试通过，也必须
单独检查 Firefox 窗口是否仍存在闪烁、撕裂或 compositor 崩溃。

完整方案见
[docs/firefox-161-angle-vulkan-design.md](docs/firefox-161-angle-vulkan-design.md)。
