extends Node

const EnemyScript = preload("res://scripts/enemy.gd")

var world: Node3D
var hero: Node3D
var quest_state: int = 0
var defeated_count: int = 0
var boss_ref: Node3D
var boss_retry_timer: float = 0.0
var tracked_enemy_ids: Dictionary = {}
var progress_loaded: bool = false
var guardian_defeated: bool = false
var campaign_completed: bool = false
var external_dialogue_open: bool = false

const SAVE_PATH: String = "user://eldoria_save.cfg"

var mission_button: Button
var tracker_panel: PanelContainer
var tracker_title: Label
var tracker_text: Label
var dialogue_panel: PanelContainer
var dialogue_title: Label
var dialogue_text: Label
var accept_button: Button
var close_button: Button

const QUEST_KILLS: int = 5
const BOSS_HEALTH: int = 280

func _ready() -> void:
    _create_ui()

func _process(delta: float) -> void:
    if not is_instance_valid(world):
        world = get_parent() as Node3D
    if not is_instance_valid(hero):
        hero = get_tree().get_first_node_in_group("player") as Node3D
    if not is_instance_valid(world) or not is_instance_valid(hero):
        return

    _connect_enemy_signals()
    if not progress_loaded:
        _read_campaign_progress()
    _update_nearby_npc()

    if quest_state == 2:
        # Recupera a referencia se o chefe ainda existe na arvore, evitando duplicatas.
        if not is_instance_valid(boss_ref):
            boss_ref = _find_existing_campaign_boss()
        if not is_instance_valid(boss_ref):
            boss_retry_timer -= delta
            if boss_retry_timer <= 0.0:
                boss_retry_timer = 2.0
                _spawn_campaign_boss()
        else:
            boss_retry_timer = 0.0

func _create_ui() -> void:
    var layer := CanvasLayer.new()
    layer.name = "CampaignUI"
    layer.layer = 8
    add_child(layer)
    var safe_root := Control.new()
    safe_root.name = "CampaignSafeArea"
    safe_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    safe_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _apply_campaign_safe_area(safe_root)
    layer.add_child(safe_root)

    tracker_panel = PanelContainer.new()
    tracker_panel.name = "QuestTracker"
    tracker_panel.anchor_left = 1.0
    tracker_panel.anchor_right = 1.0
    tracker_panel.anchor_top = 0.0
    tracker_panel.anchor_bottom = 0.0
    tracker_panel.position = Vector2(-330.0, 170.0)
    tracker_panel.custom_minimum_size = Vector2(300.0, 100.0)
    tracker_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    tracker_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.055, 0.075, 0.94), Color(0.70, 0.57, 0.30, 0.9)))
    safe_root.add_child(tracker_panel)

    var tracker_box := VBoxContainer.new()
    tracker_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    tracker_box.add_theme_constant_override("separation", 5)
    tracker_panel.add_child(tracker_box)

    tracker_title = Label.new()
    tracker_title.text = "CAMPANHA • A LENDA DAS RUÍNAS"
    tracker_title.add_theme_font_size_override("font_size", 15)
    tracker_title.add_theme_color_override("font_color", Color(0.94, 0.81, 0.53))
    tracker_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    tracker_box.add_child(tracker_title)

    tracker_text = Label.new()
    tracker_text.add_theme_font_size_override("font_size", 13)
    tracker_text.add_theme_color_override("font_color", Color(0.88, 0.91, 0.88))
    tracker_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    tracker_text.custom_minimum_size = Vector2(270.0, 58.0)
    tracker_box.add_child(tracker_text)

    mission_button = Button.new()
    mission_button.name = "MissionButton"
    mission_button.text = "MISSÃO"
    mission_button.anchor_left = 0.5
    mission_button.anchor_right = 0.5
    mission_button.anchor_top = 1.0
    mission_button.anchor_bottom = 1.0
    mission_button.position = Vector2(10.0, -88.0)
    mission_button.custom_minimum_size = Vector2(150.0, 56.0)
    mission_button.add_theme_font_size_override("font_size", 17)
    mission_button.focus_mode = Control.FOCUS_NONE
    mission_button.visible = false
    mission_button.pressed.connect(_on_mission_button_pressed)
    _style_button(mission_button)
    safe_root.add_child(mission_button)

    dialogue_panel = PanelContainer.new()
    dialogue_panel.name = "CampaignDialogue"
    dialogue_panel.anchor_left = 0.5
    dialogue_panel.anchor_right = 0.5
    dialogue_panel.anchor_top = 0.5
    dialogue_panel.anchor_bottom = 0.5
    dialogue_panel.offset_left = -235.0
    dialogue_panel.offset_right = 235.0
    dialogue_panel.offset_top = -155.0
    dialogue_panel.offset_bottom = 155.0
    dialogue_panel.visible = false
    dialogue_panel.mouse_filter = Control.MOUSE_FILTER_STOP
    dialogue_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.055, 0.075, 0.98), Color(0.76, 0.64, 0.37, 1.0)))
    safe_root.add_child(dialogue_panel)

    var dialogue_box := VBoxContainer.new()
    dialogue_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
    dialogue_box.add_theme_constant_override("separation", 14)
    dialogue_panel.add_child(dialogue_box)

    dialogue_title = Label.new()
    dialogue_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    dialogue_title.add_theme_font_size_override("font_size", 22)
    dialogue_title.add_theme_color_override("font_color", Color(0.96, 0.83, 0.56))
    dialogue_box.add_child(dialogue_title)

    dialogue_text = Label.new()
    dialogue_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    dialogue_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    dialogue_text.custom_minimum_size = Vector2(420.0, 92.0)
    dialogue_text.add_theme_font_size_override("font_size", 16)
    dialogue_text.add_theme_color_override("font_color", Color(0.92, 0.94, 0.90))
    dialogue_box.add_child(dialogue_text)

    accept_button = Button.new()
    accept_button.text = "ACEITAR MISSÃO"
    accept_button.custom_minimum_size = Vector2(0.0, 54.0)
    accept_button.add_theme_font_size_override("font_size", 17)
    accept_button.pressed.connect(_accept_quest)
    _style_button(accept_button)
    dialogue_box.add_child(accept_button)

    close_button = Button.new()
    close_button.text = "FECHAR"
    close_button.custom_minimum_size = Vector2(0.0, 48.0)
    close_button.pressed.connect(_close_dialogue)
    _style_button(close_button)
    dialogue_box.add_child(close_button)

    _update_tracker()

