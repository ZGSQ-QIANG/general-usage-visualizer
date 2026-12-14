const assert = require('node:assert/strict');
const fs = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');
const { test } = require('node:test');
const { panelLayout, interactiveAt } = require('../src/layout.cjs');
const { applyLimits, Sessions, QuotaMonitor } = require('../src/quota.cjs');
const { Preferences } = require('../src/preferences.cjs');

test('places the pet outside a restored window and inside a maximized or split window', () => {
  const work = { x: -1200, y: 0, width: 1200, height: 760 };
  const codex = { x: -1190, y: 70, width: 1050, height: 650, left: 250, right: 1050 };
  const restored = panelLayout(codex, work, false);
  assert.deepEqual(restored, { bounds: { x: -940, y: 23, width: 800, height: 164 }, inset: false, offset: 47, split: false });
  const split = panelLayout({ ...codex, y: 0, right: 840 }, work, true);
  assert.deepEqual(split, { bounds: { x: -940, y: 0, width: 590, height: 336 }, inset: true, offset: 0, split: true });
  assert.equal(panelLayout({ ...codex, right: 510 }, work, false), null);
});

test('transparent space and Codex title controls get clicks while pet and settings accept them', () => {
  const layout = { bounds: { x: 100, y: 150, width: 800, height: 256 }, offset: 47 };
  const regions = [[110, 20, 75, 48], [310, 59, 30, 24], [300, 115, 224, 128]];
  assert.equal(interactiveAt({ x: 240, y: 175 }, layout, regions), true);
  assert.equal(interactiveAt({ x: 240, y: 210 }, layout, regions), false);
  assert.equal(interactiveAt({ x: 415, y: 225 }, layout, regions), true);
  assert.equal(interactiveAt({ x: 490, y: 345 }, layout, regions), true);
  assert.equal(interactiveAt({ x: 730, y: 342 }, layout, regions), false);
});

test('recognizes split and weekly-only quotas, relative reset and sparse updates', () => {
  const snapshot = {};
  assert.equal(applyLimits(snapshot, { rateLimits: { primary: { usedPercent: 21, windowDurationMins: 10080, resetsAt: 1_800_000_000_000 } } }, 0), true);
  assert.equal(snapshot.short, undefined);
  assert.deepEqual(snapshot.week, { used: 21, reset: 1_800_000_000, minutes: 10080 });
  applyLimits(snapshot, { rate_limits: { primary: { used_percent: -3, window_minutes: 300, resets_in_seconds: 300 }, secondary: { used_percent: 101 } } }, 1_000_000);
  assert.equal(snapshot.short.used, 0);
  assert.equal(snapshot.short.reset, 1300);
  assert.equal(snapshot.week.used, 100);
  assert.equal(snapshot.week.reset, 1_800_000_000);
  assert.equal(applyLimits(snapshot, {}, 0), false);
});

test('a pending app-server read cannot overwrite a newer quota update', () => {
  const monitor = new QuotaMonitor('test', () => {});
  monitor.lastRead = Date.now() - 100;
  monitor.receive(JSON.stringify({ method: 'account/rateLimits/updated', params: { primary: { usedPercent: 25 } } }));
  monitor.receive(JSON.stringify({ id: 2, result: { primary: { usedPercent: 5 } } }));
  assert.equal(monitor.snapshot.short.used, 25);
  assert.equal(monitor.snapshot.source, 'push');
});

test('reads recent opted-in session events and resumes at incomplete lines', async (t) => {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'usage-pets-sessions-'));
  t.after(() => fs.rm(root, { recursive: true, force: true }));
  const now = new Date();
  const folder = path.join(root, 'sessions', String(now.getFullYear()), String(now.getMonth() + 1).padStart(2, '0'), String(now.getDate()).padStart(2, '0'));
  await fs.mkdir(folder, { recursive: true });
  const file = path.join(folder, 'session.jsonl');
  const event = payload => JSON.stringify({ type: 'event_msg', timestamp: now.toISOString(), payload });
  const reader = new Sessions(root);
  await fs.writeFile(file, event({ type: 'task_started' }) + '\n' + event({ type: 'token_count', rate_limits: { primary: { used_percent: 42 } } }));
  assert.deepEqual(await reader.scan(), { active: true, quota: undefined });
  await fs.appendFile(file, '\n' + event({ type: 'turn_aborted' }) + '\n');
  assert.deepEqual(await reader.scan(), { active: false, quota: { time: +now, raw: { primary: { used_percent: 42 } } } });
  await fs.appendFile(file, event({ type: 'task_started' }) + '\n');
  assert.deepEqual(await reader.scan(), { active: true, quota: undefined });
  // Large media records can span multiple chunks and finish in a later write.
  await fs.appendFile(file, 'x'.repeat(5 * 1024 * 1024));
  assert.deepEqual(await reader.scan(), { active: true, quota: undefined });
  await fs.appendFile(file, '\n' + event({ type: 'task_complete' }) + '\n');
  assert.deepEqual(await reader.scan(), { active: false, quota: undefined });
});

test('persists preferences including session consent and rejects unknown values', async (t) => {
  const root = await fs.mkdtemp(path.join(os.tmpdir(), 'usage-pets-prefs-'));
  t.after(() => fs.rm(root, { recursive: true, force: true }));
  const prefs = new Preferences(root);
  assert.equal(prefs.values.sessions, undefined);
  assert.equal(prefs.set('skin', 'cat'), true);
  assert.equal(prefs.set('skin', '../dog'), false);
  assert.equal(prefs.set('__proto__', true), false);
  assert.equal(prefs.set('sessions', false), true);
  assert.deepEqual(new Preferences(root).values, { skin: 'cat', sessions: false });
});
