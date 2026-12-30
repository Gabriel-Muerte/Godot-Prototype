extends SceneTree
## Gera o conteúdo da 2ª iteração (facções, animais, plantas, áreas, estruturas, habilidades).
## Não mexe nos arquivos da 1ª iteração, exceto adicionar tags às 4 construções originais.
## Rodar de novo SOBRESCREVE os arquivos novos: godot --headless -s res://tools/build_content_2.gd

func _init() -> void:
	_tags()
	_items()
	_buildings()
	_archetypes()
	_species()
	_plants()
	_areas()
	_factions()
	_skills()
	print("Conteúdo 2 gerado.")
	quit()

func _save(res: GameDef, folder: String, id: StringName, display_name: String) -> void:
	res.id = id
	res.display_name = display_name
	DirAccess.make_dir_recursive_absolute("res://content/" + folder)
	var error := ResourceSaver.save(res, "res://content/%s/%s.tres" % [folder, id])
	assert(error == OK)

# --- tags hierárquicas -------------------------------------------------------
func _tag(id: StringName, name: String, parent: StringName, kind: StringName, traits: Dictionary) -> void:
	var t := TagDef.new()
	t.parent = parent
	t.kind = kind
	t.traits = traits
	_save(t, "tags", id, name)

func _tags() -> void:
	# Dieta: tags mãe e especializadas
	_tag(&"herbivoro", "Herbívoro", &"", &"dieta", {"aggression": -0.1, "fear": 0.15, "sociability": 0.1})
	_tag(&"carnivoro", "Carnívoro", &"", &"dieta", {"aggression": 0.25, "fear": -0.1, "tactics": 0.05})
	_tag(&"onivoro", "Onívoro", &"", &"dieta", {"aggression": 0.05, "curiosity": 0.1})
	_tag(&"frutivoro", "Frutívoro", &"herbivoro", &"dieta", {"curiosity": 0.1, "sociability": 0.05})
	_tag(&"folivoro", "Folívoro", &"herbivoro", &"dieta", {"fear": 0.05})
	_tag(&"graminivoro", "Graminívoro", &"herbivoro", &"dieta", {"sociability": 0.1})
	_tag(&"necrofago", "Necrófago", &"carnivoro", &"dieta", {"aggression": -0.2, "tactics": 0.15, "fear": 0.1})
	_tag(&"piscivoro", "Piscívoro", &"carnivoro", &"dieta", {"territory": 0.1})
	_tag(&"insetivoro", "Insetívoro", &"carnivoro", &"dieta", {"aggression": -0.1, "curiosity": 0.1})
	# Comportamento
	_tag(&"territorial", "Territorial", &"", &"comportamento", {"territory": 0.5, "aggression": 0.15})
	_tag(&"agressivo", "Agressivo", &"", &"comportamento", {"aggression": 0.4, "docility": -0.2})
	_tag(&"calmo", "Calmo", &"", &"comportamento", {"aggression": -0.25, "fear": -0.1, "docility": 0.2})
	_tag(&"oportunista", "Oportunista", &"", &"comportamento", {"tactics": 0.1, "curiosity": 0.1, "aggression": 0.05})
	_tag(&"tatico", "Tático", &"", &"comportamento", {"tactics": 0.6, "aggression": -0.05})
	_tag(&"social", "Social", &"", &"comportamento", {"sociability": 0.4})
	_tag(&"solitario", "Solitário", &"", &"comportamento", {"sociability": -0.3, "territory": 0.1})
	# Temperamento (dependem de predador/presa/área) e individuais
	_tag(&"arisco", "Arisco", &"", &"temperamento", {"fear": 0.25, "docility": -0.2})
	_tag(&"acuado", "Acuado", &"", &"temperamento", {"fear": 0.3, "aggression": 0.05})
	_tag(&"ingenuo", "Ingênuo", &"", &"temperamento", {"fear": -0.3, "curiosity": 0.2, "tactics": -0.1})
	_tag(&"nervoso", "Nervoso", &"", &"individuo", {"fear": 0.2, "aggression": 0.1})
	_tag(&"amigavel", "Amigável", &"", &"individuo", {"sociability": 0.3, "aggression": -0.3, "docility": 0.3, "fear": -0.15})
	_tag(&"curioso", "Curioso", &"", &"individuo", {"curiosity": 0.35})

