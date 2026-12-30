class_name FactionTraitDef extends GameDef
## Tag de facção. Cada facção sorteia algumas; elas moldam itens, corpo e magias dos membros.
## tag do item -> multiplicador de chance de usar (1 = normal)
@export var item_weights: Dictionary = {}
## id de BodyPartDef -> chance de cada membro ter a peça
@export var part_chances: Dictionary = {}
## Se verdadeiro, as peças acima valem para TODOS os membros
@export var all_members: bool = false
@export var mutation_chances: Dictionary = {}
## id de efeito de magia -> multiplicador de chance
@export var effect_weights: Dictionary = {}
@export var spell_chance_bonus: float = 0.0
## Soma-se à hostilidade inicial da facção (negativo = pacífica)
@export var hostility: int = 0
## Chance extra de um membro ser ladrão
@export var thief_bonus: float = 0.0
## tag de prédio -> peso na base da facção
@export var building_weights: Dictionary = {}
## tag ou id de peça -> pontos que o corpo do jogador soma na atitude (negativo = rejeita)
@export var opinions: Dictionary = {}
@export var name_words: PackedStringArray = []
