extends CharacterBody3D
class_name EldoriaPlayer

const AnimationHelper = preload("res://scripts/animation_helper.gd")

signal health_changed(current: int, maximum: int)
signal experience_changed(current: int, needed: int, level: int)
signal mana_changed(current: int, maximum: int)
signal spell_message(message: String)
signal inventory_changed(items: Dictionary)

@export var move_speed: float = 5.5
@export var max_health: int = 120
@export var attack_damage: int = 25
@export var attack_range: float = 2.8
@export var max_mana: int = 100

var mana: float = 100.0
var fireball_cooldown: float = 0.0
var blast_cooldown: float = 0.0
var blink_cooldown: float = 0.0
var mana_regen_timer: float = 0.0
var dodge_timer: float = 0.0
var dodge_cooldown: float = 0.0
var dodge_direction: Vector3 = Vector3.ZERO
var inventory: Dictionary = {"Madeira": 0, "Pedra": 0, "Erva": 0, "Minério de Ferro": 0, "Essência de Slime": 0, "Poção de Vida": 2, "Poção de Mana": 1}
var equipment: Dictionary = {"Arma": "Espada de Ferro", "Armadura": "Roupa de Viajante", "Escudo": "Nenhum", "Anel": "Nenhum"}
var gear_inventory: Array = []
var gear_equipment: Dictionary = {"Arma": {}, "Armadura": {}, "Anel": {}, "Amuleto": {}}
var gear_attack_bonus: int = 0
var gear_health_bonus: int = 0
var gear_defense_bonus: float = 0.0
var damage_reduction: float = 0.0

var health: int = 112
var experience: int = 50
var gold: int = 100
var level: int = 3
var attack_cooldown: float = 0.0
var invulnerability: float = 0.0
var anim_time: float = 0.0
var attacking: bool = false
var combo_step: int = 0
var move_input: Vector2 = Vector2.ZERO
var camera_yaw: float = 0.0
var body_visual: Node3D
var sword_pivot: Node3D
var hit_flash: StandardMaterial3D
var left_arm: Node3D
var right_arm: Node3D
var left_leg: Node3D
var right_leg: Node3D
var locomotion_blend: float = 0.0
var hero_model: Node3D
var hero_animation_player: AnimationPlayer
var hero_animation_clips: Dictionary = {}
var using_imported_hero: bool = false
var hero_action_timer: float = 0.0
var hero_airborne: bool = false
var is_defeated: bool = false
var defeat_panel: PanelContainer

func _ready() -> void:
    floor_snap_length = 0.85
    floor_max_angle = deg_to_rad(55.0)
    health = max_health - 8
    add_to_group("player")
    visible = true
    _build_character()
    _create_defeat_screen()
    health_changed.emit(health, max_health)
    experience_changed.emit(experience, level * 100, level)
    mana_changed.emit(int(mana), max_mana)
    inventory_changed.emit(inventory.duplicate())

func _physics_process(delta: float) -> void:
    if is_defeated:
        return
    attack_cooldown = maxf(0.0, attack_cooldown - delta)
    invulnerability = maxf(0.0, invulnerability - delta)
    dodge_cooldown = maxf(0.0, dodge_cooldown - delta)
    dodge_timer = maxf(0.0, dodge_timer - delta)
    anim_time += delta
    hero_action_timer = maxf(0.0, hero_action_timer - delta)
    fireball_cooldown = maxf(0.0, fireball_cooldown - delta)
    blast_cooldown = maxf(0.0, blast_cooldown - delta)
    blink_cooldown = maxf(0.0, blink_cooldown - delta)
    mana_regen_timer += delta
    if mana_regen_timer >= 0.5 and mana < max_mana:
        mana_regen_timer = 0.0
        mana = minf(float(max_mana), mana + 2.0)
        mana_changed.emit(int(mana), max_mana)

    var keyboard := Vector2(Input.get_action_strength("move_right") - Input.get_action_strength("move_left"), Input.get_action_strength("move_down") - Input.get_action_strength("move_up"))
    var input_vector := move_input
    if keyboard.length() > 0.1:
        input_vector = keyboard
    if input_vector.length() < 0.12:
        input_vector = Vector2.ZERO
    input_vector = input_vector.limit_length(1.0)

    # Movimento relativo a camera, com velocidade diagonal normalizada.
    var direction := Vector3(input_vector.x, 0.0, input_vector.y).rotated(Vector3.UP, camera_yaw)
    if direction.length_squared() > 0.0001:
        direction = direction.normalized()
    var target_speed := move_speed * minf(input_vector.length(), 1.0)
    var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
    var target_velocity := direction * target_speed
    var acceleration := 22.0 if is_on_floor() else 9.0
    var braking := 28.0 if is_on_floor() else 5.0
    var rate := acceleration if target_speed > 0.05 else braking
    horizontal_velocity = horizontal_velocity.move_toward(target_velocity, rate * delta)
    if dodge_timer > 0.0:
        horizontal_velocity = dodge_direction * 14.0
    velocity.x = horizontal_velocity.x
    velocity.z = horizontal_velocity.z

    var horizontal_speed := horizontal_velocity.length()
    var moving := target_speed > 0.08
    if moving and not attacking:
        var facing_angle := atan2(-direction.x, -direction.z)
        rotation.y = lerp_angle(rotation.y, facing_angle, minf(1.0, delta * 11.0))

    var target_blend := clampf(horizontal_speed / move_speed, 0.0, 1.0)
    locomotion_blend = move_toward(locomotion_blend, target_blend, delta * 5.5)
    _animate_locomotion(delta, horizontal_speed)
    if is_instance_valid(hero_animation_player) and not attacking and hero_action_timer <= 0.0:
        if not is_on_floor():
            if not hero_airborne:
                _play_hero_animation("jump", false)
            hero_airborne = true
        else:
            hero_airborne = false
            var walk_speed := clampf(horizontal_speed / maxf(move_speed, 0.01), 0.75, 1.25)
            _play_hero_animation("walk" if moving else "idle", true, walk_speed if moving else 1.0)

    if not is_on_floor():
        velocity.y -= 24.0 * delta
    else:
        velocity.y = 0.0
    move_and_slide()