# --- itens -------------------------------------------------------------------
const DESCRIPTIONS := {'espada': 'Lâmina equilibrada, boa contra quase tudo.', 'lanca': 'Alcance e controle; popular entre caçadores.', 'clava': 'Simples e pesada. Não exige técnica.', 'cajado': 'Foco arcano: fraco em combate, bom para quem lança magias.', 'cota_malha': 'Anéis de aço: protege muito, mas pesa.', 'manto_arcano': 'Tecido encantado, leve e discreto.', 'couraca_escamas': 'Placas sobrepostas que desviam golpes.', 'peles': 'Peles curtidas: leves e quentes.', 'carne': 'Carne crua. Alimenta predadores e cura um pouco se você comer.', 'couro': 'Material para armaduras e mods.', 'osso': 'Material duro, útil em mods.', 'pena': 'Material leve, usado em flechas e adornos.', 'la': 'Fibra macia, de carneiros criados no curral.', 'presa': 'Troféu raro e valioso.', 'ovo': 'Comida simples, de galinhas domesticadas.', 'leite': 'Comida nutritiva, de cabras domesticadas.', 'maca_brava': 'Fruta silvestre. Também serve de semente para plantar e cruzar.', 'baga_azul': 'Bagas doces; podem ser plantadas e melhoradas.', 'raiz_doce': 'Raiz nutritiva; pode ser plantada.', 'grao_dourado': 'Grãos de um trigo selvagem; podem ser plantados.', 'cogumelo_cinza': 'Cresce no escuro. Alguns exemplares são tóxicos.', 'figo_cacto': 'Fruto de cacto do deserto, resistente à seca.', 'junco': "Folhagem de beira d'água.", 'erva_curativa': 'Erva medicinal que cura bastante ao comer.', 'armadilha': 'Aumenta bastante a chance de capturar um animal. Consome 1.', 'isca': 'Atrai e acalma o animal; ajuda a capturar e domesticar.', 'bandagem': 'Cura 30 de vida em você ou em outra pessoa.'}

func _item(id: StringName, name: String, category: StringName, tags: Array, stats: Dictionary, value: int, extra := {}) -> void:
	var it := ItemDef.new()
	it.description = DESCRIPTIONS.get(String(id), "")
	it.category = category
	it.tags.assign(tags)
	it.base_stats = stats
	it.value = value
	it.mod_slots.assign(extra.get("slots", []))
	it.heal_amount = int(extra.get("heal", 0))
	it.capture_bonus = float(extra.get("capture", 0.0))
	it.feeds.assign(extra.get("feeds", []))
	_save(it, "items", id, name)

func _items() -> void:
	_item(&"espada", "Espada", &"weapon", ["blade", "melee", "heavy"], {"damage": 14, "speed": 9}, 45, {"slots": ["lamina", "cabo"]})
	_item(&"lanca", "Lança", &"weapon", ["spear", "melee"], {"damage": 12, "speed": 10}, 30)
	_item(&"clava", "Clava", &"weapon", ["blunt", "melee"], {"damage": 10, "speed": 9}, 12)
	_item(&"cajado", "Cajado arcano", &"weapon", ["staff", "arcane", "melee"], {"damage": 5, "speed": 10}, 50)
	_item(&"cota_malha", "Cota de malha", &"armor", ["metal", "heavy"], {"armor": 6}, 70)
	_item(&"manto_arcano", "Manto arcano", &"armor", ["cloth", "arcane", "light"], {"armor": 2}, 55)
	_item(&"couraca_escamas", "Couraça de escamas", &"armor", ["scale"], {"armor": 5}, 60)
	_item(&"peles", "Peles curtidas", &"armor", ["fur", "light"], {"armor": 4}, 35)
	# Drops de animais
	_item(&"carne", "Carne", &"food", ["meat"], {}, 4, {"heal": 8, "feeds": ["carnivoro", "onivoro"]})
	_item(&"couro", "Couro", &"material", ["hide"], {}, 5)
	_item(&"osso", "Osso", &"material", ["bone"], {}, 2)
	_item(&"pena", "Penas", &"material", ["feather"], {}, 2)
	_item(&"la", "Lã", &"material", ["wool"], {}, 4)
	_item(&"presa", "Presa", &"material", ["tusk"], {}, 8)
	_item(&"ovo", "Ovo", &"food", ["egg"], {}, 3, {"heal": 5, "feeds": ["onivoro", "carnivoro"]})
	_item(&"leite", "Leite", &"food", ["milk"], {}, 4, {"heal": 6})
	# Frutos e sementes (o fruto também é a semente)
	_item(&"maca_brava", "Maçã brava", &"fruit", ["fruta"], {}, 3, {"heal": 6, "feeds": ["frutivoro", "onivoro"]})
	_item(&"baga_azul", "Baga azul", &"fruit", ["fruta"], {}, 2, {"heal": 4, "feeds": ["frutivoro", "onivoro"]})
	_item(&"raiz_doce", "Raiz doce", &"fruit", ["raiz"], {}, 2, {"heal": 5, "feeds": ["graminivoro", "onivoro"]})
	_item(&"grao_dourado", "Grão dourado", &"fruit", ["grao"], {}, 2, {"heal": 3, "feeds": ["graminivoro", "onivoro"]})
	_item(&"cogumelo_cinza", "Cogumelo cinza", &"fruit", ["fungo"], {}, 3, {"heal": 4, "feeds": ["onivoro"]})
	_item(&"figo_cacto", "Figo de cacto", &"fruit", ["fruta"], {}, 3, {"heal": 5, "feeds": ["frutivoro"]})
	_item(&"junco", "Junco", &"fruit", ["folha"], {}, 1, {"heal": 2, "feeds": ["folivoro"]})
	_item(&"erva_curativa", "Erva curativa", &"fruit", ["folha", "medicinal"], {}, 6, {"heal": 15, "feeds": ["folivoro"]})
	# Ferramentas
	_item(&"armadilha", "Armadilha", &"consumable_tool", ["trap"], {}, 12, {"capture": 0.25})
	_item(&"isca", "Isca", &"consumable_tool", ["bait"], {}, 5, {"capture": 0.12, "feeds": ["carnivoro", "onivoro"]})
	_item(&"bandagem", "Bandagem", &"medical", ["medical"], {}, 10, {"heal": 30})

