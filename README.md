# General Usage Visualizer

[简体中文](README_CN.md) · [Privacy](PRIVACY.md) · [Security](SECURITY.md)

An independent macOS menu bar companion for Codex. A Ragdoll or Westie follows activity along the conversation window. The distance reflects quota usage. The rail shows five-hour and weekly limits when available. Antigravity is planned.

## Build and run

Use macOS 13 or newer with the Xcode command line tools. For live data, install Codex and sign in. The UI currently uses Chinese.

```sh
./build.sh
open "build/General Usage Visualizer.app"
```

For an offline animation demo, launch the executable with `--demo`. Run `./test.sh` with Swift and Node.js installed. The build uses local ad hoc signing. Quit any older copy before testing to avoid overlapping panels.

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
