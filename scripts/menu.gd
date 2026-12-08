extends Control

func _ready() -> void:
    _build_menu()

func _build_menu() -> void:
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

    var background := ColorRect.new()
    background.name = "Background"
    background.color = Color(0.025, 0.045, 0.075, 1.0)
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    background.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(background)

    var center := CenterContainer.new()
    center.name = "MenuCenter"
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    center.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(center)

    var content := VBoxContainer.new()
    content.name = "MenuContent"
    content.custom_minimum_size = Vector2(340.0, 270.0)
    content.add_theme_constant_override("separation", 22)
    content.alignment = BoxContainer.ALIGNMENT_CENTER
    center.add_child(content)

    var title := Label.new()
    title.name = "GameTitle"
    title.text = "CHRONICLES\nOF ELDORIA"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    title.custom_minimum_size = Vector2(340.0, 116.0)
    title.add_theme_font_size_override("font_size", 38)
    title.add_theme_color_override("font_color", Color(0.91, 0.82, 0.59))
    content.add_child(title)

    var subtitle := Label.new()
    subtitle.name = "Subtitle"
    subtitle.text = "UMA AVENTURA AGUARDA POR VOCÊ"
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    subtitle.add_theme_font_size_override("font_size", 14)
    subtitle.add_theme_color_override("font_color", Color(0.70, 0.79, 0.83))
    content.add_child(subtitle)

    var play_button := Button.new()
    play_button.name = "PlayButton"
    play_button.text = "JOGAR"
    play_button.custom_minimum_size = Vector2(320.0, 76.0)
    play_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    play_button.add_theme_font_size_override("font_size", 24)
    play_button.pressed.connect(_start_game)
    content.add_child(play_button)

func _start_game() -> void:
    var error := get_tree().change_scene_to_file("res://scenes/main.tscn")
    if error != OK:
        push_error("Não foi possível iniciar o jogo (erro %d)." % error)
