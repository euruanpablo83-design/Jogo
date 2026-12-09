extends Node3D
class_name EldoriaVisualEffects

const POOL_SIZE := 12
var visual_quality: int = 1
var slots: Array = []
var slash_mesh: ArrayMesh
var explosion_ring_mesh: TorusMesh
var teleport_ring_mesh: TorusMesh
var spark_mesh: SphereMesh

func _ready() -> void:
    _build_shared_meshes()
    _build_pool()

func _process(delta: float) -> void:
    for i in range(slots.size()):
        var slot: Dictionary = slots[i]
        if not bool(slot.get("busy", false)):
            continue
        var remaining := float(slot.get("remaining", 0.0)) - delta
        slot["remaining"] = remaining
        if remaining <= 0.0:
            var root := slot.get("root") as Node3D
            var particles := slot.get("particles") as CPUParticles3D
            var light := slot.get("light") as OmniLight3D
            if is_instance_valid(particles):
                particles.emitting = false
            if is_instance_valid(light):
                light.visible = false
            if is_instance_valid(root):
                root.visible = false
            slot["busy"] = false
        slots[i] = slot

func set_visual_quality(index: int) -> void:
    visual_quality = clampi(index, 0, 2)

func get_particle_amount(base_amount: int = 12) -> int:
    var factors := [0.45, 0.75, 1.0]
    return maxi(2, roundi(float(base_amount) * factors[visual_quality]))

