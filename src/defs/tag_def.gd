class_name TagDef extends GameDef
## Tag hierárquica. `parent` forma uma árvore (herbivoro -> frutivoro). Os `traits` da tag
## e de todos os seus ancestrais somam-se ao temperamento do animal.
## Chaves de traits: aggression, fear, curiosity, tactics, territory, sociability, docility
@export var parent: StringName
## dieta | comportamento | temperamento | individuo
@export var kind: StringName = &"comportamento"
@export var traits: Dictionary = {}
