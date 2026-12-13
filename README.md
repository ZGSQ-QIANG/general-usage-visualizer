# General Usage Visualizer

**[下载 macOS 应用 · v0.1.22](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases/download/v0.1.22/General-Usage-Visualizer-v0.1.22-macOS-arm64.zip)**

适用于 Apple 芯片和 macOS 13 或更新版本。解压后将 App 拖入「应用程序」，双击即可打开。

[简体中文](README_CN.md) · [Privacy](PRIVACY.md) · [Security](SECURITY.md)

agent额度组件。当前支持 Codex。布偶猫和西高地随对话状态切换动作，追逐距离对应额度消耗。支持五小时和每周额度、重置时间、外部点击收起设置及组件重启。

## 效果预览

![布偶猫追逐毛线团，西高地追逐绳结，对话结束后趴回窗口上沿](docs/preview.gif)

动图使用模拟额度加速演示。宠物在对话开始时起身，随额度消耗向前追逐，对话结束后趴下。

## Build and run

### Windows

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

Review the session event, Accessibility and optional frontend settings. Session tracking is preselected and starts only after saving. Deferring keeps basic quota queries and shows the guide again on next launch. Reopen the guide from 猫爪图标 → 使用引导与权限… at any time.

## Positioning

Allow Accessibility for this app to measure the Codex conversation area. When no reliable boundary is available, the overlay can stay hidden. The paw menu bar icon remains available.

Enable 允许前端精准定位 in the guide to automatically detect an existing Codex loopback debugging endpoint. If none is available, keep using Accessibility or quit Codex and select 猫爪图标 → 以精准定位模式启动 Codex… to request an OS-assigned port. Revoke permission to disconnect. Relaunch Codex normally to close the listener. See [security risks](SECURITY.md).

## Project layout

- `core/animation` handles pet motion and poses.
- `core/overlay` hosts the native panel, window tracking and web view.
- `core/settings` manages preferences UI and endpoint settings.
- `providers/codex` reads quota and activity and measures frontend geometry.
- `assets` contains local pet sprites. See [asset terms](assets/README.md) before distributing.

Code is licensed under [MIT](LICENSE). The ChatGPT-generated pet sprites may be distributed with this project under the [artwork terms](assets/README.md). This project is independent of OpenAI and Google.