# --- estruturas --------------------------------------------------------------
func _building(id: StringName, name: String, size: Vector2i, cost: int, symbol: String, tags: Array, extra := {}) -> void:
	var b := BuildingDef.new()
	b.size = size
	b.material_cost = cost
	b.symbol = symbol
	b.tags.assign(tags)
	b.capacity = int(extra.get("capacity", 0))
	b.power = int(extra.get("power", 0))
	b.restores = extra.get("restores", {})
	b.produces = extra.get("produces", {})
	_save(b, "buildings", id, name)

func _buildings() -> void:
	# Tags nas construções originais
	for pair in [["abrigo", ["descanso"]], ["oficina", ["producao"]], ["cozinha", ["comida"]], ["praca", ["social"]]]:
		var b: BuildingDef = load("res://content/buildings/%s.tres" % pair[0])
		b.tags.assign(pair[1])
		ResourceSaver.save(b, "res://content/buildings/%s.tres" % pair[0])
	_building(&"horta", "Horta", Vector2i(3, 2), 20, "H", ["agricultura", "comida"], {"capacity": 4})
	_building(&"curral", "Curral", Vector2i(3, 2), 25, "R", ["pecuaria"], {"capacity": 4})
	_building(&"armazem", "Armazém", Vector2i(2, 2), 20, "Z", ["armazenamento"], {"capacity": 10})
	_building(&"campo_treino", "Campo de treino", Vector2i(3, 2), 30, "T", ["treinamento", "defesa"], {"power": 1})
	_building(&"muralha", "Muralha", Vector2i(4, 1), 15, "M", ["defesa"], {"power": 1})
	_building(&"torre", "Torre de vigia", Vector2i(2, 1), 35, "W", ["defesa"], {"power": 2})
	_building(&"prisao", "Prisão", Vector2i(2, 2), 30, "X", ["prisao", "defesa"], {"capacity": 2, "power": 0})
	_building(&"enfermaria", "Enfermaria", Vector2i(2, 2), 25, "E", ["medicina", "descanso"], {"capacity": 3, "restores": {"descanso": 3.0}})
	_building(&"taverna", "Taverna", Vector2i(3, 2), 35, "V", ["social", "comida"], {"capacity": 6, "restores": {"social": 5.0, "fome": 4.0}})
	_building(&"biblioteca", "Biblioteca arcana", Vector2i(2, 2), 40, "B", ["treinamento", "magia"])
	_building(&"laboratorio", "Laboratório", Vector2i(2, 2), 45, "L", ["pesquisa", "magia"])

# --- arquétipos --------------------------------------------------------------
func _arch(id: StringName, name: String, names: Array, items: Array, extra := {}) -> void:
	var a := ArchetypeDef.new()
	a.names = PackedStringArray(names)
	a.item_pool.assign(items)
	a.hostile = bool(extra.get("hostile", false))
	a.thief_chance = float(extra.get("thief", 0.0))
	a.habits.assign(extra.get("habits", []))
	a.spell_effect_pool.assign(extra.get("effects", []))
	a.spell_chance = float(extra.get("spell_chance", 0.3))
	a.min_disposition = int(extra.get("min_disp", -10))
	a.max_disposition = int(extra.get("max_disp", 20))
	a.personality = String(extra.get("personality", ""))
	_save(a, "archetypes", id, name)

