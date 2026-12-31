function runningWater(T, player, tuning) {
  const total = Math.ceil(60*tuning.DropDensity)+2*Math.ceil(18*tuning.DropDensity);
  const pins = Math.ceil(24*tuning.DropDensity);
  const geometry = new T.BufferGeometry();
  const mount = player.getObjectByName('rain');
  const rain = mount.children[0].material.clone();
  // NativeGraphics projects procedural sections in local XY metres and
  // shades each triangle with its own face normal. WASM has already moved
  // the positions to the fuselage. Undo the mount only for texture lookup.
  const toPane = mount.matrix.clone().invert();
  rain.flatShading = true;
  rain.customProgramCacheKey = ()=>'runoff';
  rain.onBeforeCompile = shader=>{
    shader.uniforms.toPane={value:toPane};
    shader.vertexShader='uniform mat4 toPane;\n'+shader.vertexShader.replace('#include <uv_vertex>',`
      vec2 pane=.01*(toPane*vec4(position,1.)).xy;
      vMapUv=(mapTransform*vec3(pane,1.)).xy;
      vNormalMapUv=(normalMapTransform*vec3(pane,1.)).xy;
    `);
  };
  const drops = new T.Mesh(geometry, rain);
  drops.renderOrder = 6;
  drops.frustumCulled = false;
  player.getObjectByName('fuselage').add(drops);
  let last=-1;
  return (water,time,enabled)=>{
    drops.visible=water.visible && enabled;
    if(!drops.visible)return;
    if(!geometry.index) {
      if(water.positions.length!==3*(13*pins+25*(total-pins)))throw new Error('Windscreen mesh layout mismatch');
      geometry.setAttribute('position',new T.BufferAttribute(water.positions,3).setUsage(T.DynamicDrawUsage));
      geometry.setIndex(new T.BufferAttribute(water.indices,1));
    }
    if(last!==time)geometry.attributes.position.needsUpdate=true;
    last=time;
  };
}

function brokenGlass(T, player) {
  const base=player.getObjectByName('fracture').children[0].material;
  const coating=new T.MeshBasicMaterial({
    map:base.map, transparent:true, depthWrite:false, side:T.DoubleSide, forceSinglePass:true
  });
  const mesh=new T.Mesh(new T.BufferGeometry(),coating);
  mesh.visible=false;
  mesh.frustumCulled=false;
  mesh.renderOrder=7;
  player.getObjectByName('fuselage').add(mesh);
  // Four curved front impact patches, plus four flat side patches.
  const capacity=4*5*6+4*6;
  const data=new T.InterleavedBuffer(new Float32Array(capacity*6),6).setUsage(T.DynamicDrawUsage);
  mesh.geometry.setAttribute('position',new T.InterleavedBufferAttribute(data,3,0));
  mesh.geometry.setAttribute('uv',new T.InterleavedBufferAttribute(data,2,3));
  let last=-1;
  return function update(fracture,mask,reset){
    if(!fracture || !fracture.count) {mesh.visible=false;last=-1;return}
    if(mask===last && mesh.visible && !reset)return;
    last=mask;
    if(fracture.count>capacity)throw new Error('Invalid windscreen fracture vertex count');
    data.array.set(fracture.data.subarray(0,fracture.count*6));
    data.needsUpdate=true;
    mesh.geometry.setDrawRange(0,fracture.count);
    mesh.visible=true;
  };
}

