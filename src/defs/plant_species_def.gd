class_name PlantSpeciesDef extends GameDef
@export var tags: Array[StringName] = []
@export var habitats: Array[StringName] = []
## Item colhido; também é a "semente" (a própria fruta/raiz/grão é plantada).
@export var fruit_item: StringName
@export var growth_days: int = 6
@export var base_yield: int = 3
## Tags de dieta animal atraídas por esta planta (frutivoro, folivoro, graminivoro...)
@export var attracts: Array[StringName] = []
@export_range(0.0, 1.0) var toxic_chance: float = 0.0
## Atributos médios: yield, growth, hardiness, quality (todos em torno de 1.0)
@export var attributes: Dictionary = {}
