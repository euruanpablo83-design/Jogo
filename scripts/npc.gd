extends CharacterBody3D

const AnimationHelper = preload("res://scripts/animation_helper.gd")

var wander_time := 0.0
var direction := Vector3.ZERO
var speed := 0.65
var animation_player: AnimationPlayer
var animation_clip_cache: Dictionary = {}
var last_animation := ""
var is_merchant: bool = false
var home_position: Vector3 = Vector3.ZERO
var model_height: float = 1.65

func _ready() -> void:
    floor_snap_length = 0.45
    floor_max_angle = deg_to_rad(55.0)
    collision_layer = 2
    collision_mask = 1
    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.28
    capsule.height = maxf(model_height, 0.56)
    collision.shape = capsule
    collision.position.y = capsule.height * 0.5
    add_child(collision)

    add_to_group("village_npcs")
    wander_time = randf_range(1.0, 4.0)
    home_position = global_position
    animation_player = _find_animation_player(self)
    if is_instance_valid(animation_player):
        AnimationHelper.make_animation_resources_local(animation_player)
    _play_animation("Idle")

func _physics_process(delta: float) -> void:
    if is_merchant:
        direction = Vector3.ZERO
    else:
        wander_time -= delta
        if wander_time <= 0.0:
            wander_time = randf_range(2.0, 5.0)
            var angle := randf_range(0.0, TAU)
            var home_offset := home_position - global_position
            home_offset.y = 0.0
            if home_offset.length() > 4.5:
                direction = home_offset.normalized()
            else:
                direction = Vector3(cos(angle), 0.0, sin(angle)) if randf() > 0.35 else Vector3.ZERO

    velocity.x = direction.x * speed
    velocity.z = direction.z * speed
    if not is_on_floor():
        velocity.y -= 24.0 * delta
    else:
        velocity.y = 0.0
    move_and_slide()

    if direction.length() > 0.1:
        rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), delta * 3.0)
        _play_animation("Walking_A", clampf(speed / 0.85, 0.75, 1.2))
    else:
        _play_animation("Idle")

func _find_animation_player(node: Node) -> AnimationPlayer:
    if node is AnimationPlayer:
        return node as AnimationPlayer
    for child in node.get_children():
        var found := _find_animation_player(child)
        if found != null:
            return found
    return null

func _play_animation(preferred: String, playback_speed: float = 1.0) -> void:
    if not is_instance_valid(animation_player):
        return
    var action := "idle" if preferred.to_lower().contains("idle") else "walk"
    if not animation_clip_cache.has(action):
        var hints: Array = [preferred.to_lower(), "running_a" if action == "walk" else "idle"]
        animation_clip_cache[action] = AnimationHelper.find_clip(animation_player, hints)
    var chosen := StringName(animation_clip_cache.get(action, ""))
    if AnimationHelper.play_clip(animation_player, chosen, true, 0.18, playback_speed):
        last_animation = String(chosen)
