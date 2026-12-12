'use strict';

const $ = id => document.getElementById(id);
const pet = $('pet');
const layers = ['run', 'rest', 'step', 'next'].map($);
const quotaButtons = ['short', 'week'].map($);
const styleToggle = $('style-toggle');
const settingsPop = $('settings-pop');
const restartButton = $('restart-companion');
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
let ledge = 47;
let titleTop = 47;
let insetDock = false;
const petWidth = 75;
const minToy = 9;
const maxToy = 22;
const gap = 16;
let snapshot = {};
let conversationActive = false;
let period = 'short';
let skin = 'cat';
let percentStyle = 'remaining';
let timeStyle = 'countdown';
let current = 0;
let target = 0;
let angle = 0;
let phase = 'rest';
let elapsed = 0;
let stride = 1;
let previous = performance.now();
let bubbleTimer;
let lastHitRegions = '';
let popOpen = false;

function phaseTo(next) {
  if (next === phase) return;
  phase = next;
  elapsed = 0;
  if (next === 'run') stride = 1;
}

function snap() {
  current = target;
  angle = 0;
  if (!conversationActive) phaseTo('rest');
}

window.receiveQuota = function (next) {
  const before = snapshot[period];
  snapshot = next;
  conversationActive = Boolean(next.active);
  if (!snapshot[period] && snapshot[period === 'short' ? 'week' : 'short']) {
    period = period === 'short' ? 'week' : 'short';
    window.webkit?.messageHandlers?.preferenceChanged?.postMessage(['period', period]);
  }
  const active = snapshot[period];
  target = (active?.used ?? 0) / 100;
  if (!before || !active || target < current ||
      (before.reset && active.reset && Math.abs(before.reset - active.reset) > 60)) snap();
  renderNumbers();
};

window.updateTitleOffset = function (offset, inset) {
  titleTop = Math.max(0, Math.min(47, offset));
  insetDock = inset || titleTop < 43;
  document.body.dataset.insetDock = String(insetDock);
  document.body.style.setProperty('--title-top', titleTop + 'px');
};

window.useSplitLayout = function (split) {
  document.body.dataset.split = String(split);
};

window.useExistingQuotaRail = function (present) {
  document.body.dataset.existingQuota = String(present);
};

window.preference = function (key, value) {
  if (key === 'skin') {
    skin = value === 'dog' ? 'dog' : 'cat';
    document.body.dataset.skin = skin;
    pet.setAttribute('aria-label', skin === 'dog' ? '摸摸西高地' : '摸摸布偶猫');
  } else if (key === 'percentStyle') percentStyle = value;
  else if (key === 'timeStyle') timeStyle = value;
  else if (key === 'period') selectPeriod(value);
  renderNumbers();
  syncSettingsPop();
};

function resetTime(reset) {
  if (!reset) return '';
  const minutes = Math.max(0, Math.ceil((reset - Date.now() / 1000) / 60));
  const days = Math.floor(minutes / 1440);
  const hours = Math.floor(minutes / 60) % 24;
  const countdown = minutes === 0 ? '待重置' : days ? `${days}天${hours}时` : hours ? `${hours}时${minutes % 60}分` : `${minutes}分`;
  const deadline = new Date(reset * 1000).toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit' });
  if (timeStyle === 'deadline') return new Date(reset * 1000).toLocaleDateString('zh-CN', { month: 'numeric', day: 'numeric' }) + ' ' + deadline;
  return timeStyle === 'both' ? `${countdown} · ${deadline}` : countdown;
}

