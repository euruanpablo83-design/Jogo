extends CharacterBody3D
class_name EldoriaEnemy

const AnimationHelper = preload("res://scripts/animation_helper.gd")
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
var animation_clip_cache: Dictionary = {}
var hit_reaction_timer: float = 0.0
var using_imported_model: bool = false

# IA de combate: cada familia possui ritmo e comportamento proprios.
var archetype: String = "goblin"
var special_cooldown: float = 2.0
var dodge_cooldown: float = 1.0
var guard_timer: float = 0.0
var windup_timer: float = 0.0
var windup_damage: int = 0
var windup_range: float = 2.0
var windup_kind: String = ""
var engaging_player: bool = false
var alerted: bool = false
var strafe_direction: float = 1.0
var strafe_timer: float = 0.0
var original_model_modulate: Color = Color.WHITE

func _ready() -> void:
    floor_snap_length = 0.85
    floor_max_angle = deg_to_rad(55.0)
    health = max_health
    add_to_group("enemies")
    player = get_tree().get_first_node_in_group("player")
    _configure_archetype()
    _build_enemy()
    if is_instance_valid(animation_player):
        AnimationHelper.make_animation_resources_local(animation_player)
    _play_model_animation("idle")

func _physics_process(delta: float) -> void:
    if defeated:
        return
    anim_time += delta
    hit_reaction_timer = maxf(0.0, hit_reaction_timer - delta)
    attack_timer = maxf(0.0, attack_timer - delta)
    special_cooldown = maxf(0.0, special_cooldown - delta)
    dodge_cooldown = maxf(0.0, dodge_cooldown - delta)
    var was_guarding := guard_timer > 0.0
    guard_timer = maxf(0.0, guard_timer - delta)
    if was_guarding and guard_timer <= 0.0:
        if is_instance_valid(model_instance):
            model_instance.modulate = original_model_modulate
        elif is_instance_valid(body_material):
            body_material.albedo_color = Color(0.30, 0.48, 0.20)
    strafe_timer = maxf(0.0, strafe_timer - delta)

    if not is_instance_valid(player):
        player = get_tree().get_first_node_in_group("player")
        return

    var offset := player.global_position - global_position
    offset.y = 0.0
    var distance := offset.length()
    var direction := offset.normalized() if distance > 0.01 else Vector3.FORWARD

    # Um inimigo que detecta o heroi alerta aliados proximos.
    if distance < 22.0 and not alerted:
        alerted = true
        _alert_nearby_allies()

    # No maximo dois inimigos pressionam corpo a corpo; os demais procuram flancos.
    var nearby_engagers := 0
    for ally in get_tree().get_nodes_in_group("enemies"):
        if ally == self or not is_instance_valid(ally) or ally.get("defeated"):
            continue
        if ally.global_position.distance_to(player.global_position) < 5.5 and ally.get("engaging_player"):
            nearby_engagers += 1
    engaging_player = distance < 3.4 or nearby_engagers < 2

    if windup_timer > 0.0:
        windup_timer -= delta
        velocity.x = move_toward(velocity.x, 0.0, move_speed * 7.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, move_speed * 7.0 * delta)
        if windup_timer <= 0.0:
            _resolve_special_attack()
    elif not attack_busy and distance < 26.0 and alerted:
        var move_direction := direction
        var desired_distance := 1.55
        if not engaging_player:
            # Movimento lateral para cercar o jogador sem formar uma fila.
            if strafe_timer <= 0.0:
                strafe_direction = -1.0 if randf() < 0.5 else 1.0
                strafe_timer = randf_range(1.2, 2.4)
            var tangent := Vector3(-direction.z, 0.0, direction.x) * strafe_direction
            move_direction = (direction * 0.45 + tangent * 0.9).normalized()
            desired_distance = 3.0
        elif archetype == "bat":
            var bat_tangent := Vector3(-direction.z, 0.0, direction.x) * strafe_direction
            move_direction = (direction + bat_tangent * 0.28).normalized()

        if distance > desired_distance:
            velocity.x = move_direction.x * move_speed
            velocity.z = move_direction.z * move_speed
            rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), delta * 8.0)
            if using_imported_model and hit_reaction_timer <= 0.0:
                _play_model_animation("walk", true, clampf(move_speed / 2.0, 0.75, 1.25))
            elif is_instance_valid(body_visual):
                body_visual.position.y = absf(sin(anim_time * 9.0)) * 0.035
        else:
            velocity.x = move_toward(velocity.x, 0.0, move_speed * 5.0 * delta)
            velocity.z = move_toward(velocity.z, 0.0, move_speed * 5.0 * delta)
            if using_imported_model and hit_reaction_timer <= 0.0:
                _play_model_animation("idle")
            elif is_instance_valid(body_visual):
                body_visual.position.y = absf(sin(anim_time * 2.0)) * 0.012

        if engaging_player and attack_timer <= 0.0 and distance <= _attack_trigger_range():
            _choose_attack(distance)

        # Goblins tentam sair da linha de um golpe que o jogador iniciou.
        if archetype == "goblin" and dodge_cooldown <= 0.0 and distance < 3.8 and bool(player.get("attacking")) and randf() < 0.045:
            _evade_player()

    else:
        velocity.x = move_toward(velocity.x, 0.0, move_speed * 5.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, move_speed * 5.0 * delta)

    if not is_on_floor():
        velocity.y -= 24.0 * delta
    else:
        velocity.y = 0.0
    move_and_slide()

