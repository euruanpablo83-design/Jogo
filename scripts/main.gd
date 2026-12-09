extends Node3D

const PlayerScript = preload("res://scripts/player.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const JoystickScript = preload("res://scripts/virtual_joystick.gd")
const WildlifeScript = preload("res://scripts/wildlife.gd")
const NPCScript = preload("res://scripts/npc.gd")
const ChestScript = preload("res://scripts/treasure_chest.gd")
const MinimapScript = preload("res://scripts/minimap.gd")
const VisualEffectsScript = preload("res://scripts/visual_effects.gd")

var hero: EldoriaPlayer
var camera: Camera3D
var visual_effects: Node3D
var camera_shake_timer: float = 0.0
var camera_shake_strength: float = 0.0
var health_label: Label
var health_bar: ProgressBar
var level_label: Label
var xp_label: Label
var xp_bar: ProgressBar
var mana_label: Label
var mana_bar: ProgressBar
var gold_label: Label
var context_interactions_suppressed: bool = false
var world_info_timer: float = 0.0
var fireball_button: Button
var blast_button: Button
var blink_button: Button
var dodge_button: Button
var minimap: Control
var hud_font: Font
var attack_button: Button
var attack_held: bool = false
var message_label: Label
var move_joystick: EldoriaVirtualJoystick
var interact_button: Button
var dialogue_panel: PanelContainer
var dialogue_label: Label
var nearby_npc: Node3D
var nearby_chest: Node3D
var inventory_button: Button
var inventory_panel: PanelContainer
var inventory_label: Label
var gear_buttons_container: VBoxContainer
var inventory_content_box: VBoxContainer
var pause_button: Button
var hud_safe_root: Control
var pause_layer: CanvasLayer
var pause_overlay: ColorRect
var pause_panel: PanelContainer
var pause_brightness_label: Label
var pause_debug_check: CheckBox
var pause_quality_option: OptionButton
var pause_status_label: Label
var pause_exit_dialog: ConfirmationDialog
var return_to_pause_after_inventory: bool = false
var camera_yaw: float = 0.785
var camera_pitch: float = 0.95
var camera_distance: float = 13.5
const CHUNK_SIZE: float = 32.0
const LOAD_RADIUS: int = 1
const UNLOAD_RADIUS: int = 2
var loaded_chunks: Dictionary = {}
var chunk_update_timer: float = 0.0
var population_timer: float = 2.0
var hostile_respawn_timer: float = -1.0
var spawn_rng := RandomNumberGenerator.new()
var grass_patch_mesh: ArrayMesh
const MAX_HOSTILES: int = 7
const MAX_WILDLIFE: int = 3
const MAX_POPULATION: int = MAX_HOSTILES + MAX_WILDLIFE

func _ready() -> void:
    _create_environment()
    visual_effects = VisualEffectsScript.new()
    visual_effects.name = "VisualEffects"
    add_child(visual_effects)
    visual_effects.add_to_group("visual_effects")
    _create_player()
    _update_chunks(true)
    spawn_rng.randomize()
    _spawn_enemies()
    _spawn_treasure_chests()
    _spawn_village_npcs()
    _create_camera()
    _create_hud()
    _refresh_hud()

func _process(delta: float) -> void:
    if hostile_respawn_timer >= 0.0:
        hostile_respawn_timer -= delta
        if hostile_respawn_timer <= 0.0:
            hostile_respawn_timer = -1.0
            _spawn_enemy_camps()
    population_timer -= delta
    if population_timer <= 0.0 and is_instance_valid(hero):
        population_timer = 2.5
        _maintain_population()
    chunk_update_timer -= delta
    if chunk_update_timer <= 0.0 and is_instance_valid(hero):
        chunk_update_timer = 0.75
        _update_chunks(false)
    if is_instance_valid(hero) and is_instance_valid(camera):
        _update_interaction_prompt()
        world_info_timer -= delta
        if world_info_timer <= 0.0:
            world_info_timer = 0.5
            _refresh_world_info()
        if is_instance_valid(move_joystick):
            hero.move_input = move_joystick.value
        if is_instance_valid(attack_button):
            attack_button.modulate = Color.WHITE if hero.attack_cooldown <= 0.0 else Color(0.68, 0.74, 0.80, 0.88)
        _refresh_skill_buttons()
        if attack_held and hero.attack_cooldown <= 0.0 and not hero.attacking:
            hero.attack()
        hero.camera_yaw = camera_yaw
        var target := hero.global_position + Vector3(0.0, 0.8, 0.0)
        var horizontal := cos(camera_pitch) * camera_distance
        var offset := Vector3(sin(camera_yaw) * horizontal, sin(camera_pitch) * camera_distance, cos(camera_yaw) * horizontal)
        var shake_offset := Vector3.ZERO
        if camera_shake_timer > 0.0:
            camera_shake_timer = maxf(0.0, camera_shake_timer - delta)
            var shake_fade := camera_shake_timer / 0.24
            shake_offset = Vector3(
                randf_range(-1.0, 1.0),
                randf_range(-0.65, 0.65),
                randf_range(-1.0, 1.0)
            ) * camera_shake_strength * shake_fade
        camera.global_position = camera.global_position.lerp(target + offset + shake_offset, minf(1.0, delta * 7.0))
        camera.look_at(target, Vector3.UP)


func trigger_camera_shake(strength: float, duration: float) -> void:
    if is_instance_valid(visual_effects) and int(visual_effects.get("visual_quality")) <= 0:
        return
    camera_shake_strength = maxf(camera_shake_strength, clampf(strength, 0.0, 0.25))
    camera_shake_timer = maxf(camera_shake_timer, clampf(duration, 0.0, 0.35))


func _update_chunks(force: bool) -> void:
    if not is_instance_valid(hero):
        return
    var center := Vector2i(floori((hero.global_position.x + CHUNK_SIZE * 0.5) / CHUNK_SIZE), floori((hero.global_position.z + CHUNK_SIZE * 0.5) / CHUNK_SIZE))
    for x in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
        for z in range(-LOAD_RADIUS, LOAD_RADIUS + 1):
            var coord := center + Vector2i(x, z)
            if not loaded_chunks.has(coord):
                _generate_chunk(coord)
    var remove_keys: Array = []
    for key in loaded_chunks.keys():
        var coord: Vector2i = key
        if abs(coord.x - center.x) > UNLOAD_RADIUS or abs(coord.y - center.y) > UNLOAD_RADIUS:
            remove_keys.append(coord)
    for key in remove_keys:
        var node: Node3D = loaded_chunks[key]
        if is_instance_valid(node):
            node.queue_free()
        loaded_chunks.erase(key)

func _generate_chunk(coord: Vector2i) -> void:
    var chunk := Node3D.new()
    chunk.name = "Chunk_%d_%d" % [coord.x, coord.y]
    chunk.position = Vector3(float(coord.x) * CHUNK_SIZE, 0.0, float(coord.y) * CHUNK_SIZE)
    add_child(chunk)
    loaded_chunks[coord] = chunk

    var ground := StaticBody3D.new()
    var terrain_tool := SurfaceTool.new()
    terrain_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    const GRID := 16
    const STEP := CHUNK_SIZE / float(GRID)
    for z in range(GRID):
        for x in range(GRID):
            var x0 := -CHUNK_SIZE * 0.5 + float(x) * STEP
            var x1 := x0 + STEP
            var z0 := -CHUNK_SIZE * 0.5 + float(z) * STEP
            var z1 := z0 + STEP
            var wx0 := chunk.position.x + x0
            var wx1 := chunk.position.x + x1
            var wz0 := chunk.position.z + z0
            var wz1 := chunk.position.z + z1
            var p00 := Vector3(x0, _terrain_height(wx0, wz0), z0)
            var p10 := Vector3(x1, _terrain_height(wx1, wz0), z0)
            var p01 := Vector3(x0, _terrain_height(wx0, wz1), z1)
            var p11 := Vector3(x1, _terrain_height(wx1, wz1), z1)
            # Dois triangulos com UVs de mundo consistentes. A normal e calculada da geometria inclinada.
            terrain_tool.set_color(_terrain_color(wx0, wz0)); terrain_tool.set_uv(Vector2(wx0 * 0.72, wz0 * 0.72)); terrain_tool.add_vertex(p00)
            terrain_tool.set_color(_terrain_color(wx0, wz1)); terrain_tool.set_uv(Vector2(wx0 * 0.72, wz1 * 0.72)); terrain_tool.add_vertex(p01)
            terrain_tool.set_color(_terrain_color(wx1, wz0)); terrain_tool.set_uv(Vector2(wx1 * 0.72, wz0 * 0.72)); terrain_tool.add_vertex(p10)
            terrain_tool.set_color(_terrain_color(wx1, wz0)); terrain_tool.set_uv(Vector2(wx1 * 0.72, wz0 * 0.72)); terrain_tool.add_vertex(p10)
            terrain_tool.set_color(_terrain_color(wx0, wz1)); terrain_tool.set_uv(Vector2(wx0 * 0.72, wz1 * 0.72)); terrain_tool.add_vertex(p01)
            terrain_tool.set_color(_terrain_color(wx1, wz1)); terrain_tool.set_uv(Vector2(wx1 * 0.72, wz1 * 0.72)); terrain_tool.add_vertex(p11)
    terrain_tool.generate_normals()
    var terrain_mesh := terrain_tool.commit()
    var ground_mesh := MeshInstance3D.new()
    ground_mesh.mesh = terrain_mesh
    var terrain_material := StandardMaterial3D.new()
    terrain_material.vertex_color_use_as_albedo = true
    terrain_material.albedo_texture = load("res://assets/textures/Grass001.jpg")
    terrain_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    terrain_material.roughness = 1.0
    terrain_material.uv1_scale = Vector3.ONE
    terrain_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    ground_mesh.material_override = terrain_material
    ground_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    ground.add_child(ground_mesh)
    # Colisão de altura nativa: mais estável para CharacterBody3D em Android
    # do que uma malha trimesh criada a partir de triângulos soltos.
    var terrain_collision := CollisionShape3D.new()
    var height_shape := HeightMapShape3D.new()
    height_shape.map_width = GRID + 1
    height_shape.map_depth = GRID + 1
    var height_data := PackedFloat32Array()
    for hz in range(GRID + 1):
        for hx in range(GRID + 1):
            var sample_x := chunk.position.x - CHUNK_SIZE * 0.5 + float(hx) * STEP
            var sample_z := chunk.position.z - CHUNK_SIZE * 0.5 + float(hz) * STEP
            height_data.append(_terrain_height(sample_x, sample_z))
    height_shape.map_data = height_data
    terrain_collision.shape = height_shape
    terrain_collision.scale = Vector3(STEP, 1.0, STEP)
    ground.add_child(terrain_collision)
    # Piso apenas visual, sem colisão duplicada atravessando as encostas.
    var safety_visual := MeshInstance3D.new()
    var safety_mesh := PlaneMesh.new()
    safety_mesh.size = Vector2(CHUNK_SIZE, CHUNK_SIZE)
    safety_visual.mesh = safety_mesh
    safety_visual.position.y = -2.35
    var safety_material := StandardMaterial3D.new()
    safety_material.albedo_color = Color(0.12, 0.20, 0.09)
    safety_material.roughness = 1.0
    safety_visual.material_override = safety_material
    ground.add_child(safety_visual)
    chunk.add_child(ground)
    if coord.y == 0:
        _create_dirt_path(chunk)

    var rng := RandomNumberGenerator.new()
    rng.seed = int(hash("%d:%d:Eldoria" % [coord.x, coord.y]))
    var grass_transforms: Array[Transform3D] = []
    for i in range(16):
        var local := Vector3(rng.randf_range(-14.5, 14.5), 0.0, rng.randf_range(-14.5, 14.5))
        local.y = _terrain_height(chunk.position.x + local.x, chunk.position.z + local.z)
        if local.length() < 4.0 and coord == Vector2i.ZERO:
            continue
        var roll := rng.randf()
        var biome_name := _biome_at(chunk.position.x + local.x, chunk.position.z + local.z)
        if biome_name == "Deserto":
            if roll < 0.18:
                _create_rock(local, chunk)
            elif roll < 0.34:
                _create_bush(local, chunk)
            else:
                _create_grass_patch(local, chunk, grass_transforms)
        elif biome_name == "Montanhas":
            if roll < 0.16:
                _create_tree(local, chunk)
            elif roll < 0.72:
                _create_rock(local, chunk)
            else:
                _create_grass_patch(local, chunk, grass_transforms)
        elif biome_name == "Planícies":
            if roll < 0.18:
                _create_tree(local, chunk)
            elif roll < 0.36:
                _create_bush(local, chunk)
            else:
                _create_grass_patch(local, chunk, grass_transforms)
        elif roll < 0.43:
            _create_tree(local, chunk)
        elif roll < 0.68:
            _create_bush(local, chunk)
        elif roll < 0.84:
            _create_rock(local, chunk)
        else:
            _create_grass_patch(local, chunk, grass_transforms)
    for i in range(3):
        var hill_pos := Vector3(rng.randf_range(-12.0, 12.0), 0.0, rng.randf_range(-12.0, 12.0))
        hill_pos.y = _terrain_height(chunk.position.x + hill_pos.x, chunk.position.z + hill_pos.z)
        if hill_pos.length() > 7.0:
            _create_terrain_hill(hill_pos, rng, chunk)
    if coord == Vector2i.ZERO:
        _create_village(chunk)
    elif rng.randf() < 0.08:
        var ruin_pos := Vector3(rng.randf_range(-11.0, 11.0), 0.0, rng.randf_range(-11.0, 11.0))
        ruin_pos.y = _terrain_height(chunk.position.x + ruin_pos.x, chunk.position.z + ruin_pos.z)
        _create_ruin(ruin_pos, chunk, rng)
    for i in range(10):
        var grass_pos := Vector3(rng.randf_range(-15.0, 15.0), 0.0, rng.randf_range(-15.0, 15.0))
        grass_pos.y = _terrain_height(chunk.position.x + grass_pos.x, chunk.position.z + grass_pos.z)
        _create_grass_patch(grass_pos, chunk, grass_transforms)

    # Um unico MultiMesh por chunk substitui centenas de MeshInstance3D de grama.
    if not grass_transforms.is_empty():
        var grass_multimesh := MultiMesh.new()
        grass_multimesh.transform_format = MultiMesh.TRANSFORM_3D
        grass_multimesh.mesh = _get_grass_patch_mesh()
        grass_multimesh.instance_count = grass_transforms.size()
        for grass_index in range(grass_transforms.size()):
            grass_multimesh.set_instance_transform(grass_index, grass_transforms[grass_index])
        var grass_instance := MultiMeshInstance3D.new()
        grass_instance.multimesh = grass_multimesh
        var grass_material := StandardMaterial3D.new()
        grass_material.albedo_color = Color(0.20, 0.34, 0.11)
        grass_material.roughness = 1.0
        grass_instance.material_override = grass_material
        grass_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
        chunk.add_child(grass_instance)



func _create_dirt_path(parent: Node3D) -> void:
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    const SEGMENTS := 32
    const HALF_WIDTH := 1.15
    for i in range(SEGMENTS):
        var x0 := -CHUNK_SIZE * 0.5 + float(i) * CHUNK_SIZE / float(SEGMENTS)
        var x1 := -CHUNK_SIZE * 0.5 + float(i + 1) * CHUNK_SIZE / float(SEGMENTS)
        var wx0 := parent.position.x + x0
        var wx1 := parent.position.x + x1
        var zc0 := sin(wx0 * 0.075) * 1.25
        var zc1 := sin(wx1 * 0.075) * 1.25
        var a := Vector3(x0, _terrain_height(wx0, parent.position.z + zc0 - HALF_WIDTH) + 0.035, zc0 - HALF_WIDTH)
        var b := Vector3(x0, _terrain_height(wx0, parent.position.z + zc0 + HALF_WIDTH) + 0.035, zc0 + HALF_WIDTH)
        var d := Vector3(x1, _terrain_height(wx1, parent.position.z + zc1 - HALF_WIDTH) + 0.035, zc1 - HALF_WIDTH)
        var e := Vector3(x1, _terrain_height(wx1, parent.position.z + zc1 + HALF_WIDTH) + 0.035, zc1 + HALF_WIDTH)
        tool.set_uv(Vector2(float(i) * 0.22, 0.0)); tool.add_vertex(a)
        tool.set_uv(Vector2(float(i) * 0.22, 1.0)); tool.add_vertex(b)
        tool.set_uv(Vector2(float(i + 1) * 0.22, 0.0)); tool.add_vertex(d)
        tool.set_uv(Vector2(float(i + 1) * 0.22, 0.0)); tool.add_vertex(d)
        tool.set_uv(Vector2(float(i) * 0.22, 1.0)); tool.add_vertex(b)
        tool.set_uv(Vector2(float(i + 1) * 0.22, 1.0)); tool.add_vertex(e)
    tool.generate_normals()
    var path_mesh := MeshInstance3D.new()
    path_mesh.mesh = tool.commit()
    var path_material := StandardMaterial3D.new()
    path_material.albedo_texture = load("res://assets/textures/Ground037.jpg")
    _apply_pbr_maps(path_material, "Ground037")
    path_material.uv1_scale = Vector3(1.0, 1.0, 1.0)
    path_material.roughness = 1.0
    path_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    path_mesh.material_override = path_material
    path_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(path_mesh)


func _biome_at(x: float, z: float) -> String:
    if z < -105.0:
        return "Neve"
    if x > 105.0:
        return "Deserto"
    if x < -105.0:
        return "Montanhas"
    if z > 105.0:
        return "Planícies"
    return "Floresta"

func _apply_pbr_maps(material: StandardMaterial3D, material_name: String) -> void:
    var normal_path := "res://assets/textures/" + material_name + "_normal.jpg"
    var roughness_path := "res://assets/textures/" + material_name + "_roughness.jpg"
    var normal_map := load(normal_path) as Texture2D
    var roughness_map := load(roughness_path) as Texture2D
    if normal_map != null:
        material.normal_enabled = true
        material.normal_texture = normal_map
    if roughness_map != null:
        material.roughness_texture = roughness_map

func _terrain_color(x: float, z: float) -> Color:
    var broad := sin(x * 0.19) * cos(z * 0.17)
    var detail := sin(x * 0.83 + z * 0.61) * cos(z * 0.72)
    var t := clampf(0.48 + broad * 0.22 + detail * 0.12, 0.0, 1.0)
    var forest := Color(0.54 + t * 0.06, 0.61 + t * 0.06, 0.43 + t * 0.07, 1.0)
    match _biome_at(x, z):
        "Neve":
            return Color(0.72, 0.79, 0.88, 1.0)
        "Deserto":
            return Color(0.78, 0.66, 0.46, 1.0)
        "Montanhas":
            return Color(0.58, 0.61, 0.58, 1.0)
        "Planícies":
            return Color(0.65, 0.73, 0.50, 1.0)
    return forest

func _terrain_height(x: float, z: float) -> float:
    var broad := sin(x * 0.075) * cos(z * 0.068) * 1.45
    var rolling := sin((x + z) * 0.15) * cos((x - z) * 0.13) * 0.42
    var detail := sin(x * 0.43 + z * 0.27) * 0.12
    var biome_elevation := 2.8 if _biome_at(x, z) == "Montanhas" else (0.45 if _biome_at(x, z) == "Neve" else 0.0)
    return broad + rolling + detail + biome_elevation

# Retorna a altura da superficie triangulada que o jogador realmente ve.
# A interpolacao segue exatamente a diagonal usada na malha do terreno.
func _terrain_mesh_height(world_x: float, world_z: float) -> float:
    const GRID := 16
    const STEP := CHUNK_SIZE / float(GRID)
    var chunk_x := floori((world_x + CHUNK_SIZE * 0.5) / CHUNK_SIZE)
    var chunk_z := floori((world_z + CHUNK_SIZE * 0.5) / CHUNK_SIZE)
    var chunk_origin_x := float(chunk_x) * CHUNK_SIZE
    var chunk_origin_z := float(chunk_z) * CHUNK_SIZE
    var gx := clampf((world_x - (chunk_origin_x - CHUNK_SIZE * 0.5)) / STEP, 0.0, float(GRID))
    var gz := clampf((world_z - (chunk_origin_z - CHUNK_SIZE * 0.5)) / STEP, 0.0, float(GRID))
    var ix := mini(floori(gx), GRID - 1)
    var iz := mini(floori(gz), GRID - 1)
    var fx := clampf(gx - float(ix), 0.0, 1.0)
    var fz := clampf(gz - float(iz), 0.0, 1.0)
    var x0 := chunk_origin_x - CHUNK_SIZE * 0.5 + float(ix) * STEP
    var z0 := chunk_origin_z - CHUNK_SIZE * 0.5 + float(iz) * STEP
    var h00 := _terrain_height(x0, z0)
    var h10 := _terrain_height(x0 + STEP, z0)
    var h01 := _terrain_height(x0, z0 + STEP)
    var h11 := _terrain_height(x0 + STEP, z0 + STEP)
    if fx + fz <= 1.0:
        return h00 + fx * (h10 - h00) + fz * (h01 - h00)
    return h11 + (1.0 - fx) * (h01 - h11) + (1.0 - fz) * (h10 - h11)

func _create_terrain_hill(pos: Vector3, rng: RandomNumberGenerator, parent: Node3D) -> void:
    var hill := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = 1.0
    mesh.height = 1.0
    hill.mesh = mesh
    hill.position = pos
    hill.scale = Vector3(rng.randf_range(3.5, 6.0), rng.randf_range(0.75, 1.35), rng.randf_range(3.5, 6.0))
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.16, 0.25, 0.105)
    material.roughness = 1.0
    hill.material_override = material
    parent.add_child(hill)