function renderNumbers() {
  quotaButtons.forEach(button => {
    const quota = snapshot[button.id];
    const used = Math.round(quota?.used ?? 0);
    button.setAttribute('aria-pressed', String(button.id === period));
    button.querySelector('strong').textContent = !quota ? '—' : percentStyle === 'used'
      ? `${used}%用` : percentStyle === 'both' ? `${100 - used}%剩/${used}%用` : `${100 - used}%`;
    const remaining = 100 - used;
    const tone = !quota ? 'var(--rail-muted)' : remaining <= 10 ? '#a96059'
      : remaining <= 25 ? '#9a753f' : '#568065';
    button.style.setProperty('--quota-tone', tone);
    button.style.setProperty('--quota-fill', (quota ? percentStyle === 'used' ? used : remaining : 0) + '%');
    const reset = resetTime(quota?.reset);
    button.querySelector('small').textContent = reset || (quota ? '—' : '');
    const label = button.id === 'short' ? '5 小时' : '每周';
    const description = [label, button.querySelector('strong').textContent, reset].filter(Boolean).join(' ');
    button.title = description;
    button.setAttribute('aria-label', description);
  });
}

function selectPeriod(value) {
  if (value !== 'short' && value !== 'week' || period === value) return;
  if (!snapshot[value] && (snapshot.short || snapshot.week)) return;
  period = value;
  window.webkit?.messageHandlers?.preferenceChanged?.postMessage(["period", period]);
  target = (snapshot[value]?.used ?? 0) / 100;
  snap();
  renderNumbers();
}

quotaButtons.forEach(button => button.addEventListener('click', () => selectPeriod(button.id)));

pet.addEventListener('click', () => {
  const bubble = $('bubble');
  const quota = snapshot[period];
  bubble.textContent = quota?.used === 100 ? '♡ 正在睡觉' : skin === 'dog' ? '♡ 汪～' : '♡ 呼噜～';
  bubble.hidden = false;
  bubble.style.left = Math.max(4, Math.min(window.innerWidth - 110, pet.offsetLeft + 22)) + 'px';
  clearTimeout(bubbleTimer);
  bubbleTimer = setTimeout(() => { bubble.hidden = true; }, 1400);
  if (!reducedMotion.matches && phase === 'rest' && quota?.used !== 100) {
    pet.animate([{translate:'0 0'}, {translate:'0 -2px'}, {translate:'0 0'}], {duration:300});
  }
});

function reportHitRegions() {
  const targets = [...quotaButtons, styleToggle];
  if (!pet.hidden) targets.push(pet);
  if (popOpen) targets.push(settingsPop);
  const regions = targets.map(element => {
    const r = element.getBoundingClientRect();
    return [r.x, r.y, r.width, r.height].map(Math.round);
  }).filter(rect => rect[2] > 0 && rect[3] > 0);
  const encoded = JSON.stringify(regions);
  if (lastHitRegions !== encoded) {
    window.webkit?.messageHandlers.hitRegions.postMessage(regions);
    lastHitRegions = encoded;
  }
}

