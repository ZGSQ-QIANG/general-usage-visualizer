# General Usage Visualizer

**[下载 macOS 应用 · v0.1.22](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases/download/v0.1.22/General-Usage-Visualizer-v0.1.22-macOS-arm64.zip)**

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

离线演示可运行 `"build/General Usage Visualizer.app/Contents/MacOS/GeneralUsageVisualizer" --demo`。安装 Node.js 后可执行 `./test.sh` 检查端口、动态布局和交互逻辑。

## 首次使用

首次打开会显示「设置额度和宠物追逐」。会话追逐默认勾选，保存后才开始读取本地事件。辅助功能由 macOS 单独授权。勾选「允许前端精准定位」后自动识别本机 Codex 调试端口。选择「稍后设置」会继续查询基础额度，下次启动再次提示。可随时从「猫爪图标 → 使用引导与权限…」修改，关闭会话追逐会停止事件监测。

## 可选的前端定位

默认关闭。启用前请阅读[安全说明](SECURITY.md)。

1. 从「猫爪图标 → 使用引导与权限…」勾选「允许前端精准定位」并保存。若当前 Codex 已开放可验证的本机调试端口，组件会自动连接。
2. 未检测到端口时仍可使用辅助功能定位。需要精准定位时，先保存工作并退出 Codex，再选择「猫爪图标 → 以精准定位模式启动 Codex…」。系统自动分配端口。
3. 取消勾选并保存会断开连接。要关闭调试端口，退出 Codex 后从原图标正常启动。

## 许可与素材

代码采用 [MIT 许可证](LICENSE)。布偶猫和西高地图片由作者使用 ChatGPT 原创生成，可随项目及编译后的应用分发。详见[素材授权说明](assets/README.md)。
