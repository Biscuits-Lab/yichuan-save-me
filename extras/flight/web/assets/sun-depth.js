// Static directional shadow cache for CloudAerobatics. Weather changes the
// intensity of the sun but not its direction. Keep the aircraft's moving,
// high-resolution shadow map independent of this airfield projection.
export function bakeSun(T,world,clusters,renderer,sun,runway){
  world.updateWorldMatrix(true,false);
  const extent=runway.clone().applyMatrix4(world.matrixWorld);
  const centre=extent.getCenter(new T.Vector3()),size=extent.getSize(new T.Vector3());
  const span=Math.max(size.x,size.y);
  const width=Math.min(4096,renderer.capabilities.maxTextureSize);
  const height=Math.round(width*3/8);
  const step=Math.max((size.x+.25*span)/width,(size.y+.36*span)/height);
  const sx=sun.x/sun.z,sy=sun.y/sun.z;
  const left=centre.x-width*step*.5,bottom=centre.y-height*step*.5;
  const shadowScene=new T.Scene();
  const depthMaterials=new Map();
  const bounds=new T.Box3();
  let low=Infinity,high=-Infinity;
  for(const {boxes,count,draws} of clusters){
    bounds.min.fromArray(boxes,6*count);
    bounds.max.fromArray(boxes,6*count+3);
    bounds.applyMatrix4(world.matrixWorld);
    const {min,max}=bounds;
    // Include off-camera casters. A high ridge beyond the runway may
    // still project onto the field, even when the pilot faces away.
    if(max.x-Math.min(min.z*sx,max.z*sx)<left ||
       min.x-Math.max(min.z*sx,max.z*sx)>left+width*step ||
       max.y-Math.min(min.z*sy,max.z*sy)<bottom ||
       min.y-Math.max(min.z*sy,max.z*sy)>bottom+height*step)continue;
    low=Math.min(low,min.z);
    high=Math.max(high,max.z);
    for(const draw of draws){
      const m=draw.material;
      if(m.transparent&&!m.alphaTest)continue;
      const key=m.alphaTest?m:null;
      if(!depthMaterials.has(key)){
        const depth=new T.MeshDepthMaterial({side:T.DoubleSide,colorWrite:false});
        if(key){
          depth.map=m.map;depth.alphaMap=m.alphaMap;
          depth.alphaTest=m.alphaTest;depth.opacity=m.opacity;
        }
        depthMaterials.set(key,depth);
      }
      // Borrow pre-cull buffers. Rendering this scene once never changes
      // the drawable count, material or visibility of a game-world batch.
      const proxy=new T.InstancedMesh(draw.geometry,depthMaterials.get(key),0);
      proxy.instanceMatrix=draw.instanceMatrix;
      proxy.count=count;
      proxy.matrixAutoUpdate=proxy.frustumCulled=false;
      proxy.matrix.multiplyMatrices(world.matrixWorld,draw.matrix);
      shadowScene.add(proxy);
    }
  }
  if(!shadowScene.children.length)return;
  const range=high-low;
  // Oblique orthographic projection: the intersection of a ray and z=0
  // determines XY. This keeps the long runway aligned with the texture.
  const projection=new T.Matrix4().set(
    1/(width*step),0,-sx/(width*step),-left/(width*step),
    0,1/(height*step),-sy/(height*step),-bottom/(height*step),
    0,0,-1/range,high/range,
    0,0,0,1);
  const camera=new T.OrthographicCamera();
  camera.projectionMatrix.set(2,0,0,-1,0,2,0,-1,0,0,2,-1,0,0,0,1).multiply(projection);
  camera.projectionMatrixInverse.copy(camera.projectionMatrix).invert();
  const depth=new T.DepthTexture(width,height,T.UnsignedIntType);
  depth.compareFunction=T.LessEqualCompare;
  depth.minFilter=depth.magFilter=T.LinearFilter;
  const target=new T.WebGLRenderTarget(width,height,{
    format:T.RedFormat,depthTexture:depth,generateMipmaps:false
  });
  const previous=renderer.getRenderTarget();
  try{
    renderer.setRenderTarget(target);
    renderer.render(shadowScene,camera);
  }finally{
    renderer.setRenderTarget(previous);
    for(const m of depthMaterials.values())m.dispose();
  }
  const uniforms={
    fieldDepth:{value:depth}, fieldProjection:{value:projection},
    fieldSlope:{value:new T.Vector3(1/range,step*sun.z/range,step/range)}
  };
  const light='getDirectionalLightInfo( directionalLight, directLight );';
  const lighting=T.ShaderChunk.lights_fragment_begin.replace(light,light+`
    #ifdef USE_SHADOWMAP
      if(receiveShadow && all(greaterThan(vField.xyz,vec3(0.))) && all(lessThan(vField.xyz,vec3(1.)))){
        vec3 groundNormal=inverseTransformDirection(geometryNormal,viewMatrix);
        float slope=length(groundNormal.xy)/max(.1,dot(geometryNormal,directLight.direction));
        float bias=fieldSlope.x+min(3.*fieldSlope.z,fieldSlope.y*slope);
        directLight.color*=texture(fieldDepth,vec3(vField.xy,vField.z-bias));
      }
    #endif
  `);
  const seen=new Set();
  world.parent.traverse(obj=>{
    const m=obj.material;
    if(!obj.receiveShadow||!m?.isMeshStandardMaterial||seen.has(m))return;
    seen.add(m);
    const before=m.onBeforeCompile,key=m.customProgramCacheKey()+'|field-sun';
    m.customProgramCacheKey=()=>key;
    m.onBeforeCompile=function(shader,renderer){
      before.call(this,shader,renderer);
      Object.assign(shader.uniforms,uniforms);
      shader.vertexShader='uniform mat4 fieldProjection;\nvarying vec3 vField;\n'+shader.vertexShader.replace(
        '#include <worldpos_vertex>',`
        #include <worldpos_vertex>
        #ifdef USE_SHADOWMAP
          vField=(fieldProjection*worldPosition).xyz;
        #endif
      `);
      shader.fragmentShader='uniform highp sampler2DShadow fieldDepth;\nuniform vec3 fieldSlope;\nvarying vec3 vField;\n'+
        shader.fragmentShader.replace('#include <lights_fragment_begin>',lighting);
    };
  });
}
