const vm=require('vm'),fs=require('fs'),assert=require('assert/strict');
const src=fs.readFileSync('providers/codex/pane.js','utf8')
for(const [w,l,r] of [[900,0,900],[1200,250,820],[1200,250,1000],[1540,250,1540],[1540,0,870],[1880,300,1200]]){
 const box=(left,right,top,bottom,parentElement)=>({parentElement,closest:()=>null,getBoundingClientRect:()=>({left,right,width:right-left,height:bottom-top,top,bottom})});
 const pane=box(l,r,0,900,box(0,w,0,900,null)),m=(l+r)/2,d=Math.min(320,(r-l)/2-24);
 const editor=box(m-d,m+d,780,880,pane);
 const bar=box(l,r,0,44);
 const controls=[box(l+10,l+180,0,40),box(r-90,r,0,40)];
 for(const el of controls) el.closest=selector=>selector.startsWith('header')?bar:null;
 const document={querySelectorAll:s=>s.startsWith('textarea')?[editor]:s.startsWith('nav')?[]:controls};
 const v=vm.runInNewContext(src,{document,location:{protocol:'app:',host:'-'},innerWidth:w,outerWidth:w,innerHeight:900,outerHeight:900,screenX:-100,screenY:22});
 assert.equal(v[7],180);
 const image=box(l+20,m+110,-100,360);
 const action=box(m-30,m+20,2,36);
 action.closest=selector=>selector.startsWith('article')?image:bar;
 controls.push(image,action,box(m-100,m+100,0,30));
 const scrolled=vm.runInNewContext(src,{document,location:{protocol:'app:',host:'-'},innerWidth:w,outerWidth:w,innerHeight:900,outerHeight:900,screenX:-100,screenY:22});
 assert.deepEqual([...scrolled],[...v]);
 assert.equal(v[4],l);assert.equal(v[5],r);assert.equal(v[6],m-l-180);
}
console.log('6 dynamic pane cases passed')
for(const width of [180,280,390,455]){
 const el=(left,right,top,bottom)=>({closest:()=>null,getBoundingClientRect:()=>({left,right,top,bottom,width:right-left,height:bottom-top})});
 const editor=el(300,900,700,800);editor.parentElement=el(0,1200,0,900);
 const document={querySelectorAll:s=>s.startsWith('textarea')?[editor]:s.startsWith('nav')?[el(0,width,0,900)]:[]};
 const v=vm.runInNewContext(src,{document,location:{protocol:'app:',host:'-'},innerWidth:1200,outerWidth:1200,innerHeight:900,outerHeight:900,screenX:0,screenY:22});
 assert.equal(v[4],width)
}
console.log('navigation clamp passed')
