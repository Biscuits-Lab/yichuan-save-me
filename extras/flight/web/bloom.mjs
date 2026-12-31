import * as T from './vendor/three.module.min.js';

// Standard bloom, as in BloomSeed.hlsl, BloomFilter.hlsl and Bloom.inl.
// Downsample in linear HDR. The default negative threshold keeps all energy,
// including subpixel tracers which disappear if thresholded on a coarse mip.
const diameter=[.3,1,2,10,30,64],strength=[.055,.045,.035,.025,.02,.02];
const vertexShader=`
  varying vec2 tc;
  void main(){tc=uv;gl_Position=vec4(position.xy,0.,1.);}`;
const common=`
  varying vec2 tc;
  uniform highp sampler2D image;
  vec3 border(vec2 p,vec2 size){
    vec2 coverage=clamp(min(p,1.-p)*size+.5,0.,1.);
    return textureLod(image,p,0.).rgb*(coverage.x*coverage.y);
  }
`;
const reduce=common+`
  uniform bool seed;
  void main(){
    vec2 size=vec2(textureSize(image,0));
    vec2 dx=.5/size;
    vec3 sum=vec3(0.);
    if(seed){
      if(all(equal(mod(size,2.),vec2(0.))))sum=textureLod(image,tc,0.).rgb;
      else for(int i=0;i<4;i++){
        vec2 s=vec2(i&1,i>>1)*2.-1.;
        sum+=textureLod(image,tc+dx*s,0.).rgb*.25;
      }
    }else{
      // Apply the separable [1,2,1] tent even at odd target extents.
      for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++)
        sum+=border(tc+vec2(x,y)/size,size)*float((2-abs(x))*(2-abs(y)))*.0625;
    }
    gl_FragColor=vec4(max(sum,vec3(0.)),1.);
  }`;
const gaussian=common+`
  uniform highp sampler2D coarse;
  uniform vec2 axis,pairs[16];
  uniform int taps;
  uniform float scale;
  uniform bool addCoarse;
  void main(){
    vec2 size=vec2(textureSize(image,0));
    vec3 sum=textureLod(image,tc,0.).rgb;
    for(int i=0;i<taps;i++){
      vec2 d=pairs[i].x*axis/size;
      sum+=(border(tc-d,size)+border(tc+d,size))*pairs[i].y;
    }
    sum*=scale;
    if(addCoarse)sum+=textureLod(coarse,tc,0.).rgb;
    gl_FragColor=vec4(min(sum,vec3(65504.)),1.);
  }`;

function target(){
  return new T.WebGLRenderTarget(1,1,{type:T.HalfFloatType,depthBuffer:false});
}
export function createBloom(renderer,quad,camera,source,post){
  if(!post['post.bloom'])return null;
  const stages=diameter.map(()=>({low:target(),tmp:target(),pairs:new Float32Array(32)}));
  const u={image:{value:null},seed:{value:false},coarse:{value:null},axis:{value:new T.Vector2()},
    pairs:{value:null},taps:{value:0},scale:{value:1},addCoarse:{value:false}};
  const pass=fragmentShader=>new T.ShaderMaterial({vertexShader,fragmentShader,uniforms:u,depthWrite:false,depthTest:false});
  const down=pass(reduce),filter=pass(gaussian);
  const plane=new T.Mesh(quad,down);
  plane.frustumCulled=false;
  const scene=new T.Scene();
  scene.add(plane);
  let w=0,h=0;
  function resize(){
    w=source.width;h=source.height;
    let x=w,y=h;
    for(let i=0;i<stages.length;i++){
      const stage=stages[i];
      x=Math.ceil(x/2);y=Math.ceil(y/2);
      stage.low.setSize(x,y);stage.tmp.setSize(x,y);
      const sigma=T.MathUtils.clamp(x*diameter[i]*(post['post.size']??1)/600,.65,10);
      const k=-.5/(sigma*sigma);
      stage.norm=1;stage.taps=0;
      for(let j=1;j<=Math.min(31,Math.ceil(3*sigma));j+=2){
        const a=Math.exp(k*j*j),b=Math.exp(k*(j+1)*(j+1));
        stage.pairs[j-1]=j+b/(a+b);stage.pairs[j]=a+b;
        stage.norm+=2*(a+b);stage.taps++;
      }
    }
  }
  function draw(to){
    plane.material.uniformsNeedUpdate=true;
    renderer.setRenderTarget(to);
    renderer.render(scene,camera);
  }
  function render(){
    if(w!==source.width||h!==source.height)resize();
    plane.material=down;
    u.image.value=source.texture;
    for(let i=0;i<stages.length;i++){
      u.seed.value=i===0;
      draw(stages[i].low);
      u.image.value=stages[i].low.texture;
    }
    plane.material=filter;
    u.coarse.value=null;
    for(let i=stages.length-1;i>=0;i--){
      const s=stages[i];
      u.pairs.value=s.pairs;u.taps.value=s.taps;
      u.axis.value.set(1,0);u.image.value=s.low.texture;
      u.scale.value=1/s.norm;u.addCoarse.value=false;
      draw(s.tmp);
      u.axis.value.set(0,1);u.image.value=s.tmp.texture;
      u.scale.value=strength[i]/s.norm;u.addCoarse.value=!!u.coarse.value;
      draw(s.low);
      u.coarse.value=s.low.texture;
    }
  }
  return {render,texture:stages[0].low.texture};
}
