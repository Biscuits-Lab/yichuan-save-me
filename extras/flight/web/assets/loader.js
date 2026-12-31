import {bindSurfaces, bindOptics} from './surface.js';
import {worldVisibility} from './visibility.js';

// Runtime-only airfield archive. All positions are in centimetres, with +Z up.
async function read(name) {
  const response = await fetch(new URL(name, import.meta.url));
  if (!response.ok) throw new Error(name + ' · HTTP ' + response.status);
  if (!response.body) throw new Error(name + ' · 数据为空');
  return response.body;
}

async function readTextures(T, stream, table) {
  // The cooker writes each unique image in first-use order. Start decoding
  // when its last byte arrives and do not retain the entire transfer buffer.
  const reader = stream.getReader(), images = new Map();
  let chunk, cursor=0, received=0, failed;
  try {
    for (const [offset, length] of table) {
      if (images.has(offset)) continue;
      if (offset !== received || length <= 0) throw new Error('贴图索引无效');
      const parts = [];
      while (received < offset + length) {
        if (failed) throw failed;
        if (!chunk || cursor === chunk.length) {
          const next = await reader.read();
          if (next.done) throw new Error('贴图数据提前结束');
          chunk=next.value;
          cursor=0;
        }
        const count = Math.min(chunk.length-cursor, offset+length-received);
        parts.push(chunk.subarray(cursor, cursor+count));
        cursor+=count;
        received+=count;
      }
      const mime = parts[0][0]===137 ? 'image/png' : 'image/webp';
      const file = new Blob(parts, {type:mime});
      const task = createImageBitmap(file, {
        colorSpaceConversion:'none', premultiplyAlpha:'none'
      }).then(bitmap => {
        const map = new T.Texture(bitmap);
        map.wrapS = map.wrapT = T.RepeatWrapping;
        map.flipY = false;
        map.anisotropy = 4;
        map.needsUpdate = true;
        return map;
      }).catch(error => {
        failed = new Error('偏移 ' + offset + ' 的贴图解码失败', {cause:error});
      });
      images.set(offset, task);
    }
    if (cursor!==chunk.length || !(await reader.read()).done) throw new Error('贴图数据长度不符');
    const maps = await Promise.all(table.map(([offset])=>images.get(offset)));
    if (failed) throw failed;
    return maps;
  } catch (error) {
    await reader.cancel().catch(()=>{});
    throw new Error('paint.bin · ' + received + ' B · ' + error.message, {cause:error});
  } finally {
    reader.releaseLock();
  }
}

// Foundry uses Raster.hlsl's default world-axis frame. The world group
// reflects Y, so the basis must be constructed before that handedness flip.
// SourceTextures.hlsli uses signed XY, reconstructed Z and a -0.35 mip bias.
const sourceNormal = `
  vec2 dxUV = dFdx(vNormalMapUv), dyUV = dFdy(vNormalMapUv);
  vec4 normalTexel = textureGrad(normalMap, vNormalMapUv, dxUV*.7845841, dyUV*.7845841);
  vec2 slopes = (normalTexel.rg*2.-1.)*normalScale;
  vec3 detail = vec3(slopes, sqrt(max(0.,1.-dot(slopes,slopes))));
  vec3 flipY=vec3(1.,-1.,1.);
  vec3 normalZ=inverseTransformDirection(normal,viewMatrix)*flipY;
  vec3 axisU=normalize(cross(abs(normalZ.z)>.999?vec3(0.,1.,0.):vec3(0.,0.,1.),normalZ));
  vec3 axisV=cross(normalZ,axisU);
  normal=normalize(mat3(viewMatrix)*(flipY*(mat3(axisU,axisV,normalZ)*detail)));
`;

function occlusionInput(material) {
  const {aoMap,roughnessMap,metalnessMap}=material;
  const {occlusion,aoChannel=0}=material.userData;
  if(!aoMap)return occlusion===1 ? null : occlusion.toFixed(6);
  const lane='rgba'[aoChannel];
  if(!lane)throw new Error('Invalid ambient occlusion channel');
  // Shared source AND UV transform can reuse a fetch. A separately tiled
  // map is a distinct Texture even when it uses the same decoded image.
  const sample=aoMap===roughnessMap ? 'texelRoughness'
              :aoMap===metalnessMap ? 'texelMetalness'
              :'texture2D(aoMap,vAoMapUv)';
  return sample+'.'+lane;
}