func _panel_style(background_color: Color, border_color: Color) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = background_color
    style.border_color = border_color
    style.set_border_width_all(2)
    style.set_corner_radius_all(12)
    style.content_margin_left = 14.0
    style.content_margin_right = 14.0
    style.content_margin_top = 10.0
    style.content_margin_bottom = 10.0
    return style

func _style_button(button: Button) -> void:
    button.mouse_filter = Control.MOUSE_FILTER_STOP
    button.add_theme_stylebox_override("normal", _panel_style(Color(0.12, 0.25, 0.20, 0.98), Color(0.62, 0.78, 0.53, 0.95)))
    button.add_theme_stylebox_override("hover", _panel_style(Color(0.17, 0.34, 0.25, 1.0), Color(0.80, 0.91, 0.64, 1.0)))
    button.add_theme_stylebox_override("pressed", _panel_style(Color(0.07, 0.16, 0.13, 1.0), Color(0.80, 0.91, 0.64, 1.0)))
    button.add_theme_color_override("font_color", Color(0.97, 0.95, 0.84))
    button.add_theme_color_override("font_hover_color", Color.WHITE)

func _connect_enemy_signals() -> void:
    for candidate in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(candidate):
            continue
        var instance_id: int = candidate.get_instance_id()
        if tracked_enemy_ids.has(instance_id):
            continue
        if candidate.has_signal("defeated_signal"):
            candidate.connect("defeated_signal", Callable(self, "_on_enemy_defeated"))
            tracked_enemy_ids[instance_id] = true

func _update_nearby_npc() -> void:
    var nearest_npc: Node3D
    var nearest_distance := 4.2
    for candidate in get_tree().get_nodes_in_group("village_npcs"):
        if not is_instance_valid(candidate):
            continue
        # O mercador tem interação própria e não oferece a missão da campanha.
        if candidate.is_in_group("merchants"):
            continue
        var distance := hero.global_position.distance_to(candidate.global_position)
        if distance < nearest_distance:
            nearest_distance = distance
            nearest_npc = candidate as Node3D
    mission_button.visible = is_instance_valid(nearest_npc) and not dialogue_panel.visible and not external_dialogue_open