func _create_village(parent: Node3D) -> void:
    # Vila inicial fixa, distribuida ao redor do caminho e fora do ponto de spawn.
    var specs := [
        ["res://assets/village/House_1.glb", Vector2(-9.0, -8.0), 0.25, 1.0],
        ["res://assets/village/House_2.glb", Vector2(9.0, -8.0), -0.25, 1.0],
        ["res://assets/village/Inn.glb", Vector2(-9.0, 9.0), 0.0, 1.0],
        ["res://assets/village/Blacksmith.glb", Vector2(9.0, 9.0), PI, 1.0],
        ["res://assets/village/MarketStand_1.glb", Vector2(-3.8, 6.0), 0.2, 0.85],
        ["res://assets/village/Well.glb", Vector2(4.0, 5.5), 0.0, 0.85]
    ]
    for spec in specs:
        _place_building(str(spec[0]), spec[1], float(spec[2]), float(spec[3]), parent)


func _create_ruin(pos: Vector3, parent: Node3D, rng: RandomNumberGenerator) -> void:
    var choices := [
        "res://assets/village/House_1.glb",
        "res://assets/village/House_2.glb",
        "res://assets/village/House_3.glb",
        "res://assets/village/Inn.glb",
        "res://assets/village/Blacksmith.glb",
        "res://assets/village/MarketStand_1.glb",
        "res://assets/village/Mill.glb",
        "res://assets/village/Stable.glb",
        "res://assets/village/Well.glb",
        "res://assets/village/Bell_Tower.glb"
    ]
    var path: String = choices[rng.randi_range(0, choices.size() - 1)]
    _place_building(path, Vector2(pos.x, pos.z), rng.randf_range(0.0, TAU), 1.0, parent)


