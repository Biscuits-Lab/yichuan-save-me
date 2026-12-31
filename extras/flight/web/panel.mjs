import {createHud} from './vendor/hud.mjs';
import {Vector3,Quaternion} from './vendor/three.module.min.js';

const set=(el,v)=>{if(el.textContent!==v)el.textContent=v};
// The Windows text path measures long centred labels. Browser CJK advances
// differ by font and DPI. Keep the widget's anchors, baseline and border fixed.
const metrics=document.createElement('canvas').getContext('2d');
function label(el,text){
  if(el.textContent===text&&el.measured===el.style.fontSize)return;
  set(el,text);
  el.measured=el.style.fontSize;
  const family=getComputedStyle(el).fontFamily;
  metrics.font=el.style.fontWeight+' '+el.style.fontSize+' '+family;
  const width=parseFloat(el.style.width);
  const excess=metrics.measureText(text).width+2-width;
  el.style.letterSpacing=excess>0?-excess/text.length+'px':'normal';
}
const clamp=(x,min,max)=>Math.min(max,Math.max(min,x));
const pad=x=>String(Math.trunc(x)).padStart(2,'0');
function fade(el,opacity){
  const alpha=Math.round(clamp(opacity,0,1)*100)/100;
  if(el.lastAlpha===alpha)return;
  el.lastAlpha=alpha;
  el.style.opacity=alpha;
  el.hidden=!alpha;
}
function place(el,x,y){
  const transform='translate('+Math.round(x)+'px,'+Math.round(y)+'px)';
  if(transform!==el.lastPosition){
    el.style.transform=transform;
    el.lastPosition=transform;
  }
}