func _animate_locomotion(delta: float, speed: float) -> void:
    # O GLB já anima braços, pernas e tronco; não mova o rig inteiro por cima dele.
    if using_imported_hero:
        return
    if not is_instance_valid(left_arm) or not is_instance_valid(right_arm) or not is_instance_valid(left_leg) or not is_instance_valid(right_leg):
        if is_instance_valid(body_visual):
            body_visual.position.y = absf(sin(anim_time * 3.0)) * 0.025 * locomotion_blend
        return
    var moving := locomotion_blend > 0.03
    var stride_speed := lerpf(2.0, 10.5, locomotion_blend)
    var swing := sin(anim_time * stride_speed) * locomotion_blend
    body_visual.position.y = absf(sin(anim_time * stride_speed)) * 0.045 * locomotion_blend
    body_visual.rotation.z = lerpf(body_visual.rotation.z, -swing * 0.045, delta * 10.0)
    left_arm.rotation.x = swing * 0.72
    right_arm.rotation.x = -swing * 0.72
    left_leg.rotation.x = -swing * 0.82
    right_leg.rotation.x = swing * 0.82
    if not moving:
        left_arm.rotation.x = lerpf(left_arm.rotation.x, 0.0, delta * 8.0)
        right_arm.rotation.x = lerpf(right_arm.rotation.x, 0.0, delta * 8.0)
        left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.0, delta * 8.0)
        right_leg.rotation.x = lerpf(right_leg.rotation.x, 0.0, delta * 8.0)

