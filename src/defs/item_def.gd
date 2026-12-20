class_name ItemDef extends GameDef
## "weapon", "armor", "head", "boots", "consumable", "gift"
@export var category: StringName
@export var tags: Array[StringName] = []
@export var base_stats: Dictionary = {}
@export var mod_slots: Array[StringName] = []
@export var value: int = 10
## Consumíveis mutagênicos (transformação externa, estilo CoC).
@export var grants_mutation: StringName
@export var visual_layer: StringName
## Cura ao usar/comer (alimentos, bandagens)
@export var heal_amount: int = 0
## Bônus na chance de capturar/domesticar animais (armadilha, isca)
@export var capture_bonus: float = 0.0
## Tags de dieta que este item alimenta (carnivoro, frutivoro...)
@export var feeds: Array[StringName] = []

## Requisitos do CORPO de quem equipa (tags de peças e mutações).
@export var body_required_tags: Array[StringName] = []
@export var body_forbidden_tags: Array[StringName] = []
@export var min_strength: int = 0