// Add a dielectric water film over the existing microfacet BRDF. The wet
// coat shares the weather capture with all metals and uses the authored
// surface normal and roughness. Preserve the base paint through the film.
function wetLayer(mat,amount,skin){
  mat.customProgramCacheKey=()=>skin?'wet-skin':'wet-pavement';
  mat.onBeforeCompile=shader=>{
    shader.uniforms.wetFilm=amount;
    shader.fragmentShader='uniform float wetFilm;\n'+shader.fragmentShader.replace(
      '#include <lights_fragment_end>',`
        #include <lights_fragment_end>
        #ifdef USE_ENVMAP
          float nv=clamp(dot(geometryViewDir,geometryNormal),0.,1.);
          float film=wetFilm*(1.-smoothstep(${skin?'.46,.85':'.26,.52'},roughnessFactor));
          float f=0.02037+0.97963*pow(1.-nv,5.);
          float polished=clamp(1.-roughnessFactor,0.,1.);
          float coatWidth=max(.04,roughnessFactor*mix(.61,.29,polished));
          vec3 skyLight=getIBLRadiance(geometryViewDir,geometryNormal,coatWidth);
          vec3 wave=inverseTransformDirection(reflect(-geometryViewDir,geometryNormal),viewMatrix);
          float visibleSky=smoothstep(-.09,.15,wave.z);
          #if defined(WET_SKIN)
            // The weather probe contains open sky even below the horizon.
            // A downward-facing lobe sees the ground, and a dielectric coat
            // should not turn dull paint or non-metal seams into a mirror.
            float facing=smoothstep(-.16,.14,wave.z);
            float response=polished*mix(.49,.75,metalnessFactor);
            float coverage=film*mix(.16,1.,facing)*mix(response,1.,f);
            reflectedLight.indirectSpecular=mix(reflectedLight.indirectSpecular,
                skyLight*(1.+.39*polished),coverage);
            reflectedLight.directSpecular*=1.-film*f;
            reflectedLight.indirectDiffuse*=1.-film*f;
            reflectedLight.directDiffuse*=1.-film*f;
          #else
            float pond=1.-smoothstep(.1,.205,roughnessFactor);
            float transmission=1.-film*mix(.33,.72,pond);
            reflectedLight.directDiffuse*=transmission;
            reflectedLight.indirectDiffuse*=transmission;
            reflectedLight.directSpecular*=1.-film*.84;
            reflectedLight.indirectSpecular=mix(reflectedLight.indirectSpecular,
              skyLight*mix(.035,.97,f)*mix(1.,.24,pond),film);
          #endif
        #endif
      `);
    if(skin)shader.defines.WET_SKIN=1;
  };
}

// Raster.hlsl refractBackground, expressed in WebGL view space. Keep the
// stable opaque image separate from the layers already in the MSAA buffer.
// The alpha channel of the opaque image carries axial distance in metres.
const refraction = `
  uniform highp sampler2D opaqueFrame;
  uniform mat4 projectionMatrix;
  uniform vec2 opticalRange;
  vec3 refractScene(vec3 incident, vec3 n, float indexOfRefraction, vec4 here) {
    if(indexOfRefraction<=1.)return vec3(0.);
    vec3 bent=refract(incident,faceforward(n,incident,n),1./min(16.,indexOfRefraction));
    vec2 size=vec2(textureSize(opaqueFrame,0));
    vec2 uv=gl_FragCoord.xy/size;
    float depth=.01*vViewPosition.z;
    float scale=clamp(here.a-depth,0.,1.)/max(1.,depth);
    vec2 shift=vec2(projectionMatrix[0][0],projectionMatrix[1][1])*(bent-incident).xy;
    vec2 q=uv+.5*shift*scale;
    vec2 edge=min(q,1.-q);
    float fade=clamp(24.*min(edge.x,edge.y),0.,1.);
    q=clamp(q,.5/size,1.-.5/size);
    if(fade<=0.||texelFetch(opaqueFrame,ivec2(q*size),0).a<depth)return vec3(0.);
    return fade*(textureLod(opaqueFrame,q,0.).rgb-here.rgb);
  }
`;

