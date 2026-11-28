# 实施状态

## 状态表

| 阶段 | 状态 | 证据 / 说明 |
|---|---|---|
| 架构方案 | 完成 | `docs/firefox-161-angle-vulkan-design.md` |
| 仓库脚手架 | 完成 | `scripts/`、`mozconfig`、工作流 |
| 预检 CI | 完成 | push/PR 只执行轻量检查 |
| Firefox 源码标签核验 | 完成 | hg.mozilla.org 已确认 `FIREFOX_161_0_RELEASE` |
| ANGLE ARM64 GN 配置 | 完成（待构建验证） | `gfx/angle/gn-configs/angle.json` + Linux `_angle` 后缀补丁 |
| Gecko ANGLE EGL Loader 补丁 | 完成（待构建验证） | `0002-gecko-isolated-angle-loader.patch` |
| WebGL ANGLE Provider 补丁 | 完成（待构建验证） | `0003-webgl-angle-provider.patch` |
| ARM64 完整构建 | 待验证 | 通过 GitHub Actions 手动触发 |
| ANGLE EGL/Vulkan 运行验证 | 未开始 | 需要 Adreno 735 + Turnip 真机 |
| WebGL Aquarium 压测 | 未开始 | 目标 10,000 条鱼 / 10 分钟 |
| WebRender 合成验证 | 未开始 | 与 WebGL 路径分离 |

## 已实现的构建路径

1. 三个 Firefox 侧补丁按顺序应用到 `FIREFOX_161_0_RELEASE`。
2. `0001` 加入 Linux `libEGL` GN target，并新增 ANGLE vendoring 补丁，使 Linux
   共享库使用 `_angle` 后缀。
3. `prepare.sh` 执行 `mach vendor`，重新生成 Linux ARM64 + Vulkan 的
   `third_party/angle` moz.build 文件；同时加入 `VulkanMemoryAllocator`
   依赖，并为系统 Vulkan Loader 补 GN target 占位。
4. `0002` 让 `GLLibraryEGL` 能独立加载 `libEGL_angle.so` /
   `libGLESv2_angle.so`，并显式请求 ANGLE Vulkan/X11 display。
5. `0003` 增加 `CreateHeadlessANGLE`，由 `MOZ_WEBGL_ANGLE=1` 选择。
6. `package.sh` 把 ANGLE 运行库和 `firefox-angle` 启动器放入产物。

## 验收顺序

1. 独立 ANGLE：EGL 初始化、Vulkan 后端、GLES 2/3 Context。
2. X11 Window Surface + SwapBuffers。
3. Firefox `about:support` 显示 ANGLE Vulkan Renderer。
4. WebGL 1/2 基础测试。
5. Aquarium 500 / 1,000 / 5,000 / 10,000 条鱼。
6. 连续运行 10 分钟并记录闪烁、撕裂、黑块、GPU 进程崩溃。
7. 单独验证 WebRender 合成路径。

## 当前禁止宣称的事项

- 在 GitHub Actions 构建成功前，不能宣称 Firefox 161 ARM64 ANGLE Vulkan 构建已成功。
- 不能宣称 WebGL 已使用 ANGLE；仍需真机检查 `about:support`。
- 不能宣称窗口闪烁问题已修复。
- 不能把本仓库的预检通过等同于浏览器运行验证通过。
