class_name Stats extends RefCounted
## Regra única de empilhamento: (base + soma ADD) * (1 + soma PERCENT), OVERRIDE vence.

static func resolve(base: float, stat: StringName, mods: Array) -> float:
	var groups: Dictionary = {}
	var active: Array[StatModifier] = []
	for m: StatModifier in mods:
		if m.stat != stat:
			continue
		if m.stack_group == &"":
			active.append(m)
		else:
			if not groups.has(m.stack_group):
				groups[m.stack_group] = []
			groups[m.stack_group].append(m)
	for list: Array in groups.values():
		list.sort_custom(func(a: StatModifier, b: StatModifier) -> bool: return absf(a.value) > absf(b.value))
		for i in mini(list.size(), list[0].max_stacks):
			active.append(list[i])
	var add := 0.0
	var percent := 0.0
	var override: Variant = null
	for m in active:
		match m.op:
			StatModifier.Op.ADD: add += m.value
			StatModifier.Op.PERCENT: percent += m.value
			StatModifier.Op.OVERRIDE: override = m.value
	if override != null:
		return override
	return (base + add) * (1.0 + percent)

static func make(stat: StringName, value: float, op := StatModifier.Op.ADD) -> StatModifier:
	var m := StatModifier.new()
	m.stat = stat
	m.value = value
	m.op = op
	return m
