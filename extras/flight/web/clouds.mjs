// WebGL port of the physical cloud field in CloudField.hlsli. The flight
// module samples this same lattice in metres for turbulence and cloud audio.
export const densityShader=`
  uniform vec4 deck;       // base, thickness, coverage, density
  uniform vec3 cloudMove,layoutScale,tint;
  vec4 noiseCorners(uvec4 v){
    v^=v>>16u;
    v*=0x7feb352du;
    v^=v>>15u;
    return vec4(v&0x00ffffffu)/16777216.;
  }
  float plane(vec2 p,uint z){
    uvec2 i=uvec2(ivec2(floor(p)));
    uint a=i.x+i.y*1619u+z*31337u;
    vec2 f=fract(p); f=f*f*(3.-2.*f);
    vec4 v=noiseCorners(a+uvec4(0u,1u,1619u,1620u));
    return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
  }
  float cloudNoise(vec3 p){
    uvec3 i=uvec3(ivec3(floor(p)));
    uint a=i.x+i.y*1619u+i.z*31337u;
    vec3 f=fract(p); f=f*f*(3.-2.*f);
    uvec4 c=a+uvec4(0u,1619u,31337u,32956u);
    vec4 v=mix(noiseCorners(c),noiseCorners(c+1u),f.x);
    return mix(mix(v.x,v.y,f.y),mix(v.z,v.w,f.y),f.z);
  }
  float cloudDensity(vec3 p,bool coarse){
    float h=(p.z-deck.x)/deck.y;
    if(h<=0.||h>=1.)return 0.;
    float layer=h-cloudMove.z/deck.y;
    vec3 q=vec3((p.xy-cloudMove.xy+layoutScale.xy)/layoutScale.z+vec2(4.31,12.8),1.73+1.65*layer);
    float core=plane(q.xy,2u);
    float weather=cloudNoise(vec3(q.xy*.57,2.41));
    float spread=smoothstep(.25,.78,plane(q.xy*.71,10u));
    float bank=.5*core+.38*weather+spread*(.035+.16*(weather-core));
    float bias=.28*(deck.z-.55)+.60*max(0.,deck.z-.65)-.65*max(0.,.34-deck.z);
    if(h>=.15+.85*smoothstep(.55,1.,bank+.12+bias))return 0.;
    bank+=.12*plane(q.xy*2.21,4u);
    float z=h/(.15+.85*smoothstep(.55,1.,bank+bias));
    if(z>=1.)return 0.;
    float cap=smoothstep(0.,.15,z)*(1.-smoothstep(.38,1.,z));
    float humidity=.64*bank-.05*spread+bias-.21*(1.-cap);
    float threshold=coarse?.54:.38;
    if(humidity+.36<threshold)return 0.;
    humidity+=.36*cloudNoise(vec3(q.xy*4.,3.+5.*layer));
    if(humidity<threshold)return 0.;
    if(!coarse&&humidity<.83){
      vec3 drift=vec3(cloudMove.xy*(.00024+.00014*h),0.);
      vec3 cells=q*vec3(7.8,7.8,9.)+drift;
      cells+=.62*cloudNoise(cells*1.7);
      float billows=.54*cloudNoise(cells)+.27*cloudNoise(cells*2.44-drift)
                   +.13*cloudNoise(cells*5.61)+.06*cloudNoise(cells*12.7);
      humidity+=.32*(billows-.5);
    }
    return smoothstep(.54,.67,humidity)*cap;
  }
  float lightColumn(vec3 p,vec3 light){
    float optical=0.;
    for(int l=0;l<4;l++){
      float r=exp2(float(l))*120.;
      optical+=r*cloudDensity(p+light*(r*1.5-120.),true);
    }
    return optical;
  }
`;

