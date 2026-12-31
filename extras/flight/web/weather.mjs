// The sky and water share a world-space horizon. Render behind the opaque pass.
import * as T from './vendor/three.module.min.js';

import {fieldShader} from './clouds.mjs';

// Atmosphere.h::transmission. Wavelength-dependent transmission along
// the sun ray is constant across the view, including at altitude.
function beamAt(height,slope,output) {
  const h=Math.max(.005,Math.min(60,height)),b=(6360+h)*slope;
  const step=(Math.sqrt(b*b+(60-h)*(12780+h))-b)/15;
  let ray=0,mie=0,ozone=0;
  for(let i=0;i<15;i++){
    const t=i*step,delta=t*(t+2*b);
    const z=h+delta/(Math.sqrt((6360+h)**2+delta)+6360+h);
    ray+=Math.exp(-z*.125);
    mie+=Math.exp(-z/1.2);
    ozone+=Math.max(0,1-Math.abs(z-25)/15);
  }
  const pass=(r,o)=>Math.exp(-step*(r*ray+.00444*mie+o*ozone));
  return output.setRGB(pass(.005802,.000650),pass(.013558,.001881),pass(.033100,.000085));
}

export function weather(scene,discharge,conditions) {
  const {sun:source,sky:skyLight,transfer}=conditions;
  const light = new T.DirectionalLight('#'+source['light.color'], 2);
  if(source['light.useTemperature']){
    const kelvin=source['light.temperature']/100;
    const sat=v=>T.MathUtils.clamp(v/255,0,1);
    light.color.multiply(new T.Color().setRGB(
      kelvin<=66?1:sat(329.699*Math.pow(kelvin-60,-.1332)),
      sat(kelvin<=66?99.4708*Math.log(kelvin)-161.1196:288.122*Math.pow(kelvin-60,-.0755)),
      kelvin>=66?1:kelvin<=19?0:sat(138.518*Math.log(kelvin-10)-305.045),T.SRGBColorSpace));
  }
  const ambient = new T.HemisphereLight('#'+skyLight['light.color'],'#'+skyLight['sky.lower'],2);
  const base=ambient.color.clone();
  ambient.position.set(0, 0, 1);
  scene.add(ambient, light, light.target);
  light.castShadow = true;
  light.shadow.mapSize.set(2048,2048);
  Object.assign(light.shadow.camera, {left:-1400,right:1400,top:1400,bottom:-1400,near:50,far:7200});
  light.shadow.camera.updateProjectionMatrix();
  light.shadow.normalBias = .45;
  light.shadow.bias = -.00015;
  const a=source.rotation[1]*Math.PI/180,b=source.rotation[2]*Math.PI/180;
  const sun = new T.Vector3(-Math.cos(a)*Math.cos(b),Math.cos(a)*Math.sin(b),Math.sin(a));
  const radius=source['light.angle']*Math.PI/360;
  const chord=2*Math.sin(radius*.5),solid=Math.PI*chord*chord;
  scene.fog = new T.FogExp2(0xe0ebf2, 0);
  const bits = new Uint8Array(256*256);
  let seed = 88;
  for (let i=0; i<bits.length; i++) {
    seed = (Math.imul(1664525,seed)+1013904223) >>> 0;
    bits[i] = seed >>> 24;
  }
  const noise = new T.DataTexture(bits,256,256,T.RedFormat);
  noise.magFilter=T.LinearFilter;
  noise.minFilter=T.LinearMipmapLinearFilter;
  noise.generateMipmaps=true;
  noise.wrapS = noise.wrapT = T.RepeatWrapping;
  noise.needsUpdate = true;
  const uniforms = {
    disc:{value:new T.Color()},angularDiameter:{value:chord},
    gridFocus:{value:new T.Vector3()},dischargeScale:{value:1},
    cloudBase:{value:new T.Vector3().fromArray(transfer.BaseAlbedo)},
    cloudTop:{value:new T.Vector3().fromArray(transfer.TopAlbedo)},
    cloudOptics:{value:new T.Vector2(transfer.Extinction,transfer.SkyOcclusion)},
    deck:{value:new T.Vector4()},cloudMove:{value:new T.Vector3()},
    layoutScale:{value:new T.Vector3()},tint:{value:new T.Vector3()},bolt:{value:new T.Vector3()},
    noiseTex:{value:noise}, sun:{value:sun}, horizon:{value:scene.fog.color},
    time:{value:0}, storm:{value:0}, flash:{value:0}
  };
  const sky = new T.Mesh(new T.PlaneGeometry(2,2),new T.ShaderMaterial({
    uniforms, depthWrite:false,
    vertexShader:`
      varying vec3 ray;
      void main(){
        vec2 p=position.xy;
        ray=vec3((p.x+projectionMatrix[2][0])/projectionMatrix[0][0],p.y/projectionMatrix[1][1],-1.)*mat3(viewMatrix);
        gl_Position=vec4(p,1.,1.);
      }`,
    fragmentShader:`
      uniform sampler2D noiseTex;
      uniform float time, storm, flash;
      uniform vec3 sun,horizon,bolt;
      uniform vec3 disc;
      uniform float angularDiameter;
      varying vec3 ray;
      float fbm(vec2 p,vec2 dx,vec2 dy){
        mat2 turn=mat2(1.62,-1.23,1.23,1.62);
        float a=.515, value=0.;
        for(int i=0;i<6;i++){
          value+=a*textureGrad(noiseTex,(p+.5)/256.,dx/256.,dy/256.).r;
          p=turn*p+13.47;dx=turn*dx;dy=turn*dy;a*=.5;
        }
        return value;
      }
      ${fieldShader}
      void main(){
        vec3 d=normalize(ray);
        float warmth=max(dot(d,sun),0.);
        vec3 col=mix(horizon, mix(vec3(.039,.18,.47),vec3(.062,.1,.16),storm),
                     smoothstep(.0,1.,sqrt(max(d.z,0.))));
        col+=vec3(1.,.88,.64)*(.32*pow(warmth,8.)+.65*pow(warmth,120.)+4.*pow(warmth,1600.))*(1.-storm);
        float cap=5000000.;
        // Project a pixel footprint onto the water before sky/water
        // divergence. At grazing angles one pixel can span many waves.
        float t=max(0.,(-1450.-cameraPosition.z)/min(-.000001,d.z));
        vec2 p=(cameraPosition.xy+d.xy*min(800000.,t))*.003*vec2(.55,1.);
        vec2 dx=dFdx(p),dy=dFdy(p);
        if (d.z<0.) {
          cap=t;
          float swell=fbm(p+vec2(.55,-.15)*time,dx,dy);
          vec3 water=mix(vec3(.008,.07,.115),vec3(.034,.238,.247),swell);
          water=mix(water,vec3(.024,.058,.087),storm*.76);
          float fres=pow(1.-abs(d.z),4.);
          float glitter=pow(max(0.,dot(d.xy,sun.xy)*1.16),18.)*smoothstep(.51,.73,swell);
          water+=vec3(.89,.82,.63)*glitter*(1.-storm);
          col=mix(water,col,clamp(fres+.55*smoothstep(120000.,790000.,t),0.,1.));
        }
        col*=mix(vec3(1.09,1.24,1.4),vec3(1.16,1.09,1.075),storm);
        col+=flash*vec3(.012,.018,.027);
        // Use angular distance instead of 1-dot for a sub-degree disc.
        // Evaluate derivatives before the nonuniform ray march.
        float angle=length(d-sun);
        float halfPixel=max(.000001,.5*fwidth(angle));
        float coverage=1.-smoothstep(-halfPixel,halfPixel,angle-angularDiameter);
        vec4 path=cloudPath(d,cap,cameraPosition);
        col=path.rgb+path.a*col;
        col+=disc*(coverage*path.a*smoothstep(.005,1.,path.a));
        // Each of the four MSAA sky samples contributes two alpha units.
        gl_FragColor=vec4(min(col,vec3(65504.)),9.);
        #include <colorspace_fragment>
      }`
  }));
  sky.frustumCulled=false;
  sky.renderOrder=900;
  scene.add(sky);
  // Capture the authored sky, cloud volume, sun and water in linear HDR at
  // the aircraft. Three's PMREM filters the cube for each roughness level.
  const surroundings=new T.Scene();
  // The directional light already supplies the direct beam. Keep the
  // sky lobe in the irradiance probe without counting the disc twice.
  const diffuseSky=sky.clone();
  diffuseSky.material=sky.material.clone();
  diffuseSky.material.uniforms={...uniforms,disc:{value:new T.Color(0)}};
  surroundings.add(diffuseSky);
  const irradiance=new T.WebGLCubeRenderTarget(256,{type:T.HalfFloatType,depthBuffer:false});
  const probe=new T.CubeCamera(1,6500000,irradiance);
  scene.environment=irradiance.texture;
  const clear=new T.Color(0xbac9da),squall=new T.Color(0x506071);
  const centre=new T.Vector3();
  discharge.scale.set(496.8,340.2,1);
  Object.assign(discharge.material,{
    blending:T.CustomBlending,blendSrc:T.SrcAlphaFactor,blendDst:T.OneFactor,
    blendSrcAlpha:T.ZeroFactor,blendDstAlpha:T.OneFactor
  });
  const tick=s=>{
    uniforms.gridFocus.value.fromArray(s.camPos).multiplyScalar(.01);
    const storm=s.storm,{active,flash,distance,center,yaw}=s.lightning;
    discharge.visible=active;
    if(active){
      uniforms.dischargeScale.value=distance/54000.;
      const e=Math.round(flash*64)*.024;
      centre.fromArray(center);
      discharge.position.fromArray(s.pos).lerp(centre,54000/distance);
      discharge.rotation.set(Math.PI/2,0,yaw*Math.PI/180,'ZYX');
      discharge.material.color.setRGB(.61*e,.78*e,e);
      uniforms.bolt.value.set(centre.x,-centre.y,.45*distance);
    }
    const c=s.cloud;
    uniforms.deck.value.set(c.altitude,c.thickness,c.coverage,c.density);
    uniforms.cloudMove.value.fromArray(c.drift);
    uniforms.tint.value.fromArray(c.tint);
    uniforms.layoutScale.value.set(c.offset[0],c.offset[1],Math.max(4100,c.thickness*.6)*c.layoutScale);
    uniforms.flash.value=flash;
    uniforms.time.value=s.simTime;
    uniforms.storm.value=storm;
    light.target.position.fromArray(s.pos);
    light.target.position.y*=-1;
    light.position.copy(light.target.position).addScaledVector(sun,3500);
    light.intensity=(source['light.lux']-10.05*storm+2.32*flash)*(.96-.86*storm);
    beamAt(s.camPos[2]*.00001,sun.z,uniforms.disc.value).multiply(light.color)
      .multiplyScalar(solid>0&&sun.z>0?light.intensity/solid:0);
    ambient.color.setRGB(base.r-.57*storm+.29*flash,base.g*(1.-.44*storm)+.35*flash,base.b*(1.-.13*storm)+.40*flash);
    ambient.intensity=skyLight['sky.intensity']+.66*storm;
    scene.fog.color.copy(clear).lerp(squall,storm);
  };
  tick.uniforms=uniforms;
  tick.capture=renderer=>{
    probe.position.copy(light.target.position);
    probe.update(renderer,surroundings);
  };
  return tick;
}