func _choose_attack(distance: float) -> void:
    if archetype == "skeleton" and distance > 2.0 and distance <= 3.8 and special_cooldown <= 0.0:
        _begin_special("skeleton_slam", 0.62, roundi(damage * 1.65), 3.3)
    elif archetype == "slime" and distance > 2.0 and distance <= 4.2 and special_cooldown <= 0.0:
        _begin_special("slime_charge", 0.48, roundi(damage * 1.4), 2.5)
    elif archetype == "bat" and distance <= 3.4 and special_cooldown <= 0.0:
        _begin_special("bat_swoop", 0.30, roundi(damage * 1.25), 2.2)
    else:
        _perform_attack()

func _perform_attack() -> void:
    attack_timer = 1.35 if archetype == "goblin" else 1.65
    attack_busy = true
    if using_imported_model:
        _play_model_animation("attack", false)
    var slash := create_tween()
    if is_instance_valid(body_visual):
        slash.tween_property(body_visual, "rotation:z", -0.35, 0.13)
        slash.tween_property(body_visual, "rotation:z", 0.28, 0.12)
    slash.tween_callback(func():
        if is_instance_valid(player) and global_position.distance_to(player.global_position) <= 1.95 and player.has_method("take_damage"):
            player.take_damage(damage)
    )
    if is_instance_valid(body_visual):
        slash.tween_property(body_visual, "rotation:z", 0.0, 0.18)
    slash.tween_callback(func(): attack_busy = false)

func _begin_special(kind: String, windup: float, special_damage: int, reach: float) -> void:
    windup_kind = kind
    windup_timer = windup
    windup_damage = special_damage
    windup_range = reach
    attack_busy = true
    attack_timer = 2.1
    special_cooldown = 5.0 if archetype == "skeleton" else 4.0
    if using_imported_model:
        _play_model_animation("attack", false)
        if is_instance_valid(model_instance):
            model_instance.modulate = Color(1.0, 0.68, 0.30)
    elif is_instance_valid(body_material):
        body_material.albedo_color = Color(1.0, 0.62, 0.20)
    # A pausa deixa o ataque especial legivel e oferece tempo para esquivar.
    var warning := create_tween()
    warning.tween_interval(windup)
    warning.tween_callback(func():
        if is_instance_valid(model_instance):
            model_instance.modulate = original_model_modulate
        if is_instance_valid(body_material):
            body_material.albedo_color = Color(0.30, 0.48, 0.20)
    )

func _resolve_special_attack() -> void:
    var kind := windup_kind
    windup_kind = ""
    if not is_instance_valid(player):
        attack_busy = false
        return

    var toward := player.global_position - global_position
    toward.y = 0.0
    if toward.length_squared() > 0.01:
        toward = toward.normalized()
        rotation.y = atan2(-toward.x, -toward.z)

    if kind == "slime_charge" or kind == "bat_swoop":
        var dash_distance := 2.1 if kind == "slime_charge" else 1.5
        global_position += toward * dash_distance
    elif kind == "skeleton_slam" and is_instance_valid(body_visual):
        var slam := create_tween()
        slam.tween_property(body_visual, "scale", Vector3(1.18, 0.82, 1.18), 0.12)
        slam.tween_property(body_visual, "scale", Vector3.ONE, 0.18)

    if global_position.distance_to(player.global_position) <= windup_range and player.has_method("take_damage"):
        player.take_damage(windup_damage)
    attack_busy = false

func _configure_archetype() -> void:
    var path := model_path.to_lower()
    if path.contains("skeleton"):
        archetype = "skeleton"
        special_cooldown = 2.8
    elif path.contains("slime"):
        archetype = "slime"
        special_cooldown = 2.2
    elif path.contains("bat"):
        archetype = "bat"
        special_cooldown = 1.8
        strafe_direction = -1.0
    else:
        archetype = "goblin"
        special_cooldown = 2.0

func _attack_trigger_range() -> float:
    match archetype:
        "skeleton":
            return 3.8
        "slime":
            return 4.2
        "bat":
            return 3.4
        _:
            return 2.0

func _alert_nearby_allies() -> void:
    for ally in get_tree().get_nodes_in_group("enemies"):
        if ally == self or not is_instance_valid(ally) or ally.get("defeated"):
            continue
        if ally.global_position.distance_to(global_position) <= 12.0:
            ally.set("alerted", true)

