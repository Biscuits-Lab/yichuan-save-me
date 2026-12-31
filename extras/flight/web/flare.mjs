import * as T from './vendor/three.module.min.js';

// The Windows lens samples a black border. WebGL clamp-to-edge needs a
// separate coverage term to retain the half-texel edge of that filter.
export const flareShader=`
  uniform highp sampler2D lfGhosts,lfCorona;
  uniform vec3 lfTint;
  uniform float lfSize;
  vec3 ghostFlare(vec2 radial,vec2 size){
    if(lfSize<=0.)return vec3(0.);
    const vec3 tint[8]=vec3[](
      vec3(.34,.26,.18),vec3(.38,.39,.24),vec3(.34,.30,.21),vec3(.34,.52,.35),
      vec3(.73,.42,.21),vec3(1.,.48,.22),vec3(.78,.33,.16),vec3(.36,.16,.09));
    const float scale[8]=float[](.70,.21,-.28,-.77,-1.33,-1.61,-1.96,-2.45);
    vec2 guard=size/(size+.02*size.x*lfSize);
    vec2 pixels=vec2(textureSize(lfGhosts,0));
    // All internal surfaces address row zero as the TOP of the native view.
    vec2 r=vec2(radial.x,-radial.y);
    vec3 sum=vec3(0.);
    for(int i=0;i<8;i++){
      vec2 axis=r/scale[i];
      float d=dot(axis,axis);
      float mask=clamp(1.-d,0.,1.)*clamp(1.-.64*d,0.,1.);
      vec2 q=.5+axis*guard;
      vec2 coverage=clamp(min(q,1.-q)*pixels+.5,0.,1.);
      vec3 light=textureLod(lfGhosts,q,0.).rgb*(coverage.x*coverage.y);
      sum+=light*tint[i]*(mask*mask);
    }
    return (sum+textureLod(lfCorona,r+.5,0.).rgb)*lfTint;
  }`;

const vertex=`
  varying vec2 lfUV;
  void main(){lfUV=uv;gl_Position=vec4(position.xy,0.,1.);}`;

// Store the native quarter-pixel centroid in alpha. The reduction levels must
// use 32-bit floats, with explicit zero padding for incomplete edge tiles.
const centroid=`
  uniform highp sampler2D lfImage;
  float lfFlux(vec3 c){return dot(c,vec3(1.));}
  float lfEncode(vec2 p){
    vec2 q=roundEven(p*4.);
    return q.x+32768.*q.y;
  }
  vec2 lfDecode(float a){
    uint q=uint(a);
    return .25*vec2(q&32767u,q>>15u);
  }
  vec4 lfTile(ivec2 p){
    if(any(lessThan(p,ivec2(0)))||any(greaterThanEqual(p,textureSize(lfImage,0))))return vec4(0.);
    return texelFetch(lfImage,p,0);
  }`;

const seed=centroid+`
  uniform highp sampler2D lfMeter;
  uniform vec2 lfExtent;
  uniform float lfThreshold;
  void main(){
    float threshold=lfThreshold/max(1.e-10,texelFetch(lfMeter,ivec2(0),0).g);
    vec2 origin=floor(gl_FragCoord.xy)*8.;
    vec3 sum=vec3(0.);
    vec2 moment=vec2(0.);
    for(int j=0;j<4;j++)for(int i=0;i<4;i++){
      vec2 offset=vec2(i,j)*2.+1.;
      vec2 at=origin+offset,q=at/lfExtent;
      vec3 c=max(vec3(0.),textureLod(lfImage,vec2(q.x,1.-q.y),0.).rgb);
      vec2 coverage=clamp((lfExtent-at+1.)*.5,0.,1.);
      c*=step(threshold,lfFlux(c))*coverage.x*coverage.y;
      moment+=offset*lfFlux(c);
      sum+=c;
    }
    gl_FragColor=vec4(sum*.0625,lfEncode(moment/max(1.e-12,lfFlux(sum))));
  }`;

