extends CharacterBody3D
class_name EldoriaPlayer

signal health_changed(current: int, maximum: int)
signal experience_changed(current: int, needed: int, level: int)

@export var move_speed: float = 5.5
@export var max_health: int = 110
@export var attack_damage: int = 25
@export var attack_range: float = 2.6

var health: int = 100
var experience: int = 75
var level: int = 2
var attack_cooldown: float = 0.0
var invulnerability: float = 0.0
var anim_time: float = 0.0
var attacking: bool = false
var body_visual: Node3D
var sword_pivot: Node3D
var sword_mesh: MeshInstance3D
var hit_flash: StandardMaterial3D

func _ready() -> void:
    health = max_health - 8
    add_to_group("player")
    _build_character()
    health_changed.emit(health, max_health)
    experience_changed.emit(experience, level * 100, level)

func _physics_process(delta: float) -> void:
    attack_cooldown = maxf(0.0, attack_cooldown - delta)
    invulnerability = maxf(0.0, invulnerability - delta)
    anim_time += delta
    var input_dir := Vector2(Input.get_action_strength("move_right") - Input.get_action_strength("move_left"), Input.get_action_strength("move_down") - Input.get_action_strength("move_up"))
    var direction := Vector3(input_dir.x, 0.0, input_dir.y).normalized()
    velocity.x = direction.x * move_speed
    velocity.z = direction.z * move_speed
    if direction.length() > 0.05 and not attacking:
        rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), delta * 12.0)
    if body_visual:
        var moving := direction.length() > 0.05
        body_visual.position.y = 0.92 + (sin(anim_time * 11.0) * 0.055 if moving else sin(anim_time * 2.0) * 0.018)
        body_visual.rotation.z = sin(anim_time * 11.0) * 0.035 if moving else 0.0
    if not is_on_floor():
        velocity.y -= 24.0 * delta
    else:
        velocity.y = 0.0
    move_and_slide()

func attack() -> void:
    if attack_cooldown > 0.0 or attacking:
        return
    attack_cooldown = 0.62
    attacking = true
    var windup := create_tween()
    windup.tween_property(sword_pivot, "rotation", Vector3(0.0, 0.0, 1.05), 0.12)
    windup.tween_property(sword_pivot, "rotation", Vector3(0.0, 0.0, -1.35), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
    windup.tween_callback(_finish_attack_animation).set_delay(0.12)
    var forward := -global_transform.basis.z
    for enemy in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(enemy):
            continue
        var offset: Vector3 = enemy.global_position - global_position
        var distance := offset.length()
        if distance <= attack_range and distance > 0.01 and forward.dot(offset.normalized()) > 0.05:
            enemy.take_damage(attack_damage, global_position)

func _finish_attack_animation() -> void:
    if is_instance_valid(sword_pivot):
        var reset := create_tween()
        reset.tween_property(sword_pivot, "rotation", Vector3.ZERO, 0.13)
        reset.tween_callback(func(): attacking = false)

func take_damage(amount: int) -> void:
    if invulnerability > 0.0:
        return
    health = maxi(0, health - amount)
    invulnerability = 0.8
    health_changed.emit(health, max_health)
    var flash := create_tween()
    flash.tween_property(hit_flash, "albedo_color", Color(1.0, 0.18, 0.12), 0.07)
    flash.tween_property(hit_flash, "albedo_color", Color(0.22, 0.34, 0.48), 0.22)
    if health <= 0:
        health = max_health
        global_position = Vector3.ZERO
        health_changed.emit(health, max_health)

func gain_experience(amount: int) -> void:
    experience += amount
    var required := level * 100
    while experience >= required:
        experience -= required
        level += 1
        max_health += 10
        health = max_health
        required = level * 100
    experience_changed.emit(experience, required, level)
    health_changed.emit(health, max_health)

func _build_character() -> void:
    body_visual = Node3D.new()
    body_visual.name = "AnimatedBody"
    add_child(body_visual)
    var body := MeshInstance3D.new()
    var body_mesh := CapsuleMesh.new()
    body_mesh.radius = 0.38
    body_mesh.height = 1.35
    body.mesh = body_mesh
    body.position.y = 0.72
    hit_flash = StandardMaterial3D.new()
    hit_flash.albedo_color = Color(0.22, 0.34, 0.48)
    hit_flash.roughness = 0.72
    body.material_override = hit_flash
    body_visual.add_child(body)

    var chest := MeshInstance3D.new()
    var chest_mesh := BoxMesh.new()
    chest_mesh.size = Vector3(0.68, 0.42, 0.42)
    chest.mesh = chest_mesh
    chest.position = Vector3(0.0, 0.92, -0.02)
    var leather := StandardMaterial3D.new()
    leather.albedo_color = Color(0.12, 0.19, 0.25)
    chest.material_override = leather
    body_visual.add_child(chest)

    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.25
    head_mesh.height = 0.5
    head.mesh = head_mesh
    head.position.y = 1.58
    var skin := StandardMaterial3D.new()
    skin.albedo_color = Color(0.82, 0.65, 0.48)
    head.material_override = skin
    body_visual.add_child(head)

    var hair := MeshInstance3D.new()
    var hair_mesh := SphereMesh.new()
    hair_mesh.radius = 0.255
    hair_mesh.height = 0.22
    hair.mesh = hair_mesh
    hair.position = Vector3(0.0, 1.75, 0.015)
    var hair_mat := StandardMaterial3D.new()
    hair_mat.albedo_color = Color(0.24, 0.16, 0.09)
    hair.material_override = hair_mat
    body_visual.add_child(hair)

    sword_pivot = Node3D.new()
    sword_pivot.position = Vector3(0.42, 1.0, -0.08)
    body_visual.add_child(sword_pivot)
    var handle := MeshInstance3D.new()
    var handle_mesh := CylinderMesh.new()
    handle_mesh.top_radius = 0.045
    handle_mesh.bottom_radius = 0.045
    handle_mesh.height = 0.28
    handle.mesh = handle_mesh
    handle.position.y = -0.12
    var gold := StandardMaterial3D.new()
    gold.albedo_color = Color(0.72, 0.48, 0.16)
    handle.material_override = gold
    sword_pivot.add_child(handle)
    sword_mesh = MeshInstance3D.new()
    var blade := BoxMesh.new()
    blade.size = Vector3(0.095, 0.88, 0.045)
    sword_mesh.mesh = blade
    sword_mesh.position.y = 0.42
    var steel := StandardMaterial3D.new()
    steel.albedo_color = Color(0.78, 0.85, 0.92)
    steel.metallic = 0.72
    steel.roughness = 0.22
    sword_mesh.material_override = steel
    sword_pivot.add_child(sword_mesh)

    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.38
    capsule.height = 1.8
    collision.shape = capsule
    collision.position.y = 0.9
    add_child(collision)
