extends Node

const NPCScript = preload("res://scripts/npc.gd")
const DAY_LENGTH_SECONDS := 720.0
const AMBIENT_RATE := 22050.0
const AMBIENT_CHUNK := 512
const BRIGHTNESS_MIN := 0.75
const BRIGHTNESS_MAX := 1.15
const BRIGHTNESS_STEP := 0.05
const BRIGHTNESS_CONFIG_PATH := "user://eldoria_settings.cfg"

var brightness_level := 1.0
var visual_quality := 1
var brightness_label: Label
var world: Node3D
var hero: Node3D
var world_environment: WorldEnvironment
var sun: DirectionalLight3D
var sky_material: ProceduralSkyMaterial
var time_of_day := 8.0
var visual_timer := 0.0
var weather_timer := 105.0
var event_timer := 95.0
var banner_timer := 0.0
var discount_timer := 0.0
var weather := "Céu limpo"
var rng := RandomNumberGenerator.new()
var ambience_rng := RandomNumberGenerator.new()
var merchant: Node3D
var shop_panel: PanelContainer
var shop_gold_label: Label
var shop_items_container: VBoxContainer
var world_label: Label
var debug_label: Label
var debug_enabled := false
var debug_update_timer := 0.0
var banner_label: Label
var rain_particles: CPUParticles3D
var ambient_player: AudioStreamPlayer
var ambient_playback: AudioStreamGeneratorPlayback
var ambient_phase := 0.0
var ambient_chirp_phase := 0.0

func _ready() -> void:
    rng.randomize()
    ambience_rng.randomize()
    call_deferred("_initialize_world")

func _initialize_world() -> void:
    await get_tree().process_frame
    world = get_parent() as Node3D
    if not is_instance_valid(world):
        return
    hero = get_tree().get_first_node_in_group("player") as Node3D
    world_environment = _find_world_environment(world)
    sun = _find_sun(world)
    if is_instance_valid(world_environment) and world_environment.environment != null and world_environment.environment.sky != null:
        sky_material = world_environment.environment.sky.sky_material as ProceduralSkyMaterial
    _load_brightness_setting()
    _create_merchant()
    _create_ui()
    _create_rain_effect()
    _create_ambient_audio()
    _apply_weather()
    _update_day_night(0.0)

func _process(delta: float) -> void:
    if not is_instance_valid(hero):
        hero = get_tree().get_first_node_in_group("player") as Node3D
    if not is_instance_valid(world) or not is_instance_valid(hero):
        return
    time_of_day = fposmod(time_of_day + delta * 24.0 / DAY_LENGTH_SECONDS, 24.0)
    visual_timer -= delta
    if visual_timer <= 0.0:
        visual_timer = 0.2
        _update_day_night(delta)
        _update_world_label()
    weather_timer -= delta
    if weather_timer <= 0.0:
        weather_timer = rng.randf_range(90.0, 155.0)
        _change_weather()
    event_timer -= delta
    if event_timer <= 0.0:
        event_timer = rng.randf_range(85.0, 145.0)
        _trigger_random_event()
    banner_timer = maxf(0.0, banner_timer - delta)
    if banner_timer <= 0.0 and is_instance_valid(banner_label):
        banner_label.visible = false
    discount_timer = maxf(0.0, discount_timer - delta)
    if is_instance_valid(rain_particles) and rain_particles.emitting:
        rain_particles.global_position = hero.global_position + Vector3(0.0, 7.5, 0.0)
    # Alimenta o gerador a cada frame com a quantidade real de frames disponíveis.
    _fill_ambient_audio()

func is_daytime() -> bool:
    return time_of_day >= 6.5 and time_of_day < 18.0

