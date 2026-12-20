class_name AnimalSpeciesDef extends GameDef
## Tags de dieta e de comportamento base. Podem ser misturadas com tags de temperamento.
@export var tags: Array[StringName] = []
@export var habitats: Array[StringName] = []
## Espécies que este predador caça (e que o atraem à base).
@export var prey_species: Array[StringName] = []
@export var base_hp: int = 40
@export var base_damage: int = 6
@export var base_armor: int = 0
## 0.5 = pequeno, 1 = médio, 2 = grande
@export var size: float = 1.0
## item -> [mínimo, máximo] ao ser caçado/abatido (escala com os atributos do indivíduo)
@export var drops: Dictionary = {}
@export var domesticable: bool = false
## Quanto maior, mais ações para domesticar
@export var tame_difficulty: float = 1.0
## item -> quantidade por dia, produzido por rebanho domesticado
@export var products: Dictionary = {}
## Atributos médios (meat, hide, docility, fertility, vigor), todos em torno de 1.0
@export var attributes: Dictionary = {}
