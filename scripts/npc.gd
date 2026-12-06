extends Node3D

var wander_time := 0.0
var direction := Vector3.ZERO
var speed := 0.65

func _ready() -> void:
    add_to_group("village_npcs")
    wander_time = randf_range(1.0, 4.0)

func _process(delta: float) -> void:
    wander_time -= delta
    if wander_time <= 0.0:
        wander_time = randf_range(2.0, 5.0)
        var angle := randf_range(0.0, TAU)
        direction = Vector3(cos(angle), 0.0, sin(angle)) if randf() > 0.35 else Vector3.ZERO
    position += direction * speed * delta
    if direction.length() > 0.1:
        rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), delta * 3.0)