export const fieldShader=densityShader+`
  uniform vec3 cloudBase,cloudTop;
  uniform vec2 cloudOptics;
  uniform highp sampler2D nearField,wideField;
  uniform vec4 nearGrid,wideGrid;
  vec2 cellUV(vec2 xy,float z){
    float index=mod(z,64.);
    vec2 tile=vec2(mod(index,8.),floor(index/8.));
    return (tile*130.+1.+xy)/1040.;
  }
  bool cachedLayer(highp sampler2D atlas,vec4 grid,vec3 pos,float pitch,out vec2 samplePair){
    vec3 cell=pos/vec3(pitch,pitch,grid.w);
    vec3 edge=abs(cell-(grid.xyz+vec3(64,64,32)));
    if(any(greaterThan(edge.xy,vec2(63.)))||edge.z>32.)return false;
    vec2 xy=mod(cell.xy,128.);
    float z=clamp(cell.z-grid.z-.5,0.,63.)+grid.z;
    vec2 a=textureLod(atlas,cellUV(xy,floor(z)),0.).rg;
    vec2 b=textureLod(atlas,cellUV(xy,floor(z)+1.),0.).rg;
    samplePair=mix(a,b,fract(z));
    return true;
  }
  uniform vec3 gridFocus;
  vec2 sampleDeck(vec3 p,vec3 light){
    vec3 local=p-vec3(cloudMove.xy,deck.x);
    if(local.z<=0.||local.z>=deck.y)return vec2(0.);
    // Atlas origins advance in four-cell steps. Hand off in a continuous
    // camera-relative overlap, before either atlas can wrap or lose cells.
    vec3 relative=abs(p-gridFocus);
    float span=max(relative.x,relative.y);
    float fine=1.-smoothstep(.76,1.,max(span/1856.,relative.z/864.));
    float wide=1.-smoothstep(4608.,5568.,span);
    vec2 a=vec2(0.),b=vec2(0.);
    if(fine>0.&&cachedLayer(nearField,nearGrid,local,32.,a)){
      if(fine>=1.)return a;
    }else fine=0.;
    if(wide>0.&&cachedLayer(wideField,wideGrid,local,96.,b)){
      if(wide>=1.)return mix(b,a,fine);
    }else wide=0.;
    float rho=cloudDensity(p,false);
    return mix(vec2(rho,rho<.0001?0.:lightColumn(p,light)),b,wide);
  }
  float phaseHG(float mu,float g){
    return (1.-g*g)*pow(max(.000001,1.+g*g-2.*g*mu),-1.5);
  }
  vec4 cloudPath(vec3 rayDir,float limit,vec3 origin){
    vec3 world=vec3(1.,-1.,1.);
    vec3 eye=origin*.01*world,d=rayDir*world,light=sun*world;
    float b=(6360000.+eye.z)*d.z;
    float base=(deck.x-eye.z)*(12720000.+deck.x+eye.z);
    float top=(deck.x+deck.y-eye.z)*(12720000.+deck.x+deck.y+eye.z);
    float lo=b*b+base,hi=b*b+top;
    if(hi<=0.)return vec4(0.,0.,0.,1.);
    // A 6,360 km radius in single precision can move both ends of a
    // short ray by half a metre per frame. Rationalize the short root.
    float upper=sqrt(hi),lower=sqrt(max(0.,lo));
    float start=b<0.?max(3.,-top/(upper-b)):3.;
    float end=min(50000.,b<0.?upper-b:top/(upper+b));
    if(eye.z<deck.x){
      if(b<0.&&b*b>=eye.z*(12720000.+eye.z))return vec4(0.,0.,0.,1.);
      start=max(start,b<0.?lower-b:base/(lower+b));
    }else if(lo>0.&&b<0.)end=min(end,-base/(lower-b));
    float cap=min(end,limit*.01);
    if(start>=cap)return vec4(0.,0.,0.,1.);
    float trans=1.,extinction=.00165*deck.w*cloudOptics.x;
    vec3 colour=vec3(0.);
    float mu=clamp(dot(d,light),-1.,1.);
    float phase=mix(phaseHG(mu,.58),phaseHG(mu,-.25),.24);
    vec3 weights=vec3(phase,.5*mix(1.,phase,.5),.125*mix(1.,phase,.125));
    vec3 solar=vec3(1.14,1.06,.96);
    vec3 sky=mix(vec3(.53,.66,.83),vec3(.84,.84,.87),storm);
    float stepSize=(cap-start)/56.,quadratic=(end-start)/56.;
    float bias=0.,moment=0.;
    // Anchor dense, near-eye strata to the tracing range. A depth-clipped
    // ray must see the same local medium as an adjacent sky ray.
    if(start<stepSize&&eye.z>deck.x&&eye.z<deck.x+deck.y){
      float sigma=extinction*sampleDeck(eye,light).x;
      bias=smoothstep(.035,.35,sigma*(stepSize-start));
      float dense=smoothstep(.12,.35,sigma*min(100.,stepSize-start));
      quadratic=mix(quadratic,max(quadratic,min(50000./56.,10.08/max(sigma,1.e-6))),dense);
    }
    float a=start;
    for(int i=1;i<=56;i++){
      float f=float(i)/56.;
      if(a>=cap)break;
      float dist=min(quadratic*float(i)*f,stepSize*float(i));
      float stop=min(cap,start+mix(stepSize*float(i),dist,bias));
      float t=(a+stop)*.5,ds=stop-a;
      a=stop;
      vec3 p=eye+d*t;
      p.z+=t*t*(1.-d.z*d.z)/12720000.;
      vec2 medium=sampleDeck(p,light);
      float rho=medium.x,optical=medium.y;
      if(rho<.0001)continue;
      float direct=dot(weights,exp(-optical*extinction*vec3(1.,.5,.125)));
      float h=clamp((p.z-deck.x)/deck.y,0.,1.);
      vec3 albedo=tint*mix(cloudBase,cloudTop,h);
      vec3 radiance=albedo*(solar*direct+sky*((.55+.45*h)*cloudOptics.y));
      float alpha=1.-exp(-ds*rho*extinction);
      moment+=trans*alpha*t;
      float haze=1.-exp(-t*mix(.000065,.00041,storm));
      colour+=trans*alpha*mix(radiance,horizon,haze);
      trans*=1.-alpha;
      if(trans<.005)break;
    }
    float opacity=1.-trans;
    // Complete the tiny residual tail after early termination to avoid a
    // distant silhouette showing through optically opaque air.
    if(trans<.01){
      float tail=trans*opacity*(1.-smoothstep(.005,.01,trans));
      colour+=tail*colour;
      trans-=tail*opacity;
    }
    if(flash>0.&&opacity>.0001){
      vec3 p=eye+d*(moment/opacity);
      vec3 q=vec3(p.xy*100.-bolt.xy*world.xy,max(0.,p.z-deck.x)*65.)/max(bolt.z,1.);
      float falloff=max(0.,1.-dot(q,q));
      colour+=(1.-trans)*vec3(.56,.74,1.)*(flash*falloff*falloff);
    }
    return vec4(colour,trans);
  }
`;

