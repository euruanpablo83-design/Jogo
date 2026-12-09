extends Node3D
class_name EldoriaMagicProjectile

var direction: Vector3 = Vector3.FORWARD
var damage: int = 30
var speed: float = 12.0
var life: float = 3.0
var exploded: bool = false
var visual: MeshInstance3D
var trail_particles: CPUParticles3D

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

    trail_particles = CPUParticles3D.new()
    trail_particles.name = "FireTrail"
    trail_particles.amount = 8
    trail_particles.lifetime = 0.34
    trail_particles.one_shot = false
    trail_particles.emitting = true
    trail_particles.local_coords = false
    trail_particles.position = Vector3.ZERO
    trail_particles.direction = Vector3(0.0, 0.0, 1.0)
    trail_particles.spread = 28.0
    trail_particles.initial_velocity_min = 0.5
    trail_particles.initial_velocity_max = 1.6
    trail_particles.gravity = Vector3.ZERO
    trail_particles.scale_amount_min = 0.06
    trail_particles.scale_amount_max = 0.15
    trail_particles.color = Color(1.0, 0.32, 0.06, 0.85)
    var trail_process := ParticleProcessMaterial.new()
    trail_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
    trail_process.emission_sphere_radius = 0.10
    trail_process.direction = Vector3(0.0, 0.0, 1.0)
    trail_process.spread = 28.0
    trail_process.initial_velocity_min = 0.5
    trail_process.initial_velocity_max = 1.6
    trail_process.gravity = Vector3.ZERO
    trail_process.scale_min = 0.06
    trail_process.scale_max = 0.15
    trail_process.color = Color(1.0, 0.32, 0.06, 0.85)
    trail_particles.process_material = trail_process
    var trail_mesh := SphereMesh.new()
    trail_mesh.radius = 0.07
    trail_mesh.height = 0.14
    var trail_material := StandardMaterial3D.new()
    trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    trail_material.albedo_color = Color(1.0, 0.45, 0.08, 0.9)
    trail_material.emission_enabled = true
    trail_material.emission = Color(1.0, 0.22, 0.02)
    trail_material.emission_energy_multiplier = 1.4
    trail_mesh.material = trail_material
    trail_particles.draw_pass_1 = trail_mesh
    add_child(trail_particles)
    var effects := get_tree().get_first_node_in_group("visual_effects")
    if is_instance_valid(effects) and effects.has_method("get_particle_amount"):
        trail_particles.amount = int(effects.call("get_particle_amount", 8))

func configure(flight_direction: Vector3, hit_damage: int) -> void:
    direction = flight_direction.normalized()
    damage = hit_damage
    rotation.y = atan2(-direction.x, -direction.z)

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
    var effects := get_tree().get_first_node_in_group("visual_effects")
    if is_instance_valid(effects) and effects.has_method("spawn_effect"):
        effects.call("spawn_effect", "fire_impact", global_position, direction)
    for enemy in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(enemy) or enemy.get("defeated") or not enemy.has_method("take_damage"):
            continue
        var distance := global_position.distance_to(enemy.global_position)
        if distance <= 2.3:
            enemy.take_damage(damage, global_position)
    if is_instance_valid(trail_particles):
        trail_particles.emitting = false
    var burst := create_tween()
    burst.tween_property(visual, "scale", Vector3(3.2, 3.2, 3.2), 0.12)
    burst.tween_callback(queue_free)