func _place_building(path: String, local_xz: Vector2, rotation_y: float, scale_factor: float, parent: Node3D) -> void:
    if not ResourceLoader.exists(path):
        return
    var packed := load(path) as PackedScene
    if packed == null:
        return
    var structure := packed.instantiate() as Node3D
    if structure == null:
        return
    structure.position = Vector3(
        local_xz.x,
        _terrain_mesh_height(parent.position.x + local_xz.x, parent.position.z + local_xz.y),
        local_xz.y
    )
    structure.rotation.y = rotation_y
    structure.scale = Vector3.ONE * scale_factor
    parent.add_child(structure)

    # Collider aproximado pelo volume real dos meshes do modelo importado.
    var bounds := _scene_mesh_bounds(structure, structure)
    if bounds.size.x > 0.4 and bounds.size.z > 0.4 and bounds.size.y > 0.4:
        var building_body := StaticBody3D.new()
        building_body.name = "BuildingCollision"
        structure.add_child(building_body)
        var collision := CollisionShape3D.new()
        var box := BoxShape3D.new()
        box.size = Vector3(maxf(bounds.size.x, 0.8), maxf(bounds.size.y, 1.0), maxf(bounds.size.z, 0.8))
        collision.shape = box
        collision.position = bounds.position + bounds.size * 0.5
        building_body.add_child(collision)

func _spawn_village_npcs() -> void:
    var models := [
        "res://assets/npcs/Knight.glb",
        "res://assets/npcs/Barbarian.glb",
        "res://assets/npcs/Mage.glb",
        "res://assets/npcs/Rogue.glb"
    ]
    for i in range(4):
        var path: String = models[i]
        if not ResourceLoader.exists(path):
            continue
        var packed := load(path) as PackedScene
        if packed == null:
            continue
        var npc := NPCScript.new()
        npc.name = "Viajante_%d" % (i + 1)
        var model := packed.instantiate() as Node3D
        if model == null:
            continue
        var npc_bounds := _scene_mesh_bounds(model, model)
        var horizontal_size := maxf(npc_bounds.size.x, npc_bounds.size.z)
        if npc_bounds.size.y >= 0.25 and npc_bounds.size.y <= 8.0 and horizontal_size >= 0.15 and horizontal_size <= 8.0:
            var height_scale := 1.65 / npc_bounds.size.y
            var width_scale := 1.0 / horizontal_size
            var model_scale := clampf(minf(height_scale, width_scale), 0.005, 3.0)
            model.scale = Vector3.ONE * model_scale
            model.position.y = -npc_bounds.position.y * model_scale
        else:
            model.scale = Vector3.ONE * 0.0001
        npc.add_child(model)
        npc.position = _random_spawn_position(6.0, 13.0)
        add_child(npc)

func _create_environment() -> void:
    var world_env := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_SKY
    environment.sky = Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.16, 0.30, 0.48)
    sky_material.sky_horizon_color = Color(0.66, 0.76, 0.80)
    sky_material.ground_bottom_color = Color(0.12, 0.17, 0.12)
    sky_material.ground_horizon_color = Color(0.48, 0.56, 0.43)
    sky_material.sun_angle_max = 18.0
    environment.sky.sky_material = sky_material
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color(0.62, 0.69, 0.76)
    environment.ambient_light_energy = 0.62
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    environment.tonemap_exposure = 1.08
    environment.tonemap_white = 5.0
    environment.ssr_enabled = false
    environment.sdfgi_enabled = false
    environment.glow_enabled = false
    environment.fog_enabled = true
    environment.fog_light_color = Color(0.56, 0.66, 0.58)
    environment.fog_density = 0.006
    environment.fog_sky_affect = 0.35
    world_env.environment = environment
    add_child(world_env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
    sun.light_energy = 1.35
    sun.light_color = Color(1.0, 0.91, 0.77)
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 32.0
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
    sun.shadow_bias = 0.035
    add_child(sun)

func _create_ground() -> void:
    var ground := StaticBody3D.new()
    ground.name = "Ground"
    var mesh_instance := MeshInstance3D.new()
    var mesh := PlaneMesh.new()
    mesh.size = Vector2(90.0, 90.0)
    mesh_instance.mesh = mesh
    var ground_shader := Shader.new()
    ground_shader.code = """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
float hash(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
    vec2 p = UV * 90.0;
    float broad = noise(p * 0.075);
    float fine = noise(p * 1.8);
    float fleck = noise(p * 8.0);
    vec3 dark_grass = vec3(0.105, 0.19, 0.085);
    vec3 light_grass = vec3(0.29, 0.39, 0.19);
    vec3 base = mix(dark_grass, light_grass, broad * 0.55 + fine * 0.28);
    base += (fleck - 0.5) * 0.075;
    ALBEDO = base;
    ROUGHNESS = 0.96;
}
"""
    var material := ShaderMaterial.new()
    material.shader = ground_shader
    mesh_instance.material_override = material
    ground.add_child(mesh_instance)
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(90.0, 1.0, 90.0)
    collision.shape = shape
    collision.position.y = -0.5
    ground.add_child(collision)
    add_child(ground)

func _create_forest() -> void:
    for x in range(-7, 8):
        for z in range(-7, 8):
            if abs(x) < 2 and abs(z) < 2:
                continue
            if (x * 7 + z * 11) % 4 == 0:
                _create_tree(Vector3(x * 3.2, 0.0, z * 3.2))
    for i in range(24):
        var x := float((i * 13) % 37 - 18)
        var z := float((i * 19) % 37 - 18)
        if Vector2(x, z).length() > 5.0:
            _create_rock(Vector3(x, 0.0, z))
    for i in range(110):
        var gx := float((i * 17) % 43 - 21) * 0.72
        var gz := float((i * 29) % 43 - 21) * 0.72
        if Vector2(gx, gz).length() > 2.5:
            _create_grass_patch(Vector3(gx, 0.0, gz))
    for i in range(34):
        var bx := float((i * 23) % 39 - 19)
        var bz := float((i * 31) % 39 - 19)
        if Vector2(bx, bz).length() > 4.0:
            _create_bush(Vector3(bx, 0.0, bz))

func _create_tree(pos: Vector3, parent: Node3D = null) -> void:
    var tree_parent := parent if parent != null else self
    var world_x := pos.x + (parent.global_position.x if parent != null else 0.0)
    var world_z := pos.z + (parent.global_position.z if parent != null else 0.0)
    pos.y = _terrain_mesh_height(world_x, world_z)

    var rng := RandomNumberGenerator.new()
    rng.seed = int(hash("EldoriaTree:%0.3f:%0.3f" % [world_x, world_z]))
    var choices: Array[String] = []
    match _biome_at(world_x, world_z):
        "Neve":
            choices = ["res://assets/nature/PineTree_Snow_1.glb", "res://assets/nature/PineTree_Snow_2.glb", "res://assets/nature/BirchTree_Snow_1.glb", "res://assets/nature/BirchTree_Snow_2.glb"]
        "Montanhas":
            choices = ["res://assets/nature/PineTree_1.glb", "res://assets/nature/PineTree_2.glb", "res://assets/nature/PineTree_3.glb"]
        "Planícies":
            choices = ["res://assets/nature/BirchTree_1.glb", "res://assets/nature/BirchTree_2.glb", "res://assets/nature/BirchTree_3.glb", "res://assets/nature/BirchTree_Autumn_1.glb"]
        "Deserto":
            choices = ["res://assets/nature/PalmTree_1.glb", "res://assets/nature/PalmTree_2.glb"]
        _:
            choices = ["res://assets/nature/CommonTree_1.glb", "res://assets/nature/CommonTree_2.glb", "res://assets/nature/CommonTree_3.glb", "res://assets/nature/CommonTree_4.glb", "res://assets/nature/CommonTree_5.glb", "res://assets/nature/CommonTree_Autumn_1.glb"]

    var model_path: String = choices[rng.randi_range(0, choices.size() - 1)]
    var tree_root := Node3D.new()
    tree_root.name = "TexturedTree"
    tree_root.position = pos
    tree_root.rotation.y = rng.randf_range(0.0, TAU)
    tree_root.scale = Vector3.ONE * rng.randf_range(0.88, 1.12)

    var packed := load(model_path) as PackedScene if ResourceLoader.exists(model_path) else null
    if packed != null:
        var model := packed.instantiate() as Node3D
        if model != null:
            tree_root.add_child(model)
            _apply_tree_surface_textures(model)
            var bounds := _scene_mesh_bounds(model, model)
            var horizontal_size := maxf(bounds.size.x, bounds.size.z)
            if bounds.size.y > 0.25 and horizontal_size > 0.15:
                var model_scale := clampf(minf(rng.randf_range(4.5, 5.8) / bounds.size.y, 5.2 / horizontal_size), 0.005, 8.0)
                model.scale = Vector3.ONE * model_scale
                model.position = -bounds.position * model_scale
                tree_parent.add_child(tree_root)
                return
            model.queue_free()

    # Fallback visual if an external model is unavailable or has invalid bounds.
    var bark := StandardMaterial3D.new()
    bark.albedo_color = Color(0.24, 0.125, 0.065)
    bark.roughness = 0.96
    var trunk := MeshInstance3D.new()
    var trunk_mesh := CylinderMesh.new()
    trunk_mesh.top_radius = 0.14
    trunk_mesh.bottom_radius = 0.24
    trunk_mesh.height = 1.75
    trunk.mesh = trunk_mesh
    trunk.position.y = 0.875
    trunk.material_override = bark
    tree_root.add_child(trunk)
    var foliage := StandardMaterial3D.new()
    foliage.albedo_color = Color(0.09, 0.29, 0.11)
    foliage.roughness = 0.92
    for layer_index in range(3):
        var crown := MeshInstance3D.new()
        var crown_mesh := SphereMesh.new()
        crown_mesh.radius = 0.92 - float(layer_index) * 0.13
        crown_mesh.height = 1.42 - float(layer_index) * 0.16
        crown_mesh.radial_segments = 8
        crown_mesh.rings = 4
        crown.mesh = crown_mesh
        crown.position = Vector3(0.0, 1.95 + float(layer_index) * 0.52, 0.0)
        crown.material_override = foliage
        tree_root.add_child(crown)
    tree_parent.add_child(tree_root)


func _apply_tree_surface_textures(root: Node) -> void:
    var bark := StandardMaterial3D.new()
    bark.albedo_texture = load("res://assets/textures/TreeBark.jpg") as Texture2D
    bark.normal_enabled = true
    bark.normal_texture = load("res://assets/textures/TreeBark_normal.jpg") as Texture2D
    bark.roughness_texture = load("res://assets/textures/TreeBark_roughness.jpg") as Texture2D
    bark.roughness = 0.96
    bark.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    var leaves := StandardMaterial3D.new()
    leaves.albedo_texture = load("res://assets/textures/TreeFoliage.jpg") as Texture2D
    leaves.roughness = 0.88
    leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
    leaves.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    _assign_tree_materials_recursive(root, bark, leaves)

func _assign_tree_materials_recursive(node: Node, bark: StandardMaterial3D, leaves: StandardMaterial3D) -> void:
    if node is MeshInstance3D:
        var mesh_node := node as MeshInstance3D
        var label := (String(mesh_node.name) + " " + String(mesh_node.mesh.resource_name if mesh_node.mesh != null else "")).to_lower()
        var has_leaf_name := label.contains("leaf") or label.contains("leaves") or label.contains("foliage") or label.contains("crown")
        var has_bark_name := label.contains("bark") or label.contains("trunk") or label.contains("wood")
        if mesh_node.mesh != null:
            for surface in range(mesh_node.mesh.get_surface_count()):
                var source_material := mesh_node.get_active_material(surface)
                var material_name := source_material.resource_name.to_lower() if source_material != null else ""
                if material_name.contains("leaf") or material_name.contains("foliage"):
                    has_leaf_name = true
                elif material_name.contains("bark") or material_name.contains("trunk") or material_name.contains("wood"):
                    has_bark_name = true
            if has_leaf_name:
                mesh_node.material_override = leaves
            elif has_bark_name:
                mesh_node.material_override = bark
    for child in node.get_children():
        _assign_tree_materials_recursive(child, bark, leaves)

func _create_rock(pos: Vector3, parent: Node3D = null) -> void:
    var target_parent := parent if parent != null else self
    var rng := RandomNumberGenerator.new()
    rng.seed = int(hash("EldoriaRock:%0.3f:%0.3f" % [pos.x, pos.z]))
    var biome := _biome_at(pos.x + (parent.global_position.x if parent != null else 0.0), pos.z + (parent.global_position.z if parent != null else 0.0))
    var choices := ["res://assets/nature/Rock_1.glb", "res://assets/nature/Rock_2.glb", "res://assets/nature/Rock_3.glb", "res://assets/nature/Rock_4.glb"]
    if biome == "Floresta":
        choices.append_array(["res://assets/nature/Rock_Moss_1.glb", "res://assets/nature/Rock_Moss_2.glb", "res://assets/nature/Rock_Moss_3.glb"])
    var path: String = choices[rng.randi_range(0, choices.size() - 1)]
    var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
    if packed != null:
        var model := packed.instantiate() as Node3D
        if model != null:
            var bounds := _scene_mesh_bounds(model, model)
            var horizontal_size := maxf(bounds.size.x, bounds.size.z)
            if bounds.size.y > 0.05 and horizontal_size > 0.05:
                var scale_factor := clampf(0.9 / maxf(bounds.size.y, horizontal_size), 0.005, 8.0)
                model.scale = Vector3.ONE * scale_factor
                model.position = -bounds.position * scale_factor
                model.position += Vector3(0.0, 0.04, 0.0)
                model.position += pos
                model.rotation = Vector3(pos.x * 0.13, pos.z * 0.17, pos.x * 0.09)
                target_parent.add_child(model)
                return
    var rock := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = 0.55
    mesh.height = 0.75
    rock.mesh = mesh
    rock.position = pos + Vector3(0.0, 0.25, 0.0)
    rock.scale = Vector3(1.2, 0.7, 0.9)
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.82, 0.84, 0.82)
    material.albedo_texture = load("res://assets/textures/Rock030.jpg")
    _apply_pbr_maps(material, "Rock030")
    material.roughness = 0.98
    rock.material_override = material
    target_parent.add_child(rock)

