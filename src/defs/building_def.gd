class_name BuildingDef extends GameDef
@export var size: Vector2i = Vector2i.ONE
@export var material_cost: int = 10
@export var beds: int = 0
## necessidade -> pontos restaurados por hora, para até `capacity` residentes
@export var restores: Dictionary = {}
@export var capacity: int = 0
## recurso -> quantidade por dia
@export var produces: Dictionary = {}
@export var symbol: String = "?"
