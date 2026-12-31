import * as T from './vendor/three.module.min.js';

// Lens distances are in millimetres in the aperture equation and centimetres
// in the depth buffer. The shutter is centred on the current camera pose.
export const opticsShader=`
  uniform mat4 previousClip;
  uniform vec4 optics;
  uniform vec2 shutter,planes;
  uniform float mounted;
  float axialDepth(float z){return exp2(z*planes.y)-1.;}
  vec3 motionGather(vec3 c,float distanceToEye,vec2 size){
    if(shutter.x<=0.||distanceToEye<mounted)return c;
    vec4 clip=previousClip*vec4((tc*2.-1.)*distanceToEye,-distanceToEye,1.);
    if(clip.w<=0.)return c;
    vec2 velocity=clamp(.5+.5*clip.xy/clip.w-tc,-.15,.15)*shutter.x;
    float width=length(velocity*size);
    if(width<=.5)return c;
    velocity*=min(1.,.01*shutter.y*size.x/width);
    float total=1.;
    for(int i=-4;i<=4;i++){
      if(i==0)continue;
      vec2 at=tc+velocity*(float(i)*.125);
      float other=axialDepth(textureLod(depthMap,at,0.).r);
      float weight=1.-smoothstep(.01,.08,abs(other-distanceToEye)/distanceToEye);
      c+=weight*textureLod(frame,at,0.).rgb;
      total+=weight;
    }
    return c/total;
  }
  float signedRadius(float d){
    return clamp(optics.x*(optics.y-d)/d,-optics.w,optics.w);
  }
  vec3 focusGather(vec3 c,float d0,vec2 size){
    float coc=signedRadius(d0);
    float radius=abs(coc);
    if(radius<=.005)return c;
    int taps=radius<1.?8:32;
    float sector=6.2831853/optics.z;
    float total=1.;
    for(int i=0;i<taps;i++){
      float theta=2.39996323*float(i);
      float shape=cos(.5*sector)/cos(mod(theta,sector)-.5*sector);
      float r=radius*sqrt((float(i)+.5)/float(taps));
      vec2 uv=tc+vec2(cos(theta),sin(theta))*shape*r/size;
      float d=axialDepth(textureLod(depthMap,uv,0.).r);
      float weight=smoothstep(.94,1.,d/d0);
      if(coc<0.)weight*=smoothstep(r-.75,r+.25,-signedRadius(d));
      c+=weight*textureLod(frame,uv,0.).rgb;
      total+=weight;
    }
    return c/total;
  }`;

export function createOptics(camera,post){
  const history=new T.Matrix4(),delta=new T.Matrix4();
  const parameters=new T.Vector4(),shutter=new T.Vector2();
  const mounted={value:0};
  const planes=new T.Vector2(camera.near,Math.log2(1+camera.far));
  let last=-1,view=null,lost=null,aspect=0;
  return {
    uniforms:{previousClip:{value:delta},optics:{value:parameters},shutter:{value:shutter},planes:{value:planes},mounted},
    update(s,current,width){
      const lens=post['post.sensorWidth'],focus=post['post.focus'];
      const f=.5*lens*camera.projectionMatrix.elements[0];
      const power=.5*width*f*f*post['post.dof']/(lens*post['post.aperture']*Math.max(1,10*focus-f));
      parameters.set(power,focus,post['post.blades'],.025*width);
      const stable=last>=0&&s.time>last&&s.time-last<.1&&view===s.thirdPerson&&
                   lost===s.crashed&&aspect===camera.aspect;
      shutter.set(stable?post['post.motion']:0,post['post.motionMax']);
      // Keep the mounted cockpit and subject of the tracking camera sharp.
      // The WebGL camera pass only has reprojection for the static world.
      mounted.value=s.crashed?0:Math.hypot(s.camPos[0]-s.pos[0],s.camPos[1]-s.pos[1],s.camPos[2]-s.pos[2])+500;
      // Reproject a camera-space vector directly. Converting a far depth
      // to conventional clip Z first would throw its precision away.
      delta.multiplyMatrices(history,camera.matrixWorld);
      const p=camera.projectionMatrix.elements,d=delta.elements;
      for(let j=0;j<4;j++){d[j]/=p[0];d[j+4]/=p[5];}
      history.copy(current);
      last=s.time;view=s.thirdPerson;lost=s.crashed;aspect=camera.aspect;
    }
  };
}
