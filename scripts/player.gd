extends CharacterBody3D
class_name EldoriaPlayer

signal health_changed(current: int, maximum: int)
signal experience_changed(current: int, needed: int, level: int)

@export var move_speed: float = 5.5
@export var max_health: int = 100
@export var attack_damage: int = 25
@export var attack_range: float = 2.3

var health: int = 100
var experience: int = 0
var level: int = 1
var attack_cooldown: float = 0.0
var invulnerability: float = 0.0

func _ready() -> void:
    health = max_health
    add_to_group("player")
    _build_character()

func _physics_process(delta: float) -> void:
    attack_cooldown = maxf(0.0, attack_cooldown - delta)
    invulnerability = maxf(0.0, invulnerability - delta)

    var input_dir := Vector2(
        Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
        Input.get_action_strength("move_down") - Input.get_action_strength("move_up")
    )
    var direction := Vector3(input_dir.x, 0.0, input_dir.y).normalized()
    velocity.x = direction.x * move_speed
    velocity.z = direction.z * move_speed
    if direction.length() > 0.05:
        rotation.y = atan2(-direction.x, -direction.z)

    if not is_on_floor():
        velocity.y -= 24.0 * delta
    else:
        velocity.y = 0.0
    move_and_slide()

func attack() -> void:
    if attack_cooldown > 0.0:
        return
    attack_cooldown = 0.55
    var hit_anything := false
    for enemy in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(enemy):
            continue
        var distance := global_position.distance_to(enemy.global_position)
        if distance <= attack_range:
            enemy.take_damage(attack_damage)
            hit_anything = true
    if hit_anything:
        print("Golpe acertou!")

func take_damage(amount: int) -> void:
    if invulnerability > 0.0:
        return
    health = maxi(0, health - amount)
    invulnerability = 0.8
    health_changed.emit(health, max_health)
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
    var body_mesh := CapsuleMesh.new()
    body_mesh.radius = 0.42
    body_mesh.height = 1.45
    var body := MeshInstance3D.new()
    body.mesh = body_mesh
    body.position.y = 0.9
    var armor := StandardMaterial3D.new()
    armor.albedo_color = Color(0.25, 0.36, 0.48)
    body.material_override = armor
    add_child(body)

    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.28
    head_mesh.height = 0.56
    head.mesh = head_mesh
    head.position.y = 1.82
    var skin := StandardMaterial3D.new()
    skin.albedo_color = Color(0.82, 0.65, 0.48)
    head.material_override = skin
    add_child(head)

    var sword := MeshInstance3D.new()
    var sword_mesh := BoxMesh.new()
    sword_mesh.size = Vector3(0.12, 0.95, 0.12)
    sword.mesh = sword_mesh
    sword.position = Vector3(0.48, 0.95, -0.12)
    sword.rotation.z = -0.25
    var steel := StandardMaterial3D.new()
    steel.albedo_color = Color(0.78, 0.82, 0.86)
    sword.material_override = steel
    add_child(sword)

    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.4
    capsule.height = 1.8
    collision.shape = capsule
    collision.position.y = 0.9
    add_child(collision)
