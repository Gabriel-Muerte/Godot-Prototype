class_name BodyPartDef extends GameDef
@export var slot: StringName
@export var tags: Array[StringName] = []
@export var modifiers: Array[StatModifier] = []
@export var selectable_at_creation: bool = true
## Camada do paper doll 2D (vazio = sem visual).
@export var visual_layer: StringName
@export var z_order: int = 0
