(() => {
  if (document.hidden) return null;
  const rect = e => e.getBoundingClientRect();
  const editors = [...document.querySelectorAll('textarea,[contenteditable="true"]')]
    .filter(e => !e.closest('dialog,[role="dialog"],article,aside,[role="complementary"]'))
    .map(e => e.closest('form,[data-testid="composer"],[data-composer]') || e)
    .map(e => ({e,r:rect(e)}))
    .filter(({r}) => r.width >= 180 && r.height && r.bottom > innerHeight/2 && r.bottom <= innerHeight+1)
    .sort((a,b) => a.r.left-b.r.left);
  if (!editors.length) return null;
  const {e,r} = editors[0];
  const center = (r.left+r.right)/2;
  // Walk up from the composer, stopping before the layout includes an adjacent pane.
  let box = r;
  for (let p=e.parentElement; p; p=p.parentElement) {
    const b=rect(p);
    if (b.width<r.width || b.height<r.height) continue;
    if (Math.abs((b.left+b.right)/2-center)>12) break;
    if (b.width>=box.width && b.left>=0 && b.right<=innerWidth) box=b;
  }
  // A shared workspace ancestor can contain both sidebars. Clip to the
  // visible navigation edge independently of the composer's centre.
  let left=box.left;
  for(const el of document.querySelectorAll('nav,aside,[role="navigation"],[data-testid="sidebar"],[data-sidebar="sidebar"],[role="separator"]')) {
    if(el.contains?.(e)) continue;
    const b=rect(el);
    if(b.height < innerHeight/2 || b.right<=0 || b.left>=center || b.width<=0) continue;
    if(b.left<=1 || el.matches?.('[role="separator"]')) left=Math.max(left,b.right);
  }
  if(left>=center || box.right-left<270) return null;
  box={left,right:box.right};
  const mid=(box.left+box.right)/2;
  let free=Math.min(mid-box.left,box.right-mid);
  for(const el of document.querySelectorAll('button,a,[role="button"],[role="tab"],[role="heading"],h1,h2,[data-radix-trigger]')) {
    const b=rect(el);
    if(!b.width || !b.height || b.top>=44 || b.bottom<=0 || b.right<=box.left || b.left>=box.right) continue;
    free=Math.min(free,Math.max(0,b.left-mid,mid-b.right));
  }
  return [screenX,screenY,outerWidth,outerHeight,box.left*outerWidth/innerWidth,box.right*outerWidth/innerWidth,free*outerWidth/innerWidth];
})()
