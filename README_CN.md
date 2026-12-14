# General Usage Visualizer

**[下载 macOS 应用 · v0.1.26](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases/download/v0.1.26/General-Usage-Visualizer-v0.1.26-macOS-arm64.zip)**

适用于 Apple 芯片和 macOS 13 或更新版本。解压后将 App 拖入「应用程序」，双击即可打开。

agent额度组件。当前支持 Codex。布偶猫和西高地随对话状态切换动作，追逐距离对应额度消耗。支持五小时和每周额度、重置时间、外部点击收起设置及组件重启。

## 效果预览

![布偶猫追逐毛线团，西高地追逐绳结，对话结束后趴回窗口上沿](docs/preview.gif)

动图使用模拟额度加速演示。宠物在对话开始时起身，随额度消耗向前追逐，对话结束后趴下。

## 构建与启动

需要 macOS 13 或更新版本及 Xcode 命令行工具。实际额度依赖已登录的 Codex。

```sh
./build.sh
open "build/General Usage Visualizer.app"
```

构建使用本机临时签名。新应用使用独立标识和偏好设置，可能需要重新授权辅助功能。找不到可靠对话区边界时，浮层可能隐藏，菜单栏仍可操作。

离线演示可运行 `"build/General Usage Visualizer.app/Contents/MacOS/GeneralUsageVisualizer" --demo`。安装 Node.js 后可执行 `./test.sh` 检查会话事件、动态布局和交互逻辑。

## 首次使用

新安装默认关闭会话追逐。需要实时追逐时，在「猫爪图标 → 使用引导与权限…」中勾选并保存。关闭后仍可查询基础额度。

如果升级后系统设置已开启辅助功能，但组件仍显示未授权，请先退出组件。在「系统设置 → 隐私与安全性 → 辅助功能」移除旧条目，再添加并启用新版应用。可从猫爪菜单的「打开组件状态」查看当前授权和定位结果。

## 可选的前端定位

默认关闭。启用前请阅读[安全说明](SECURITY.md)。

1. 普通启动 Codex 时，组件使用 macOS 辅助功能定位。
2. 如需精准定位，保存工作并完全退出 Codex，再选择「猫爪图标 → 以私有管道启动 Codex…」。组件无需开放 TCP 调试端口。
3. 退出 Codex 即关闭管道。如果旧版启用过调试端口，升级前请完全退出 Codex。

## 许可与素材

代码采用 [MIT 许可证](LICENSE)。布偶猫和西高地图片由作者使用 ChatGPT 原创生成，可随项目及编译后的应用分发。详见[素材授权说明](assets/README.md)。
