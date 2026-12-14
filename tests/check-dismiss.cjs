const vm = require('node:vm');
const fs = require('node:fs');
const assert = require('node:assert/strict');
const root = 'core/overlay/';
const html = fs.readFileSync(root + 'overlay.html', 'utf8');
const elements = new Map();
function element(id) {
  if (!elements.has(id)) elements.set(id, {
    id, style: {setProperty(){}}, dataset: {}, attrs: {}, handlers: {}, classList: {toggle() {}},
    setAttribute(k,v){ this.attrs[k]=v },
    querySelector(k){ return element(id+k) },
    querySelectorAll(){ return [] },
    addEventListener(k,v){ this.handlers[k]=v },
    getBoundingClientRect(){ return {left:id==='quotas'?1400:0,x:0,y:0,width:68,height:43} }
  });
  return elements.get(id);
}
let restartCalls=0;
const context = {window:{innerWidth:1787,webkit:{messageHandlers:{hitRegions:{postMessage(){}},restartCompanion:{postMessage(){restartCalls++}}}}},assert,
  document:{getElementById(id){assert(html.includes(`id="${id}"`),id);return element(id)},addEventListener(k,f){this[k]=f},body:{dataset:{},style:{setProperty(){}}}},
  matchMedia:()=>({matches:false}),setInterval(){},requestAnimationFrame(){},performance:{now:()=>0}};
vm.runInNewContext(['core/animation/motion.js',root+'overlay.js','core/settings/settings.js'].map(file=>fs.readFileSync(file,'utf8')).join('\n')+`
  let t=0;
  const advance=(until)=>{while(t<until)frame(t+=16);};
  window.receiveQuota({short:{used:24},week:{used:13},active:false});
  advance(16);
  assert.equal(current,.24);
  assert.equal($('short').querySelector('strong').textContent,'76%');
  window.receiveQuota({short:{used:24},week:{used:13},active:true});
  advance(600);
  assert.equal(phase,'run');
  assert.equal(current,.24);
  window.receiveQuota({short:{used:24},week:{used:13},active:false});
  advance(1200);
  assert.equal(phase,'rest');
  window.receiveQuota({short:{used:38},week:{used:13},active:false});
  advance(1600);
  assert.equal(phase,'run');
  assert(current>.24 && current<.38);
  advance(2800);
  assert.equal(current,.38);
  assert.equal(phase,'rest');
  assert.equal($('short').querySelector('strong').textContent,'62%');
  $('style-toggle').handlers.click({stopPropagation(){}});
  assert.equal(settingsPop.hidden,false);
  const restart=$('restart-companion');
  restart.handlers.click({stopPropagation(){}});
  assert.equal(restart.disabled,true);
  window.showRestartState(false);
  assert.equal(restart.disabled,false);
  settingsPop.contains=x=>x===settingsPop;
  styleToggle.contains=x=>x===styleToggle;
  for (const target of [settingsPop, styleToggle]) {
    document.pointerdown({target}); assert(popOpen);
  }
  document.pointerdown({target:pet}); assert(!popOpen && settingsPop.hidden);
  assert.equal(styleToggle.attrs['aria-expanded'],'false');
  toggleSettingsPop(true);
  if (popOpen) toggleSettingsPop(false);
  assert(!popOpen && settingsPop.hidden);
  toggleSettingsPop(true);
  assert.equal($('style-toggle').attrs['aria-expanded'],'true');
  window.preference('skin','dog');
  assert.equal(document.body.dataset.skin,'dog');
  window.innerWidth=1050;
  window.titleFree=320;
  $('quotas').getBoundingClientRect=()=>({left:420,right:630,width:210});
  window.updateTitleOffset(0,true);
  for(const edge of [205,240,175]){
    window.titleEdge=edge;
    for(const used of [0,8,51,100]){
      window.receiveQuota({short:{used},active:false});
      advance(t+1700);
      assert(!pet.hidden);
      assert(parseFloat(pet.style.left)>=edge+12-0.001);
      assert.equal(ledge,48);
      const guide = $('guide').attrs;
      assert.equal((guide.x1 + guide.x2) / 2, 525);
      assert(Math.abs(parseFloat($('toy').style.left) + 8 - guide.x1 - (guide.x2 - guide.x1) * used / 100) < 1);
      assert.equal(document.body.dataset.quotaRow,'title');
    }
  }
  window.innerWidth=320; window.titleEdge=230; advance(t+50);
  assert(pet.hidden);
  window.allowCompactRunway=true;
  window.innerWidth=557;
  $('quotas').getBoundingClientRect=()=>({left:196,right:361,width:165});
  advance(t+50);
  assert(!pet.hidden);
  assert.equal(ledge,88);
  assert.equal(document.body.dataset.quotaRow,'compact');

`,context);
assert.equal(restartCalls,1);
console.log('Restart bridge, lifecycle-driven run, late-deduction chase, percentage and settings passed');
