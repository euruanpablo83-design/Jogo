extends Control

const SAVE_PATH := "user://eldoria_save.cfg"
const SETTINGS_PATH := "user://eldoria_settings.cfg"
const BRIGHTNESS_MIN := 0.75
const BRIGHTNESS_MAX := 1.15
const BRIGHTNESS_STEP := 0.05

var menu_page: Control
var settings_page: PanelContainer
var continue_button: Button
var brightness_value_label: Label
var debug_check: CheckBox
var new_game_dialog: ConfirmationDialog
var brightness_level := 1.0
var debug_enabled := false
var visual_quality := 1
var quality_option: OptionButton

func _ready() -> void:
    _load_settings()
    _build_menu()

func _build_menu() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

    var background := ColorRect.new()
    background.name = "Background"
    background.color = Color(0.025, 0.045, 0.075, 1.0)
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    background.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(background)

    var safe_root := Control.new()
    safe_root.name = "SafeArea"
    safe_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    _apply_safe_area(safe_root)
    add_child(safe_root)

    menu_page = Control.new()
    menu_page.name = "MainMenuPage"
    menu_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    safe_root.add_child(menu_page)

    var center := CenterContainer.new()
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    menu_page.add_child(center)

    var content := VBoxContainer.new()
    content.name = "MenuContent"
    content.custom_minimum_size = Vector2(380.0, 0.0)
    content.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    content.add_theme_constant_override("separation", 13)
    content.alignment = BoxContainer.ALIGNMENT_CENTER
    center.add_child(content)

    var title := Label.new()
    title.name = "GameTitle"
    title.text = "CHRONICLES\nOF ELDORIA"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    title.custom_minimum_size = Vector2(380.0, 112.0)
    title.add_theme_font_size_override("font_size", 38)
    title.add_theme_color_override("font_color", Color(0.91, 0.82, 0.59))
    content.add_child(title)

    var subtitle := Label.new()
    subtitle.text = "UMA AVENTURA AGUARDA POR VOCÊ"
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    subtitle.add_theme_font_size_override("font_size", 14)
    subtitle.add_theme_color_override("font_color", Color(0.70, 0.79, 0.83))
    content.add_child(subtitle)

    continue_button = _make_button("CONTINUAR", 62.0, 20)
    continue_button.visible = _has_valid_save()
    continue_button.pressed.connect(_continue_game)
    content.add_child(continue_button)

    var new_game_button := _make_button("NOVA PARTIDA", 62.0, 20)
    new_game_button.pressed.connect(_confirm_new_game)
    content.add_child(new_game_button)

    var settings_button := _make_button("CONFIGURAÇÕES", 58.0, 18)
    settings_button.pressed.connect(_open_settings)
    content.add_child(settings_button)

    settings_page = PanelContainer.new()
    settings_page.name = "SettingsPage"
    settings_page.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
    settings_page.custom_minimum_size = Vector2(430.0, 0.0)
    settings_page.visible = false
    settings_page.add_theme_stylebox_override("panel", _panel_style())
    safe_root.add_child(settings_page)

    var settings_box := VBoxContainer.new()
    settings_box.add_theme_constant_override("separation", 15)
    settings_page.add_child(settings_box)

    var settings_title := Label.new()
    settings_title.text = "CONFIGURAÇÕES"
    settings_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    settings_title.add_theme_font_size_override("font_size", 25)
    settings_title.add_theme_color_override("font_color", Color(0.94, 0.82, 0.57))
    settings_box.add_child(settings_title)

    var brightness_title := Label.new()
    brightness_title.text = "BRILHO"
    brightness_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    brightness_title.add_theme_font_size_override("font_size", 17)
    settings_box.add_child(brightness_title)

    var brightness_row := HBoxContainer.new()
    brightness_row.alignment = BoxContainer.ALIGNMENT_CENTER
    brightness_row.add_theme_constant_override("separation", 12)
    settings_box.add_child(brightness_row)

    var brightness_down := _make_button("−", 56.0, 24)
    brightness_down.custom_minimum_size.x = 64.0
    brightness_down.pressed.connect(_change_brightness.bind(-BRIGHTNESS_STEP))
    brightness_row.add_child(brightness_down)

    brightness_value_label = Label.new()
    brightness_value_label.custom_minimum_size = Vector2(150.0, 56.0)
    brightness_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    brightness_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    brightness_value_label.add_theme_font_size_override("font_size", 19)
    brightness_value_label.add_theme_color_override("font_color", Color(0.94, 0.88, 0.69))
    brightness_row.add_child(brightness_value_label)

    var brightness_up := _make_button("+", 56.0, 24)
    brightness_up.custom_minimum_size.x = 64.0
    brightness_up.pressed.connect(_change_brightness.bind(BRIGHTNESS_STEP))
    brightness_row.add_child(brightness_up)

    var quality_title := Label.new()
    quality_title.text = "QUALIDADE VISUAL"
    quality_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    quality_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
    quality_title.add_theme_font_size_override("font_size", 17)
    settings_box.add_child(quality_title)

    quality_option = OptionButton.new()
    quality_option.custom_minimum_size = Vector2(320.0, 48.0)
    quality_option.mouse_filter = Control.MOUSE_FILTER_STOP
    quality_option.add_item("Baixa", 0)
    quality_option.add_item("Média", 1)
    quality_option.add_item("Alta", 2)
    quality_option.item_selected.connect(_on_quality_selected)
    settings_box.add_child(quality_option)

    debug_check = CheckBox.new()
    debug_check.text = "Mostrar debug (FPS, sol, ambiente e exposição)"
    debug_check.custom_minimum_size = Vector2(0.0, 56.0)
    debug_check.button_pressed = debug_enabled
    debug_check.add_theme_font_size_override("font_size", 15)
    debug_check.toggled.connect(_on_debug_toggled)
    settings_box.add_child(debug_check)

    var back_button := _make_button("VOLTAR", 58.0, 18)
    back_button.pressed.connect(_close_settings)
    settings_box.add_child(back_button)

    new_game_dialog = ConfirmationDialog.new()
    new_game_dialog.title = "NOVA PARTIDA"
    new_game_dialog.dialog_text = "Isso apagará o salvamento atual, incluindo o progresso da campanha. As configurações de brilho, qualidade visual e debug serão mantidas. Deseja continuar?"
    new_game_dialog.ok_button_text = "APAGAR E COMEÇAR"
    new_game_dialog.cancel_button_text = "CANCELAR"
    new_game_dialog.confirmed.connect(_start_new_game)
    add_child(new_game_dialog)

    _update_brightness_label()

