const { app, BrowserWindow, dialog, ipcMain, Menu, screen, Tray } = require('electron');
const { spawn } = require('node:child_process');
const fs = require('node:fs/promises');
const path = require('node:path');
const readline = require('node:readline');
const { pathToFileURL } = require('node:url');
const { panelLayout, interactiveAt } = require('./layout.cjs');
const { QuotaMonitor } = require('./quota.cjs');
const { Preferences } = require('./preferences.cjs');
const { paw } = require('./paw.cjs');

const demo = process.argv.includes('--demo');
const smoke = process.argv.includes('--smoke-test');
const liveSmoke = process.argv.includes('--live-smoke-test');
const isolated = demo || smoke || liveSmoke;
const page = path.join(__dirname, 'web', 'overlay.html');
const pageUrl = pathToFileURL(page).href;
let panel, tray, prefs, monitor, tracker, trackerRetry, frameTimer;
let target, layout, layoutKey, lastImage, lastTip, lastTitle;
let titleEdge = 0;
let ready = false, quitting = false, opened = false, buttons = 0;
let regions = [];
let windowShape = [], shapeScale = 1, lastShape;
let snapshot = { source: 'waiting', active: false };

function call(method, ...args) {
  if (!ready || !panel || panel.isDestroyed()) return Promise.resolve();
  const input = JSON.stringify(args);
  return panel.webContents.executeJavaScript(`window.${method}(...${input})`).catch(() => {});
}

function publish(next = snapshot) {
  snapshot = next;
  void call('receiveQuota', snapshot);
  if (!tray) return;
  const selected = prefs.values.period === 'week' ? (snapshot.week || snapshot.short) : (snapshot.short || snapshot.week);
  const remaining = selected ? Math.round(100 - selected.used) : null;
  if (remaining !== lastImage) { lastImage = remaining; tray.setImage(paw(remaining)); }
  const tip = ['Codex 额度', ...[['5 小时', snapshot.short], ['每周', snapshot.week]].map(([label, quota]) =>
    quota ? `${label} 剩余 ${Math.round(100 - quota.used)}%` + (quota.reset ? ` · ${new Date(quota.reset * 1000).toLocaleString('zh-CN', { hour12: false })} 重置` : '') : `${label} 暂无数据`)].join('\n');
  if (tip !== lastTip) { lastTip = tip; tray.setToolTip(tip); }
}

function dismiss() {
  if (!opened) return;
  opened = false;
  void call('toggleSettingsPop', false);
}

function applyWindowShape() {
  if (!tracker || !layout || !windowShape.length || tracker.stdin.destroyed) return;
  const { width, height } = layout.bounds;
  const shape = windowShape.map(([left, top, right, bottom]) => [Math.max(0, left), Math.max(0, top),
    Math.min(width, right), Math.min(height, bottom)].map(value => Math.round(value * shapeScale)).join(',')).join(';');
  if (shape === lastShape) return;
  lastShape = shape;
  tracker.stdin.write(`${shape}\n`);
}

function updatePanel() {
  if (!ready || panel.isDestroyed()) return;
  let box = target;
  if (demo || smoke) {
    const { workArea } = screen.getPrimaryDisplay();
    const width = Math.min(1060, workArea.width - 32);
    box = { x: workArea.x + Math.round((workArea.width - width) / 2), y: workArea.y + Math.round(workArea.height / 3),
      width, height: 600, left: 0, right: width };
  }
  if (!box) {
    if (panel.isVisible()) panel.hide();
    dismiss();
    layout = null;
    return;
  }
  const window = demo || smoke ? box : screen.screenToDipRect(null, box);
  const scale = window.width / box.width;
  window.left = Math.max(0, Math.round(box.left * scale));
  window.right = Math.min(window.width, Math.round(box.right * scale));
  const display = screen.getDisplayMatching(window);
  shapeScale = display.scaleFactor;
  layout = panelLayout(window, display.workArea, opened);
  if (!layout) { if (panel.isVisible()) panel.hide(); dismiss(); return; }
  titleEdge = Math.round((box.titleEdge || 0) * scale);
  const titleFree = box.titleFree >= 0 ? Math.round(box.titleFree * scale) : -1;
  const title = `${titleEdge}:${titleFree}`;
  if (title !== lastTitle) {
    lastTitle = title;
    void panel.webContents.executeJavaScript(`window.titleEdge = ${titleEdge}; window.titleFree = ${titleFree}`).catch(() => {});
  }
  const key = JSON.stringify(layout);
  if (key !== layoutKey) {
    layoutKey = key;
    panel.setBounds(layout.bounds);
    void call('updateTitleOffset', layout.offset, layout.inset);
    void call('useSplitLayout', layout.split);
  }
  applyWindowShape();
  if (!panel.isVisible()) {
    panel.showInactive();
    panel.setAlwaysOnTop(true, 'floating');
  }
}

