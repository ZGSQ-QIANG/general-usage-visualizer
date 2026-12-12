function syncSettingsPop() {
  const currentPrefs = { skin, period, percentStyle, timeStyle };
  settingsPop.querySelectorAll('button[data-pref]').forEach(btn => {
    btn.classList.toggle('on', currentPrefs[btn.dataset.pref] === btn.dataset.val);
  });
}

function toggleSettingsPop(force) {
  popOpen = force === undefined ? !popOpen : force;
  settingsPop.hidden = !popOpen;
  styleToggle.setAttribute('aria-expanded', String(popOpen));
  syncSettingsPop();
  window.webkit?.messageHandlers.popoverOpen?.postMessage(popOpen);
  reportHitRegions();
}

styleToggle.addEventListener('click', (e) => {
  e.stopPropagation();
  toggleSettingsPop();
});

window.showRestartState = function (working) {
  restartButton.disabled = working;
  restartButton.textContent = working ? '正在重启…' : '↻ 重启组件';
};

restartButton.addEventListener('click', event => {
  event.stopPropagation();
  const handler = window.webkit?.messageHandlers.restartCompanion;
  if (handler) {
    window.showRestartState(true);
    handler.postMessage(true);
  }
});

settingsPop.querySelectorAll('button[data-pref]').forEach(btn => {
  btn.addEventListener('click', (e) => {
    e.stopPropagation();
    const { pref, val } = btn.dataset;
    window.preference(pref, val);
    window.webkit?.messageHandlers.preferenceChanged?.postMessage([pref, val]);
  });
});

document.addEventListener('pointerdown', (e) => {
  if (popOpen && !settingsPop.contains(e.target) && !styleToggle.contains(e.target)) {
    toggleSettingsPop(false);
  }
}, true);

document.addEventListener('keydown', (e) => {
  if (e.key === 'Escape' && popOpen) toggleSettingsPop(false);
});
