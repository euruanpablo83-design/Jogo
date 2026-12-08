extends CharacterBody3D

var wander_timer: float = 0.0
var flee_timer: float = 0.0
var anim_time: float = 0.0
var wander_direction := Vector3.ZERO
var player: Node3D
var visual: Node3D
var move_speed: float = 1.15
@export var model_path: String = "res://assets/creatures/Doe.glb"
var model_instance: Node3D
var animation_player: AnimationPlayer
var using_imported_model: bool = false
var last_anim: String = ""
var model_floor_offset: float = 0.0
var species: String = "doe"
var charge_cooldown: float = 0.0
var attack_cooldown: float = 0.0
var home_position: Vector3 = Vector3.ZERO

func _ready() -> void:
    floor_snap_length = 0.85
    floor_max_angle = deg_to_rad(55.0)
    add_to_group("wildlife")
    player = get_tree().get_first_node_in_group("player")
    home_position = global_position
    var path_lower := model_path.to_lower()
    if path_lower.contains("fox"):
        species = "fox"
        move_speed = 1.55
    elif path_lower.contains("wildboar"):
        species = "boar"
        move_speed = 1.05
    else:
        species = "doe"
        move_speed = 1.2
    _build_animal()
    _play_model_animation("idle")

func _physics_process(delta: float) -> void:
    anim_time += delta
    wander_timer -= delta
    flee_timer = maxf(0.0, flee_timer - delta)
    charge_cooldown = maxf(0.0, charge_cooldown - delta)
    attack_cooldown = maxf(0.0, attack_cooldown - delta)
    if not is_instance_valid(player):
        player = get_tree().get_first_node_in_group("player")
    var distance := 999.0
    var away := Vector3.ZERO
    if is_instance_valid(player):
        away = global_position - player.global_position
        away.y = 0.0
        distance = away.length()

    if species == "boar" and distance < 5.8 and charge_cooldown <= 0.0:
        flee_timer = 1.0
        charge_cooldown = 4.5
        wander_direction = -away.normalized() if distance > 0.1 else Vector3.FORWARD
    elif species != "boar" and distance < (6.0 if species == "doe" else 4.2):
        flee_timer = 2.2 if species == "doe" else 1.4
        wander_direction = away.normalized() if distance > 0.1 else Vector3.FORWARD

    if species == "boar" and flee_timer > 0.0 and distance < 1.45 and attack_cooldown <= 0.0 and is_instance_valid(player):
        attack_cooldown = 2.0
        if player.has_method("take_damage"):
            player.take_damage(7)

    if flee_timer <= 0.0 and wander_timer <= 0.0:
        wander_timer = randf_range(2.0, 5.0) if species != "fox" else randf_range(1.0, 3.0)
        var angle := randf_range(0.0, TAU)
        var home_offset := home_position - global_position
        home_offset.y = 0.0
        if home_offset.length() > 8.0:
            wander_direction = home_offset.normalized()
        else:
            wander_direction = Vector3(cos(angle), 0.0, sin(angle)) if randf() > (0.35 if species == "fox" else 0.25) else Vector3.ZERO

    var speed := move_speed * (2.5 if flee_timer > 0.0 and species == "doe" else (2.0 if flee_timer > 0.0 else 1.0))
    velocity.x = move_toward(velocity.x, wander_direction.x * speed, delta * 3.5)
    velocity.z = move_toward(velocity.z, wander_direction.z * speed, delta * 3.5)
    if wander_direction.length() > 0.1:
        rotation.y = lerp_angle(rotation.y, atan2(-wander_direction.x, -wander_direction.z), delta * 4.0)
        if using_imported_model:
            _play_model_animation("walk")
        elif is_instance_valid(visual):
            visual.position.y = absf(sin(anim_time * 8.0)) * 0.025
    else:
        if using_imported_model:
            _play_model_animation("idle")
        elif is_instance_valid(visual):
            visual.position.y = absf(sin(anim_time * 2.0)) * 0.01
    if not is_on_floor():
        velocity.y -= 24.0 * delta
    else:
        velocity.y = 0.0
    move_and_slide()

