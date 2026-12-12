# Security / 安全

Frontend access is opt-in. The companion uses IPv4 loopback and verifies the Codex main process owns the detected listener. A local debugging endpoint can give other local processes control of Codex. Loopback does not authenticate the process. Revoking permission disconnects the companion. Quit and relaunch Codex normally to stop its listener.

Use trusted Codex binaries and trusted builds. Review Accessibility access in System Settings. Report vulnerabilities privately to the repository owner. Omit tokens, session files, private paths, and page contents.

前端定位默认关闭。本机调试端口可能允许其他本机程序读取或控制 Codex，回环地址不能证明服务身份。取消授权只能断开组件连接，关闭端口需正常重启 Codex。请仅使用可信程序。安全问题请私下联系仓库维护者，避免公开令牌、会话文件、个人路径和页面内容。
