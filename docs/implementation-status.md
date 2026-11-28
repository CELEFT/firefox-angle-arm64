# 实施状态

## 状态表

| 阶段 | 状态 | 证据 / 说明 |
|---|---|---|
| 架构方案 | 完成 | `docs/firefox-161-angle-vulkan-design.md` |
| 仓库脚手架 | 完成 | `scripts/`、`mozconfig`、工作流 |
| 预检 CI | 完成 | push/PR 只执行轻量检查 |
| Firefox 源码标签核验 | 未开始 | 默认标签为 `FIREFOX_161_0_RELEASE`，尚未联网确认 |
| ANGLE ARM64 GN 配置 | 未开始 | 需要目标源码的 `angle.json` / `moz.yaml` |
| Gecko ANGLE EGL Loader 补丁 | 未开始 | `patches/` 尚无 `.patch` 文件 |
| WebGL ANGLE Provider 补丁 | 未开始 | 需要按 Firefox 161 源码制作 |
| about:support Renderer 信息 | 未开始 | 依赖前面补丁 |
| ARM64 完整构建 | 未开始 | 手动触发工作流后才会执行 |
| ANGLE EGL/Vulkan 运行验证 | 未开始 | 需要 Adreno 735 + Turnip 真机 |
| WebGL Aquarium 压测 | 未开始 | 目标 10,000 条鱼 / 10 分钟 |
| WebRender 合成验证 | 未开始 | 与 WebGL 路径分离 |

## 完整构建的硬性前置条件

1. `patches/*.patch` 至少有一个可应用补丁，且按文件名顺序执行。
2. 补丁能对目标 Firefox 标签通过 `patch --fuzz=0 -p1`。
3. 目标源码存在 `gfx/angle/`、`gfx/angle/gn-configs/`。
4. ANGLE 构建启用 Vulkan，并选择目标 Linux ARM64/X11 配置。
5. Firefox 的 WebGL 路径显式使用独立 ANGLE EGL Loader。
6. 构建产物包含可检查的 ANGLE 运行库，或明确记录静态链接方案。

## 验收顺序

1. 独立 ANGLE：EGL 初始化、Vulkan 后端、GLES 2/3 Context。
2. X11 Window Surface + SwapBuffers。
3. Firefox `about:support` 显示 ANGLE Vulkan Renderer。
4. WebGL 1/2 基础测试。
5. Aquarium 500 / 1,000 / 5,000 / 10,000 条鱼。
6. 连续运行 10 分钟并记录闪烁、撕裂、黑块、GPU 进程崩溃。
7. 单独验证 WebRender 合成路径。

## 当前禁止宣称的事项

- 不能宣称 Firefox 161 ARM64 ANGLE Vulkan 构建已成功。
- 不能宣称 WebGL 已使用 ANGLE。
- 不能宣称窗口闪烁问题已修复。
- 不能把本仓库的预检通过等同于浏览器运行验证通过。
