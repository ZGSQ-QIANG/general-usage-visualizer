const { execFile, spawn } = require('node:child_process');
const fs = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');
const { StringDecoder } = require('node:string_decoder');
const { promisify } = require('node:util');

const execute = promisify(execFile);
const periods = { 300: 'short', 10080: 'week' };
const lifecycle = new Set(['task_started', 'task_complete', 'turn_aborted']);
const limit = 2 * 1024 * 1024;
const maxReply = 4 * 1024 * 1024;

function applyLimits(snapshot, response, time) {
  const raw = response?.rateLimits ?? response?.rate_limits ?? response;
  let accepted = false;
  for (const [key, fallback] of [['primary', 'short'], ['secondary', 'week']]) {
    const entry = raw?.[key];
    const used = entry?.usedPercent ?? entry?.used_percent;
    if (!Number.isFinite(used)) continue;
    const minutes = entry.windowDurationMins ?? entry.window_minutes;
    const period = minutes == null ? fallback : periods[minutes];
    if (!period) continue;
    const absolute = entry.resetsAt ?? entry.resets_at;
    const relative = entry.resetsInSeconds ?? entry.resets_in_seconds;
    const reset = Number.isFinite(absolute) ? absolute / (absolute > 1e12 ? 1000 : 1)
      : Number.isFinite(relative) ? time / 1000 + relative : snapshot[period]?.reset;
    snapshot[period] = { used: Math.max(0, Math.min(100, used)), reset, minutes };
    accepted = true;
  }
  return accepted;
}

class Sessions {
  constructor(root = process.env.CODEX_HOME || path.join(os.homedir(), '.codex')) {
    this.root = path.join(root, 'sessions');
    this.files = new Map();
  }

  async scan(now = new Date()) {
    const files = new Map();
    let quota;
    const root = await fs.realpath(this.root).catch(() => null);
    if (!root) { this.files = files; return { quota, active: false }; }
    for (let day = 0; day < 2; day++) {
      const date = new Date(now);
      date.setDate(date.getDate() - day);
      const month = String(date.getMonth() + 1).padStart(2, '0');
      const folder = path.join(root, String(date.getFullYear()), month, String(date.getDate()).padStart(2, '0'));
      const realDirectory = await fs.realpath(folder).catch(() => null);
      if (!realDirectory || realDirectory.toLowerCase() !== path.resolve(folder).toLowerCase()) continue;
      const entries = await fs.readdir(folder, { withFileTypes: true }).catch(() => []);
      for (const entry of entries) {
        if (!entry.isFile() || !entry.name.endsWith('.jsonl')) continue;
        const file = path.join(folder, entry.name);
        const old = this.files.get(file);
        const stat = await fs.lstat(file).catch(() => null);
        if (!stat?.isFile() || now - stat.mtimeMs >= 3_600_000) continue;
        if (old?.mtime === stat.mtimeMs && old?.size === stat.size && !old.pending) { files.set(file, old); continue; }
        const handle = await fs.open(file, 'r').catch(() => null);
        if (!handle) { if (old) files.set(file, old); continue; }
        try {
          const info = await handle.stat();
          const realFile = await fs.realpath(file).catch(() => null);
          if (!info.isFile() || info.nlink > 1 || !realFile || realFile.toLowerCase() !== file.toLowerCase()) continue;
          const prior = old && old.size <= stat.size && old.ino === info.ino ? old : null;
          let offset = prior?.offset ?? Math.max(0, stat.size - limit);
          let active = prior?.active ?? false;
          let skipping = prior?.skipping ?? offset > 0;
          let pending = false;
          for (let i = 0; i < 8 && offset < stat.size; i++) {
            const buffer = Buffer.alloc(Math.min(limit, stat.size - offset));
            const { bytesRead } = await handle.read(buffer, 0, buffer.length, offset);
            const data = buffer.subarray(0, bytesRead);
            if (skipping) {
              const newline = data.indexOf(10);
              skipping = newline < 0;
              offset += skipping ? bytesRead : newline + 1;
            } else {
              const end = data.lastIndexOf(10) + 1;
              if (end === 0 && bytesRead < limit) { pending = bytesRead < buffer.length; break; }
              if (end === 0) { offset += bytesRead; skipping = true; }
              else {
                offset += end;
                for (const line of data.toString('utf8', 0, end).split('\n')) {
                  if (!/rate_limits|task_started|task_complete|turn_aborted/.test(line)) continue;
                  let event;
                  try { event = JSON.parse(line); } catch { continue; }
                  if (event?.type !== 'event_msg') continue;
                  const kind = event.payload?.type;
                  if (lifecycle.has(kind)) active = kind === 'task_started';
                  if (kind === 'token_count' && event.payload.rate_limits) {
                    const time = Date.parse(event.timestamp);
                    if (Number.isFinite(time) && (!quota || time > quota.time)) quota = { time, raw: event.payload.rate_limits };
                  }
                }
              }
            }
            pending = offset < stat.size;
          }
          files.set(file, { mtime: stat.mtimeMs, size: stat.size, ino: info.ino, offset, active, skipping, pending });
        } catch {
          if (old) files.set(file, old);
        } finally { await handle.close(); }
      }
    }
    this.files = files;
    return { quota, active: [...files.values()].some(file => file.active) };
  }
}