func attack() -> void:
    if is_defeated or attack_cooldown > 0.0 or attacking:
        return
    attack_cooldown = 0.58
    attacking = true
    combo_step = (combo_step % 3) + 1

    var attack_duration := 0.38
    if is_instance_valid(hero_animation_player) and _play_hero_animation("attack", false):
        attack_duration = maxf(attack_duration, AnimationHelper.current_duration(hero_animation_player))
    hero_action_timer = attack_duration
    if is_instance_valid(sword_pivot):
        var swing := create_tween()
        swing.tween_property(sword_pivot, "rotation", Vector3(0.0, 0.0, 0.95), 0.10)
        swing.tween_property(sword_pivot, "rotation", Vector3(0.0, 0.0, -1.45), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

    # Pequena preparacao antes do impacto: o jogador sente o tempo do golpe.
    var strike := create_tween()
    strike.tween_interval(0.16)
    strike.tween_callback(_resolve_attack_hit)
    strike.tween_interval(maxf(0.0, attack_duration - 0.16))
    strike.tween_callback(_finish_attack_animation)

func _resolve_attack_hit() -> void:
    var forward := -global_transform.basis.z
    forward.y = 0.0
    forward = forward.normalized()
    _spawn_visual_effect("slash", global_position + Vector3.UP * 1.0 + forward * 0.72, forward)
    var best_target: Node3D = null
    var best_distance := 3.35
    for enemy in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(enemy) or not enemy.has_method("take_damage") or enemy.get("defeated"):
            continue
        var offset: Vector3 = enemy.global_position - global_position
        var horizontal_offset := Vector3(offset.x, 0.0, offset.z)
        var distance := horizontal_offset.length()
        if distance <= 0.01 or distance > 3.35 or absf(offset.y) > 2.0:
            continue
        # Cone frontal mais preciso: evita acertar inimigos atras do personagem.
        if forward.dot(horizontal_offset.normalized()) < 0.30:
            continue
        if distance < best_distance:
            best_distance = distance
            best_target = enemy

    if is_instance_valid(best_target):
        var combo_bonus: int = 0
        if combo_step == 2:
            combo_bonus = 5
        elif combo_step == 3:
            combo_bonus = 11
        best_target.take_damage(attack_damage + combo_bonus, global_position)
        _spawn_visual_effect("hit", best_target.global_position + Vector3.UP * 0.75, forward)
        var weapon: Dictionary = gear_equipment.get("Arma", {})
        if str(weapon.get("special", "")) == "vampiric" and health < max_health:
            health = mini(max_health, health + 3)
            health_changed.emit(health, max_health)



func receive_loot(drop: Dictionary) -> String:
    var drop_type := str(drop.get("type", ""))
    if drop_type == "gear":
        var item: Dictionary = drop.get("item", {}).duplicate(true)
        if item.is_empty():
            return "Loot inválido"
        gear_inventory.append(item)
        inventory_changed.emit(inventory.duplicate())
        var rarity := str(item.get("rarity", "Comum"))
        spell_message.emit("Equipamento encontrado: " + str(item.get("name", "Item")) + " • " + rarity)
        save_game()
        return str(item.get("name", "Equipamento"))
    var item_name := str(drop.get("name", "Fragmento Ancestral"))
    var amount := maxi(1, int(drop.get("amount", 1)))
    add_item(item_name, amount)
    spell_message.emit("Encontrado: %s × %d" % [item_name, amount])
    return item_name

func equip_gear(uid: String) -> bool:
    for item in gear_inventory:
        if str(item.get("uid", "")) != uid:
            continue
        var slot := str(item.get("slot", ""))
        if not gear_equipment.has(slot):
            spell_message.emit("Espaço de equipamento inválido")
            return false
        gear_equipment[slot] = item.duplicate(true)
        _recalculate_gear_stats()
        inventory_changed.emit(inventory.duplicate())
        spell_message.emit("Equipado: " + str(item.get("name", "Item")))
        save_game()
        return true
    return false

func _recalculate_gear_stats() -> void:
    var next_damage := 0
    var next_health := 0
    var next_defense := 0.0
    for slot in gear_equipment.keys():
        var item: Dictionary = gear_equipment[slot]
        next_damage += int(item.get("damage", 0))
        next_health += int(item.get("health", 0))
        next_defense += float(item.get("defense", 0.0))
    attack_damage += next_damage - gear_attack_bonus
    max_health += next_health - gear_health_bonus
    damage_reduction = clampf(damage_reduction - gear_defense_bonus + next_defense, 0.0, 0.6)
    gear_attack_bonus = next_damage
    gear_health_bonus = next_health
    gear_defense_bonus = next_defense
    health = mini(health, max_health)
    health_changed.emit(health, max_health)

func add_item(item_name: String, amount: int = 1) -> void:
    if amount <= 0:
        return
    inventory[item_name] = int(inventory.get(item_name, 0)) + amount
    inventory_changed.emit(inventory.duplicate())
    # Também cobre itens comprados: o saldo já foi atualizado antes desta chamada.
    save_game()

func remove_item(item_name: String, amount: int = 1) -> bool:
    var available := int(inventory.get(item_name, 0))
    if amount <= 0 or available < amount:
        return false
    inventory[item_name] = available - amount
    inventory_changed.emit(inventory.duplicate())
    return true

func use_item(item_name: String) -> bool:
    if int(inventory.get(item_name, 0)) <= 0:
        return false
    match item_name:
        "Poção de Vida":
            if health >= max_health:
                return false
            remove_item(item_name)
            health = mini(max_health, health + 55)
            health_changed.emit(health, max_health)
            spell_message.emit("Poção de vida usada")
            save_game()
            return true
        "Poção de Mana":
            if mana >= float(max_mana):
                return false
            remove_item(item_name)
            mana = minf(float(max_mana), mana + 55.0)
            mana_changed.emit(int(mana), max_mana)
            spell_message.emit("Poção de mana usada")
            save_game()
            return true
    return false

func craft_item(recipe_id: String) -> bool:
    var requirements: Dictionary = {}
    var result_name := ""
    var result_amount := 1
    match recipe_id:
        "health_potion":
            requirements = {"Erva": 2, "Essência de Slime": 1}
            result_name = "Poção de Vida"
        "mana_potion":
            requirements = {"Erva": 2, "Pedra": 2}
            result_name = "Poção de Mana"
        "iron_sword":
            requirements = {"Madeira": 4, "Minério de Ferro": 5}
            result_name = "Espada Reforçada"
        "iron_armor":
            requirements = {"Madeira": 3, "Minério de Ferro": 8}
            result_name = "Armadura de Ferro"
        _:
            return false
    for item_name in requirements:
        if int(inventory.get(item_name, 0)) < int(requirements[item_name]):
            spell_message.emit("Materiais insuficientes")
            return false
    for item_name in requirements:
        remove_item(item_name, int(requirements[item_name]))
    add_item(result_name, result_amount)
    spell_message.emit("Criado: " + result_name)
    save_game()
    return true


func equip_item(item_name: String) -> bool:
    if int(inventory.get(item_name, 0)) <= 0:
        return false
    if item_name == "Espada Reforçada":
        if equipment["Arma"] == item_name:
            return false
        remove_item(item_name)
        equipment["Arma"] = item_name
        attack_damage += 8
    elif item_name == "Armadura de Ferro":
        if equipment["Armadura"] == item_name:
            return false
        remove_item(item_name)
        equipment["Armadura"] = item_name
        max_health += 20
        health = mini(max_health, health + 20)
        damage_reduction = minf(0.35, damage_reduction + 0.15)
        health_changed.emit(health, max_health)
    else:
        return false
    inventory_changed.emit(inventory.duplicate())
    spell_message.emit("Equipado: " + item_name)
    save_game()
    return true

func write_player_save_data(save: ConfigFile) -> void:
    save.set_value("player", "position", global_position)
    save.set_value("player", "health", health)
    save.set_value("player", "max_health", max_health)
    save.set_value("player", "mana", mana)
    save.set_value("player", "experience", experience)
    save.set_value("player", "gold", gold)
    save.set_value("player", "level", level)
    save.set_value("player", "attack_damage", attack_damage)
    save.set_value("player", "damage_reduction", damage_reduction)
    save.set_value("player", "inventory", inventory)
    save.set_value("player", "equipment", equipment)
    save.set_value("player", "gear_inventory", gear_inventory)
    save.set_value("player", "gear_equipment", gear_equipment)
    save.set_value("player", "gear_attack_bonus", gear_attack_bonus)
    save.set_value("player", "gear_health_bonus", gear_health_bonus)
    save.set_value("player", "gear_defense_bonus", gear_defense_bonus)

func save_game(show_feedback: bool = true) -> bool:
    var save := ConfigFile.new()
    # Preserva a seção da campanha gravada pelo CampaignManager.
    if FileAccess.file_exists("user://eldoria_save.cfg"):
        var load_error := save.load("user://eldoria_save.cfg")
        if load_error != OK:
            if show_feedback:
                spell_message.emit("Falha ao salvar")
            push_error("Não foi possível ler o salvamento existente (erro %d)." % load_error)
            return false
    write_player_save_data(save)
    var error := save.save("user://eldoria_save.cfg")
    if error != OK:
        if show_feedback:
            spell_message.emit("Falha ao salvar")
        push_error("Falha ao gravar o salvamento (erro %d)." % error)
        return false
    if show_feedback:
        spell_message.emit("Jogo salvo")
    return true

func load_game() -> bool:
    var save := ConfigFile.new()
    var error := save.load("user://eldoria_save.cfg")
    if error != OK or not save.has_section("player"):
        spell_message.emit("Falha ao carregar progresso")
        push_error("Não foi possível ler os dados do jogador (erro %d)." % error)
        return false

    # Valida os campos estruturais antes de alterar o estado atual do personagem.
    var saved_position: Variant = save.get_value("player", "position", null)
    var saved_inventory: Variant = save.get_value("player", "inventory", inventory)
    var saved_equipment: Variant = save.get_value("player", "equipment", equipment)
    var saved_gear_inventory: Variant = save.get_value("player", "gear_inventory", gear_inventory)
    var saved_gear_equipment: Variant = save.get_value("player", "gear_equipment", gear_equipment)
    if not (saved_position is Vector3):
        spell_message.emit("Falha ao carregar progresso")
        push_error("O salvamento não contém uma posição válida do jogador.")
        return false
    if not (saved_inventory is Dictionary) or not (saved_equipment is Dictionary):
        spell_message.emit("Falha ao carregar progresso")
        push_error("O inventário ou equipamento do salvamento está inválido.")
        return false
    if not (saved_gear_inventory is Array) or not (saved_gear_equipment is Dictionary):
        spell_message.emit("Falha ao carregar progresso")
        push_error("O equipamento avançado do salvamento está inválido.")
        return false

    global_position = saved_position
    max_health = maxi(1, int(save.get_value("player", "max_health", max_health)))
    health = clampi(int(save.get_value("player", "health", health)), 1, max_health)
    mana = clampf(float(save.get_value("player", "mana", mana)), 0.0, float(max_mana))
    experience = maxi(0, int(save.get_value("player", "experience", experience)))
    gold = maxi(0, int(save.get_value("player", "gold", gold)))
    level = maxi(1, int(save.get_value("player", "level", level)))
    attack_damage = int(save.get_value("player", "attack_damage", attack_damage))
    damage_reduction = clampf(float(save.get_value("player", "damage_reduction", damage_reduction)), 0.0, 0.6)
    inventory = saved_inventory
    equipment = saved_equipment
    gear_inventory = saved_gear_inventory
    gear_equipment = saved_gear_equipment
    gear_attack_bonus = int(save.get_value("player", "gear_attack_bonus", gear_attack_bonus))
    gear_health_bonus = int(save.get_value("player", "gear_health_bonus", gear_health_bonus))
    gear_defense_bonus = float(save.get_value("player", "gear_defense_bonus", gear_defense_bonus))

    health_changed.emit(health, max_health)
    mana_changed.emit(int(mana), max_mana)
    experience_changed.emit(experience, level * 100, level)
    inventory_changed.emit(inventory.duplicate())

    # O carregamento ocorre depois de _ready e restaura também o estado da campanha.
    var campaign_manager := get_parent().get_node_or_null("CampaignManager") if is_instance_valid(get_parent()) else null
    if is_instance_valid(campaign_manager) and campaign_manager.has_method("load_campaign_progress"):
        campaign_manager.call("load_campaign_progress")

    spell_message.emit("Progresso carregado")
    return true

func _unhandled_input(event: InputEvent) -> void:
    if is_defeated or not (event is InputEventKey) or not event.pressed or event.echo:
        return
    match event.keycode:
        KEY_SHIFT:
            dodge()
        KEY_Q:
            cast_fireball()
        KEY_E:
            cast_arcane_blast()
        KEY_R:
            cast_blink()


func dodge() -> void:
    if dodge_cooldown > 0.0 or dodge_timer > 0.0:
        return
    var direction := Vector3(move_input.x, 0.0, move_input.y).rotated(Vector3.UP, camera_yaw)
    if direction.length_squared() < 0.01:
        direction = -global_transform.basis.z
        direction.y = 0.0
    dodge_direction = direction.normalized()
    dodge_timer = 0.24
    dodge_cooldown = 1.15
    invulnerability = maxf(invulnerability, 0.38)

func _spend_mana(cost: int) -> bool:
    if mana < float(cost):
        spell_message.emit("Mana insuficiente")
        return false
    mana -= float(cost)
    mana_changed.emit(int(mana), max_mana)
    return true

func cast_fireball() -> void:
    if fireball_cooldown > 0.0 or not _spend_mana(18):
        return
    fireball_cooldown = 2.2
    var projectile_script = preload("res://scripts/magic_projectile.gd")
    var projectile = Node3D.new()
    projectile.set_script(projectile_script)
    var forward := -global_transform.basis.z
    forward.y = 0.0
    forward = forward.normalized()
    get_tree().current_scene.add_child(projectile)
    projectile.global_position = global_position + Vector3(0.0, 1.0, 0.0) + forward * 1.0
    projectile.call("configure", forward, 34 + level * 2)
    spell_message.emit("Bola de fogo lançada!")

func cast_arcane_blast() -> void:
    if blast_cooldown > 0.0 or not _spend_mana(35):
        return
    blast_cooldown = 7.0
    _spawn_visual_effect("explosion", global_position + Vector3(0.0, 0.04, 0.0), Vector3.UP)
    var hit_count := 0
    for enemy in get_tree().get_nodes_in_group("enemies"):
        if not is_instance_valid(enemy) or enemy.get("defeated") or not enemy.has_method("take_damage"):
            continue
        var distance := global_position.distance_to(enemy.global_position)
        if distance <= 5.2:
            enemy.take_damage(42 + level * 3, global_position)
            hit_count += 1
    spell_message.emit("Explosão arcana: %d alvo(s)" % hit_count)

func cast_blink() -> void:
    if blink_cooldown > 0.0 or not _spend_mana(25):
        return
    blink_cooldown = 5.0
    var forward := -global_transform.basis.z
    forward.y = 0.0
    forward = forward.normalized()
    var origin := global_position
    var destination := global_position + forward * 5.0
    var space := get_world_3d().direct_space_state
    var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.8, destination + Vector3.UP * 0.8)
    query.exclude = [get_rid()]
    var hit := space.intersect_ray(query)
    if not hit.is_empty():
        destination = global_position + forward * maxf(0.0, float(global_position.distance_to(hit.position)) - 1.0)
    _spawn_visual_effect("teleport", origin + Vector3(0.0, 0.08, 0.0), Vector3.UP)
    global_position = destination
    _spawn_visual_effect("teleport", destination + Vector3(0.0, 0.08, 0.0), Vector3.UP)
    if is_instance_valid(body_visual):
        var teleport_tween := create_tween()
        teleport_tween.tween_property(body_visual, "scale", Vector3.ONE * 0.06, 0.07)
        teleport_tween.tween_property(body_visual, "scale", Vector3.ONE, 0.12)
    invulnerability = maxf(invulnerability, 0.65)
    spell_message.emit("Teleporte!")

