extends Node3D

const PlayerScript = preload("res://scripts/player.gd")
const EnemyScript = preload("res://scripts/enemy.gd")
const JoystickScript = preload("res://scripts/virtual_joystick.gd")

var hero: EldoriaPlayer
var camera: Camera3D
var health_label: Label
var level_label: Label
var xp_label: Label
var message_label: Label
var move_joystick: EldoriaVirtualJoystick
var look_joystick: EldoriaVirtualJoystick
var camera_yaw: float = 0.785
var camera_pitch: float = 0.82
var camera_distance: float = 18.0
var look_input: Vector2 = Vector2.ZERO

func _ready() -> void:
    _create_environment()
    _create_ground()
    _create_forest()
    _create_player()
    _spawn_enemies()
    _create_camera()
    _create_hud()
    _refresh_hud()

func _process(delta: float) -> void:
    if is_instance_valid(hero) and is_instance_valid(camera):
        if is_instance_valid(move_joystick):
            hero.move_input = move_joystick.value
        if is_instance_valid(look_joystick):
            look_input = look_joystick.value
        camera_yaw -= look_input.x * delta * 2.5
        camera_pitch = clampf(camera_pitch + look_input.y * delta * 1.8, 0.38, 1.25)
        hero.camera_yaw = camera_yaw
        var target := hero.global_position + Vector3(0.0, 0.8, 0.0)
        var horizontal := cos(camera_pitch) * camera_distance
        var offset := Vector3(sin(camera_yaw) * horizontal, sin(camera_pitch) * camera_distance, cos(camera_yaw) * horizontal)
        camera.global_position = camera.global_position.lerp(target + offset, minf(1.0, delta * 7.0))
        camera.look_at(target, Vector3.UP)

func _create_environment() -> void:
    var world_env := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_SKY
    environment.sky = Sky.new()
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color(0.62, 0.69, 0.76)
    environment.ambient_light_energy = 0.7
    world_env.environment = environment
    add_child(world_env)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
    sun.light_energy = 1.15
    sun.shadow_enabled = true
    add_child(sun)

func _create_ground() -> void:
    var ground := StaticBody3D.new()
    ground.name = "Ground"
    var mesh_instance := MeshInstance3D.new()
    var mesh := PlaneMesh.new()
    mesh.size = Vector2(90.0, 90.0)
    mesh_instance.mesh = mesh
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.22, 0.34, 0.19)
    material.roughness = 1.0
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

func _create_tree(pos: Vector3) -> void:
    var tree := Node3D.new()
    tree.position = pos
    var trunk := MeshInstance3D.new()
    var trunk_mesh := CylinderMesh.new()
    trunk_mesh.top_radius = 0.18
    trunk_mesh.bottom_radius = 0.28
    trunk_mesh.height = 1.8
    trunk.mesh = trunk_mesh
    trunk.position.y = 0.9
    var bark := StandardMaterial3D.new()
    bark.albedo_color = Color(0.28, 0.17, 0.10)
    trunk.material_override = bark
    tree.add_child(trunk)
    var crown := MeshInstance3D.new()
    var crown_mesh := SphereMesh.new()
    crown_mesh.radius = 1.0
    crown_mesh.height = 1.8
    crown.mesh = crown_mesh
    crown.position.y = 2.35
    var leaves := StandardMaterial3D.new()
    leaves.albedo_color = Color(0.12, 0.31, 0.15)
    crown.material_override = leaves
    tree.add_child(crown)
    add_child(tree)

func _create_rock(pos: Vector3) -> void:
    var rock := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = 0.55
    mesh.height = 0.75
    rock.mesh = mesh
    rock.position = pos + Vector3(0.0, 0.25, 0.0)
    rock.scale = Vector3(1.2, 0.7, 0.9)
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.34, 0.36, 0.34)
    rock.material_override = material
    add_child(rock)

