class_name GeneDef extends GameDef
enum Kind { CHOICE, NUMBER, COLOR }
@export var kind: Kind = Kind.CHOICE
## "part:<slot>", "color:<nome>" ou "value:<nome>"
@export var target: String
## CHOICE: id da peça/opção -> dominância. COLOR: nome da cor -> dominância.
@export var alleles: Dictionary = {}
## Frequência na população inicial (ausente = 1.0).
@export var weights: Dictionary = {}
@export var min_value: float = 0.0
@export var max_value: float = 1.0
@export var default_value: float = 0.5
@export_range(0.0, 1.0) var mutation_chance: float = 0.02
## Desvio aleatório aplicado a genes numéricos.
@export var variation: float = 0.0
