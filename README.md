# General Usage Visualizer

**[下载 macOS 应用 · v0.1.26](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases/download/v0.1.26/General-Usage-Visualizer-v0.1.26-macOS-arm64.zip)** · **[Download Windows preview · v0.1.26](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases/download/v0.1.26/General-Usage-Visualizer-v0.1.26-Windows-x64.zip)**

适用于 Apple 芯片和 macOS 13 或更新版本。解压后将 App 拖入「应用程序」，双击即可打开。

[简体中文](README_CN.md) · [Privacy](PRIVACY.md) · [Security](SECURITY.md)

agent额度组件。当前支持 Codex。布偶猫和西高地随对话状态切换动作，追逐距离对应额度消耗。支持五小时和每周额度、重置时间、外部点击收起设置及组件重启。

## 效果预览

![布偶猫追逐毛线团，西高地追逐绳结，对话结束后趴回窗口上沿](docs/preview.gif)

动图使用模拟额度加速演示。宠物在对话开始时起身，随额度消耗向前追逐，对话结束后趴下。

## Build and run

### Windows

Download [General-Usage-Visualizer-v0.1.26-Windows-x64.zip](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases/download/v0.1.26/General-Usage-Visualizer-v0.1.26-Windows-x64.zip) (or browse [GitHub Releases](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases)).

Use 64-bit Windows 10 (version 1809 or later) or Windows 11 and the OpenAI Codex or ChatGPT Microsoft Store desktop app. Open Codex, extract the Windows ZIP, and run `General Usage Visualizer.exe`. The paw icon in the notification area opens setup, switches between the Ragdoll and Westie, and shows the latest quota. The pet follows the foreground Codex window.
