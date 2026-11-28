# **Firefox 161 ARM64：ANGLE Vulkan + Turnip 移植方案**

针对你的环境，我建议采用**独立 ANGLE Vulkan 后端 + Firefox 图形层适配**的方式，而不是简单地把 ANGLE 编译出来，再替换系统的 `libEGL.so`。

目标环境：

| 项目        | 目标                       |
| --------- | ------------------------ |
| 系统        | Debian 13 ARM64 / PRoot  |
| 设备        | Snapdragon 8s Gen 3      |
| GPU       | Adreno 735               |
| X Server  | Termux:X11，`:0.0`        |
| Vulkan    | Mesa Turnip              |
| 图形 API    | ANGLE OpenGL ES → Vulkan |
| 浏览器       | Firefox 161              |
| WebGL     | ANGLE Vulkan 硬件加速        |
| WebRender | 尽可能保留硬件合成                |

先明确一个架构边界：**让 Firefox WebGL 使用 ANGLE，不代表 WebRender 也会自动使用 ANGLE。** WebGL 内容绘制和 Firefox 窗口合成是两条不同的图形路径。我们应先让 WebGL 成功走 ANGLE，再单独处理 WebRender 的呈现问题。

## **一、整体架构：不要替换整个系统的 EGL**

我建议将移植分成三个层次：

第一阶段：独立运行

**ANGLE Vulkan Runtime**

编译 `libEGL.so`、`libGLESv2.so`，通过 Vulkan Loader 调用 Turnip。

第二阶段：Firefox 接入

**Gecko WebGL ANGLE Provider**

让 WebGL 独立创建 ANGLE EGL/GLES Context，不影响 Firefox 原生 EGL。

第三阶段：呈现验证

**X11 Vulkan WSI + WebRender**

验证 WebGL 窗口呈现，再单独处理 WebRender 合成。

为什么不建议直接替换系统 EGL？

因为 Firefox 同时有两类图形工作：

- WebGL：网页通过 OpenGL ES 接口执行 GPU 绘制。
- WebRender：负责网页内容合成、窗口呈现。

如果全局替换 `libEGL.so`，WebRender 也可能加载 ANGLE，而 ANGLE 的 GLES 接口不等同于 Linux 原生桌面 OpenGL。这样会把原本的 WebGL 问题扩展成整个 Firefox 的图形兼容性问题。

因此，应该让 ANGLE 只负责 WebGL。

# **二、ANGLE 独立编译**

## **2.1 源码选择**

推荐优先使用 Firefox 161 自带的 ANGLE 版本，而不是直接拉取 ANGLE 最新主分支。

Firefox 已经维护了自己的 ANGLE vendoring 系统：

- `gfx/angle/moz.yaml`
- `gfx/angle/patches/`
- `gfx/angle/gn-configs/angle.json`
- `third_party/angle/`

Mozilla 的 `mach vendor` 会处理 ANGLE 源码、Gecko 补丁和 GN 构建配置。不要随意替换这些文件，否则容易出现 Gecko 与 ANGLE API 不匹配。

