# General Usage Visualizer

**[下载 macOS 应用 · v0.1.26](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases/download/v0.1.26/General-Usage-Visualizer-v0.1.26-macOS-arm64.zip)** · **[下载 Windows 预览版 · v0.1.26](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases/download/v0.1.26/General-Usage-Visualizer-v0.1.26-Windows-x64.zip)**

- **macOS**：适用于 Apple 芯片和 macOS 13 或更新版本。解压后将 App 拖入「应用程序」，双击即可打开。
- **Windows**：适用于 64 位 Windows 10（1809 及以上）或 Windows 11（未签名预览版）。解压后双击 `General Usage Visualizer.exe` 即可运行。

agent额度组件。当前支持 Codex。布偶猫和西高地随对话状态切换动作，追逐距离对应额度消耗。支持五小时和每周额度、重置时间、外部点击收起设置及组件重启。

## 效果预览

![布偶猫追逐毛线团，西高地追逐绳结，对话结束后趴回窗口上沿](docs/preview.gif)

动图使用模拟额度加速演示。宠物在对话开始时起身，随额度消耗向前追逐，对话结束后趴下。

## 构建与启动

### Windows

直接下载 [General-Usage-Visualizer-v0.1.26-Windows-x64.zip](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases/download/v0.1.26/General-Usage-Visualizer-v0.1.26-Windows-x64.zip)（也可在 [GitHub 发布页](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases) 查看）。

需要 64 位 Windows 10（1809 或更新版本）或 Windows 11，以及 Microsoft Store 安装的 Codex 或 ChatGPT 桌面客户端。打开 Codex，解压 Windows ZIP，双击 `General Usage Visualizer.exe`。宠物跟随前台的 Codex 窗口。Windows 通知区域的猫爪图标可以切换布偶猫和西高地、查看额度或打开使用引导。

从源码打包需要 Node.js 22.12 或更新版本。在仓库根目录运行：

```powershell
npm --prefix windows ci
npm --prefix windows test
npm --prefix windows run package
```

未签名的便携 ZIP 和解包目录位于 `build/windows`。可用 `npm --prefix windows start -- --demo` 查看模拟额度和动画。Windows 版使用 UI Automation 定位，从原图标正常启动 Codex 即可。

### macOS

需要 macOS 13 或更新版本及 Xcode 命令行工具。实际额度依赖已登录的 Codex。

```sh
./build.sh
open "build/General Usage Visualizer.app"
```

构建使用本机临时签名。新应用使用独立标识和偏好设置，可能需要重新授权辅助功能。找不到可靠对话区边界时，浮层可能隐藏，菜单栏仍可操作。

离线演示可运行 `"build/General Usage Visualizer.app/Contents/MacOS/GeneralUsageVisualizer" --demo`。安装 Node.js 后可执行 `./test.sh` 检查会话事件、动态布局和交互逻辑。
