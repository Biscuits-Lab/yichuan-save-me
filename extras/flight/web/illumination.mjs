import materials from './vfx/materials.mjs';

// AetherLite can see emissive surfaces. For WebGL, approximate that short
// range return with the two strongest distinct sources, in centimetres.
// xyz = view-space centre, w = squared equivalent projected radius.
export const localSources = `
  uniform int fxCount;
  uniform vec4 fxCentre[2], fxEnergy[2];
  float fxFalloff(int i, float distance2){
    float edge = max(0.,1.-distance2*fxEnergy[i].w);
    return edge*edge/(distance2+fxCentre[i].w);
  }`;

export const localScatter = localSources + `
  vec3 fxScatter(vec3 point){
    vec3 energy = vec3(0.);
    for(int i=0;i<fxCount;++i){
      vec3 d = fxCentre[i].xyz-point;
      energy += fxEnergy[i].xyz*fxFalloff(i,dot(d,d));
    }
    return energy*.318309886;
  }`;

const localSurface = `
  for(int sourceIndex=0;sourceIndex<fxCount;++sourceIndex){
    vec3 d = fxCentre[sourceIndex].xyz-geometryPosition;
    float d2 = dot(d,d);
    if(d2*fxEnergy[sourceIndex].w>=1. || dot(d,geometryNormal)<=0.)continue;
    IncidentLight source;
    source.direction = d*inversesqrt(max(d2,.0001));
    source.color = fxEnergy[sourceIndex].xyz*fxFalloff(sourceIndex,d2)*inverseEyeAdaptation();
    source.visible = true;
    RE_Direct(source,geometryPosition,geometryNormal,geometryViewDir,geometryClearcoatNormal,material,reflectedLight);
  }`;

// The tracer and burst meshes are solid emissive geometry. Integrate the
// mean projected area once, taking their HDR colour from the cooked palette.
function lamp(T,model) {
  const {geometry,material}=model.children[0];
  const {position,uv}=geometry.attributes;
  const palette=material.emissiveMap.image;
  const index=4*Math.floor(uv.getX(0)*palette.width);
  const [r,g,b]=palette.data.subarray(index,index+3);
  const ids=geometry.index.array;
  const a=new T.Vector3(),u=a.clone(),v=a.clone();
  let area=0,centre=0;
  for(let i=0;i<ids.length;i+=3){
    a.fromBufferAttribute(position,ids[i]);
    u.fromBufferAttribute(position,ids[i+1]);
    v.fromBufferAttribute(position,ids[i+2]);
    const x=(a.x+u.x+v.x)/3;
    const projected=u.sub(a).cross(v.sub(a)).length()/8;
    area+=projected;
    centre+=x*projected;
  }
  return {r,g,b,area,x:centre/area};
}

