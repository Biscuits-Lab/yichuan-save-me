import * as T from './vendor/three.module.min.js';
import {densityShader} from './clouds.mjs';

// CloudVolume's two view cascades. Each 128 x 128 x 64 toroidal volume is
// packed into an 8 x 8 atlas with duplicate edges for bilinear filtering.
// R = density, G = sun column in metres. Coarser shadow queries and distant
// views still have the analytic fallback. Nothing is read back to the CPU.
export function createVolume(renderer,weather){
  const plane=new T.PlaneGeometry(2,2);
  const view=new T.OrthographicCamera(-1,1,1,-1,0,1);
  const grid={value:null},old={value:new T.Vector3()},pitch={value:32};
  const full={value:true},refresh={value:-1};
  const scene=new T.Scene();
  const mat=new T.ShaderMaterial({
    uniforms:{deck:weather.deck,cloudMove:weather.cloudMove,layoutScale:weather.layoutScale,
      sun:weather.sun,grid,old,pitch,full,refresh},
    depthTest:false,depthWrite:false,
    vertexShader:'void main(){gl_Position=vec4(position.xy,0.,1.);}',
    fragmentShader:`
      uniform vec4 grid;
      uniform vec3 sun,old;
      uniform float pitch,refresh;
      uniform bool full;
      ${densityShader}
      void main(){
        vec2 pixel=floor(gl_FragCoord.xy);
        vec2 tile=floor(pixel/130.);
        vec3 slot=vec3(pixel-130.*tile-1.,tile.x+8.*tile.y);
        vec3 coord=mod(slot-grid.xyz,vec3(128.,128.,64.))+grid.xyz;
        if(!full && floor((coord.y-grid.y)*.25)!=refresh){
          vec3 rel=coord-old;
          if(all(greaterThanEqual(rel,vec3(0.)))&&all(lessThan(rel,vec3(128.,128.,64.))))discard;
        }
        vec3 p=(coord+.5)*vec3(pitch,pitch,grid.w)+vec3(cloudMove.xy,deck.x);
        float rho=cloudDensity(p,false);
        gl_FragColor=vec4(rho,lightColumn(p,sun*vec3(1.,-1.,1.)),0.,1.);
      }`
  });
  scene.add(new T.Mesh(plane,mat));
  function cascade(name,dx,threshold){
    const target=new T.WebGLRenderTarget(1040,1040,{type:T.HalfFloatType,format:T.RGFormat,depthBuffer:false});
    const corner=new T.Vector4(),drift=new T.Vector2();
    weather[name+'Field']={value:target.texture};
    weather[name+'Grid']={value:corner};
    let row=0;
    return (s,dirty)=>{
      const c=s.cloud,w=c.drift;
      const near=dx===32, dz=(near?Math.min(2048,c.thickness):c.thickness)/64;
      const x=Math.floor(((s.camPos[0]*.01-w[0])/dx-64)/4)*4;
      const y=Math.floor(((s.camPos[1]*.01-w[1])/dx-64)/4)*4;
      const max=Math.floor((Math.ceil(c.thickness/dz)-64)/4)*4;
      const z=near?T.MathUtils.clamp(Math.floor(((s.camPos[2]*.01-c.altitude)/dz-32)/4)*4,0,max):0;
      full.value=dirty||corner.w!==dz;
      refresh.value=-1;
      if(full.value){drift.fromArray(w);row=0}
      else if(x===corner.x&&y===corner.y&&z===corner.z){
        if(Math.hypot(w[0]-drift.x,w[1]-drift.y)<threshold)return;
        refresh.value=row++;
        if(row===32){row=0;drift.fromArray(w)}
      }
      old.value.copy(corner);
      grid.value=corner.set(x,y,z,dz);
      pitch.value=dx;
      renderer.setRenderTarget(target);
      renderer.render(scene,view);
    };
  }
  const near=cascade('near',32,18),wide=cascade('wide',96,64);
  let last=-1,coverage=-1,shift=0;
  return s=>{
    const c=s.cloud;
    const dirty=last>s.simTime||coverage!==c.coverage||shift!==c.drift[2];
    last=s.simTime;coverage=c.coverage;shift=c.drift[2];
    renderer.autoClear=false;
    near(s,dirty);wide(s,dirty);
    renderer.autoClear=true;
  };
}