func _apply_safe_area(target: Control) -> void:
    var viewport_size := get_viewport_rect().size
    var window_size := DisplayServer.window_get_size()
    var safe_rect := DisplayServer.get_display_safe_area()

    var left_margin := 24.0
    var top_margin := 18.0
    var right_margin := 24.0
    var bottom_margin := 18.0

    if window_size.x > 0 and window_size.y > 0 and safe_rect.size.x > 0 and safe_rect.size.y > 0:
        var scale_x := viewport_size.x / float(window_size.x)
        var scale_y := viewport_size.y / float(window_size.y)
        left_margin += float(safe_rect.position.x) * scale_x
        top_margin += float(safe_rect.position.y) * scale_y
        right_margin += float(window_size.x - safe_rect.end.x) * scale_x
        bottom_margin += float(window_size.y - safe_rect.end.y) * scale_y

    target.offset_left = left_margin
    target.offset_top = top_margin
    target.offset_right = -right_margin
    target.offset_bottom = -bottom_margin

func _make_button(button_text: String, height: float, font_size: int) -> Button:
    var button := Button.new()
    button.text = button_text
    button.custom_minimum_size = Vector2(320.0, height)
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.add_theme_font_size_override("font_size", font_size)
    button.add_theme_stylebox_override("normal", _button_style(Color(0.12, 0.25, 0.20, 0.98), Color(0.62, 0.78, 0.53, 0.95)))
    button.add_theme_stylebox_override("hover", _button_style(Color(0.17, 0.34, 0.25, 1.0), Color(0.80, 0.91, 0.64, 1.0)))
    button.add_theme_stylebox_override("pressed", _button_style(Color(0.07, 0.16, 0.13, 1.0), Color(0.80, 0.91, 0.64, 1.0)))
    button.add_theme_color_override("font_color", Color(0.97, 0.95, 0.84))
    button.add_theme_color_override("font_hover_color", Color.WHITE)
    button.focus_mode = Control.FOCUS_NONE
    return button