const merge=centroid+`
  uniform float lfCell;
  void main(){
    ivec2 parent=ivec2(gl_FragCoord.xy)*2;
    vec3 sum=vec3(0.);
    vec2 moment=vec2(0.);
    for(int i=0;i<4;i++){
      ivec2 d=ivec2(i&1,i>>1);
      vec4 child=lfTile(parent+d);
      sum+=child.rgb;
      moment+=(lfDecode(child.a)+vec2(d)*lfCell)*lfFlux(child.rgb);
    }
    gl_FragColor=vec4(sum,lfEncode(moment/max(1.e-12,lfFlux(sum))));
  }`;

// Independent of the camera iris. The RG8 mask stores edge distance and
// transmission, which can then be integrated over the projected diameter.
const aperture=`
  varying vec2 lfUV;
  void main(){
    vec2 p=2.*lfUV-1.;
    float angle=atan(p.y,p.x),sector=1.04719755;
    float edge=length(p)*cos((fract((angle-.22)/sector)-.5)*sector)/.852;
    float streaks=sin(43.*angle+sin(19.*angle))*sin(82.*angle+3.*sin(9.*angle));
    float glass=.71+.17*edge+.13*streaks*clamp(3.*edge,0.,1.);
    float rim=.17*smoothstep(.86,.98,edge);
    gl_FragColor=vec4(clamp(vec2(1.-.5*edge,glass+rim),0.,1.),0.,1.);
  }`;

// A light straddling tiles keeps a shared centre without duplicating flux.
// The corona uses coarser tiles and suppresses broad uniform bright regions.
const scatterVertex=centroid+`
  uniform vec2 lfExtent,lfInverseGuard,lfSpan;
  uniform float lfCell,lfRadius,lfWeight;
  varying vec2 lfUV;
  flat out vec3 lfRadiance;
  flat out int lfLayer;
  void main(){
    #if CORONA
      int id=gl_InstanceID/3;
      lfLayer=gl_InstanceID%3;
    #else
      int id=gl_InstanceID;
      lfLayer=0;
    #endif
    int columns=textureSize(lfImage,0).x;
    ivec2 tile=ivec2(id%columns,id/columns);
    vec4 light=lfTile(tile);
    lfUV=uv;
    lfRadiance=vec3(0.);
    gl_Position=vec4(2.,2.,0.,1.);
    if(light.a<=0.)return;
    vec2 pointPx=vec2(tile)*lfCell+lfDecode(light.a);
    vec2 moment=vec2(0.);
    float weight=0.,surround=0.;
    for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++){
      ivec2 other=tile+ivec2(i,j);
      vec4 tap=lfTile(other);
      vec2 delta=vec2(other)*lfCell+lfDecode(tap.a)-pointPx;
      float l=lfFlux(tap.rgb);
      #if CORONA
        float nearby=1.-smoothstep(.04,.55,dot(delta,delta)/(lfCell*lfCell));
        surround+=l*(1.-nearby);
      #else
        float nearby=1.-smoothstep(.35,1.,dot(delta,delta)/max(1.,lfRadius*lfRadius));
      #endif
      moment+=delta*(l*nearby);
      weight+=l*nearby;
    }
    #if CORONA
      float contrast=clamp(1.-surround*.45/max(1.e-10,weight),0.,1.);
      if(contrast<=0.)return;
      vec2 center=(pointPx+moment/max(1.e-10,weight))/lfExtent;
      vec2 radial=center-.5;
      vec2 aspectUV=min(lfExtent.x,lfExtent.y)/lfExtent;
      vec2 span=aspectUV*(lfLayer==0?.59:lfLayer==1?.70:.092);
      if(lfLayer==1)center+=vec2(-.123,.155)*aspectUV;
      if(lfLayer==2)center=.5-1.78*radial;
    #else
      float contrast=1.;
      pointPx+=moment/max(1.e-12,weight);
      vec2 radial=pointPx/lfExtent-.5;
      vec2 center=.5+(pointPx-.5*lfExtent)*lfInverseGuard;
      vec2 span=lfSpan;
    #endif
    float falloff=clamp(1.-dot(radial,radial),0.,1.);
    lfRadiance=light.rgb*(lfWeight*falloff*falloff*contrast);
    gl_Position=vec4(2.*(center+(uv-.5)*span)-1.,0.,1.);
  }`;