export function createPanel(spec,scene,pause){
  const {root,update}=createHud(spec,'北海岸拦截',pause);
  const fields=new Float64Array(14);
  const widgets={},counts=new Map();
  for(const w of spec.controls){
    const parent=w.parent<0?root:widgets[spec.controls[w.parent].name];
    const i=counts.get(parent)||0;
    const el=parent.children[i];
    widgets[w.name]=el;
    counts.set(parent,i+1);
    el.dataset.widget=w.name;
  }
  document.getElementById('hud').append(root);
  const {GunSight,SightRing,FlightKeys,Result,Task,Outcome,Summary,Restart}=widgets;
  if(new Set(spec.pilots).size<=5)throw Error('僚机飞行员名单缺少替补');
  const tags=Array.from({length:5},(_,i)=>({
    el:widgets['EscortTag'+(i+2)],caption:widgets['JoinCaption'+(i+2)],
    pilot:widgets['JoinPilot'+(i+2)],name:'',alive:false,visible:false,x:0,y:0
  }));
  const nose=new Vector3(), prior=new Vector3(), change=new Vector3();
  const right=new Vector3(), up=new Vector3(), orientation=new Quaternion();
  let w=0,h=0,scale=1,last=-1,nextHud=0,roster=0,dx=0,dy=0;
  function reticle(s,dt,enabled){
    const p=scene.project(s.sightPoint);
    const show=enabled&&p.front;
    fade(GunSight,+show);
    if(!show){prior.set(0,0,0);dx=dy=0;return}
    nose.set(1,0,0).applyQuaternion(orientation.fromArray(s.quat));
    if(prior.lengthSq()>.5&&dt>0){
      change.subVectors(nose,prior);
      right.set(0,1,0).applyQuaternion(orientation.fromArray(s.camQuat));
      up.set(0,0,1).applyQuaternion(orientation);
      const decay=Math.exp(-dt*11),gain=265*(1-decay)/(11*dt);
      dx=dx*decay-change.dot(right)*gain;
      dy=dy*decay+change.dot(up)*gain;
      const bound=Math.max(1,Math.hypot(dx,dy)/17);
      dx/=bound;dy/=bound;
    }
    prior.copy(nose);
    const x=Math.round(w*.5*(1+p.x)/scale),y=Math.round(h*.5*(1+p.y)/scale);
    place(SightRing,Math.round(dx)*scale,Math.round(dy)*scale);
    place(GunSight,x*scale,y*scale);
  }
  function tagRow(slot,x,y){
    const clear=row=>{
      if(row<34||row>h/scale)return false;
      for(let i=0;i<slot;i++){
        const prev=tags[i];
        if(prev.visible&&Math.abs(x-prev.x)<110&&Math.abs(row-prev.y)<38)return false;
      }
      return true;
    };
    if(clear(y))return y;
    for(let k=1;k<=2*slot+4;k++){
      if(clear(y-k*38))return y-k*38;
      if(clear(y+k*38))return y+k*38;
    }
    return y;
  }
  function escorts(s,chase,voice){
    for(const tag of tags)tag.visible=tag.present=false;
    for(const plane of s.planes){
      if(!plane.ally||plane.hp<=0)continue;
      const i=plane.id-13,tag=tags[i];
      if(!tag.alive){
        let pilot;
        do{pilot=spec.pilots[roster++%spec.pilots.length]}
        while(tags.some(other=>other.name===pilot));
        tag.name=pilot;
        set(tag.el,tag.name);set(tag.pilot,tag.name);
      }
      tag.present=true;
      if(!chase||plane.blocked)continue;
      const p=scene.project(plane.pos);
      if(!p.front||Math.abs(p.x)>1||Math.abs(p.y)>1)continue;
      const focal=Math.min(w,h*16/9)*.5/(scale*Math.tan(s.fov*Math.PI/360));
      const gap=clamp(150*focal/p.depth,15,90),y=h*.5*(1+p.y)/scale;
      tag.x=Math.round(clamp(w*.5*(1+p.x)/scale,61,w/scale-61));
      tag.y=tagRow(i,tag.x,Math.round(y>gap+42?y-gap:y+gap+34));
      place(tag.el,tag.x*scale,tag.y*scale);
      tag.visible=true;
    }
    for(let i=0;i<tags.length;i++){
      const tag=tags[i];
      tag.alive=tag.present;
      fade(tag.el,tag.visible ? .55 : 0);
      fade(tag.caption,+(tag.alive&&voice===i));
    }
  }
  function task(s){
    switch(s.phaseIndex){
      case 0:return s.speed<s.liftoff?'沿跑道加速':'轻抬机头起飞';
      case 1:return '爬升至 35 米';
      case 2:{
        let friends=0,foes=0;
        for(const plane of s.planes)if(plane.hp>0)plane.ally?friends++:foes++;
        return '第'+s.wave+'波 · 敌'+foes+' 友'+friends+' · 击落'+s.kills+' · 导弹'+s.missiles+'/'+s.loadout;
      }
      case 3:return '第二波敌机接近';
      case 4:return s.grounded?'着陆  ·  B 制动':s.delay<=0?'返航或爬升至 35 米迎敌':
        '返航或迎敌 · '+Math.ceil(s.delay)+' 秒';
      default:return '';
    }
  }
  return (s,voice=-1)=>{
    if(w!==innerWidth||h!==innerHeight){
      w=innerWidth;h=innerHeight;scale=Math.min(w/spec.reference[0],h/spec.reference[1]);
      update(fields,false);
      for(const tag of tags)if(tag.name){set(tag.el,tag.name);set(tag.pilot,tag.name)}
      for(const el of Object.values(widgets))el.lastAlpha=-1;
      nextHud=0;
    }
    if(s.time<last){
      nextHud=0;prior.set(0,0,0);dx=dy=0;
      for(const tag of tags)tag.alive=false;
    }
    const lost=s.phase==='lost',end=lost||s.phase==='landed';
    const chase=s.thirdPerson&&!end&&!s.crashed;
    reticle(s,s.time-last,chase);
    escorts(s,chase,voice);
    last=s.time;
    if(s.time+1e-8<nextHud)return;
    nextHud=s.time+spec.interval;
    const forward=Math.abs(s.glance)<.03, showTask=s.showTask&&!end&&forward;
    fade(FlightKeys,s.phaseIndex===0&&forward&&!showTask?(3-s.sortieTime)*2:0);
    if(showTask)label(Task,task(s));
    fade(Task,+showTask);
    fade(Result,lost?(s.time-s.lossStart-2.6)*2.5:+end);
    if(end){
      fade(Restart,+lost);
      set(Outcome,lost?(s.crashed?'战机坠毁':'战机被击落'):'拦截成功    /    安全返航');
      const hit=s.gunShots?Math.trunc(100*s.hits/s.gunShots):0;
      label(Summary,'击落 '+s.kills+'   ·   僚机击落 '+s.escortKills+'   ·   机枪命中 '+hit+
        '%   ·   导弹命中 '+s.missileHits+'/'+s.fired+'   ·   出击 '+pad(s.sortieTime/60)+':'+pad(s.sortieTime%60));
    }
  };
}