func _smooth_range(value: float, start_value: float, end_value: float) -> float:
    var t := clampf((value - start_value) / (end_value - start_value), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


func _weather_light_factor() -> float:
    # O clima reduz a luz direta e ambiente sem apagar completamente o cenário.
    match weather:
        "Chuva":
            return 0.78
        "Neblina":
            return 0.84
        "Tempestade":
            return 0.62
        _:
            return 1.0


func _update_day_night(_delta: float) -> void:
    # Amanhecer de 05h a 06h30; anoitecer de 18h a 20h.
    # A curva fica alinhada com o período de dia exibido no HUD.
    var sunrise := _smooth_range(time_of_day, 5.0, 6.5)
    var sunset := 1.0 - _smooth_range(time_of_day, 18.0, 20.0)
    var daylight := clampf(sunrise * sunset, 0.0, 1.0)
    var weather_factor := _weather_light_factor()
    var effective_daylight := daylight * weather_factor

    if is_instance_valid(world_environment) and world_environment.environment != null:
        var env := world_environment.environment
        # Ambiente claro durante o dia e uma luz azul mínima durante a noite.
        env.ambient_light_energy = lerpf(0.18, 1.00, effective_daylight)
        env.ambient_light_color = Color(0.20, 0.25, 0.40).lerp(
            Color(0.88, 0.91, 0.96), effective_daylight
        )
        env.tonemap_exposure = lerpf(1.00, 1.08, effective_daylight) * brightness_level

    if is_instance_valid(sun):
        # O sol nasce por volta das 05h e atinge a elevação máxima às 12h.
        # O eixo local -Z da DirectionalLight3D aponta os raios para o terreno.
        var solar_progress := clampf((time_of_day - 5.0) / 14.0, 0.0, 1.0)
        var solar_elevation := sin(solar_progress * PI)
        sun.rotation_degrees = Vector3(-solar_elevation * 70.0, -32.0, 0.0)
        sun.light_energy = lerpf(0.02, 1.90, effective_daylight)
        sun.light_color = Color(0.42, 0.48, 0.68).lerp(
            Color(1.0, 0.96, 0.86), effective_daylight
        )

    if is_instance_valid(sky_material):
        sky_material.sky_top_color = Color(0.008, 0.014, 0.045).lerp(
            Color(0.24, 0.43, 0.68), effective_daylight
        )
        sky_material.sky_horizon_color = Color(0.025, 0.035, 0.085).lerp(
            Color(0.62, 0.70, 0.78), effective_daylight
        )
        sky_material.ground_bottom_color = Color(0.012, 0.018, 0.030).lerp(
            Color(0.18, 0.23, 0.18), effective_daylight
        )
        sky_material.ground_horizon_color = Color(0.025, 0.035, 0.065).lerp(
            Color(0.46, 0.54, 0.43), effective_daylight
        )

func _update_world_label() -> void:
    if not is_instance_valid(world_label):
        return
    var hour := int(floor(time_of_day))
    var minute := int(floor((time_of_day - float(hour)) * 60.0))
    world_label.text = "%02d:%02d • %s • %s" % [
        hour, minute, "Dia" if is_daytime() else "Noite", weather
    ]
    debug_update_timer -= 0.2
    if debug_update_timer <= 0.0:
        debug_update_timer = 0.5
        _update_debug_label()
    _update_shop_gold()

func _update_debug_label() -> void:
    if not is_instance_valid(debug_label):
        return
    debug_label.visible = debug_enabled
    if not debug_enabled:
        return
    var sun_energy := sun.light_energy if is_instance_valid(sun) else 0.0
    var ambient_energy := 0.0
    var exposure := 1.0
    if is_instance_valid(world_environment) and world_environment.environment != null:
        ambient_energy = world_environment.environment.ambient_light_energy
        exposure = world_environment.environment.tonemap_exposure
    debug_label.text = "FPS %d  |  Sol %.2f  |  Ambiente %.2f  |  Exp %.2f" % [
        Engine.get_frames_per_second(), sun_energy, ambient_energy, exposure
    ]

func _load_brightness_setting() -> void:
    var config := ConfigFile.new()
    var error := config.load(BRIGHTNESS_CONFIG_PATH)
    if error == OK:
        brightness_level = clampf(
            float(config.get_value("display", "brightness", 1.0)),
            BRIGHTNESS_MIN,
            BRIGHTNESS_MAX
        )
        debug_enabled = bool(config.get_value("display", "debug_enabled", false))
        visual_quality = clampi(int(config.get_value("display", "visual_quality", 1)), 0, 2)
    else:
        brightness_level = 1.0
        debug_enabled = false
        visual_quality = 1

func _save_brightness_setting() -> void:
    var config := ConfigFile.new()
    if FileAccess.file_exists(BRIGHTNESS_CONFIG_PATH):
        var load_error := config.load(BRIGHTNESS_CONFIG_PATH)
        if load_error != OK:
            push_warning("Não foi possível preservar as configurações existentes.")
            return
    config.set_value("display", "brightness", brightness_level)
    config.set_value("display", "debug_enabled", debug_enabled)
    config.set_value("display", "visual_quality", visual_quality)
    var error := config.save(BRIGHTNESS_CONFIG_PATH)
    if error != OK:
        push_warning("Não foi possível salvar o brilho: %s" % error_string(error))

func _change_brightness(amount: float) -> void:
    var next_value := clampf(
        snappedf(brightness_level + amount, BRIGHTNESS_STEP),
        BRIGHTNESS_MIN,
        BRIGHTNESS_MAX
    )
    if is_equal_approx(next_value, brightness_level):
        return
    brightness_level = next_value
    _save_brightness_setting()
    _update_day_night(0.0)

func change_brightness(amount: float) -> void:
    _change_brightness(amount)

func set_debug_enabled(enabled: bool) -> void:
    if debug_enabled == enabled:
        _update_debug_label()
        return
    debug_enabled = enabled
    _save_brightness_setting()
    _update_debug_label()


func set_visual_quality(index: int) -> void:
    visual_quality = clampi(index, 0, 2)
    _save_brightness_setting()
    _apply_visual_quality()


func _apply_visual_quality() -> void:
    var particle_amounts := [48, 80, 120]
    if is_instance_valid(rain_particles):
        rain_particles.amount = particle_amounts[clampi(visual_quality, 0, 2)]
    if is_instance_valid(world):
        var effects := world.get_node_or_null("VisualEffects")
        if is_instance_valid(effects) and effects.has_method("set_visual_quality"):
            effects.call("set_visual_quality", visual_quality)

func _change_weather() -> void:
    var choices := ["Céu limpo", "Chuva", "Neblina", "Tempestade"]
    var next_weather: String = choices[rng.randi_range(0, choices.size() - 1)]
    if next_weather == weather:
        next_weather = choices[(choices.find(next_weather) + 1) % choices.size()]
    weather = next_weather
    _apply_weather()
    _show_banner("O clima mudou: " + weather, 5.0)

func _apply_weather() -> void:
    if not is_instance_valid(world_environment) or world_environment.environment == null:
        return
    var env := world_environment.environment
    match weather:
        "Chuva":
            env.fog_density = 0.009
            env.fog_light_color = Color(0.43, 0.52, 0.60)
            if is_instance_valid(rain_particles): rain_particles.emitting = true
        "Neblina":
            env.fog_density = 0.022
            env.fog_light_color = Color(0.62, 0.67, 0.70)
            if is_instance_valid(rain_particles): rain_particles.emitting = false
        "Tempestade":
            env.fog_density = 0.016
            env.fog_light_color = Color(0.30, 0.36, 0.46)
            if is_instance_valid(rain_particles): rain_particles.emitting = true
        _:
            env.fog_density = 0.006
            env.fog_light_color = Color(0.56, 0.66, 0.58)
            if is_instance_valid(rain_particles): rain_particles.emitting = false

func _trigger_random_event() -> void:
    match rng.randi_range(0, 3):
        0:
            _show_banner("Emboscada! Criaturas foram avistadas nas proximidades.", 7.0)
            var existing := get_tree().get_nodes_in_group("enemies").size()
            for i in range(mini(2, maxi(0, 7 - existing))):
                var angle := rng.randf_range(0.0, TAU)
                var point := hero.global_position + Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(13.0, 19.0)
                point.y = float(world.call("_terrain_mesh_height", point.x, point.z))
                world.call("_spawn_hostile_at", point)
        1:
            _show_banner("Um baú perdido foi encontrado nas trilhas!", 7.0)
            if get_tree().get_nodes_in_group("treasure_chests").size() < 8:
                world.call("_spawn_treasure_chest")
        2:
            _show_banner("A floresta oferece uma bênção: vida e mana restauradas.", 7.0)
            var max_health := int(hero.get("max_health"))
            var max_mana := int(hero.get("max_mana"))
            hero.set("health", mini(max_health, int(hero.get("health")) + 22))
            hero.set("mana", minf(float(max_mana), float(hero.get("mana")) + 25.0))
            if hero.has_signal("health_changed"): hero.emit_signal("health_changed", int(hero.get("health")), max_health)
            if hero.has_signal("mana_changed"): hero.emit_signal("mana_changed", int(hero.get("mana")), max_mana)
        _:
            discount_timer = 55.0
            _show_banner("Feira da floresta! Desconto de 25% por 55 segundos.", 8.0)
            _update_shop_buttons()

func _show_banner(message: String, duration: float) -> void:
    if not is_instance_valid(banner_label): return
    banner_label.text = message
    banner_label.visible = true
    banner_timer = duration

func _create_merchant() -> void:
    var npc := NPCScript.new()
    npc.name = "Mercador_Dario"
    npc.set("is_merchant", true)
    npc.add_to_group("merchants")
    var model_path := "res://assets/npcs/Knight.glb"
    if ResourceLoader.exists(model_path):
        var packed := load(model_path) as PackedScene
        if packed != null:
            var model := packed.instantiate() as Node3D
            if model != null:
                npc.add_child(model)
                var bounds := _mesh_bounds(model, model)
                var horizontal := maxf(bounds.size.x, bounds.size.z)
                if bounds.size.y > 0.25 and horizontal > 0.15:
                    var scale_factor := clampf(minf(1.55 / bounds.size.y, 0.95 / horizontal), 0.005, 3.0)
                    model.scale = Vector3.ONE * scale_factor
                    model.position.y = -bounds.position.y * scale_factor
    npc.model_height = 1.55
    npc.position = Vector3(-3.8, 0.0, 6.0)
    npc.position.y = float(world.call("_terrain_mesh_height", npc.position.x, npc.position.z))
    world.add_child(npc)
    merchant = npc

func _mesh_bounds(node: Node, root: Node3D) -> AABB:
    var combined := AABB()
    var has_bounds := false
    if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
        var mesh_node := node as MeshInstance3D
        combined = mesh_node.mesh.get_aabb() * (root.global_transform.affine_inverse() * mesh_node.global_transform)
        has_bounds = true
    for child in node.get_children():
        if child is Node3D:
            var child_bounds := _mesh_bounds(child, root)
            if child_bounds.size.length_squared() > 0.0001:
                combined = combined.merge(child_bounds) if has_bounds else child_bounds
                has_bounds = true
    return combined if has_bounds else AABB()

func _create_ui() -> void:
    var layer := CanvasLayer.new()
    layer.name = "WorldLifeUI"
    layer.layer = 11
    add_child(layer)
    world_label = Label.new()
    world_label.position = Vector2(0.0, 12.0)
    world_label.anchor_left = 0.5
    world_label.anchor_right = 0.5
    world_label.offset_left = -130.0
    world_label.offset_right = 130.0
    world_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    world_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    world_label.add_theme_font_size_override("font_size", 14)
    world_label.add_theme_color_override("font_color", Color(0.94, 0.88, 0.69))
    layer.add_child(world_label)

    debug_label = Label.new()
    debug_label.name = "TechnicalDebug"
    debug_label.position = Vector2(0.0, 34.0)
    debug_label.anchor_left = 0.5
    debug_label.anchor_right = 0.5
    debug_label.offset_left = -300.0
    debug_label.offset_right = 300.0
    debug_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    debug_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    debug_label.add_theme_font_size_override("font_size", 12)
    debug_label.add_theme_color_override("font_color", Color(0.78, 0.84, 0.88))
    debug_label.visible = debug_enabled
    layer.add_child(debug_label)
    _update_debug_label()

    banner_label = Label.new()
    banner_label.position = Vector2(0.0, 62.0)
    banner_label.anchor_left = 0.5
    banner_label.anchor_right = 0.5
    banner_label.offset_left = -300.0
    banner_label.offset_right = 300.0
    banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    banner_label.add_theme_font_size_override("font_size", 17)
    banner_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.55))
    banner_label.visible = false
    layer.add_child(banner_label)

    shop_panel = PanelContainer.new()
    shop_panel.anchor_left = 0.5
    shop_panel.anchor_right = 0.5
    shop_panel.anchor_top = 0.5
    shop_panel.anchor_bottom = 0.5
    shop_panel.offset_left = -270.0
    shop_panel.offset_right = 270.0
    shop_panel.offset_top = -270.0
    shop_panel.offset_bottom = 270.0
    shop_panel.visible = false
    shop_panel.mouse_filter = Control.MOUSE_FILTER_STOP
    shop_panel.add_theme_stylebox_override("panel", _panel_style())
    layer.add_child(shop_panel)
    var shop_layout := VBoxContainer.new()
    shop_layout.name = "ShopLayout"
    shop_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
    shop_layout.add_theme_constant_override("separation", 9)
    shop_panel.add_child(shop_layout)

    var title := Label.new()
    title.text = "MERCADO DE ELDORIA"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.mouse_filter = Control.MOUSE_FILTER_IGNORE
    title.add_theme_font_size_override("font_size", 23)
    title.add_theme_color_override("font_color", Color(0.96, 0.83, 0.56))
    shop_layout.add_child(title)

    shop_gold_label = Label.new()
    shop_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    shop_gold_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    shop_gold_label.custom_minimum_size = Vector2(0.0, 38.0)
    shop_gold_label.add_theme_font_size_override("font_size", 19)
    shop_gold_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.52))
    shop_layout.add_child(shop_gold_label)

    var shop_scroll := ScrollContainer.new()
    shop_scroll.name = "ShopItemsScroll"
    shop_scroll.mouse_filter = Control.MOUSE_FILTER_STOP
    shop_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
    shop_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    shop_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    shop_layout.add_child(shop_scroll)

    shop_items_container = VBoxContainer.new()
    shop_items_container.name = "ShopItems"
    shop_items_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
    shop_items_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    shop_items_container.add_theme_constant_override("separation", 9)
    shop_scroll.add_child(shop_items_container)

    _add_shop_button(shop_items_container, "Poção de Vida", 35, 1)
    _add_shop_button(shop_items_container, "Poção de Mana", 30, 1)
    _add_shop_button(shop_items_container, "Erva", 12, 3)
    _add_shop_button(shop_items_container, "Minério de Ferro", 24, 2)

    var close := Button.new()
    close.text = "FECHAR"
    close.custom_minimum_size = Vector2(0.0, 52.0)
    close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    close.pressed.connect(func(): shop_panel.visible = false)
    _style_shop_button(close)
    shop_layout.add_child(close)
    _update_shop_gold()

