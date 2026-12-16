class_name StatModifier extends Resource
enum Op { ADD, PERCENT, OVERRIDE }
@export var stat: StringName
@export var op: Op = Op.ADD
@export var value: float
## Modificadores com o mesmo grupo só empilham até `max_stacks` (vale o maior valor absoluto).
@export var stack_group: StringName
@export var max_stacks: int = 1
