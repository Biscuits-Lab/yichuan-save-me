import * as T from './vendor/three.module.min.js';
import {createSquall} from './squall.mjs';
import {aerialShader} from './clouds.mjs';
import {createVolume} from './volume.mjs';
import {createOptics,opticsShader} from './optics.mjs';
import {occlusionShader} from './occlusion.mjs';
import {createMeter} from './exposure.mjs';
import {createBloom} from './bloom.mjs';
import {createFlare,flareShader} from './flare.mjs';

// Keep the scene linear through the particle and reflection passes. The HUD
// is composited by the browser after the lens, just like NativeHud on Windows.
export function createLens(renderer,scene,camera,assets,spec,weather){
  if(!renderer.extensions.has('EXT_color_buffer_float'))throw Error('WebGL 2 缺少浮点渲染目标');
  const screen=new T.Scene(), lens=new T.OrthographicCamera(-1,1,1,-1,0,1);
  const colour=new T.WebGLRenderTarget(innerWidth,innerHeight,{
    type:T.HalfFloatType,depthTexture:new T.DepthTexture(innerWidth,innerHeight,T.UnsignedIntType),
    minFilter:T.LinearMipmapLinearFilter,generateMipmaps:true,samples:4
  });
  const auxiliary=new T.WebGLRenderTarget(innerWidth,innerHeight,{
    format:T.RedFormat,depthTexture:new T.DepthTexture(innerWidth,innerHeight,T.UnsignedIntType)
  });
  assets.sceneDepth=auxiliary.depthTexture;
  // Resolve the participating media before optics. Unfogged terrain should
  // never enter the sharpening, exposure or bloom filters.
  const composite=new T.WebGLRenderTarget(innerWidth,innerHeight,{
    type:T.HalfFloatType,depthBuffer:false
  });
  assets.opaqueFrame=composite.texture;
  const precipitation=createSquall(renderer,camera,colour,spec);
  const clouds=createVolume(renderer,weather.uniforms);
  const {height_fog,front_fog,storm_fog}=spec.conditions;
  const post=spec.post;
  const optics=createOptics(camera,post);
  const meter=new T.WebGLRenderTarget(1,1,{type:T.HalfFloatType,depthBuffer:false});
  assets.exposureMeter=meter.texture;
  assets.exposureGain=2**post['post.exposure'];
  const values={
    ...weather.uniforms,
    ...optics.uniforms,
    frame:{value:colour.texture},depthMap:{value:colour.depthTexture},
    heightFog:{value:new T.Vector4()},fogLayer:{value:new T.Vector2()},
    wetMin:{value:assets.wetBounds.min},wetMax:{value:assets.wetBounds.max},
    screenScale:{value:new T.Vector2()},
    lightInView:{value:new T.Vector3()},aoAmount:{value:post['post.ao']??1},

    view:{value:new T.Matrix4()},worldFromEye:{value:camera.matrixWorld},
    eye:{value:camera.position},wet:{value:0},vignette:{value:post['post.vignette']},
    glow:{value:post['post.bloom']},gain:{value:assets.exposureGain},
    sharp:{value:post['post.sharp']},flare:{value:post['post.flare']},rain:{value:0}
  };
  assets.aerial={...weather.uniforms,heightFog:values.heightFog,fogLayer:values.fogLayer};
  const shader=new T.ShaderMaterial({
    uniforms:values,depthWrite:false,depthTest:false,
    vertexShader:`
      varying vec2 tc;
      void main(){tc=uv;gl_Position=vec4(position.xy,0.,1.);}`,
    fragmentShader:`
      varying vec2 tc;
      uniform highp sampler2D frame,depthMap;

      uniform mat4 view,worldFromEye;
      ${occlusionShader}
      vec3 offsetAt(vec2 at,float z){return mat3(worldFromEye)*positionAt(at,z);}
      uniform vec3 eye,wetMin,wetMax;
      ${aerialShader}
      vec3 mist(vec3 c,float depth){
        vec4 path=aerialPath(eye,offsetAt(tc,depth));
        return path.rgb+path.a*c;
      }
      uniform float wet;
      // Near-field specular occlusion. The weather probe supplies the
      // distant sky. Rays hitting a nearer part of the airframe pick up
      // that surface instead, e.g. the propeller reflected on the cowling.
      vec3 reflectNear(vec3 c,float z,vec2 size){
        vec3 p=positionAt(tc,z);
        vec3 n=normalize(cross(slope(vec2(1./size.x,0.),p),slope(vec2(0.,1./size.y),p)));
        vec3 ray=reflect(normalize(p),n);
        float span=max(.28,-p.z*3.*screenScale.x/size.x);
        vec3 start=p+n*span;
        float last=0.,march=span;
        for(int i=0;i<28;i++){
          vec3 hit=start+ray*march;
          if(hit.z>=-planes.x||march>1400.)break;
          vec2 uv=.5-.5*hit.xy/(hit.z*screenScale);
          if(any(lessThanEqual(uv,vec2(0.)))||any(greaterThanEqual(uv,vec2(1.))))break;
          float gap=neighbour(uv).z-hit.z;
          if(gap>0.&&i>1){
            for(int j=0;j<6;j++){
              float mid=(last+march)*.5;
              hit=start+mid*ray;
              vec2 q=.5-.5*hit.xy/(hit.z*screenScale);
              float d=neighbour(q).z-hit.z;
              if(d>0.){march=mid;gap=d;uv=q;}else last=mid;
            }
            float exact=1.-smoothstep(span,4.*span+.012*march,gap);
            float edge=smoothstep(0.,.03,min(min(uv.x,1.-uv.x),min(uv.y,1.-uv.y)));
            float weight=exact*edge*smoothstep(1.,6.,march/span);
            return mix(c,textureLod(frame,uv,0.).rgb,weight);
          }
          last=march;
          march=march*1.29+span;
        }
        return c;
      }
      vec3 reflectStrip(vec3 c,float z){
        vec3 p=eye+offsetAt(tc,z);
        vec2 ground=p.xy*vec2(1.,-1.);
        if(abs(p.z-wetMax.z)>max(2.,.0003*distance(eye,p)) ||
           any(lessThan(ground,wetMin.xy))||any(greaterThan(ground,wetMax.xy)))return c;
        vec3 d=normalize(p-eye);
        if(d.z>=-.025)return c;
        d.z*=-1.;
        vec4 v=view*vec4(p,1.),r=view*vec4(d,0.);
        float march=35.,last=0.;
        for(int i=0;i<23;i++){
          vec4 hit=v+march*r;
          vec3 q=vec3(.5+.5*hit.xy/hit.w,log2(1.+hit.w)/planes.y);
          if(any(lessThan(q.xy,vec2(0)))||any(greaterThan(q.xy,vec2(1))))break;
          float surface=textureLod(depthMap,q.xy,0.).x;
          if(surface<q.z-.0000003 && i>1){
            vec2 uv=q.xy;
            for(int j=0;j<4;j++){
              float mid=(last+march)*.5;
              vec4 at=v+mid*r;
              vec3 ray=vec3(.5+.5*at.xy/at.w,log2(1.+at.w)/planes.y);
              if(textureLod(depthMap,ray.xy,0.).x<ray.z){march=mid;uv=ray.xy;}else last=mid;
            }
            // Reject foreground silhouettes crossed by a ray travelling behind them.
            vec3 pos=eye+offsetAt(uv,textureLod(depthMap,uv,0.).x);
            float gap=distance(pos,p+d*march);
            float thickness=12.+.025*march;
            float alignment=1.-smoothstep(thickness,thickness*2.,gap);
            float edge=smoothstep(.0,.075,min(min(uv.x,1.-uv.x),min(uv.y,1.-uv.y)));
            // The water film spreads the reflection at oblique views. Use a
            // world-space footprint to avoid a rectilinear mirror on asphalt.
            vec2 tile=floor(ground*.34);
            vec3 wave=fract(tile.xyx*vec3(.1031,.1030,.0973));
            wave+=dot(wave,wave.yzx+33.33);
            vec2 slope=fract((wave.xx+wave.yz)*wave.zy)-.5;
            uv+=slope*vec2(.002,.009);
            return mix(c,textureLod(frame,uv,1.45).rgb,alignment*edge*wet*.39*pow(1.-d.z,3.));
          }
          last=march;
          march*=1.38;
        }
        return c;
      }
      void main(){
        vec2 size=vec2(textureSize(frame,0));
        vec4 hdr=textureLod(frame,tc,0.);
        float z=textureLod(depthMap,tc,0.).x;
        vec3 c=hdr.rgb;
        // Colour resolves all MSAA samples, depth only one. Sky carries an
        // excess of eight in alpha, so recover the fractional sky coverage.
        float sky=round((hdr.a-1.)*.5)*.25;
        if(z<1.&&sky<=0.){
          bool glossy=hdr.a>=1.5;
          if(glossy)c=reflectNear(c,z,size);
          c*=visibility(z,size,clamp((hdr.a-(glossy?1.5:1.))/.375,0.,1.));
          if(!glossy&&wet>.01&&eye.z<20000.)c=reflectStrip(c,z);
        }
        vec3 clear=vec3(0.);
        float coverage=0.,depth=z;
        if(sky>.001&&sky<.999){
          ivec2 at=ivec2(gl_FragCoord.xy);
          float nearest=z,count=0.;
          for(int i=-1;i<=1;i++)for(int j=-1;j<=1;j++){
            ivec2 xy=clamp(at+ivec2(i,j),ivec2(0),ivec2(size)-1);
            vec4 n=texelFetch(frame,xy,0);
            float other=texelFetch(depthMap,xy,0).x;
            if(n.a>=8.999&&other>=1.){clear+=n.rgb;count++;}
            nearest=min(nearest,other);
          }
          if(count>0.&&nearest<1.){
            clear/=count;
            c=max(vec3(0.),(c-sky*clear)/(1.-sky));
            depth=nearest;
            coverage=sky;
          }
        }
        // One call site keeps the full volume march out of duplicated
        // edge branches when WebGL translates the fragment program.
        if(depth<1.)c=mix(mist(c,depth),clear,coverage);
        // Refractive draws need the depth behind their offset in metres.
        float axialMetres=.01*depthCm(z);
        gl_FragColor=vec4(c,min(65504.,axialMetres));
      }`
  });
  const atmosphere=new T.Scene();
  const quad=new T.PlaneGeometry(2,2);
  atmosphere.add(new T.Mesh(quad,shader));
  // The opaque samples have now received their own aerial perspective.
  // Reuse the same 4x MSAA attachment and original per-sample depths to
  // blend the lit windows, spinning blades, ribbons and soft particles.
  // This quad and all translucent draws share one pass and one resolve.
  const backdrop=new T.Mesh(quad,new T.ShaderMaterial({
    depthTest:false,depthWrite:false,
    uniforms:{background:{value:composite.texture}},vertexShader:shader.vertexShader,
    fragmentShader:`
      uniform highp sampler2D background;
      void main(){gl_FragColor=vec4(texelFetch(background,ivec2(gl_FragCoord.xy),0).rgb,1.);}`
  }));
  backdrop.frustumCulled=false;
  backdrop.layers.set(1);
  scene.add(backdrop);
  const bloom=createBloom(renderer,quad,lens,colour,post);
  const ghosts=createFlare(renderer,quad,lens,colour,meter,post);
  const exposed={...values,...ghosts.uniforms,metered:{value:meter.texture},halo:{value:bloom?.texture??null}};
  const finish=new T.ShaderMaterial({
    uniforms:exposed,depthWrite:false,depthTest:false,vertexShader:shader.vertexShader,
    fragmentShader:`
      varying vec2 tc;
      uniform highp sampler2D frame,depthMap;
      uniform float glow,vignette,gain,sharp,flare,rain;
      uniform highp sampler2D halo,metered;
      ${opticsShader}
      ${flareShader}
      vec3 detail(vec3 c,vec2 texel,float centre){
        vec3 average=vec3(0.),lo=c,hi=c;
        float sum=0.;
        const vec2 taps[4]=vec2[](vec2(0,1),vec2(0,-1),vec2(1,0),vec2(-1,0));
        for(int i=0;i<4;i++){
          vec2 uv=tc+taps[i]*texel;
          float other=axialDepth(textureLod(depthMap,uv,0.).x);
          float weight=1.-smoothstep(.012,.08,abs(other-centre)/centre);
          vec3 rgb=textureLod(frame,uv,0.).rgb;
          average+=weight*rgb;
          sum+=weight;
          vec3 v=mix(c,rgb,weight);
          lo=min(lo,v);hi=max(hi,v);
        }
        // Local extrema bound the high pass. A monotone edge cannot develop
        // a dark or luminous halo even if its two depths are nearly equal.
        vec3 high=(c*sum-average)*(.25*sharp);
        return clamp(c+clamp(high,-.04,.04),lo,hi);
      }
      void main(){
        vec2 size=vec2(textureSize(frame,0));
        float z=textureLod(depthMap,tc,0.).x;
        float distanceToEye=axialDepth(z);
        vec3 c=textureLod(frame,tc,0.).rgb;
        c=motionGather(c,distanceToEye,size);
        c=focusGather(c,distanceToEye,size);
        c=detail(c,1./size,distanceToEye);
        if(glow>0.)c+=glow*textureLod(halo,tc,0.).rgb;
        vec2 r=tc-.5;
        if(glow*flare>0.)c+=glow*flare*ghostFlare(r,size);
        vec2 radial=r*size*vignette;
        float v=1./(1.+8.*dot(radial,radial)/dot(size,size));
        float exposure=texelFetch(metered,ivec2(0),0).g;
        c=max(vec3(0.),c*v*v*exposure);
        // Foundry resolves Auto + daylightFilm to Filmic. Transform luma
        // around 18% grey and preserve the hue of intense emissions.
        c=min(c,vec3(1.e10));
        float y=dot(c,vec3(.2126,.7152,.0722));
        float stop=log2(max(y,1.e-12)/.18)*(.30102999566*.88);
        float span=stop<0.?.18:.86;
        float k=stop<0.?-.8*.55:.5*(1.-.26);
        float t=abs(stop)/span;
        float mapped=clamp(.18+sign(stop)*span*(1.-exp(-t*(1.+k*t/(1.+t)))),0.,1.);
        vec3 chroma=(c/max(1.e-10,y)-1.)*mapped;
        float high=max(chroma.x,max(chroma.y,chroma.z));
        float room=1.-mapped,start=.78*room;
        if(high>start){
          float tail=max(1.e-7,room-start);
          chroma*=(start+tail*(high-start)/(high-start+tail))/max(high,1.e-7);
        }
        c=clamp(mapped+chroma,0.,1.);
        gl_FragColor=vec4(c,1.);
        #include <colorspace_fragment>
      }`
  });
  screen.add(new T.Mesh(quad,finish));
  const metering=createMeter(renderer,quad,lens,colour,meter,post);
  renderer.setRenderTarget(meter);
  renderer.clear();
  renderer.setRenderTarget(null);
  renderer.info.autoReset=false;
  function render(s){
    renderer.info.reset();
    clouds(s);
    weather.capture(renderer);
    if(colour.width!==innerWidth||colour.height!==innerHeight){
      colour.setSize(innerWidth,innerHeight);
      composite.setSize(innerWidth,innerHeight);
      auxiliary.setSize(innerWidth,innerHeight);
    }
    values.rain.value=s.storm;
    const projection=camera.projectionMatrix.elements;
    values.screenScale.value.set(1/projection[0],1/projection[5]);
    const early=s.storm<.44;
    const a=early?height_fog:front_fog,b=early?front_fog:storm_fog;
    const mix=key=>T.MathUtils.lerp(a[key],b[key],early?s.storm/.44:(s.storm-.44)/.56);
    values.heightFog.value.set(.1*mix('fog.density'),.1*mix('fog.secondDensity'),
      .1*Math.LN2*mix('fog.falloff'),.1*Math.LN2*mix('fog.secondFalloff'));
    values.fogLayer.value.set(mix('height'),mix('fog.opacity'));
    values.wet.value=s.water;
    camera.layers.set(0);
    renderer.setRenderTarget(colour);
    // Only wet runway reflections sample lower mips before translucency.
    colour.texture.generateMipmaps=s.water>.01&&camera.position.z<20000.;
    renderer.render(scene,camera);
    if(s.fx.sprites.length){
      renderer.initRenderTarget(auxiliary);
      renderer.copyTextureToTexture(colour.depthTexture,auxiliary.depthTexture);
    }
    values.view.value.multiplyMatrices(camera.projectionMatrix,camera.matrixWorldInverse);
    values.lightInView.value.copy(values.sun.value).transformDirection(camera.matrixWorldInverse);
    optics.update(s,values.view.value,colour.width);
    renderer.setRenderTarget(composite);
    renderer.render(atmosphere,lens);
    colour.texture.generateMipmaps=true;
    renderer.setRenderTarget(colour);
    const shadows=renderer.shadowMap.autoUpdate;
    renderer.shadowMap.autoUpdate=false;
    renderer.autoClear=false;
    camera.layers.set(1);
    try{renderer.render(scene,camera)}
    finally{
      camera.layers.set(0);
      renderer.autoClear=true;
      renderer.shadowMap.autoUpdate=shadows;
    }
    metering(s);
    bloom?.render();
    if(post['post.flare']>0.&&bloom)ghosts.render();
    renderer.setRenderTarget(null);
    renderer.render(screen,lens);
    precipitation(s);
  }
  render.prepare=async()=>{
    camera.layers.enable(1);
    try{
      // Pre-link the large atmosphere shader without asking the driver
      // for active uniforms until completion. Use each pass's target
      // format to avoid compiling a second colour-space variant.
      const display=renderer.compileAsync(screen,lens);
      renderer.setRenderTarget(colour);
      await Promise.all([display,renderer.compileAsync(atmosphere,lens),renderer.compileAsync(scene,camera)]);
    }
    finally{camera.layers.set(0);renderer.setRenderTarget(null)}
  };
  return render;
}
