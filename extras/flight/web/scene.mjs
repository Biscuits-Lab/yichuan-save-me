import * as T from './vendor/three.module.min.js';
import {loadFlightAssets} from './assets/loader.js';
import {weather} from './weather.mjs';
import {createEffects} from './effects.mjs';
import {bindAerial} from './clouds.mjs';
import {createLens} from './lens.mjs';

const rad=Math.PI/180;
function pose(body,s) {
  body.position.fromArray(s.pos);
  body.quaternion.fromArray(s.quat);
}
function instruments(player,dials) {
  const p={};
  player.traverse(child=>{if(child.name)p[child.name]=child});
  const gauges=['ias','alt','rpm'].map(key=>({
    needle:p[key],digits:[1000,100,10,1].map(n=>p[key+'_'+n]).filter(Boolean)
  }));
  const marks=Array.from({length:18},(_,i)=>p['radar'+i]);
  for(const q of [p.prop_hub,p.prop_sweep,p.prop_arc])q.scale.setScalar(1);
  return s=>{
    p.prop.visible=s.exposureIndex===0;
    p.prop.rotation.x=p.prop_hub.rotation.x=rad*s.propAngle;
    p.prop_hub.visible=!p.prop.visible;
    p.prop_arc.visible=s.exposureIndex===1;
    p.prop_sweep.visible=s.exposureIndex===2;
    p.prop_arc.rotation.x=p.prop_sweep.rotation.x=rad*s.exposureAngle;
    p.prop_wash.visible=s.washRadius>.001;
    if(p.prop_wash.visible){
      p.prop_wash.rotation.set(Math.PI/2,-rad*s.washAngle,Math.PI/2,'ZYX');
      p.prop_wash.scale.set(s.washRadius,s.washRadius,1);
    }
    p.rudder.rotation.z=s.rudder*rad;
    p.elevator.rotation.y=s.elevator*rad;
    p.aileron_l.rotation.y=-s.aileron*rad;
    p.aileron_r.rotation.y=s.aileron*rad;
    for(let i=0;i<gauges.length;i++){
      const g=gauges[i], d=s.dials[i];
      g.needle.rotation.x=d.angle*rad;
      for(let j=0;j<g.digits.length;j++)g.digits[j].rotation.y=d.digits[j]*rad;
    }
    p.heading.rotation.z=s.headingCard*rad;
    p.horizon.rotation.y=s.horizonDrum*rad;
    p.bank_ring.rotation.x=s.bankRing*rad;
    for(const mark of marks)mark.visible=false;
    for(const plane of s.planes){
      if(plane.hp<=0)continue;
      const mark=marks[plane.id],size=s.target===plane.id?1:.78;
      mark.visible=true;
      mark.position.set(dials.RadarCenterX,plane.radarY,plane.radarZ);
      mark.scale.set(1,size,size);
    }
  };
}

export async function createScene(canvas,spec,progress) {
  const renderer=new T.WebGLRenderer({canvas,logarithmicDepthBuffer:true,powerPreference:'high-performance'});
  renderer.shadowMap.enabled=true;
  renderer.shadowMap.type=T.PCFShadowMap;
  const scene=new T.Scene(),camera=new T.PerspectiveCamera(52,1,2,6500000);
  const root=new T.Group();
  root.scale.y=-1;
  scene.add(root);
  const assets=await loadFlightAssets(T,progress);
  const {player,world,discharge}=assets;
  root.add(world,player,discharge);
  const instrumentsTick=instruments(player,spec.dials);
  const weatherTick=weather(scene,discharge,spec.conditions);
  const lens=createLens(renderer,scene,camera,assets,spec,weatherTick);
  const aircraft=assets.aircraft=Array.from({length:18},(_,i)=>{
    const body=(i<13?assets.raider:assets.wingman).clone();
    body.visible=false;
    root.add(body);
    return body;
  });
  aircraft.push(player);
  const effects=await createEffects(T,root,assets,camera);
  assets.updateVisibility.bake(renderer,weatherTick.uniforms.sun.value,assets.wetBounds,spec.conditions.sun);
  // Blend transparencies over the fogged scene. Classify the draw pool
  // once, including currently hidden effects, before the shader warm-up.
  const bound=new Set();
  scene.traverse(object=>{
    if(object.isLight)object.layers.enable(1);
    const m=object.material;
    if(!m?.transparent||m.depthWrite)return;
    object.layers.set(1);
    // Pure refraction only offsets the already fogged background. It
    // emits no light and has zero coverage, so no second volume path.
    if(m.userData.optics && !m.userData.optics.thin)return;
    if(bound.has(m))return;
    bindAerial(T,m,assets.aerial,m===discharge.material);
    bound.add(m);
  });
  const up=new T.Vector3(), f=new T.Vector3(), target=new T.Vector3(), q=new T.Quaternion();
  // Bound the WebGL queue without waiting on the GPU. Check one completion
  // marker per group, leaving room to overlap simulation and rasterization.
  const gl=renderer.getContext();
  let fence=null,submitted=0;
  function canRender(){
    if(!fence||submitted<3)return true;
    const result=gl.clientWaitSync(fence,0,0);
    if(result===gl.TIMEOUT_EXPIRED)return false;
    gl.deleteSync(fence);
    fence=null;
    if(result===gl.WAIT_FAILED)throw Error('无法读取图形设备的绘制进度。');
    return true;
  }
  let width,height;
  function resize(){
    width=innerWidth;height=innerHeight;
    renderer.setSize(width,height,false);
    camera.aspect=width/height;
    camera.updateProjectionMatrix();
  }
  resize();
  function render(s){
    if(width!==innerWidth||height!==innerHeight)resize();
    pose(player,s);
    instrumentsTick(s);
    for(let i=0;i<18;i++)aircraft[i].visible=false;
    for(const plane of s.planes){
      const body=aircraft[plane.id];
      body.visible=true;
      pose(body,plane);
    }
    q.fromArray(s.camQuat);
    f.set(1,0,0).applyQuaternion(q);
    up.set(0,0,1).applyQuaternion(q);
    camera.position.fromArray(s.camPos);
    camera.position.y*=-1;
    camera.up.set(up.x,-up.y,up.z);
    target.set(f.x,-f.y,f.z).add(camera.position);
    camera.lookAt(target);
    camera.fov=2*Math.atan(Math.tan(s.fov*rad/2)/Math.min(camera.aspect,16/9))/rad;
    camera.updateProjectionMatrix();
    assets.updateVisibility(camera);
    weatherTick(s);
    assets.updateSurfaces(s,camera,scene);
    effects(s);
    lens(s);
    if(!fence){
      fence=gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE,0);
      submitted=0;
    }
    submitted++;
  }
  const projected=new T.Vector3();
  function project(point){
    projected.set(point[0],-point[1],point[2]).applyMatrix4(camera.matrixWorldInverse);
    const depth=-projected.z;
    projected.applyMatrix4(camera.projectionMatrix);
    return {x:projected.x,y:-projected.y,front:depth>1,depth};
  }
  async function prepare(state,introPainted){
    // Request all pooled variants before the first synchronous draw. A
    // driver without parallel linking must wait for the intro to finish.
    const parallel=renderer.extensions.has('KHR_parallel_shader_compile');
    if(!parallel)await introPainted;
    await Promise.all([lens.prepare(),introPainted]);
    render(state);
  }
  return {render,canRender,prepare,project,stats:renderer.info.render};
}