func _add_shop_button(parent: VBoxContainer, item_name: String, price: int, amount: int) -> void:
    var button := Button.new()
    button.name = "Buy_" + item_name.replace(" ", "_")
    button.custom_minimum_size = Vector2(0.0, 58.0)
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.add_theme_font_size_override("font_size", 17)
    button.pressed.connect(_purchase.bind(item_name, price, amount))
    _style_shop_button(button)
    parent.add_child(button)
    _set_shop_button_text(button, item_name, price, amount)

func _set_shop_button_text(button: Button, item_name: String, base_price: int, amount: int) -> void:
    button.text = "%s\\nQuantidade: %d   •   Preço: %d moedas" % [
        item_name,
        amount,
        _shop_price(base_price)
    ]

func _update_shop_buttons() -> void:
    if not is_instance_valid(shop_panel): return
    for child in shop_panel.find_children("Buy_*", "Button", true, false):
        var button := child as Button
        var item_name := button.name.trim_prefix("Buy_").replace("_", " ")
        var base_price := 35
        var amount := 1
        match item_name:
            "Poção de Mana": base_price = 30
            "Erva":
                base_price = 12
                amount = 3
            "Minério de Ferro":
                base_price = 24
                amount = 2
        _set_shop_button_text(button, item_name, base_price, amount)

