extends RefCounted
class_name EldoriaLootSystem

const WEAPONS := [
    {"base":"Espada do Andarilho","slot":"Arma","damage":5,"defense":0,"health":0},
    {"base":"Machado de Batalha","slot":"Arma","damage":9,"defense":0,"health":0},
    {"base":"Lâmina Arcana","slot":"Arma","damage":7,"defense":0,"health":4},
    {"base":"Adaga das Sombras","slot":"Arma","damage":6,"defense":0,"health":0}
]
const ARMORS := [
    {"base":"Cota de Couro","slot":"Armadura","damage":0,"defense":0.04,"health":8},
    {"base":"Peitoral de Ferro","slot":"Armadura","damage":0,"defense":0.09,"health":16},
    {"base":"Manto do Sábio","slot":"Armadura","damage":0,"defense":0.05,"health":10},
    {"base":"Armadura do Guardião","slot":"Armadura","damage":0,"defense":0.13,"health":22}
]
const ACCESSORIES := [
    {"base":"Anel da Vitalidade","slot":"Anel","damage":0,"defense":0.02,"health":18},
    {"base":"Anel do Foco","slot":"Anel","damage":3,"defense":0,"health":0},
    {"base":"Amuleto Ancestral","slot":"Amuleto","damage":2,"defense":0.03,"health":12}
]
const RARITIES := [
    {"name":"Comum","weight":52,"multiplier":1.0},
    {"name":"Incomum","weight":27,"multiplier":1.2},
    {"name":"Raro","weight":14,"multiplier":1.45},
    {"name":"Épico","weight":6,"multiplier":1.8},
    {"name":"Lendário","weight":1,"multiplier":2.35}
]
const ENCHANTMENTS := [
    {"name":"Flamejante","damage":3,"defense":0.0,"health":0,"special":"fire"},
    {"name":"Gélido","damage":2,"defense":0.02,"health":0,"special":"frost"},
    {"name":"Vampírico","damage":2,"defense":0.0,"health":5,"special":"vampiric"},
    {"name":"Protetor","damage":0,"defense":0.04,"health":8,"special":"ward"}
]

static func roll_enemy_drop(source: String = "creature") -> Dictionary:
    var chance := 0.42
    if "Skeleton" in source or "Dragon" in source:
        chance = 0.58
    if randf() < chance:
        return {"type":"gear","item":_create_gear()}
    if randf() < 0.18:
        return {"type":"special","name":"Fragmento Ancestral","amount":1}
    var materials := [
        {"name":"Essência de Slime","amount":randi_range(1,2)},
        {"name":"Minério de Ferro","amount":randi_range(1,3)},
        {"name":"Erva","amount":randi_range(1,2)}
    ]
    var material: Dictionary = materials.pick_random()
    return {"type":"material","name":str(material.get("name", "Erva")),"amount":int(material.get("amount", 1))}

static func roll_chest_drop() -> Dictionary:
    if randf() < 0.62:
        return {"type":"gear","item":_create_gear()}
    if randf() < 0.35:
        return {"type":"special","name":"Fragmento Ancestral","amount":randi_range(1,2)}
    return {"type":"material","name":"Minério de Ferro","amount":randi_range(2,5)}

static func _create_gear() -> Dictionary:
    var pool: Array = WEAPONS + ARMORS + ACCESSORIES
    var template: Dictionary = pool.pick_random().duplicate(true)
    var rarity_roll := randi_range(1,100)
    var rarity: Dictionary = RARITIES[0]
    var total := 0
    for entry in RARITIES:
        total += int(entry.weight)
        if rarity_roll <= total:
            rarity = entry
            break
    var multiplier := float(rarity.multiplier)
    var damage := roundi(float(template.damage) * multiplier)
    var defense := float(template.defense) * multiplier
    var health := roundi(float(template.health) * multiplier)
    var enchantment := ""
    var special := ""
    if randf() < 0.32:
        var enchant: Dictionary = ENCHANTMENTS.pick_random()
        enchantment = str(enchant.name)
        damage += int(enchant.damage)
        defense += float(enchant.defense)
        health += int(enchant.health)
        special = str(enchant.special)
    var prefix := ""
    if not enchantment.is_empty():
        prefix = enchantment + " "
    var item_name := prefix + str(template.base) + " [" + str(rarity.name) + "]"
    return {
        "uid":str(Time.get_ticks_usec()) + "_" + str(randi()),
        "name":item_name,
        "base":str(template.base),
        "slot":str(template.slot),
        "rarity":str(rarity.name),
        "enchantment":enchantment,
        "damage":damage,
        "defense":defense,
        "health":health,
        "special":special
    }