func _spawn_visual_effect(kind: String, position: Vector3, direction: Vector3 = Vector3.FORWARD) -> void:
    var effects := get_tree().get_first_node_in_group("visual_effects")
    if is_instance_valid(effects) and effects.has_method("spawn_effect"):
        effects.call("spawn_effect", kind, position, direction)


func _finish_attack_animation() -> void:
    if is_instance_valid(sword_pivot):
        var reset := create_tween()
        reset.tween_property(sword_pivot, "rotation", Vector3.ZERO, 0.12)
    attacking = false

func take_damage(amount: int) -> void:
    if is_defeated or invulnerability > 0.0:
        return
    var final_damage := maxi(1, roundi(float(amount) * (1.0 - damage_reduction)))
    health = maxi(0, health - final_damage)
    invulnerability = 0.8
    health_changed.emit(health, max_health)
    if is_instance_valid(hero_animation_player) and _play_hero_animation("hit", false):
        hero_action_timer = maxf(hero_action_timer, maxf(0.25, AnimationHelper.current_duration(hero_animation_player)))
    var flash := create_tween()
    flash.tween_property(hit_flash, "albedo_color", Color(1.0, 0.18, 0.12), 0.07)
    flash.tween_property(hit_flash, "albedo_color", Color(0.22, 0.34, 0.48), 0.22)
    if health <= 0:
        health = 0
        is_defeated = true
        velocity = Vector3.ZERO
        attacking = false
        dodge_timer = 0.0
        _show_defeat_screen()