func _create_player() -> void:
    hero = PlayerScript.new()
    hero.name = "Player"
    hero.position = Vector3.ZERO
    hero.health_changed.connect(_on_health_changed)
    hero.experience_changed.connect(_on_experience_changed)
    add_child(hero)

func _spawn_enemies() -> void:
    var positions := [Vector3(5.0, 0.0, 2.0), Vector3(-6.0, 0.0, -3.0), Vector3(8.0, 0.0, -7.0), Vector3(-10.0, 0.0, 8.0), Vector3(2.0, 0.0, 12.0)]
    for i in range(positions.size()):
        var enemy: EldoriaEnemy = EnemyScript.new()
        enemy.name = "Goblin_%02d" % (i + 1)
        enemy.position = positions[i]
        add_child(enemy)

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
    var layer := CanvasLayer.new()
    add_child(layer)
    var panel := PanelContainer.new()
    panel.position = Vector2(18.0, 18.0)
    panel.custom_minimum_size = Vector2(260.0, 92.0)
    layer.add_child(panel)
    var info := VBoxContainer.new()
    panel.add_child(info)
    health_label = Label.new()
    health_label.add_theme_font_size_override("font_size", 20)
    info.add_child(health_label)
    level_label = Label.new()
    level_label.add_theme_font_size_override("font_size", 17)
    info.add_child(level_label)
    xp_label = Label.new()
    info.add_child(xp_label)
    message_label = Label.new()
    message_label.text = "Floresta de Eldoria  •  Explore e derrote os goblins!"
    message_label.position = Vector2(18.0, 122.0)
    message_label.add_theme_font_size_override("font_size", 18)
    layer.add_child(message_label)

    move_joystick = JoystickScript.new()
    move_joystick.name = "MoveJoystick"
    move_joystick.anchor_left = 0.0
    move_joystick.anchor_right = 0.0
    move_joystick.anchor_top = 1.0
    move_joystick.anchor_bottom = 1.0
    move_joystick.offset_left = 28.0
    move_joystick.offset_top = -190.0
    move_joystick.offset_right = 188.0
    move_joystick.offset_bottom = -30.0
    layer.add_child(move_joystick)

    look_joystick = JoystickScript.new()
    look_joystick.name = "CameraJoystick"
    look_joystick.base_color = Color(0.10, 0.14, 0.19, 0.38)
    look_joystick.knob_color = Color(0.78, 0.84, 0.92, 0.68)
    look_joystick.anchor_left = 1.0
    look_joystick.anchor_right = 1.0
    look_joystick.anchor_top = 1.0
    look_joystick.anchor_bottom = 1.0
    look_joystick.offset_left = -188.0
    look_joystick.offset_top = -190.0
    look_joystick.offset_right = -28.0
    look_joystick.offset_bottom = -30.0
    layer.add_child(look_joystick)

    var attack_button := Button.new()
    attack_button.text = "⚔  ATACAR"
    attack_button.position = Vector2(-174.0, -280.0)
    attack_button.anchor_left = 1.0
    attack_button.anchor_right = 1.0
    attack_button.anchor_top = 1.0
    attack_button.anchor_bottom = 1.0
    attack_button.custom_minimum_size = Vector2(150.0, 68.0)
    attack_button.add_theme_font_size_override("font_size", 20)
    attack_button.pressed.connect(_on_attack_pressed)
    layer.add_child(attack_button)

func _on_attack_pressed() -> void:
    if is_instance_valid(hero):
        hero.attack()

func _on_health_changed(current: int, maximum: int) -> void:
    health_label.text = "Vida: %d / %d" % [current, maximum]

func _on_experience_changed(current: int, needed: int, current_level: int) -> void:
    level_label.text = "Guerreiro • Nível %d" % current_level
    xp_label.text = "Experiência: %d / %d" % [current, needed]

func _refresh_hud() -> void:
    _on_health_changed(hero.health, hero.max_health)
    _on_experience_changed(hero.experience, hero.level * 100, hero.level)