func _evade_player() -> void:
    dodge_cooldown = 3.2
    var away := global_position - player.global_position
    away.y = 0.0
    if away.length_squared() < 0.01:
        away = Vector3.RIGHT
    var side := Vector3(-away.z, 0.0, away.x)
    if randf() < 0.5:
        side = -side
    velocity.x = side.normalized().x * move_speed * 3.2
    velocity.z = side.normalized().z * move_speed * 3.2
    global_position += side.normalized() * 0.65
    if is_instance_valid(body_visual):
        var dodge_tween := create_tween()
        dodge_tween.tween_property(body_visual, "rotation:z", 0.45, 0.08)
        dodge_tween.tween_property(body_visual, "rotation:z", 0.0, 0.16)

func take_damage(amount: int, attacker_position: Vector3 = Vector3.ZERO) -> void:
    if defeated:
        return
    var incoming_damage := amount
    if guard_timer > 0.0:
        incoming_damage = maxi(1, roundi(float(amount) * 0.35))
    elif archetype == "skeleton" and health <= max_health * 0.45 and randf() < 0.18:
        guard_timer = 0.85
        incoming_damage = maxi(1, roundi(float(amount) * 0.45))
        if is_instance_valid(model_instance):
            model_instance.modulate = Color(0.55, 0.78, 1.0)
        elif is_instance_valid(body_material):
            body_material.albedo_color = Color(0.35, 0.62, 0.92)
    health -= incoming_damage
    if attacker_position != Vector3.ZERO:
        var push := (global_position - attacker_position).normalized()
        global_position += push * 0.28
    if using_imported_model and is_instance_valid(model_instance):
        if _play_model_animation("hit", false):
            hit_reaction_timer = maxf(0.28, AnimationHelper.current_duration(animation_player))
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
        if is_instance_valid(hero) and hero.get("gold") != null:
            var coins := randi_range(3, 8)
            hero.set("gold", int(hero.get("gold")) + coins)
            if hero.has_signal("spell_message"):
                hero.emit_signal("spell_message", "Você encontrou %d moedas" % coins)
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

    var target_height := 1.55
    var max_width := 0.78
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

    if ResourceLoader.exists(model_path):
        var packed := load(model_path) as PackedScene
        if packed != null:
            model_instance = packed.instantiate() as Node3D
            if model_instance != null:
                model_instance.rotation.y = PI
                body_visual.add_child(model_instance)
                var bounds := _collect_model_bounds(model_instance, model_instance)
                var horizontal_size := maxf(bounds.size.x, bounds.size.z)
                var valid_bounds := bounds.size.y >= 0.25 and bounds.size.y <= 8.0 and horizontal_size >= 0.15 and horizontal_size <= 8.0
                if valid_bounds:
                    var height_scale := target_height / bounds.size.y
                    var width_scale := max_width / horizontal_size
                    var model_scale := clampf(minf(height_scale, width_scale), 0.005, 3.0)
                    model_instance.scale = Vector3.ONE * model_scale
                    model_instance.position.y = -bounds.position.y * model_scale
                    animation_player = _find_animation_player(model_instance)
                    using_imported_model = is_instance_valid(animation_player)
                    if using_imported_model:
                        _add_enemy_collision(target_height, max_width)
                        return
                model_instance.visible = false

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
    _add_enemy_collision(1.75, 0.78)


func _add_enemy_collision(model_height: float, model_width: float) -> void:
    var collision_height := maxf(model_height, 0.5)
    var collision_radius := clampf(model_width * 0.27, 0.16, 0.34)
    collision_height = maxf(collision_height, collision_radius * 2.0)
    var collision := CollisionShape3D.new()
    var shape := CapsuleShape3D.new()
    shape.radius = collision_radius
    shape.height = collision_height
    collision.shape = shape
    collision.position.y = collision_height * 0.5
    add_child(collision)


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

func _play_model_animation(wanted: String, looped: bool = true, playback_speed: float = 1.0) -> bool:
    if not is_instance_valid(animation_player):
        return false
    if not animation_clip_cache.has(wanted):
        var hints: Array = []
        match wanted:
            "idle": hints = ["idle"]
            "walk": hints = ["walking_a", "walking_b", "walking_c", "running_a", "walk", "run"]
            "attack": hints = ["1h_melee_attack_chop", "melee_attack", "sword_attack", "attack", "spellcast"]
            "hit": hints = ["hit_a", "hit_b", "hit", "hurt"]
            "dead": hints = ["death_a", "death", "die"]
        animation_clip_cache[wanted] = AnimationHelper.find_clip(animation_player, hints)
    return AnimationHelper.play_clip(
        animation_player,
        StringName(animation_clip_cache.get(wanted, "")),
        looped,
        0.16,
        playback_speed
    )