func _build_animal() -> void:
    visual = Node3D.new()
    add_child(visual)
    var collision := CollisionShape3D.new()
    var shape := CapsuleShape3D.new()
    shape.radius = 0.28
    shape.height = 0.95
    collision.shape = shape
    collision.position.y = 0.48
    add_child(collision)
    if ResourceLoader.exists(model_path):
        var packed := load(model_path) as PackedScene
        if packed != null:
            model_instance = packed.instantiate() as Node3D
            if model_instance != null:
                model_instance.rotation.y = PI
                visual.add_child(model_instance)
                var bounds := _model_bounds(model_instance, model_instance)
                var target_height := 0.58
                if "Doe" in model_path:
                    target_height = 1.08
                elif "WildBoar" in model_path:
                    target_height = 0.78
                var horizontal_size := maxf(bounds.size.x, bounds.size.z)
                var max_width := 1.15 if "Doe" in model_path else (0.95 if "WildBoar" in model_path else 0.72)
                var valid_bounds := bounds.size.y >= 0.25 and bounds.size.y <= 8.0 and horizontal_size >= 0.15 and horizontal_size <= 8.0
                if valid_bounds:
                    var height_scale := target_height / bounds.size.y
                    var width_scale := max_width / horizontal_size
                    var model_scale := clampf(minf(height_scale, width_scale), 0.005, 3.0)
                    model_instance.scale = Vector3.ONE * model_scale
                    model_floor_offset = -bounds.position.y * model_scale + 0.02
                else:
                    model_instance.scale = Vector3.ONE * 0.0001
                    model_floor_offset = 0.0
                model_instance.position.y = model_floor_offset
                animation_player = _find_animation_player(model_instance)
                using_imported_model = animation_player != null and valid_bounds
                if using_imported_model:
                    return
    var coat := StandardMaterial3D.new()
    coat.albedo_color = Color(0.48, 0.31, 0.17)
    coat.roughness = 0.95
    var cream := StandardMaterial3D.new()
    cream.albedo_color = Color(0.78, 0.68, 0.48)
    var body := MeshInstance3D.new()
    var body_mesh := SphereMesh.new()
    body_mesh.radius = 0.42
    body_mesh.height = 0.82
    body.mesh = body_mesh
    body.scale = Vector3(1.0, 0.78, 1.45)
    body.position.y = 0.62
    body.material_override = coat
    visual.add_child(body)
    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.22
    head_mesh.height = 0.42
    head.mesh = head_mesh
    head.position = Vector3(0.0, 0.83, -0.57)
    head.material_override = coat
    visual.add_child(head)
    var muzzle := MeshInstance3D.new()
    var muzzle_mesh := SphereMesh.new()
    muzzle_mesh.radius = 0.12
    muzzle_mesh.height = 0.2
    muzzle.mesh = muzzle_mesh
    muzzle.position = Vector3(0.0, 0.76, -0.76)
    muzzle.material_override = cream
    visual.add_child(muzzle)
    for x in [-0.22, 0.22]:
        for z in [-0.28, 0.28]:
            var leg := MeshInstance3D.new()
            var leg_mesh := CylinderMesh.new()
            leg_mesh.top_radius = 0.055
            leg_mesh.bottom_radius = 0.07
            leg_mesh.height = 0.48
            leg.mesh = leg_mesh
            leg.position = Vector3(x, 0.25, z)
            leg.material_override = coat
            visual.add_child(leg)
func _find_animation_player(node: Node) -> AnimationPlayer:
    if node is AnimationPlayer:
        return node as AnimationPlayer
    for child in node.get_children():
        var found := _find_animation_player(child)
        if found != null:
            return found
    return null

func _play_model_animation(wanted: String) -> void:
    if not is_instance_valid(animation_player) or last_anim == wanted:
        return
    var hints := ["idle"] if wanted == "idle" else ["walk", "run", "move"]
    for hint in hints:
        for clip in animation_player.get_animation_list():
            if String(clip).to_lower().contains(hint):
                animation_player.play(clip, 0.12)
                last_anim = wanted
                return

func _model_bounds(node: Node, root: Node3D) -> AABB:
    var combined := AABB()
    var has_bounds := false
    if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
        var mesh_node := node as MeshInstance3D
        combined = mesh_node.mesh.get_aabb() * (root.global_transform.affine_inverse() * mesh_node.global_transform)
        has_bounds = true
    for child in node.get_children():
        if child is Node3D:
            var child_bounds := _model_bounds(child, root)
            if child_bounds.size.length_squared() > 0.0001:
                combined = combined.merge(child_bounds) if has_bounds else child_bounds
                has_bounds = true
    return combined if has_bounds else AABB()