function frame(now) {
  const dt = Math.min(.05, Math.max(0, (now - previous) / 1000));
  previous = now;
  const width = window.innerWidth;
  const split = document.body.dataset.split === 'true';
  const titleClearance = window.titleEdge > 0 ? window.titleEdge + 12 : Math.min(260, width * .5);
  let laneLeft = titleClearance;
  let laneRight = width - Math.min(split ? 92 : 116, width * .19);
  let start = laneLeft + petWidth + gap + maxToy / 2;
  const rail = $('quotas').getBoundingClientRect();
  const rightClearance = Math.min(100, width * .24);
  const narrowTitle = rail.width > 0 && (rail.left < titleClearance ||
    rail.right > width - rightClearance ||
    (window.titleFree >= 0 && rail.width / 2 + 8 > window.titleFree));
  const quotaRow = narrowTitle ? 'below' : 'title';
  if (document.body.dataset.quotaRow !== quotaRow) document.body.dataset.quotaRow = quotaRow;

  const railEdge = rail.left - 10;
  let shareRow = insetDock && rail.width > 0 && railEdge >= start + 24 && !narrowTitle;
  if (shareRow) laneRight = Math.min(laneRight, railEdge);
  else if (insetDock && !narrowTitle && rail.width > 0 &&
           laneRight - rail.right >= petWidth + gap + maxToy + 36) {
    // Keep the pet on the title row when only the right side has space.
    laneLeft = rail.right + 12;
    start = laneLeft + petWidth + gap + maxToy / 2;
    shareRow = true;
  }
  const dockLine = insetDock ? (narrowTitle ? 92 : shareRow ? 48 : 72) : titleTop;
  if (dockLine !== ledge) {
    ledge = dockLine;
    document.body.style.setProperty('--ledge', ledge + 'px');
  }
  const hideTrack = laneRight < start + maxToy / 2;
  if (pet.hidden !== hideTrack) {
    pet.hidden = hideTrack;
    $('toy').hidden = hideTrack;
    $('track').style.display = hideTrack ? 'none' : '';
  }
  const end = Math.max(start, laneRight - maxToy / 2);
  const span = Math.max(0, end - start);
  const distance = move(dt, span);
  const tip = start + span * current;
  const remaining = 1 - current;
  const diameter = minToy + (maxToy - minToy) * remaining;

  pet.style.left = `${tip - diameter / 2 - gap - petWidth}px`;
  drawPose(snapshot[period]?.used === 100);
  $('toy').style.left = `${tip - 8}px`;
  $('toy').style.transform = `scale(${diameter / 16})`;
  const rolling = `rotate(${angle} 12 12)`;
  $('wool-strands').setAttribute('transform', rolling);
  $('dog-rope-knot').setAttribute('transform', rolling);

  const [light, fill, dark] = remaining <= .10 ? ['#f3c4ba','#ca807c','#8d4f53']
    : remaining <= .25 ? ['#f5dfb1','#cda167','#906039'] : ['#d5e4c8','#8caa83','#547a61'];
  $('wool-highlight').setAttribute('stop-color', light);
  $('wool-mid').setAttribute('stop-color', fill);
  $('wool-shadow').setAttribute('stop-color', dark);
  $('yarn-svg').style.setProperty('--wool-deep', dark);
  $('yarn-svg').style.setProperty('--wool-fill', fill);
  $('yarn-bg').setAttribute('stroke', dark);
  const trackStart = rail.width > 0 ? Math.max(0, Math.min(start, rail.left - 12)) : start;
  const pin = $('pin');
  pin.setAttribute('cx', trackStart);
  pin.setAttribute('cy', ledge);
  pin.setAttribute('fill', dark);
  const guide = $('guide');
  for (const [key, value] of Object.entries({x1:trackStart,x2:end,y1:ledge,y2:ledge})) guide.setAttribute(key, value);
  const length = tip - trackStart;
  const tension = Math.min(1, distance / Math.max(dt, .001) / 150);
  const sag = Math.min(7, length * .13) * (1 - .28 * tension);
  const sway = Math.min(1.4, length * .025) * tension * Math.sin(now / 105);
  $('thread').setAttribute('stroke', dark);
  $('thread2').setAttribute('stroke', fill);
  if (length > 0) {
    const x1 = trackStart + length * .28, y1 = ledge + sag + sway;
    const x2 = trackStart + length * .73, y2 = ledge + sag - sway;
    const steps = Math.max(8, Math.min(120, Math.floor(length / 5)));
    const phase = angle * Math.PI / 180;
    let d1 = `M ${trackStart} ${ledge}`, d2 = `M ${trackStart} ${ledge}`;
    for (let i = 1; i <= steps; i++) {
      const u = i / steps, v = 1 - u;
      const bx = v*v*v*trackStart + 3*v*v*u*x1 + 3*v*u*u*x2 + u*u*u*tip;
      const by = v*v*v*ledge + 3*v*v*u*y1 + 3*v*u*u*y2 + u*u*u*ledge;
      const taper = Math.min(1, u * 10, (1 - u) * 10);
      const twist = Math.sin(u * length * .24 - phase) * 1.2 * taper;
      d1 += ` L ${bx.toFixed(1)} ${(by + twist).toFixed(2)}`;
      d2 += ` L ${bx.toFixed(1)} ${(by - twist).toFixed(2)}`;
    }
    $('thread').setAttribute('d', d1);
    $('thread2').setAttribute('d', d2);
  } else {
    $('thread').setAttribute('d', '');
    $('thread2').setAttribute('d', '');
  }
  reportHitRegions();
  requestAnimationFrame(frame);
}

setInterval(renderNumbers, 1000);
requestAnimationFrame(frame);
