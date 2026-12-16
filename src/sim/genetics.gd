class_name Genetics extends RefCounted
## Genoma diploide: gene_id -> [alelo_materno_ou_A, alelo_paterno_ou_B]

static func random_genome(db: ContentDB, rng: RandomNumberGenerator) -> Dictionary:
	var genome: Dictionary = {}
	for g: GeneDef in db.all(&"GeneDef"):
		genome[g.id] = [_random_allele(g, rng), _random_allele(g, rng)]
	return genome

static func _random_allele(g: GeneDef, rng: RandomNumberGenerator) -> Variant:
	if g.kind == GeneDef.Kind.NUMBER:
		return clampf(rng.randfn(g.default_value, (g.max_value - g.min_value) / 8.0), g.min_value, g.max_value)
	var total := 0.0
	for key: String in g.alleles:
		total += float(g.weights.get(key, 1.0))
	var roll := rng.randf() * total
	for key: String in g.alleles:
		roll -= float(g.weights.get(key, 1.0))
		if roll <= 0.0:
			return key
	return String(g.alleles.keys().back())

static func crossover(a: Dictionary, b: Dictionary, db: ContentDB, rng: RandomNumberGenerator) -> Dictionary:
	var child: Dictionary = {}
	for g: GeneDef in db.all(&"GeneDef"):
		var pair: Array = []
		for parent: Dictionary in [a, b]:
			var source: Array = parent.get(g.id, [])
			var allele: Variant = source[rng.randi() % source.size()] if not source.is_empty() else _random_allele(g, rng)
			if g.kind == GeneDef.Kind.NUMBER:
				allele = clampf(float(allele) + rng.randfn(0.0, g.variation), g.min_value, g.max_value)
				if rng.randf() < g.mutation_chance:
					allele = _random_allele(g, rng)
			elif rng.randf() < g.mutation_chance:
				allele = _random_allele(g, rng)
			pair.append(allele)
		child[g.id] = pair
	return child

## Genoma -> corpo. Maior dominância vence; empate é decidido por `rng`.
static func express(genome: Dictionary, db: ContentDB, rng: RandomNumberGenerator) -> Body:
	var body := Body.new()
	for g: GeneDef in db.all(&"GeneDef"):
		if not genome.has(g.id):
			continue
		var pair: Array = genome[g.id]
		var value: Variant
		if g.kind == GeneDef.Kind.NUMBER:
			value = (float(pair[0]) + float(pair[1])) / 2.0
		else:
			var da := float(g.alleles.get(String(pair[0]), 0.0))
			var db_ := float(g.alleles.get(String(pair[1]), 0.0))
			if is_equal_approx(da, db_):
				value = pair[rng.randi() % 2]
			else:
				value = pair[0] if da > db_ else pair[1]
		_apply(body, g.target, value)
	return body

static func _apply(body: Body, target: String, value: Variant) -> void:
	var kv := target.split(":")
	match kv[0]:
		"part":
			if String(value) != "nenhum":
				body.parts[StringName(kv[1])] = StringName(value)
		"color": body.colors[kv[1]] = String(value)
		"value": body.values[kv[1]] = float(value)

## Reescreve o genoma a partir de um corpo editado na criação (homozigoto).
static func genome_from_body(body: Body, db: ContentDB) -> Dictionary:
	var genome: Dictionary = {}
	for g: GeneDef in db.all(&"GeneDef"):
		var kv := g.target.split(":")
		var v: Variant
		match kv[0]:
			"part": v = String(body.parts.get(StringName(kv[1]), &"nenhum"))
			"color": v = body.colors.get(kv[1], String(g.alleles.keys()[0]))
			"value": v = body.values.get(kv[1], g.default_value)
		genome[g.id] = [v, v]
	return genome

static func inherit_mutations(a: Body, b: Body, child: Body, db: ContentDB, rng: RandomNumberGenerator) -> void:
	var pool: Array[StringName] = a.mutations.duplicate()
	for m in b.mutations:
		if not pool.has(m):
			pool.append(m)
	for id in pool:
		var def := db.mutation(id)
		if def == null or not def.heritable:
			continue
		var chance := def.inherit_chance
		if a.mutations.has(id) and b.mutations.has(id):
			chance = minf(1.0, chance * 1.5)
		if rng.randf() < chance:
			child.add_mutation(id, db)
