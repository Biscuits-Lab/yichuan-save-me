"""Bake the registered ImageGen scene paintings recorded in docs/tideward-scene-repaint/imagegen.json."""
from pathlib import Path
import hashlib
import json

import numpy as np
from PIL import Image, ImageFilter
from tideward_surface_materials import SurfaceMaterials

ROOT = Path(__file__).resolve().parents[1]
DOC = ROOT / "docs/tideward-scene-repaint"
OUT = ROOT / "assets/generated/tideward/map_kit/lighting_repaint"
RES = "res://" + OUT.relative_to(ROOT).as_posix() + "/"
SIMPLE_ROOMS = {"general_store", "inn_room", "archive_hall_daily", "chart_store", "relay_room", "desert_tent", "lighthouse_room"}
WET = {"forest", "coast", "press", "inner_press", "desert"}
WALLS = {"wall_wood", "wall_stone", "wall_cave"}
TREES = {"maple": 8, "orange_tree": 8, "cypress": 8, "palm": 10}
FLAT = {"bridge_deck", "boardwalk", "nest"} | WALLS
LANCZOS = Image.Resampling.LANCZOS


def dump(path, string):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(string, encoding="utf-8")


def save(img, name):
    path = OUT / name
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path)
    return RES + name


def panel_at(master, index, columns, rows, transparent):
    x, y = index % columns, index // columns
    if transparent:
        a = np.asarray(master.getchannel("A")) > 35
        def gaps(coverage, count):
            length = len(coverage)
            cuts = [0]
            for j in range(1, count):
                center = round(length*j/count)
                radius = round(length/count*.23)
                positions = np.arange(center-radius, center+radius+1)
                # A narrow, clear breathing space separates two independent sprites.
                score = np.convolve(coverage, np.ones(5)/5, mode="same")[positions]
                cuts.append(int(positions[np.argmin(score+abs(positions-center)*.012)]))
            return cuts+[length]
        yy = gaps(a.sum(axis=1), rows)
        xx = gaps(a[yy[y]:yy[y+1]].sum(axis=0), columns)
        return master.crop((xx[x], yy[y], xx[x+1], yy[y+1]))
    return master.crop((round(x * master.width / columns), round(y * master.height / rows),
                        round((x + 1) * master.width / columns), round((y + 1) * master.height / rows)))


def floor_bounds(image):
    rgb = np.asarray(image, dtype=np.float32)
    red, blue = rgb[:, :, 0], rgb[:, :, 2]
    warm = (red > blue + 3) & (red > 32)
    # Horizontal edges use the middle of the floor. Vertical edges skip the door recess.
    h, w = warm.shape
    xs = np.flatnonzero(warm[int(.56*h):int(.66*h)].mean(axis=0) > .64)
    ys = np.flatnonzero(warm[:, int(.26*w):int(.74*w)].mean(axis=1) > .62)
    if len(xs) and len(ys) and xs[-1]-xs[0] > .55*w and ys[-1]-ys[0] > .28*h:
        return (xs[0], ys[0], xs[-1]+1, ys[-1]+1)
    return None


def align_room(panel, original):
    orig_box, paint_box = floor_bounds(original), floor_bounds(panel)
    if not orig_box or not paint_box:
        return panel
    w,h = original.size
    ox = [0, orig_box[0], orig_box[2], w]
    oy = [0, orig_box[1], orig_box[3], h]
    px = [0, paint_box[0], paint_box[2], w]
    py = [0, paint_box[1], paint_box[3], h]
    aligned = panel.copy()
    for i in range(3):
        for j in range(3):
            if min(ox[i+1]-ox[i], oy[j+1]-oy[j], px[i+1]-px[i], py[j+1]-py[j]) < 1:
                continue
            tile = panel.crop((px[i],py[j],px[i+1],py[j+1]))
            aligned.paste(tile.resize((ox[i+1]-ox[i],oy[j+1]-oy[j]), LANCZOS),(ox[i],oy[j]))
    return aligned


def water(image):
    rgb=np.asarray(image,dtype=np.int16)
    r,g,b=rgb[:,:,0],rgb[:,:,1],rgb[:,:,2]
    return (g-r>12) & (b-r>6) & (b>=g-34)


def ground_panel(panel, original, area, road):
    original=original.convert("RGB")
    panel=panel.convert("RGB").resize(original.size,LANCZOS)
    if area in SIMPLE_ROOMS:
        panel=align_room(panel,original)
    w,h=original.size
    y,x=np.ogrid[:h,:w]
    distance=np.minimum(np.minimum(x,w-1-x),np.minimum(y,h-1-y)).astype(float)
    # Half-road crops meet across the short axis. Exterior pixels must agree with adjacent maps.
    if road:
        seam=np.abs((x-(w-1)/2) if w<h else (y-(h-1)/2))
        distance=np.minimum(distance,seam)
    mix=np.clip((distance-1)/(max(7,round(min(w,h)*.025))),0,1)
    mix=mix*mix*(3-2*mix)
    if area.removesuffix("_daily") in WET:
        # Retain the original land/water classification where a brush crossed a collision shore.
        diff=(water(original)!=water(panel)).astype("uint8")*255
        diff=Image.fromarray(diff).filter(ImageFilter.MedianFilter(5)).filter(ImageFilter.GaussianBlur(2))
        mix*=1-np.asarray(diff)/255
    return Image.composite(panel,original,Image.fromarray((mix*255).astype("uint8")))


