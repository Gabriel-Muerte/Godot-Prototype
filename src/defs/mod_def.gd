class_name ModDef extends GameDef
@export var slot: StringName
## O item precisa ter TODAS estas tags.
@export var required_tags: Array[StringName] = []
@export var forbidden_tags: Array[StringName] = []
@export var conflicts_with: Array[StringName] = []
@export var requires_mods: Array[StringName] = []
@export var modifiers: Array[StatModifier] = []
@export var adds_tags: Array[StringName] = []
@export var material_cost: int = 5
@export var name_prefix: String
@export var visual_layer: StringName
