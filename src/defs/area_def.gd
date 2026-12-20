class_name AreaDef extends GameDef
## frio, quente, arido, aquatico, arborizado, ruinas, montanha, subterraneo...
@export var tags: Array[StringName] = []
## espécie -> peso
@export var animals: Dictionary = {}
## espécie de planta -> peso
@export var plants: Dictionary = {}
@export_range(0.0, 1.0) var danger: float = 0.2
@export_range(0.0, 1.0) var people_chance: float = 0.15
@export_range(0.0, 1.0) var water_scarcity: float = 0.2
@export_range(0.0, 1.0) var food_scarcity: float = 0.2
## 1 = predadores chegam fácil; perto de 0 = lugar isolado (presas ficam ingênuas)
@export_range(0.0, 1.0) var predator_access: float = 1.0
@export var materials_min: int = 2
@export var materials_max: int = 8
## Itens achados explorando (ruínas): item -> peso. Armas e armaduras ganham mods aleatórios.
@export var loot: Dictionary = {}
@export var name_pool: PackedStringArray = []