// WebGL lacks dual-source colour blending. Use one scalar for the live
// destination and apply only the chromatic residual to the stable image.
// The result is exact over opaque backgrounds. Earlier transparent layers
// retain the same mean attenuation without being displaced or drawn twice.
const thinLayer = `
  float reflection=mix(.08*coatingSpecular,1.,pow(1.-clamp(abs(dot(normal,eyeRay)),0.,1.),5.));
  vec3 transmit=clamp(diffuseColor.rgb,0.,1.)*((1.-diffuseColor.a)*(1.-reflection));
  float passThrough=dot(transmit,vec3(1./3.));
  vec3 addLight=totalSpecular+totalEmissiveRadiance;
  addLight+=(transmit-passThrough)*here.rgb+transmit*displacement;
  gl_FragColor=vec4(addLight,1.-passThrough);
`;

export function bindOptics(T, material, assets, maps) {
  const {optics,glint}=material.userData;
  const mask=maps[optics.mask];
  const shared=mask && mask===material.roughnessMap;
  const extra=mask && !shared;
  const index=mask
    ? 'mix(opticalRange.x,opticalRange.y,'+(shared?'texelRoughness':'texture2D(gradientMask,vUv)')+'.'+optics.channel+')'
    : 'opticalRange.x';
  const previous=material.onBeforeCompile;
  const key=[material.customProgramCacheKey(),'optical',optics.thin,index].join('|');
  material.customProgramCacheKey=()=>key;
  material.blending=T.CustomBlending;
  material.blendSrc=T.OneFactor;
  material.blendDst=T.OneMinusSrcAlphaFactor;
  material.blendSrcAlpha=T.ZeroFactor;
  material.blendDstAlpha=T.OneFactor;
  material.onBeforeCompile=function(shader, renderer){
    previous.call(this,shader,renderer);
    shader.uniforms.opaqueFrame={value:assets.opaqueFrame};
    shader.uniforms.opticalRange={value:new T.Vector2(optics.ior,optics.high??optics.ior)};
    let prefix='';
    if(extra) {
      shader.defines.USE_UV=1;
      shader.uniforms.gradientMask={value:mask};
      prefix+='uniform sampler2D gradientMask;\n';
    }
    if(glint) {
      shader.uniforms.prevExposure={value:assets.exposureMeter};
      shader.uniforms.initialGain={value:assets.exposureGain};
      prefix+='uniform highp sampler2D prevExposure; uniform float initialGain;\n';
    }
    // The zero-coverage wash has no lighting or opacity term. In particular,
    // the background delta must survive at alpha=0, including negative RGB.
    shader.fragmentShader=prefix+shader.fragmentShader
      .replace('void main() {',refraction+'\nvoid main() {')
      .replace('#include <opaque_fragment>',`
        float refractiveIndex=${index};
        ${optics.thin?'':'if(refractiveIndex<=1.)discard;'}
        vec3 eyeRay=-normalize(vViewPosition);
        vec4 here=texelFetch(opaqueFrame,ivec2(gl_FragCoord.xy),0);
        vec3 displacement=refractScene(eyeRay,normal,refractiveIndex,here);
        ${glint?`
          float previousGain=texelFetch(prevExposure,ivec2(0),0).g;
          totalEmissiveRadiance/=max(1.e-5,previousGain>0.?previousGain:initialGain);
        `:''}
        ${optics.thin?thinLayer:'gl_FragColor=vec4(displacement,0.);'}
      `);
  };
}

function glazing(mat, amount) {
  mat.onBeforeCompile=shader=>{
    shader.uniforms.wetFilm=amount;
    shader.fragmentShader='uniform float wetFilm;\n'+shader.fragmentShader.replace(
      '#include <roughnessmap_fragment>',`
        #include <roughnessmap_fragment>
        if(wetFilm>0.0)roughnessFactor=.105*(3.1-2.1*wetFilm);
      `);
  };
}

