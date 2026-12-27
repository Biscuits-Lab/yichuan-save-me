extends SceneTree

var failures := 0
var checks := 0

func _initialize() -> void:
    call_deferred("check")

func verify(ok: bool, message: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        push_error(message)

func check() -> void:
    for level in ["duel"]:
        var scene: Node3D = load("res://stages/"+level+".tscn").instantiate()
        root.add_child(scene)
        await process_frame
        await physics_frame
        var space := scene.get_world_3d().direct_space_state
        var spawns: Array[Vector3] = scene.get("enemy_spawns").duplicate()
        var marks := scene.get_node("TrainingMarks")
        verify(spawns.size()==7 and marks.get_child_count()==7, "Expected 7 spawn points")
        for i in spawns.size():
            verify(marks.get_child(i).position.distance_to(spawns[i]) < .001, "Marker offset "+str(i))
        spawns.append(scene.get("player_spawn"))
        for p in spawns + [Vector3(-16,3.2,0),Vector3(16,1.6,0), Vector3(-16,1.6,10),Vector3(-16,1.6,-10), Vector3(16,.8,-5),Vector3(16,.8,12)]:
            var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*4.,p+Vector3.DOWN))
            verify(hit.has("position") and hit.position.distance_to(p)<.001 and hit.normal.y>.89, "Floor "+str(p)+" got "+str(hit))
        for p in [Vector3(21.,5.,0),Vector3(-21.,5.,0),Vector3(0,5.,28.),Vector3(0,5.,-28.)]:
            var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3.UP*5,p*1.20-Vector3.UP))
            verify(hit.has("position") and hit.position.distance_to(p)<.001, "Boundary "+str(p)+" got "+str(hit))
        scene.queue_free()
        await process_frame
        print(level," cumulative ",checks," checks. Failures ",failures)
    quit(1 if failures > 0 else 0)
