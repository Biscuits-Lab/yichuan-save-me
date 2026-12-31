import materials from './vfx/materials.mjs';
import {createIllumination,localScatter} from './illumination.mjs';

const radians = Math.PI / 180;

async function map(T, entry) {
  const response = await fetch(new URL('./vfx/' + entry.file, import.meta.url));
  if (!response.ok) throw new Error(entry.file + ' HTTP ' + response.status);
  const bitmap = await createImageBitmap(await response.blob(), {
    colorSpaceConversion:'none', premultiplyAlpha:'none'
  });
  const texture = new T.Texture(bitmap);
  // SourceTextures.hlsli filters the source bytes, then decodes RGB. The
  // physical oil material uses the renderer's built-in colour conversion.
  if (entry === materials.oil) texture.colorSpace = T.SRGBColorSpace;
  texture.anisotropy = 4;
  texture.flipY = false;
  texture.needsUpdate = true;
  return texture;
}

// Match Exposure.hlsli: use the last completed meter and fall back to the
// camera bias on the first frame. Sample per vertex, not per smoke fragment.
const eyeAdaptation = `
  uniform highp sampler2D exposureMeter;
  uniform float exposureGain;
  float inverseEyeAdaptation(){
    float gain = texelFetch(exposureMeter,ivec2(0),0).g;
    return 1./max(gain > 0. ? gain : exposureGain,1.e-5);
  }`;

// The terrain has already received aerial perspective. Use the distance
// of the emitting geometry itself for the remaining transparent layer.
function transparentSurface(T) {
  return {
    transparent:true, depthWrite:false, side:T.DoubleSide, forceSinglePass:true,
    blending:T.CustomBlending, blendSrc:T.SrcAlphaFactor, blendDst:T.OneMinusSrcAlphaFactor,
    blendSrcAlpha:T.ZeroFactor, blendDstAlpha:T.OneMinusSrcAlphaFactor
  };
}

// Every ribbon vertex in drawWake() has the same camera-facing normal.
// Evaluate its diffuse lighting once even when the trail spans the screen.
function wakeLight(T, scene, camera, result) {
  const sky = scene?.children.find(o => o.isHemisphereLight);
  const sun = scene?.children.find(o => o.isDirectionalLight);
  const base = new T.Color(...materials.wake.base);
  const direct = new T.Color();
  const normal = new T.Vector3(), direction = new T.Vector3();
  return () => {
    normal.set(0,0,1).applyQuaternion(camera.quaternion);
    result.setRGB(0,0,0);
    if (sky?.visible) {
      direction.copy(sky.position).normalize();
      result.copy(sky.groundColor).lerp(sky.color,.5+.5*direction.dot(normal)).multiplyScalar(sky.intensity);
    }
    if (sun?.visible) {
      direction.subVectors(sun.position,sun.target.position).normalize();
      result.add(direct.copy(sun.color).multiplyScalar(Math.max(0,direction.dot(normal))*sun.intensity));
    }
    result.multiply(base).multiplyScalar(1/Math.PI);
  };
}