function sourceShading(T, material) {
  const {palette, spec, glint} = material.userData;
  if (spec===undefined) return;
  const ao=occlusionInput(material);
  const previous = material.onBeforeCompile;
  const baseKey = material.customProgramCacheKey();
  const key = [baseKey, 'source', palette, glint, ao].join('|');
  material.customProgramCacheKey = () => key;
  material.onBeforeCompile = function(shader, renderer) {
    previous.call(this,shader,renderer);
    let code = shader.fragmentShader;
    // Colour textures sample half a mip sharper than linear data maps.
    if (!palette && material.map) code=code.replace('#include <map_fragment>',
      T.ShaderChunk.map_fragment.replace('texture2D( map, vMapUv )','texture2D( map, vMapUv, -.5 )'));
    if (!palette && material.emissiveMap) code=code.replace('#include <emissivemap_fragment>',
      T.ShaderChunk.emissivemap_fragment.replace('texture2D( emissiveMap, vEmissiveMapUv )',
        'texture2D( emissiveMap, vEmissiveMapUv, -.5 )'));
    if (material.normalMap) code=code.replace('#include <normal_fragment_maps>',sourceNormal);
    if (glint) code=code.replace('#include <emissivemap_fragment>',
      'totalEmissiveRadiance *= '+(glint==='normal'?'normalTexel':'texelRoughness')+'.a;');
    // Specular is a linear dielectric reflectance coefficient at normal
    // incidence. The palette uses the spare A of its existing ORM strip.
    shader.uniforms.coatingSpecular={value:spec};
    const amount=palette?'texelRoughness.a':'coatingSpecular';
    code=code.replace('#include <lights_physical_fragment>',
      T.ShaderChunk.lights_physical_fragment.replace('vec3( 0.04 ), diffuseColor.rgb',
        'vec3( .08*'+amount+' ), diffuseColor.rgb'));
    // Raster.hlsl attenuates sky and bounce once, including the glossy
    // return of thin glass. Direct lights and emission remain unchanged.
    if(ao)code=code.replace('#include <aomap_fragment>',`
      float materialAO=clamp(${ao},0.,1.);
      reflectedLight.indirectDiffuse*=materialAO;
      reflectedLight.indirectSpecular*=materialAO;
    `);
    // Preserve the indirect fraction for horizon occlusion. Half a unit
    // fits below the first mixed sky sample (one extra alpha unit).
    if(!material.transparent)code=code.replace('#include <opaque_fragment>',`
      #include <opaque_fragment>
      vec3 lumaWeights=vec3(.2126,.7152,.0722);
      float indirect=dot(reflectedLight.indirectDiffuse+reflectedLight.indirectSpecular,lumaWeights);
      gl_FragColor.a=1.+.375*clamp(indirect/max(.00001,dot(outgoingLight,lumaWeights)),0.,1.);
      #ifdef WET_SKIN
        if(roughnessFactor<.5)gl_FragColor.a+=.5;
      #endif
    `);
    shader.fragmentShader='uniform float coatingSpecular;\n'+code;
  };
}

