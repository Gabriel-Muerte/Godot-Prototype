extends SceneTree
## Gera o conteúdo inicial em res://content. Depois edite os .tres no Inspector.
## Só cria arquivos que faltam (nunca sobrescreve edições): godot --headless -s res://tools/build_content.gd

func _init() -> void:
	var r1 := BodyPartDef.new()
	r1.display_name = "Torso comum"
	r1.slot = &"torso"
	r1.visual_layer = &"torso"
	r1.z_order = 1
	r1.tags.assign([])
	r1.modifiers.assign([])
	_save(r1, "body_parts", &"torso_comum")
	var r2 := BodyPartDef.new()
	r2.display_name = "Torso robusto"
	r2.slot = &"torso"
	r2.visual_layer = &"torso_largo"
	r2.z_order = 1
	r2.tags.assign([])
	r2.modifiers.assign([_m(&"max_hp", 15, 0, &""), _m(&"speed", -1, 0, &"")])
	_save(r2, "body_parts", &"torso_robusto")
	var r3 := BodyPartDef.new()
	r3.display_name = "Torso esguio"
	r3.slot = &"torso"
	r3.visual_layer = &"torso_fino"
	r3.z_order = 1
	r3.tags.assign([])
	r3.modifiers.assign([_m(&"speed", 1, 0, &"")])
	_save(r3, "body_parts", &"torso_esguio")
	var r4 := BodyPartDef.new()
	r4.display_name = "Pernas humanas"
	r4.slot = &"pernas"
	r4.visual_layer = &"pernas"
	r4.z_order = 0
	r4.tags.assign([])
	r4.modifiers.assign([])
	_save(r4, "body_parts", &"pernas_humanas")
	var r5 := BodyPartDef.new()
	r5.display_name = "Pernas digitígradas"
	r5.slot = &"pernas"
	r5.visual_layer = &"pernas_digi"
	r5.z_order = 0
	r5.tags.assign([])
	r5.modifiers.assign([_m(&"speed", 3, 0, &"")])
	_save(r5, "body_parts", &"pernas_digitigradas")
	var r6 := BodyPartDef.new()
	r6.display_name = "Cabelo curto"
	r6.slot = &"cabelo"
	r6.visual_layer = &"cabelo_curto"
	r6.z_order = 5
	r6.tags.assign([])
	r6.modifiers.assign([])
	_save(r6, "body_parts", &"cabelo_curto")
	var r7 := BodyPartDef.new()
	r7.display_name = "Cabelo longo"
	r7.slot = &"cabelo"
	r7.visual_layer = &"cabelo_longo"
	r7.z_order = 5
	r7.tags.assign([])
	r7.modifiers.assign([])
	_save(r7, "body_parts", &"cabelo_longo")
	var r8 := BodyPartDef.new()
	r8.display_name = "Tranças"
	r8.slot = &"cabelo"
	r8.visual_layer = &"cabelo_trancas"
	r8.z_order = 5
	r8.tags.assign([])
	r8.modifiers.assign([])
	_save(r8, "body_parts", &"cabelo_trancas")
	var r9 := BodyPartDef.new()
	r9.display_name = "Cabeça raspada"
	r9.slot = &"cabelo"
	r9.visual_layer = &""
	r9.z_order = 0
	r9.tags.assign([])
	r9.modifiers.assign([])
	_save(r9, "body_parts", &"cabelo_raspado")
	var r10 := BodyPartDef.new()
	r10.display_name = "Olhos comuns"
	r10.slot = &"olhos"
	r10.visual_layer = &"olhos"
	r10.z_order = 3
	r10.tags.assign([])
	r10.modifiers.assign([])
	_save(r10, "body_parts", &"olhos_comuns")
	var r11 := BodyPartDef.new()
	r11.display_name = "Olhos em fenda"
	r11.slot = &"olhos"
	r11.visual_layer = &"olhos_fenda"
	r11.z_order = 3
	r11.tags.assign(["visao_agucada"])
	r11.modifiers.assign([])
	_save(r11, "body_parts", &"olhos_fenda")
	var r12 := BodyPartDef.new()
	r12.display_name = "Orelhas arredondadas"
	r12.slot = &"orelhas"
	r12.visual_layer = &"orelhas"
	r12.z_order = 4
	r12.tags.assign([])
	r12.modifiers.assign([])
	_save(r12, "body_parts", &"orelhas_humanas")
	var r13 := BodyPartDef.new()
	r13.display_name = "Orelhas pontudas"
	r13.slot = &"orelhas"
	r13.visual_layer = &"orelhas_elficas"
	r13.z_order = 4
	r13.tags.assign([])
	r13.modifiers.assign([_m(&"max_mana", 10, 0, &"")])
	_save(r13, "body_parts", &"orelhas_elficas")
	var r14 := BodyPartDef.new()
	r14.display_name = "Orelhas felinas"
	r14.slot = &"orelhas"
	r14.visual_layer = &"orelhas_felinas"
	r14.z_order = 6
	r14.tags.assign([])
	r14.modifiers.assign([])
	_save(r14, "body_parts", &"orelhas_felinas")
	var r15 := BodyPartDef.new()
	r15.display_name = "Pele lisa"
	r15.slot = &"pele"
	r15.visual_layer = &""
	r15.z_order = 0
	r15.tags.assign([])
	r15.modifiers.assign([])
	_save(r15, "body_parts", &"pele_lisa")
	var r16 := BodyPartDef.new()
	r16.display_name = "Escamas"
	r16.slot = &"pele"
	r16.visual_layer = &"escamas"
	r16.z_order = 2
	r16.tags.assign(["escamoso"])
	r16.modifiers.assign([_m(&"armor", 2, 0, &"")])
	_save(r16, "body_parts", &"pele_escamas")
	var r17 := BodyPartDef.new()
	r17.display_name = "Cauda felina"
	r17.slot = &"cauda"
	r17.visual_layer = &"cauda_felina"
	r17.z_order = -1
	r17.tags.assign([])
	r17.modifiers.assign([_m(&"speed", 1, 0, &"")])
	_save(r17, "body_parts", &"cauda_felina")
	var r18 := BodyPartDef.new()
	r18.display_name = "Cauda reptiliana"
	r18.slot = &"cauda"
	r18.visual_layer = &"cauda_reptil"
	r18.z_order = -1
	r18.tags.assign([])
	r18.modifiers.assign([_m(&"max_hp", 5, 0, &"")])
	_save(r18, "body_parts", &"cauda_reptil")
	var r19 := BodyPartDef.new()
	r19.display_name = "Chifres curtos"
	r19.slot = &"chifres"
	r19.visual_layer = &"chifres"
	r19.z_order = 7
	r19.tags.assign([])
	r19.modifiers.assign([])
	_save(r19, "body_parts", &"chifres_curtos")
	var r20 := BodyPartDef.new()
	r20.display_name = "Chifres curvos"
	r20.slot = &"chifres"
	r20.visual_layer = &"chifres_curvos"
	r20.z_order = 7
	r20.tags.assign([])
	r20.modifiers.assign([_m(&"charisma", -1, 0, &""), _m(&"strength", 1, 0, &"")])
	_save(r20, "body_parts", &"chifres_curvos")
	var r21 := BodyPartDef.new()
	r21.display_name = "Asas emplumadas"
	r21.slot = &"asas"
	r21.visual_layer = &"asas_penas"
	r21.z_order = -2
	r21.tags.assign(["alado"])
	r21.modifiers.assign([])
	_save(r21, "body_parts", &"asas_emplumadas")
	var r22 := BodyPartDef.new()
	r22.display_name = "Asas membranosas"
	r22.slot = &"asas"
	r22.visual_layer = &"asas_membrana"
	r22.z_order = -2
	r22.tags.assign(["alado"])
	r22.modifiers.assign([])
	_save(r22, "body_parts", &"asas_membrana")
	var r23 := MutationDef.new()
	r23.display_name = "Traços felinos"
	r23.part_overrides = {&"orelhas": &"orelhas_felinas", &"cauda": &"cauda_felina", &"olhos": &"olhos_fenda"}
	r23.grants_tags.assign(["felino"])
	r23.heritable = true
	r23.inherit_chance = 0.4
	r23.modifiers.assign([_m(&"speed", 2, 0, &"")])
	_save(r23, "mutations", &"tracos_felinos")
	var r24 := MutationDef.new()
	r24.display_name = "Sangue reptiliano"
	r24.part_overrides = {&"pele": &"pele_escamas", &"cauda": &"cauda_reptil"}
	r24.conflicts_with.assign(["tracos_felinos"])
	r24.heritable = true
	r24.inherit_chance = 0.5
	_save(r24, "mutations", &"sangue_reptil")
	var r25 := MutationDef.new()
	r25.display_name = "Asas arcanas"
	r25.part_overrides = {&"asas": &"asas_membrana"}
	r25.modifiers.assign([_m(&"speed", 2, 0, &"")])
	_save(r25, "mutations", &"asas_arcanas")
	var r26 := MutationDef.new()
	r26.display_name = "Marca arcana"
	r26.heritable = true
	r26.inherit_chance = 0.35
	r26.modifiers.assign([_m(&"max_mana", 30, 0, &"")])
	_save(r26, "mutations", &"marca_arcana")
	var r27 := MutationDef.new()
	r27.display_name = "Musculatura densa"
	r27.modifiers.assign([_m(&"strength", 4, 0, &""), _m(&"max_hp", 10, 0, &"")])
	_save(r27, "mutations", &"musculatura_densa")
	var r28 := GeneDef.new()
	r28.display_name = "g_torso"
	r28.target = "part:torso"
	r28.alleles = {"torso_comum": 0.6, "torso_robusto": 0.5, "torso_esguio": 0.5}
	r28.kind = 0
	r28.weights = {}
	r28.mutation_chance = 0.02
	_save(r28, "genes", &"g_torso")
	var r29 := GeneDef.new()
	r29.display_name = "g_pernas"
	r29.target = "part:pernas"
	r29.alleles = {"pernas_humanas": 0.9, "pernas_digitigradas": 0.3}
	r29.kind = 0
	r29.weights = {"pernas_humanas": 9}
	r29.mutation_chance = 0.02
	_save(r29, "genes", &"g_pernas")
	var r30 := GeneDef.new()
	r30.display_name = "g_cabelo"
	r30.target = "part:cabelo"
	r30.alleles = {"cabelo_curto": 0.6, "cabelo_longo": 0.5, "cabelo_trancas": 0.5, "cabelo_raspado": 0.2}
	r30.kind = 0
	r30.weights = {}
	r30.mutation_chance = 0.02
	_save(r30, "genes", &"g_cabelo")
	var r31 := GeneDef.new()
	r31.display_name = "g_olhos"
	r31.target = "part:olhos"
	r31.alleles = {"olhos_comuns": 0.9, "olhos_fenda": 0.4}
	r31.kind = 0
	r31.weights = {"olhos_comuns": 8}
	r31.mutation_chance = 0.02
	_save(r31, "genes", &"g_olhos")
	var r32 := GeneDef.new()
	r32.display_name = "g_orelhas"
	r32.target = "part:orelhas"
	r32.alleles = {"orelhas_humanas": 0.8, "orelhas_elficas": 0.5, "orelhas_felinas": 0.3}
	r32.kind = 0
	r32.weights = {"orelhas_humanas": 7, "orelhas_elficas": 2}
	r32.mutation_chance = 0.02
	_save(r32, "genes", &"g_orelhas")
	var r33 := GeneDef.new()
	r33.display_name = "g_pele"
	r33.target = "part:pele"
	r33.alleles = {"pele_lisa": 0.9, "pele_escamas": 0.3}
	r33.kind = 0
	r33.weights = {"pele_lisa": 9}
	r33.mutation_chance = 0.02
	_save(r33, "genes", &"g_pele")
	var r34 := GeneDef.new()
	r34.display_name = "g_cauda"
	r34.target = "part:cauda"
	r34.alleles = {"nenhum": 0.8, "cauda_felina": 0.5, "cauda_reptil": 0.4}
	r34.kind = 0
	r34.weights = {"nenhum": 10}
	r34.mutation_chance = 0.02
	_save(r34, "genes", &"g_cauda")
	var r35 := GeneDef.new()
	r35.display_name = "g_chifres"
	r35.target = "part:chifres"
	r35.alleles = {"nenhum": 0.8, "chifres_curtos": 0.5, "chifres_curvos": 0.4}
	r35.kind = 0
	r35.weights = {"nenhum": 12}
	r35.mutation_chance = 0.02
	_save(r35, "genes", &"g_chifres")
	var r36 := GeneDef.new()
	r36.display_name = "g_asas"
	r36.target = "part:asas"
	r36.alleles = {"nenhum": 0.9, "asas_emplumadas": 0.3}
	r36.kind = 0
	r36.weights = {"nenhum": 20}
	r36.mutation_chance = 0.02
	_save(r36, "genes", &"g_asas")
	var r37 := GeneDef.new()
	r37.display_name = "g_skin"
	r37.target = "color:skin"
	r37.alleles = {"clara": 0.3, "bronzeada": 0.5, "morena": 0.6, "negra": 0.7, "oliva": 0.5, "azulada": 0.2}
	r37.kind = 2
	r37.weights = {"azulada": 0.2}
	r37.mutation_chance = 0.01
	_save(r37, "genes", &"g_skin")
	var r38 := GeneDef.new()
	r38.display_name = "g_hair"
	r38.target = "color:hair"
	r38.alleles = {"preto": 0.9, "castanho": 0.7, "loiro": 0.3, "ruivo": 0.3, "branco": 0.2, "azul": 0.1}
	r38.kind = 2
	r38.weights = {"branco": 0.3, "azul": 0.2}
	r38.mutation_chance = 0.02
	_save(r38, "genes", &"g_hair")
	var r39 := GeneDef.new()
	r39.display_name = "g_eyes"
	r39.target = "color:eyes"
	r39.alleles = {"castanho": 0.9, "verde": 0.5, "azul": 0.3, "cinza": 0.4, "dourado": 0.2, "vermelho": 0.1}
	r39.kind = 2
	r39.weights = {"dourado": 0.2, "vermelho": 0.1}
	r39.mutation_chance = 0.02
	_save(r39, "genes", &"g_eyes")
	var r40 := GeneDef.new()
	r40.display_name = "g_height"
	r40.target = "value:height"
	r40.alleles = {}
	r40.kind = 1
	r40.weights = {}
	r40.min_value = 140.0
	r40.max_value = 215.0
	r40.default_value = 170.0
	r40.variation = 3.0
	r40.mutation_chance = 0.02
	_save(r40, "genes", &"g_height")
	var r41 := GeneDef.new()
	r41.display_name = "g_build"
	r41.target = "value:build"
	r41.alleles = {}
	r41.kind = 1
	r41.weights = {}
	r41.min_value = 0.0
	r41.max_value = 1.0
	r41.default_value = 0.5
	r41.variation = 0.05
	r41.mutation_chance = 0.02
	_save(r41, "genes", &"g_build")
	var r42 := ItemDef.new()
	r42.display_name = "Faca"
	r42.category = &"weapon"
	r42.tags.assign(["blade", "melee"])
	r42.base_stats = {"damage": 8, "speed": 12}
	r42.mod_slots.assign(["lamina", "cabo"])
	r42.value = 15
	r42.visual_layer = &"faca"
	_save(r42, "items", &"faca")
	var r43 := ItemDef.new()
	r43.display_name = "Pistola"
	r43.category = &"weapon"
	r43.tags.assign(["gun", "pistol"])
	r43.base_stats = {"damage": 14, "range": 20, "noise": 10, "ammo": 8}
	r43.mod_slots.assign(["cano", "boca", "mira", "pente"])
	r43.value = 40
	r43.visual_layer = &"pistola"
	_save(r43, "items", &"pistola")
	var r44 := ItemDef.new()
	r44.display_name = "Rifle"
	r44.category = &"weapon"
	r44.tags.assign(["gun", "rifle"])
	r44.base_stats = {"damage": 28, "range": 60, "noise": 14, "ammo": 5}
	r44.mod_slots.assign(["cano", "boca", "mira", "pente"])
	r44.value = 80
	r44.visual_layer = &"rifle"
	_save(r44, "items", &"rifle")
	var r45 := ItemDef.new()
	r45.display_name = "Jaqueta de couro"
	r45.category = &"armor"
	r45.tags.assign(["leather"])
	r45.base_stats = {"armor": 3}
	r45.mod_slots.assign(["forro", "placa"])
	r45.value = 25
	r45.visual_layer = &"jaqueta"
	_save(r45, "items", &"jaqueta")
	var r46 := ItemDef.new()
	r46.display_name = "Flor do deserto"
	r46.category = &"gift"
	r46.value = 16
	_save(r46, "items", &"flor")
	var r47 := ItemDef.new()
	r47.display_name = "Soro felino"
	r47.category = &"consumable"
	r47.grants_mutation = &"tracos_felinos"
	r47.value = 30
	_save(r47, "items", &"soro_felino")
	var r48 := ModDef.new()
	r48.display_name = "Cano longo"
	r48.slot = &"cano"
	r48.material_cost = 10
	r48.name_prefix = "longa"
	r48.visual_layer = &"cano_longo"
	r48.required_tags.assign(["gun"])
	r48.modifiers.assign([_m(&"range", 0.4, 1, &""), _m(&"damage", 0.1, 1, &"")])
	_save(r48, "mods", &"cano_longo")
	var r49 := ModDef.new()
	r49.display_name = "Cano curto"
	r49.slot = &"cano"
	r49.material_cost = 8
	r49.name_prefix = "compacta"
	r49.visual_layer = &"cano_curto"
	r49.required_tags.assign(["pistol"])
	r49.adds_tags.assign(["curto"])
	r49.modifiers.assign([_m(&"range", -0.3, 1, &""), _m(&"noise", 2, 0, &"")])
	_save(r49, "mods", &"cano_curto")
	var r50 := ModDef.new()
	r50.display_name = "Silenciador"
	r50.slot = &"boca"
	r50.material_cost = 15
	r50.name_prefix = "silenciosa"
	r50.visual_layer = &"silenciador"
	r50.required_tags.assign(["gun"])
	r50.forbidden_tags.assign(["curto"])
	r50.modifiers.assign([_m(&"noise", -0.7, 1, &""), _m(&"damage", -0.05, 1, &"")])
	_save(r50, "mods", &"silenciador")
	var r51 := ModDef.new()
	r51.display_name = "Mira óptica"
	r51.slot = &"mira"
	r51.material_cost = 12
	r51.name_prefix = "com mira"
	r51.visual_layer = &"mira_optica"
	r51.required_tags.assign(["gun"])
	r51.modifiers.assign([_m(&"range", 15, 0, &"optica")])
	_save(r51, "mods", &"mira_optica")
	var r52 := ModDef.new()
	r52.display_name = "Pente estendido"
	r52.slot = &"pente"
	r52.material_cost = 9
	r52.name_prefix = "estendida"
	r52.visual_layer = &"pente_estendido"
	r52.required_tags.assign(["gun"])
	r52.modifiers.assign([_m(&"ammo", 6, 0, &"")])
	_save(r52, "mods", &"pente_estendido")
	var r53 := ModDef.new()
	r53.display_name = "Lâmina serrilhada"
	r53.slot = &"lamina"
	r53.material_cost = 8
	r53.name_prefix = "serrilhada"
	r53.visual_layer = &"lamina_serrilhada"
	r53.required_tags.assign(["blade"])
	r53.modifiers.assign([_m(&"damage", 4, 0, &"")])
	_save(r53, "mods", &"lamina_serrilhada")
	var r54 := ModDef.new()
	r54.display_name = "Lâmina flamejante"
	r54.slot = &"lamina"
	r54.material_cost = 20
	r54.name_prefix = "flamejante"
	r54.visual_layer = &"lamina_flamejante"
	r54.required_tags.assign(["blade"])
	r54.requires_mods.assign(["cabo_isolado"])
	r54.adds_tags.assign(["fogo"])
	r54.modifiers.assign([_m(&"damage", 0.5, 1, &"")])
	_save(r54, "mods", &"lamina_flamejante")
	var r55 := ModDef.new()
	r55.display_name = "Cabo isolado"
	r55.slot = &"cabo"
	r55.material_cost = 6
	r55.name_prefix = "isolada"
	r55.visual_layer = &"cabo_isolado"
	r55.required_tags.assign(["melee"])
	r55.modifiers.assign([_m(&"speed", 1, 0, &"")])
	_save(r55, "mods", &"cabo_isolado")
	var r56 := ModDef.new()
	r56.display_name = "Placa de aço"
	r56.slot = &"placa"
	r56.material_cost = 18
	r56.name_prefix = "blindada"
	r56.visual_layer = &"placa_aco"
	r56.required_tags.assign(["leather"])
	r56.modifiers.assign([_m(&"armor", 5, 0, &"")])
	_save(r56, "mods", &"placa_aco")
	var r57 := ModDef.new()
	r57.display_name = "Forro acolchoado"
	r57.slot = &"forro"
	r57.material_cost = 7
	r57.name_prefix = "acolchoada"
	r57.visual_layer = &"forro_acolchoado"
	r57.required_tags.assign(["leather"])
	r57.modifiers.assign([_m(&"armor", 0.25, 1, &"")])
	_save(r57, "mods", &"forro_acolchoado")
	var r58 := SpellEffectDef.new()
	r58.display_name = "Fogo"
	r58.school = &"destruicao"
	r58.handler = &"damage"
	r58.param = &""
	r58.base_cost = 1.2
	r58.min_magnitude = 5
	r58.max_magnitude = 60
	r58.max_duration = 1
	r58.max_area = 10
	_save(r58, "effects", &"fogo")
	var r59 := SpellEffectDef.new()
	r59.display_name = "Cura"
	r59.school = &"restauracao"
	r59.handler = &"heal"
	r59.param = &""
	r59.base_cost = 1.0
	r59.min_magnitude = 5
	r59.max_magnitude = 60
	r59.max_duration = 1
	r59.max_area = 5
	_save(r59, "effects", &"cura")
	var r60 := SpellEffectDef.new()
	r60.display_name = "Força"
	r60.school = &"alteracao"
	r60.handler = &"buff"
	r60.param = &"strength"
	r60.base_cost = 1.0
	r60.min_magnitude = 1
	r60.max_magnitude = 20
	r60.max_duration = 24
	r60.max_area = 0
	_save(r60, "effects", &"forca")
	var r61 := SpellEffectDef.new()
	r61.display_name = "Escudo"
	r61.school = &"alteracao"
	r61.handler = &"buff"
	r61.param = &"armor"
	r61.base_cost = 1.5
	r61.min_magnitude = 1
	r61.max_magnitude = 20
	r61.max_duration = 24
	r61.max_area = 0
	_save(r61, "effects", &"escudo")
	var r62 := SpellEffectDef.new()
	r62.display_name = "Encanto"
	r62.school = &"ilusao"
	r62.handler = &"buff"
	r62.param = &"charisma"
	r62.base_cost = 1.2
	r62.min_magnitude = 1
	r62.max_magnitude = 20
	r62.max_duration = 12
	r62.max_area = 0
	_save(r62, "effects", &"encanto")
	var r63 := SpellEffectDef.new()
	r63.display_name = "Metamorfose felina"
	r63.school = &"alteracao"
	r63.handler = &"mutate"
	r63.param = &"tracos_felinos"
	r63.base_cost = 60.0
	r63.min_magnitude = 1
	r63.max_magnitude = 1
	r63.max_duration = 1
	r63.max_area = 0
	_save(r63, "effects", &"metamorfose_felina")
	var r64 := BuildingDef.new()
	r64.display_name = "Abrigo"
	r64.size = Vector2i(2, 2)
	r64.material_cost = 20
	r64.symbol = "A"
	r64.beds = 2
	r64.restores = {"descanso": 8.0}
	r64.capacity = 2
	_save(r64, "buildings", &"abrigo")
	var r65 := BuildingDef.new()
	r65.display_name = "Cozinha"
	r65.size = Vector2i(2, 1)
	r65.material_cost = 15
	r65.symbol = "C"
	r65.restores = {"fome": 10.0}
	r65.capacity = 4
	_save(r65, "buildings", &"cozinha")
	var r66 := BuildingDef.new()
	r66.display_name = "Praça"
	r66.size = Vector2i(3, 3)
	r66.material_cost = 25
	r66.symbol = "P"
	r66.restores = {"social": 6.0}
	r66.capacity = 8
	_save(r66, "buildings", &"praca")
	var r67 := BuildingDef.new()
	r67.display_name = "Oficina"
	r67.size = Vector2i(2, 2)
	r67.material_cost = 30
	r67.symbol = "O"
	r67.produces = {"materials": 8}
	_save(r67, "buildings", &"oficina")
	var r68 := NeedDef.new()
	r68.display_name = "Fome"
	r68.decay_per_hour = 3.0
	_save(r68, "needs", &"fome")
	var r69 := NeedDef.new()
	r69.display_name = "Descanso"
	r69.decay_per_hour = 2.5
	_save(r69, "needs", &"descanso")
	var r70 := NeedDef.new()
	r70.display_name = "Social"
	r70.decay_per_hour = 1.5
	_save(r70, "needs", &"social")
	var r71 := DialogueLineDef.new()
	r71.display_name = "oi_frio"
	r71.text = "O que você quer?"
	r71.max_disposition = -11
	_save(r71, "dialogue", &"oi_frio")
	var r72 := DialogueLineDef.new()
	r72.display_name = "oi"
	r72.text = "Dia difícil por essas bandas, não?"
	_save(r72, "dialogue", &"oi")
	var r73 := DialogueLineDef.new()
	r73.display_name = "apresentacao"
	r73.text = "Não te conheço. Sou {npc}."
	r73.priority = 5
	r73.once = true
	r73.disposition_delta = 1
	_save(r73, "dialogue", &"apresentacao")
	var r74 := DialogueLineDef.new()
	r74.display_name = "amigavel"
	r74.text = "Bom te ver de novo, {player}."
	r74.min_disposition = 25
	r74.priority = 2
	_save(r74, "dialogue", &"amigavel")
	var r75 := DialogueLineDef.new()
	r75.display_name = "presente"
	r75.text = "Ainda guardo o que você me deu."
	r75.required_memory = &"presente"
	r75.priority = 3
	r75.once = true
	r75.disposition_delta = 3
	_save(r75, "dialogue", &"presente")
	var r76 := DialogueLineDef.new()
	r76.display_name = "magoa"
	r76.text = "Não esqueci o que você fez."
	r76.required_memory = &"agressao"
	r76.priority = 8
	r76.max_disposition = 20
	_save(r76, "dialogue", &"magoa")
	var r77 := DialogueLineDef.new()
	r77.display_name = "convite"
	r77.text = "Essa sua base... tem lugar para mais um?"
	r77.min_disposition = 40
	r77.priority = 4
	r77.forbidden_flags.assign(["convidou"])
	r77.set_flags.assign(["convidou"])
	_save(r77, "dialogue", &"convite")
	var r78 := DialogueLineDef.new()
	r78.display_name = "afeto"
	r78.text = "Gosto quando você aparece, {player}."
	r78.required_flags.assign(["romance"])
	r78.priority = 6
	_save(r78, "dialogue", &"afeto")
	var r79 := ArchetypeDef.new()
	r79.display_name = "Andarilho"
	r79.names = PackedStringArray(["Ícaro", "Nara", "Bento", "Lia", "Teo", "Iara"])
	r79.item_pool.assign(["faca", "pistola", "jaqueta"])
	r79.mutation_pool.assign(["tracos_felinos", "musculatura_densa"])
	r79.personality = "Cauteloso, fala pouco, valoriza quem cumpre a palavra."
	_save(r79, "archetypes", &"andarilho")
	var r80 := ArchetypeDef.new()
	r80.display_name = "Mercador"
	r80.names = PackedStringArray(["Damião", "Zuleica", "Otto", "Perla", "Caio"])
	r80.item_pool.assign(["pistola", "jaqueta"])
	r80.min_disposition = 0
	r80.max_disposition = 30
	r80.personality = "Falante e negociante, sempre atrás de uma vantagem."
	_save(r80, "archetypes", &"mercador")
	var r81 := ArchetypeDef.new()
	r81.display_name = "Arcanista"
	r81.names = PackedStringArray(["Morgana", "Elias", "Sefira", "Aldo", "Ysolde"])
	r81.item_pool.assign(["faca"])
	r81.spell_effect_pool.assign(["fogo", "cura", "escudo", "encanto", "forca"])
	r81.spell_chance = 1.0
	r81.mutation_pool.assign(["marca_arcana", "asas_arcanas", "sangue_reptil"])
	r81.mutation_chance = 0.5
	r81.personality = "Curioso e excêntrico, obcecado por magia."
	_save(r81, "archetypes", &"arcanista")
	var r82 := ArchetypeDef.new()
	r82.display_name = "Guarda"
	r82.names = PackedStringArray(["Rocha", "Vera", "Dario", "Ubirajara", "Inês"])
	r82.item_pool.assign(["rifle", "pistola", "jaqueta"])
	r82.mutation_pool.assign(["musculatura_densa"])
	r82.min_disposition = -20
	r82.max_disposition = 10
	r82.personality = "Direto, desconfiado e leal aos seus."
	_save(r82, "archetypes", &"guarda")
	print("Conteúdo gerado.")
	quit()

func _m(stat: StringName, value: float, op: int, group: StringName) -> StatModifier:
	var m := StatModifier.new()
	m.stat = stat
	m.value = value
	m.op = op as StatModifier.Op
	m.stack_group = group
	return m

func _save(res: GameDef, folder: String, id: StringName) -> void:
	res.id = id
	DirAccess.make_dir_recursive_absolute("res://content/" + folder)
	var path := "res://content/%s/%s.tres" % [folder, id]
	if FileAccess.file_exists(path):
		return
	var error := ResourceSaver.save(res, path)
	assert(error == OK)
