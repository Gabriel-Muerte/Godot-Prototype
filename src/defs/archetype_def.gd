class_name ArchetypeDef extends GameDef
@export var names: PackedStringArray
@export var item_pool: Array[StringName] = []
@export var spell_effect_pool: Array[StringName] = []
@export_range(0.0, 1.0) var spell_chance: float = 0.3
@export var mutation_pool: Array[StringName] = []
@export_range(0.0, 1.0) var mutation_chance: float = 0.15
@export var min_disposition: int = -10
@export var max_disposition: int = 20
@export_multiline var personality: String