[image](https://www.google.com/s2/favicons?domain=https://firefox-source-docs.mozilla.org\&sz=32)

Firefox Source Docs documentation+1



先在 Firefox 161 源码根目录执行：

```
git describe --tags --exact-match 2>/dev/null || true

ls gfx/angle/
ls gfx/angle/gn-configs/
```

检查 ANGLE 版本：

```
grep -nE 'revision|branch|repository' gfx/angle/moz.yaml
```

## **2.2 GN 配置**

我们的目标是 Linux ARM64、X11、Vulkan，不需要 ANGLE 的 OpenGL 后端。

建议的 GN 参数：

```
is_debug = false
is_component_build = true
is_clang = true

target_os = "linux"
target_cpu = "arm64"

angle_enable_vulkan = true
angle_enable_gl = false
angle_enable_null = false

angle_enable_d3d9 = false
angle_enable_d3d11 = false
angle_enable_metal = false

angle_enable_essl = true
angle_enable_glsl = true

angle_enable_vulkan_validation_layers = false
```

对于 X11，还需要启用 ANGLE 对应版本的 X11 Vulkan WSI 支持。

注意一个版本兼容问题：

- 部分 ANGLE 版本使用 `use_x11`。
- 较新的版本使用 `angle_use_x11`。

不要同时盲目添加两个变量。应当先查看对应源码的 GN 参数：

```
gn args out/Release --list | grep -Ei \
'angle_use_x11|use_x11|angle_enable_vulkan|target_cpu'
```

ANGLE 在 Linux X11 下的 Vulkan 显示路径是 `VkXcb`，不是 Zink 的 Kopper 路径。

[image](https://www.google.com/s2/favicons?domain=https://chromium.googlesource.com\&sz=32)

Git at Google+2



## **2.3 Vulkan 依赖**

ANGLE 不应该直接链接 Turnip 驱动。

正确关系：

```
libEGL.so
    |
libGLESv2.so
    |
ANGLE Vulkan Backend
    |
libvulkan.so.1
    |
Mesa Vulkan Loader / ICD
    |
Turnip
    |
Adreno 735
```

Debian 13 侧需要：

```
sudo apt install \
  libvulkan1 \
  libvulkan-dev \
  libxcb1-dev \
  libxcb-dri3-0 \
  libx11-dev \
  libx11-xcb-dev \
  libxext-dev \
  libxfixes-dev \
  libxrandr-dev \
  libxrender-dev \
  libxi-dev \
  libxkbcommon-dev \
  libwayland-dev \
  pkg-config \
  ninja-build \
  python3 \
  clang \
  lld
```

这里有个重要区别：

**ANGLE Vulkan 不依赖 Zink，也不需要通过&#x20;**`LIBGL_KOPPER_DRI2`**&#x20;选择渲染路径。**

ANGLE 的 X11 Vulkan WSI 通过 Vulkan Surface 和 Swapchain 工作。你此前 Chrome 的 ANGLE Vulkan 测试正常，就是很有价值的兼容性依据。

但 Vulkan Loader 必须正确找到 Turnip ICD。运行时保留你已经验证可用的 Vulkan 驱动环境，不要把 ANGLE 自带的测试 ICD 当成实际驱动。

# **三、EGL/GLES 接入 Firefox 161**

这是整个项目最重要、也是工作量最大的部分。

## **3.1 Firefox 目前的代码入口**

重点检查：

```
dom/canvas/WebGLContext.cpp
gfx/gl/GLContextProviderEGL.cpp
gfx/gl/GLContextEGL.cpp
gfx/gl/GLLibraryEGL.cpp
gfx/gl/GLContext.cpp
```

尤其关注：

```
WebGLContext::CreateAndInitGL()
```

Firefox 的 WebGL 创建逻辑中已经存在 ANGLE 选择路径，但不能认为 Linux ARM64 已经可以直接启用它。相关代码需要检查 `tryANGLE`、平台条件和 Context 创建逻辑。

[image](https://www.google.com/s2/favicons?domain=https://github.com\&sz=32)

GitHub



建议修改为：

```
CreateAndInitGL()
    |
    +-- MOZ_WEBGL_ANGLE=1 ?
            |
            +-- Yes
            |    |
            |    +-- Create ANGLE EGL Display
            |    +-- Create GLES Context
            |    +-- Validate GLES capabilities
            |    +-- Create WebGL Context
            |
            +-- No
                 |
                 +-- Existing native EGL / GL path
```

我建议增加一个独立环境变量：

```
MOZ_WEBGL_ANGLE=1
```

它是我们准备增加的自定义开关，不是 Firefox 161 现有的官方配置。

这样方便随时切换原生 GL 和 ANGLE。

## **3.2 ANGLE EGL 初始化**

ANGLE 提供 `EGL_ANGLE_platform_angle` 和 `EGL_ANGLE_platform_angle_vulkan` 扩展，可以明确指定 Vulkan 后端。

[image](https://www.google.com/s2/favicons?domain=https://github.com\&sz=32)

GitHub+1



关键代码逻辑：

```
const EGLint displayAttributes[] = {
    EGL_PLATFORM_ANGLE_TYPE_ANGLE,
    EGL_PLATFORM_ANGLE_TYPE_VULKAN_ANGLE,

    EGL_PLATFORM_ANGLE_DEVICE_TYPE_ANGLE,
    EGL_PLATFORM_ANGLE_DEVICE_TYPE_HARDWARE_ANGLE,

    EGL_PLATFORM_ANGLE_NATIVE_PLATFORM_TYPE_ANGLE,
    EGL_PLATFORM_X11_EXT,

    EGL_NONE
};

EGLDisplay display =
    eglGetPlatformDisplayEXT(
        EGL_PLATFORM_ANGLE_ANGLE,
        nativeDisplay,
        displayAttributes
    );
```

注意：

- `nativeDisplay` 应使用 Firefox 当前 X11 Display。
- 不要传入 Vulkan Instance 或 Vulkan PhysicalDevice。
- 必须先检查 `EGL_EXT_platform_base` 和 `EGL_ANGLE_platform_angle`。
- 必须检查 ANGLE 是否公布 `EGL_ANGLE_platform_angle_vulkan`。

然后执行：

```
eglInitialize(display, &major, &minor);

eglBindAPI(EGL_OPENGL_ES_API);
```

接下来创建 GLES Context。

WebGL 1 使用 GLES 2 兼容 Context，WebGL 2 使用 GLES 3 Context。

不要再使用原生桌面 GL 的 Compatibility Profile 要求。

## **3.3 最重要的修改：隔离 EGL Loader**

这是我特别建议你不要省略的部分。

不要直接把：

```
libEGL.so.1
```

替换成 ANGLE 的 `libEGL.so`。

应该在 Gecko 中增加独立的 ANGLE EGL 加载对象，例如：

```
GLLibraryEGL
    |
    +-- Native EGL
    |
    +-- ANGLE EGL
```

ANGLE EGL 需要自己保存：

- EGL 函数指针。
- EGLDisplay。
- EGLConfig。
- EGLContext。
- EGLSurface。
- GLES 函数加载表。
- Vulkan 后端状态。

WebGL Context 创建时明确选择 ANGLE EGL；WebRender 继续使用原生 EGL。

否则，两个 EGL 实现可能发生 Display、Context、函数指针或共享资源混用。

## **3.4 Gecko 修改清单**

| 文件或模块                             | 修改内容                        |
| --------------------------------- | --------------------------- |
| `dom/canvas/WebGLContext.cpp`     | 增加 ANGLE 选择分支               |
| `gfx/gl/GLLibraryEGL.*`           | 增加独立 ANGLE EGL Loader       |
| `gfx/gl/GLContextEGL.*`           | 支持独立 EGL 函数表和 GLES Context  |
| `gfx/gl/GLContextProviderEGL.cpp` | 增加 ANGLE Context 创建入口       |
| `gfx/angle/gn-configs/angle.json` | 增加 Linux ARM64 Vulkan 构建配置  |
| `moz.build`                       | 链接 ANGLE 所需目标和依赖            |
| `about:support`                   | 增加 ANGLE Vulkan Renderer 信息 |

其中 `about:support` 的 Renderer 最好明确显示：

```
ANGLE (Mesa Turnip Adreno 735, Vulkan)
```

这样可以避免 WebGL 仍然偷偷走 Zink。

# **四、ANGLE Vulkan 运行时测试**

在接入 Firefox 之前，必须先证明独立 ANGLE 正常。

## **4.1 编译产物**

预期至少有：

```
libEGL.so
libGLESv2.so
```

以及 ANGLE 所需的辅助文件。

不要将系统 Vulkan Loader 和 Turnip ICD 打包覆盖。

## **4.2 运行时环境**

先建立独立目录：

```
mkdir -p ~/angle-runtime
```

把 ANGLE 运行库放进去。

设置：

```
export DISPLAY=:0.0
export ANGLE_DEFAULT_PLATFORM=vulkan

export LD_LIBRARY_PATH="$HOME/angle-runtime:$LD_LIBRARY_PATH"

export VK_LOADER_DEBUG=error
```

如果当前 Vulkan Loader 没有自动找到 Turnip，再使用你已经验证成功的 ICD JSON 路径设置：

```
export VK_ICD_FILENAMES=/实际路径/turnip_icd.aarch64.json
```

这里不要猜测 JSON 路径，以 `vulkaninfo --summary` 的实际结果为准。

## **4.3 验证项目**

**ANGLE 验证顺序**

0/8 项完成

0%

ANGLE EGL 初始化成功

ANGLE Vulkan 后端初始化成功

Vulkan PhysicalDevice 显示 Adreno 735 / Turnip

GLES 2.0 Context 创建成功

GLES 3.0 Context 创建成功

GLES 3.1 Context 创建成功

X11 Window Surface 创建成功

SwapBuffers 持续运行无闪烁

如果独立 ANGLE EGL 都不能创建 X11 Surface，就不要急着改 Firefox。

# **五、Firefox WebGL 验证**

ANGLE 接入后，需要同时验证 API 和实际显示效果。

## **5.1 检查 Firefox**

打开：

```
about:support
```

重点检查：

- Compositing
- WebGL 1 Renderer
- WebGL 2 Renderer
- GPU Process
- Decision Log

目标：

```
WebGL Renderer:
ANGLE (Adreno 735, Vulkan)
```

不能只看到：

```
Mesa -- zink Vulkan 1.4
```

否则仍然可能使用原来的 Zink 路径。

## **5.2 Aquarium 测试**

[WebGL Aquarium](https://webglsamples.org/aquarium/aquarium.html?utm_source=chatgpt.com)

测试：

| 测试         | 目的     |
| ---------- | ------ |
| 500 条鱼     | 基础正确性  |
| 1,000 条鱼   | 轻负载    |
| 5,000 条鱼   | 中负载    |
| 10,000 条鱼  | 高负载    |
| 持续运行 10 分钟 | 长时间稳定性 |

重点记录：

- 半屏斜向闪烁是否消失。
- 是否出现水平撕裂。
- 是否发生黑块或纹理丢失。
- GPU Process 是否崩溃。
- CPU 和 GPU 使用率。

还需要做一个原生 WebGL 和 ANGLE WebGL 的对照，确保没有通过软件渲染绕过问题。

**重要：即使 Aquarium 完全正常，也不能直接宣布 Firefox 全部修复。** 因为 WebRender 仍然使用自己的原生 EGL 合成路径。

# **六、GitHub Actions ARM64 编译流程**

你之前使用过 GitHub Actions 编译 Blender ARM64，并且希望保留源码缓存。这次建议采用相同思路：缓存源码、工具链、编译缓存和构建产物。

但 Firefox 的构建规模远大于 ANGLE，建议使用 ARM64 原生 Runner，而不是在 x86_64 Runner 上直接伪装 ARM64。

推荐：

- `ubuntu-24.04-arm` 原生 ARM64 Runner（确认仓库权限及 Runner 可用性）。
- 或自建 ARM64 Runner。
- 不建议用 QEMU 模拟完成整个 Firefox 编译。

## **6.1 推荐目录**

```
firefox-angle-arm64/
├── .github/
│   └── workflows/
│       └── firefox-angle.yml
├── patches/
│   ├── 0001-angle-linux-arm64-gn.patch
│   ├── 0002-gecko-angle-loader.patch
│   ├── 0003-webgl-angle-provider.patch
│   └── 0004-about-support-renderer.patch
├── mozconfig
├── scripts/
│   ├── prepare.sh
│   ├── build.sh
│   ├── verify-angle.sh
│   └── package.sh
└── README.md
```

## **6.2 Firefox mozconfig**

```
# Firefox 161 ARM64

ac_add_options --enable-application=browser

ac_add_options --enable-optimize
ac_add_options --disable-debug
ac_add_options --disable-tests

ac_add_options --enable-linker=lld

mk_add_options MOZ_OBJDIR=@TOPSRCDIR@/obj-arm64
```

这里暂时不建议关闭 WebRender，也不建议禁用硬件加速。

注意：如果正式构建需要运行 WebGL 自动化测试，不应使用 `--disable-tests`。可以先用这个精简配置生成发布构建，再单独建立带测试支持的 CI 构建。

## **6.3 GitHub Actions 工作流**

下面是构建流程骨架。它负责 ARM64 原生编译、缓存、源码获取和打包；前面提到的 Gecko 移植补丁需要先提交到你自己的分支。

```

name: Firefox 161 ANGLE Vulkan ARM64

on:
  workflow_dispatch:
  push:
    branches:
      - main
  schedule:
    - cron: "0 3 * * 0"

permissions:
  contents: read

concurrency:
  group: firefox-angle-arm64
  cancel-in-progress: false

jobs:
  build:
    runs-on: ubuntu-24.04-arm
    timeout-minutes: 360

    env:
      MOZBUILD_STATE_PATH: ${{ github.workspace }}/.mozbuild
      CCACHE_DIR: ${{ github.workspace }}/.ccache
      CCACHE_MAXSIZE: 8G
      MOZCONFIG: ${{ github.workspace }}/mozconfig

    steps:
      - name: Checkout build scripts
        uses: actions/checkout@v4

      - name: Install dependencies
        run: |
          sudo apt-get update
          sudo apt-get install -y \
            git mercurial python3 python3-dev \
            build-essential clang lld llvm \
            pkg-config ninja-build ccache \
            libvulkan1 libvulkan-dev \
            libxcb1-dev libx11-dev libx11-xcb-dev \
            libxext-dev libxfixes-dev libxrandr-dev \
            libxrender-dev libxi-dev libxkbcommon-dev \
            libgtk-3-dev libdbus-glib-1-dev \
            libasound2-dev libpulse-dev \
            libdrm-dev libgbm-dev \
            libegl-dev libgl-dev \
            libffi-dev libxml2-utils \
            zlib1g-dev

      - name: Cache Mozilla build state
        uses: actions/cache@v4
        with:
          path: |
            .mozbuild
            .ccache
          key: firefox161-arm64-${{ runner.os }}-${{ hashFiles('mozconfig', 'patches/**') }}
          restore-keys: |
            firefox161-arm64-${{ runner.os }}-

      - name: Enable ccache
        run: |
          ccache --zero-stats
          ccache --max-size="$CCACHE_MAXSIZE"

      - name: Get Firefox source
        run: |
          hg clone \
            https://hg.mozilla.org/mozilla-unified \
            firefox-src

          cd firefox-src
          hg update FIREFOX_161_0_RELEASE

      - name: Apply ANGLE integration patches
        run: |
          cd firefox-src
          for patch in ../patches/*.patch; do
            git apply --check "$patch"
            git apply "$patch"
          done

      - name: Configure Firefox
        run: |
          cp mozconfig firefox-src/mozconfig
          cd firefox-src
          ./mach configure

      - name: Build Firefox
        run: |
          cd firefox-src
          ./mach build

      - name: Package Firefox
        run: |
          cd firefox-src
          ./mach package

      - name: Save ccache statistics
        if: always()
        run: ccache --show-stats

      - name: Upload build
        uses: actions/upload-artifact@v4
        with:
          name: firefox-161-angle-vulkan-linux-arm64
          path: |
            firefox-src/obj-arm64/dist/
          if-no-files-found: error
          compression-level: 6
          retention-days: 14

```

### **工作流需要进一步补充的地方**

这份 YAML 是完整构建流程骨架，不是已经验证可直接编译成功的成品工作流。正式使用前需要处理以下问题：

1. 将 `patches/` 中的移植补丁真正写入。
2. 确认 Firefox 161 源码标签存在并与目标源码一致。
3. 解决 `mach configure` 所需的工具链和系统依赖。
4. 将 ANGLE Linux ARM64 GN 配置加入 Gecko 的 vendoring 构建系统。
5. 构建结束后检查 `about:support` 和实际 WebGL Renderer。

尤其注意：`actions/cache` 缓存的是构建缓存，不是自动缓存所有 ANGLE/Firefox 源码依赖。建议后续再加入独立的源码归档缓存和依赖下载缓存。

# **七、最容易遇到的五个问题**

| 问题                 | 原因                     | 处理方向                   |
| ------------------ | ---------------------- | ---------------------- |
| ANGLE EGL 初始化失败    | ANGLE 平台扩展没有启用         | 检查 GN 和 EGL 扩展         |
| Vulkan 找不到 GPU     | Loader 找不到 Turnip ICD  | 检查 ICD JSON            |
| X11 Surface 创建失败   | XCB Vulkan WSI 不兼容     | 检查 Vulkan WSI          |
| Firefox WebGL 创建失败 | Gecko 仍要求桌面 GL Profile | 改为 GLES Context        |
| WebGL 正常但窗口仍闪烁     | WebRender 仍走原生 EGL     | 单独移植或修复 WebRender 呈现路径 |

这里尤其要注意最后一项。

你目前的现象有两种可能：

- Zink WebGL 渲染本身存在问题。
- Firefox WebRender/EGL 合成也存在问题。

ANGLE 只替换 WebGL 后，可以先排除第一种，但未必解决第二种。

# **八、我建议的实际开发顺序**

不要一开始就同时修改 Firefox、ANGLE 和 Mesa。

1. **阶段 1：独立 ANGLE ARM64**

   编译并运行 ANGLE Vulkan，确认 Adreno 735、Turnip 和 X11 Surface 正常。
2. **阶段 2：Firefox 161 ANGLE EGL**

   将 ANGLE 作为独立 EGL Provider 接入 Gecko，不影响原生 WebRender。
3. **阶段 3：WebGL Context**

   让 WebGL 1 和 WebGL 2 都能够使用 ANGLE GLES。
4. **阶段 4：自动化测试**

   使用 Aquarium、WebGL conformance tests 和 Firefox 自带测试验证。
5. **阶段 5：WebRender**

   如果 WebGL 闪烁消失但 Firefox 窗口仍有闪烁，再单独解决 WebRender 的 EGL 呈现问题。

Mozilla 官方也提供了 ANGLE vendoring 和 WebGL 回归测试流程，可参考 `mach try --preset webgl`。

[image](https://www.google.com/s2/favicons?domain=https://firefox-source-docs.mozilla.org\&sz=32)

Firefox Source Docs documentation



## **九、我需要你提供一个关键文件**

为了把上面的方案从架构设计推进到**真正可以应用的 Firefox 161 补丁**，我需要先确认你当前源码中的 ANGLE 构建配置。

请在 Firefox 161 源码根目录运行：

```
cat gfx/angle/gn-configs/angle.json
```

再运行：

```
grep -RInE \
'tryANGLE|ANGLE_ENABLE|MOZ_ANGLE|CreateAndInitGL|REQUIRE_COMPAT_PROFILE' \
dom/canvas gfx/gl gfx/angle
```

把输出发给我。

这样我就能按你的实际 Firefox 161 源码结构，确定哪些地方已经有 ANGLE 支持、哪些地方需要新增 Linux ARM64 Vulkan 分支，而不是给你一份可能与 161 源码不匹配的伪补丁。

下一步我可以直接制作  Firefox 161 ANGLE 移植补丁集。