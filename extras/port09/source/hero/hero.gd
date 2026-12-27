extends Node3D

## Matches the 60 Hz combat timeline. Translation and turning belong to the pawn.
const INK := preload("res://hero/ink.gdshader")
const CONTOUR := preload("res://hero/contour.gdshader")
const LOOPS := ["Guard", "Run", "Walk"]
@onready var player: AnimationPlayer = $Model/AnimationPlayer
@onready var skeleton: Skeleton3D = $Model/Skeleton3D
@onready var body: MeshInstance3D = $Model/Skeleton3D/FistMesh
var move_name: String = ""
var _frozen: bool = false
var _rate: float = 1.0
var pace:float=1.0
var _paints: Array[ShaderMaterial] = []
var _flash: float = 0.0

func _ready() -> void:
    for name_id in LOOPS:
        player.get_animation(name_id).loop_mode = Animation.LOOP_LINEAR
    var contour := ShaderMaterial.new()
    contour.shader = CONTOUR
    for i in range(body.mesh.get_surface_count()):
        var paint := ShaderMaterial.new()
        paint.shader = INK
        paint.set_shader_parameter("slot", i)
        paint.set_shader_parameter("sheet",body.mesh.surface_get_material(i).albedo_texture)
        if i != 6:
            paint.next_pass = contour
        _paints.append(paint)
        body.set_surface_override_material(i, paint)
    # Extend beyond the reference mesh for dive kicks and lunges.
    body.extra_cull_margin = 1.35
    play_move("Guard", 0.0)
    player.advance(0.0)
    set_process(false)

func play_move(move: String, blend: float = 0.05, speed: float = 1.0) -> void:
    if not player.has_animation(move):
        push_warning("Unknown 毅川揍我 move " + move)
        return
    _rate = speed
    player.speed_scale = 0.0 if _frozen else _rate*pace
    if move_name == move and move in LOOPS and player.is_playing():
        return
    if move_name == move and player.is_playing():
        player.seek(0.0, true)
    move_name = move
    player.play(move, maxf(0.0, blend))
    if move == "Hit":
        _flash = 0.46
        set_process(true)

func set_frozen(value: bool) -> void:
    _frozen = value
    player.speed_scale = 0.0 if value else _rate*pace

func set_pace(rate:float) -> void:
    pace=rate
    player.speed_scale=0. if _frozen else _rate*pace

func seek_frame(frame: float) -> void:
    if player.current_animation != &"":
        player.seek(clampf(frame / 60.0, 0.0, player.current_animation_length), true)

func point(bone: String) -> Vector3:
    var idx := skeleton.find_bone(bone)
    if idx < 0:
        return global_position + Vector3.UP
    return skeleton.global_transform * skeleton.get_bone_global_pose(idx).origin

func _process(delta: float) -> void:
    _flash = maxf(0.0, _flash - 5.8 * delta)
    for mat in _paints:
        mat.set_shader_parameter("hit_tint", _flash)
    if _flash <= 0.0:
        set_process(false)