func _archetypes() -> void:
	_arch(&"saqueador", "Saqueador", ["Grimo", "Kessa", "Dorn", "Vask", "Mira Torta"], ["machado", "clava", "faca"],
		{"hostile": true, "thief": 0.5, "habits": ["melee"], "min_disp": -60, "max_disp": -30, "personality": "Brutal, só pensa no que você carrega."})
	_arch(&"ladrao", "Ladrão", ["Sombra", "Pardal", "Rato", "Nico Dedos", "Lúcia Leve"], ["faca", "arco"],
		{"hostile": true, "thief": 1.0, "habits": ["explore"], "min_disp": -60, "max_disp": -30, "personality": "Sorrateiro e oportunista."})
	_arch(&"cacador", "Caçador", ["Tupã", "Aiko", "Bruno", "Ravena"], ["arco", "lanca", "peles"],
		{"habits": ["hunt", "tame"], "personality": "Paciente, lê rastros como livros."})
	_arch(&"curandeiro", "Curandeiro", ["Ananda", "Matias", "Selene"], ["cajado", "manto_arcano"],
		{"habits": ["heal", "cast"], "effects": ["cura", "escudo"], "spell_chance": 1.0, "min_disp": 5, "max_disp": 30, "personality": "Calmo e atento ao sofrimento alheio."})
	_arch(&"mestre_de_armas", "Mestre de armas", ["Valente", "Cássio", "Brunilda"], ["espada", "cota_malha"],
		{"habits": ["melee", "hurt"], "min_disp": 0, "max_disp": 25, "personality": "Exigente; respeita quem aguenta o treino."})
	_arch(&"fazendeiro", "Fazendeiro", ["Zé", "Marta", "Olavo", "Cida"], ["clava", "peles"],
		{"habits": ["farm", "tame"], "min_disp": 5, "max_disp": 35, "personality": "Simples, generoso, fala de colheitas."})

# --- animais ----------------------------------------------------------------
func _species_def(id: StringName, name: String, tags: Array, hp: int, dmg: int, size: float, drops: Dictionary, extra := {}) -> void:
	var s := AnimalSpeciesDef.new()
	s.tags.assign(tags)
	s.base_hp = hp
	s.base_damage = dmg
	s.size = size
	s.drops = drops
	s.prey_species.assign(extra.get("prey", []))
	s.domesticable = bool(extra.get("domesticable", false))
	s.tame_difficulty = float(extra.get("difficulty", 1.0))
	s.products = extra.get("products", {})
	s.attributes = {"meat": 1.0, "hide": 1.0, "docility": 1.0, "fertility": 1.0, "vigor": 1.0}
	_save(s, "animals", id, name)

func _species() -> void:
	_species_def(&"coelho", "Coelho", ["folivoro"], 12, 2, 0.5, {"carne": [1, 1], "couro": [1, 1]}, {"domesticable": true, "difficulty": 0.6})
	_species_def(&"veado", "Veado", ["frutivoro", "folivoro"], 45, 6, 1.3, {"carne": [2, 3], "couro": [1, 2], "osso": [1, 1]}, {"domesticable": true, "difficulty": 1.6})
	_species_def(&"javali", "Javali", ["onivoro", "territorial"], 55, 10, 1.2, {"carne": [2, 3], "couro": [1, 1], "presa": [1, 2]}, {"domesticable": true, "difficulty": 1.2})
	_species_def(&"capivara", "Capivara", ["graminivoro", "frutivoro", "calmo", "social"], 40, 4, 1.1, {"carne": [2, 2], "couro": [1, 1]}, {"domesticable": true, "difficulty": 0.8})
	_species_def(&"cabra_montes", "Cabra-montesa", ["graminivoro", "territorial"], 35, 7, 1.0, {"carne": [1, 2], "couro": [1, 1]}, {"domesticable": true, "difficulty": 1.0, "products": {"leite": 1}})
	_species_def(&"galinha_selvagem", "Galinha selvagem", ["graminivoro"], 8, 1, 0.4, {"carne": [1, 1], "pena": [1, 2]}, {"domesticable": true, "difficulty": 0.5, "products": {"ovo": 1}})
	_species_def(&"carneiro_selvagem", "Carneiro selvagem", ["graminivoro", "social"], 38, 6, 1.0, {"carne": [2, 2], "couro": [1, 1], "la": [1, 2]}, {"domesticable": true, "difficulty": 0.9, "products": {"la": 1}})
	_species_def(&"lobo", "Lobo", ["carnivoro", "social"], 45, 9, 1.0, {"carne": [1, 2], "couro": [1, 1], "presa": [1, 1]},
		{"prey": ["coelho", "veado", "capivara", "galinha_selvagem", "carneiro_selvagem"], "domesticable": true, "difficulty": 2.5})
	_species_def(&"raposa", "Raposa", ["carnivoro", "oportunista", "solitario"], 22, 5, 0.6, {"carne": [1, 1], "couro": [1, 1]},
		{"prey": ["coelho", "galinha_selvagem"], "domesticable": true, "difficulty": 2.0})
	_species_def(&"urso", "Urso", ["carnivoro", "territorial", "solitario"], 110, 16, 2.0, {"carne": [3, 5], "couro": [2, 3], "presa": [1, 2]},
		{"prey": ["veado", "javali", "capivara"]})
	_species_def(&"abutre", "Abutre", ["necrofago", "oportunista"], 18, 5, 0.7, {"pena": [1, 3], "carne": [1, 1]})
	_species_def(&"hiena", "Hiena", ["necrofago", "oportunista", "social"], 40, 9, 1.0, {"carne": [1, 2], "couro": [1, 1]},
		{"prey": ["veado", "capivara", "cabra_montes"]})
	_species_def(&"serpente", "Serpente", ["insetivoro", "solitario", "oportunista"], 14, 8, 0.5, {"couro": [1, 1]}, {"prey": ["coelho"]})