const scatter=`
  varying vec2 lfUV;
  flat in vec3 lfRadiance;
  uniform highp sampler2D lfMask;
  uniform float lfDiameter;
  uniform bool lfCustom;
  void main(){
    if(lfCustom){
      gl_FragColor=vec4(lfRadiance*texture2D(lfMask,lfUV).rgb,0.);
      return;
    }
    vec2 lens=textureLod(lfMask,lfUV,0.).rg;
    float mask=lens.y*clamp((lens.x-.5)*lfDiameter*.87+.5,0.,1.);
    vec2 tent=clamp(1.-abs(lfUV-.5)*lfDiameter,0.,1.);
    mask=mix(.54*lfDiameter*lfDiameter*tent.x*tent.y,mask,smoothstep(2.,4.,lfDiameter));
    gl_FragColor=vec4(lfRadiance*mask,0.);
  }`;

const corona=`
  varying vec2 lfUV;
  flat in vec3 lfRadiance;
  flat in int lfLayer;
  void main(){
    vec2 p=lfUV*2.-1.;
    float r=length(p);
    vec3 color;
    if(lfLayer==0){
      float core=11.*exp2(-29.*r)+2.7*exp2(-12.*r);
      float warm=1.4*exp2(-7.*r)+.28*exp2(-4.*r);
      float edge=(r-.493)*52.;
      float halo=.115*exp2(-edge*edge)+.05*exp2(-.09*edge*edge);
      color=core*vec3(1.,.87,.69)+(warm+halo)*vec3(1.,.48,.17);
    }else if(lfLayer==1){
      float arc=(r-.85)*78.;
      float rim=(.32*exp2(-arc*arc)+.08*exp2(-.08*arc*arc))*(.16+.84*pow(abs(p.x),3.));
      color=rim*vec3(.84,.94,1.);
    }else{
      color=vec3(.29,.082,.023)*(1.-smoothstep(.35,1.,r));
    }
    color*=1.-smoothstep(.68,1.,r);
    gl_FragColor=vec4(min(lfRadiance*color,vec3(65504.)),0.);
  }`;

