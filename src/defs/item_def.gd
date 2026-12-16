class_name ItemDef extends GameDef
## "weapon", "armor", "consumable", "gift"
@export var category: StringName
@export var tags: Array[StringName] = []
@export var base_stats: Dictionary = {}
@export var mod_slots: Array[StringName] = []
@export var value: int = 10
## Consumíveis mutagênicos (transformação externa, estilo CoC).
@export var grants_mutation: StringName
@export var visual_layer: StringName
