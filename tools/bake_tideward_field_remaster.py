"""Register field paintings with their traced paths, native scenery, saves, and atlas leaves."""
from __future__ import annotations
import argparse
import json
import re
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter
from bake_tideward_plain_pilot import curves, corridor
from bake_tideward_scene_repaint import shadow_masks

ROOT = Path(__file__).resolve().parents[1]
DOC = ROOT / "docs/tideward-field-remaster"
ART = ROOT / "assets/generated/tideward/map_kit/field_remaster"
SCENES = ROOT / "scenes/tideward/maps"
BOOK = ROOT / "scripts/tideward_expedition_content.gd"
RES = "res://assets/generated/tideward/map_kit/field_remaster/"
MASTER = DOC / "masters"
PLAN = json.loads((DOC / "layout.json").read_text("utf8"))
OLD = json.loads((DOC / "previous-floor.json").read_text("utf8"))
MIRRORS = {"inner_relay","inner_press"}
LANCZOS = Image.Resampling.LANCZOS
EXTRA = {"GrannySeeds","GrannyFerry","MarketStall","QuietBoat","AfterLamp","Choir","Technician"}

def records(source, name):
    return json.loads(re.search(r'^const '+name+r' := (.*?)(?=^const |\Z)', source, re.M|re.S)[1])

def update_constant(source, name, value):
    return re.sub(r'(^const '+name+r' := )(.*?)(?=^const |\Z)',lambda m:m[1]+json.dumps(value,ensure_ascii=False,indent='\t')+'\n\n',source,count=1,flags=re.M|re.S)

def dims(key):
    return np.array((768,512) if key in MIRRORS else (1088,608))

def positions(key):
    return {n: np.rint(np.array(xy)*dims(key)/100).astype(int) for n,xy in PLAN[key]['nodes'].items()}

def xy(p):
    return ', '.join(f'{v:.2f}'.removesuffix('.00') for v in p)

def waypoint(key, nodes):
    if key in MIRRORS: return nodes['q'] + np.array([0,-26])
    # Keep the entry and the save interaction individually targetable.
    first=nodes['0']
    second=nodes[PLAN[key]['paths'][0]['via'][1]]
    step=(second-first)/np.linalg.norm(second-first)
    normal=np.array([-step[1],step[0]])
    return np.rint(first+step*21+normal*24).astype(int)

def geometry(key):
    plan=PLAN[key]
    nodes=positions(key)
    rails,lines=[],[]
    for index,route in enumerate(plan['paths']):
        names=route['via']
        base=route.get('width',(47 if index==0 else 35) if key not in MIRRORS else (49 if index==0 else 37))
        widths=[base*(1.10 if i in (0,len(names)-1) else (.93,1.12,.86,1.04)[i%4]) for i in range(len(names))]
        line=curves([[*nodes[n],w] for n,w in zip(names,widths)])
        lines.append(line)
        if 'gate' in route:
            # The threshold belongs to one branch, well beyond its shared junction.
            pair=route.get('threshold',names[-2:])
            mid=nodes[pair[0]]*.49+nodes[pair[1]]*.51
            i=int(np.clip(np.argmin(np.linalg.norm(line[:,:2]-mid,axis=1)),1,len(line)-2))
            near=line[i+1,:2]-line[i-1,:2]
            normal=np.array([-near[1],near[0]])/max(1,np.linalg.norm(near))*(line[i,2]/2+12)
            rails.append([route['gate'],*[np.rint(line[i,:2]+v*normal).astype(int).tolist() for v in (1,-1)]])
    wp=waypoint(key,nodes)
    if key not in MIRRORS:
        lines.append(curves([[*nodes['0'],52],[*(wp+np.array([0,18])),51]]))
    return nodes,lines,rails,wp

def circle(point,radius):
    angle=np.linspace(0,np.pi*2,20,endpoint=False)
    return point + np.column_stack([np.cos(angle),np.sin(angle)])*radius