export function createFlare(renderer,quad,camera,source,meter,post){
  const size=T.MathUtils.clamp(post['post.flareSize']??3,0,32);
  const tint=post['post.flareTint']??'ffffff';
  // lighting.post_settings interprets the six hex digits as linear RGB.
  const color=typeof tint==='string'
    ? new T.Color().setHex(parseInt(tint,16),T.LinearSRGBColorSpace)
    : new T.Color(...tint);
  const enabled=post['post.flare']>0&&post['post.bloom']>0&&size>0&&(color.r+color.g+color.b)>0;
  const uniforms={lfGhosts:{value:null},lfCorona:{value:null},
    lfTint:{value:color},lfSize:{value:enabled?size:0}};
  if(!enabled)return {uniforms,render(){}};

  const target=(type=T.HalfFloatType,format=T.RGBAFormat)=>{
    const filter=type===T.FloatType?T.NearestFilter:T.LinearFilter;
    return new T.WebGLRenderTarget(1,1,{type,format,depthBuffer:false,generateMipmaps:false,
      minFilter:filter,magFilter:filter});
  };
  const custom=post['post.flareShape']?.isTexture?post['post.flareShape']:null;
  const mask=custom?null:target(T.UnsignedByteType,T.RGFormat);
  const ghosts=target(),halo=target();
  uniforms.lfGhosts.value=ghosts.texture;
  uniforms.lfCorona.value=halo.texture;
  const u={
    lfImage:{value:null},lfMeter:{value:meter.texture},lfMask:{value:custom??mask.texture},
    lfExtent:{value:new T.Vector2()},lfSpan:{value:new T.Vector2()},lfInverseGuard:{value:new T.Vector2()},
    lfWeight:{value:0},lfThreshold:{value:post['post.flareThreshold']??8},
    lfCell:{value:0},lfDiameter:{value:0},lfRadius:{value:0},lfCustom:{value:!!custom}
  };
  const pass=(fragmentShader,sprite=false)=>new T.ShaderMaterial({
    vertexShader:sprite?scatterVertex:vertex,fragmentShader,uniforms:u,
    defines:{CORONA:fragmentShader===corona?1:0},depthWrite:false,depthTest:false,
    transparent:sprite,blending:sprite?T.CustomBlending:T.NoBlending,
    blendSrc:T.OneFactor,blendDst:T.OneFactor
  });
  const shape=pass(aperture),pool=pass(seed),reduce=pass(merge);
  const scatterPass=pass(scatter,true),coronaPass=pass(corona,true);
  const instances=new T.InstancedBufferGeometry();
  instances.setIndex(quad.index);
  instances.setAttribute('position',quad.getAttribute('position'));
  instances.setAttribute('uv',quad.getAttribute('uv'));
  const scene=new T.Scene(),mesh=new T.Mesh(quad,pool);
  mesh.frustumCulled=false;
  scene.add(mesh);

  const levels=[];
  let w=0,h=0,scatterLevel=0,lastLevel=0,area=0,power=0,maskReady=false;
  function resize(){
    w=source.width;h=source.height;
    const radius=.01*size*w;
    const shift=custom?0:Math.floor(Math.log2(Math.max(1,radius/24)));
    const halfW=Math.ceil(w/2),halfH=Math.ceil(h/2);
    ghosts.setSize(Math.max(1,halfW>>shift),Math.max(1,halfH>>shift));
    halo.setSize(halfW,halfH);
    const gw=w+2*radius,gh=h+2*radius;
    const dx=Math.max(2/ghosts.width,2*radius/gw),dy=Math.max(2/ghosts.height,2*radius/gh);
    area=64/(gw*gh*dx*dy);
    power=64/Math.max(1,.000225*w*w);
    u.lfExtent.value.set(w,h);
    u.lfSpan.value.set(dx,dy);
    u.lfInverseGuard.value.set(1/gw,1/gh);
    u.lfRadius.value=radius;
    u.lfDiameter.value=dx*ghosts.width;
    scatterLevel=1;
    while((8<<scatterLevel)<radius)scatterLevel++;
    lastLevel=scatterLevel;
    while((8<<lastLevel)<Math.min(w,h)/12)lastLevel++;
    for(let i=0;i<=lastLevel;i++){
      const tile=levels[i]??=target(T.FloatType);
      tile.setSize(Math.ceil(w/(8<<i)),Math.ceil(h/(8<<i)));
    }
    while(levels.length>lastLevel+1)levels.pop().dispose();
  }
  function draw(output,material,count=0){
    mesh.geometry=count?instances:quad;
    mesh.material=material;
    instances.instanceCount=count;
    material.uniformsNeedUpdate=true;
    renderer.setRenderTarget(output);
    renderer.render(scene,camera);
  }
  function project(level,output,material,layers,weight){
    const tiles=levels[level];
    u.lfImage.value=tiles.texture;
    u.lfCell.value=8<<level;
    u.lfWeight.value=weight;
    draw(output,material,tiles.width*tiles.height*layers);
  }
  const clear=new T.Color();
  function render(){
    if(w!==source.width||h!==source.height)resize();
    if(mask&&!maskReady){
      mask.setSize(128,128);
      draw(mask,shape);
      maskReady=true;
    }
    u.lfImage.value=source.texture;
    draw(levels[0],pool);
    for(let i=1;i<=lastLevel;i++){
      u.lfImage.value=levels[i-1].texture;
      u.lfCell.value=8<<(i-1);
      draw(levels[i],reduce);
    }
    // Additive HDR targets need black independently of the scene backdrop.
    renderer.getClearColor(clear);
    const alpha=renderer.getClearAlpha();
    renderer.setClearColor(0,0);
    try{
      project(scatterLevel,ghosts,scatterPass,1,area);
      project(lastLevel,halo,coronaPass,3,power);
    }finally{renderer.setClearColor(clear,alpha)}
  }
  return {render,uniforms};
}