# --- plantas ----------------------------------------------------------------
func _plant(id: StringName, name: String, tags: Array, fruit: StringName, growth: int, yield_: int, attracts: Array, toxic := 0.0) -> void:
	var p := PlantSpeciesDef.new()
	p.tags.assign(tags)
	p.fruit_item = fruit
	p.growth_days = growth
	p.base_yield = yield_
	p.attracts.assign(attracts)
	p.toxic_chance = toxic
	p.attributes = {"yield": 1.0, "growth": 1.0, "hardiness": 1.0, "quality": 1.0}
	_save(p, "plants", id, name)

func _plants() -> void:
	_plant(&"macieira_brava", "Macieira brava", ["frutifera", "arvore"], &"maca_brava", 8, 4, ["frutivoro"], 0.05)
	_plant(&"arbusto_de_bagas", "Arbusto de bagas", ["frutifera", "arbusto"], &"baga_azul", 5, 5, ["frutivoro"], 0.15)
	_plant(&"raiz_doce", "Raiz doce", ["tuberosa"], &"raiz_doce", 6, 3, ["graminivoro", "onivoro"])
	_plant(&"trigo_selvagem", "Trigo selvagem", ["grao"], &"grao_dourado", 7, 6, ["graminivoro"])
	_plant(&"cogumelo_cinza", "Cogumelo cinza", ["fungo"], &"cogumelo_cinza", 4, 3, ["onivoro"], 0.4)
	_plant(&"cacto_figo", "Cacto-figo", ["suculenta"], &"figo_cacto", 9, 3, ["frutivoro"])
	_plant(&"junco", "Junco", ["folhosa"], &"junco", 4, 4, ["folivoro"])
	_plant(&"erva_curativa", "Erva curativa", ["folhosa", "medicinal"], &"erva_curativa", 5, 2, ["folivoro"])

# --- áreas ------------------------------------------------------------------
func _area(id: StringName, name: String, tags: Array, animals: Dictionary, plants: Dictionary, names: Array, extra := {}) -> void:
	var a := AreaDef.new()
	a.tags.assign(tags)
	a.animals = animals
	a.plants = plants
	a.name_pool = PackedStringArray(names)
	a.danger = float(extra.get("danger", 0.25))
	a.people_chance = float(extra.get("people", 0.2))
	a.water_scarcity = float(extra.get("water", 0.2))
	a.food_scarcity = float(extra.get("food", 0.2))
	a.predator_access = float(extra.get("access", 1.0))
	a.materials_min = int(extra.get("mat_min", 2))
	a.materials_max = int(extra.get("mat_max", 8))
	a.loot = extra.get("loot", {})
	_save(a, "areas", id, name)

