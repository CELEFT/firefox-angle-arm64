# Firefox 161 ARM64 · ANGLE Vulkan + Turnip

面向 **Debian 13 ARM64 / PRoot / Snapdragon 8s Gen 3 / Adreno 735 / Termux:X11** 的
Firefox WebGL ANGLE Vulkan 移植工程。

> **当前状态：设计与 CI 脚手架阶段。**
> 仓库中尚无已验证的 Firefox/ANGLE 补丁，ARM64 构建也尚未执行。
> `push` 只会运行轻量预检；完整构建必须手动触发，并且在补丁缺失时会主动拒绝。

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
│   └── README.md                 # 补丁命名、顺序和验收要求
├── scripts/
│   ├── preflight.sh              # 仓库完整性检查
│   ├── prepare.sh                # 获取 Firefox 源码并应用补丁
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
| Firefox/ANGLE 补丁 | ❌ 尚未实现 |
| `FIREFOX_161_0_RELEASE` 标签核验 | ❌ 尚未执行 |
| ARM64 完整构建 | ❌ 未运行 |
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

先实现并提交补丁，然后执行：

```bash
export FIREFOX_TAG=FIREFOX_161_0_RELEASE
./scripts/prepare.sh
./scripts/build.sh
./scripts/package.sh
./scripts/verify-angle.sh firefox-src/obj-arm64/dist
```

产物位于 `artifacts/`。执行环境应为本机或 CI 的 **ARM64 Linux**；不建议使用 QEMU 完成
整个 Firefox 构建。

## GitHub Actions

工作流：`.github/workflows/firefox-angle-arm64.yml`

- `push` / `pull_request`：只运行 `preflight`，验证脚本、配置和 YAML。
- `workflow_dispatch` 且 `run_build=true`：在 `ubuntu-24.04-arm` 上执行完整构建。
- 构建任务会先检查补丁；当前仓库没有 `patches/*.patch`，因此不会假装构建成功。
- 构建通过后会打包 `artifacts/*.tar.xz` 并上传，保留 14 天。

补丁就绪后，可手动触发：

```bash
gh workflow run firefox-angle-arm64.yml \
  -f firefox_tag=FIREFOX_161_0_RELEASE \
  -f build_jobs=4 \
  -f run_build=true
```

首次完整构建前，需要取得目标 Firefox 源码中的：

```text
gfx/angle/gn-configs/angle.json
gfx/angle/moz.yaml
dom/canvas/WebGLContext.cpp
gfx/gl/GLContextProviderEGL.cpp
```

并据此制作 `0001` 到 `0004` 的补丁集。

## 重要边界

ANGLE 只负责 WebGL 并不会自动修复 WebRender 合成路径。即使 Aquarium 测试通过，也必须
单独检查 Firefox 窗口是否仍存在闪烁、撕裂或 compositor 崩溃。

完整方案见
[docs/firefox-161-angle-vulkan-design.md](docs/firefox-161-angle-vulkan-design.md)。
