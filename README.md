# PPT Timer

<div align="center">

一个专为 macOS 原生打造的**超轻量悬浮计时器**（Swift + SwiftUI，安装包仅 ~1.4 MB），完美适配 PowerPoint 全屏演示场景。

[功能特性](#功能特性) • [安装使用](#安装使用) • [开发与打包](#开发与打包) • [项目结构](#项目结构)

</div>

---

## 功能特性

- 🎯 **全屏 PPT 置顶不抢焦点** - 基于原生 `NSPanel`（`.nonactivatingPanel` + `.screenSaver` 层级），即使在全屏幻灯片放映中也始终悬浮在最顶层，点击控制按钮或拖拽时不会打断 PowerPoint 翻页焦点
- 🪶 **极致轻量** - 零第三方依赖，纯 Swift + SwiftUI + AppKit，DMG 安装包约 **1.4 MB**，瞬时启动
- 🎨 **原生毛玻璃美学** - 使用系统 `NSVisualEffectView` 毛玻璃材质，悬停显示控制栏，移开自动隐匿
- ⏰ **三种模式（精准无漂移计时）**
  - **时钟**：显示当前时间（24 小时制）
  - **倒计时**：支持自定义时长（点击数字编辑 `MM:SS`，支持 `Enter` 保存 / `Esc` 取消）、快捷预设（`1m / 5m / 10m / 15m`）、最后 30 秒琥珀色提醒及归零红框脉冲提示
  - **秒表**：基于单调时钟精确到 0.01 秒
- 🔗 **PowerPoint 联动** - 后台检测幻灯片放映状态：开始放映自动切入倒计时并启动，结束放映自动暂停
- 🖱️ **自由拖拽与记忆** - 按住悬浮窗即可流畅拖动，自动记住窗口位置与倒计时时长；顶部菜单栏托盘支持显示/隐藏、模式切换、重置位置与退出

## 安装使用

### 下载安装

1. 前往 [Releases](../../releases) 下载最新 `.dmg` 文件（或自行运行 `./scripts/build-dmg.sh` 打包）
2. 打开 `.dmg` 文件，将 `PPT Timer.app` 拖拽到 **Applications** 文件夹
3. 启动应用（若首次打开提示未验证开发者，请前往「系统设置 → 隐私与安全性」允许运行）

### 自动化权限设置

首次使用时，macOS 会请求**自动化权限**以检测 PowerPoint 放映状态。如未弹出，可手动前往：

```
系统设置 → 隐私与安全性 → 自动化 → PPT Timer
```

勾选 **Microsoft PowerPoint**。

### 使用说明

1. **悬停控制** - 鼠标移入计时器悬浮窗即可显示模式切换、启停、重置、倒计时预设及退出按钮
2. **自定义倒计时** - 倒计时模式下，单击时间数字直接输入（支持 `MM:SS` 或纯分钟数，`Enter` 保存，`Esc` 取消）
3. **拖拽定位** - 按住悬浮窗任意非按钮区域拖动到屏幕任意位置
4. **菜单栏托盘** - 点击 macOS 顶部菜单栏 `⏱` 图标可显示/隐藏悬浮窗、切换模式、重置位置或退出

## 开发与打包

### 环境要求

- macOS 13.0+
- Xcode Command Line Tools（Swift 5.9+）
- Microsoft PowerPoint（用于 PPT 联动功能）

### 本地运行与测试

```bash
swift run PPTTimer
swift run PPTTimerTests
```

### 打包 macOS 安装包（.app / .dmg / .zip）

```bash
./scripts/build-dmg.sh
```

构建产物将输出至 `release/` 目录。

## 技术栈

- **语言与框架**: Swift + SwiftUI + AppKit（零第三方依赖）
- **构建系统**: Swift Package Manager
- **系统集成**: AppleScript（`osascript` 检测 PowerPoint 幻灯片状态）

## 项目结构

```
PPT-Timer/
├── Package.swift                 # SwiftPM 工程配置
├── Sources/
│   ├── PPTTimer/
│   │   └── PPTTimerApp.swift     # 应用入口、单实例锁与菜单栏托盘
│   └── PPTTimerCore/
│       ├── FloatingPanel.swift   # 原生非激活悬浮窗（全屏置顶、位置持久化）
│       ├── TimerStore.swift      # 时钟 / 倒计时 / 秒表状态机
│       ├── PPTMonitor.swift      # PowerPoint 放映状态后台监控
│       └── TimerView.swift       # SwiftUI 毛玻璃悬浮 UI 与悬停交互
├── Tests/
│   └── PPTTimerTests/
│       └── PPTTimerTests.swift   # 解析、计时与 PPT 状态机单元测试
├── Assets/
│   └── icon.png                  # 应用图标源文件
└── scripts/
    └── build-dmg.sh              # 一键编译、签名与 DMG/ZIP 打包脚本
```

## 许可证

MIT License

## 致谢

- 设计灵感来自 [FlyClock](https://www.flyclockapps.com/)