func _areas() -> void:
	_area(&"planicie", "Planície", ["temperado"], {"coelho": 3, "veado": 2, "javali": 1, "capivara": 1, "galinha_selvagem": 2, "carneiro_selvagem": 2, "lobo": 1, "raposa": 2, "abutre": 0.5},
		{"trigo_selvagem": 3, "raiz_doce": 2, "arbusto_de_bagas": 2, "junco": 1}, ["Aberta", "do Vento", "Dourada", "Larga"], {"danger": 0.2, "people": 0.25, "mat_max": 6})
	_area(&"floresta", "Floresta", ["arborizado"], {"veado": 3, "javali": 2, "coelho": 2, "lobo": 2, "urso": 1, "raposa": 2, "serpente": 1},
		{"macieira_brava": 3, "arbusto_de_bagas": 3, "cogumelo_cinza": 2, "erva_curativa": 1}, ["Sussurrante", "Antiga", "Cinzenta", "do Musgo", "Espessa"],
		{"danger": 0.3, "people": 0.2, "water": 0.1, "food": 0.1, "mat_max": 9})
	_area(&"deserto", "Deserto", ["arido", "quente"], {"serpente": 3, "abutre": 2, "hiena": 2, "raposa": 1, "cabra_montes": 1}, {"cacto_figo": 4, "cogumelo_cinza": 1},
		["Rubro", "das Dunas", "de Sal", "Seco"], {"danger": 0.35, "people": 0.1, "water": 0.85, "food": 0.8, "access": 0.9, "mat_min": 1, "mat_max": 5})
	_area(&"lago", "Lago", ["aquatico"], {"capivara": 3, "galinha_selvagem": 2, "veado": 1, "serpente": 1, "lobo": 0.5, "raposa": 1}, {"junco": 3, "raiz_doce": 1, "arbusto_de_bagas": 1},
		["Espelhado", "da Garça", "Calmo", "Profundo"], {"danger": 0.1, "people": 0.3, "water": 0.0})
	_area(&"ruinas", "Ruínas", ["ruinas"], {"abutre": 2, "serpente": 2, "raposa": 1, "hiena": 1}, {"cogumelo_cinza": 2, "erva_curativa": 1}, ["Esquecidas", "da Era Antiga", "Quebradas", "de Pedra Negra"],
		{"danger": 0.45, "people": 0.2, "mat_min": 4, "mat_max": 12, "loot": {"espada": 2, "lanca": 2, "cota_malha": 1, "manto_arcano": 1, "bandagem": 3, "machado": 1, "arco": 1, "cajado": 1}})
	_area(&"montanha", "Montanha", ["frio", "montanha"], {"cabra_montes": 4, "lobo": 2, "urso": 1, "abutre": 1, "carneiro_selvagem": 1}, {"erva_curativa": 1, "cogumelo_cinza": 1},
		["Gélida", "do Corvo", "Alta", "Cortante"], {"danger": 0.35, "people": 0.1, "water": 0.5, "food": 0.6, "access": 0.5, "mat_min": 4, "mat_max": 10})
	_area(&"pantano", "Pântano", ["umido"], {"serpente": 3, "capivara": 2, "javali": 1, "hiena": 1}, {"cogumelo_cinza": 3, "junco": 2, "erva_curativa": 1}, ["Lodoso", "das Brumas", "Fétido"],
		{"danger": 0.4, "people": 0.1, "water": 0.0, "food": 0.3})
	_area(&"tundra", "Tundra", ["frio"], {"lobo": 3, "urso": 1, "carneiro_selvagem": 2, "raposa": 2}, {"cogumelo_cinza": 1, "arbusto_de_bagas": 1}, ["Branca", "do Silêncio", "Ventosa"],
		{"danger": 0.35, "people": 0.1, "water": 0.5, "food": 0.8})
	_area(&"caverna", "Caverna", ["subterraneo"], {"urso": 1, "serpente": 2, "hiena": 1}, {"cogumelo_cinza": 4}, ["Escura", "do Eco", "Profunda"],
		{"danger": 0.5, "people": 0.1, "access": 0.6, "mat_min": 5, "mat_max": 12, "loot": {"bandagem": 2, "cota_malha": 1, "machado": 1}})
	_area(&"ilha", "Ilhota", ["aquatico", "isolado"], {"capivara": 2, "coelho": 2, "galinha_selvagem": 2, "cabra_montes": 1}, {"arbusto_de_bagas": 2, "raiz_doce": 1, "junco": 1}, ["Isolada", "dos Pássaros", "Esquecida"],
		{"danger": 0.1, "people": 0.05, "access": 0.15})

# --- tags de facção -----------------------------------------------------------
func _ftrait(id: StringName, name: String, words: Array, extra := {}) -> void:
	var t := FactionTraitDef.new()
	t.name_words = PackedStringArray(words)
	t.item_weights = extra.get("items", {})
	t.part_chances = extra.get("parts", {})
	t.all_members = bool(extra.get("all", false))
	t.mutation_chances = extra.get("mutations", {})
	t.effect_weights = extra.get("effects", {})
	t.spell_chance_bonus = float(extra.get("spell_bonus", 0.0))
	t.hostility = int(extra.get("hostility", 0))
	t.thief_bonus = float(extra.get("thief", 0.0))
	t.building_weights = extra.get("buildings", {})
	t.opinions = extra.get("opinions", {})
	_save(t, "faction_traits", id, name)