func _get_grass_patch_mesh() -> ArrayMesh:
    if grass_patch_mesh != null:
        return grass_patch_mesh
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    for blade_index in range(5):
        var blade_mesh := BoxMesh.new()
        blade_mesh.size = Vector3(0.055, 0.48 + float(blade_index % 3) * 0.10, 0.065)
        var blade_angle := sin(float(blade_index) * 2.0) * 0.24
        var blade_position := Vector3(cos(float(blade_index) * 1.25) * 0.12, blade_mesh.size.y * 0.5, sin(float(blade_index) * 1.25) * 0.12)
        var blade_transform := Transform3D(Basis(Vector3(0.0, 0.0, 1.0), blade_angle), blade_position)
        surface.append_from(blade_mesh, 0, blade_transform)
    grass_patch_mesh = surface.commit()
    return grass_patch_mesh

func _create_grass_patch(pos: Vector3, parent: Node3D = null, batch: Array[Transform3D] = []) -> void:
    var rng := RandomNumberGenerator.new()
    rng.seed = int(hash("EldoriaGrass:%0.3f:%0.3f" % [pos.x, pos.z]))
    var rotation_y := rng.randf_range(0.0, TAU)
    var grass_transform := Transform3D(Basis(Vector3.UP, rotation_y).scaled(Vector3.ONE * 0.62), pos)
    if parent != null and batch != null:
        batch.append(grass_transform)
        return
    var patch := MeshInstance3D.new()
    patch.mesh = _get_grass_patch_mesh()
    patch.position = pos
    patch.rotation.y = rotation_y
    patch.scale = Vector3.ONE * 0.62
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.20, 0.34, 0.11)
    material.roughness = 1.0
    patch.material_override = material
    patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
    (parent if parent != null else self).add_child(patch)

func _create_bush(pos: Vector3, parent: Node3D = null) -> void:
    var target_parent := parent if parent != null else self
    var rng := RandomNumberGenerator.new()
    rng.seed = int(hash("EldoriaBush:%0.3f:%0.3f" % [pos.x, pos.z]))
    var world_x := pos.x + (parent.global_position.x if parent != null else 0.0)
    var world_z := pos.z + (parent.global_position.z if parent != null else 0.0)
    var choices := ["res://assets/nature/Bush_1.glb", "res://assets/nature/Bush_2.glb", "res://assets/nature/BushBerries_1.glb", "res://assets/nature/BushBerries_2.glb"]
    if _biome_at(world_x, world_z) == "Neve":
        choices = ["res://assets/nature/Bush_Snow_1.glb"]
    var path: String = choices[rng.randi_range(0, choices.size() - 1)]
    var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
    if packed != null:
        var model := packed.instantiate() as Node3D
        if model != null:
            var bounds := _scene_mesh_bounds(model, model)
            var horizontal_size := maxf(bounds.size.x, bounds.size.z)
            if bounds.size.y > 0.05 and horizontal_size > 0.05:
                var scale_factor := clampf(minf(1.25 / bounds.size.y, 1.6 / horizontal_size), 0.005, 8.0)
                model.scale = Vector3.ONE * scale_factor
                model.position = -bounds.position * scale_factor + pos
                model.rotation.y = rng.randf_range(0.0, TAU)
                target_parent.add_child(model)
                return
    var bush := Node3D.new()
    bush.position = pos
    bush.scale = Vector3.ONE * 0.52
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.08, 0.23, 0.10)
    mat.roughness = 0.94
    for j in range(4):
        var leaf := MeshInstance3D.new()
        var leaf_mesh := SphereMesh.new()
        leaf_mesh.radius = 0.42
        leaf_mesh.height = 0.72
        leaf.mesh = leaf_mesh
        leaf.position = Vector3(cos(float(j) * TAU / 4.0) * 0.28, 0.35 + float(j % 2) * 0.12, sin(float(j) * TAU / 4.0) * 0.28)
        leaf.material_override = mat
        bush.add_child(leaf)
    target_parent.add_child(bush)

func _create_player() -> void:
    hero = PlayerScript.new()
    hero.name = "Player"
    hero.position = Vector3(0.0, _terrain_mesh_height(0.0, 0.0), 0.0)
    hero.health_changed.connect(_on_health_changed)
    hero.experience_changed.connect(_on_experience_changed)
    hero.mana_changed.connect(_on_mana_changed)
    hero.spell_message.connect(_on_spell_message)
    hero.inventory_changed.connect(_on_inventory_changed)
    add_child(hero)

func _spawn_enemies() -> void:
    _spawn_enemy_camps()
    for i in range(2):
        _spawn_wildlife()

func _count_living_hostiles() -> int:
    var living := 0
    for enemy in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(enemy):
            continue
        if enemy.get("defeated") == false:
            living += 1
    return living

func _spawn_enemy_camps() -> void:
    if not is_instance_valid(hero):
        return
    # Evita duplicar uma onda caso o temporizador e a manutencao coincidam.
    if _count_living_hostiles() > 0:
        return

    # Tres grupos pequenos, separados entre si e espalhados ao redor do jogador.
    # Cada grupo surge a uma distancia de exploracao, nunca junto ao spawn.
    var camp_sizes := [2, 2, 3]
    var camp_centers: Array[Vector3] = []
    for camp_index in range(camp_sizes.size()):
        var center := Vector3.ZERO
        var valid_center := false
        for attempt in range(18):
            center = _random_spawn_position(28.0, 48.0)
            valid_center = true
            for previous_center in camp_centers:
                if center.distance_to(previous_center) < 13.0:
                    valid_center = false
                    break
            if valid_center:
                break
        if not valid_center and not camp_centers.is_empty():
            var fallback_angle := spawn_rng.randf_range(0.0, TAU)
            center = hero.global_position + Vector3(cos(fallback_angle), 0.0, sin(fallback_angle)) * spawn_rng.randf_range(34.0, 46.0)
            center.y = _terrain_mesh_height(center.x, center.z)
        camp_centers.append(center)

        for member_index in range(camp_sizes[camp_index]):
            var angle := spawn_rng.randf_range(0.0, TAU)
            var spread := spawn_rng.randf_range(1.5, 4.5)
            var point := center + Vector3(cos(angle) * spread, 0.0, sin(angle) * spread)
            point.y = _terrain_mesh_height(point.x, point.z)
            _spawn_hostile_at(point)

func _maintain_population() -> void:
    if not is_instance_valid(hero):
        return

    # Limpa apenas inimigos que ficaram muito para tras; a distancia maior evita
    # apagar acampamentos enquanto o jogador ainda esta explorando a regiao.
    for enemy in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(enemy):
            continue
        # Chefes de campanha persistem mesmo quando ficam longe do jogador.
        if enemy.is_in_group("campaign_boss"):
            continue
        if enemy.global_position.distance_to(hero.global_position) > 76.0:
            enemy.queue_free()

    # O ciclo so reinicia quando nao resta nenhum inimigo vivo.
    # O temporizador e armado uma unica vez e aguarda entre 60 e 120 segundos.
    if _count_living_hostiles() == 0 and hostile_respawn_timer < 0.0:
        hostile_respawn_timer = spawn_rng.randf_range(60.0, 120.0)

    var wildlife := get_tree().get_nodes_in_group("wildlife")
    if wildlife.size() < MAX_WILDLIFE:
        _spawn_wildlife()
    var chests := get_tree().get_nodes_in_group("treasure_chests")
    var active_chests := 0
    for chest in chests:
        if not is_instance_valid(chest):
            continue
        if chest.global_position.distance_to(hero.global_position) > 68.0:
            chest.queue_free()
        elif not chest.get("opened"):
            active_chests += 1
    if active_chests < 8:
        _spawn_treasure_chest()

func _spawn_treasure_chests() -> void:
    for i in range(5):
        _spawn_treasure_chest()

func _spawn_treasure_chest() -> void:
    if not is_instance_valid(hero):
        return
    var chest: Node3D = ChestScript.new()
    chest.name = "Baú_%d" % spawn_rng.randi()
    chest.position = _random_spawn_position(12.0, 38.0)
    add_child(chest)

func _random_spawn_position(min_distance: float, max_distance: float) -> Vector3:
    var angle := spawn_rng.randf_range(0.0, TAU)
    var distance := spawn_rng.randf_range(min_distance, max_distance)
    var point := hero.global_position + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
    point.y = _terrain_mesh_height(point.x, point.z)
    return point

func _spawn_hostile_at(spawn_position: Vector3) -> void:
    var enemy: EldoriaEnemy = EnemyScript.new()
    var roll := spawn_rng.randf()
    if roll < 0.35:
        enemy.name = "Goblin_%d" % spawn_rng.randi()
        enemy.max_health = 50
        enemy.damage = 8
        enemy.move_speed = 2.0
        enemy.experience_reward = 35
        enemy.model_path = "res://assets/creatures/minion-a01.glb"
    elif roll < 0.62:
        enemy.name = "Esqueleto_%d" % spawn_rng.randi()
        enemy.max_health = 68
        enemy.damage = 11
        enemy.move_speed = 1.8
        enemy.experience_reward = 48
        enemy.model_path = "res://assets/monsters/Skeleton_Minion.glb"
    elif roll < 0.84:
        enemy.name = "Slime_%d" % spawn_rng.randi()
        enemy.max_health = 75
        enemy.damage = 12
        enemy.move_speed = 1.45
        enemy.experience_reward = 55
        enemy.model_path = "res://assets/monsters/Slime.glb"
        enemy.scale = Vector3(0.9, 0.9, 0.9)
    else:
        enemy.name = "Monstro_%d" % spawn_rng.randi()
        enemy.max_health = 95
        enemy.damage = 15
        enemy.move_speed = 2.15
        enemy.experience_reward = 70
        enemy.model_path = "res://assets/monsters/Bat.glb"
        enemy.scale = Vector3(0.8, 0.8, 0.8)
    enemy.position = spawn_position
    add_child(enemy)

