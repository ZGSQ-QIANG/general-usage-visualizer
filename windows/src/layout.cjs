function panelLayout(window, workArea, expanded) {
  if (window.width < 350 || window.height < 160 || window.right - window.left < 270) return null;
  const inset = window.y - workArea.y < 47;
  const offset = inset ? 0 : 47;
  return {
    bounds: { x: window.x + window.left, y: window.y - offset,
      width: window.right - window.left, height: expanded ? 336 : 164 },
    inset, offset, split: window.right < window.width - 2,
  };
}

function interactiveAt(point, layout, regions, titleEdge = 0) {
  if (!layout) return false;
  const { bounds, offset } = layout;
  const x = point.x - bounds.x;
  const y = point.y - bounds.y;
  if (x < 0 || y < 0 || x >= bounds.width || y >= bounds.height) return false;
  const protectedWidth = titleEdge > 0 ? titleEdge + 8 : Math.min(260, bounds.width / 2);
  if (y >= offset && y < offset + 42 && (x < protectedWidth || x >= bounds.width - Math.min(100, bounds.width * .24))) return false;
  return regions.some(([left, top, width, height]) =>
    x >= left && x < left + width && y >= top && y < top + height);
}

module.exports = { panelLayout, interactiveAt };