func _on_mission_button_pressed() -> void:
    match quest_state:
        0:
            _show_dialogue(
                "A LENDA DAS RUÍNAS",
                "Os viajantes contam que criaturas estão atacando as trilhas de Eldoria. Derrote 5 criaturas para atrair o Guardião das Ruínas. Vença o guardião e ajude a salvar a região.",
                true
            )
        1:
            _show_dialogue(
                "MISSÃO EM ANDAMENTO",
                "As criaturas ainda ameaçam as trilhas. Você derrotou %d de %d. Continue a caçada!" % [defeated_count, QUEST_KILLS],
                false
            )
        2:
            _show_dialogue(
                "O GUARDIÃO DESPERTOU",
                "O Guardião das Ruínas apareceu nas proximidades. Prepare-se para uma batalha difícil e derrote-o para concluir a campanha.",
                false
            )
        3:
            _show_dialogue(
                "CAMPANHA CONCLUÍDA",
                "Você derrotou o Guardião das Ruínas e protegeu Eldoria. A região está livre desta ameaça. Recompensa recebida: 250 XP.",
                false
            )

func _show_dialogue(title_text: String, body_text: String, can_accept: bool) -> void:
    dialogue_title.text = title_text
    dialogue_text.text = body_text
    accept_button.visible = can_accept
    close_button.text = "AGORA NÃO" if can_accept else "FECHAR"
    dialogue_panel.visible = true
    mission_button.visible = false
    if is_instance_valid(world) and world.has_method("set_context_interactions_suppressed"):
        world.call("set_context_interactions_suppressed", true)

func _accept_quest() -> void:
    if quest_state != 0:
        return
    quest_state = 1
    defeated_count = 0
    guardian_defeated = false
    campaign_completed = false
    _save_campaign_progress()
    _update_tracker()
    _close_dialogue()

func _close_dialogue() -> void:
    dialogue_panel.visible = false
    if is_instance_valid(world) and world.has_method("set_context_interactions_suppressed"):
        world.call("set_context_interactions_suppressed", false)


func set_external_dialogue_open(value: bool) -> void:
    external_dialogue_open = value
    if value and is_instance_valid(mission_button):
        mission_button.visible = false


func _apply_campaign_safe_area(target: Control) -> void:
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

func _update_tracker() -> void:
    if not is_instance_valid(tracker_text):
        return
    match quest_state:
        0:
            tracker_text.text = "Objetivo: fale com um viajante na vila para receber sua primeira missão."
        1:
            tracker_text.text = "Objetivo: derrote criaturas nas trilhas.\nProgresso: %d / %d" % [defeated_count, QUEST_KILLS]
        2:
            tracker_text.text = "Objetivo final: encontre e derrote o Guardião das Ruínas!"
        3:
            tracker_text.text = "Concluído! Eldoria está protegida.\nRecompensa: 250 XP"

func _on_enemy_defeated(enemy: Node3D) -> void:
    if not is_instance_valid(enemy):
        return
    tracked_enemy_ids.erase(enemy.get_instance_id())
    if enemy.is_in_group("campaign_boss"):
        if quest_state == 2:
            quest_state = 3
            guardian_defeated = true
            campaign_completed = true
            boss_ref = null
            if is_instance_valid(hero) and hero.has_method("gain_experience"):
                # A gravação conjunta será feita após atualizar o estágio da campanha.
                hero.call("gain_experience", 250, false)
            _update_tracker()
            _show_dialogue(
                "CAMPANHA CONCLUÍDA",
                "Você derrotou o Guardião das Ruínas e protegeu Eldoria. Recompensa recebida: 250 XP.",
                false
            )
            # Grava campanha e personagem juntos, evitando progresso desencontrado.
            _save_campaign_progress()
        return

    if quest_state != 1:
        return
    defeated_count = mini(defeated_count + 1, QUEST_KILLS)
    if defeated_count >= QUEST_KILLS:
        quest_state = 2
        _save_campaign_progress()
        _update_tracker()
        _spawn_campaign_boss()
        _show_dialogue(
            "O GUARDIÃO DESPERTOU!",
            "As cinco criaturas foram derrotadas, mas isso despertou o Guardião das Ruínas! Ele apareceu nas proximidades. Derrote-o para concluir a campanha.",
            false
        )
    else:
        _save_campaign_progress()
        _update_tracker()