func _button_style(background_color: Color, border_color: Color) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = background_color
    style.border_color = border_color
    style.set_border_width_all(2)
    style.set_corner_radius_all(10)
    style.content_margin_left = 14.0
    style.content_margin_right = 14.0
    style.content_margin_top = 8.0
    style.content_margin_bottom = 8.0
    return style

func _panel_style() -> StyleBoxFlat:
    var style := _button_style(Color(0.025, 0.055, 0.075, 0.98), Color(0.70, 0.57, 0.30, 0.95))
    style.content_margin_left = 24.0
    style.content_margin_right = 24.0
    style.content_margin_top = 22.0
    style.content_margin_bottom = 22.0
    return style

func _load_settings() -> void:
    var config := ConfigFile.new()
    if config.load(SETTINGS_PATH) == OK:
        brightness_level = clampf(float(config.get_value("display", "brightness", 1.0)), BRIGHTNESS_MIN, BRIGHTNESS_MAX)
        debug_enabled = bool(config.get_value("display", "debug_enabled", false))
        visual_quality = clampi(int(config.get_value("display", "visual_quality", 1)), 0, 2)
    else:
        brightness_level = 1.0
        debug_enabled = false
        visual_quality = 1

func _save_settings() -> bool:
    var config := ConfigFile.new()
    if FileAccess.file_exists(SETTINGS_PATH):
        var load_error := config.load(SETTINGS_PATH)
        if load_error != OK:
            push_error("Não foi possível ler as configurações existentes.")
            return false
    config.set_value("display", "brightness", brightness_level)
    config.set_value("display", "debug_enabled", debug_enabled)
    config.set_value("display", "visual_quality", visual_quality)
    var error := config.save(SETTINGS_PATH)
    if error != OK:
        push_error("Não foi possível salvar as configurações (erro %d)." % error)
        return false
    return true

func _change_brightness(amount: float) -> void:
    brightness_level = clampf(snappedf(brightness_level + amount, BRIGHTNESS_STEP), BRIGHTNESS_MIN, BRIGHTNESS_MAX)
    _save_settings()
    _update_brightness_label()

func _update_brightness_label() -> void:
    if is_instance_valid(brightness_value_label):
        brightness_value_label.text = "%.2f" % brightness_level
    if is_instance_valid(quality_option):
        quality_option.select(clampi(visual_quality, 0, 2))

func _on_debug_toggled(enabled: bool) -> void:
    debug_enabled = enabled
    _save_settings()

func _on_quality_selected(index: int) -> void:
    visual_quality = clampi(index, 0, 2)
    _save_settings()

func _open_settings() -> void:
    menu_page.visible = false
    settings_page.visible = true
    _update_brightness_label()

func _close_settings() -> void:
    settings_page.visible = false
    menu_page.visible = true

func _has_valid_save() -> bool:
    if not FileAccess.file_exists(SAVE_PATH):
        return false
    var save := ConfigFile.new()
    if save.load(SAVE_PATH) != OK or not save.has_section("player"):
        return false
    if not save.has_section_key("player", "position") or not save.has_section_key("player", "level"):
        return false
    var saved_position: Variant = save.get_value("player", "position")
    var saved_level: int = int(save.get_value("player", "level", 0))
    return saved_position is Vector3 and saved_level >= 1

func _confirm_new_game() -> void:
    new_game_dialog.popup_centered(Vector2i(560, 240))

func _start_new_game() -> void:
    if FileAccess.file_exists(SAVE_PATH):
        var absolute_path := ProjectSettings.globalize_path(SAVE_PATH)
        var remove_error := DirAccess.remove_absolute(absolute_path)
        if remove_error != OK and FileAccess.file_exists(SAVE_PATH):
            push_error("Não foi possível apagar o salvamento anterior (erro %d)." % remove_error)
            return
    _open_game(false)

func _continue_game() -> void:
    if not _has_valid_save():
        continue_button.visible = false
        return
    _open_game(true)

func _open_game(load_saved_game: bool) -> void:
    var tree := get_tree()
    var error := tree.change_scene_to_file("res://scenes/main.tscn")
    if error != OK:
        push_error("Não foi possível abrir o jogo (erro %d)." % error)
        return

    if load_saved_game:
        await tree.scene_changed
        await tree.process_frame
        var player := tree.get_first_node_in_group("player")
        if is_instance_valid(player) and player.has_method("load_game"):
            player.call("load_game")
        else:
            push_error("A cena abriu, mas o jogador não foi encontrado para carregar o salvamento.")
