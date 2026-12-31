import * as T from './vendor/three.module.min.js';

// Meter.hlsl interleaves 64x64 samples over a 4x4 atlas, four bins per
// texel. Its sixth mip holds all 64 bins without any JS readback.
export function createMeter(renderer,quad,camera,source,meter,post){
  const bins=new T.WebGLRenderTarget(256,256,{
    type:T.HalfFloatType,depthBuffer:false,generateMipmaps:true,minFilter:T.NearestMipmapNearestFilter
  });
  const prior=new T.WebGLRenderTarget(1,1,{type:T.HalfFloatType,depthBuffer:false});
  const elapsed={value:-1},gain={value:2**post['post.exposure']};
  const material=(uniforms,fragmentShader)=>new T.ShaderMaterial({
    uniforms,depthTest:false,depthWrite:false,
    vertexShader:'void main(){gl_Position=vec4(position.xy,0.,1.);}',fragmentShader
  });
  const histogram=material({frame:{value:source.texture}},`
    uniform highp sampler2D frame;
    void main(){
      ivec2 pixel=ivec2(gl_FragCoord.xy),slot=pixel/64,base=pixel%64;
      ivec2 size=min((textureSize(frame,0)+1)/2,ivec2(1920,1080));
      float first=float(slot.x+4*slot.y)*4.;
      vec4 sum=vec4(0.),centres=first+vec4(0.,1.,2.,3.);
      for(int y=base.y;y<size.y;y+=64)for(int x=base.x;x<size.x;x+=64){
        vec3 c=textureLod(frame,(vec2(x,y)+.5)/vec2(size),0.).rgb;
        float ev=log2(max(1.e-10,dot(c,vec3(1./3.))));
        float bucket=clamp((ev+10.)*2.1,0.,63.);
        sum+=max(vec4(0.),1.-abs(centres-bucket));
      }
      if(first==0.)sum.x=0.;
      gl_FragColor=sum;
    }`);
  const adapt=material({hist:{value:bins.texture},previous:{value:prior.texture},elapsed,gain},`
    uniform highp sampler2D hist,previous;
    uniform float elapsed,gain;
    void main(){
      vec4 bins[16];float n=0.;
      for(int i=0;i<16;i++){
        vec4 mass=texelFetch(hist,ivec2(i%4,i/4),6);
        bins[i]=mass;
        n+=dot(mass,vec4(1.));
      }
      float seen=0.,total=0.,light=0.;
      for(int i=0;i<64;i++){
        float count=bins[i/4][i%4];
        float w=max(0.,min(seen+count,.9*n)-max(seen,.1*n));
        light+=w*(float(i)/2.1-10.);
        total+=w;seen+=count;
      }
      float target=total>0.?clamp(log2(.18)-light/total,-22.4739,7.5261):7.5261;
      float ev=target;
      if(elapsed>=0.){
        float old=texelFetch(previous,ivec2(0),0).x;
        float delta=target-old,travel=elapsed*(delta<0.?3.:1.);
        float stepEV=min(travel,max(0.,abs(delta)-1.5));
        ev=target-sign(delta)*(abs(delta)-stepEV)*exp((stepEV-travel)/1.5);
      }
      gl_FragColor=vec4(ev,gain*exp2(ev),target,1.);
    }`);
  const freeze=material({current:{value:meter.texture}},`
    uniform highp sampler2D current;
    void main(){gl_FragColor=texelFetch(current,ivec2(0),0);}`);
  const scene=new T.Scene(),plane=new T.Mesh(quad,histogram);
  plane.frustumCulled=false;scene.add(plane);
  let last=-1,view=null,loss=null;
  function draw(dest,pass){
    plane.material=pass;
    renderer.setRenderTarget(dest);
    renderer.render(scene,camera);
  }
  return s=>{
    const dt=s.time-last;
    elapsed.value=dt>=0&&dt<.5&&s.thirdPerson===view&&s.crashed===loss?dt:-1;
    last=s.time;view=s.thirdPerson;loss=s.crashed;
    draw(bins,histogram);
    draw(meter,adapt);
    draw(prior,freeze);
  };
}