func _read_campaign_progress() -> void:
    var save := ConfigFile.new()
    var error := save.load(SAVE_PATH)
    if error == OK and save.has_section("campaign"):
        quest_state = clampi(int(save.get_value("campaign", "quest_state", 0)), 0, 3)
        defeated_count = clampi(int(save.get_value("campaign", "defeated_count", 0)), 0, QUEST_KILLS)
        guardian_defeated = bool(save.get_value("campaign", "guardian_defeated", quest_state == 3))
        campaign_completed = bool(save.get_value("campaign", "campaign_completed", quest_state == 3))
    else:
        quest_state = 0
        defeated_count = 0
        guardian_defeated = false
        campaign_completed = false

    # Normaliza dados para que os indicadores e o estágio nunca se contradigam.
    if guardian_defeated or campaign_completed:
        guardian_defeated = true
        campaign_completed = true
        quest_state = 3
        defeated_count = QUEST_KILLS
    elif quest_state == 2:
        defeated_count = QUEST_KILLS
    elif quest_state == 1:
        defeated_count = mini(defeated_count, QUEST_KILLS - 1)
    else:
        quest_state = 0
        defeated_count = 0

    progress_loaded = true
    _update_tracker()


func _save_campaign_progress() -> bool:
    var save := ConfigFile.new()
    if FileAccess.file_exists(SAVE_PATH):
        var load_error := save.load(SAVE_PATH)
        if load_error != OK:
            _notify_save_feedback("Falha ao salvar")
            push_error("Não foi possível ler o salvamento existente ao gravar a campanha (erro %d)." % load_error)
            return false

    save.set_value("campaign", "quest_state", quest_state)
    save.set_value("campaign", "defeated_count", defeated_count)
    save.set_value("campaign", "guardian_defeated", guardian_defeated)
    save.set_value("campaign", "campaign_completed", campaign_completed)
    # Grava campanha e personagem no mesmo ConfigFile e em uma única operação,
    # evitando que um encerramento entre duas gravações deixe dados desencontrados.
    if is_instance_valid(hero) and hero.has_method("write_player_save_data"):
        hero.call("write_player_save_data", save)

    var error := save.save(SAVE_PATH)
    if error != OK:
        _notify_save_feedback("Falha ao salvar")
        push_error("Falha ao gravar campanha e personagem (erro %d)." % error)
        return false

    _notify_save_feedback("Jogo salvo")
    return true

func _notify_save_feedback(message: String) -> void:
    if is_instance_valid(hero) and hero.has_signal("spell_message"):
        hero.emit_signal("spell_message", message)


# Chamado também pelo botão CARREGAR JOGO do personagem.
func load_campaign_progress() -> void:
    _read_campaign_progress()
    _sync_campaign_boss_state()


func _sync_campaign_boss_state() -> void:
    var existing_boss := _find_existing_campaign_boss()
    if quest_state == 2:
        if is_instance_valid(existing_boss):
            boss_ref = existing_boss
        elif is_instance_valid(world) and is_instance_valid(hero):
            boss_ref = null
            _spawn_campaign_boss()
    else:
        for candidate in get_tree().get_nodes_in_group("campaign_boss"):
            if is_instance_valid(candidate):
                candidate.queue_free()
        boss_ref = null


func _find_existing_campaign_boss() -> Node3D:
    for candidate in get_tree().get_nodes_in_group("campaign_boss"):
        if not is_instance_valid(candidate):
            continue
        if candidate.get("defeated") == false:
            return candidate as Node3D
    return null


func _spawn_campaign_boss() -> void:
    if not is_instance_valid(world) or not is_instance_valid(hero):
        return

    # Uma instancia viva do grupo tem prioridade sobre qualquer novo spawn.
    var existing_boss := _find_existing_campaign_boss()
    if is_instance_valid(existing_boss):
        boss_ref = existing_boss
        boss_retry_timer = 0.0
        return

    var boss := EnemyScript.new() as EldoriaEnemy
    boss.name = "Guardiao_das_Ruinas"
    boss.max_health = BOSS_HEALTH
    boss.damage = 18
    boss.move_speed = 1.7
    boss.experience_reward = 0
    boss.model_path = "res://assets/monsters/Skeleton_Minion.glb"
    boss.scale = Vector3.ONE * 1.3
    boss.add_to_group("campaign_boss")
    boss.connect("defeated_signal", Callable(self, "_on_enemy_defeated"))

    var angle := randf_range(0.0, TAU)
    var distance := 20.0
    var spawn_position := hero.global_position + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
    spawn_position.y = float(world.call("_terrain_mesh_height", spawn_position.x, spawn_position.z))
    boss.position = spawn_position
    boss_ref = boss
    world.add_child(boss)
    tracked_enemy_ids[boss.get_instance_id()] = true
    boss_retry_timer = 0.0
