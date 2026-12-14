# General Usage Visualizer

**[Download macOS app · v0.1.26](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases/download/v0.1.26/General-Usage-Visualizer-v0.1.26-macOS-arm64.zip)** · **[Download Windows preview · v0.1.26](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases/download/v0.1.26/General-Usage-Visualizer-v0.1.26-Windows-x64.zip)**

- **macOS**: Requires Apple Silicon and macOS 13 or later. Unzip, drag the app to Applications, and open it.
- **Windows**: Requires 64-bit Windows 10 (1809 or later) or Windows 11 (unsigned preview). Unzip and run `General Usage Visualizer.exe`.

[中文](README_CN.md) · [Privacy](PRIVACY.md) · [Security](SECURITY.md)

An AI agent quota companion widget, currently supporting Codex. A Ragdoll cat and a Westie switch animations based on conversation state, with their chase distance reflecting quota usage. Supports 5-hour and weekly quota limits, reset timers, click-outside-to-dismiss settings, and widget restart.

## Preview

![Ragdoll chasing a yarn ball and Westie chasing a rope knot, then resting back along the top edge of the window after the conversation ends](docs/preview.gif)

The GIF uses simulated quota at accelerated speed. The pets stand up when a conversation begins, chase forward as quota is consumed, and lie down once the conversation ends.

## Build and run

### Windows

Download [General-Usage-Visualizer-v0.1.26-Windows-x64.zip](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases/download/v0.1.26/General-Usage-Visualizer-v0.1.26-Windows-x64.zip) (or browse [GitHub Releases](https://github.com/ZGSQ-QIANG/general-usage-visualizer/releases)).

Use 64-bit Windows 10 (version 1809 or later) or Windows 11 and the OpenAI Codex or ChatGPT Microsoft Store desktop app. Open Codex, extract the Windows ZIP, and run `General Usage Visualizer.exe`. The paw icon in the notification area opens setup, switches between the Ragdoll and Westie, and shows the latest quota. The pet follows the foreground Codex window.