func _shop_price(base_price: int) -> int:
    return maxi(1, roundi(float(base_price) * (0.75 if discount_timer > 0.0 else 1.0)))

func _purchase(item_name: String, base_price: int, amount: int) -> void:
    if not is_instance_valid(hero): return
    var price := _shop_price(base_price)
    var coins := int(hero.get("gold"))
    if coins < price:
        _show_banner("Moedas insuficientes para comprar " + item_name + ".", 3.0)
        return
    hero.set("gold", coins - price)
    hero.call("add_item", item_name, amount)
    _update_shop_gold()
    _show_banner("Comprado: %s × %d" % [item_name, amount], 3.0)

func _update_shop_gold() -> void:
    if is_instance_valid(shop_gold_label) and is_instance_valid(hero):
        shop_gold_label.text = "Suas moedas: %d" % int(hero.get("gold"))

func open_merchant() -> void:
    if not is_instance_valid(hero) or not is_instance_valid(shop_panel): return
    if time_of_day < 7.0 or time_of_day >= 20.0:
        _show_banner("O mercador está descansando. Ele abre a loja às 07:00.", 4.0)
        return
    _update_shop_gold()
    _update_shop_buttons()
    shop_panel.visible = true

func interact_with_merchant() -> void:
    if not is_instance_valid(hero) or not is_instance_valid(merchant):
        return
    if hero.global_position.distance_to(merchant.global_position) > 4.5:
        return
    open_merchant()