func _spawn_wildlife() -> void:
    var animal = WildlifeScript.new()
    animal.name = "Animal_%d" % spawn_rng.randi()
    var animal_models := [
        "res://assets/creatures/Doe.glb",
        "res://assets/creatures/Fox.glb",
        "res://assets/creatures/WildBoar.glb"
    ]
    animal.model_path = animal_models[spawn_rng.randi_range(0, animal_models.size() - 1)]
    animal.position = _random_spawn_position(7.0, 14.0)
    add_child(animal)
func _create_camera() -> void:
    camera = Camera3D.new()
    camera.name = "OrbitCamera"
    camera.projection = Camera3D.PROJECTION_PERSPECTIVE
    camera.fov = 55.0
    camera.position = Vector3(10.0, 13.0, 10.0)
    camera.current = true
    add_child(camera)
    camera.look_at(Vector3(0.0, 0.7, 0.0), Vector3.UP)

func _create_hud() -> void:
    hud_font = load("res://assets/ui/EldoriaUI.ttf") as Font if ResourceLoader.exists("res://assets/ui/EldoriaUI.ttf") else null
    var layer := CanvasLayer.new()
    layer.layer = 5
    add_child(layer)
    var safe_root := Control.new()
    safe_root.name = "HUDSafeArea"
    safe_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    safe_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _apply_hud_safe_area(safe_root)
    hud_safe_root = safe_root
    layer.add_child(safe_root)

    # Painel de status compacto, com barras legiveis em telas pequenas.
    var panel := PanelContainer.new()
    panel.position = Vector2(16.0, 16.0)
    panel.custom_minimum_size = Vector2(260.0, 176.0)
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    panel.add_theme_stylebox_override("panel", _make_ui_panel_style(Color(0.025, 0.055, 0.075, 0.88), Color(0.55, 0.70, 0.78, 0.62), 14, 2))
    safe_root.add_child(panel)
    var info := VBoxContainer.new()
    info.mouse_filter = Control.MOUSE_FILTER_IGNORE
    info.add_theme_constant_override("separation", 5)
    panel.add_child(info)

    var title := Label.new()
    title.text = "ELDORIA  •  AVENTUREIRO"
    title.add_theme_font_size_override("font_size", 14)
    title.add_theme_color_override("font_color", Color(0.82, 0.88, 0.91))
    info.add_child(title)

    health_label = Label.new()
    health_label.add_theme_font_size_override("font_size", 17)
    health_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.76))
    info.add_child(health_label)
    health_bar = ProgressBar.new()
    health_bar.custom_minimum_size = Vector2(224.0, 10.0)
    health_bar.show_percentage = false
    health_bar.add_theme_stylebox_override("background", _make_ui_style(Color(0.12, 0.16, 0.19, 1.0), Color(0.0, 0.0, 0.0, 0.0), 5, 0))
    health_bar.add_theme_stylebox_override("fill", _make_ui_style(Color(0.78, 0.20, 0.18, 1.0), Color(0.0, 0.0, 0.0, 0.0), 5, 0))
    info.add_child(health_bar)

    mana_label = Label.new()
    mana_label.add_theme_font_size_override("font_size", 13)
    mana_label.add_theme_color_override("font_color", Color(0.63, 0.78, 1.0))
    info.add_child(mana_label)
    mana_bar = ProgressBar.new()
    mana_bar.custom_minimum_size = Vector2(224.0, 8.0)
    mana_bar.show_percentage = false
    mana_bar.add_theme_stylebox_override("background", _make_ui_style(Color(0.12, 0.16, 0.19, 1.0), Color(0.0, 0.0, 0.0, 0.0), 4, 0))
    mana_bar.add_theme_stylebox_override("fill", _make_ui_style(Color(0.24, 0.43, 0.92, 1.0), Color(0.0, 0.0, 0.0, 0.0), 4, 0))
    info.add_child(mana_bar)

    gold_label = Label.new()
    gold_label.text = "MOEDAS  0"
    gold_label.add_theme_font_size_override("font_size", 13)
    gold_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.48))
    info.add_child(gold_label)

    level_label = Label.new()
    level_label.add_theme_font_size_override("font_size", 15)
    level_label.add_theme_color_override("font_color", Color(0.92, 0.84, 0.62))
    info.add_child(level_label)
    xp_label = Label.new()
    xp_label.add_theme_font_size_override("font_size", 12)
    xp_label.add_theme_color_override("font_color", Color(0.72, 0.83, 0.91))
    info.add_child(xp_label)
    xp_bar = ProgressBar.new()
    xp_bar.custom_minimum_size = Vector2(224.0, 7.0)
    xp_bar.show_percentage = false
    xp_bar.add_theme_stylebox_override("background", _make_ui_style(Color(0.12, 0.16, 0.19, 1.0), Color(0.0, 0.0, 0.0, 0.0), 4, 0))
    xp_bar.add_theme_stylebox_override("fill", _make_ui_style(Color(0.26, 0.62, 0.88, 1.0), Color(0.0, 0.0, 0.0, 0.0), 4, 0))
    info.add_child(xp_bar)

    message_label = Label.new()
    message_label.text = "Explore a floresta e descubra novos acampamentos."
    message_label.position = Vector2(18.0, 278.0)
    message_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    message_label.add_theme_font_size_override("font_size", 13)
    message_label.add_theme_color_override("font_color", Color(0.91, 0.94, 0.88, 0.92))
    safe_root.add_child(message_label)

    move_joystick = JoystickScript.new()
    move_joystick.name = "MoveJoystick"
    move_joystick.anchor_left = 0.0
    move_joystick.anchor_right = 0.0
    move_joystick.anchor_top = 1.0
    move_joystick.anchor_bottom = 1.0
    move_joystick.offset_left = 24.0
    move_joystick.offset_top = -210.0
    move_joystick.offset_right = 200.0
    move_joystick.offset_bottom = -34.0
    safe_root.add_child(move_joystick)

    attack_button = Button.new()
    attack_button.text = "⚔  ATACAR"
    attack_button.position = Vector2(-190.0, -210.0)
    attack_button.anchor_left = 1.0
    attack_button.anchor_right = 1.0
    attack_button.anchor_top = 1.0
    attack_button.anchor_bottom = 1.0
    attack_button.custom_minimum_size = Vector2(166.0, 78.0)
    attack_button.add_theme_font_size_override("font_size", 20)
    attack_button.add_theme_color_override("font_color", Color(1.0, 0.94, 0.82))
    attack_button.add_theme_color_override("font_hover_color", Color.WHITE)
    attack_button.add_theme_stylebox_override("normal", _make_ui_style(Color(0.48, 0.12, 0.10, 0.96), Color(0.96, 0.58, 0.34, 0.95), 18, 2))
    attack_button.add_theme_stylebox_override("hover", _make_ui_style(Color(0.62, 0.18, 0.12, 1.0), Color(1.0, 0.76, 0.48, 1.0), 18, 2))
    attack_button.add_theme_stylebox_override("pressed", _make_ui_style(Color(0.30, 0.07, 0.06, 1.0), Color(1.0, 0.83, 0.62, 1.0), 18, 2))
    attack_button.add_theme_stylebox_override("focus", _make_ui_style(Color(0.48, 0.12, 0.10, 0.96), Color(0.96, 0.58, 0.34, 0.95), 18, 2))
    attack_button.focus_mode = Control.FOCUS_NONE
    _style_hud_button(attack_button)
    attack_button.button_down.connect(_on_attack_button_down)
    attack_button.button_up.connect(_on_attack_button_up)
    safe_root.add_child(attack_button)

    interact_button = Button.new()
    interact_button.text = "FALAR"
    interact_button.anchor_left = 0.5
    interact_button.anchor_right = 0.5
    interact_button.anchor_top = 1.0
    interact_button.anchor_bottom = 1.0
    interact_button.position = Vector2(-160.0, -88.0)
    interact_button.custom_minimum_size = Vector2(150.0, 56.0)
    interact_button.add_theme_font_size_override("font_size", 17)
    interact_button.add_theme_color_override("font_color", Color(0.91, 0.95, 0.88))
    interact_button.add_theme_stylebox_override("normal", _make_ui_style(Color(0.10, 0.28, 0.22, 0.94), Color(0.52, 0.80, 0.62, 0.85), 14, 2))
    interact_button.add_theme_stylebox_override("hover", _make_ui_style(Color(0.14, 0.38, 0.28, 1.0), Color(0.72, 0.94, 0.72, 1.0), 14, 2))
    interact_button.add_theme_stylebox_override("pressed", _make_ui_style(Color(0.06, 0.18, 0.14, 1.0), Color(0.72, 0.94, 0.72, 1.0), 14, 2))
    interact_button.focus_mode = Control.FOCUS_NONE
    _style_hud_button(interact_button)
    interact_button.visible = false
    interact_button.pressed.connect(_on_interact_pressed)
    safe_root.add_child(interact_button)

    dodge_button = Button.new()
    dodge_button.text = "ROLAR / ESQUIVAR"
    dodge_button.anchor_left = 1.0
    dodge_button.anchor_right = 1.0
    dodge_button.anchor_top = 1.0
    dodge_button.anchor_bottom = 1.0
    dodge_button.position = Vector2(-190.0, -300.0)
    dodge_button.custom_minimum_size = Vector2(166.0, 58.0)
    dodge_button.add_theme_font_size_override("font_size", 14)
    dodge_button.add_theme_stylebox_override("normal", _make_ui_style(Color(0.12, 0.30, 0.34, 0.95), Color(0.55, 0.82, 0.84, 0.9), 14, 2))
    _style_hud_button(dodge_button)
    dodge_button.pressed.connect(_on_dodge_pressed)
    safe_root.add_child(dodge_button)

    inventory_button = Button.new()
    inventory_button.text = "MOCHILA"
    inventory_button.anchor_left = 1.0
    inventory_button.anchor_right = 1.0
    inventory_button.anchor_top = 0.0
    inventory_button.anchor_bottom = 0.0
    inventory_button.position = Vector2(-234.0, 18.0)
    inventory_button.text = "BOLSA"
    inventory_button.custom_minimum_size = Vector2(64.0, 48.0)
    inventory_button.add_theme_font_size_override("font_size", 12)
    inventory_button.add_theme_stylebox_override("normal", _make_ui_style(Color(0.12, 0.25, 0.32, 0.94), Color(0.58, 0.78, 0.82, 0.9), 12, 2))
    _style_hud_button(inventory_button)
    inventory_button.pressed.connect(_toggle_inventory)
    safe_root.add_child(inventory_button)

    pause_button = Button.new()
    pause_button.name = "PauseButton"
    pause_button.text = "PAUSA"
    pause_button.anchor_left = 1.0
    pause_button.anchor_right = 1.0
    pause_button.anchor_top = 0.0
    pause_button.anchor_bottom = 0.0
    pause_button.position = Vector2(-306.0, 18.0)
    pause_button.custom_minimum_size = Vector2(64.0, 48.0)
    pause_button.add_theme_font_size_override("font_size", 12)
    _style_hud_button(pause_button)
    pause_button.pressed.connect(_open_pause_menu)
    safe_root.add_child(pause_button)

    inventory_panel = PanelContainer.new()
    inventory_panel.anchor_left = 0.5
    inventory_panel.anchor_right = 0.5
    inventory_panel.anchor_top = 0.5
    inventory_panel.anchor_bottom = 0.5
    inventory_panel.offset_left = -290.0
    inventory_panel.offset_right = 290.0
    inventory_panel.offset_top = -310.0
    inventory_panel.offset_bottom = 310.0
    inventory_panel.visible = false
    inventory_panel.mouse_filter = Control.MOUSE_FILTER_STOP
    inventory_panel.add_theme_stylebox_override("panel", _make_ui_panel_style(Color(0.025, 0.055, 0.075, 0.97), Color(0.65, 0.74, 0.72, 0.92), 16, 2))
    safe_root.add_child(inventory_panel)
    var inventory_layout := VBoxContainer.new()
    inventory_layout.name = "InventoryLayout"
    inventory_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
    inventory_layout.add_theme_constant_override("separation", 8)
    inventory_panel.add_child(inventory_layout)

    var inventory_title := Label.new()
    inventory_title.text = "MOCHILA E OFÍCIO"
    inventory_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    inventory_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
    inventory_title.add_theme_font_size_override("font_size", 23)
    inventory_layout.add_child(inventory_title)

    var inventory_scroll := ScrollContainer.new()
    inventory_scroll.name = "InventoryScroll"
    inventory_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
    inventory_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    inventory_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    inventory_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    inventory_layout.add_child(inventory_scroll)

    inventory_content_box = VBoxContainer.new()
    inventory_content_box.name = "InventoryContent"
    inventory_content_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    inventory_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    inventory_content_box.add_theme_constant_override("separation", 9)
    inventory_scroll.add_child(inventory_content_box)

    inventory_label = Label.new()
    inventory_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    inventory_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    inventory_label.add_theme_font_size_override("font_size", 17)
    inventory_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    inventory_content_box.add_child(inventory_label)

    var gear_title := Label.new()
    gear_title.text = "EQUIPAMENTOS ENCONTRADOS"
    gear_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    gear_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
    gear_title.add_theme_font_size_override("font_size", 19)
    inventory_content_box.add_child(gear_title)

    gear_buttons_container = VBoxContainer.new()
    gear_buttons_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
    gear_buttons_container.add_theme_constant_override("separation", 8)
    inventory_content_box.add_child(gear_buttons_container)

    var craft_title := Label.new()
    craft_title.text = "OFÍCIO E CONSUMÍVEIS"
    craft_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    craft_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
    craft_title.add_theme_font_size_override("font_size", 19)
    inventory_content_box.add_child(craft_title)

    var craft_health := Button.new()
    craft_health.text = "CRIAR POÇÃO DE VIDA  (2 ERVAS + 1 ESSÊNCIA)"
    craft_health.pressed.connect(_on_craft_health)
    inventory_content_box.add_child(craft_health)
    var craft_mana := Button.new()
    craft_mana.text = "CRIAR POÇÃO DE MANA  (2 ERVAS + 2 PEDRAS)"
    craft_mana.pressed.connect(_on_craft_mana)
    inventory_content_box.add_child(craft_mana)
    var craft_sword := Button.new()
    craft_sword.text = "CRIAR ESPADA REFORÇADA  (4 MADEIRAS + 5 FERROS)"
    craft_sword.pressed.connect(_on_craft_sword)
    inventory_content_box.add_child(craft_sword)
    var craft_armor := Button.new()
    craft_armor.text = "CRIAR ARMADURA DE FERRO  (3 MADEIRAS + 8 FERROS)"
    craft_armor.pressed.connect(_on_craft_armor)
    inventory_content_box.add_child(craft_armor)
    var equip_sword := Button.new()
    equip_sword.text = "EQUIPAR ESPADA REFORÇADA"
    equip_sword.pressed.connect(_on_equip_sword)
    inventory_content_box.add_child(equip_sword)
    var equip_armor := Button.new()
    equip_armor.text = "EQUIPAR ARMADURA DE FERRO"
    equip_armor.pressed.connect(_on_equip_armor)
    inventory_content_box.add_child(equip_armor)
    var use_health := Button.new()
    use_health.text = "USAR POÇÃO DE VIDA"
    use_health.pressed.connect(_on_use_health)
    inventory_content_box.add_child(use_health)
    var use_mana := Button.new()
    use_mana.text = "USAR POÇÃO DE MANA"
    use_mana.pressed.connect(_on_use_mana)
    inventory_content_box.add_child(use_mana)

    var inventory_footer := HBoxContainer.new()
    inventory_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
    inventory_footer.add_theme_constant_override("separation", 8)
    inventory_layout.add_child(inventory_footer)
    var save_button := Button.new()
    save_button.text = "SALVAR"
    save_button.custom_minimum_size = Vector2(0.0, 50.0)
    save_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    save_button.pressed.connect(_on_save_game)
    _style_hud_button(save_button)
    inventory_footer.add_child(save_button)
    var load_button := Button.new()
    load_button.text = "CARREGAR"
    load_button.custom_minimum_size = Vector2(0.0, 50.0)
    load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    load_button.pressed.connect(_on_load_game)
    _style_hud_button(load_button)
    inventory_footer.add_child(load_button)
    var close_inventory := Button.new()
    close_inventory.text = "FECHAR"
    close_inventory.custom_minimum_size = Vector2(0.0, 50.0)
    close_inventory.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    close_inventory.pressed.connect(_close_inventory)
    _style_hud_button(close_inventory)
    inventory_footer.add_child(close_inventory)

    for inventory_child in inventory_content_box.get_children():
        if inventory_child is Button:
            var inventory_button_child := inventory_child as Button
            inventory_button_child.custom_minimum_size.y = maxf(
                inventory_button_child.custom_minimum_size.y,
                50.0
            )
            inventory_button_child.add_theme_font_size_override("font_size", 15)
            _style_hud_button(inventory_button_child)
    _on_inventory_changed(hero.inventory)

    fireball_button = _create_skill_button(safe_root, "Q\nFOGO", Vector2(-292.0, -72.0), Color(0.62, 0.19, 0.10))
    fireball_button.pressed.connect(_on_fireball_pressed)
    blast_button = _create_skill_button(safe_root, "E\nEXPLOSÃO", Vector2(-196.0, -72.0), Color(0.25, 0.20, 0.62))
    blast_button.pressed.connect(_on_blast_pressed)
    blink_button = _create_skill_button(safe_root, "R\nPULO", Vector2(-100.0, -72.0), Color(0.12, 0.39, 0.48))
    blink_button.pressed.connect(_on_blink_pressed)

    minimap = MinimapScript.new()
    minimap.name = "TacticalMinimap"
    minimap.anchor_left = 1.0
    minimap.anchor_right = 1.0
    minimap.anchor_top = 0.0
    minimap.anchor_bottom = 0.0
    minimap.position = Vector2(-164.0, 18.0)
    minimap.set("world", self)
    minimap.set("player", hero)
    safe_root.add_child(minimap)

    dialogue_panel = PanelContainer.new()
    dialogue_panel.anchor_left = 0.5
    dialogue_panel.anchor_right = 0.5
    dialogue_panel.anchor_top = 0.5
    dialogue_panel.anchor_bottom = 0.5
    dialogue_panel.offset_left = -230.0
    dialogue_panel.offset_right = 230.0
    dialogue_panel.offset_top = -100.0
    dialogue_panel.offset_bottom = 100.0
    dialogue_panel.visible = false
    dialogue_panel.mouse_filter = Control.MOUSE_FILTER_STOP
    dialogue_panel.add_theme_stylebox_override("panel", _make_ui_panel_style(Color(0.025, 0.055, 0.075, 0.96), Color(0.65, 0.74, 0.72, 0.85), 16, 2))
    safe_root.add_child(dialogue_panel)
    var dialogue_box := VBoxContainer.new()
    dialogue_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    dialogue_panel.add_child(dialogue_box)
    var dialogue_title := Label.new()
    dialogue_title.text = "Eldoria • Conversa"
    dialogue_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    dialogue_title.add_theme_font_size_override("font_size", 22)
    dialogue_box.add_child(dialogue_title)
    dialogue_label = Label.new()
    dialogue_label.text = "Bem-vindo a Eldoria."
    dialogue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    dialogue_label.custom_minimum_size = Vector2(420.0, 70.0)
    dialogue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    dialogue_box.add_child(dialogue_label)
    var close_dialogue := Button.new()
    close_dialogue.text = "FECHAR"
    close_dialogue.pressed.connect(_close_dialogue)
    dialogue_box.add_child(close_dialogue)
    _style_hud_button(close_dialogue)
    _apply_hud_font_recursive(layer)
    _create_pause_menu()


