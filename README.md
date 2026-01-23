# PPT Timer

<div align="center">

一个专为 macOS 设计的**悬浮计时器应用**，完美适配 PowerPoint 演示场景。

[功能特性](#功能特性) • [安装使用](#安装使用) • [开发](#开发) • [技术栈](#技术栈)

</div>

---

## 功能特性

- 🎯 **悬浮置顶** - 即使在全屏 PPT 时也始终显示在最顶层
- 🎨 **极简设计** - 半透明毛玻璃效果，模仿 FlyClock 美学
- ⏰ **三种模式**
  - 时钟：显示当前时间
  - 倒计时：支持自定义时长（点击编辑）
  - 秒表：精确到毫秒
- 🔗 **PPT 联动** - 检测到幻灯片放映自动开始倒计时
- 🖱️ **可拖拽** - 自由调整窗口位置
- 🎛️ **悬停控制** - 鼠标悬停显示控制面板

## 安装使用

### 下载安装

1. 前往 [Releases](../../releases) 下载最新版本
2. 打开 `.dmg` 文件
3. 将 `PPT Timer.app` 拖拽到"应用程序"文件夹
4. 启动应用

### 权限设置

首次使用时，macOS 会请求**自动化权限**以检测 PowerPoint 状态。

如未弹出权限请求，请前往：
```
系统设置 → 隐私与安全性 → 自动化 → PPT Timer
```
勾选 **Microsoft PowerPoint**。

### 使用说明

1. **切换模式** - 鼠标悬停，点击时钟/计时器/秒表图标
2. **自定义倒计时** - 在倒计时模式下，点击时间数字编辑（格式：`MM:SS`）
3. **PPT 联动** - 打开 PowerPoint 并播放幻灯片，计时器自动开始
4. **拖拽定位** - 点击并拖拽窗口到任意位置

## 开发

### 环境要求

- Node.js 16+
- macOS 10.15+
- Microsoft PowerPoint

### 本地运行

```bash
# 安装依赖
npm install

# 启动开发服务器
npm run dev
```

### 构建打包

```bash
# 构建生产版本
npm run build

# 输出文件位于 release/ 目录
```

## 技术栈

- **前端**: React 19 + Vite 7
- **桌面**: Electron 40
- **图标**: Lucide React
- **打包**: electron-builder
- **系统集成**: AppleScript (PPT 检测)

## 项目结构

```
PPT_Timer/
├── electron/           # Electron 主进程
│   ├── main.cjs       # 窗口管理、PPT 检测
│   └── preload.cjs    # IPC 桥接
├── src/
│   ├── components/
│   │   └── Clock.jsx  # 核心计时器组件
│   ├── App.jsx
│   └── index.css      # 全局样式
├── public/
│   └── icon.png       # 应用图标
└── package.json
```

## 许可证

MIT License

## 致谢

- 设计灵感来自 [FlyClock](https://www.flyclockapps.com/)
- 使用 [Electron](https://www.electronjs.org/) 构建
