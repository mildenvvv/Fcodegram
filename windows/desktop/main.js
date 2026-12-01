// Fcodegram Desktop v2.0 — Electron Main Process
// Smooth 60-120fps macOS-style glass wrapper over Telegram Web K with persistent config & Anti-Delete store.
const { app, BrowserWindow, ipcMain, shell } = require('electron');
const fs = require('fs');
const path = require('path');

app.commandLine.appendSwitch('enable-gpu-rasterization');
app.commandLine.appendSwitch('enable-zero-copy');
app.commandLine.appendSwitch('ignore-gpu-blocklist');

const DEFAULT_CONFIG = {
  // Accounts
  alwaysOffline: false,
  hideSelfPhone: false,
  showProfileId: true,
  profileMaskEnabled: true,
  profileMaskTarget: '',
  profileMaskAs: '',
  // Shadow Ban (hides from DMs, groups, channels, Archive)
  shadowBanEnabled: true,
  shadowBanList: [],
  // Messages
  keepDeletedMessages: true,
  dimDeletedBroom: true,
  keepTtlMessages: true,
  blockTyping: false,
  blockReadReceipts: false,
  stripNoForwards: true,
  disableSpoilers: false,
  // Gifts
  giftSlugRender: true,
  giftSearchSort: true,
  giftMultiCount: 1,
  // Appearance
  themeMode: 'purple', // 'purple' (macOS Kurganium/Patchgram Glass) | 'oled' (Benzinogram Pure Black)
  macosFloatingUi: true,
  hideBirthdays: true,
  hideStories: false,
  disableAds: true,
};

function cfgPath() {
  return path.join(app.getPath('userData'), 'fcodegram_config.json');
}

function delPath() {
  return path.join(app.getPath('userData'), 'fcodegram_deleted.json');
}

function readJson(p, fallback) {
  try {
    if (fs.existsSync(p)) {
      return Object.assign({}, fallback, JSON.parse(fs.readFileSync(p, 'utf8')));
    }
  } catch (_) {}
  return Array.isArray(fallback) ? [...fallback] : { ...fallback };
}

function readJsonRaw(p, fallback) {
  try {
    if (fs.existsSync(p)) return JSON.parse(fs.readFileSync(p, 'utf8'));
  } catch (_) {}
  return fallback;
}

function writeJson(p, obj) {
  try {
    fs.mkdirSync(path.dirname(p), { recursive: true });
    fs.writeFileSync(p, JSON.stringify(obj, null, 2), 'utf8');
  } catch (_) {}
}

let mainWin = null;

function createWindow() {
  mainWin = new BrowserWindow({
    width: 1280,
    height: 820,
    minWidth: 820,
    minHeight: 560,
    title: 'Fcodegram',
    backgroundColor: '#000000',
    titleBarStyle: 'hidden',
    titleBarOverlay: {
      color: '#0b0b0e',
      symbolColor: '#ffffff',
      height: 32,
    },
    autoHideMenuBar: true,
    webPreferences: {
      partition: 'persist:fcodegram',
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      spellcheck: true,
    },
  });

  // Clean user-agent so Telegram Web K loads full desktop features smoothly
  const ua = mainWin.webContents.getUserAgent().replace(/Electron\/[^\s]+\s?/g, '').replace(/fcodegram-desktop\/[^\s]+\s?/g, '');
  mainWin.webContents.setUserAgent(ua);

  const cssText = fs.readFileSync(path.join(__dirname, 'styles', 'fcodegram_macos.css'), 'utf8');
  const jsText  = fs.readFileSync(path.join(__dirname, 'inject', 'fcodegram_web.js'), 'utf8');

  mainWin.webContents.on('did-finish-load', async () => {
    try {
      await mainWin.webContents.insertCSS(cssText);
      await mainWin.webContents.executeJavaScript(jsText, true);
    } catch (e) {
      console.error('Fcodegram inject error:', e);
    }
  });

  mainWin.webContents.setWindowOpenHandler(({ url }) => {
    if (url.startsWith('https://web.telegram.org')) {
      return { action: 'allow' };
    }
    shell.openExternal(url);
    return { action: 'deny' };
  });

  mainWin.loadURL('https://web.telegram.org/k/');
}

ipcMain.handle('fc:getConfig', () => readJson(cfgPath(), DEFAULT_CONFIG));
ipcMain.handle('fc:saveConfig', (_ev, nextCfg) => {
  const merged = Object.assign({}, DEFAULT_CONFIG, nextCfg || {});
  writeJson(cfgPath(), merged);
  if (mainWin && !mainWin.isDestroyed()) {
    const barColor = merged.themeMode === 'oled' ? '#000000' : '#0b0b0f';
    try { mainWin.setTitleBarOverlay({ color: barColor, symbolColor: '#ffffff', height: 32 }); } catch (_) {}
  }
  return merged;
});

ipcMain.handle('fc:getDeleted', () => readJsonRaw(delPath(), []));
ipcMain.handle('fc:saveDeleted', (_ev, list) => {
  const trimmed = Array.isArray(list) ? list.slice(0, 500) : [];
  writeJson(delPath(), trimmed);
  return trimmed;
});

app.whenReady().then(() => {
  createWindow();
  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit();
});
