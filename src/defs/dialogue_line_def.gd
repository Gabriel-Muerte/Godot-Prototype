class_name DialogueLineDef extends GameDef
@export var topic: StringName = &"conversa"
@export_multiline var text: String
@export var priority: int = 0
@export var min_disposition: int = -100
@export var max_disposition: int = 100
@export var required_flags: Array[StringName] = []
@export var forbidden_flags: Array[StringName] = []
@export var required_memory: StringName
@export var set_flags: Array[StringName] = []
@export var disposition_delta: int = 0
@export var once: bool = false