function readWindows() {
  const file = path.join(__dirname.replace(/app\.asar$/, 'app.asar.unpacked'), 'window-tracker.exe');
  const nativeWindow = panel.getNativeWindowHandle().readBigUInt64LE().toString();
  const child = spawn(file, [nativeWindow], { windowsHide: true, stdio: ['pipe', 'pipe', 'ignore'] });
  tracker = child;
  child.stdin.on('error', () => {});
  const reconnect = () => {
    if (tracker !== child) return;
    tracker = null;
    lastShape = undefined;
    target = null;
    if (!quitting) trackerRetry = setTimeout(readWindows, 1500);
  };
  child.on('error', reconnect);
  child.on('exit', reconnect);
  readline.createInterface({ input: child.stdout }).on('line', line => {
    if (tracker !== child) return;
    let next;
    try { next = JSON.parse(line); } catch { return; }
    if (opened && (next.buttons & ~buttons) && !interactiveAt(screen.getCursorScreenPoint(), layout, regions, titleEdge)) dismiss();
    buttons = next.buttons;
    const oldRail = target?.existingQuota;
    if (target?.id !== next.window?.id) dismiss();
    target = next.window;
    if (target?.cli && monitor) monitor.hint = target.cli;
    if (oldRail !== target?.existingQuota) updateQuotaRail();
  });
}

function updateQuotaRail() {
  const selection = prefs.values.quotaRail || 'auto';
  void call('useExistingQuotaRail', selection === 'existing' || (selection === 'auto' && Boolean(target?.existingQuota)));
}

async function showGuide() {
  const { response, checkboxChecked } = await dialog.showMessageBox({
    type: 'info', title: '设置额度和宠物追逐', message: 'Codex 额度组件',
    detail: '组件通过本机 Codex 查询额度，使用 Windows UI Automation 定位对话区。实时追逐只提取本机会话中的额度和任务事件，不保存或上传聊天正文。',
    checkboxLabel: '读取本机会话事件，实时追逐', checkboxChecked: prefs.values.sessions ?? false,
    buttons: ['保存设置', '取消'], cancelId: 1, defaultId: 0, noLink: true,
  });
  if (response === 0 && !quitting) {
    prefs.set('sessions', checkboxChecked);
    monitor?.sessionTracking(checkboxChecked);
  }
}

function restart() {
  app.relaunch();
  app.quit();
}

function installTray() {
  tray = new Tray(paw(null));
  const menu = [
    { label: '使用引导与权限…', click: () => void showGuide() },
    { label: '宠物', submenu: [['布偶猫', 'cat'], ['西高地', 'dog']].map(([label, value]) => ({
      label, click: () => { prefs.set('skin', value); void call('preference', 'skin', value); },
    })) },
    { label: '额度条', submenu: [['自动检测', 'auto'], ['显示组件额度', 'independent'], ['使用已存在的额度条', 'existing']].map(([label, value]) => ({
      label, click: () => { prefs.set('quotaRail', value); updateQuotaRail(); },
    })) },
    { label: '重启组件', click: restart },
    { label: '退出', click: () => app.quit() },
  ];
  if (demo) menu.unshift(
    { label: '开始演示追逐', click: () => publish({ ...snapshot, active: true }) },
    { label: '结束演示追逐', click: () => publish({ ...snapshot, active: false }) });
  tray.setContextMenu(Menu.buildFromTemplate(menu));
}

function createPanel() {
  panel = new BrowserWindow({
    title: 'General Usage Visualizer · Codex 宠物', width: 1000, height: 108, show: false,
    transparent: true, frame: false, focusable: false, alwaysOnTop: true, skipTaskbar: true,
    resizable: false, movable: false, hasShadow: false, fullscreenable: false,
    webPreferences: { preload: path.join(__dirname, 'preload.cjs'), sandbox: true, contextIsolation: true,
      nodeIntegration: false, backgroundThrottling: false, devTools: false },
  });
  panel.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  panel.webContents.on('will-navigate', event => event.preventDefault());
  const listen = (event, handler) => ipcMain.on(`overlay:${event}`, (ipc, data) => {
    if (ipc.sender === panel.webContents && ipc.senderFrame?.url === pageUrl) handler(data);
  });
  listen('hitRegions', next => {
    if (Array.isArray(next)) regions = next.slice(0, 5).filter(rect => Array.isArray(rect) && rect.length === 4 && rect.every(Number.isFinite));
  });
  listen('windowShape', next => {
    if (!Array.isArray(next)) return;
    windowShape = next.slice(0, 8).filter(rect => Array.isArray(rect) && rect.length === 4 && rect.every(Number.isFinite));
    applyWindowShape();
  });
  listen('popoverOpen', next => { if (typeof next === 'boolean') { opened = next; updatePanel(); } });
  listen('preferenceChanged', pair => {
    if (!Array.isArray(pair) || pair.length !== 2 || pair[0] === 'sessions') return;
    if (prefs.set(...pair)) publish();
  });
  listen('restartCompanion', restart);
  return panel.loadFile(page);
}