func _panel_style() -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.025, 0.055, 0.075, 0.98)
    style.border_color = Color(0.76, 0.64, 0.37, 1.0)
    style.set_border_width_all(2)
    style.set_corner_radius_all(14)
    style.content_margin_left = 16.0
    style.content_margin_right = 16.0
    style.content_margin_top = 14.0
    style.content_margin_bottom = 14.0
    return style

func _style_shop_button(button: Button) -> void:
    button.mouse_filter = Control.MOUSE_FILTER_STOP
    button.custom_minimum_size.y = maxf(button.custom_minimum_size.y, 50.0)
    button.add_theme_font_size_override("font_size", 16)
    button.add_theme_color_override("font_color", Color(0.97, 0.95, 0.84))
    button.add_theme_stylebox_override("normal", _panel_style())
    button.add_theme_stylebox_override("hover", _panel_style())
    button.add_theme_stylebox_override("pressed", _panel_style())
    button.focus_mode = Control.FOCUS_NONE

func _create_rain_effect() -> void:
    rain_particles = CPUParticles3D.new()
    rain_particles.name = "RainParticles"
    var particle_amounts := [48, 80, 120]
    rain_particles.amount = particle_amounts[clampi(visual_quality, 0, 2)]
    rain_particles.lifetime = 1.25
    rain_particles.emitting = false
    rain_particles.local_coords = true
    rain_particles.visibility_aabb = AABB(Vector3(-14.0, -10.0, -14.0), Vector3(28.0, 22.0, 28.0))
    var process := ParticleProcessMaterial.new()
    process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
    process.emission_box_extents = Vector3(12.0, 7.0, 12.0)
    process.direction = Vector3(0.0, -1.0, 0.0)
    process.gravity = Vector3(0.0, -5.0, 0.0)
    process.initial_velocity_min = 13.0
    process.initial_velocity_max = 17.0
    process.scale_min = 0.7
    process.scale_max = 1.0
    rain_particles.process_material = process
    var drop := BoxMesh.new()
    drop.size = Vector3(0.018, 0.22, 0.018)
    rain_particles.draw_pass_1 = drop
    add_child(rain_particles)
    _apply_visual_quality()

