# Privacy / 隐私

The native app uses Accessibility and window metadata to position the panel. While settings are open, mouse-down events dismiss the panel. The component does not record clicks or capture screenshots.

The Codex provider runs the local Codex app server, which may contact its service using your existing login. With session tracking enabled, it reads session JSONL files under CODEX_HOME (default ~/.codex) in memory to extract quota and lifecycle events. These files can contain full messages. The companion does not save transcripts or ship analytics. On macOS, preferences use UserDefaults.

When requested, the helper launches Codex with a private debugging pipe and runs the bundled pane.js to measure layout. Debugging metadata may include page titles and URLs.

On Windows, the companion uses Windows UI Automation and foreground window bounds for positioning. It stores preferences under `%APPDATA%\General Usage Visualizer`. Session tracking starts after saving the setup choice. The Windows companion does not use a debugging endpoint.

组件会读取窗口信息和辅助功能布局。设置面板打开时会监听鼠标按下事件以便收起，不记录点击或截屏。组件调用本机 Codex 服务，后者可能使用已有登录状态联网。开启实时追逐后，组件在内存中读取可能含有聊天正文的会话文件，提取额度和任务事件，不另存对话。偏好设置保存在本机。macOS 精准定位通过私有调试管道测量布局，调试信息可能含页面标题和网址。Windows 通过 UI Automation 获取窗口位置和布局。
