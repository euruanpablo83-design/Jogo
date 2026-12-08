extends Node3D

var wander_time := 0.0
var direction := Vector3.ZERO
var speed := 0.65
var animation_player: AnimationPlayer
var last_animation := ""
var is_merchant: bool = false
var home_position: Vector3 = Vector3.ZERO

func _ready() -> void:
    add_to_group("village_npcs")
    wander_time = randf_range(1.0, 4.0)
    home_position = position
    animation_player = _find_animation_player(self)
    _play_animation("Idle")

func _process(delta: float) -> void:
    if is_merchant:
        direction = Vector3.ZERO
        _play_animation("Idle")
        return
    wander_time -= delta
    if wander_time <= 0.0:
        wander_time = randf_range(2.0, 5.0)
        var angle := randf_range(0.0, TAU)
        var home_offset := home_position - position
        home_offset.y = 0.0
        if home_offset.length() > 4.5:
            direction = home_offset.normalized()
        else:
            direction = Vector3(cos(angle), 0.0, sin(angle)) if randf() > 0.35 else Vector3.ZERO
    position += direction * speed * delta
    var ground_height := _terrain_height(position.x, position.z)
    position.y = lerpf(position.y, ground_height + 0.035, minf(1.0, delta * 12.0))
    if direction.length() > 0.1:
        rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), delta * 3.0)
        _play_animation("Walking_A")
    else:
        _play_animation("Idle")

func _terrain_height(x: float, z: float) -> float:
    var broad := sin(x * 0.075) * cos(z * 0.068) * 1.45
    var rolling := sin((x + z) * 0.15) * cos((x - z) * 0.13) * 0.42
    var detail := sin(x * 0.43 + z * 0.27) * 0.12
    return broad + rolling + detail

func _find_animation_player(node: Node) -> AnimationPlayer:
    if node is AnimationPlayer:
        return node as AnimationPlayer
    for child in node.get_children():
        var found := _find_animation_player(child)
        if found != null:
            return found
    return null

func _play_animation(preferred: String) -> void:
    if not is_instance_valid(animation_player):
        return
    var hints := [preferred.to_lower(), "running_a" if preferred == "Walking_A" else "idle"]
    for hint in hints:
        for clip in animation_player.get_animation_list():
            if String(clip).to_lower().contains(hint):
                if last_animation != String(clip):
                    animation_player.play(clip, 0.15)
                    last_animation = String(clip)
                return