func _create_defeat_screen() -> void:
    var layer := CanvasLayer.new()
    layer.name = "DefeatScreenLayer"
    layer.layer = 20
    layer.process_mode = Node.PROCESS_MODE_ALWAYS
    add_child(layer)

    defeat_panel = PanelContainer.new()
    defeat_panel.name = "DefeatPanel"
    defeat_panel.anchor_left = 0.5
    defeat_panel.anchor_right = 0.5
    defeat_panel.anchor_top = 0.5
    defeat_panel.anchor_bottom = 0.5
    defeat_panel.offset_left = -225.0
    defeat_panel.offset_right = 225.0
    defeat_panel.offset_top = -180.0
    defeat_panel.offset_bottom = 180.0
    defeat_panel.visible = false
    defeat_panel.process_mode = Node.PROCESS_MODE_ALWAYS

    var panel_style := StyleBoxFlat.new()
    panel_style.bg_color = Color(0.025, 0.045, 0.065, 0.98)
    panel_style.border_color = Color(0.72, 0.24, 0.18, 0.95)
    panel_style.set_border_width_all(2)
    panel_style.set_corner_radius_all(18)
    panel_style.content_margin_left = 24.0
    panel_style.content_margin_right = 24.0
    panel_style.content_margin_top = 22.0
    panel_style.content_margin_bottom = 22.0
    defeat_panel.add_theme_stylebox_override("panel", panel_style)
    layer.add_child(defeat_panel)

    var content := VBoxContainer.new()
    content.add_theme_constant_override("separation", 12)
    defeat_panel.add_child(content)

    var title := Label.new()
    title.text = "VOCÊ FOI DERROTADO"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 25)
    title.add_theme_color_override("font_color", Color(1.0, 0.48, 0.36))
    content.add_child(title)

    var description := Label.new()
    description.text = "Sua jornada chegou ao fim. O que deseja fazer agora?"
    description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    description.custom_minimum_size = Vector2(340.0, 58.0)
    description.add_theme_font_size_override("font_size", 16)
    description.add_theme_color_override("font_color", Color(0.88, 0.90, 0.88))
    content.add_child(description)

    var restart_button := Button.new()
    restart_button.text = "REINICIAR"
    restart_button.custom_minimum_size = Vector2(0.0, 58.0)
    restart_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    restart_button.add_theme_font_size_override("font_size", 19)
    restart_button.pressed.connect(_restart_after_defeat)
    content.add_child(restart_button)

    var menu_button := Button.new()
    menu_button.text = "VOLTAR AO MENU"
    menu_button.custom_minimum_size = Vector2(0.0, 58.0)
    menu_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    menu_button.add_theme_font_size_override("font_size", 19)
    menu_button.pressed.connect(_return_to_menu_after_defeat)
    content.add_child(menu_button)