func _factions() -> void:
	_ftrait(&"laminas", "Lâminas", ["das Lâminas", "do Aço Frio"], {"items": {"blade": 4.0, "gun": 0.3}, "hostility": 10, "buildings": {"treinamento": 2.0, "defesa": 1.0}})
	_ftrait(&"pistoleiros", "Pistoleiros", ["do Gatilho", "das Balas Perdidas"], {"items": {"gun": 4.0, "blade": 0.4}, "hostility": 10, "thief": 0.2})
	_ftrait(&"arcanos", "Arcanos", ["do Véu", "da Chama Arcana"], {"items": {"arcane": 4.0}, "effects": {"fogo": 3.0, "cura": 2.0, "escudo": 2.0}, "spell_bonus": 0.5,
		"mutations": {"marca_arcana": 0.5}, "parts": {"orelhas_elficas": 0.6}, "buildings": {"magia": 3.0, "pesquisa": 2.0}, "opinions": {"arcano": 20}})
	_ftrait(&"bestiais", "Bestiais", ["das Garras", "da Presa Lunar"], {"all": true, "parts": {"orelhas_felinas": 1.0, "cauda_felina": 1.0}, "hostility": 5, "items": {"fur": 2.0, "light": 1.5}, "opinions": {"orelhas_felinas": 15, "cauda_felina": 15, "felino": 10, "escamoso": -15}})
	_ftrait(&"escamados", "Escamados", ["das Escamas", "do Sol Frio"], {"all": true, "parts": {"pele_escamas": 1.0, "cauda_reptil": 1.0}, "items": {"scale": 4.0}, "opinions": {"escamoso": 20, "cauda_reptil": 10, "peludo": -15}})
	_ftrait(&"alados", "Alados", ["dos Céus", "das Penas"], {"parts": {"asas_emplumadas": 0.5, "asas_membrana": 0.25}, "mutations": {"asas_arcanas": 0.15}, "items": {"bow": 2.0, "light": 2.0}, "opinions": {"alado": 20}})
	_ftrait(&"brutamontes", "Brutamontes", ["do Martelo", "da Montanha Viva"], {"parts": {"torso_robusto": 0.8}, "mutations": {"musculatura_densa": 0.6}, "items": {"heavy": 3.0, "axe": 3.0, "blunt": 2.0}, "hostility": 5})
	_ftrait(&"ligeiros", "Ligeiros", ["do Vento", "dos Passos Curtos"], {"parts": {"pernas_digitigradas": 0.7, "torso_esguio": 0.6}, "items": {"bow": 3.0, "light": 2.0, "heavy": 0.4}, "thief": 0.15})
	_ftrait(&"chifrudos", "Chifrudos", ["dos Chifres", "do Touro Pálido"], {"parts": {"chifres_curvos": 0.6, "chifres_curtos": 0.3}, "items": {"blunt": 2.0, "axe": 1.5}, "opinions": {"chifrudo": 20}})
	_ftrait(&"saqueadores", "Saqueadores", ["da Rapina", "do Butim"], {"hostility": 25, "thief": 0.4, "buildings": {"prisao": 2.0, "armazenamento": 2.0}})
	_ftrait(&"pacifistas", "Pacifistas", ["da Colheita", "do Pão Partilhado"], {"hostility": -30, "items": {"blunt": 2.0, "gun": 0.1, "heavy": 0.3}, "buildings": {"agricultura": 3.0, "pecuaria": 2.0, "comida": 2.0, "social": 2.0}})
	_ftrait(&"blindados", "Blindados", ["do Escudo", "da Muralha de Ferro"], {"items": {"armor": 2.0, "heavy": 2.0, "metal": 3.0, "light": 0.4}, "hostility": 5, "buildings": {"defesa": 3.0}})
	_ftrait(&"cacadores", "Caçadores", ["da Trilha", "dos Rastros"], {"items": {"bow": 3.0, "spear": 3.0, "fur": 3.0}, "buildings": {"pecuaria": 2.0}, "opinions": {"peludo": -15, "orelhas_felinas": -10, "cauda_felina": -10}})
	_ftrait(&"curandeiros", "Curandeiros", ["da Folha Viva", "do Bálsamo"], {"effects": {"cura": 4.0, "escudo": 2.0}, "spell_bonus": 0.35, "hostility": -20, "buildings": {"medicina": 3.0, "social": 1.0}})

