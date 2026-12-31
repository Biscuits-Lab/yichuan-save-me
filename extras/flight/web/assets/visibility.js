import {bakeSun} from './sun-depth.js';

// All submeshes of each static cluster share the same ordered placements.
// Classify whole clusters first. Only the planes that cut a cluster need to
// test its individual placements. The world group includes the Y-axis flip.
export function worldVisibility(T, world, batches) {
  const frustum = new T.Frustum();
  const clip = new T.Matrix4(), previous = new T.Matrix4();
  const bounds = new T.Box3(), local = new T.Box3(), transform = new T.Matrix4();
  const batchMatrix = new T.Matrix4();
  const clusters = batches.map(draws => {
    const matrices=draws[0].instanceMatrix;
    matrices.setUsage(T.DynamicDrawUsage);
    const count=matrices.count;
    const boxes=new Float32Array(6*(count+1));
    const source=matrices.array.slice();
    const order=new Uint32Array(count);
    local.makeEmpty();
    for(const draw of draws){
      if(!draw.geometry.boundingBox) draw.geometry.computeBoundingBox();
      local.union(draw.geometry.boundingBox);
    }
    const outer=new T.Box3();
    for(let i=0;i<count;i++){
      order[i]=i;
      transform.fromArray(source,i*16);
      batchMatrix.multiplyMatrices(draws[0].matrix,transform);
      bounds.copy(local).applyMatrix4(batchMatrix);
      // Float32 GPU vertex transformations lose precision at kilometre
      // distances. Expand outwards, also covering the bounds' storage error.
      const radius=Math.max(bounds.min.length(),bounds.max.length());
      bounds.expandByScalar(2+radius*4e-6);
      bounds.min.toArray(boxes,i*6);
      bounds.max.toArray(boxes,i*6+3);
      outer.union(bounds);
    }
    outer.min.toArray(boxes,count*6);
    outer.max.toArray(boxes,count*6+3);
    return {draws,matrices,source,order,count,boxes,range:{start:0,count:0}};
  });
  function classify(boxes,i,mask,outer){
    for(let k=0;k<6;k++){
      const bit=1<<k;
      if(!(bit&mask))continue;
      const plane=frustum.planes[k],{x,y,z}=plane.normal;
      const ix=x<0?0:3,iy=y<0?1:4,iz=z<0?2:5;
      if(x*boxes[i+ix]+y*boxes[i+iy]+z*boxes[i+iz]+plane.constant<0)return -1;
      if(outer && x*boxes[i+3-ix]+y*boxes[i+5-iy]+z*boxes[i+7-iz]+plane.constant>=0)mask^=bit;
    }
    return mask;
  }
  function update(camera){
    camera.updateWorldMatrix(true,false);
    world.updateWorldMatrix(true,false);
    clip.multiplyMatrices(camera.projectionMatrix,camera.matrixWorldInverse).multiply(world.matrixWorld);
    if(clip.equals(previous))return;
    previous.copy(clip);
    frustum.setFromProjectionMatrix(clip);
    const guard=camera.position.length()*4e-6;
    for(let j=0;j<6;j++)frustum.planes[j].constant+=guard;
    for(let b=0;b<clusters.length;b++){
      const {draws,matrices,source,order,count,boxes,range}=clusters[b];
      const mask=classify(boxes,6*count,63,true);
      if(mask===0 && draws[0].count===count)continue;
      let n=0,first=count,last=0;
      if(mask>=0)for(let i=0;i<count;i++){
        if(mask && classify(boxes,6*i,mask,false)<0)continue;
        if(order[n]!==i){
          order[n]=i;
          if(n<first)first=n;
          last=n+1;
          for(let k=0;k<16;k++)matrices.array[16*n+k]=source[16*i+k];
        }
        n++;
      }
      if(n!==draws[0].count){
        for(let d=0;d<draws.length;d++){
          draws[d].count=n;
          draws[d].visible=n>0;
        }
      }
      if(last){
        // Three clears updateRanges after a GPU upload. If the batch has not
        // yet rendered, retain the pending changes in the same range.
        let start=16*first,end=16*last;
        if(matrices.updateRanges.length){
          start=Math.min(start,range.start);
          end=Math.max(end,range.start+range.count);
        }
        range.start=start;
        range.count=end-start;
        matrices.updateRanges[0]=range;
        matrices.needsUpdate=true;
      }
    }
  }
  let baked=false;
  update.bake=(renderer,sun,runway,source)=>{
    if(baked || !source['light.castShadows'] || sun.z<=0)return;
    bakeSun(T,world,clusters,renderer,sun,runway);
    baked=true;
  };
  return update;
}
