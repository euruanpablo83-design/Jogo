extends CharacterBody3D
class_name EldoriaEnemy

const LootScript = preload("res://scripts/loot_system.gd")

signal defeated_signal(enemy: Node3D)

@export var max_health: int = 50
@export var move_speed: float = 2.0
@export var damage: int = 8
@export var experience_reward: int = 35

var health: int = 50
var attack_timer: float = 0.0
var defeated: bool = false
var player: Node3D
var body_visual: Node3D
var body_material: StandardMaterial3D
var attack_busy: bool = false
var anim_time: float = 0.0
@export var model_path: String = "res://assets/creatures/minion-a01.glb"
var model_instance: Node3D
var animation_player: AnimationPlayer
var using_imported_model: bool = false

func _ready() -> void:
    floor_snap_length = 0.85
    floor_max_angle = deg_to_rad(55.0)
    health = max_health
    add_to_group("enemies")
    player = get_tree().get_first_node_in_group("player")
    _build_enemy()
    _play_model_animation("idle")

func _physics_process(delta: float) -> void:
    if defeated:
        return
    anim_time += delta
    attack_timer = maxf(0.0, attack_timer - delta)
    if not is_instance_valid(player):
        player = get_tree().get_first_node_in_group("player")
        return
    var offset := player.global_position - global_position
    offset.y = 0.0
    var distance := offset.length()
    if distance > 1.35 and distance < 26.0 and not attack_busy:
        var direction := offset.normalized()
        velocity.x = direction.x * move_speed
        velocity.z = direction.z * move_speed
        rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), delta * 8.0)
        if using_imported_model:
            _play_model_animation("walk")
        else:
            body_visual.position.y = absf(sin(anim_time * 9.0)) * 0.035
    else:
        velocity.x = move_toward(velocity.x, 0.0, move_speed * 4.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, move_speed * 4.0 * delta)
        if using_imported_model:
            if not attack_busy:
                _play_model_animation("idle")
        else:
            body_visual.position.y = absf(sin(anim_time * 2.0)) * 0.012
    if distance <= 1.65 and attack_timer <= 0.0 and not attack_busy:
        _perform_attack()
    if not is_on_floor():
        velocity.y -= 24.0 * delta
    else:
        velocity.y = 0.0
    move_and_slide()

func _perform_attack() -> void:
    attack_timer = 1.45
    attack_busy = true
    if using_imported_model:
        _play_model_animation("attack", false)
    var slash := create_tween()
    slash.tween_property(body_visual, "rotation:z", -0.35, 0.16)
    slash.tween_property(body_visual, "rotation:z", 0.28, 0.12)
    slash.tween_callback(func():
        if is_instance_valid(player) and global_position.distance_to(player.global_position) <= 1.9 and player.has_method("take_damage"):
            player.take_damage(damage)
    )
    slash.tween_property(body_visual, "rotation:z", 0.0, 0.2)
    slash.tween_callback(func(): attack_busy = false)

func take_damage(amount: int, attacker_position: Vector3 = Vector3.ZERO) -> void:
    if defeated:
        return
    health -= amount
    if attacker_position != Vector3.ZERO:
        var push := (global_position - attacker_position).normalized()
        global_position += push * 0.28
    if using_imported_model and is_instance_valid(model_instance):
        _play_model_animation("hit", false)
        var flash := create_tween()
        flash.tween_property(model_instance, "modulate", Color(1.0, 0.35, 0.28), 0.06)
        flash.tween_property(model_instance, "modulate", Color.WHITE, 0.2)
    elif is_instance_valid(body_material):
        var flash := create_tween()
        flash.tween_property(body_material, "albedo_color", Color(1.0, 0.25, 0.16), 0.06)
        flash.tween_property(body_material, "albedo_color", Color(0.30, 0.48, 0.20), 0.2)
    if health <= 0:
        defeated = true
        var hero := get_tree().get_first_node_in_group("player")
        if is_instance_valid(hero) and hero.has_method("gain_experience"):
            hero.gain_experience(experience_reward)
        defeated_signal.emit(self)
        if is_instance_valid(hero) and hero.has_method("receive_loot"):
            var drop: Dictionary = LootScript.roll_enemy_drop(model_path)
            hero.receive_loot(drop)
        if using_imported_model:
            _play_model_animation("dead", false)
            var death := create_tween()
            death.tween_interval(1.6)
            death.tween_callback(queue_free)
        else:
            var death := create_tween()
            death.tween_property(body_visual, "scale", Vector3(0.05, 0.05, 0.05), 0.28)
            death.parallel().tween_property(body_visual, "rotation:z", 1.3, 0.28)
            death.tween_callback(queue_free)