func _show_defeat_screen() -> void:
    if is_instance_valid(defeat_panel):
        defeat_panel.visible = true
        get_tree().paused = true

func _restart_after_defeat() -> void:
    if not is_defeated:
        return
    _change_scene_from_defeat("res://scenes/main.tscn")

func _return_to_menu_after_defeat() -> void:
    if not is_defeated:
        return
    _change_scene_from_defeat("res://scenes/menu.tscn")

func _change_scene_from_defeat(scene_path: String) -> void:
    var tree := get_tree()
    # A tela de derrota usa PROCESS_MODE_ALWAYS; descongelar antes da troca
    # evita que a nova cena herde a partida pausada.
    tree.paused = false
    var error := tree.change_scene_to_file(scene_path)
    if error != OK:
        push_error("Não foi possível abrir a cena %s (erro %d)." % [scene_path, error])

func gain_experience(amount: int, auto_save_on_level_up: bool = true) -> void:
    var previous_level := level
    experience += amount
    var required := level * 100
    while experience >= required:
        experience -= required
        level += 1
        max_health += 10
        health = max_health
        required = level * 100
    experience_changed.emit(experience, required, level)
    health_changed.emit(health, max_health)
    if auto_save_on_level_up and level > previous_level:
        save_game()

func _make_limb(parent: Node3D, offset: Vector3, dimensions: Vector3, material: Material) -> Node3D:
    var pivot := Node3D.new()
    pivot.position = offset
    parent.add_child(pivot)
    var limb := MeshInstance3D.new()
    var mesh := CapsuleMesh.new()
    mesh.radius = dimensions.x
    mesh.height = dimensions.y
    limb.mesh = mesh
    limb.position.y = -dimensions.y * 0.42
    limb.material_override = material
    pivot.add_child(limb)
    return pivot