# --- moldes de habilidade ------------------------------------------------------
func _skill(id: StringName, name: String, kind: StringName, names: Array, extra := {}) -> void:
	var t := SkillTemplateDef.new()
	t.kind = kind
	t.names = PackedStringArray(names)
	t.affinity.assign(extra.get("affinity", []))
	t.habit = StringName(extra.get("habit", ""))
	t.weight = float(extra.get("weight", 1.0))
	t.stat = StringName(extra.get("stat", ""))
	t.percent = bool(extra.get("percent", false))
	t.base_value = float(extra.get("base", 1.0))
	t.per_tier = float(extra.get("per_tier", 0.5))
	t.effect = StringName(extra.get("effect", ""))
	t.base_magnitude = int(extra.get("magnitude", 8))
	t.magnitude_per_tier = int(extra.get("magnitude_tier", 4))
	t.duration = int(extra.get("duration", 1))
	t.area = int(extra.get("area", 0))
	t.spell_range = String(extra.get("range", "target"))
	_save(t, "skills", id, name)

func _skills() -> void:
	_skill(&"garras", "Garras", &"passive", ["Garras {adjfp}", "Instinto Felino {adj}"], {"affinity": ["tracos_felinos", "felino"], "habit": "melee", "stat": "strength", "base": 1.0, "per_tier": 0.5})
	_skill(&"pele_dura", "Pele dura", &"passive", ["Pele {adjf}", "Couraça {adjf}"], {"habit": "hurt", "stat": "armor", "base": 1.0, "per_tier": 0.5})
	_skill(&"vigor", "Vigor", &"passive", ["Vigor {adj}", "Fôlego {adj}"], {"habit": "hurt", "stat": "max_hp", "base": 6.0, "per_tier": 4.0})
	_skill(&"mente_arcana", "Mente arcana", &"passive", ["Mente {adjf}", "Reservatório {adj}"], {"affinity": ["marca_arcana", "asas_arcanas"], "habit": "cast", "stat": "max_mana", "base": 6.0, "per_tier": 4.0})
	_skill(&"fluxo_arcano", "Fluxo arcano", &"passive", ["Fluxo {adj}", "Maré Arcana {adjf}"], {"habit": "cast", "stat": "mana_regen", "base": 0.8, "per_tier": 0.4})
	_skill(&"potencia", "Potência", &"passive", ["Foco {adj}", "Potência {adjf}"], {"habit": "cast", "stat": "spell_power", "base": 0.6, "per_tier": 0.5})
	_skill(&"passos_leves", "Passos leves", &"passive", ["Passos {adjp}", "Corrida {adjf}"], {"affinity": ["pernas_digitigradas", "felino"], "habit": "explore", "stat": "speed", "base": 0.5, "per_tier": 0.3})
	_skill(&"voz_cativante", "Voz cativante", &"passive", ["Voz {adjf}", "Lábia {adjf}"], {"habit": "talk", "stat": "charisma", "base": 1.0, "per_tier": 0.6})
	_skill(&"olhar_agucado", "Olhar aguçado", &"passive", ["Olhar {adj}", "Faro {adj}"], {"affinity": ["visao_agucada"], "habit": "explore", "stat": "perception", "base": 1.0, "per_tier": 0.6})
	_skill(&"mestre_das_feras", "Mestre das feras", &"passive", ["Trato {adj} com Feras", "Mão {adjf} com Bichos"], {"habit": "tame", "stat": "animal_handling", "base": 1.5, "per_tier": 0.8})
	_skill(&"mao_verde", "Mão verde", &"passive", ["Mão Verde {adjf}", "Cultivo {adj}"], {"habit": "farm", "stat": "green_thumb", "base": 1.5, "per_tier": 0.8})
	_skill(&"regeneracao", "Regeneração", &"passive", ["Cura Lenta {adjf}", "Regeneração {adjf}"], {"affinity": ["sangue_reptil"], "habit": "heal", "stat": "hp_regen", "base": 0.5, "per_tier": 0.3})
	_skill(&"golpe_ardente", "Golpe ardente", &"spell", ["Sopro {adj}", "Chama {adjf}"], {"affinity": ["marca_arcana"], "habit": "cast", "effect": "fogo", "magnitude": 14, "magnitude_tier": 6})
	_skill(&"toque_curativo", "Toque curativo", &"spell", ["Toque {adj}", "Bênção {adjf}"], {"habit": "heal", "effect": "cura", "magnitude": 12, "magnitude_tier": 6, "range": "touch"})
	_skill(&"barreira", "Barreira", &"spell", ["Barreira {adjf}", "Égide {adjf}"], {"habit": "hurt", "effect": "escudo", "magnitude": 8, "magnitude_tier": 3, "duration": 2, "range": "self"})
	_skill(&"furia", "Fúria", &"spell", ["Fúria {adjf}", "Brio {adj}"], {"affinity": ["felino", "musculatura_densa"], "habit": "melee", "effect": "forca", "magnitude": 6, "magnitude_tier": 3, "duration": 2, "range": "self"})
