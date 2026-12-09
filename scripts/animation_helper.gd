extends RefCounted
class_name EldoriaAnimationHelper

# Cada instancia recebe cópias locais das animações importadas. Assim, alterar
# loop_mode em um personagem não muda o comportamento de outro que usa o mesmo GLB.
static func make_animation_resources_local(player: AnimationPlayer) -> void:
    if not is_instance_valid(player):
        return
    for library_name in player.get_animation_library_list():
        var source_library := player.get_animation_library(library_name)
        if source_library == null:
            continue
        var local_library := AnimationLibrary.new()
        for animation_name in source_library.get_animation_list():
            var source_animation := source_library.get_animation(animation_name)
            if source_animation == null:
                continue
            var local_animation := source_animation.duplicate(true) as Animation
            var add_error := local_library.add_animation(animation_name, local_animation)
            if add_error != OK:
                push_warning("Não foi possível duplicar a animação %s." % String(animation_name))
        player.remove_animation_library(library_name)
        var library_error := player.add_animation_library(library_name, local_library)
        if library_error != OK:
            push_warning("Não foi possível criar uma biblioteca local de animações.")

static func find_clip(player: AnimationPlayer, hints: Array) -> StringName:
    if not is_instance_valid(player):
        return StringName()
    for hint_value in hints:
        var hint := String(hint_value).to_lower()
        for clip in player.get_animation_list():
            if String(clip).to_lower().contains(hint):
                return StringName(clip)
    return StringName()

static func play_clip(
    player: AnimationPlayer,
    clip: StringName,
    looped: bool = true,
    blend_time: float = 0.16,
    playback_speed: float = 1.0
) -> bool:
    if not is_instance_valid(player) or clip == StringName():
        return false
    var animation := player.get_animation(clip)
    if animation != null:
        animation.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
    player.speed_scale = clampf(playback_speed, 0.5, 1.5)
    if player.current_animation != clip or not player.is_playing():
        player.play(clip, blend_time)
    return true

static func current_duration(player: AnimationPlayer) -> float:
    if not is_instance_valid(player):
        return 0.0
    return player.current_animation_length / maxf(absf(player.speed_scale), 0.01)
