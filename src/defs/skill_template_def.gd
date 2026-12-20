class_name SkillTemplateDef extends GameDef
## Molde de habilidade. O jogo combina molde + corpo/hábitos do personagem + nível,
## então não existe uma lista fixa de habilidades prontas.
## passive: modifica uma estatística. spell: vira uma magia usável.
@export var kind: StringName = &"passive"
## Qualquer tag de corpo ou id de mutação desta lista aumenta muito o peso (vazio = qualquer um)
@export var affinity: Array[StringName] = []
## Hábito (Actor.habits) que aumenta o peso: melee, cast, hunt, tame, farm, talk, heal, explore, build, hurt
@export var habit: StringName
@export var weight: float = 1.0
@export var stat: StringName
@export var percent: bool = false
@export var base_value: float = 1.0
@export var per_tier: float = 0.5
@export var effect: StringName
@export var base_magnitude: int = 8
@export var magnitude_per_tier: int = 4
@export var duration: int = 1
@export var area: int = 0
@export var spell_range: String = "target"
## Padrões de nome; {adj} vira um adjetivo sorteado
@export var names: PackedStringArray = []
