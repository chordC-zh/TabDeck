# TabDeck

[中文](README.md)

Group native Mac windows under one tab strip. Switch between apps such as ChatGPT, Claude and Codex while keeping their own interfaces and signed-in sessions. The group shares a position and size. When you switch to an ungrouped app, the strip gets out of the way.

![The native TabDeck strip switching between three sample tabs](docs/tab-strip.gif)

## Install and use

Download **TabDeck-Mac.zip** from the repository’s **Releases** page. The binary runs on Apple silicon with macOS 14 or later. Unzip it, move TabDeck to Applications, and open it. This build is ad-hoc signed and has not been notarized by Apple. [Apple’s guide to opening apps](https://support.apple.com/en-us/102445)

Allow TabDeck in **System Settings → Privacy & Security → Accessibility** so it can read, move and focus the windows you select. Choose at least two windows in the picker. The app’s menus are currently in Chinese.

- Click a tab to switch, use **+** to add a window, or right-click a tab to choose a color or remove it.
- Resize the current window to resize the group. Double-click the strip to maximize or restore it. The yellow button minimizes the whole group.
- Use **Option + 1–9** to pick a tab and **Option + Tab** to cycle. Configure these in **设置 → 键盘快捷键…**.
- Selection effects are off by default. **设置 → 选中态** offers four animations, including a white highlight that travels around the selected tab.
- Quitting releases the windows. Create a new group on your next launch. The preferred tab width and selection style persist.

## Build

Install Apple's Command Line Tools, then run `python3 scripts/build.py` from the repository root on a Mac. The script produces `.build/TabDeck-Mac.zip` and `.build/SHA256SUMS.txt`. Window management uses Accessibility and private macOS Spaces APIs. Compatibility can change across macOS releases.

## Credits

TabDeck is derived from Zimeng Xiong’s **Tabbed**, with a picker-based workflow, group resizing, tab appearance controls and an in-app shortcut editor. The original copyright notice is included in both the source tree and the app bundle. [Upstream source](https://github.com/ZimengXiong/tabbed/tree/9481b628767921bd1af1b90c4d7448282c9757b6) · [MIT license](LICENSE)