async function verifyDemo() {
  if (paw(76).isEmpty()) throw new Error('Failed to create the Windows tray icon');
  const test = async expression => {
    if (!await panel.webContents.executeJavaScript(expression)) throw new Error(`Overlay smoke test failed: ${expression}`);
  };
  await test('!document.getElementById("pet").hidden && document.getElementById("short").textContent.includes("76%")');
  const previews = process.env.USAGE_VISUALIZER_PREVIEW_DIR;
  if (previews) await fs.writeFile(path.join(previews, 'ragdoll-windows.png'), (await panel.webContents.capturePage()).toPNG());
  await call('preference', 'skin', 'dog');
  await test('document.body.dataset.skin === "dog" && getComputedStyle(document.getElementById("rest")).backgroundImage.includes("dog-rest.png")');
  if (previews) {
    await panel.webContents.executeJavaScript(`(async () => {
      const sprite = new Image();
      sprite.src = 'dog-rest.png';
      await sprite.decode();
      await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)));
    })()`);
    await fs.writeFile(path.join(previews, 'westie-windows.png'), (await panel.webContents.capturePage()).toPNG());
  }
  await panel.webContents.executeJavaScript('document.getElementById("style-toggle").click()');
  await test('!document.getElementById("settings-pop").hidden');
  if (!opened) throw new Error('Settings did not notify the Windows host');
  dismiss();
  await test('document.getElementById("settings-pop").hidden');
  console.log('Windows overlay smoke test passed (cat, dog, quota, settings and dismiss).');
  app.quit();
}

async function launch() {
  prefs = new Preferences(app.getPath('userData'));
  if (!smoke && !liveSmoke) installTray();
  await createPanel();
  ready = true;
  await panel.webContents.executeJavaScript('window.allowCompactRunway = true');
  if (!isolated) for (const [key, value] of Object.entries(prefs.values)) {
    if (key !== 'sessions' && key !== 'quotaRail') await call('preference', key, value);
  }
  updateQuotaRail();
  readWindows();
  frameTimer = setInterval(updatePanel, 16);
  if (demo || smoke) {
    const start = Date.now() / 1000;
    publish({ source: 'demo', active: false, short: { used: 24, reset: start + 6400 }, week: { used: 6, reset: start + 180000 } });
    if (demo) setInterval(() => {
      if (!snapshot.active) return;
      snapshot.short.used = Math.min(100, snapshot.short.used + 4);
      snapshot.week.used = snapshot.short.used / 4;
      publish();
    }, 1200).unref();
    if (smoke) setTimeout(() => verifyDemo().catch(fail), 450);
  } else {
    const deadline = Date.now() + 15_000;
    monitor = new QuotaMonitor(app.getVersion(), next => {
      publish(next);
      if (liveSmoke && (next.short || next.week)) {
        console.log(`Live Codex quota read succeeded (5-hour=${Boolean(next.short)}, weekly=${Boolean(next.week)}).`);
        app.quit();
      }
    });
    monitor.sessionTracking(!liveSmoke && prefs.values.sessions === true);
    monitor.start();
    if (liveSmoke) setTimeout(() => fail(new Error('Live Codex quota read timed out')), Math.max(0, deadline - Date.now())).unref();
  }
}

function fail(error) {
  console.error(error);
  if (!isolated) dialog.showErrorBox('General Usage Visualizer', String(error.message || error));
  app.exit(1);
}

app.setName('General Usage Visualizer');
app.setAppUserModelId('local.general-usage-visualizer.community');
if (isolated) app.setPath('userData', path.join(app.getPath('temp'), `general-usage-visualizer-${process.pid}`));
if (isolated || app.requestSingleInstanceLock()) {
  app.on('second-instance', () => { if (!quitting && ready) void showGuide(); });
  app.on('before-quit', () => {
    quitting = true;
    clearTimeout(trackerRetry);
    clearInterval(frameTimer);
    tracker?.stdin.destroy();
    tracker?.kill();
    monitor?.stop();
    tray?.destroy();
  });
  app.whenReady().then(launch).catch(fail);
} else app.quit();