async function discoverCli() {
  const program = path.join(process.env.SystemRoot, 'System32', 'WindowsPowerShell', 'v1.0', 'powershell.exe');
  const script = "$ErrorActionPreference='Stop'; [Console]::OutputEncoding=[Text.UTF8Encoding]::new(); " +
    "Get-AppxPackage | Where-Object { $_.Name -in 'OpenAI.Codex','OpenAI.ChatGPT' } | Sort-Object Version -Descending | " +
    'ForEach-Object { Join-Path $_.InstallLocation \'app\\resources\\codex.exe\' }';
  const opts = { windowsHide: true, encoding: 'utf8', timeout: 5000 };
  const results = await Promise.allSettled([
    execute(program, ['-NoProfile', '-NonInteractive', '-EncodedCommand', Buffer.from(script, 'utf16le').toString('base64')], opts),
    execute(path.join(process.env.SystemRoot, 'System32', 'where.exe'), ['codex.exe'], opts),
  ]);
  for (const result of results) {
    if (result.status !== 'fulfilled') continue;
    for (const candidate of result.value.stdout.trim().split(/\r?\n/)) {
      if (path.isAbsolute(candidate) && await fs.stat(candidate).then(stat => stat.isFile(), () => false)) return candidate;
    }
  }
  return null;
}

class QuotaMonitor {
  constructor(version, onChange) {
    this.version = version;
    this.onChange = onChange;
    this.snapshot = { source: 'waiting', active: false };
    this.latestEvent = 0;
    this.nextStart = 0;
  }

  start() {
    this.timer = setInterval(() => this.tick(), 750);
    this.tick();
  }

  stop() {
    this.stopped = true;
    clearInterval(this.timer);
    this.close();
  }

  sessionTracking(enabled) {
    if (enabled === Boolean(this.sessions)) return;
    this.sessions = enabled ? new Sessions() : null;
    if (!enabled && this.snapshot.active) { this.snapshot.active = false; this.onChange(this.snapshot); }
  }

  async tick() {
    if (this.pendingSince && Date.now() - this.pendingSince > 12_000) this.close();
    if (this.ready && !this.pendingSince && Date.now() - this.lastRead >= 15_000) this.read();
    if (!this.child && !this.finding && Date.now() >= this.nextStart) {
      this.finding = true;
      const executable = this.hint || await discoverCli();
      this.finding = false;
      if (this.stopped) return;
      if (executable) this.connect(executable);
      else { this.nextStart = Date.now() + 10_000; this.snapshot.source = 'missing'; this.onChange(this.snapshot); }
    }
    const reader = this.sessions;
    if (!reader || this.scanning) return;
    this.scanning = true;
    try {
      const { quota, active } = await reader.scan();
      if (this.stopped || this.sessions !== reader) return;
      const wasActive = this.snapshot.active;
      this.snapshot.active = active;
      if (quota && quota.time > this.latestEvent) this.accept(quota.raw, quota.time, 'session');
      if (wasActive !== active) {
        this.onChange(this.snapshot);
        if (!active && this.ready && !this.pendingSince) this.read();
      }
    } finally { this.scanning = false; }
  }

  connect(executable) {
    const child = spawn(executable, ['app-server'], { windowsHide: true, stdio: ['pipe', 'pipe', 'ignore'] });
    this.child = child;
    const close = () => { if (this.child === child) this.close(); };
    child.on('error', close);
    child.on('exit', close);
    child.stdin.on('error', close);
    const decoder = new StringDecoder('utf8');
    let rest = '';
    child.stdout.on('data', chunk => {
      if (this.child !== child) return;
      const lines = (rest + decoder.write(chunk)).split('\n');
      rest = lines.pop();
      if (rest.length > maxReply || lines.some(line => line.length > maxReply)) { close(); return; }
      for (const line of lines) this.receive(line);
    });
    this.pendingSince = Date.now();
    this.send({ id: 1, method: 'initialize', params: { clientInfo: {
      name: 'general-usage-visualizer', title: 'General Usage Visualizer', version: this.version,
    } } });
  }

  close() {
    const child = this.child;
    this.child = null;
    this.ready = false;
    this.pendingSince = 0;
    this.nextStart = Date.now() + 5000;
    if (!child) return;
    this.hint = null;
    child.stdin.destroy();
    child.kill();
  }

  send(message) {
    this.child?.stdin.write(JSON.stringify(message) + '\n');
  }

  read() {
    this.lastRead = this.pendingSince = Date.now();
    this.send({ id: 2, method: 'account/rateLimits/read' });
  }

  accept(raw, time, source) {
    if (applyLimits(this.snapshot, raw, time)) {
      this.snapshot.source = source;
      this.latestEvent = time;
      this.onChange(this.snapshot);
    }
  }

  receive(line) {
    let message;
    try { message = JSON.parse(line); } catch { return; }
    if (message?.method === 'account/rateLimits/updated') this.accept(message.params, Date.now(), 'push');
    else if (!message?.method && message?.id === 1 && message.result) {
      this.ready = true;
      this.send({ method: 'initialized' });
      this.read();
    } else if (!message?.method && message?.id === 2) {
      this.pendingSince = 0;
      if (this.latestEvent <= this.lastRead) this.accept(message.result, this.lastRead, 'read');
    } else if (message?.method && message.id != null) {
      this.send({ id: message.id, error: { code: -32601, message: 'Unsupported request' } });
    }
  }
}

module.exports = { applyLimits, Sessions, QuotaMonitor };