// Fire sheets use straight alpha. Sample both frames with the same UV gradients
// even at a row boundary, then blend energy and coverage before compositing.
function emission(T, role, texture, exposure, diffuse) {
  return new T.ShaderMaterial({
    defines: {ATLAS:role === 'flame' ? 1 : 0, TRAIL:role === 'wake' ? 1 : 0},
    uniforms:{...exposure,sheet:{value:texture},radiance:{value:materials[role].value},diffuseLight:{value:diffuse}},
    ...transparentSurface(T),
    vertexShader:`
      #include <common>
      #include <logdepthbuf_pars_vertex>
      ${eyeAdaptation}
      ${localScatter}
      varying float inverseGain;
      varying vec2 coord;
      varying vec3 scatter;
      #if ATLAS
        attribute float blend;
        varying float fraction;
      #endif
      void main(){
        inverseGain = inverseEyeAdaptation();
        coord = uv;
        #if ATLAS
          fraction = blend;
        #endif
        vec4 p = vec4(position,1.);
        #ifdef USE_INSTANCING
          p = instanceMatrix*p;
        #endif
        vec4 eye = modelViewMatrix*p;
        scatter = fxScatter(eye.xyz)*inverseGain;
        gl_Position = projectionMatrix*eye;
        #include <logdepthbuf_vertex>
      }`,
    fragmentShader:`
      #include <logdepthbuf_pars_fragment>
      uniform sampler2D sheet;
      uniform float radiance;
      uniform vec3 diffuseLight;
      varying float inverseGain;
      varying vec2 coord;
      varying vec3 scatter;
      #if ATLAS
        varying float fraction;
      #endif
      void main(){
        vec4 sample0 = sRGBTransferEOTF(texture2D(sheet,coord,-.5));
        #if ATLAS
          vec2 dx = dFdx(coord)*.70710678, dy = dFdy(coord)*.70710678;
          if (fraction>0. && (coord.x<.75 || coord.y<.75)) {
            vec2 next = coord + (coord.x>=.75 ? vec2(-.75,.25) : vec2(.25,0.));
            sample0 = mix(sample0, sRGBTransferEOTF(textureGrad(sheet,next,dx,dy)), fraction);
          }
        #endif
        #if TRAIL
          sample0.rgb = diffuseLight+(sample0.rgb+vec3(radiance))*inverseGain+sample0.rgb*scatter;
        #else
          // The atlas bakes rim lighting into cooled soot. Scatter secondary
          // light on that neutral fraction, preserving the hot emissive core.
          sample0.rgb = sample0.rgb*(radiance*inverseGain)+scatter*min(sample0.r,sample0.b);
        #endif
        #include <logdepthbuf_fragment>
        gl_FragColor = sample0;
        #include <colorspace_fragment>
      }`
  });
}

// Keep the WASM view bound. Only transfer the occupied prefix of each stream.
function stream(T, root, name, material, order) {
  const geometry = new T.BufferGeometry();
  const mesh = new T.Mesh(geometry, material);
  mesh.name = name;
  mesh.frustumCulled = mesh.matrixAutoUpdate = mesh.visible = false;
  mesh.renderOrder = order;
  root.add(mesh);
  const range = {start:0,count:0};
  let buffer;
  return ({data,count}) => {
    mesh.visible = count > 0;
    if (!count) return;
    if (!buffer) {
      buffer = new T.InterleavedBuffer(data,6).setUsage(T.DynamicDrawUsage);
      geometry.setAttribute('position',new T.InterleavedBufferAttribute(buffer,3,0));
      geometry.setAttribute('uv',new T.InterleavedBufferAttribute(buffer,2,3));
      if (material.defines.ATLAS) geometry.setAttribute('blend',new T.InterleavedBufferAttribute(buffer,1,5));
    }
    if (buffer.array !== data) buffer.array = data;
    geometry.setDrawRange(0,count);
    range.count = count*6;
    buffer.clearUpdateRanges();
    buffer.updateRanges.push(range);
    buffer.needsUpdate = true;
  };
}

