<p align="center">
  <img src="docs/logo.png" width="128" alt="Meowmo logo">
</p>

<h1 align="center">Meowmo · 喵备忘</h1>

<p align="center">
  住在 macOS 菜单栏里的小猫，帮你记待办，到点喵一声提醒你。<br>
  A tiny cat in your macOS menu bar that keeps your to-dos and reminds you on time.
</p>

<p align="center">
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-orange">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-5.9%2B-orange">
  <img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-yellow">
</p>

<!-- 截图：把截图放到 docs/ 后取消注释
<p align="center"><img src="docs/screenshot-preview.png" width="360"> <img src="docs/screenshot-editor.png" width="420"></p>
-->

## 功能

- 🐱 **菜单栏小猫**：图标旁显示未完成数量；有待办到点时小猫变成橙色
- 👆 **一个浮窗搞定一切**：单击小猫打开，勾选、添加、改名、设提醒、分组都在里面，不需要任何格式语法
- 🗂 **自定义分组**：分组可以重命名、收起或展开，待办可以拖进不同的分组
- ⏰ **日期时间提醒**：每条待办都可以设提醒时间，到点会弹出系统通知
- 📌 **固定浮窗**：固定后点别处不会关闭，适合一边工作一边看
- ↔️ **随意摆放**：按住标题栏拖动浮窗，拖右下角调整大小，位置和大小都会记住
- 🌗 **深色模式**：橙黄主题，浅色和深色都适配
- 🪶 **轻量**：原生 Swift / SwiftUI，没有任何第三方依赖，内存只占几 MB

## 安装

### 方式一：下载（推荐）

1. 在 [Releases](../../releases) 页面下载 `Meowmo-v1.0.0.zip`，解压后把 `Meowmo.app` 拖进「应用程序」
2. 应用没有经过 Apple 公证，第一次打开会被系统拦住，按下面任选一种方式放行：
   - **macOS 14 及更早**：在 `Meowmo.app` 上右键，选「打开」
   - **macOS 15 及以后**：先双击一次（会被拦），然后到「系统设置 → 隐私与安全性」，点底部的「仍要打开」
   - **终端一行搞定**：`xattr -dr com.apple.quarantine /Applications/Meowmo.app`
3. 允许通知，否则到点时小猫没法提醒你

### 方式二：从源码构建

需要 macOS 13 及以上，以及 Xcode 或命令行工具（`xcode-select --install`）。

```bash
git clone https://github.com/hanyuchengap90/Meowmo.git
cd Meowmo
chmod +x build.sh
./build.sh            # 编译、安装到 ~/Applications 并启动
```

| 命令 | 作用 |
|---|---|
| `./build.sh` | 编译、安装并启动 |
| `./build.sh --no-install` | 只编译，产物在 `build/Meowmo.app` |
| `./build.sh --zip` | 打包发布版 `build/Meowmo.zip`（尽量同时包含 Apple 芯片和 Intel），用来发 Release |

## 使用

| 操作 | 效果 |
|---|---|
| 单击小猫 | 打开或关闭浮窗 |
| 右键小猫 | 菜单：固定、数据文件、开机自启、通知设置、退出 |
| 点圆圈 | 勾选或取消完成 |
| 双击待办 | 直接改名 |
| 鼠标移到待办上 | 出现 ⏰（设提醒）和 ✕（删除） |
| 拖动待办 | 调整顺序，或者拖到另一个分组 |
| 点分组标题 | 收起或展开 |
| 鼠标移到分组上 | 出现 ＋（添加待办）、✎（重命名）、🗑（删除） |
| 分组 ＋ 新建后按回车 | 在下面接着新建一条，连续录入 |
| 设提醒 | 选日期和时间，点 ✓ 确定 |
| 📌 按钮 | 固定浮窗，或者取消固定 |
| 拖标题栏 / 拖右下角 | 移动浮窗 / 调整大小（会记住） |
| 右键待办或分组 | 以上操作的菜单版 |
| `Esc` | 关闭浮窗 |

## 数据

所有数据只保存在本机，不联网：

```
~/Library/Application Support/Meowmo/data.json
```

文件是易读的 JSON 格式，备份时直接拷贝这个文件就行。右键小猫选择「在 Finder 中显示数据文件」可以快速找到它。

## 项目结构

```
Meowmo/
├── Sources/Meowmo/
│   ├── App.swift            # 入口、菜单栏、浮窗显示与位置记忆
│   ├── Store.swift          # 数据模型与读写（JSON）
│   ├── Reminder.swift       # 到点提醒（系统通知）
│   ├── CatIcon.swift        # 菜单栏小猫图标（矢量绘制）
│   ├── PreviewPanel.swift   # 浮窗：全部界面与交互、拖动/拉伸
│   ├── Components.swift     # 通用组件、时间选择、输入框、拖放
│   └── Theme.swift          # 主题色、日期格式
├── Resources/
│   ├── Info.plist
│   └── AppIcon.png
├── docs/                    # README 用到的图片
├── build.sh
├── CHANGELOG.md
└── LICENSE
```

> 开发说明：项目刻意不使用 `@State` / `@StateObject` 等需要宏插件的写法，界面状态统一放在 `ObservableObject` 里，所以只装命令行工具、不装完整 Xcode 也能编译。

## 路线图

- [ ] 重复提醒（每天 / 每周）
- [ ] 全局快捷键呼出
- [ ] iCloud 同步
- [ ] 英文界面

欢迎提 Issue 和 PR。

## License

[MIT](LICENSE)
