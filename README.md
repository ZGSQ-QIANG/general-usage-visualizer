# General Usage Visualizer

**[下载 macOS 应用 · v0.1.26](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases/download/v0.1.26/General-Usage-Visualizer-v0.1.26-macOS-arm64.zip)**

适用于 Apple 芯片和 macOS 13 或更新版本。解压后将 App 拖入「应用程序」，双击即可打开。

[简体中文](README_CN.md) · [Privacy](PRIVACY.md) · [Security](SECURITY.md)

agent额度组件。当前支持 Codex。布偶猫和西高地随对话状态切换动作，追逐距离对应额度消耗。支持五小时和每周额度、重置时间、外部点击收起设置及组件重启。

## 效果预览

![布偶猫追逐毛线团，西高地追逐绳结，对话结束后趴回窗口上沿](docs/preview.gif)

动图使用模拟额度加速演示。宠物在对话开始时起身，随额度消耗向前追逐，对话结束后趴下。

## Build and run

### Windows

Download the Windows x64 ZIP from [GitHub Releases](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases).

Use 64-bit Windows 10 (version 1809 or later) or Windows 11 and the OpenAI Codex or ChatGPT Microsoft Store desktop app. Open Codex, extract the Windows ZIP, and run `General Usage Visualizer.exe`. The paw icon in the notification area opens setup, switches between the Ragdoll and Westie, and shows the latest quota. The pet follows the foreground Codex window.

To build the Windows ZIP from source, install Node.js 22.12 or newer and run this from the repository root in PowerShell:

```powershell
npm --prefix windows ci
npm --prefix windows test
npm --prefix windows run package
```

The unsigned portable ZIP and unpacked executable are under `build/windows`. For local development, run `npm --prefix windows start`; add `-- --demo` to run with simulated quota. The Windows overlay uses UI Automation for window geometry and can run with Codex launched normally.

### macOS

Use macOS 13 or newer with the Xcode command line tools. For live data, install Codex and sign in. The UI currently uses Chinese.

```sh
./build.sh
open "build/General Usage Visualizer.app"
```

For an offline animation demo, launch the executable with `--demo`. Run `./test.sh` with Swift and Node.js installed. The build uses local ad hoc signing.

## First launch

Session tracking is off by default for new installations. Enable it in 猫爪图标 → 使用引导与权限… and save to start event tracking. Basic quota checks work without it.

If macOS shows Accessibility enabled but the updated app reports it as denied, quit the companion. Remove its old entry in System Settings → Privacy & Security → Accessibility, then add and enable the updated app. The paw menu’s 打开组件状态 item shows the current permission and layout status.

## Positioning

Allow Accessibility for this app to measure the Codex conversation area. When no reliable boundary is available, the overlay can stay hidden. The paw menu bar icon remains available.

For precise positioning, save your work, quit Codex and choose 猫爪图标 → 以私有管道启动 Codex…. This opens a private debugging pipe without a TCP listener. Quitting Codex closes the pipe. If you used the old debugging port, quit Codex fully before upgrading. See [security notes](SECURITY.md).

## Project layout

- `core/animation` handles pet motion and poses.
- `core/overlay` hosts the native panel, window tracking and web view.
- `core/settings` manages preferences UI.
- `providers/codex` reads quota and activity and measures frontend geometry.
- `assets` contains local pet sprites. See [asset terms](assets/README.md) before distributing.

Code is licensed under [MIT](LICENSE). The ChatGPT-generated pet sprites may be distributed with this project under the [artwork terms](assets/README.md). This project is independent of OpenAI and Google.