func _build_character() -> void:
    body_visual = Node3D.new()
    body_visual.name = "AnimatedBody"
    body_visual.visible = true
    body_visual.position = Vector3.ZERO
    body_visual.scale = Vector3.ONE
    add_child(body_visual)

    var imported_path := "res://assets/npcs/Knight.glb"
    if ResourceLoader.exists(imported_path):
        var imported_scene := load(imported_path) as PackedScene
        if imported_scene != null:
            hero_model = imported_scene.instantiate() as Node3D
            if hero_model != null:
                hero_model.name = "KnightVisual"
                hero_model.rotation.y = PI
                body_visual.add_child(hero_model)
                hero_animation_player = _find_hero_animation_player(hero_model)
                if is_instance_valid(hero_animation_player):
                    AnimationHelper.make_animation_resources_local(hero_animation_player)
                    hero_animation_player.animation_finished.connect(_on_hero_animation_finished)
                    _play_hero_animation("idle")
                var hero_bounds := _hero_model_bounds(hero_model, hero_model)
                var hero_width := maxf(hero_bounds.size.x, hero_bounds.size.z)
                if hero_bounds.size.y >= 0.25 and hero_bounds.size.y <= 8.0 and hero_width >= 0.15 and hero_width <= 8.0:
                    var height_scale := 1.72 / hero_bounds.size.y
                    var width_scale := 0.98 / hero_width
                    var safe_scale := clampf(minf(height_scale, width_scale), 0.005, 3.0)
                    hero_model.scale = Vector3.ONE * safe_scale
                    hero_model.position.y = -hero_bounds.position.y * safe_scale
                    using_imported_hero = true
                else:
                    # Modelo importado com medidas invalidas: mantem-no invisivel e usa o guerreiro procedural.
                    hero_model.scale = Vector3.ONE * 0.0001
                    hero_model.visible = false
                    hero_animation_player = null
                    using_imported_hero = false
                if hero_model.visible:
                    var imported_armor := StandardMaterial3D.new()
                    imported_armor.albedo_color = Color(0.22, 0.36, 0.52)
                    hit_flash = imported_armor
                    var imported_collision := CollisionShape3D.new()
                    var imported_capsule := CapsuleShape3D.new()
                    imported_capsule.radius = 0.34
                    imported_capsule.height = 1.72
                    imported_collision.shape = imported_capsule
                    imported_collision.position.y = 0.86
                    add_child(imported_collision)
                    return

    var armor := StandardMaterial3D.new()
    armor.albedo_color = Color(0.22, 0.36, 0.52)
    armor.roughness = 0.72
    hit_flash = armor

    var body := MeshInstance3D.new()
    var body_mesh := CapsuleMesh.new()
    body_mesh.radius = 0.36
    body_mesh.height = 1.25
    body.mesh = body_mesh
    body.position.y = 0.76
    body.material_override = armor
    body_visual.add_child(body)

    var chest := MeshInstance3D.new()
    var chest_mesh := BoxMesh.new()
    chest_mesh.size = Vector3(0.68, 0.42, 0.42)
    chest.mesh = chest_mesh
    chest.position = Vector3(0.0, 0.92, -0.02)
    var leather := StandardMaterial3D.new()
    leather.albedo_color = Color(0.12, 0.19, 0.25)
    chest.material_override = leather
    body_visual.add_child(chest)

    var skin := StandardMaterial3D.new()
    skin.albedo_color = Color(0.82, 0.65, 0.48)
    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.25
    head_mesh.height = 0.5
    head.mesh = head_mesh
    head.position.y = 1.58
    head.material_override = skin
    body_visual.add_child(head)

    var hair := MeshInstance3D.new()
    var hair_mesh := SphereMesh.new()
    hair_mesh.radius = 0.255
    hair_mesh.height = 0.22
    hair.mesh = hair_mesh
    hair.position = Vector3(0.0, 1.75, 0.015)
    var hair_mat := StandardMaterial3D.new()
    hair_mat.albedo_color = Color(0.24, 0.16, 0.09)
    hair.material_override = hair_mat
    body_visual.add_child(hair)

    left_arm = _make_limb(body_visual, Vector3(-0.43, 1.12, 0.0), Vector3(0.12, 0.66, 0.12), skin)
    right_arm = _make_limb(body_visual, Vector3(0.43, 1.12, 0.0), Vector3(0.12, 0.66, 0.12), skin)
    var trousers := StandardMaterial3D.new()
    trousers.albedo_color = Color(0.16, 0.20, 0.25)
    left_leg = _make_limb(body_visual, Vector3(-0.19, 0.48, 0.0), Vector3(0.15, 0.72, 0.15), trousers)
    right_leg = _make_limb(body_visual, Vector3(0.19, 0.48, 0.0), Vector3(0.15, 0.72, 0.15), trousers)

    sword_pivot = Node3D.new()
    sword_pivot.position = Vector3(0.48, 1.0, -0.08)
    body_visual.add_child(sword_pivot)
    var handle := MeshInstance3D.new()
    var handle_mesh := CylinderMesh.new()
    handle_mesh.top_radius = 0.045
    handle_mesh.bottom_radius = 0.045
    handle_mesh.height = 0.28
    handle.mesh = handle_mesh
    handle.position.y = -0.12
    var gold := StandardMaterial3D.new()
    gold.albedo_color = Color(0.72, 0.48, 0.16)
    handle.material_override = gold
    sword_pivot.add_child(handle)
    var sword_mesh := MeshInstance3D.new()
    var blade := BoxMesh.new()
    blade.size = Vector3(0.095, 0.88, 0.045)
    sword_mesh.mesh = blade
    sword_mesh.position.y = 0.42
    var steel := StandardMaterial3D.new()
    steel.albedo_color = Color(0.78, 0.85, 0.92)
    steel.metallic = 0.72
    steel.roughness = 0.22
    sword_mesh.material_override = steel
    sword_pivot.add_child(sword_mesh)

    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.34
    capsule.height = 1.72
    collision.shape = capsule
    collision.position.y = 0.86
    add_child(collision)