export function createIllumination(T,root,assets,camera,exposure,eyeAdaptation){
  const slots=[new T.Vector4(),new T.Vector4()];
  const energy=[new T.Vector4(),new T.Vector4()];
  const uniforms={fxCount:{value:0},fxCentre:{value:slots},fxEnergy:{value:energy}};
  const tracer=lamp(T,assets.trace),hostile=lamp(T,assets.hostileTrace),blast=lamp(T,assets.blast);
  const offset=new T.Vector3(),rotation=new T.Quaternion();
  const frames=materials.flame.light, jet=materials.jet.light[0];
  const rank=[0,0];
  let count=0;
  function offer(x,y,z,area,r,g,b){
    // Radiance times projected area yields radiant intensity. Regularize
    // the inverse-square response inside the emitter, including skin hits.
    const peak=area*Math.max(r,g,b);
    if(peak<=0)return;
    const dx=x-camera.position.x,dy=-y-camera.position.y,dz=z-camera.position.z;
    const radius2=area/Math.PI;
    const strength=peak/(dx*dx+dy*dy+dz*dz+radius2);
    if(strength<=rank[1])return;
    let k=0;
    for(;k<count;k++){
      const p=slots[k];
      const a=p.x-dx,b=p.y-dy,c=p.z-dz;
      if(a*a+b*b+c*c<Math.max(p.w,radius2))break;
    }
    if(k<count && strength<=rank[k])return;
    if(k===count && count<2)count++;
    if(strength>rank[0]){
      if(k!==0){slots[1].copy(slots[0]);energy[1].copy(energy[0]);rank[1]=rank[0];}
      k=0;
    }else k=1;
    rank[k]=strength;
    slots[k].set(dx,dy,dz,radius2);
    // Bound each source where the peak incoming irradiance falls below .02.
    energy[k].set(area*r,area*g,area*b,.02/peak);
  }
  function atlas(stream){
    const v=stream.data;
    // Each six-vertex card comes from RaiderFire::atlasQuad. No extra
    // event timers: the current size and flipbook blend drive the return.
    for(let i=0,end=stream.count*6;i<end;i+=36){
      const cell=Math.floor(v[i+3]*4)+4*Math.floor(v[i+4]*4);
      if(cell>=10 && cell!==15)continue;
      const a=frames[cell],b=frames[Math.min(15,cell+1)],f=v[i+5];
      const x=v[i+6]-v[i],y=v[i+7]-v[i+1],z=v[i+8]-v[i+2];
      const u=v[i+30]-v[i+6],w=v[i+31]-v[i+7],t=v[i+32]-v[i+8];
      const area=Math.sqrt((x*x+y*y+z*z)*(u*u+w*w+t*t));
      offer((v[i]+v[i+30])*.5,(v[i+1]+v[i+31])*.5,(v[i+2]+v[i+32])*.5,
        cell===15?area*.61:area,a[0]+(b[0]-a[0])*f,a[1]+(b[1]-a[1])*f,a[2]+(b[2]-a[2])*f);
    }
  }
  function update(fx){
    count=0;rank[0]=rank[1]=0;
    atlas(fx.fire);atlas(fx.plume);
    for(const p of fx.blasts){
      offer(p.pos[0],p.pos[1],p.pos[2],blast.area*p.scale[0]*p.scale[1],blast.r,blast.g,blast.b);
    }
    for(const p of fx.jets){
      offer(p.pos[0],p.pos[1],p.pos[2],10000*p.scale[0]*p.scale[1],jet[0],jet[1],jet[2]);
    }
    for(const p of fx.tracers){
      const l=p.id<5?tracer:hostile;
      offset.set(l.x*p.scale[0],0,0).applyQuaternion(rotation.fromArray(p.quat));
      offer(p.pos[0]+offset.x,p.pos[1]+offset.y,p.pos[2]+offset.z,l.area*p.scale[0],l.r,l.g,l.b);
    }
    uniforms.fxCount.value=count;
    if(!count)return;
    rotation.copy(camera.quaternion).invert();
    for(let i=0;i<count;i++){
      const p=slots[i];
      offset.copy(p).applyQuaternion(rotation);
      p.set(offset.x,offset.y,offset.z,p.w);
    }
  }

  // Chain the existing wet-coat and palette hooks. A fixed shader layout
  // avoids shader recompilation on each shot. With no sources the loop is empty.
  function bind(){
    const seen=new Set();
    root.traverse(node=>{
      const m=node.material;
      if(!m?.isMeshStandardMaterial || seen.has(m))return;
      seen.add(m);
      const previous=m.onBeforeCompile,key=m.customProgramCacheKey()+'|flight-return';
      m.customProgramCacheKey=()=>key;
      m.onBeforeCompile=function(shader,renderer){
        previous.call(this,shader,renderer);
        Object.assign(shader.uniforms,exposure,uniforms);
        const end='#include <lights_fragment_end>';
        shader.fragmentShader=eyeAdaptation+localSources+'\n'+shader.fragmentShader.replace(end,localSurface+'\n'+end);
      };
    });
  }
  return {uniforms,update,bind};
}