def periodic_strip(image, size):
    # Middle section contains the masonry/boards without a painted vertical end.
    w,h=image.size
    part=image.crop((round(w*.12),0,round(w*.88),h)).resize(size,LANCZOS)
    pix=np.array(part,dtype=float)
    n=min(6,size[0]//6)
    # Shared edge has the same value and tangent on both sides.
    edge=(pix[:,0]+pix[:,-1])/2
    for k in range(n):
        weight=(1-k/n)**2
        pix[:,k]=pix[:,k]*(1-weight)+edge*weight
        pix[:,-1-k]=pix[:,-1-k]*(1-weight)+edge*weight
    return Image.fromarray(np.rint(pix).astype("uint8"))


def registered_sprite(tile, original, key):
    tile=tile.convert("RGBA")
    a=np.array(tile.getchannel("A"))
    # Ignore residual matte outside each actual cutout.
    a[a<14]=0
    a[a>244]=255
    tile.putalpha(Image.fromarray(a))
    # Use the visible envelope, dropping isolated antialias specks at the cell border.
    cols=np.flatnonzero((a>40).sum(axis=0)>=max(2,round(tile.height*.006)))
    rows=np.flatnonzero((a>40).sum(axis=1)>=max(2,round(tile.width*.006)))
    if not len(cols) or not len(rows):
        raise ValueError("Empty generated object "+key)
    trimmed=tile.crop((cols[0],rows[0],cols[-1]+1,rows[-1]+1))
    box=original.convert("RGBA").getchannel("A").point(lambda v: 255 if v >= 16 else 0).getbbox()
    w,h=box[2]-box[0],box[3]-box[1]
    sprite=Image.new("RGBA",original.size)
    built=periodic_strip(trimmed,(w,h)) if key in WALLS else trimmed.resize((w,h),LANCZOS)
    sprite.paste(built,box[:2])
    return sprite, [box[0],box[1],w,h]


def shadow_masks(sprite, box):
    x,y,w,h=box
    shape=sprite.getchannel("A").crop((x,y,x+w,y+h)).resize((124,124),LANCZOS)
    near=np.asarray(shape.filter(ImageFilter.GaussianBlur(.9)),dtype=float)
    far=np.asarray(shape.filter(ImageFilter.GaussianBlur(3.0)),dtype=float)
    depth=np.linspace(1,0,124)[:,None]
    cast=Image.fromarray(np.uint8((near*(1-depth)+far*depth)*(1-.34*depth)))
    alpha=np.asarray(shape)
    # A high canopy has no contact under its overhang. The lower contour locates each support.
    heights=np.max(np.where(alpha>48,np.arange(124)[:,None],-1),axis=0)
    support=np.clip((heights-103)/19,0,1)
    dy=(np.arange(24)[:,None]-13)/4.0
    contact=np.exp(-.5*dy*dy)*(support**1.35)[None,:]*255
    contact=Image.fromarray(np.uint8(contact)).filter(ImageFilter.GaussianBlur(1.2))
    return cast,contact


def wind_strip(sprite, key):
    count=TREES[key]
    w,h=sprite.size
    base=np.array(sprite)
    sheet=Image.new("RGBA",(w*count,h))
    for frame in range(count):
        phase=2*np.pi*frame/count
        moved=np.zeros_like(base)
        for y in range(h):
            raise_ratio=(1-y/max(1,h-1))**1.55
            offset=round((np.sin(phase)+.26*np.sin(phase*2+y/h))*raise_ratio*w*.017)
            start=max(0,-offset)
            end=min(w,w-offset)
            moved[y,start+offset:end+offset]=base[y,start:end]
        sheet.paste(Image.fromarray(moved),(frame*w,0))
    save(sheet,"wind/"+key+".png")


def main():
    surfaces=SurfaceMaterials()
    recipe=json.loads((DOC/"imagegen.json").read_text(encoding="utf-8"))
    grounds,roads,props,variants,sleeves={},{},{},{},{}
    wall_faces={}
    for group in recipe["sheets"].values():
        if group["kind"] != "inset":
            continue
        wall_file=ROOT/group["master"]
        if hashlib.sha256(wall_file.read_bytes()).hexdigest()!=group["sha256"]:
            raise ValueError("Changed ImageGen wall master "+str(wall_file))
        with Image.open(wall_file) as master:
            for i,item in enumerate(group["items"]):
                surface=panel_at(master,i,group["columns"],group["rows"],False)
                wall_faces[item["id"]]=(surface.convert("RGB").resize(tuple(item["size"]),LANCZOS),item["rect"])
    registered=[]
    total_props=sum(len(group["items"]) for group in recipe["sheets"].values() if group["kind"]=="prop")
    shadow_size=(8*128,((total_props+7)//8)*154)
    shadows=Image.new("RGBA",shadow_size)
    n=0
    for name,group in recipe["sheets"].items():
        if group["kind"]=="inset":
            continue
        master_file=ROOT/group["master"]
        if hashlib.sha256(master_file.read_bytes()).hexdigest()!=group["sha256"]:
            raise ValueError("Changed ImageGen master "+name)
        with Image.open(master_file) as master:
            if group["transparent"] and ("A" not in master.getbands() or master.getchannel("A").getextrema()[0]!=0):
                raise ValueError("Expected transparent RGBA "+name)
            for i,item in enumerate(group["items"]):
                key=item["id"]
                tile=panel_at(master,i,group["columns"],group["rows"],group["transparent"])
                reg=ROOT/item["registration"]
                if hashlib.sha256(reg.read_bytes()).hexdigest()!=item["sha256_original"]:
                    raise ValueError("Registration image changed: "+str(reg))
                original=Image.open(reg)
                resource=item["resource"]
                if group["kind"]=="prop":
                    image,box=registered_sprite(tile,original,key)
                    uri=save(image,"objects/"+key+".png")
                    sx=(n%8)*128+2
                    sy=(n//8)*154+2
                    n+=1
                    cast,contact=shadow_masks(image,box)
                    for alpha, yy in [(cast,sy),(contact,sy+128)]:
                        white=Image.new("RGBA",alpha.size,"white")
                        white.putalpha(alpha)
                        shadows.paste(white,(sx,yy))
                    spec=[uri,box,[sx,sy,124,124],[sx,sy+128,124,24],key not in FLAT]
                    if name=="mine-relief":
                        variants.setdefault(resource,[]).append(spec)
                    else:
                        props[resource]=spec
                    if key in TREES:
                        wind_strip(image,key)
                elif group["kind"]=="sleeve":
                    if item["quarter_turn"]:
                        tile=tile.transpose(Image.Transpose.ROTATE_270)
                    # Retain the native shore and the exact texels on all four join boundaries.
                    shore="coast" if "coast-" in key else ""
                    image=ground_panel(tile,original,shore,False).convert("RGBA")
                    image.putalpha(original.convert("RGBA").getchannel("A"))
                    uri=save(image,"roads/registered/"+key+".png")
                    sleeves.setdefault(item["atlas"],{})[item["digest"]]=uri
                else:
                    road=name.startswith("road-")
                    image=ground_panel(tile,original,key,road)
                    if key in wall_faces:
                        face,rect=wall_faces[key]
                        image.paste(face,(rect[0],rect[1]))
                    if road:
                        uri=save(image,"roads/"+key+".png")
                        roads[resource]=uri
                    else:
                        area=key.removesuffix("_daily")
                        if key in surfaces.zones["fields"]:
                            image=surfaces.paint("fields",key,image,(0,0,768,512))
                        if not resource:
                            resource="@coast_b01"
                        if "/painted/ground/" in resource:
                            filename="painted/ground/"+area+".png"
                        elif "/fogfir_g1_r02/" in resource:
                            filename="fogfir_g1_r02/forest-ground-r02.png"
                        else:
                            filename="ground/"+key+".png"
                        uri=save(image,("daily/" if key.endswith("_daily") else "registered/")+filename)
                        grounds.setdefault(area,{})[resource]=uri
                target=ROOT/uri.removeprefix("res://")
                registered.append({"id":key,"group":name,"cell":i,"resource":uri,"size":list(image.size),"sha256":hashlib.sha256(target.read_bytes()).hexdigest()})
                original.close()
    save(shadows,"shadow_masks.png")
    constants={"GROUNDS":grounds,"ROADS":roads,"PROPS":props,"VARIANTS":variants,"SLEEVES":sleeves}
    catalog="extends RefCounted\n\n# Generated by tools/bake_tideward_scene_repaint.py from the registered artwork.\n"
    for key,entries in constants.items():
        catalog+="\nconst "+key+" := "+json.dumps(entries,indent="\t",ensure_ascii=False)+"\n"
    dump(OUT/"catalog.gd",catalog)
    dump(DOC/"assets.json",json.dumps(registered,ensure_ascii=False,indent=2)+"\n")
    print(f"{len(registered)} registered paintings, {n} object masks, {len(roads)} road pairs.")


if __name__=="__main__":
    main()