func _create_pause_menu() -> void:
    pause_layer = CanvasLayer.new()
    pause_layer.name = "PauseMenuLayer"
    pause_layer.layer = 20
    pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
    add_child(pause_layer)

    pause_overlay = ColorRect.new()
    pause_overlay.name = "PauseOverlay"
    pause_overlay.color = Color(0.008, 0.016, 0.025, 0.84)
    pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    pause_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
    pause_overlay.visible = false
    pause_layer.add_child(pause_overlay)

    var pause_safe_root := Control.new()
    pause_safe_root.name = "PauseSafeArea"
    pause_safe_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    pause_safe_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _apply_hud_safe_area(pause_safe_root)
    pause_overlay.add_child(pause_safe_root)

    var center := CenterContainer.new()
    center.name = "PauseCenter"
    center.mouse_filter = Control.MOUSE_FILTER_IGNORE
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    pause_safe_root.add_child(center)

    pause_panel = PanelContainer.new()
    pause_panel.name = "PausePanel"
    pause_panel.custom_minimum_size = Vector2(430.0, 0.0)
    pause_panel.mouse_filter = Control.MOUSE_FILTER_STOP
    pause_panel.add_theme_stylebox_override(
        "panel",
        _make_ui_panel_style(
            Color(0.025, 0.055, 0.075, 0.98),
            Color(0.76, 0.64, 0.37, 1.0),
            16,
            2
        )
    )
    center.add_child(pause_panel)

    var content := VBoxContainer.new()
    content.name = "PauseContent"
    content.mouse_filter = Control.MOUSE_FILTER_IGNORE
    content.add_theme_constant_override("separation", 8)
    pause_panel.add_child(content)

    var title := Label.new()
    title.text = "JOGO PAUSADO"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.mouse_filter = Control.MOUSE_FILTER_IGNORE
    title.add_theme_font_size_override("font_size", 25)
    title.add_theme_color_override("font_color", Color(0.96, 0.84, 0.59))
    content.add_child(title)

    _add_pause_button(content, "CONTINUAR", _close_pause_menu)
    _add_pause_button(content, "MOCHILA", _open_pause_inventory)
    _add_pause_button(content, "SALVAR", _pause_save_game)
    _add_pause_button(content, "CARREGAR", _pause_load_game)

    var brightness_title := Label.new()
    brightness_title.text = "BRILHO"
    brightness_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    brightness_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
    brightness_title.add_theme_font_size_override("font_size", 17)
    brightness_title.add_theme_color_override("font_color", Color(0.91, 0.88, 0.77))
    content.add_child(brightness_title)

    var brightness_row := HBoxContainer.new()
    brightness_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
    brightness_row.alignment = BoxContainer.ALIGNMENT_CENTER
    brightness_row.add_theme_constant_override("separation", 12)
    content.add_child(brightness_row)

    var brightness_down := Button.new()
    brightness_down.text = "−"
    brightness_down.custom_minimum_size = Vector2(58.0, 48.0)
    brightness_down.mouse_filter = Control.MOUSE_FILTER_STOP
    brightness_down.pressed.connect(_on_pause_brightness_changed.bind(-0.05))
    _style_hud_button(brightness_down)
    brightness_row.add_child(brightness_down)

    pause_brightness_label = Label.new()
    pause_brightness_label.custom_minimum_size = Vector2(120.0, 48.0)
    pause_brightness_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    pause_brightness_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    pause_brightness_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    pause_brightness_label.add_theme_font_size_override("font_size", 20)
    pause_brightness_label.add_theme_color_override("font_color", Color(0.96, 0.89, 0.69))
    brightness_row.add_child(pause_brightness_label)

    var brightness_up := Button.new()
    brightness_up.text = "+"
    brightness_up.custom_minimum_size = Vector2(58.0, 48.0)
    brightness_up.mouse_filter = Control.MOUSE_FILTER_STOP
    brightness_up.pressed.connect(_on_pause_brightness_changed.bind(0.05))
    _style_hud_button(brightness_up)
    brightness_row.add_child(brightness_up)

    var settings_title := Label.new()
    settings_title.text = "CONFIGURAÇÕES"
    settings_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    settings_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
    settings_title.add_theme_font_size_override("font_size", 17)
    settings_title.add_theme_color_override("font_color", Color(0.91, 0.88, 0.77))
    content.add_child(settings_title)

    var quality_label := Label.new()
    quality_label.text = "QUALIDADE VISUAL"
    quality_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    quality_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    quality_label.add_theme_font_size_override("font_size", 15)
    content.add_child(quality_label)

    pause_quality_option = OptionButton.new()
    pause_quality_option.custom_minimum_size = Vector2(0.0, 48.0)
    pause_quality_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    pause_quality_option.mouse_filter = Control.MOUSE_FILTER_STOP
    pause_quality_option.add_item("Baixa", 0)
    pause_quality_option.add_item("Média", 1)
    pause_quality_option.add_item("Alta", 2)
    pause_quality_option.item_selected.connect(_on_pause_quality_selected)
    content.add_child(pause_quality_option)

    pause_debug_check = CheckBox.new()
    pause_debug_check.text = "Mostrar informações de debug (FPS, sol e ambiente)"
    pause_debug_check.mouse_filter = Control.MOUSE_FILTER_STOP
    pause_debug_check.custom_minimum_size = Vector2(0.0, 42.0)
    pause_debug_check.add_theme_font_size_override("font_size", 13)
    pause_debug_check.add_theme_color_override("font_color", Color(0.90, 0.92, 0.88))
    pause_debug_check.toggled.connect(_on_pause_debug_toggled)
    content.add_child(pause_debug_check)

    pause_status_label = Label.new()
    pause_status_label.text = ""
    pause_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    pause_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    pause_status_label.add_theme_font_size_override("font_size", 13)
    pause_status_label.add_theme_color_override("font_color", Color(0.76, 0.88, 0.76))
    content.add_child(pause_status_label)

    var return_button := _add_pause_button(
        content,
        "VOLTAR AO MENU INICIAL",
        _confirm_return_to_main_menu
    )
    return_button.add_theme_stylebox_override(
        "normal",
        _make_ui_style(
            Color(0.36, 0.10, 0.09, 0.98),
            Color(0.88, 0.48, 0.36, 0.95),
            12,
            2
        )
    )
    return_button.add_theme_stylebox_override(
        "pressed",
        _make_ui_style(
            Color(0.24, 0.06, 0.06, 1.0),
            Color(1.0, 0.72, 0.58, 1.0),
            12,
            2
        )
    )

    pause_exit_dialog = ConfirmationDialog.new()
    pause_exit_dialog.title = "VOLTAR AO MENU INICIAL"
    pause_exit_dialog.dialog_text = "Deseja voltar ao menu inicial? O progresso feito depois do último salvamento não será guardado."
    pause_exit_dialog.ok_button_text = "VOLTAR AO MENU"
    pause_exit_dialog.cancel_button_text = "CANCELAR"
    pause_exit_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
    pause_exit_dialog.confirmed.connect(_return_to_main_menu)
    pause_layer.add_child(pause_exit_dialog)

    _refresh_pause_settings_ui()


