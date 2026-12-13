const { nativeImage } = require('electron');

const size = 32;
const toes = [[10, 13, 2, 2.7], [14, 10, 1.8, 2.6], [18, 10, 1.8, 2.6], [22, 13, 2, 2.7]];
const shapes = [...toes, [16, 20, 5.5, 3.6], [16, 17.6, 3.5, 2.9]];

function color(x, y, remaining) {
  const dx = x - 16, dy = y - 16;
  const radius = Math.hypot(dx, dy);
  if (radius > 15) return null;
  if (radius >= 12) {
    const angle = (Math.atan2(dx, -dy) + 2 * Math.PI) % (2 * Math.PI);
    return angle < 2 * Math.PI * remaining / 100 ? [157, 188, 121] : [117, 112, 99];
  }
  if (shapes.some(([left, top, width, height]) => ((x - left) / width) ** 2 + ((y - top) / height) ** 2 <= 1)) {
    return [255, 255, 255];
  }
  return [54, 50, 41];
}

function paw(remaining) {
  const bitmap = Buffer.alloc(size * size * 4);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const index = 4 * (size * y + x);
      for (const [dx, dy] of [[.25, .25], [.75, .25], [.25, .75], [.75, .75]]) {
        const sample = color(x + dx, y + dy, remaining ?? 0);
        if (!sample) continue;
        bitmap[index] += sample[0] >> 2;
        bitmap[index + 1] += sample[1] >> 2;
        bitmap[index + 2] += sample[2] >> 2;
        bitmap[index + 3] += 63;
      }
    }
  }
  return nativeImage.createFromBitmap(bitmap, { width: size, height: size, scaleFactor: 2 });
}

module.exports = { paw };
