extends CharacterBody3D
class_name EldoriaEnemy

@export var max_health: int = 50
@export var move_speed: float = 2.0
@export var damage: int = 8
@export var experience_reward: int = 35

var health: int = 50
var attack_timer: float = 0.0
var defeated: bool = false
var player: Node3D

func _ready() -> void:
    health = max_health
    add_to_group("enemies")
    player = get_tree().get_first_node_in_group("player")
    _build_enemy()

func _physics_process(delta: float) -> void:
    if defeated:
        return
    attack_timer = maxf(0.0, attack_timer - delta)
    if not is_instance_valid(player):
        player = get_tree().get_first_node_in_group("player")
        return

    var offset := player.global_position - global_position
    offset.y = 0.0
    var distance := offset.length()
    if distance > 1.25 and distance < 13.0:
        var direction := offset.normalized()
        velocity.x = direction.x * move_speed
        velocity.z = direction.z * move_speed
        rotation.y = atan2(-direction.x, -direction.z)
    else:
        velocity.x = move_toward(velocity.x, 0.0, move_speed)
        velocity.z = move_toward(velocity.z, 0.0, move_speed)

    if distance <= 1.5 and attack_timer <= 0.0:
        attack_timer = 1.3
        if player.has_method("take_damage"):
            player.take_damage(damage)

    if not is_on_floor():
        velocity.y -= 24.0 * delta
    else:
        velocity.y = 0.0
    move_and_slide()

func take_damage(amount: int) -> void:
    if defeated:
        return
    health -= amount
    if health <= 0:
        defeated = true
        var hero := get_tree().get_first_node_in_group("player")
        if is_instance_valid(hero) and hero.has_method("gain_experience"):
            hero.gain_experience(experience_reward)
        queue_free()

func _build_enemy() -> void:
    var body := MeshInstance3D.new()
    var mesh := CapsuleMesh.new()
    mesh.radius = 0.43
    mesh.height = 1.25
    body.mesh = mesh
    body.position.y = 0.78
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.34, 0.52, 0.25)
    body.material_override = material
    add_child(body)

    var eyes := MeshInstance3D.new()
    var eye_mesh := BoxMesh.new()
    eye_mesh.size = Vector3(0.34, 0.08, 0.08)
    eyes.mesh = eye_mesh
    eyes.position = Vector3(0.0, 1.05, -0.38)
    var eye_material := StandardMaterial3D.new()
    eye_material.albedo_color = Color(0.95, 0.18, 0.08)
    eyes.material_override = eye_material
    add_child(eyes)

    var collision := CollisionShape3D.new()
    var shape := CapsuleShape3D.new()
    shape.radius = 0.4
    shape.height = 1.6
    collision.shape = shape
    collision.position.y = 0.8
    add_child(collision)
