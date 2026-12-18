class_name SpellEffectDef extends GameDef
@export var school: StringName
## Chave do handler no EffectSystem: "damage", "heal", "buff", "debuff", "drain", "regen", "mutate"
@export var handler: StringName
## Para "buff": stat alterado. Para "mutate": id da mutação.
@export var param: StringName
@export var base_cost: float = 1.0
@export var min_magnitude: int = 1
@export var max_magnitude: int = 50
@export var max_duration: int = 1
@export var max_area: int = 0
## Tags corporais que o conjurador precisa ter para usar o efeito em magias.
@export var body_required_tags: Array[StringName] = []
