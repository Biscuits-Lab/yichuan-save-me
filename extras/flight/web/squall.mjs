import * as T from './vendor/three.module.min.js';

// Local drop trajectories, as in Particle.hlsl. Only the disc transforms change
// on the CPU. Depth compare against the resolved scene before refracting it.
export function createSquall(render,camera,frame,spec) {
  const group=new T.Scene(), root=new T.Group();
  root.scale.y=-1;
  group.add(root);
  const time={value:0};
  function disc(e) {
    const count=Math.ceil(e.rate*e.lifetime);
    const geometry=new T.InstancedBufferGeometry().copy(new T.OctahedronGeometry(1));
    const starts=new Float32Array(4*count), speeds=new Float32Array(4*count);
    let seed=e.seed;
    function random(){seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296}
    for(let i=0;i<count;i++) {
      const a=random()*Math.PI*2,r=Math.sqrt(random())*e.radiusCm;
      starts.set([Math.cos(a)*r,Math.sin(a)*r,0,i/e.rate],4*i);
      speeds.set(e.velocity.map((v,k)=>v+e.spread[k]*(2*random()-1)),4*i);
      speeds[4*i+3]=.8+.4*random();
    }
    geometry.setAttribute('source',new T.InstancedBufferAttribute(starts,4));
    geometry.setAttribute('speed',new T.InstancedBufferAttribute(speeds,4));
    geometry.instanceCount=count;
    const mat=new T.ShaderMaterial({
      depthTest:false,depthWrite:false, transparent:true,
      uniforms:{time,image:{value:frame.texture},depthMap:{value:frame.depthTexture},
        ior:{value:e.refractionIOR},light:{value:e.emissive},life:{value:e.lifetime},
        force:{value:new T.Vector4(...e.acceleration,e.drag)},
        style:{value:new T.Vector4(e.startCm,e.endCm,e.midSize,e.midBrightness)},
        start:{value:new T.Color('#'+e.startColor)},end:{value:new T.Color('#'+e.endColor)}},
      vertexShader:`
        attribute vec4 source,speed;
        uniform float time,life;
        uniform vec4 force,style;
        uniform vec3 start,end;
        varying vec3 face,tint;
        void main(){
          float t=mod(time-source.w,life),u=t/life,peak=4.*u*(1.-u);
          float k=force.w,drag=exp(-k*t);
          vec3 terminal=force.xyz/k;
          vec3 p=source.xyz+(speed.xyz-terminal)*((1.-drag)/k)+terminal*t;
          vec3 v=(speed.xyz-terminal)*drag+terminal;
          vec3 z=normalize(v);
          vec3 x=normalize(cross(abs(z.z)>.95?vec3(1,0,0):vec3(0,0,1),z));
          mat3 axes=mat3(x,cross(z,x),z);
          float r=mix(style.x,style.y,u)*speed.w*mix(1.,style.z,peak);
          p+=axes*(position*vec3(1.,1.,clamp(length(v)*.018,1.,9.)*1.62))*r;
          face=normalMatrix*axes*position;
          tint=mix(start,end,u)*mix(1.,style.w,peak);
          gl_Position=projectionMatrix*modelViewMatrix*vec4(p,1.);
        }`,
      fragmentShader:`
        uniform float logDepthBufFC;
        uniform highp sampler2D image,depthMap;
        uniform float ior,light;
        varying vec3 face,tint;
        void main(){
          if(log2(1.+1./gl_FragCoord.w)*.5*logDepthBufFC>texelFetch(depthMap,ivec2(gl_FragCoord.xy),0).r)discard;
          vec3 n=normalize(face);
          vec2 bend=refract(vec3(0.,0.,-1.),n,1./ior).xy;
          vec2 uv=(gl_FragCoord.xy+bend*6.)/vec2(textureSize(image,0));
          float r=(ior-1.)/(ior+1.);
          float f=r*r+(1.-r*r)*pow(1.-abs(n.z),5.);
          vec3 c=mix(textureLod(image,uv,0.).rgb,tint*.35,f)+light*tint;
          gl_FragColor=vec4(c,.67);
          #include <colorspace_fragment>
        }`
    });
    const mesh=new T.Mesh(geometry,mat);
    mesh.frustumCulled=false;
    root.add(mesh);
    return mesh;
  }
  const bands=spec.rain.filter(e=>e.enabled).map(disc);
  const cabin=new T.Vector3(),heading=new T.Vector3(),q=new T.Quaternion();
  return s=>{
    if(!s.rain)return;
    time.value=s.simTime;
    q.fromArray(s.quat);
    heading.set(1,0,0).applyQuaternion(q);
    cabin.set(-9,0,66).applyQuaternion(q);
    cabin.x+=s.pos[0];cabin.y+=s.pos[1];cabin.z+=s.pos[2];
    const drift=Math.atan2(s.speed,1320), bearing=Math.atan2(heading.y,heading.x);
    const lift=290*Math.cos(drift);
    const along=Math.hypot(heading.x,heading.y)*Math.sin(drift)+heading.z*Math.cos(drift);
    const clear=880*Math.sqrt(Math.max(0,1-along*along))+164+Math.max(0,-heading.z*lift);
    const strength=s.rain*bands.length;
    for(let i=0;i<bands.length;i++) {
      const b=bands[i];
      b.visible=i<strength;
      if(!b.visible)continue;
      const approach=1-T.MathUtils.smoothstep(strength-i,0,1);
      const range=clear+Math.max(0,along)*((2076+545*i)*.52+34)+9200*approach*approach;
      b.position.copy(cabin).addScaledVector(heading,range);
      b.position.z+=lift;
      b.rotation.set(0,drift,bearing,'ZYX');
    }
    render.autoClear=false;
    render.render(group,camera);
    render.autoClear=true;
  };
}
