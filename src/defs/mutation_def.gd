class_name MutationDef extends GameDef
@export var selectable_at_creation: bool = true
## slot -> id de BodyPartDef imposto pela mutação
@export var part_overrides: Dictionary = {}
@export var grants_tags: Array[StringName] = []
@export var conflicts_with: Array[StringName] = []
@export var modifiers: Array[StatModifier] = []
@export var heritable: bool = false
@export_range(0.0, 1.0) var inherit_chance: float = 0.5