export const aerialShader=`
  uniform vec3 sun,horizon,bolt;
  uniform float storm,flash;
  ${fieldShader}
  uniform vec4 heightFog;
  uniform vec2 fogLayer;
  // RGB is inscattered light and alpha is transmission. Integrate the two
  // height layers over the finite eye-to-surface segment, in metres.
  vec4 aerialPath(vec3 origin,vec3 offsetCm){
    float distanceCm=length(offsetCm);
    float zEnd=origin.z+offsetCm.z;
    vec2 dz=abs(offsetCm.z)*.01*heightFog.zw;
    vec2 mean=mix(1.-dz*.5,(1.-exp(-dz))/max(dz,vec2(1.e-6)),step(.002,dz));
    float z=min(origin.z,zEnd)*.01-fogLayer.x;
    vec2 density=heightFog.xy*exp(clamp(-heightFog.zw*z,-50.,50.));
    float column=dot(density,mean)*distanceCm*.01;
    float haze=min(fogLayer.y,1.-exp(-column));
    vec4 path=vec4(horizon*haze,1.-haze);
    if(distanceCm<=300.||max(origin.z,zEnd)<=deck.x*100.)return path;
    vec4 cloud=cloudPath(offsetCm/distanceCm,distanceCm,origin);
    return vec4(cloud.rgb,0.)+cloud.a*path;
  }
`;

// Shared by pooled particles, ribbons, glass, propellers and the lightning
// card. Integrate at the transformed vertices so overdraw does not multiply
// the volume cost. The large lightning card needs the path per fragment.
export function bindAerial(T,material,uniforms,bolt){
  const previous=material.onBeforeCompile;
  const additive=material.blendDst===T.OneFactor;
  const premult=material.blendSrc===T.OneFactor || material.premultipliedAlpha;
  const key=[material.customProgramCacheKey(),'aerial',bolt,additive,premult].join('|');
  material.customProgramCacheKey=()=>key;
  material.onBeforeCompile=function(shader,renderer){
    previous.call(this,shader,renderer);
    Object.assign(shader.uniforms,uniforms);
    const varying=bolt?'varying vec3 vStrike;':'varying vec4 vMedia;';
    shader.vertexShader=varying+'\n'+(bolt?'':aerialShader)+shader.vertexShader.replace(/}\s*$/,`
      vec3 offsetCm=vec3(gl_Position.x/projectionMatrix[0][0],
                         gl_Position.y/projectionMatrix[1][1],-gl_Position.w)*mat3(viewMatrix);
      ${bolt?'vStrike=offsetCm;':'vMedia=aerialPath(cameraPosition,offsetCm);'}
    }`);
    const scatter=additive?'':premult?'+vMedia.rgb*gl_FragColor.a':'+vMedia.rgb';
    const end='#include <colorspace_fragment>';
    const prefix=bolt?aerialShader+'uniform float dischargeScale;':'';
    shader.fragmentShader=varying+'\n'+prefix+shader.fragmentShader.replace(end,`
      ${bolt?'vec4 vMedia=aerialPath(cameraPosition,vStrike*dischargeScale);':''}
      gl_FragColor.rgb=gl_FragColor.rgb*vMedia.a${scatter};
      ${end}`);
  };
}