func _find_hero_animation_player(node: Node) -> AnimationPlayer:
    if node is AnimationPlayer:
        return node as AnimationPlayer
    for child in node.get_children():
        var found := _find_hero_animation_player(child)
        if found != null:
            return found
    return null

func _hero_model_bounds(node: Node, root: Node3D) -> AABB:
    var combined := AABB()
    var has_bounds := false
    if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
        var mesh_node := node as MeshInstance3D
        combined = mesh_node.mesh.get_aabb() * (root.global_transform.affine_inverse() * mesh_node.global_transform)
        has_bounds = true
    for child in node.get_children():
        if child is Node3D:
            var child_bounds := _hero_model_bounds(child, root)
            if child_bounds.size.length_squared() > 0.0001:
                combined = combined.merge(child_bounds) if has_bounds else child_bounds
                has_bounds = true
    return combined if has_bounds else AABB()

func _play_hero_animation(action: String, looped: bool = true, playback_speed: float = 1.0) -> bool:
    if not is_instance_valid(hero_animation_player):
        return false
    if (action == "idle" or action == "walk") and hero_animation_player.is_playing():
        var current := String(hero_animation_player.current_animation).to_lower()
        if current.contains("hit") or current.contains("attack"):
            return true
    if not hero_animation_clips.has(action):
        var hints: Array = []
        match action:
            "idle": hints = ["idle"]
            "walk": hints = ["walking_a", "walking_b", "walking_c", "walk"]
            "run": hints = ["running_a", "running_b", "run"]
            "attack": hints = ["1h_melee_attack_chop", "1h_melee_attack_slice", "1h_melee_attack_stab", "melee_attack", "sword_attack", "attack"]
            "hit": hints = ["hit_a", "hit_b", "hit", "hurt"]
            "death": hints = ["death_a", "death", "die"]
            "jump": hints = ["jump_full_short", "jump_start", "jump_idle", "jump"]
            "swim": hints = ["swim"]
        var chosen := AnimationHelper.find_clip(hero_animation_player, hints)
        if action == "attack" and String(chosen).to_lower().contains("idle"):
            chosen = StringName()
        hero_animation_clips[action] = chosen
    return AnimationHelper.play_clip(
        hero_animation_player,
        StringName(hero_animation_clips.get(action, "")),
        looped,
        0.16,
        playback_speed
    )

func _on_hero_animation_finished(_animation_name: StringName) -> void:
    # O temporizador do ataque respeita a duração real do clipe; não o encerre
    # antecipadamente apenas porque o sinal chegou antes da janela de recuperação.
    pass
