extends Node3D
class_name EldoriaMagicProjectile

var direction: Vector3 = Vector3.FORWARD
var damage: int = 30
var speed: float = 12.0
var life: float = 3.0
var exploded: bool = false
var visual: MeshInstance3D

func _ready() -> void:
    visual = MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = 0.24
    mesh.height = 0.48
    visual.mesh = mesh
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(1.0, 0.30, 0.06)
    material.emission_enabled = true
    material.emission = Color(1.0, 0.16, 0.015)
    material.emission_energy_multiplier = 2.2
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    visual.material_override = material
    add_child(visual)

func configure(flight_direction: Vector3, hit_damage: int) -> void:
    direction = flight_direction.normalized()
    damage = hit_damage

func _physics_process(delta: float) -> void:
    if exploded:
        return
    life -= delta
    global_position += direction * speed * delta
    visual.rotation.z += delta * 8.0
    for enemy in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(enemy) or enemy.get("defeated") or not enemy.has_method("take_damage"):
            continue
        if global_position.distance_to(enemy.global_position + Vector3.UP * 0.65) <= 0.9:
            _explode()
            return
    if life <= 0.0:
        _explode()

func _explode() -> void:
    if exploded:
        return
    exploded = true
    for enemy in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(enemy) or enemy.get("defeated") or not enemy.has_method("take_damage"):
            continue
        var distance := global_position.distance_to(enemy.global_position)
        if distance <= 2.3:
            enemy.take_damage(damage, global_position)
    var burst := create_tween()
    burst.tween_property(visual, "scale", Vector3(3.2, 3.2, 3.2), 0.12)
    burst.parallel().tween_property(visual, "modulate:a", 0.0, 0.12)
    burst.tween_callback(queue_free)
