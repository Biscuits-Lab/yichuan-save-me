extends Node3D
## Local origin is at the feet; local forward is -Z. Airborne motion belongs
## to the owning enemy, while collapse and get-up are fully skeletal.
const SKIN_SHADER := preload("res://monster/pigment.gdshader")
const EDGE_SHADER := preload("res://monster/edge.gdshader")
const BODY := preload("res://monster/T_MonsterA_Body.png")
const MASK := preload("res://monster/T_MonsterA_Mask.png")
const BRUSH := preload("res://monster/T_MonsterA_Brush.png")
const ECHO := preload("res://monster/occlusion.gdshader")
static var _occluded:ShaderMaterial
var ghosted:=false
var rank:=0
static var _phases:Array=[]
static var _surfaces: Array[ShaderMaterial] = []
@onready var player: AnimationPlayer = $Rig/AnimationPlayer
@onready var skeleton: Skeleton3D = $Rig/Armature/Skeleton3D
@onready var body: MeshInstance3D = $Rig/Armature/Skeleton3D/Body

func _ready() -> void:
    if _surfaces.is_empty():
        _occluded=ShaderMaterial.new()
        _occluded.shader=ECHO
        var edge := ShaderMaterial.new()
        edge.shader = EDGE_SHADER
        for index in 3:
            var material := ShaderMaterial.new()
            material.shader = SKIN_SHADER
            material.set_shader_parameter(&"surface",index)
            material.set_shader_parameter(&"pigment",MASK if index == 1 else BODY)
            material.set_shader_parameter(&"dry_brush",BRUSH)
            if index < 2:
                material.next_pass = edge
            _surfaces.append(material)
    for slot in 3:
        body.set_surface_override_material(slot,_surfaces[slot])
    body.extra_cull_margin = 1.9
    for move in [&"Idle",&"Run"]:
        player.get_animation(move).loop_mode = Animation.LOOP_LINEAR
    play_move("Idle",0.0)

func point(bone: StringName) -> Vector3:
    var idx := skeleton.find_bone(bone)
    if idx < 0:
        return global_position
    return skeleton.global_transform * skeleton.get_bone_global_pose(idx).origin

func play_move(move:String, blend:float = 0.05, speed:float = 1.0) -> void:
    var clip := StringName(move)
    if not player.has_animation(clip):
        push_warning("Monster A has no clip named " + move)
        return
    if player.current_animation == clip and player.is_playing():
        if clip in [&"Idle", &"Run"]:
            return
        player.seek(0.0,true)
    player.play(clip, maxf(blend,0.0),speed)
    player.advance(0.0)

func set_frozen(value:bool) -> void:
    player.speed_scale = 0.0 if value else 1.0

func redline(frenzy:bool) -> void:
    # Materials are shared within the same phase, never with the regular crowd.
    if _phases.is_empty():
        for state in [1,2]:
            var materials:Array[ShaderMaterial]=[]
            for index in 3:
                var local:ShaderMaterial=_surfaces[index].duplicate()
                local.set_shader_parameter("phase",state)
                materials.append(local)
            _phases.append(materials)
    rank=2 if frenzy else 1
    refresh_appearance()

func silhouette(enable:bool) -> void:
    if ghosted==enable:return
    ghosted=enable
    refresh_appearance()

func refresh_appearance() -> void:
    for index in 3:
        var normal:ShaderMaterial=_surfaces[index] if rank==0 else _phases[rank-1][index]
        body.set_surface_override_material(index,_occluded if ghosted else normal)