func _add_pause_button(parent: VBoxContainer, caption: String, callback: Callable) -> Button:
    var button := Button.new()
    button.text = caption
    button.custom_minimum_size = Vector2(0.0, 48.0)
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.mouse_filter = Control.MOUSE_FILTER_STOP
    button.add_theme_font_size_override("font_size", 16)
    button.focus_mode = Control.FOCUS_NONE
    button.pressed.connect(callback)
    _style_hud_button(button)
    parent.add_child(button)
    return button


func _open_pause_menu() -> void:
    if not is_instance_valid(hero) or hero.is_defeated:
        return
    if is_instance_valid(inventory_panel) and inventory_panel.visible:
        inventory_panel.visible = false
        if inventory_panel.get_parent() != hud_safe_root:
            inventory_panel.reparent(hud_safe_root, false)
        return_to_pause_after_inventory = false
    attack_held = false
    hero.move_input = Vector2.ZERO
    if is_instance_valid(move_joystick):
        move_joystick.value = Vector2.ZERO
    pause_status_label.text = ""
    _refresh_pause_settings_ui()
    pause_panel.visible = true
    pause_overlay.visible = true
    get_tree().paused = true


func _close_pause_menu() -> void:
    if is_instance_valid(pause_overlay):
        pause_overlay.visible = false
    if is_instance_valid(pause_panel):
        pause_panel.visible = false
    return_to_pause_after_inventory = false
    if is_instance_valid(move_joystick):
        move_joystick.value = Vector2.ZERO
    if is_instance_valid(hero):
        hero.move_input = Vector2.ZERO
    get_tree().paused = false


func _open_pause_inventory() -> void:
    if not is_instance_valid(inventory_panel) or not is_instance_valid(pause_overlay):
        return
    return_to_pause_after_inventory = true
    pause_panel.visible = false
    if inventory_panel.get_parent() != pause_overlay:
        inventory_panel.reparent(pause_overlay, false)
    inventory_panel.visible = true
    _on_inventory_changed(hero.inventory)


func _pause_save_game() -> void:
    if not is_instance_valid(hero):
        pause_status_label.text = "Jogador indisponível."
        return
    var saved: bool = hero.save_game()
    pause_status_label.text = "Jogo salvo com sucesso." if saved else "Falha ao salvar o jogo."


func _pause_load_game() -> void:
    if not is_instance_valid(hero):
        pause_status_label.text = "Jogador indisponível."
        return
    var loaded: bool = hero.load_game()
    pause_status_label.text = "Progresso carregado." if loaded else "Falha ao carregar o progresso."
    if loaded:
        hero.move_input = Vector2.ZERO
        _refresh_hud()
        _on_inventory_changed(hero.inventory)


func _on_pause_brightness_changed(amount: float) -> void:
    var world_life := get_node_or_null("WorldLife")
    if is_instance_valid(world_life) and world_life.has_method("change_brightness"):
        world_life.call("change_brightness", amount)
    _refresh_pause_settings_ui()


func _on_pause_debug_toggled(enabled: bool) -> void:
    var world_life := get_node_or_null("WorldLife")
    if is_instance_valid(world_life) and world_life.has_method("set_debug_enabled"):
        world_life.call("set_debug_enabled", enabled)
    _refresh_pause_settings_ui()


func _on_pause_quality_selected(index: int) -> void:
    var world_life := get_node_or_null("WorldLife")
    if is_instance_valid(world_life) and world_life.has_method("set_visual_quality"):
        world_life.call("set_visual_quality", index)
    _refresh_pause_settings_ui()


func _refresh_pause_settings_ui() -> void:
    if not is_instance_valid(pause_brightness_label) or not is_instance_valid(pause_debug_check) or not is_instance_valid(pause_quality_option):
        return
    var world_life := get_node_or_null("WorldLife")
    if not is_instance_valid(world_life):
        pause_brightness_label.text = "1.00"
        pause_debug_check.set_pressed_no_signal(false)
        return
    pause_brightness_label.text = "%.2f" % float(world_life.get("brightness_level"))
    pause_debug_check.set_pressed_no_signal(bool(world_life.get("debug_enabled")))
    pause_quality_option.select(clampi(int(world_life.get("visual_quality")), 0, 2))


func _confirm_return_to_main_menu() -> void:
    if is_instance_valid(pause_exit_dialog):
        pause_exit_dialog.popup_centered(Vector2i(560, 240))


func _return_to_main_menu() -> void:
    var tree := get_tree()
    tree.paused = false
    var error := tree.change_scene_to_file("res://scenes/menu.tscn")
    if error != OK:
        push_error("Não foi possível voltar ao menu inicial (erro %d)." % error)
        tree.paused = true
        pause_overlay.visible = true
        pause_panel.visible = true


func _create_skill_button(layer: Control, caption: String, offset: Vector2, color: Color) -> Button:
    var button := Button.new()
    button.text = caption
    button.anchor_left = 1.0
    button.anchor_right = 1.0
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.position = offset
    button.custom_minimum_size = Vector2(86.0, 60.0)
    button.add_theme_font_size_override("font_size", 13)
    button.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88))
    button.add_theme_stylebox_override("normal", _make_ui_style(Color(color.r, color.g, color.b, 0.94), Color(0.82, 0.78, 0.65, 0.85), 12, 2))
    button.add_theme_stylebox_override("pressed", _make_ui_style(color.darkened(0.35), Color.WHITE, 12, 2))
    _style_hud_button(button)
    button.focus_mode = Control.FOCUS_NONE
    layer.add_child(button)
    return button


func _on_dodge_pressed() -> void:
    if is_instance_valid(hero):
        hero.dodge()

func _on_fireball_pressed() -> void:
    if is_instance_valid(hero):
        hero.cast_fireball()

func _on_blast_pressed() -> void:
    if is_instance_valid(hero):
        hero.cast_arcane_blast()

func _on_blink_pressed() -> void:
    if is_instance_valid(hero):
        hero.cast_blink()

func _refresh_skill_buttons() -> void:
    if not is_instance_valid(hero):
        return
    if is_instance_valid(fireball_button):
        fireball_button.disabled = hero.fireball_cooldown > 0.0 or hero.mana < 18.0
        fireball_button.text = "Q\\n%.1fs" % hero.fireball_cooldown if hero.fireball_cooldown > 0.0 else "Q\\nFOGO"
    if is_instance_valid(blast_button):
        blast_button.disabled = hero.blast_cooldown > 0.0 or hero.mana < 35.0
        blast_button.text = "E\\n%.1fs" % hero.blast_cooldown if hero.blast_cooldown > 0.0 else "E\\nEXPLOSÃO"
    if is_instance_valid(blink_button):
        blink_button.disabled = hero.blink_cooldown > 0.0 or hero.mana < 25.0
        blink_button.text = "R\\n%.1fs" % hero.blink_cooldown if hero.blink_cooldown > 0.0 else "R\\nPULO"

func _on_mana_changed(current: int, maximum: int) -> void:
    if is_instance_valid(mana_label):
        mana_label.text = "MANA  %d / %d" % [current, maximum]
    if is_instance_valid(mana_bar):
        mana_bar.max_value = maximum
        mana_bar.value = current

func _on_spell_message(message: String) -> void:
    if is_instance_valid(message_label):
        message_label.text = message

func _make_ui_style(background: Color, border: Color, corner_radius: int, border_width: int) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = background
    style.border_color = border
    style.set_border_width_all(border_width)
    style.set_corner_radius_all(corner_radius)
    style.content_margin_left = 12.0
    style.content_margin_right = 12.0
    style.content_margin_top = 7.0
    style.content_margin_bottom = 7.0
    return style

func _make_ui_panel_style(background: Color, border: Color, corner_radius: int, border_width: int) -> StyleBox:
    var texture := load("res://assets/ui/panel.png") as Texture2D if ResourceLoader.exists("res://assets/ui/panel.png") else null
    if texture == null:
        return _make_ui_style(background, border, corner_radius, border_width)
    var style := StyleBoxTexture.new()
    style.texture = texture
    style.texture_margin_left = 18.0
    style.texture_margin_right = 18.0
    style.texture_margin_top = 18.0
    style.texture_margin_bottom = 18.0
    style.content_margin_left = 18.0
    style.content_margin_right = 18.0
    style.content_margin_top = 14.0
    style.content_margin_bottom = 14.0
    return style

func _make_ui_button_texture_style(pressed: bool = false) -> StyleBox:
    var path := "res://assets/ui/button_pressed.png" if pressed else "res://assets/ui/button.png"
    var texture := load(path) as Texture2D if ResourceLoader.exists(path) else null
    if texture == null:
        return _make_ui_style(Color(0.12, 0.20, 0.24, 0.96), Color(0.78, 0.65, 0.38, 0.95), 12, 2)
    var style := StyleBoxTexture.new()
    style.texture = texture
    style.texture_margin_left = 12.0
    style.texture_margin_right = 12.0
    style.texture_margin_top = 12.0
    style.texture_margin_bottom = 12.0
    style.content_margin_left = 12.0
    style.content_margin_right = 12.0
    style.content_margin_top = 8.0
    style.content_margin_bottom = 8.0
    return style