export async function loadFlightAssets(T) {
  const [data, images] = await Promise.all([
    read('coast.bin').then(stream=>new Response(stream.pipeThrough(new DecompressionStream('gzip'))).arrayBuffer()),
    read('paint.bin')
  ]);
  const size = new DataView(data).getUint32(0, true);
  const index = JSON.parse(new TextDecoder().decode(new Uint8Array(data, 4, size)));
  if (index.format !== 1) throw new Error('Unsupported airfield data');
  const start = size + 4;
  const maps = await readTextures(T, images, index.textures);

  function srgb(id) {
    if (id === null) return null;
    maps[id].colorSpace = T.SRGBColorSpace;
    return maps[id];
  }

  // PBR strips let multiple untextured material slots share one indexed draw.
  function palette(offset) {
    const array = new Float32Array(index.palette.flatMap(p => p.slice(offset, offset + 4)));
    const map = new T.DataTexture(array, index.palette.length, 1, T.RGBAFormat, T.FloatType);
    map.needsUpdate = true;
    return map;
  }

  const materials = index.materials.map(m => {
    if (m.palette) {
      const orm = palette(4);
      return new T.MeshStandardMaterial({
        userData:{palette:true, spec:.5, occlusion:1},
        map: palette(0), metalness: 1, metalnessMap: orm, roughnessMap: orm,
        aoMap: index.palette.some(row=>row[4]!==1) ? orm : null,
        emissive: 0xffffff, emissiveMap: palette(8)
      });
    }
    function texture(id, pin) {
      if (id === null) return null;
      const source = maps[id], scale = m.uv[pin];
      if (!scale) return source;
      const tiled = source.clone();
      tiled.repeat.fromArray(scale);
      return tiled;
    }
    if (m.base !== null) srgb(m.base);
    const material = new T.MeshStandardMaterial({
      userData:{palette:false, spec:m.spec, occlusion:m.occlusion, aoChannel:m.aoChannel, glint:m.glint,
                optics:m.optics},
      color: new T.Color(...m.color),
      map: texture(m.base, 'BaseColor'),
      roughness: m.rough,
      metalness: m.metal,
      normalMap: texture(m.normal, 'Normal'),
      roughnessMap: texture(m.orm, 'Roughness'),
      metalnessMap: texture(m.metallic, 'Metallic'),
      aoMap: texture(m.ao, 'AmbientOcclusion'),
      emissive: new T.Color(...m.emissive),
      emissiveMap: srgb(m.emission),
      alphaTest: m.clip,
      opacity: m.opacity,
      transparent: m.transparent,
      depthWrite: !m.transparent,
      side: m.double ? T.DoubleSide : T.FrontSide
    });
    return material;
  });

  const meshes = index.meshes.map(list => list.map(b => {
    const g = new T.BufferGeometry();
    const attr = (offset, width) => new T.BufferAttribute(
      new Float32Array(data, start + offset, b.vertices * width), width);
    g.setAttribute('position', attr(b.pos, 3));
    g.setAttribute('normal', attr(b.normal, 3));
    const uv = attr(b.uv, 2);
    if (b.mat === 0) {
      for (let i = 0; i < uv.array.length; i += 2) uv.array[i] /= index.palette.length;
    }
    g.setAttribute('uv', uv);
    const Ids = b.vertices < 65536 ? Uint16Array : Uint32Array;
    g.setIndex(new T.BufferAttribute(new Ids(data, start + b.index, b.indices), 1));
    g.computeBoundingSphere();
    return [g, materials[b.mat]];
  }));

  const radians = Math.PI / 180;
  function applyPose(obj, p) {
    obj.position.fromArray(p);
    obj.rotation.set(p[3] * radians, p[4] * radians, p[5] * radians, 'ZYX');
    obj.scale.fromArray(p, 6);
    obj.updateMatrix();
  }

  const world = new T.Group();
  const batches = [];
  const wetBounds=new T.Box3(),patch=new T.Box3();
  const temp = new T.Object3D();
  const mirrorX = new T.Matrix4().makeScale(-1, 1, 1);
  for (const {mesh, poses, mirrored} of index.world) {
    const instances = meshes[mesh].map(([geometry, material]) => {
      const draw = new T.InstancedMesh(geometry, material, poses.length);
      if (mirrored) draw.scale.x = -1;
      draw.updateMatrix();
      draw.matrixAutoUpdate = false;
      draw.receiveShadow = true;
      world.add(draw);
      return draw;
    });
    // One instance buffer for the complete mesh, including all material slots.
    for (const draw of instances) draw.instanceMatrix = instances[0].instanceMatrix;
    poses.forEach((pose, i) => {
      applyPose(temp, pose);
      if(mesh===index.wet.RunwaySurface){
        const geometry=instances[0].geometry;
        if(!geometry.boundingBox)geometry.computeBoundingBox();
        wetBounds.union(patch.copy(geometry.boundingBox).applyMatrix4(temp.matrix));
      }
      if (mirrored) temp.matrix.premultiply(mirrorX);
      instances[0].setMatrixAt(i, temp.matrix);
    });
    for (const draw of instances) draw.computeBoundingSphere();
    batches.push(instances);
  }

  function model(id) {
    const group = new T.Group();
    for (const [geometry, material] of meshes[id]) {
      const draw = new T.Mesh(geometry, material);
      draw.castShadow = !material.transparent;
      draw.receiveShadow = !material.transparent;
      draw.matrixAutoUpdate = false;
      group.add(draw);
    }
    return group;
  }

  const result = {world, wetBounds, updateVisibility:worldVisibility(T,world,batches)};
  for (const [type, parts] of Object.entries(index.craft)) {
    const root = new T.Group();
    const named = new Map();
    for (const part of parts) {
      const child = model(part.mesh);
      child.name = part.name;
      applyPose(child, part.pose);
      if (['rain', 'dew', 'fracture'].includes(part.name) || part.name.startsWith('radar')) {
        child.visible = false;
      }
      named.set(part.name, child);
    }
    for (const part of parts) {
      (part.parent ? named.get(part.parent) : root).add(named.get(part.name));
    }
    result[type] = root;
  }
  for (const [type, id] of Object.entries(index.effects)) result[type] = model(id);
  const arc = new T.MeshBasicMaterial({
    color: new T.Color(...index.discharge.color), map: srgb(index.discharge.mask),
    transparent: true, depthWrite: false, fog: false, side: T.DoubleSide,
    blending: T.AdditiveBlending, forceSinglePass: true, toneMapped: false
  });
  const plane = new T.PlaneGeometry(100, 100);
  const uv = plane.getAttribute('uv');
  for(let i=0; i<uv.count; ++i) uv.setY(i, 1-uv.getY(i));
  result.discharge = new T.Mesh(plane, arc);
  result.discharge.visible = false;
  result.discharge.rotation.order = 'ZYX';
  for (const light of index.spotlights) {
    const mount = new T.Group();
    mount.name = light.name;
    applyPose(mount, light.relativeTransform);
    const lamp = new T.SpotLight('#'+light.color, 2**light.intensityEV, light.radius,
      light.outerCone*radians, 1-light.innerCone/light.outerCone);
    lamp.castShadow = light.castShadows;
    lamp.target.position.set(1,0,0);
    mount.add(lamp,lamp.target);
    mount.visible = light.visible;
    result.player.getObjectByName(light.parent).add(mount);
  }
  result.updateSurfaces = bindSurfaces(T, result, index, meshes);
  // Exterior coatings clone a subset of the materials. Extend both the
  // originals and clones after the coating hooks have been installed.
  const used = new Set(materials);
  result.player.traverse(part=>{ if (part.material?.isMeshStandardMaterial) used.add(part.material); });
  for (const material of used) {
    sourceShading(T, material);
    if(material.userData.optics) bindOptics(T, material, result, maps);
  }
  return result;
}