func _build_enemy() -> void:
    body_visual = Node3D.new()
    add_child(body_visual)
    var collision := CollisionShape3D.new()
    var shape := CapsuleShape3D.new()
    shape.radius = 0.38
    shape.height = 1.55
    collision.shape = shape
    collision.position.y = 0.78
    add_child(collision)
    if ResourceLoader.exists(model_path):
        var packed := load(model_path) as PackedScene
        if packed != null:
            model_instance = packed.instantiate() as Node3D
            if model_instance != null:
                model_instance.rotation.y = PI
                body_visual.add_child(model_instance)
                var bounds := _collect_model_bounds(model_instance, model_instance)
                var target_height := 1.42
                var max_width := 1.05
                if "minion-a01" in model_path or "minion-b01" in model_path:
                    target_height = 1.12
                    max_width = 0.9
                elif "Skeleton" in model_path:
                    target_height = 1.48
                    max_width = 0.95
                elif "Slime" in model_path:
                    target_height = 0.78
                    max_width = 1.0
                elif "Bat" in model_path:
                    target_height = 0.62
                    max_width = 1.1
                var horizontal_size := maxf(bounds.size.x, bounds.size.z)
                var valid_bounds := bounds.size.y >= 0.25 and bounds.size.y <= 8.0 and horizontal_size >= 0.15 and horizontal_size <= 8.0
                if valid_bounds:
                    var height_scale := target_height / bounds.size.y
                    var width_scale := max_width / horizontal_size
                    var model_scale := clampf(minf(height_scale, width_scale), 0.005, 3.0)
                    model_instance.scale = Vector3.ONE * model_scale
                    model_instance.position.y = -bounds.position.y * model_scale + 0.02
                else:
                    # Evita que AABBs quebradas transformem o monstro em um objeto gigante.
                    model_instance.scale = Vector3.ONE * 0.0001
                    model_instance.position.y = 0.0
                animation_player = _find_animation_player(model_instance)
                using_imported_model = animation_player != null and valid_bounds
                if using_imported_model:
                    return
    var body := MeshInstance3D.new()
    var mesh := CapsuleMesh.new()
    mesh.radius = 0.39
    mesh.height = 1.2
    body.mesh = mesh
    body.position.y = 0.68
    body_material = StandardMaterial3D.new()
    body_material.albedo_color = Color(0.30, 0.48, 0.20)
    body_material.roughness = 0.9
    body.material_override = body_material
    body_visual.add_child(body)

    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.3
    head_mesh.height = 0.55
    head.mesh = head_mesh
    head.position = Vector3(0.0, 1.42, -0.03)
    head.material_override = body_material
    body_visual.add_child(head)

    var ear_mat := StandardMaterial3D.new()
    ear_mat.albedo_color = Color(0.42, 0.56, 0.25)
    for side in [-1.0, 1.0]:
        var ear := MeshInstance3D.new()
        var ear_mesh := SphereMesh.new()
        ear_mesh.radius = 0.12
        ear_mesh.height = 0.28
        ear.mesh = ear_mesh
        ear.position = Vector3(side * 0.28, 1.45, -0.02)
        ear.scale = Vector3(0.7, 1.0, 0.6)
        ear.material_override = ear_mat
        body_visual.add_child(ear)

    var eyes := MeshInstance3D.new()
    var eye_mesh := BoxMesh.new()
    eye_mesh.size = Vector3(0.28, 0.07, 0.07)
    eyes.mesh = eye_mesh
    eyes.position = Vector3(0.0, 1.48, -0.29)
    var eye_material := StandardMaterial3D.new()
    eye_material.albedo_color = Color(1.0, 0.16, 0.04)
    eye_material.emission_enabled = true
    eye_material.emission = Color(0.8, 0.06, 0.01)
    eyes.material_override = eye_material
    body_visual.add_child(eyes)

func _model_floor_offset(root: Node3D) -> float:
    var bounds := _collect_model_bounds(root, root)
    if bounds.size.y <= 0.01:
        return 0.0
    return -bounds.position.y

func _collect_model_bounds(node: Node, root: Node3D) -> AABB:
    var combined := AABB()
    var has_bounds := false
    if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
        var mesh_node := node as MeshInstance3D
        var local_transform := root.global_transform.affine_inverse() * mesh_node.global_transform
        var mesh_bounds: AABB = mesh_node.mesh.get_aabb() * local_transform
        combined = mesh_bounds
        has_bounds = true
    for child in node.get_children():
        if child is Node3D:
            var child_bounds := _collect_model_bounds(child, root)
            if child_bounds.size.length_squared() > 0.0001:
                if has_bounds:
                    combined = combined.merge(child_bounds)
                else:
                    combined = child_bounds
                    has_bounds = true
    return combined if has_bounds else AABB()

func _find_animation_player(node: Node) -> AnimationPlayer:
    if node is AnimationPlayer:
        return node as AnimationPlayer
    for child in node.get_children():
        var found := _find_animation_player(child)
        if found != null:
            return found
    return null

func _play_model_animation(wanted: String, looped: bool = true) -> void:
    if not is_instance_valid(animation_player):
        return
    var hints := []
    match wanted:
        "idle": hints = ["idle"]
        "walk": hints = ["walking_a", "walking_b", "walking_c", "running_a", "walk", "run"]
        "attack": hints = ["1h_melee_attack_chop", "melee_attack", "sword_attack", "attack", "spellcast"]
        "hit": hints = ["hit_a", "hit_b", "hit", "hurt"]
        "dead": hints = ["death_a", "death", "die"]
    var chosen := ""
    for hint in hints:
        for clip in animation_player.get_animation_list():
            var lower := String(clip).to_lower()
            if lower.contains(hint) and not (wanted == "attack" and (lower.contains("idle") or lower.contains("hit"))):
                chosen = String(clip)
                break
        if chosen != "":
            break
    if chosen == "":
        return
    var animation := animation_player.get_animation(chosen)
    if animation != null:
        animation.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
    if animation_player.current_animation != chosen or not animation_player.is_playing():
        animation_player.play(chosen, 0.1)