func spawn_effect(kind: String, world_position: Vector3, facing: Vector3 = Vector3.FORWARD) -> void:
    var slot_index := _get_available_slot()
    if slot_index < 0:
        return
    var slot: Dictionary = slots[slot_index]
    var old_tween := slot.get("tween") as Tween
    if is_instance_valid(old_tween):
        old_tween.kill()
    var root := slot.get("root") as Node3D
    var mesh_instance := slot.get("mesh") as MeshInstance3D
    var particles := slot.get("particles") as CPUParticles3D
    var light := slot.get("light") as OmniLight3D
    var material := slot.get("material") as StandardMaterial3D
    if not is_instance_valid(root) or not is_instance_valid(mesh_instance) or not is_instance_valid(particles):
        return

    var tint := Color(1.0, 0.62, 0.16)
    var duration := 0.42
    var mesh: Mesh = spark_mesh
    var start_scale := Vector3.ONE * 0.12
    var end_scale := Vector3.ONE * 1.2
    var particle_count := get_particle_amount(12)
    var particle_lifetime := 0.42
    var velocity_min := 1.0
    var velocity_max := 3.0
    var light_energy := 1.2
    var light_range := 3.0
    var use_particles := true

    match kind:
        "slash":
            tint = Color(1.0, 0.82, 0.42, 0.92)
            mesh = slash_mesh
            duration = 0.22
            start_scale = Vector3.ONE * 0.78
            end_scale = Vector3.ONE * 1.12
            particle_count = 2
            use_particles = false
            light_energy = 0.25
        "hit":
            tint = Color(1.0, 0.76, 0.30)
            mesh = spark_mesh
            duration = 0.28
            start_scale = Vector3.ONE * 0.08
            end_scale = Vector3.ONE * 0.72
            particle_count = get_particle_amount(16)
            particle_lifetime = 0.28
            velocity_min = 1.5
            velocity_max = 4.2
            light_energy = 0.55
            light_range = 1.8
        "fire_impact":
            tint = Color(1.0, 0.28, 0.045)
            mesh = spark_mesh
            duration = 0.32
            start_scale = Vector3.ONE * 0.12
            end_scale = Vector3.ONE * 1.55
            particle_count = get_particle_amount(22)
            particle_lifetime = 0.34
            velocity_min = 1.8
            velocity_max = 4.5
            light_energy = 2.0
            light_range = 4.0
        "explosion":
            tint = Color(0.52, 0.72, 1.0)
            mesh = explosion_ring_mesh
            duration = 0.58
            start_scale = Vector3.ONE * 0.12
            end_scale = Vector3(5.2, 5.2, 5.2)
            particle_count = get_particle_amount(30)
            particle_lifetime = 0.48
            velocity_min = 1.5
            velocity_max = 5.0
            light_energy = 2.4
            light_range = 6.0
        "teleport":
            tint = Color(0.24, 0.88, 1.0)
            mesh = teleport_ring_mesh
            duration = 0.34
            start_scale = Vector3.ONE * 0.12
            end_scale = Vector3.ONE * 1.8
            particle_count = get_particle_amount(20)
            particle_lifetime = 0.36
            velocity_min = 1.0
            velocity_max = 3.4
            light_energy = 1.4
            light_range = 3.0
        _:
            return

    root.visible = true
    root.global_position = world_position
    if facing.length_squared() > 0.001 and kind == "slash":
        root.rotation.y = atan2(-facing.x, -facing.z)
    else:
        root.rotation = Vector3.ZERO
    mesh_instance.mesh = mesh
    mesh_instance.visible = true
    mesh_instance.rotation = Vector3(PI * 0.5, 0.0, 0.0) if kind == "explosion" else Vector3.ZERO
    mesh_instance.scale = start_scale
    material.albedo_color = tint
    material.emission = tint
    material.emission_energy_multiplier = 1.8 if kind != "slash" else 1.1
    mesh_instance.material_override = material

    particles.amount = maxi(2, particle_count)
    particles.lifetime = particle_lifetime
    particles.initial_velocity_min = velocity_min
    particles.initial_velocity_max = velocity_max
    particles.color = tint
    particles.emitting = false
    particles.visible = use_particles
    if use_particles:
        particles.restart()
        particles.emitting = true

    if is_instance_valid(light):
        light.visible = light_energy > 0.0 and kind != "slash"
        light.light_color = tint
        light.light_energy = light_energy
        light.omni_range = light_range

    var tween := create_tween()
    tween.set_parallel(true)
    tween.tween_property(mesh_instance, "scale", end_scale, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
    tween.tween_property(material, "albedo_color", Color(tint.r, tint.g, tint.b, 0.0), duration)
    if is_instance_valid(light) and light.visible:
        tween.tween_property(light, "light_energy", 0.0, minf(duration, 0.22))
    slot["busy"] = true
    slot["remaining"] = duration + 0.08
    slot["tween"] = tween
    slots[slot_index] = slot

    if kind == "explosion" and visual_quality > 0:
        var parent := get_parent()
        if is_instance_valid(parent) and parent.has_method("trigger_camera_shake"):
            parent.call("trigger_camera_shake", 0.10 if visual_quality == 1 else 0.15, 0.22)

func _get_available_slot() -> int:
    for i in range(slots.size()):
        if not bool((slots[i] as Dictionary).get("busy", false)):
            return i
    var oldest_index := 0
    var smallest_remaining := INF
    for i in range(slots.size()):
        var slot: Dictionary = slots[i]
        var remaining := float(slot.get("remaining", 0.0))
        if remaining < smallest_remaining:
            smallest_remaining = remaining
            oldest_index = i
    return oldest_index

func _build_shared_meshes() -> void:
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var segments := 14
    for i in range(segments):
        var a0 := lerpf(-1.12, 1.12, float(i) / float(segments))
        var a1 := lerpf(-1.12, 1.12, float(i + 1) / float(segments))
        var outer0 := Vector3(sinf(a0) * 0.95, cosf(a0) * 0.95, 0.0)
        var inner0 := Vector3(sinf(a0) * 0.76, cosf(a0) * 0.76, 0.0)
        var outer1 := Vector3(sinf(a1) * 0.95, cosf(a1) * 0.95, 0.0)
        var inner1 := Vector3(sinf(a1) * 0.76, cosf(a1) * 0.76, 0.0)
        surface.add_vertex(outer0)
        surface.add_vertex(inner0)
        surface.add_vertex(outer1)
        surface.add_vertex(inner0)
        surface.add_vertex(inner1)
        surface.add_vertex(outer1)
    surface.generate_normals()
    slash_mesh = surface.commit()

    explosion_ring_mesh = TorusMesh.new()
    explosion_ring_mesh.inner_radius = 0.88
    explosion_ring_mesh.outer_radius = 1.0
    explosion_ring_mesh.rings = 24
    explosion_ring_mesh.ring_segments = 6
    teleport_ring_mesh = TorusMesh.new()
    teleport_ring_mesh.inner_radius = 0.78
    teleport_ring_mesh.outer_radius = 0.92
    teleport_ring_mesh.rings = 20
    teleport_ring_mesh.ring_segments = 6
    spark_mesh = SphereMesh.new()
    spark_mesh.radius = 0.22
    spark_mesh.height = 0.44

func _build_pool() -> void:
    for i in range(POOL_SIZE):
        var root := Node3D.new()
        root.name = "EffectSlot_%02d" % i
        root.visible = false
        add_child(root)

        var mesh_instance := MeshInstance3D.new()
        mesh_instance.name = "EffectMesh"
        root.add_child(mesh_instance)

        var material := StandardMaterial3D.new()
        material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        material.albedo_color = Color.WHITE
        material.emission_enabled = true
        material.emission = Color.WHITE
        material.emission_energy_multiplier = 1.5
        mesh_instance.material_override = material

        var particles := CPUParticles3D.new()
        particles.name = "EffectParticles"
        particles.one_shot = true
        particles.explosiveness = 0.9
        particles.lifetime = 0.42
        particles.local_coords = true
        particles.emitting = false
        particles.visible = false
        particles.direction = Vector3.UP
        particles.spread = 180.0
        particles.initial_velocity_min = 1.0
        particles.initial_velocity_max = 3.0
        particles.gravity = Vector3(0.0, -2.5, 0.0)
        particles.scale_min = 0.06
        particles.scale_max = 0.15
        var process := ParticleProcessMaterial.new()
        process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
        process.emission_sphere_radius = 0.28
        process.direction = Vector3.UP
        process.spread = 180.0
        process.initial_velocity_min = 1.0
        process.initial_velocity_max = 3.0
        process.gravity = Vector3(0.0, -2.5, 0.0)
        process.scale_min = 0.06
        process.scale_max = 0.15
        particles.process_material = process
        var particle_mesh := SphereMesh.new()
        particle_mesh.radius = 0.07
        particle_mesh.height = 0.14
        var particle_material := StandardMaterial3D.new()
        particle_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        particle_material.albedo_color = Color.WHITE
        particle_material.emission_enabled = true
        particle_material.emission = Color.WHITE
        particle_material.emission_energy_multiplier = 1.4
        particle_mesh.material = particle_material
        particles.draw_pass_1 = particle_mesh
        root.add_child(particles)

        var light := OmniLight3D.new()
        light.name = "EffectFlash"
        light.visible = false
        light.light_energy = 0.0
        light.omni_range = 3.0
        root.add_child(light)

        slots.append({
            "root": root,
            "mesh": mesh_instance,
            "material": material,
            "particles": particles,
            "light": light,
            "busy": false,
            "remaining": 0.0
        })