// A single Vela batch, in the original oldest-first ring order. Sampling a
// separate depth image avoids a feedback loop with the HDR render target.
function smokeBatch(T, root, assets, camera, exposure) {
  const geometry = new T.InstancedBufferGeometry();
  geometry.setIndex([0,1,2,0,2,3]);
  geometry.setAttribute('position',new T.Float32BufferAttribute(
    [-1,-1,0, 1,-1,0, 1,1,0, -1,1,0],3));
  const centres = new T.InstancedBufferAttribute(new Float32Array(220*4),4);
  const shades = new T.InstancedBufferAttribute(new Float32Array(220*4),4);
  geometry.setAttribute('centre',centres.setUsage(T.DynamicDrawUsage));
  geometry.setAttribute('shade',shades.setUsage(T.DynamicDrawUsage));
  const uniforms = {...exposure,sceneDepth:{value:null},logFar:{value:0}};
  const mesh = new T.Mesh(geometry,new T.ShaderMaterial({
    ...transparentSurface(T), uniforms, depthTest:false,
    vertexShader:`
      #include <common>
      #include <logdepthbuf_pars_vertex>
      ${eyeAdaptation}
      ${localScatter}
      attribute vec4 centre, shade;
      varying vec2 offset;
      varying vec4 spriteTint;
      void main(){
        vec4 p = modelViewMatrix*vec4(centre.xyz,1.);
        offset = position.xy;
        p.xy += offset*centre.w;
        spriteTint = vec4(shade.rgb*(1.+fxScatter(p.xyz))*inverseEyeAdaptation(),shade.a);
        gl_Position = projectionMatrix*p;
        #include <logdepthbuf_vertex>
      }`,
    fragmentShader:`
      #include <logdepthbuf_pars_fragment>
      uniform highp sampler2D sceneDepth;
      uniform float logFar;
      varying vec2 offset;
      varying vec4 spriteTint;
      void main(){
        float fade = max(0.,1.-dot(offset,offset));
        float depth = texelFetch(sceneDepth,ivec2(gl_FragCoord.xy),0).x;
        float delta = exp2(depth*logFar)-vFragDepth;
        fade *= clamp(delta/6.,0.,1.);
        gl_FragColor = vec4(spriteTint.rgb,spriteTint.a*fade*fade);
        #include <colorspace_fragment>
      }`
  }));
  mesh.name = 'aero_smoke';
  mesh.frustumCulled = mesh.matrixAutoUpdate = mesh.visible = false;
  mesh.layers.set(1);
  root.add(mesh);
  return sprites => {
    mesh.visible = sprites.length > 0;
    if (!mesh.visible) return;
    uniforms.sceneDepth.value = assets.sceneDepth;
    uniforms.logFar.value = Math.log2(1 + camera.far);
    for (let i=0; i<sprites.length; ++i) {
      const p = sprites[i];
      centres.setXYZW(i,p.pos[0],p.pos[1],p.pos[2],p.radius);
      shades.setXYZW(i,p.r,p.g,p.b,p.alpha);
    }
    geometry.instanceCount = sprites.length;
    centres.needsUpdate = shades.needsUpdate = true;
  };
}

function quadBatch(T,root,material,capacity) {
  const plane = new T.PlaneGeometry(100,100);
  const uv = plane.getAttribute('uv');
  for (let i=0;i<uv.count;++i) uv.setY(i,1-uv.getY(i));
  const mesh = new T.InstancedMesh(plane,material,capacity);
  mesh.frustumCulled = mesh.matrixAutoUpdate = mesh.visible = false;
  mesh.instanceMatrix.setUsage(T.DynamicDrawUsage);
  root.add(mesh);
  const transform = new T.Object3D();
  return items => {
    mesh.visible = items.length > 0;
    if (!mesh.visible) return;
    mesh.count = items.length;
    for (let i=0; i<items.length; ++i) {
      const item = items[i];
      transform.position.fromArray(item.pos);
      transform.quaternion.fromArray(item.quat);
      transform.scale.fromArray(item.scale);
      transform.updateMatrix();
      mesh.setMatrixAt(i,transform.matrix);
    }
    mesh.instanceMatrix.needsUpdate = true;
  };
}

// Move the authored parts with all attached surfaces intact. Restore their
// original local poses when the slot is replenished or the sortie restarts.
function breakup(root, aircraft) {
  const sections = aircraft.flatMap(body => ['wing_l','wing_r','tail'].map(key => {
    const part = body.getObjectByName(key);
    return {part, parent:part.parent, local:part.matrix.clone(), detached:false};
  }));
  const loose = new Set();
  return debris => {
    if (!debris.length && !loose.size) return;
    for (const section of loose) section.detached = false;
    for (const state of debris) {
      const section = sections[state.id*3 + state.part];
      const part = section.part;
      if (part.parent !== root) {
        root.add(part);
        loose.add(section);
      }
      section.detached = true;
      part.position.fromArray(state.pos);
      part.quaternion.fromArray(state.quat);
      part.scale.setScalar(1);
    }
    for (const section of loose) {
      if (section.detached) continue;
      const part = section.part;
      section.parent.add(part);
      section.local.decompose(part.position,part.quaternion,part.scale);
      loose.delete(section);
    }
  };
}

