const { app, BrowserWindow, screen } = require('electron');
const path = require('path');
const { exec } = require('child_process');

// 判断是否为开发环境 (Vite 默认在 dev 模式下运行)
const isDev = !app.isPackaged;

function createWindow() {
  // 获取主屏幕尺寸，用于初始定位
  const primaryDisplay = screen.getPrimaryDisplay();
  const { width } = primaryDisplay.workAreaSize;

  // 创建浏览器窗口
  const win = new BrowserWindow({
    width: 200,   // 初始宽度
    height: 120,   // Increased height for controls
    x: width - 220, // 默认定位在右上角
    y: 40,
    webPreferences: {
      nodeIntegration: false, // 安全性
      contextIsolation: true, // 安全性
      preload: path.join(__dirname, 'preload.cjs')
    },
    frame: false,       // 无边框
    transparent: true,  // 透明背景
    alwaysOnTop: true,  // 置顶
    hasShadow: false,   // 去除阴影，更像悬浮组件
    resizable: true,    // 允许调整大小
    movable: true,      // 允许移动
    skipTaskbar: true,  // (可选) 不在任务栏显示，像挂件一样
  });

  // [关键] Mac 全屏 PPT 覆盖的核心设置
  // 1. 在所有工作空间可见 (包括全屏应用的工作空间)
  win.setVisibleOnAllWorkspaces(true, { visibleOnFullScreen: true });
  // 2. 设置为 'screen-saver' 层级，这通常是最高层级，可以覆盖全屏应用
  win.setAlwaysOnTop(true, "screen-saver", 1);


  if (isDev) {
    // 开发模式加载 Vite 服务地址
    win.loadURL('http://localhost:5173');
    // win.webContents.openDevTools({ mode: 'detach' }); // 调试用
  } else {
    // 生产模式加载打包后的文件
    win.loadFile(path.join(__dirname, '../dist/index.html'));
  }

  // --- PPT Detection Logic ---
  let isPPTRunning = false;
  let isSlideshowActive = false;

  const checkPPTStatus = () => {
    // AppleScript to check if PowerPoint is running and if a slideshow window exists
    const script = `
      tell application "System Events"
        set appRunning to (name of processes) contains "Microsoft PowerPoint"
      end tell
      if appRunning then
        tell application "Microsoft PowerPoint"
          try
            set winCount to count of slide show windows
            if winCount > 0 then
              return "true " & winCount
            else
              return "false 0"
            end if
          on error
            return "false error"
          end try
        end tell
      else
        return "not-running"
      end if
    `;

    exec(`osascript -e '${script}'`, (error, stdout, stderr) => {
      if (error) {
        console.error('Error checking PPT status:', error);
        return;
      }

      const output = stdout.trim();
      console.log('PPT Check Output:', output);

      const status = output.startsWith('true') ? 'true' : 'false';

      if (status === "true") {
        if (!isSlideshowActive) {
          isSlideshowActive = true;
          win.webContents.send('ppt-status-change', 'started');
          console.log('PPT Slideshow Started (Event Sent)');
        }
      } else {
        if (isSlideshowActive) {
          isSlideshowActive = false;
          win.webContents.send('ppt-status-change', 'ended');
          console.log('PPT Slideshow Ended (Event Sent)');
        }
      }
    });
  };

  // Poll every 2 seconds
  const pptInterval = setInterval(checkPPTStatus, 2000);

  win.on('closed', () => {
    clearInterval(pptInterval);
  });
}

app.whenReady().then(() => {
  createWindow();

  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) {
      createWindow();
    }
  });
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') {
    app.quit();
  }
});
