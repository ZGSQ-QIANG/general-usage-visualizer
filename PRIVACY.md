# Privacy / 隐私

The native app uses Accessibility and window metadata to position the panel. While settings are open, mouse-down events dismiss the panel. The component does not record clicks or capture screenshots.

The Codex provider runs the local Codex app server, which may contact its service using your existing login. With session tracking enabled, it reads session JSONL files under CODEX_HOME (default ~/.codex) in memory to extract quota and lifecycle events. These files can contain full messages. The companion does not save transcripts or ship analytics. Preferences, including frontend consent, use macOS UserDefaults.

With consent, the app checks the Codex process launch options, its loopback listener and, for dynamic ports, DevToolsActivePort. It queries local debugging targets and runs the bundled pane.js to obtain geometry. Target metadata may include page titles and URLs. The companion does not persist target lists or accessibility diagnostics.

On Windows, the companion uses Windows UI Automation and foreground window bounds for positioning. It stores preferences under `%APPDATA%\General Usage Visualizer`. Session tracking starts after saving the setup choice. The Windows companion does not use a debugging endpoint.

组件会读取窗口信息和辅助功能布局。设置面板打开时会监听鼠标按下事件以便收起，不记录点击或截屏。组件调用本机 Codex 服务，后者可能使用已有登录状态联网。开启实时追逐后，组件在内存中读取可能含有聊天正文的会话文件，提取额度和任务事件，不另存对话。偏好设置保存在本机。允许精准定位后，组件会核对 Codex 启动参数、本机监听端口和动态端口文件，再读取调试目标列表和布局，不保存页面列表或辅助功能诊断日志。
