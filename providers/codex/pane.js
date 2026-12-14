(() => {
  if (location.protocol !== 'app:' || location.host !== '-') return null;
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
  // Only persistent window chrome can reserve title space. Scrolled messages
  // (including image actions) can be visible underneath the translucent header.
  let titleRight=box.left, rightStart=box.right;
  const arrows=[];
  const bars='header,[role="banner"],[data-testid="thread-header"],[data-testid="titlebar"],.app-region-drag';
  for(const el of document.querySelectorAll('button,[role="button"],[role="tab"],[role="heading"],h1,[data-radix-trigger],[aria-haspopup="menu"]')) {
    if(el.closest('article,figure,dialog,[role="dialog"],[role="article"],[data-message-id],[data-turn-id],[data-message-author-role],[data-testid^="conversation-turn"]')) continue;
    const bar=el.closest(bars);
    if(!bar) {
      // A sibling menu trigger can be outside the draggable title container.
      if(el.matches?.('[aria-haspopup="menu"],[data-radix-trigger],button:has(svg),[role="button"]:has(svg)')) {
        const b=rect(el);
        if(b.width>0 && b.width<=48 && b.height>0 && b.height<=44 &&
           b.top>=0 && b.bottom<=48 && b.left>=box.left && b.left<mid &&
           (!document.elementFromPoint || el.contains(document.elementFromPoint((b.left+b.right)/2,(b.top+b.bottom)/2)))) arrows.push(b);
      }
      continue;
    }
    const h=rect(bar), b=rect(el);
    if(h.top < -2 || h.top>16 || h.height>80 || !b.width || !b.height ||
       b.height>48 || b.top < -2 || b.top>=44 || b.bottom>54 ||
       b.right<=box.left || b.left>=box.right) continue;
    if((b.left+b.right)/2<mid) titleRight=Math.max(titleRight,b.right);
    else rightStart=Math.min(rightStart,b.left);
  }
  if(titleRight>box.left) {
    const textEnd=titleRight;
    for(const arrow of arrows) {
      if(arrow.left>=textEnd-6 && arrow.left<=textEnd+18) titleRight=Math.max(titleRight,arrow.right);
    }
  }
  const scale=outerWidth/innerWidth;
  const edge=titleRight>box.left ? (titleRight-box.left)*scale : -1;
  const free=Math.max(0,Math.min(mid-titleRight,rightStart-mid));
  return [screenX,screenY,outerWidth,outerHeight,box.left*outerWidth/innerWidth,box.right*outerWidth/innerWidth,free*scale,edge];
})()
