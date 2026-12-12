function move(dt, span) {
  elapsed += dt;
  const difference = target - current;
  const hasDelta = difference > 0.0025;
  if (conversationActive || hasDelta) {
    if (phase === 'rest' || phase === 'settle') phaseTo(reducedMotion.matches ? 'run' : 'rise');
    if (phase === 'rise' && elapsed >= .24) phaseTo('run');
    if (phase !== 'run') return 0;
    const ramp = Math.min(1, elapsed / .17);
    stride += dt * (7 + ramp * 4);
    if (hasDelta) {
      const step = difference * (1 - Math.exp(-6.8 * ramp * (2 - ramp) * dt));
      const radius = (minToy + (maxToy - minToy) * (1 - current - step / 2)) * 10.2 / 24;
      current += step;
      angle = (angle + step * span / radius * 180 / Math.PI) % 360;
      return step * span;
    }
    // 对话进行中但额度尚未推送更新：保持原地奔跑追逐，毛线球原地轻转，不超前推进
    current = target;
    angle = (angle + dt * 95) % 360;
    return 0;
  }
  current = target;
  if (phase === 'rise') phaseTo('rest');
  if (phase === 'run') phaseTo(reducedMotion.matches ? 'rest' : 'settle');
  if (phase === 'settle' && elapsed >= .34) phaseTo('rest');
  return 0;
}

function drawPose(depleted) {
  layers[0].style.backgroundPosition = `${-68 * (Math.floor(stride) % 4)}px -40px`;
  const rising = phase === 'rise';
  layers[2].style.backgroundPosition = `${rising ? 0 : -136}px 0`;
  layers[3].style.backgroundPosition = `${rising ? -68 : -204}px 0`;
  const order = rising ? [1, 2, 3, 0] : [0, 2, 3, 1];
  const key = Math.min(2.9999, elapsed * 3 / (rising ? .24 : .34));
  const segment = Math.floor(key);
  const amount = Math.max(0, Math.min(1, (key - segment - .4) / .6));
  layers.forEach((layer, i) => {
    layer.style.opacity = phase === 'rest' ? Number(i === 1) : phase === 'run' ? Number(i === 0)
      : i === order[segment] ? 1 - amount : i === order[segment + 1] ? amount : 0;
  });
  pet.dataset.sleep = String(depleted && (phase === 'settle' || phase === 'rest'));
  pet.dataset.asleep = String(depleted && phase === 'rest');
}