func _create_ambient_audio() -> void:
    ambient_player = AudioStreamPlayer.new()
    var generator := AudioStreamGenerator.new()
    generator.mix_rate = AMBIENT_RATE
    generator.buffer_length = 0.6
    ambient_player.stream = generator
    ambient_player.volume_db = -22.0
    add_child(ambient_player)
    ambient_player.play()
    ambient_playback = ambient_player.get_stream_playback() as AudioStreamGeneratorPlayback

func _fill_ambient_audio() -> void:
    if not is_instance_valid(ambient_playback):
        return

    # O gerador consome AMBIENT_RATE frames por segundo. Preenche exatamente
    # o espaço livre do buffer para evitar underrun (silêncio/estalos).
    var frames_available := ambient_playback.get_frames_available()
    if frames_available <= 0:
        return

    var buffer := PackedVector2Array()
    buffer.resize(frames_available)
    var night := not is_daytime()
    var rainy := weather == "Chuva" or weather == "Tempestade"
    var noise_level := 0.010 if rainy else 0.0035
    var frequency := 190.0 if night else 880.0
    var tone_level := 0.006 if night else 0.009

    for i in range(frames_available):
        var noise := ambience_rng.randf_range(-1.0, 1.0)
        var sample := noise * noise_level

        ambient_phase = fposmod(ambient_phase + frequency / AMBIENT_RATE, 1.0)
        var tone := sin(ambient_phase * TAU)

        if night:
            sample += tone * tone_level
        else:
            # Envelope senoidal contínuo: evita ligar/desligar o tom
            # abruptamente e reduz cliques no início/fim de cada canto.
            ambient_chirp_phase = fposmod(ambient_chirp_phase + 3.0 / AMBIENT_RATE, 1.0)
            var chirp_envelope := maxf(0.0, sin(ambient_chirp_phase * TAU))
            sample += tone * tone_level * chirp_envelope

        var output := clampf(sample, -0.035, 0.035)
        buffer[i] = Vector2(output, output)

    ambient_playback.push_buffer(buffer)

func _find_world_environment(node: Node) -> WorldEnvironment:
    if node is WorldEnvironment: return node as WorldEnvironment
    for child in node.get_children():
        var found := _find_world_environment(child)
        if is_instance_valid(found): return found
    return null

func _find_sun(node: Node) -> DirectionalLight3D:
    if node is DirectionalLight3D: return node as DirectionalLight3D
    for child in node.get_children():
        var found := _find_sun(child)
        if is_instance_valid(found): return found
    return null