export function bindSurfaces(T, assets, index, meshes) {
  const drops = runningWater(T, assets.player, index.windscreen);
  const fracture = brokenGlass(T, assets.player);
  const lamp = assets.player.getObjectByName('annunciator').children[0].material;
  const dialMaterials = ['dial_ias','dial_alt','dial_rpm'].map(name=>
    assets.player.getObjectByName(name).children[0].material);
  const scope = assets.player.getObjectByName('cockpit').children.find(
    draw=>draw.material.emissiveMap && !draw.material.map).material;
  const colors = assets.player.getObjectByName('radar0').children[0].material;
  const amount = {value:0};
  const dew = assets.player.getObjectByName('dew');
  const film = assets.player.getObjectByName('rain_film').children[0];
  dew.position.set(42.032,0,80);
  dew.rotation.y = -Math.PI/12;
  dew.scale.setScalar(1);
  film.renderOrder=4;
  const finishes=[];
  function bind(mat, rough, tint, glass=false) {
    finishes.push({mat, rough, tint, glass, base:mat.color.clone(), dry:mat.roughness});
  }
  bind(meshes[index.wet.RunwaySurface][0][1],.39,.55);
  bind(meshes[index.wet.Airfield45][0][1],.61,.79);
  for(const [,mat] of meshes[index.wet.RunwaySurface])wetLayer(mat,amount,false);
  wetLayer(meshes[index.wet.Airfield45][0][1],amount,false);
  const shell=new Map();
  for (const name of ['fuselage','wing_l','wing_r','tail','rudder','elevator','aileron_l','aileron_r','markings']) {
    const group=assets.player.getObjectByName(name);
    for(const draw of group.children) {
      if(!draw.material?.isMeshStandardMaterial || draw.material.transparent)continue;
      // Palette strips are shared with the dials inside the cockpit.
      // Isolate the exterior before adding the film above the paint.
      let mat=shell.get(draw.material);
      if(!mat){
        mat=draw.material.clone();
        wetLayer(mat,amount,true);
        shell.set(draw.material,mat);
      }
      draw.material=mat;
    }
    if(name!=='markings')bind(group.children[0].material,.72,.85);
  }
  for (const name of ['glass','bubble']) {
    const draw=assets.player.getObjectByName(name).children[0];
    const mat=draw.material=draw.material.clone();
    glazing(mat,amount);
    bind(mat,.105,.95,true);
  }
  // Thin transparent meshes tint RGB but do not cover any depth samples.
  // Keep the underlying MSAA sky mask intact through the canopy, spinning
  // propeller, water and cracks. Particle transmittance has its own blend.
  assets.player.traverse(({material:m})=>{
    if(!m?.transparent||m.depthWrite||m.blending!==T.NormalBlending)return;
    m.blending=T.CustomBlending;
    m.blendSrc=m.premultipliedAlpha?T.OneFactor:T.SrcAlphaFactor;
    m.blendDst=T.OneMinusSrcAlphaFactor;
    m.blendSrcAlpha=T.ZeroFactor;
    m.blendDstAlpha=T.OneFactor;
  });
  let last=-1, level=-1;
  return function updateSurfaces(s, camera, scene) {
    scene.environmentIntensity=.62+.92*s.storm;
    const reset=last<0 || s.time<last;
    const preview=s.time===0 && s.rain===0;
    const water=preview?0:s.water;
    const fx=s.fx;
    last=s.time;
    fracture(fx.fracture,s.glass,reset);
    const e=fx.warningGlow*.031;
    lamp.emissive.setRGB(e,e*.006,e*.002);
    lamp.emissiveIntensity=4;
    const quantized=Math.round(20*water);
    if (level!==quantized) {
      level=quantized;
      const wet=level/20;
      amount.value=wet;
      colors.emissiveIntensity=1.2+5.1*wet;
      scope.emissiveIntensity=.95+6.1*wet;
      for(const face of dialMaterials)face.emissiveIntensity=.8+4.1*wet;
      for(const f of finishes) {
        const gain=1-wet*(1-f.tint);
        f.mat.color.copy(f.base).multiplyScalar(gain);
        f.mat.color.b+=f.base.b*.07*wet;
        if(!f.glass)f.mat.roughness=f.dry*(1-wet*(1-f.rough));
      }
    }
    dew.visible=fx.dew && !preview;
    drops(fx.drops,s.time,!preview);
  };
}