function projectiles(T,root,assets,exposure) {
  // These three effects use the same packed palette as opaque scenery.
  // Restrict inverse eye adaptation to their emissive channel only.
  const compensated = new Map();
  function compensate(mesh) {
    if (!mesh.isMesh) return;
    const source = mesh.material;
    if (!compensated.has(source)) {
      const material = source.clone();
      material.onBeforeCompile = shader => {
        Object.assign(shader.uniforms,exposure);
        shader.vertexShader = eyeAdaptation + '\nvarying float inverseGain;\n' +
          shader.vertexShader.replace('#include <begin_vertex>',
            '#include <begin_vertex>\ninverseGain = inverseEyeAdaptation();');
        shader.fragmentShader = 'varying float inverseGain;\n' +
          shader.fragmentShader.replace('#include <emissivemap_fragment>',
            '#include <emissivemap_fragment>\ntotalEmissiveRadiance *= inverseGain;');
      };
      compensated.set(source,material);
    }
    mesh.material = compensated.get(source);
  }
  function pool(key,count) {
    return Array.from({length:count},()=>{
      const item = assets[key].clone();
      if (key !== 'rocket') item.traverse(compensate);
      item.visible = false;
      root.add(item);
      return item;
    });
  }
  const tracers = pool('trace',5).concat(pool('hostileTrace',3));
  const missiles = pool('rocket',4), blasts = pool('blast',4);
  const axis = new T.Vector3(), right = new T.Vector3(), up = new T.Vector3();
  const basis = new T.Matrix4();
  const mount = new T.Quaternion().setFromAxisAngle(new T.Vector3(0,1,0),Math.PI*.5);
  return (rockets,fx) => {
    for (const mesh of tracers) mesh.visible = false;
    for (const shot of fx.tracers) {
      const mesh = tracers[shot.id];
      mesh.visible = true;
      mesh.position.fromArray(shot.pos);
      mesh.quaternion.fromArray(shot.quat);
      mesh.scale.fromArray(shot.scale);
    }
    for (let i=0; i<missiles.length; ++i) {
      const mesh = missiles[i], r = rockets[i];
      mesh.visible = !!r;
      if (!r) continue;
      mesh.position.fromArray(r.pos);
      axis.fromArray(r.vel).normalize();
      if (Math.abs(axis.z) > .99999) right.set(0,1,0);
      else right.set(-axis.y,axis.x,0).normalize();
      up.crossVectors(axis,right).normalize();
      mesh.quaternion.setFromRotationMatrix(basis.makeBasis(axis,right,up)).multiply(mount);
    }
    for (const mesh of blasts) mesh.visible = false;
    for (const item of fx.blasts) {
      const mesh = blasts[item.id], r = item.rotation;
      mesh.visible = true;
      mesh.position.fromArray(item.pos);
      mesh.rotation.set(r[0]*radians,r[1]*radians,r[2]*radians,'ZYX');
      mesh.scale.fromArray(item.scale);
    }
  };
}

export async function createEffects(T,root,assets,camera) {
  const [sheet,trail,jet,oil] = await Promise.all([
    map(T,materials.flame), map(T,materials.wake), map(T,materials.jet), map(T,materials.oil)
  ]);
  const meter = {
    exposureMeter:{value:assets.exposureMeter ?? null},exposureGain:{value:assets.exposureGain ?? 1}
  };
  const light = createIllumination(T,root,assets,camera,meter,eyeAdaptation);
  const exposure = {...meter,...light.uniforms};
  const diffuse = new T.Color();
  const updateLight = wakeLight(T,root.parent,camera,diffuse);
  const fire = emission(T,'flame',sheet,exposure);
  const updateWake = stream(T,root,'air_wake',emission(T,'wake',trail,exposure,diffuse),-3);
  const updatePlume = stream(T,root,'air_plume',fire,-2);
  const updateFire = stream(T,root,'air_fire',fire,-1);
  const updateSprites = smokeBatch(T,root,assets,camera,exposure);
  const updateJets = quadBatch(T,root,emission(T,'jet',jet,exposure),4);
  const updateOil = quadBatch(T,root,new T.MeshPhysicalMaterial({
    ...transparentSurface(T), map:oil, roughness:1, specularIntensity:2*materials.oil.specular
  }),8);
  const updateParts = breakup(root,assets.aircraft);
  light.bind();
  const updateShots = projectiles(T,root,assets,meter);
  return s => {
    const fx = s.fx;
    light.update(fx);
    if (fx.wake.count) updateLight();
    updateWake(fx.wake);
    updatePlume(fx.plume);
    updateFire(fx.fire);
    updateSprites(fx.sprites);
    updateJets(fx.jets);
    updateOil(fx.oil);
    updateParts(fx.debris);
    updateShots(s.rockets,fx);
  };
}
