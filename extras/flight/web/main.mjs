import {createScene} from './scene.mjs';
import {createSim} from './sim.mjs';
import {createPanel} from './panel.mjs';
import {createSound} from './sound.mjs';

const $=id=>document.getElementById(id);
const canvas=$('view'), intro=$('engine-intro'), status=$('progress');
const held=new Set(), pressed=new Set(), dt=1/60;
let running=false,muted=false,pointer=false,last=0,debt=0,mx=0,my=0,started=false;
let freeMouse=!canvas.requestPointerLock;
let timer,scene,sim,panel,animation,audio=false,failed=false;
function notify(message){
  clearTimeout(timer);
  const el=$('notice');
  el.textContent=message;
  el.hidden=false;
  timer=setTimeout(()=>el.hidden=true,4000);
}
const sound=createSound(notify);
function pause(){
  if(!running)return;
  running=false;
  cancelAnimationFrame(animation);
  sound.pause();
  audio=false;
  held.clear();pressed.clear();
  mx=my=0;
  if(document.pointerLockElement===canvas)document.exitPointerLock();
  document.title='毅川起飞 · 已暂停';
}
function fail(error){
  failed=true;
  pause();
  console.error(error);
  intro.hidden=true;
  status.hidden=false;
  status.textContent='关卡加载或运行失败，请刷新页面重试。'+error.message;
}
function resume(){
  if(running||failed||!started)return;
  running=true;
  document.title='毅川起飞 · 北海岸拦截';
  last=performance.now();
  debt=0;
  previousFrame=0;
  animation=requestAnimationFrame(frame);
}
function enableAudio(){
  if(!audio&&!muted){audio=true;sound.resume()}
}
function capture(){
  canvas.focus({preventScroll:true});
  try{canvas.requestPointerLock()?.catch(useFreeMouse)}catch{useFreeMouse()}
}
function useFreeMouse(){
  if(!freeMouse)notify('未捕获鼠标，可在画面内移动、开火和放大。暂停后点击画面重试捕获。');
  freeMouse=true;
}
document.addEventListener('pointerlockerror',useFreeMouse);
document.addEventListener('pointerlockchange',()=>{
  const locked=document.pointerLockElement===canvas;
  if(locked)freeMouse=false;
  if(pointer&&!locked)pause();
  pointer=locked;
});
document.addEventListener('visibilitychange',()=>{if(document.hidden)pause()});
window.addEventListener('blur',pause);
window.addEventListener('resize',()=>{
  if(started&&!running&&!failed){scene.render(sim.state);panel(sim.state,sound.voice)}
});
canvas.addEventListener('webglcontextlost',e=>{e.preventDefault();fail(Error('图形设备已断开。'))});
function down(code){
  if(!held.has(code))pressed.add(code);
  held.add(code);
}
window.addEventListener('keydown',e=>{
  if(!started){
    if(e.code==='Space'||e.code==='Escape')intro.hidden=true;
    return;
  }
  if(e.ctrlKey||e.altKey||e.metaKey||e.code==='F5'||e.code==='F11'||e.code==='F12')return;
  e.preventDefault();
  if(e.repeat)return;
  if(e.code==='Escape'){
    if(running)pause();
    else if(location.pathname!=='/')location.assign('../#flight');
    else {resume();enableAudio()}
    return;
  }
  if(e.code==='Pause'||e.code==='KeyP'){
    if(running)pause();else{resume();enableAudio()}
    return;
  }
  if(e.code==='F3'){$('perf').hidden=!$('perf').hidden;return}
  if(e.code==='KeyM'){
    muted=!muted;
    if(muted){sound.pause();audio=false}else if(running)enableAudio();
    notify(muted?'声音已关闭':'声音已开启');
    return;
  }
  if(!running)resume();
  enableAudio();
  down(e.code);
});
window.addEventListener('keyup',e=>held.delete(e.code));
canvas.addEventListener('contextmenu',e=>e.preventDefault());
canvas.addEventListener('mousedown',e=>{
  if(!started)return;
  if(!running&&canvas.requestPointerLock)freeMouse=false;
  resume();enableAudio();
  if(!pointer&&!freeMouse){capture();return}
  down('Mouse'+e.button);
});
window.addEventListener('mouseup',e=>held.delete('Mouse'+e.button));
window.addEventListener('mousemove',e=>{
  if(running&&(pointer||freeMouse&&e.target===canvas)){mx+=e.movementX;my+=e.movementY}
});
const samples=new Float32Array(180);
let total=0,cursor=0,stamp=0,previousFrame=0;
function frame(now){
  if(!running)return;
  try{
    const elapsed=Math.max(0,now-last);
    debt+=Math.min(elapsed/1000,5*dt);
    last=now;
    // Browser timestamps are quantised. Keep the remainder, including small
    // deficits, so one 60 Hz refresh won't skip a tick due to rounding.
    const ticks=Math.floor((debt+.0005)/dt);
    for(let i=0;i<ticks;i++){
      sim.step(dt,held,pressed,mx/ticks,my/ticks);
      pressed.clear();
    }
    if(ticks){
      mx=my=0;debt-=ticks*dt;
      const state=sim.state;
      scene.render(state);
      sound.update(state,held);
      panel(state,sound.voice);
    }
    if(ticks&&!$('perf').hidden&&previousFrame){
      total-=samples[cursor];
      samples[cursor]=now-previousFrame;total+=samples[cursor];
      cursor=(cursor+1)%samples.length;
      if(now-stamp>500){
        stamp=now;
        const frames=samples.filter(t=>t>0).sort();
        const mean=total/frames.length;
        $('perf').textContent=(1000/mean).toFixed(1)+' FPS　'+mean.toFixed(1)+' ms　P95 '+
          frames[Math.floor(.95*frames.length)].toFixed(1)+' ms\n'+canvas.width+' × '+canvas.height+
          '　WebGL 2　'+scene.stats.calls+' draws\n'+(scene.stats.triangles/1e6).toFixed(2)+' M triangles';
      }
    }
    if(ticks)previousFrame=now;
    animation=requestAnimationFrame(frame);
  }catch(error){fail(error)}
}
intro.addEventListener('pointerdown',()=>intro.hidden=true,{once:true});
async function showIntro(){
  // Loading and driver compilation may overlap the vector animation.
  // A synchronous first draw may not: wait for the completed SVG to have
  // a paint opportunity, including with cached assets or a late font load.
  if(intro.hidden)return;
  await Promise.allSettled(intro.getAnimations({subtree:true}).map(a=>a.finished));
  if(intro.hidden)return;
  await new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve)));
  performance.mark('flight-intro-painted');
}
async function ready(){
  const introPainted=showIntro();
  const response=await fetch('./instruments.json');
  if(!response.ok)throw Error('仪表资源加载失败');
  const spec=await response.json();
  [sim,scene]=await Promise.all([createSim(),createScene(canvas,spec)]);
  panel=createPanel(spec,scene,pause);
  status.textContent='准备画面…';
  await scene.prepare(sim.state,introPainted);
  scene.render(sim.state);
  panel(sim.state);
  intro.hidden=status.hidden=true;
  started=true;
  performance.mark('flight-ready');
  resume();
}
ready().catch(fail);
