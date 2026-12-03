# TabDeck

[English](README.en.md)

TabDeck 是一款 macOS 菜单栏工具，可以给不同应用中已经打开的窗口加上一条共用标签栏。每个标签对应一个具体窗口。点击标签，对应窗口就会来到前台，并使用这一组的位置和大小。

例如，你可以把 Claude、ChatGPT 和一个 Chrome 窗口编成一组，让另一个 Chrome 窗口继续单独使用。各个应用保留自己的原生界面和登录状态，无需配置 API Key。

![TabDeck 原生标签栏演示，在 ChatGPT、Claude 和 Grok Bot 三个示例标签间切换](docs/tab-strip.gif)

*上图用示例窗口信息驱动实际的原生标签栏，选中效果为「银白追光」。首次安装默认关闭动效。*

## 安装

1. 从[最新版本](https://github.com/chordC-zh/TabDeck/releases/latest)下载 **TabDeck-Mac.zip**。发布包适用于 **Apple 芯片 Mac，macOS 14 或更新版本**。
2. 解压，将 **TabDeck.app** 拖入「应用程序」，再打开。此版本使用本地签名，尚未经过 Apple 公证。如果系统首次拦截，确认下载来源后，可到「系统设置 → 隐私与安全性」选择「仍要打开」。[Apple 的操作说明](https://support.apple.com/zh-cn/102445)
3. 在「系统设置 → 隐私与安全性 → 辅助功能」中允许 TabDeck。它需要这项权限读取窗口列表、切换焦点和调整窗口大小。首次使用会弹出窗口选择器。

## 第一次编组

先在当前桌面打开想编组的普通窗口。点菜单栏的 TabDeck 图标，选择「选择窗口，新建标签组…」，勾选至少两个窗口。随后可以直接在标签栏操作。

| 想做什么 | 怎么操作 |
| --- | --- |
| 添加或移出窗口 | 点标签栏的加号添加；右键标签，选择「移出标签组」 |
| 在组内切换 | 点标签，或用 Option + 1–9 选择；Option + Tab 切到下一个，按住 Shift 则反向切换 |
| 调整整组尺寸 | 拖动当前窗口边缘；双击标签栏，在最大可用尺寸和原尺寸之间切换 |
| 暂时收起来 | 点标签栏左侧黄色按钮最小化整组，从菜单栏恢复 |
| 切去组外应用 | 照常用 ⌘Tab。标签栏会随组内窗口让开，切回来时恢复 |
| 找到当前标签 | 「设置 → 选中态」可选关闭、玻璃潮汐、双光融合、三格追光、银白追光 |
| 调整配色和宽度 | 右键标签选色；在设置中选择 160、220 或 280 点的初始宽度，空间不足时标签自动收窄 |

快捷键可以在「设置 → 键盘快捷键…」里修改。颜色、宽度与选中态偏好在本机保存。退出 TabDeck 会释放窗口，应用继续运行；下次打开后需要重新选择要编组的窗口。

## 工作方式

TabDeck 使用 Swift、AppKit 和 SwiftUI，通过 macOS 辅助功能管理现有窗口。锁屏后再解锁，正在运行的 TabDeck 会保留已有分组。窗口组只在本次运行期间有效。处理窗口所属桌面时，TabDeck 还会用到 macOS 的私有窗口接口，系统更新可能影响兼容性。

## 从源码构建

在装有 Apple Command Line Tools 的 Mac 上，从仓库根目录运行（没有工具时可先执行 `xcode-select --install`）：

```sh
python3 scripts/build.py
```

脚本编译 arm64 可执行文件、打包图标和许可证、进行本地签名，并校验压缩包。产物为 `.build/TabDeck-Mac.zip` 和 `.build/SHA256SUMS.txt`。在同一目录可运行 `shasum -a 256 -c SHA256SUMS.txt` 核对下载或构建的 ZIP。

`Sources/` 中的 `Group/` 管理窗口组，`Accessibility/` 与 macOS 通信，`UI/` 绘制标签及选中动效。欢迎通过 Issues 反馈问题；复现步骤、macOS 版本、受影响的应用和窗口切换方式最有帮助。

## 致谢与许可

TabDeck 基于 Zimeng Xiong 的 **Tabbed** 开发。这个版本延续了原作管理原生窗口的思路，加入了窗口选择器、整组尺寸同步、标签颜色和宽度、应用内快捷键设置及选中动效等改动。[上游项目](https://github.com/ZimengXiong/tabbed) · [分支起点](https://github.com/ZimengXiong/tabbed/commit/9481b628767921bd1af1b90c4d7448282c9757b6)

本项目按 MIT 许可证分发，保留原作者的版权声明。应用名称和图标用于展示受管理的窗口。[许可证全文](LICENSE)