func _style_hud_button(button: Button) -> void:
    button.mouse_filter = Control.MOUSE_FILTER_STOP
    button.custom_minimum_size.y = maxf(button.custom_minimum_size.y, 50.0)
    button.add_theme_stylebox_override("normal", _make_ui_button_texture_style(false))
    button.add_theme_stylebox_override("hover", _make_ui_button_texture_style(false))
    button.add_theme_stylebox_override("pressed", _make_ui_button_texture_style(true))
    button.add_theme_stylebox_override("focus", _make_ui_button_texture_style(false))
    button.add_theme_color_override("font_color", Color(1.0, 0.94, 0.79))
    button.add_theme_color_override("font_hover_color", Color(1.0, 0.99, 0.88))
    button.add_theme_color_override("font_pressed_color", Color(0.95, 0.84, 0.63))
    button.add_theme_color_override("font_disabled_color", Color(0.55, 0.55, 0.52, 0.72))

func _apply_hud_font_recursive(node: Node) -> void:
    if hud_font != null and node is Control:
        (node as Control).add_theme_font_override("font", hud_font)
    for child in node.get_children():
        _apply_hud_font_recursive(child)

func _update_interaction_prompt() -> void:
    nearby_npc = null
    nearby_chest = null
    var nearest := 4.2
    for candidate in get_tree().get_nodes_in_group("village_npcs"):
        if not is_instance_valid(candidate):
            continue
        var distance := hero.global_position.distance_to(candidate.global_position)
        if distance < nearest:
            nearest = distance
            nearby_npc = candidate
    for chest in get_tree().get_nodes_in_group("treasure_chests"):
        if not is_instance_valid(chest) or chest.get("opened"):
            continue
        var chest_distance := hero.global_position.distance_to(chest.global_position)
        if chest_distance < nearest:
            nearest = chest_distance
            nearby_chest = chest
            nearby_npc = null
    if is_instance_valid(interact_button):
        interact_button.text = "ABRIR BAÚ" if is_instance_valid(nearby_chest) else "FALAR"
        interact_button.visible = (is_instance_valid(nearby_npc) or is_instance_valid(nearby_chest)) and not dialogue_panel.visible and not context_interactions_suppressed




func _on_craft_armor() -> void:
    if is_instance_valid(hero):
        hero.craft_item("iron_armor")

func _on_equip_sword() -> void:
    if is_instance_valid(hero):
        hero.equip_item("Espada Reforçada")

func _on_equip_armor() -> void:
    if is_instance_valid(hero):
        hero.equip_item("Armadura de Ferro")

func _on_save_game() -> void:
    if is_instance_valid(hero):
        hero.save_game()

func _on_load_game() -> void:
    if is_instance_valid(hero):
        hero.load_game()

func _on_craft_health() -> void:
    if is_instance_valid(hero):
        hero.craft_item("health_potion")

func _on_craft_mana() -> void:
    if is_instance_valid(hero):
        hero.craft_item("mana_potion")

func _on_craft_sword() -> void:
    if is_instance_valid(hero):
        hero.craft_item("iron_sword")

func _on_use_health() -> void:
    if is_instance_valid(hero):
        hero.use_item("Poção de Vida")

func _on_use_mana() -> void:
    if is_instance_valid(hero):
        hero.use_item("Poção de Mana")

func _close_inventory() -> void:
    if is_instance_valid(inventory_panel):
        inventory_panel.visible = false
        if return_to_pause_after_inventory:
            if inventory_panel.get_parent() != hud_safe_root:
                inventory_panel.reparent(hud_safe_root, false)
            return_to_pause_after_inventory = false
            if is_instance_valid(pause_panel):
                pause_panel.visible = true
            if is_instance_valid(pause_overlay):
                pause_overlay.visible = true
            _refresh_pause_settings_ui()

func _close_dialogue() -> void:
    if is_instance_valid(dialogue_panel):
        dialogue_panel.visible = false
    var campaign := get_node_or_null("CampaignManager")
    if is_instance_valid(campaign) and campaign.has_method("set_external_dialogue_open"):
        campaign.call("set_external_dialogue_open", false)


func set_context_interactions_suppressed(value: bool) -> void:
    context_interactions_suppressed = value
    if value and is_instance_valid(interact_button):
        interact_button.visible = false

func _toggle_inventory() -> void:
    if not is_instance_valid(inventory_panel):
        return
    if inventory_panel.get_parent() != hud_safe_root:
        inventory_panel.reparent(hud_safe_root, false)
    return_to_pause_after_inventory = false
    inventory_panel.visible = not inventory_panel.visible
    if inventory_panel.visible:
        _on_inventory_changed(hero.inventory)

func _on_inventory_changed(items: Dictionary) -> void:
    if not is_instance_valid(inventory_label) or not is_instance_valid(hero):
        return

    var lines: Array[String] = ["MATERIAIS E CONSUMÍVEIS"]
    var has_items := false
    for item_name in items.keys():
        var quantity := int(items[item_name])
        if quantity > 0:
            lines.append("• %s  × %d" % [str(item_name), quantity])
            has_items = true
    if not has_items:
        lines.append("Nenhum material ou consumível no momento.")

    lines.append("")
    lines.append("EQUIPAMENTO BÁSICO")
    for slot in hero.equipment.keys():
        lines.append("• %s: %s" % [str(slot), str(hero.equipment[slot])])

    lines.append("")
    lines.append("EQUIPADO")
    for slot in hero.gear_equipment.keys():
        var equipped: Dictionary = hero.gear_equipment[slot]
        if equipped.is_empty():
            lines.append("• %s: vazio" % str(slot))
        else:
            lines.append("• %s: %s [%s]" % [
                str(slot),
                str(equipped.get("name", "Equipamento")),
                str(equipped.get("rarity", "Comum"))
            ])
    inventory_label.text = "\\n".join(lines)

    if not is_instance_valid(gear_buttons_container):
        return
    for child in gear_buttons_container.get_children():
        child.queue_free()

    if hero.gear_inventory.is_empty():
        var empty_label := Label.new()
        empty_label.text = "Nenhum equipamento encontrado ainda."
        empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        empty_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
        empty_label.add_theme_font_size_override("font_size", 16)
        gear_buttons_container.add_child(empty_label)
        return

    for gear in hero.gear_inventory:
        var gear_item: Dictionary = gear
        var uid := str(gear_item.get("uid", ""))
        var rarity := str(gear_item.get("rarity", "Comum"))
        var slot_name := str(gear_item.get("slot", "Equipamento"))
        var stat_parts: Array[String] = []
        var damage := int(gear_item.get("damage", 0))
        var defense := roundi(float(gear_item.get("defense", 0.0)) * 100.0)
        var health := int(gear_item.get("health", 0))
        if damage != 0:
            stat_parts.append("Dano +%d" % damage)
        if defense != 0:
            stat_parts.append("Defesa +%d%%" % defense)
        if health != 0:
            stat_parts.append("Vida +%d" % health)
        if stat_parts.is_empty():
            stat_parts.append("Sem bônus de atributo")
        var enchantment := str(gear_item.get("enchantment", ""))
        var gear_button := Button.new()
        gear_button.text = "%s  |  %s  |  %s\\n%s%s\\nTOQUE PARA EQUIPAR" % [
            str(gear_item.get("name", "Equipamento")),
            slot_name,
            rarity.to_upper(),
            "  •  ".join(stat_parts),
            "  •  " + enchantment if not enchantment.is_empty() else ""
        ]
        gear_button.custom_minimum_size = Vector2(0.0, 76.0)
        gear_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        gear_button.add_theme_font_size_override("font_size", 14)
        gear_button.mouse_filter = Control.MOUSE_FILTER_STOP
        gear_button.pressed.connect(func(): hero.equip_gear(uid))
        _style_hud_button(gear_button)
        gear_buttons_container.add_child(gear_button)

func _on_interact_pressed() -> void:
    if is_instance_valid(nearby_chest):
        message_label.text = str(nearby_chest.call("open", hero))
        nearby_chest = null
        interact_button.visible = false
        return
    if not is_instance_valid(nearby_npc):
        return
    if nearby_npc.is_in_group("merchants"):
        var world_life := get_node_or_null("WorldLife")
        if is_instance_valid(world_life) and world_life.has_method("interact_with_merchant"):
            world_life.call("interact_with_merchant")
        interact_button.visible = false
        return
    var npc_name := str(nearby_npc.name).replace("_", " ")
    var lines := [
        "As trilhas ao norte estão cheias de criaturas. Mantenha sua espada pronta.",
        "Ouvi dizer que ruínas antigas escondem tesouros. Explore com cuidado.",
        "A floresta está mudando... Goblins e esqueletos estão cada vez mais ousados.",
        "Se precisar de abrigo, procure uma construção perto das colinas."
    ]
    var index := absi(hash(npc_name)) % lines.size()
    dialogue_label.text = npc_name + ": " + lines[index]
    dialogue_panel.visible = true
    interact_button.visible = false
    var campaign := get_node_or_null("CampaignManager")
    if is_instance_valid(campaign) and campaign.has_method("set_external_dialogue_open"):
        campaign.call("set_external_dialogue_open", true)

func _on_attack_button_down() -> void:
    attack_held = true
    if is_instance_valid(hero):
        hero.attack()

func _on_attack_button_up() -> void:
    attack_held = false

func _on_health_changed(current: int, maximum: int) -> void:
    health_label.text = "VIDA  %d / %d" % [current, maximum]
    if is_instance_valid(health_bar):
        health_bar.max_value = maximum
        health_bar.value = current

func _on_experience_changed(current: int, needed: int, current_level: int) -> void:
    level_label.text = "Guerreiro • Nível %d" % current_level
    xp_label.text = "XP  %d / %d" % [current, needed]
    if is_instance_valid(xp_bar):
        xp_bar.max_value = needed
        xp_bar.value = current


func _refresh_world_info() -> void:
    if not is_instance_valid(gold_label) or not is_instance_valid(hero):
        return
    gold_label.text = "MOEDAS  %d" % int(hero.gold)

func _apply_hud_safe_area(target: Control) -> void:
    var viewport_size: Vector2 = get_viewport().get_visible_rect().size
    var window_size: Vector2i = DisplayServer.window_get_size()
    var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
    var left_margin := 24.0
    var top_margin := 18.0
    var right_margin := 24.0
    var bottom_margin := 18.0
    if window_size.x > 0 and window_size.y > 0 and safe_rect.size.x > 0 and safe_rect.size.y > 0:
        var scale_x: float = viewport_size.x / float(window_size.x)
        var scale_y: float = viewport_size.y / float(window_size.y)
        left_margin += float(safe_rect.position.x) * scale_x
        top_margin += float(safe_rect.position.y) * scale_y
        right_margin += float(window_size.x - safe_rect.end.x) * scale_x
        bottom_margin += float(window_size.y - safe_rect.end.y) * scale_y
    target.offset_left = left_margin
    target.offset_top = top_margin
    target.offset_right = -right_margin
    target.offset_bottom = -bottom_margin


func _refresh_hud() -> void:
    _on_health_changed(hero.health, hero.max_health)
    _on_experience_changed(hero.experience, hero.level * 100, hero.level)
    _on_mana_changed(int(hero.mana), hero.max_mana)
    _refresh_world_info()

func _scene_mesh_bounds(node: Node, root: Node3D) -> AABB:
    var combined := AABB()
    var has_bounds := false
    if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
        var mesh_node := node as MeshInstance3D
        combined = mesh_node.mesh.get_aabb() * (root.global_transform.affine_inverse() * mesh_node.global_transform)
        has_bounds = true
    for child in node.get_children():
        if child is Node3D:
            var child_bounds := _scene_mesh_bounds(child, root)
            if child_bounds.size.length_squared() > 0.0001:
                combined = combined.merge(child_bounds) if has_bounds else child_bounds
                has_bounds = true
    return combined if has_bounds else AABB()
