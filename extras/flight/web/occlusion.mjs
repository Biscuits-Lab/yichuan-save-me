// Screen-space contact occlusion in view centimetres. Use the nearer depth
// derivative on each axis, so an edge never supplies the surface normal.
export const occlusionShader=`
  uniform vec2 screenScale,planes;
  float depthCm(float z){return exp2(z*planes.y)-1.;}
  vec3 positionAt(vec2 uv,float z){
    return vec3((uv*2.-1.)*screenScale,-1.)*(depthCm(z));
  }
  vec3 neighbour(vec2 uv){
    return positionAt(uv,textureLod(depthMap,uv,0.).x);
  }
  vec3 slope(vec2 offset,vec3 point){
    vec3 lo=point-neighbour(tc-offset),hi=neighbour(tc+offset)-point;
    return abs(lo.z)<abs(hi.z)?lo:hi;
  }
  uniform float aoAmount;
  uniform vec3 lightInView;
  // Raster.hlsl::contactVisibility. A depth discontinuity cannot count as
  // a thick occluder without first crossing the visible receiver.
  float contact(vec3 p,float focal){
    if(dot(p,p)>=36000000.)return 1.;
    float footprint=clamp(-p.z/focal,.05,2.);
    float prev=0.,coverage=0.;
    for(int j=1;j<=12;j++){
      float t=2.4*float(j);
      vec3 samplePos=p+lightInView*t;
      if(samplePos.z>=0.)break;
      vec2 uv=.5-.5*samplePos.xy/(samplePos.z*screenScale);
      if(any(lessThanEqual(uv,vec2(0.)))||any(greaterThanEqual(uv,vec2(1.))))break;
      float z=textureLod(depthMap,uv,0.).x;
      if(z>=1.){prev=0.;continue;}
      float gap=-samplePos.z-depthCm(z);
      float continuous=smoothstep(0.,footprint,-prev)*(1.-smoothstep(2.4,4.8,gap-prev));
      float thin=1.-smoothstep(1.,3.,gap/footprint);
      float hit=smoothstep(.5,1.5,gap/footprint)*max(thin,continuous);
      coverage=max(coverage,hit*(1.-t/31.));
      prev=gap;
    }
    return 1.-.35*coverage;
  }
  // Four view-aligned slices, five stratified taps per side. Integrate
  // the visible horizon arcs against the receiver's cosine lobe.
  float visibility(float z,vec2 size,float ambient){
    vec3 p=positionAt(tc,z);
    float depth=-p.z,focal=.5*size.x/screenScale.x;
    float direct=ambient<.999?contact(p,focal):1.;
    if(aoAmount<=0.||ambient<=0.)return direct;
    // At this distance the nearest 1.5 px tap is beyond the depth fade.
    if(1.5*depth>125.*focal)return mix(direct,1.,ambient);
    vec2 tx=1./size;
    vec3 n=normalize(cross(slope(vec2(tx.x,0.),p),slope(vec2(0.,tx.y),p)));
    vec3 v=normalize(-p);
    vec2 dir=vec2(.98078528,-.19509032);
    float radius=clamp(min(.025*size.x,90.*focal/depth),4.,96.);
    float nv=max(.001,dot(n,v)),total=0.,openSky=0.;
    ivec2 pixel=ivec2(gl_FragCoord.xy);
    for(int i=0;i<4;i++){
      vec3 plane=vec3(dir,0.);
      vec3 axis=normalize(plane-v*dot(plane,v));
      float ns=dot(n,axis);
      float sn=ns*inversesqrt(nv*nv+ns*ns);
      vec2 limit=vec2(-sn,sn),h=limit;
      openSky+=nv+ns*asin(clamp(sn,-1.,1.));
      for(int j=0;j<5;j++){
        float f=(float(j)+(float(i)+.5)*.25)*.2;
        float r=f*f;
        ivec2 offset=ivec2(round(dir*(1.5+radius*r)));
        for(int k=0;k<2;k++){
          ivec2 at=pixel+(k==0?offset:-offset);
          if(any(lessThan(at,ivec2(0)))||any(greaterThanEqual(at,ivec2(size))))continue;
          float d=texelFetch(depthMap,at,0).x;
          if(d>=1.)continue;
          vec3 delta=positionAt((vec2(at)+.5)*tx,d)-p-v*(.00025*depth);
          if(dot(delta,n)<=0.)continue;
          float cosine=dot(delta,v)*inversesqrt(max(1.e-6,dot(delta,delta)));
          float fade=min(1.,abs(delta.z)/min(.3*depth,125.));
          float influence=(1.-fade)*(1.-smoothstep(.08,1.,r));
          h[k]=max(h[k],mix(limit[k],cosine,influence));
        }
      }
      h=clamp(h,-1.,1.);
      vec2 s=sqrt(max(vec2(0.),1.-h*h)),arc=acos(h)-h*s;
      total+=.5*(nv*dot(s,s)+ns*(arc.x-arc.y));
      dir=.70710678*(dir+vec2(dir.y,-dir.x));
    }
    float indirect=clamp(1.-aoAmount*(1.-clamp(total/openSky,0.,1.)),0.,1.);
    return mix(direct,indirect,ambient);
  }
`;