def polygons(key,nodes,lines,wp):
    # Overlapping short convex sweeps keep the inside of a tight hairpin continuous.
    parts=[]
    for line in lines:
        for i in range(0,len(line)-1,8):
            segment=line[i:min(i+9,len(line))]
            parts.append(corridor(segment))
    pins = [n for n in nodes if n.isdigit() or n in ('P','N','H')]
    if key in MIRRORS: pins=list(nodes)
    parts.extend(circle(nodes[n],28 if n!='0' else 35) for n in pins)
    parts.append(circle(wp+[0,9],34))
    # Core apertures abut the independently authored road joins on both mirror maps.
    if key in MIRRORS:
        parts.append(corridor(curves([[0,256 if key=='inner_relay' else 277,38],[*nodes['w'],43],[*nodes['a'],45]])))
        if key=='inner_relay': parts.append(corridor(curves([[*nodes['g'],46],[768,256,43]])))
    return parts

def sprite_data(key):
    sheet=MASTER/(key+'-cutouts.png')
    if not sheet.exists(): sheet=MASTER/(key+'-props.png')
    image=Image.open(sheet).convert('RGBA')
    width,height=image.size
    sprites=[]
    for i in range(4):
        x,y=(i%2)*width//2,(i//2)*height//2
        piece=image.crop((x,y,(i%2+1)*width//2,(i//2+1)*height//2))
        rgba=np.array(piece); alpha=rgba[:,:,3]
        if np.mean(alpha<24)<.12:
            raise ValueError(f'{key} prop {i}: insufficient transparency')
        alpha[alpha<26]=0
        piece=Image.fromarray(rgba); bounds=piece.getchannel('A').getbbox()
        if bounds is None: raise ValueError(f'Empty prop {key}/{i}')
        piece=piece.crop(bounds)
        h=PLAN[key]['props'][i]['height']
        piece.thumbnail((370,round(h*1.5)),LANCZOS)
        piece.save(ART/f'{key}-prop{i}.png',optimize=True)
        sprites.append(piece)
    return sprites

def marker_foot(key,index,nodes,lines):
    spec=PLAN[key]['props'][index]
    pin=nodes[spec['node']]
    if 'offset' in spec: return pin+np.array(spec['offset'])
    # Put the solid foot on the shoulder, with a clear approach from the trail.
    candidates=[(-12,-21),(15,-21),(-21,-17),(23,-15),(0,-26),(-28,1),(28,-2)]
    visible=np.vstack([line[:,:2] for line in lines])
    score=lambda p: float(np.min(np.linalg.norm(visible-(pin+p),axis=1))) - .12*abs(p[0])
    return pin+max(candidates,key=score)

def ground(key):
    size=tuple((dims(key)*1.5).astype(int))
    image=Image.open(MASTER/(key+'-terrain.png')).convert('RGB').resize(size,LANCZOS)
    return image

def str_node(name,kind,parent,props):
    return '[node name="'+name+'" type="'+kind+'" parent="'+parent+'"]\n'+'\n'.join(props)

def scenery(key,nodes,lines,sprites):
    shadow=Image.new('RGBA',(256,512)); sections=[]; placed=[]
    for i,sprite in enumerate(sprites):
        spec=PLAN[key]['props'][i]; h=spec['height']; width,height=sprite.size
        x,y=marker_foot(key,i,nodes,lines)
        scale=h/height; w=width*scale
        base_name = 'LowTideMarket' if key=='C' and i==2 else 'Field'+str(i)
        vx,vy=.40*h,-.22*h; depth=max(3,h*.10); left=x-w*.5
        for mask,offset in zip(shadow_masks(sprite,(0,0,width,height)),(0,128)):
            tinted=Image.new('RGBA',mask.size,'white'); tinted.putalpha(mask)
            shadow.paste(tinted,(offset,i*128))
        for label,axes,origin,region,tint in [
            ('Cast',(w/124,0,-vx/124,-vy/124),(left+vx,y+vy),(0,i*128,124,124),(.15,.17,.19,.36)),
            ('Foot',(w/124,0,0,depth/24),(left,y-depth*.55),(128,i*128,124,24),(.12,.11,.12,.54))]:
            sections.append(str_node(base_name+label,'Sprite2D','Elements',[
                'transform = Transform2D('+', '.join(f'{v:.6f}' for v in (*axes,*origin))+')',
                'texture = ExtResource("rem_shadow")','centered = false','region_enabled = true','region_rect = Rect2('+xy(region)+')',
                'modulate = Color('+xy(tint)+')','script = ExtResource("element")','draw_order = 0']))
        anchor=np.array((width*.5,height*.96))
        props=['position = Vector2('+xy((x,y))+')',f'scale = Vector2({scale:.7f}, {scale:.7f})',f'texture = ExtResource("rem_{i}")',
               'centered = false','offset = Vector2('+xy(-anchor)+')','script = ExtResource("element")']
        radius=min(14,w*.25)/scale
        props += ['passage = 2',f'footprints = Array[PackedVector2Array]([PackedVector2Array({-radius:.2f}, -2, 0, -6, {radius:.2f}, -2, {radius:.2f}, 2, {-radius:.2f}, 2)])']
        if key in MIRRORS:
            site=({'inner_relay':{0:'inner_tower',2:'inner_valve'},'inner_press':{0:'inner_print'}}[key]).get(i)
            if site:
                props += ['site_id = "'+site+'"','site_offset = Vector2('+xy((nodes[spec['node']]-[x,y])/scale)+')']
        sections.append(str_node(base_name if base_name=='LowTideMarket' else 'FieldLandmark'+str(i),'Sprite2D','Elements',props))
        placed.append((sprite,x,y,w,h))
    shadow.save(ART/f'{key}-shadows.png',optimize=True)
    return sections,placed

def replace_position(section,point):
    return re.sub(r'(?m)^position = Vector2\(.*?\)$','position = Vector2('+xy(point)+')',section,count=1)

def make_scene(key,nodes,lines,wp,objects,shapes):
    file=SCENES/(key+'.tscn'); txt=file.read_text('utf-8-sig')
    header,*sections=re.split(r'\n(?=\[node )',txt)
    header=re.sub(r'(?m)^\[ext_resource[^\n]* id="rem_[^"]+"\]\s*','',header)
    header=re.sub(r'(\[ext_resource type="Texture2D" path=")[^"]+(" id="ground"\])',r'\g<1>'+RES+key+'-terrain.webp'+r'\2',header)
    header+='\n'+'\n'.join([f'[ext_resource type="Texture2D" path="{RES}{key}-prop{i}.png" id="rem_{i}"]' for i in range(4)]+[f'[ext_resource type="Texture2D" path="{RES}{key}-shadows.png" id="rem_shadow"]'])
    kept=[]
    for section in sections:
        m=re.match(r'\[node name="([^"]+)".*?\]',section); name=m[1]; first=m[0]
        if 'parent="Walkable"' in first or name.startswith('LowTideMarket') or re.match(r'Field(Landmark|[0-3](Cast|Foot))',name): continue
        if key not in MIRRORS and re.match(r'(Landmark|Detail)\d+',name): continue
        if key=='inner_relay' and name in ['OldRelayCabin','BypassValve','OldRelayTower']:continue
        if key=='inner_press' and name=='PrintingPress':continue
        if name=='Ground':
            section=re.sub(r'(?m)^scale = .*\n?','',section)
            section=section.rstrip()+'\nscale = Vector2(0.66666667, 0.66666667)\n'
        if name=='Waypoint': section=replace_position(section,wp)
        if name.startswith('NPC') and key not in MIRRORS:
            suffix=name[3+len(key):]
            if suffix in nodes: section=replace_position(section,nodes[suffix]+np.array([12,-5]))
        if name in EXTRA and key not in MIRRORS:
            # Save the original anchor association; rebakes do not infer it again from an updated position.
            suffix=PLAN[key].get('extra_nodes',{}).get(name)
            if suffix in nodes: section=replace_position(section,nodes[suffix]+np.array([24,-12]))
        if name in ('RelayMirror','WorkroomMirror'):
            scale=np.fromstring(re.search(r'scale = Vector2\(([^)]+)',section)[1],sep=',')
            section=replace_position(section,nodes['m']+np.array([0,-24]))
            section=re.sub(r'(?m)^site_offset = Vector2\(.*?\)$','site_offset = Vector2('+xy(np.array([0,24])/scale)+')',section)
        kept.append(section.rstrip())
        if name=='Walkable':
            kept.extend(str_node(f'FieldFloor{i}','Polygon2D','Walkable',[
                'visible = false','polygon = PackedVector2Array('+xy(poly.flatten())+')']) for i,poly in enumerate(shapes))
    kept.extend(objects); body='\n\n'.join(kept)
    header='\n'.join(l for l in header.splitlines() if not l.startswith('[ext_resource') or 'ExtResource("'+l.split('id="')[-1].split('"')[0]+'")' in body)
    header=re.sub(r'load_steps=\d+',f'load_steps={header.count("[ext_resource")+1}',header)
    file.write_text(header.strip()+'\n\n'+body+'\n',encoding='utf8',newline='\n')



def detail_ratio(image):
    luminance=image.convert('L')
    source=np.asarray(luminance,dtype=float)
    fine=np.abs(source-np.asarray(luminance.filter(ImageFilter.GaussianBlur(1.0)),dtype=float))
    structure=np.abs(source-np.asarray(luminance.filter(ImageFilter.GaussianBlur(3.5)),dtype=float))
    ratios=[]
    for y in range(0,image.height-64,80):
        for x in range(0,image.width-64,80):
            a=fine[y:y+64,x:x+64]; b=structure[y:y+64,x:x+64]
            if b.mean()>2.5: ratios.append(a.mean()/b.mean())
    return float(np.median(ratios))

def match_texels(image, target):
    # Compare local, contrast-normalized high-frequency energy at the same world scale.
    before=detail_ratio(image)
    # Brush together small fluctuations on material flats, retain high-contrast edges.
    unsoft=np.asarray(image,dtype=np.float32)
    soft=np.asarray(image.filter(ImageFilter.GaussianBlur(.72)),dtype=np.float32)
    delta=np.max(np.abs(unsoft-soft),axis=2,keepdims=True)
    coverage=.33*np.clip(1.0-delta/16.0,0.0,1.0)
    image=Image.fromarray(np.uint8(np.clip(unsoft*(1.-coverage)+soft*coverage,0,255)))
    best=image; measured=detail_ratio(image); scale=1.0
    if measured>target+.009:
        for scale in (.92,.84,.76,.68,.60,.53,.47):
            effective=tuple(round(v*scale) for v in image.size)
            best=image.resize(effective,LANCZOS).resize(image.size,Image.Resampling.BICUBIC)
            measured=detail_ratio(best)
            if measured<=target+.009: break
    return best,[round(v,4) for v in (before,measured,scale)]

def survey(key,base,placed):
    size=dims(key); image=base.convert('RGBA')
    for sprite,x,y,w,h in sorted(placed,key=lambda p:p[2]):
        sprite=sprite.resize((max(1,round(1.5*w)),max(1,round(1.5*h))),LANCZOS)
        image.alpha_composite(sprite,(round(x*1.5-sprite.width*.5),round(y*1.5-sprite.height*.96)))
    # The native handheld chart letterboxes the exploration area into its own surveyed bounds.
    if key in MIRRORS:
        left=176
        right=176 if key=='inner_relay' else 0
        frame=Image.new('RGB',(round((size[0]+left+right)*1.5),image.height),'#d8cbb6')
        frame.paste(image,(round(left*1.5),0))
        # Place the native road join artworks from the map on the approach margins.
        source=(SCENES/(key+'.tscn')).read_text('utf8')
        refs=dict((id_,path) for path,id_ in re.findall(r'path="res://([^"]+)" id="([^"]+)"',source))
        for section in source.split('\n[node ')[1:]:
            if 'parent="Roads"' not in section.split('\n')[0]:continue
            pose=np.fromstring(re.search(r'position = Vector2\(([^)]+)',section)[1],sep=',')
            art=Image.open(ROOT/refs[re.search(r'texture = ExtResource\("([^"]+)',section)[1]]).convert('RGBA')
            scale_match=re.search(r'scale = Vector2\(([^)]+)',section)
            art_scale=np.fromstring(scale_match[1],sep=',') if scale_match else np.ones(2)
            art=art.resize(tuple(np.rint(np.array(art.size)*art_scale*1.5).astype(int)),LANCZOS)
            frame.paste(art,tuple(np.rint((pose+[left,0])*1.5).astype(int)),art)
    else:
        frame=Image.new('RGB',(image.width,round(image.width/1.5)),'#dbcdb3')
        frame.paste(image,(0,(frame.height-image.height)//2))
    frame.resize((960,640),LANCZOS).save(DOC/'surveys'/(key+'.jpg'),quality=91)

def register_metadata(keys):
    source=BOOK.read_text('utf8'); maps=records(source,'MAPS'); sites=records(source,'SITES')
    world_path=ROOT/'scripts/tideward_world.gd'; world=world_path.read_text('utf8')
    for key in keys:
        nodes,_,rails,wp=geometry(key)
        if key in MIRRORS:
            symbol='Inner.RELAY' if key=='inner_relay' else 'Inner.PRESS'
            world=re.sub(r'('+re.escape(symbol)+r': Vector2\()[^)]*(\))',lambda m:m[1]+xy(wp)+m[2],world,count=1)
            continue
        maps[key]['barriers']=rails; maps[key]['waypoint']=list(map(int,wp))
        for name in sites[key]: sites[key][name]['xy']=nodes[name[len(key):]].tolist()
        world=re.sub(r'("'+key+r'": Vector2\()[^)]*(\))',lambda m:m[1]+xy(wp)+m[2],world,count=1)
    world_path.write_text(world,encoding='utf8',newline='\n')
    source=update_constant(source,'MAPS',maps); source=update_constant(source,'SITES',sites)
    BOOK.write_text(source.rstrip()+'\n',encoding='utf8',newline='\n')

def write_legacy():
    lines=['# Old floor polygons and landmark positions used only when reading pre-remaster saves.','extends RefCounted','','const MAPS := {']
    for key,record in OLD.items():
        floors=', '.join('['+', '.join('Vector2('+xy(p)+')' for p in np.array(shape).reshape(-1,2))+']' for shape in record['floor'])
        ids=list(record['sites'])+['waypoint']; pts=list(record['sites'].values())+[record['waypoint']]
        lines.extend([f'	"{key}": {{','		"floor": ['+floors+'],','		"ids": '+json.dumps(ids)+',','		"sites": ['+', '.join('Vector2('+xy(p)+')' for p in pts)+'],','	},'])
    lines.extend(['}',''])
    (ART/'previous_floor.gd').write_text('\n'.join(lines),encoding='utf8')

def bake(keys):
    ART.mkdir(parents=True,exist_ok=True); (DOC/'surveys').mkdir(exist_ok=True)
    ref=detail_ratio(Image.open(DOC/'texel-reference.webp'))
    density_path=DOC/'texel-density.json'
    density=json.loads(density_path.read_text('utf8')) if density_path.exists() else {'reference':round(ref,4),'world_texels':1.5,'maps':{}}
    for key in keys:
        nodes,lines,_,wp=geometry(key); base=ground(key)
        base,density['maps'][key]=match_texels(base,ref)
        base.save(ART/(key+'-terrain.webp'),quality=94,method=4)
        sprites=sprite_data(key)
        objects,placed=scenery(key,nodes,lines,sprites)
        make_scene(key,nodes,lines,wp,objects,polygons(key,nodes,lines,wp))
        survey(key,base,placed)
        if key=='C':
            high=Image.open(MASTER/'C_high-terrain.png').convert('RGB').resize(base.size,LANCZOS)
            high,density['maps']['C_high']=match_texels(high,ref)
            high.save(ART/'C_high-terrain.webp',quality=94,method=4)
            survey(key,high,[p for i,p in enumerate(placed) if i!=2])
            (DOC/'surveys'/'C.jpg').replace(DOC/'surveys'/'C_high.jpg')
            survey(key,base,placed)
        print(key, density['maps'][key], flush=True)
    density_path.write_text(json.dumps(density,indent=2)+'\n',encoding='utf8')
    register_metadata(keys); write_legacy()

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("ids",nargs="*")
    args=parser.parse_args()
    bake(args.ids or list(PLAN))

if __name__=='__main__': main()

