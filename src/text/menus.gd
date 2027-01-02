class_name Menus extends RefCounted
## Descreve o menu atual como dados. Não altera o jogo: cada botão é um comando de texto.
## {title, intro, nav: [opção], sections: [{title, note, options: [opção]}], input?, grid?}
## opção = {label, cmd, hint, reason}  (reason != "" deixa o botão desativado)

const NAV := [["", "Base"], ["pessoas", "Pessoas"], ["inventario", "Inventário"], ["magias", "Magias"],
	["construir", "Construir"], ["moradores", "Moradores"], ["personagem", "Personagem"], ["viajar", "Viajar"],
	["explorar", "Explorar"], ["animais", "Animais"], ["plantas", "Plantas"], ["evoluir", "Evoluir"]]
const LOCK_REASON := "Salve ou cancele a magia primeiro."

static func opt(label: String, cmd: String, hint := "", reason := "") -> Dictionary:
	return {"label": label, "cmd": cmd, "hint": hint, "reason": reason}

static func section(title: String, options: Array, note := "") -> Dictionary:
	return {"title": title, "options": options, "note": note}

static func _menu(title: String, intro: String, sections: Array) -> Dictionary:
	return {"title": title, "intro": intro, "sections": sections, "nav": []}

static func build(c: Commands) -> Dictionary:
	if c.creating:
		return _creation(c)
	# Em combate o menu é só de combate: nada de navegar pelo resto do jogo
	if c.world.combat != null:
		return _combat(c)
	var menu: Dictionary
	if c.builder:
		menu = _spell_builder(c)
	else:
		match c.page:
			"pessoas": menu = _people(c)
			"npc": menu = _npc(c)
			"inventario": menu = _inventory(c)
			"item": menu = _item(c)
			"magias": menu = _spells(c)
			"lancar": menu = _cast(c)
			"construir": menu = _construction(c)
			"moradores": menu = _residents(c)
			"personagem": menu = _character(c)
			"viajar": menu = _travel(c)
			"esperar": menu = _wait(c)
			"explorar": menu = _explore(c)
			"animais": menu = _animals(c)
			"plantas": menu = _plants(c)
			"evoluir": menu = _grow(c)
			_: menu = _home(c)
	if c.world.rules.survival and c.page == "" and not c.builder:
		menu.sections.push_front(_survival(c))
	for entry: Array in NAV:
		var label: String = entry[1]
		if entry[0] == "":
			label = "Menu da base" if c.at_base() else "Local"
		var item := opt(label, ("menu " + entry[0]).strip_edges(), "", LOCK_REASON if c.builder else "")
		item.selected = not c.builder and c.page == entry[0]
		menu.nav.append(item)
	return menu

static func _survival(c: Commands) -> Dictionary:
	var w := c.world
	var options: Array = [
		opt("Beber água", "beber", "Poço na base, ou áreas com água.", w.drink_block()),
		opt("Dormir 8 h", "dormir", "Um abrigo na base recupera toda a energia."),
	]
	for i in w.player.inventory.size():
		var item := w.player.inventory[i]
		var def := c.db.item(item.def_id)
		if def.category in [&"food", &"fruit"] and def.heal_amount > 0:
			options.append(opt("Comer %s x%d" % [item.full_name(c.db), item.qty], "usar %d" % (i + 1), "",
				"Tóxica." if float(item.data.get("toxicity", 0.0)) > 0.5 else ""))
	return section("Sobrevivência", options, "Fome ou sede zeradas tiram vida; exausto, você bate mais fraco e não recupera mana.")

static func status_line(c: Commands) -> String:
	if c.creating:
		return "Criação de personagem"
	var p := c.world.player
	var db := c.db
	var world_text := " · Mundo perdido %d%%" % int(c.world.decay_level * 100.0) if c.world.rules.decay else ""
	return "%s (nv %d) · Dia %d, %02d:00 · %s · Vida %d/%d · Mana %d/%d · Materiais %d%s" % [p.name, p.level, c.world.day(), int(c.world.hours) % 24,
		"Na base" if c.at_base() else "Fora da base", p.hp(db), p.stat(&"max_hp", db), p.mana(db), p.stat(&"max_mana", db), c.world.materials,
		world_text + (" · ⚔ EM COMBATE" if c.world.combat != null else "")]

## Cada principal seguido dos seus subatributos.
static func _train_order() -> Array:
	var out: Array = []
	for primary: StringName in Attributes.TREE:
		out.append(String(primary))
		for key: StringName in Attributes.TREE[primary]:
			out.append(String(key))
	return out

static func _train_label(stat: String) -> String:
	var primary := Attributes.parent_of(StringName(stat))
	if primary == &"":
		return "%s (todos os subs)" % Attributes.label(StringName(stat))
	return "%s › %s" % [Attributes.PRIMARY_NAMES[primary], Attributes.label(StringName(stat))]

static func _stats_text(a: Actor, db: ContentDB) -> String:
	var out: PackedStringArray = []
	for s in ["physical", "mental", "social", "max_hp", "max_mana", "armor", "strength", "speed"]:
		out.append("%s %d" % [Describe.label(Describe.STATS, s), a.stat(StringName(s), db)])
	return " · ".join(out)

# ---------------------------------------------------------------- criação

static func _creation(c: Commands) -> Dictionary:
	match c.page:
		"slot": return _creation_slot(c)
		"mutacoes": return _creation_mutations(c)
	var p := c.world.player
	var db := c.db
	var editor := BodyEditor.new(p, db)
	var parts: Array = []
	var slots: Array = Describe.SLOTS.keys().map(func(s: String) -> StringName: return StringName(s))
	var known := editor.all_slots()
	slots = slots.filter(func(s: StringName) -> bool: return known.has(s))
	slots.append_array(known.filter(func(s: StringName) -> bool: return not slots.has(s)))  # slots de mods
	for slot: StringName in slots:
		var def := db.part(p.body.effective_part(slot, db))
		var forced: bool = p.body.effective_part(slot, db) != p.body.parts.get(slot, &"")
		var hint := "Nada aqui." if def == null else Describe.part(db, def)
		if forced:
			hint = "(imposto por uma mutação)\n" + hint
		parts.append(opt("%s: %s" % [Describe.label(Describe.SLOTS, slot), def.display_name if def else "nenhum"], "menu slot " + slot, hint))
	var looks: Array = []
	for g: GeneDef in db.all(&"GeneDef"):
		if g.target.begins_with("color:"):
			var channel := g.target.get_slice(":", 1)
			var colors: Array = g.alleles.keys()
			var current: String = p.body.colors.get(channel, colors[0])
			var next: String = colors[(colors.find(current) + 1) % colors.size()]
			looks.append(opt("%s: %s" % [Describe.label(Describe.CHANNELS, channel), current], "cor %s %s" % [channel, next], "Clique para trocar. Só aparência."))
	var height := roundi(p.body.values.get("height", 170.0))
	var build: float = p.body.values.get("build", 0.5)
	for step: int in [-5, 5]:
		looks.append(opt("Altura %+d cm (atual %d)" % [step, height], "medida height %d" % clampi(height + step, 140, 215), "Só aparência."))
	for step: float in [-0.1, 0.1]:
		looks.append(opt("Porte %+.1f (atual %.1f)" % [step, build], "medida build %.2f" % clampf(build + step, 0.0, 1.0), "Só aparência."))
	var names: PackedStringArray = []
	for id in p.body.mutations:
		names.append(db.mutation(id).display_name)
	var tags := p.body.tags(db)
	var summary := "Seus atributos agora: %s" % _stats_text(p, db)
	if Describe.unlocks(db, tags):
		summary += "\nSeu corpo libera: " + Describe.unlocks(db, tags)
	if Describe.blocks(db, tags):
		summary += "\nSeu corpo bloqueia: " + Describe.blocks(db, tags)
	var menu := _menu("Criação de personagem",
		"1) Dê um nome e uma idade. 2) Escolha as partes do corpo. 3) Se quiser, escolha mutações. 4) Confirme.\n"
		+ "Partes e mutações mudam atributos e podem liberar ou bloquear magias e equipamentos. Seus filhos podem herdá-las.\n\n" + summary, [
		section("Quem é você", [
			opt("Idade -1 (atual %d)" % int(p.age), "idade %d" % (int(p.age) - 1), "", "" if int(p.age) > 18 else "Mínimo 18."),
			opt("Idade +1", "idade %d" % (int(p.age) + 1), "", "" if int(p.age) < 90 else "Máximo 90."),
			opt("Corpo aleatório", "aleatorio", "Sorteia todas as peças e cores. Mutações escolhidas saem."),
		], "Nome atual: " + p.name),
		section("Partes do corpo", parts, "Clique numa parte para ver todas as opções."),
		section("Mutações", [opt("Escolher mutações", "menu mutacoes", "Ativas: " + (", ".join(names) if names else "nenhuma"))]),
		section("Aparência", looks),
		section("Terminar", [opt("Confirmar e começar", "confirmar", "Depois disso o corpo só muda com soros e magias."),
			opt("Carregar jogo salvo", "carregar", "", "" if c.has_save() else "Não há jogo salvo.")]),
		section("Ajuda", [], Describe.STAT_HELP),
	])
	menu.input = {"placeholder": "Escreva o nome do personagem e aperte Enter", "prefix": "nome "}
	return menu

static func _creation_slot(c: Commands) -> Dictionary:
	var db := c.db
	var body := c.world.player.body
	var slot := StringName(c.arg)
	var editor := BodyEditor.new(c.world.player, db)
	var current: StringName = body.parts.get(slot, &"")
	var options: Array = []
	for id in editor.options(slot):
		var def := db.part(id)
		var item := opt(("● " if id == current else "") + def.display_name, "parte %s %s" % [slot, id], Describe.part(db, def))
		item.selected = id == current
		options.append(item)
	if editor.is_optional(slot):
		options.append(opt(("● " if current == &"" else "") + "Nenhum", "parte %s nenhum" % slot, "Sem %s. Não altera atributos." % Describe.label(Describe.SLOTS, slot).to_lower()))
	var note := ""
	if body.effective_part(slot, db) != current:
		note = "Uma mutação está impondo outra peça aqui; sua escolha volta a valer se você remover a mutação."
	return _menu("Escolher: " + Describe.label(Describe.SLOTS, slot), "Atributos atuais: " + _stats_text(c.world.player, db), [
		section("Opções", options, note), section("", [opt("← Voltar à criação", "voltar")])])

static func _creation_mutations(c: Commands) -> Dictionary:
	var db := c.db
	var body := c.world.player.body
	var options: Array = []
	for m: MutationDef in db.all(&"MutationDef"):
		if not m.selectable_at_creation:
			continue
		var active := body.mutations.has(m.id)
		var item := opt(("● Remover " if active else "") + m.display_name, "mutacao " + m.id, Describe.mutation(db, m),
			"" if active else body.mutation_block(m.id, db))
		item.selected = active
		options.append(item)
	return _menu("Mutações", "Mutações somam bônus e podem substituir peças. Clique para ligar ou desligar.\nAtributos atuais: " + _stats_text(c.world.player, db), [
		section("Disponíveis", options), section("", [opt("← Voltar à criação", "voltar")])])

# ---------------------------------------------------------------- jogo

static func _home(c: Commands) -> Dictionary:
	var w := c.world
	var residents := w.residents().size()
	var near := w.nearby().size()
	var shared: Array = [
		opt("Falar com alguém por perto (%d)" % near, "menu pessoas", "Conversar, presentear, recrutar e namorar."),
		opt("Inventário", "menu inventario", "Equipar, usar soros e modificar itens."),
		opt("Magias (%d)" % w.player.spells.size(), "menu magias", "Criar magias novas e lançar as que você sabe."),
		opt("Construir na base", "menu construir", "Você tem %d materiais." % w.materials),
		opt("Passar o tempo", "menu esperar", "Recupera vida e mana, avança dias."),
		opt("Ver personagem", "menu personagem", "Atributos e corpo."),
		opt("Explorar", "menu explorar", "Descobrir lugares, achar bichos, plantas, gente e inimigos."),
		opt("Animais (%d no curral)" % w.livestock.size(), "menu animais", "Caçar, capturar, domesticar e criar."),
		opt("Plantas (%d)" % w.plots.size(), "menu plantas", "Plantar, colher e cruzar."),
		opt(("★ " if not w.player.skill_offers.is_empty() else "") + "Evoluir (nível %d)" % w.player.level, "menu evoluir", "Habilidades, treino e prisioneiros."),
	]
	if not c.at_base():
		return _menu("Explorando", "Você está fora da base.", [
			section("O que você pode fazer aqui", [opt("Voltar à base (%.1f h)" % w.travel_hours(World.BASE_POS), "ir base")] + shared
				+ [opt("Viajar até outra pessoa", "menu viajar")])])
	var has_spell := not w.player.spells.is_empty()
	var talked := w.population.actors.any(func(a: Actor) -> bool: return a.relationship.has_flag(&"conheceu"))
	var steps := "PRIMEIROS PASSOS\n%s Construa um Abrigo (Construir)\n%s Converse com alguém (Pessoas)\n%s Crie uma magia (Magias)\n%s Ganhe confiança e recrute um morador" % [
		_check(w.base.beds() > 0), _check(talked), _check(has_spell), _check(residents > 0)]
	return _menu("Menu da base", "Esta é a sua base. Camas: %d · Moradores: %d · Materiais: %d\n\n%s" % [w.base.beds(), residents, w.materials, steps], [
		section("O que você pode fazer agora", shared + [opt("Moradores (%d)" % residents, "menu moradores"),
			opt("Sair da base e viajar", "menu viajar", "O tempo passa conforme a distância e sua Velocidade.")])])

static func _check(done: bool) -> String:
	return "[x]" if done else "[ ]"

static func _npc_label(c: Commands, npc: Actor) -> String:
	var arch := c.db.archetype(npc.archetype)
	var f := c.world.faction_of(npc)
	return "%s · %s, %d anos · confiança %d%s%s%s" % [npc.name, arch.display_name if arch else "nascido na base",
		int(npc.age), c.world.attitude(npc), " · morador" if npc.resident else "",
		" · %s (%s)" % [f.name, f.stance()] if f else "", " · PRISIONEIRO" if npc.captive else (" · hostil" if c.world.is_hostile(npc) else " · escravizado" if npc.slave else " · lealdade %d" % npc.standing if f else "")]

## Mediar entre facções rivais que você conhece (exige Social alto).
static func _negotiations(c: Commands) -> Array:
	var w := c.world
	var options: Array = []
	var known: Array = w.factions.values().filter(func(f: Faction) -> bool: return f.known)
	for i in known.size():
		for j in range(i + 1, known.size()):
			if int(known[i].relations.get(known[j].id, 0)) < 0:
				options.append(opt("Negociar: %s e %s" % [known[i].name, known[j].name], "negociar %d %d" % [known[i].id, known[j].id],
					"Leva 8 h. Melhora a relação entre elas.", w.negotiate_block(known[i].id, known[j].id)))
	return options

static func _people(c: Commands) -> Dictionary:
	var options: Array = []
	for npc in c.world.nearby():
		options.append(opt(_npc_label(c, npc), "menu npc %d" % npc.id, "Ver opções com esta pessoa."))
	var note := "" if options else "Ninguém por perto. Use Viajar para encontrar pessoas."
	var menu := _menu("Pessoas por perto", "Confiança sobe com conversas e presentes (rende menos se repetir no mesmo dia).", [
		section("Ao seu alcance", options, note), section("", [opt("Viajar até alguém", "menu viajar"), opt("← Voltar", "voltar")])])
	var talks := _negotiations(c)
	if not talks.is_empty():
		menu.sections.insert(1, section("Diplomacia", talks))
	return menu

static func _npc(c: Commands) -> Dictionary:
	var w := c.world
	var npc := w.population.get_actor(c.focus_npc)
	if npc == null:
		return _people(c)
	var db := c.db
	var p := w.player
	var reach := w.can_reach(npc)
	var far := "" if reach else "Está longe. Use 'Ir até'."
	var rel := npc.relationship.disposition
	var threshold := w.recruit_threshold(npc)
	var recruit_reason := far if far else w.social.can_recruit(npc, w.base.beds() - w.residents().size(), threshold)
	var romance_reason := far
	if romance_reason == "":
		romance_reason = "Vocês já estão juntos." if p.partner_id == npc.id else w.social.can_romance(p, npc)
	var child_reason := far
	if child_reason == "":
		child_reason = "Exige um romance." if p.partner_id != npc.id else w.social.can_romance(p, npc)
	if child_reason == "" and not w.pregnancies.is_empty():
		child_reason = "Vocês já esperam uma criança."
	var actions: Array = []
	if not reach:
		actions.append(opt("Ir até %s (%.1f h)" % [npc.name, w.travel_hours(w.population.positions[npc.id - 1])], "ir %d" % npc.id))
	actions.append_array([
		opt("Conversar", "conversar %d" % npc.id, "Aumenta a confiança. Leva 15 minutos.", far),
		opt("Recrutar para a base", "recrutar %d" % npc.id, "Exige confiança %d e uma cama livre." % threshold, recruit_reason),
		opt("Propor romance", "namorar %d" % npc.id, "Exige confiança %d, adultos sem parentesco." % Social.ROMANCE_AT, romance_reason),
		opt("Planejar um filho", "filho %d" % npc.id, "Chega em %d dias e herda genes dos dois." % w.gestation_days(), child_reason),
		opt("Ver ficha completa", "ver %d" % npc.id, "Mostra corpo, itens e magias no histórico."),
	])
	var gifts: Array = []
	for i in p.inventory.size():
		var item := p.inventory[i]
		var def := db.item(item.def_id)
		gifts.append(opt(AsciiArt.item_glyph(def) + " " + item.full_name(db) + (" (equipado)" if p.equipped.values().has(item) else ""), "presentear %d %d" % [npc.id, i + 1],
			"Valor %d%s" % [def.value, " · presente ideal" if def.category == &"gift" else ""], far))
	actions.append(opt("Ajudar (curar/alimentar)", "ajudar %d" % npc.id, "Usa bandagem, comida ou uma magia de cura. Melhora a relação com ele e a facção.", far))
	var training: Array = []
	var learn: Array = []
	var teaching := Teaching.new(w)
	for stat: String in _train_order():
		var why := far
		if why == "" and rel < 20 and not npc.resident:
			why = "Exige confiança 20 (atual %d)." % rel
		training.append(opt("Treinar %s" % _train_label(stat), "treinar %d %s" % [npc.id, stat],
			"4 h. Rende mais se for a especialidade dele." + (" Especialidade!" if teaching.specialty(npc) == stat else ""), why))
	for i in npc.skills.size():
		var sk: Dictionary = npc.skills[i]
		var why := far
		var cost := w.price(10 * int(sk.tier))
		if why == "" and rel < 30 and not npc.captive:
			why = "Exige confiança 30 (atual %d)." % rel
		elif why == "" and Progression.skill_known(p, sk):
			why = "Você já conhece algo igual ou melhor."
		elif why == "" and w.materials < cost and not npc.captive:
			why = "Faltam materiais (%d)." % cost
		learn.append(opt("Aprender: " + Progression.describe_skill(sk, db), "aprender %d %d" % [npc.id, i + 1], "6 h" + ("" if npc.captive else " e %d materiais" % cost), why))
	var danger: Array = [opt("⚔ Atacar %s" % npc.name, "atacar %d" % npc.id,
		"Começa um combate. Piora a relação com %s e com a facção dele; matar quem era pacífico pesa muito." % ("ele" if npc.is_adult() else "ele"),
		far if far else ("" if npc.is_adult() else "Crianças não podem ser atacadas."))]
	var intro := _npc_label(c, npc).trim_prefix(npc.name + " · ")
	if npc.captive:
		var jail: Array = [opt("Libertar", "libertar %d" % npc.id, "Ele vai embora sem rancor.")]
		var captive_menu := _menu(npc.name, intro, [section("Prisioneiro", jail + learn,
			"Prisioneiros ensinam sem exigir confiança nem materiais."), section("", [opt("← Encerrar", "voltar")])])
		captive_menu["ascii_art"] = AsciiArt.portrait(npc, db)
		return captive_menu
	var menu := _menu(npc.name, intro, [section("Interagir", actions),
		section("Treinar com " + npc.name, training, "Aumenta atributos com o uso. Um campo de treino na base acelera."),
		section("Habilidades que ele ensina", learn, "" if learn else "Não tem nada para ensinar."),
		section("Dar um presente", gifts, "O item deixa de ser seu."), section("Perigo", danger), section("", [opt("← Encerrar", "voltar")])])
	menu["ascii_art"] = AsciiArt.portrait(npc, db)
	menu.input = {"placeholder": "Diga algo a %s e aperte Enter" % npc.name, "prefix": "falar %d " % npc.id}
	return menu

static func _inventory(c: Commands) -> Dictionary:
	var p := c.world.player
	var db := c.db
	var options: Array = []
	for i in p.inventory.size():
		var item := p.inventory[i]
		var stats := Describe.item_stats(db, item)
		var def := db.item(item.def_id)
		options.append(opt(AsciiArt.item_glyph(def) + " " + item.full_name(db) + (" (equipado)" if p.equipped.values().has(item) else ""), "menu item %d" % (i + 1),
			Describe.label(Describe.CATEGORIES, db.item(item.def_id).category) + (" · " + stats if stats else "")))
	var stash: Array = []
	for i in c.world.stash.size():
		var item := c.world.stash[i]
		var def := db.item(item.def_id)
		stash.append(opt(AsciiArt.item_glyph(def) + " " + item.full_name(db) + (" x%d" % item.qty if item.qty > 1 else ""), "retirar %d" % (i + 1),
			"Traz para a mochila.", "" if c.world.at_base() else "Só na base."))
	return _menu("Inventário", "Clique num item para ver o que pode fazer com ele.\nSua Força: %d" % p.stat(&"strength", db), [
		section("Itens", options, "" if options else "Inventário vazio."),
		section("Armazém %d/%d" % [c.world.stash.size(), c.world.stash_capacity()], stash, "" if c.world.stash_capacity() > 0 else "Construa um armazém para guardar itens a salvo de ladrões."),
		section("", [opt("← Voltar", "voltar")])])

static func _item(c: Commands) -> Dictionary:
	var p := c.world.player
	var db := c.db
	var item := c.focus_item
	var index := p.inventory.find(item) + 1
	if index == 0:
		return _inventory(c)
	var def := db.item(item.def_id)
	var actions: Array = []
	if Actor.EQUIP_CATEGORIES.has(def.category):
		var reason := "Já equipado." if p.equipped.values().has(item) else p.equip_block(item.def_id, db)
		actions.append(opt("Equipar", "usar %d" % index, "Substitui o que estiver no mesmo lugar.", reason))
	elif def.grants_mutation != &"":
		actions.append(opt("Usar", "usar %d" % index, "A mudança é permanente.", p.body.mutation_block(def.grants_mutation, db)))
	elif def.heal_amount > 0:
		actions.append(opt("Usar (cura %d)" % def.heal_amount, "usar %d" % index, "Consome 1 unidade.",
			"Esta fruta é tóxica; não coma." if float(item.data.get("toxicity", 0.0)) > 0.5 else ""))
	if item.data.has("plant"):
		var farm := Farming.new(c.world)
		actions.append(opt("Plantar", "plantar %d" % index, "Rende frutos e dá para cruzar para melhorar atributos.",
			"" if c.world.plots.size() < farm.capacity() else "Sem canteiro livre (construa uma horta)."))
	var store_reason := ""
	if not c.world.at_base():
		store_reason = "Só na base."
	elif c.world.stash_capacity() <= c.world.stash.size() and not item.stackable(db):
		store_reason = "Armazém cheio ou inexistente (construa um armazém)."
	actions.append(opt("Guardar no armazém", "guardar %d" % index, "Fica protegido de ladrões.", store_reason))
	var sections: Array = [section("Ações", actions, "" if actions else "Este item serve como presente (menu de uma pessoa).")]
	for slot in def.mod_slots:
		var mods: Array = []
		var installed: StringName = item.mods.get(slot, &"")
		for m: ModDef in db.all(&"ModDef"):
			if m.slot != slot:
				continue
			# Só mostra mods feitos para este tipo de item (características que ele nunca terá ficam de fora)
			if m.required_tags.any(func(t: StringName) -> bool: return not def.tags.has(t)):
				continue
			var reason := "Já instalado." if installed == m.id else item.check_mod(m.id, db)
			if reason == "" and c.world.materials < m.material_cost:
				reason = "Faltam materiais."
			var entry := opt("%s%s (%d materiais)" % ["● " if installed == m.id else "", m.display_name, m.material_cost],
				"modificar %d %s" % [index, m.id], Describe.mod(db, m), reason)
			entry.selected = installed == m.id
			mods.append(entry)
		sections.append(section("Modificar: " + String(slot), mods, "Um mod por encaixe; instalar outro substitui."))
	sections.append(section("", [opt("← Concluir", "voltar")]))
	var stats := Describe.item_stats(db, item)
	var intro := "%s\n%s\nMateriais: %d" % [Describe.item(db, def), stats, c.world.materials]
	var menu := _menu(item.full_name(db), intro, sections)
	menu["ascii_art"] = AsciiArt.item_icon(def)
	return menu

static func _spell_summary(c: Commands, spell: Dictionary) -> String:
	var out: PackedStringArray = []
	for comp: Dictionary in spell.components:
		var e := c.db.effect(StringName(comp.effect))
		if e == null:
			continue
		var area := ", área %d" % int(comp.area) if int(comp.area) > 0 else ""
		out.append("%s: %s (%s%s)" % [e.display_name, Describe.effect_action(c.db, e, int(comp.magnitude), int(comp.duration)),
			Describe.label(Describe.RANGES, comp.range), area])
	return "\n".join(out)

static func _spells(c: Commands) -> Dictionary:
	var p := c.world.player
	var options: Array = []
	for i in p.spells.size():
		var cost := SpellBuilder.cost_of(p.spells[i], c.db, p)
		options.append(opt("%s (%d mana)" % [p.spells[i].name, cost], "menu lancar %d" % (i + 1), _spell_summary(c, p.spells[i]),
			"" if p.mana(c.db) >= cost else "Mana insuficiente."))
	var usable: PackedStringArray = []
	var locked: PackedStringArray = []
	for e: SpellEffectDef in c.db.all(&"SpellEffectDef"):
		var missing := p.missing_tag(e.body_required_tags, c.db)
		if missing == &"":
			usable.append(e.display_name)
		else:
			locked.append("%s (exige %s)" % [e.display_name, Tags.label(missing)])
	return _menu("Magias", "Mana: %d/%d (recupera 10 por hora)." % [p.mana(c.db), p.stat(&"max_mana", c.db)], [
		section("Criar", [opt("Criar nova magia", "magia nova", "Combine um ou mais efeitos.")]),
		section("Suas magias (clique para lançar)", options, "" if options else "Você ainda não sabe nenhuma magia."),
		section("Efeitos que você pode usar", [], ", ".join(usable)),
		section("Efeitos bloqueados pelo seu corpo", [], ", ".join(locked) if locked else "Nenhum."),
		section("", [opt("← Voltar", "voltar")])])

static func _cast(c: Commands) -> Dictionary:
	var p := c.world.player
	if c.focus_spell < 0 or c.focus_spell >= p.spells.size():
		return _spells(c)
	var w := c.world
	var spell := p.spells[c.focus_spell]
	var cost := SpellBuilder.cost_of(spell, c.db, c.world.player)
	var no_mana := "" if p.mana(c.db) >= cost else "Mana insuficiente."
	var harmful: bool = spell.components.any(func(x: Dictionary) -> bool:
		var e := c.db.effect(StringName(x.effect))
		return e != null and e.handler in EffectSystem.HARMFUL)
	var on_self: bool = spell.components.all(func(x: Dictionary) -> bool: return x.range == "self")
	var targets: Array = [opt("Em mim", "lancar %d" % (c.focus_spell + 1),
		"Atenção: esta magia é nociva." if harmful and not on_self else "", no_mana)]
	if not on_self:
		var near := w.population.nearby(w.player_pos, w.spell_reach(spell))
		for npc: Actor in near.slice(0, 12):
			var reason := no_mana
			if harmful and not npc.is_adult():
				reason = "Magia nociva não pode mirar crianças."
			targets.append(opt("Em " + npc.name, "lancar %d %d" % [c.focus_spell + 1, npc.id],
				"Isso vai magoar a pessoa." if harmful else "", reason))
	return _menu("Lançar: " + spell.name, "%s\nCusto: %d mana (você tem %d). Alcance até pessoas: %d passos." % [
		_spell_summary(c, spell), cost, p.mana(c.db), w.spell_reach(spell)], [
		section("Escolha o alvo", targets), section("", [opt("← Voltar", "voltar")])])

static func _spell_builder(c: Commands) -> Dictionary:
	var db := c.db
	var p := c.world.player
	var builder := c.builder
	var total := SpellBuilder.cost_of({"components": builder.components}, db, c.world.player)
	var intro := "Passo 1: dê um nome. Passo 2: escolha um efeito e ajuste. Passo 3: adicione-o. Passo 4: salve.\n"
	intro += "Custo cresce com força, duração, área e alcance. Seu máximo de mana: %d.\n\n" % p.stat(&"max_mana", db)
	intro += "Nome: %s\nCusto total: %d mana" % [builder.spell_name if builder.spell_name else "(sem nome)", total]
	if total > p.stat(&"max_mana", db):
		intro += "  — MAIOR que seu máximo, você não conseguirá lançar!"
	var parts: Array = []
	for i in builder.components.size():
		var one := {"components": [builder.components[i]]}
		parts.append(opt("Remover efeito %d" % (i + 1), "magia remover %d" % (i + 1), "%s · %d mana" % [_spell_summary(c, one), SpellBuilder.cost_of(one, db, c.world.player)]))
	var sections: Array = [section("Efeitos na magia", parts, "" if parts else "Nenhum ainda.")]
	var d := c.draft
	if not d.is_empty():
		var e := db.effect(StringName(d.effect))
		var adjust: Array = []
		for field: Array in [["magnitude", "Força", [-10, -1, 1, 10], e.min_magnitude, e.max_magnitude],
				["duration", "Duração (h)", [-4, -1, 1, 4], 1, e.max_duration], ["area", "Área", [-1, 1], 0, e.max_area]]:
			if field[3] == field[4]:
				continue
			for step: int in field[2]:
				var at_limit: bool = d[field[0]] <= field[3] if step < 0 else d[field[0]] >= field[4]
				adjust.append(opt("%s %+d (atual %d)" % [field[1], step, d[field[0]]], "magia ajustar %s %d" % [field[0], step], "", "Limite atingido." if at_limit else ""))
		var ranges: Array = []
		var range_help := {"self": "Só afeta você. Custo normal, ignora área.", "touch": "Alvo ao seu lado. Custo normal.",
			"target": "Alvo a até %d passos. Custa 40%% a mais." % World.TARGET_RADIUS}
		for key: String in SpellBuilder.RANGES:
			var entry := opt(("● " if d.range == key else "") + "Alcance: " + Describe.RANGES[key], "magia ajustar range " + key, range_help[key])
			entry.selected = d.range == key
			ranges.append(entry)
		var cost := ceili(SpellBuilder.component_cost(d, db))
		sections.append(section("Ajustando: " + e.display_name, adjust,
			"%s.\nCusto deste efeito: %d mana." % [Describe.effect_action(db, e, d.magnitude, d.duration), cost]))
		sections.append(section("", ranges))
		sections.append(section("", [opt("✔ Adicionar este efeito (+%d mana)" % cost, "magia incluir")]))
	var effects: Array = []
	for e: SpellEffectDef in db.all(&"SpellEffectDef"):
		var missing := p.missing_tag(e.body_required_tags, db)
		var entry := opt(e.display_name, "magia efeito " + e.id, Describe.effect(db, e),
			"" if missing == &"" else "Seu corpo não tem %s." % Tags.label(missing))
		entry.selected = not d.is_empty() and d.effect == String(e.id)
		effects.append(entry)
	# Os utilizáveis vêm primeiro
	effects.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a.reason == "") and (b.reason != ""))
	sections.append(section("Efeitos disponíveis", effects))
	var save_reason := ""
	if builder.components.is_empty():
		save_reason = "Adicione ao menos um efeito."
	elif builder.spell_name.strip_edges() == "":
		save_reason = "Dê um nome à magia (campo abaixo)."
	sections.insert(0, section("Concluir", [opt("Salvar magia", "magia salvar", "", save_reason), opt("Cancelar criação", "magia cancelar")]))
	var menu := _menu("Criação de magia", intro, sections)
	menu.input = {"placeholder": "Nome da magia (Enter)", "prefix": "magia nome "}
	return menu

static func _construction(c: Commands) -> Dictionary:
	var w := c.world
	var db := c.db
	var buildings: Array = []
	for b: BuildingDef in db.all(&"BuildingDef"):
		var entry := opt(("● " if c.focus_building == b.id else "") + "%s (%d)" % [b.display_name, b.material_cost], "menu construir " + b.id,
			Describe.building(b), "" if w.materials >= b.material_cost else "Faltam materiais.")
		entry.selected = c.focus_building == b.id
		entry.label = AsciiArt.building_glyph(b) + "  " + entry.label
		buildings.append(entry)
	var demolish := c.focus_building == &"demolir"
	var tools: Array = [opt(("● " if demolish else "") + "Demolir", "menu construir demolir", "Os materiais não são devolvidos.",
		"" if not w.base.placed.is_empty() else "Nada construído.")]
	var def := db.building(c.focus_building)
	if def and def.size.x != def.size.y:
		tools.append(opt("Girar (%s)" % ("girado" if c.build_rotated else "normal"), "menu girar"))
	var intro := "Materiais: %d · Camas: %d\n" % [w.materials, w.base.beds()]
	if demolish:
		intro += "Clique no mapa sobre a construção que quer demolir."
	elif def:
		intro += "Clique no mapa no canto superior esquerdo de onde quer %s." % def.display_name
	else:
		intro += "Escolha uma construção abaixo e depois clique no mapa."
	var menu := _menu("Construção", intro, [section("Construções", buildings), section("Ferramentas", tools),
		section("", [opt("← Concluir", "voltar")])])
	var rows := w.base.render().split("\n")
	var cells: Array = []
	for y in w.base.height:
		var row := rows[y].split(" ")
		for x in w.base.width:
			var cell := opt(row[x], "", "", "Escolha uma construção.")
			if demolish:
				cell = opt(row[x], "demolir %d %d" % [x, y], "", "" if row[x] != "." else "Vazio.")
			elif def:
				var reason := w.base.check(def.id, x, y, c.build_rotated)
				if w.materials < def.material_cost:
					reason = "Faltam materiais."
				cell = opt(row[x], "construir %s %d %d%s" % [def.id, x, y, " girar" if c.build_rotated else ""], "", reason)
			cells.append(cell)
	menu.grid = {"columns": w.base.width, "cells": cells}
	return menu

static func _residents(c: Commands) -> Dictionary:
	var w := c.world
	var options: Array = []
	for npc in w.residents():
		var needs: PackedStringArray = []
		for id in w.population.need_ids:
			needs.append("%s %d" % [Describe.label(Describe.NEEDS, id), w.population.need(npc.id, id)])
		options.append(opt(_npc_label(c, npc), "menu npc %d" % npc.id, " · ".join(needs)))
	return _menu("Moradores", "Moradores precisam de construções para comer, descansar e conviver. Infelizes perdem confiança.", [
		section("Na sua base", options, "" if options else "Ninguém ainda. Ganhe a confiança de alguém e construa um Abrigo."),
		section("", [opt("← Voltar", "voltar")])])

static func _character(c: Commands) -> Dictionary:
	var p := c.world.player
	var db := c.db
	var tags := p.body.tags(db)
	var free := Describe.unlocks(db, tags)
	var locked := Describe.blocks(db, tags)
	var effects: PackedStringArray = []
	for e in p.effects:
		var def := db.effect(StringName(e.id))
		effects.append("%s (%d h restantes)" % [def.display_name if def else e.id, ceili(float(e.hours))])
	var skills: PackedStringArray = []
	for sk in p.skills:
		skills.append(Progression.describe_skill(sk, db))
	var intro := "%s, %d anos · nível %d (xp %d/%d)\n%s\n\n%s" % [
		p.name, int(p.age), p.level, p.xp, Progression.xp_needed(p.level), _stats_text(p, db), p.body.describe(db)]
	var menu := _menu("Personagem", intro, [
		section("Atributos", [], Attributes.summary(p, c.world.rules.miss_base, db)),
		section("Habilidades", [], "\n".join(skills) if not skills.is_empty() else "Nenhuma ainda."),
		section("Seu corpo libera", [], free if free else "Nada especial."),
		section("Seu corpo bloqueia", [], locked if locked else "Nada."),
		section("Efeitos ativos", [], ", ".join(effects) if effects else "Nenhum."),
		section("Ajuda", [], Describe.STAT_HELP),
		section("", [opt("← Voltar", "voltar")])])
	menu["ascii_art"] = AsciiArt.portrait(p, db)
	return menu

static func _travel(c: Commands) -> Dictionary:
	var w := c.world
	var options: Array = []
	if not c.at_base():
		options.append(opt("Base (%.1f h)" % w.travel_hours(World.BASE_POS), "ir base"))
	var near := w.population.nearby(w.player_pos, Population.WORLD_SIZE * 1.5)
	var count := 0
	for npc in near:
		if w.can_reach(npc):
			continue
		options.append(opt("%s (%.1f h)" % [npc.name, w.travel_hours(w.population.positions[npc.id - 1])], "ir %d" % npc.id, _npc_label(c, npc)))
		count += 1
		if count == 15:
			break
	var places: Array = []
	var known := Exploration.new(w).known_locations()
	for i in known.size():
		var l := known[i]
		var f: Faction = w.factions.get(l.faction_id)
		places.append(opt("%s (%.1f h)" % [l.name, w.travel_hours(l.pos)], "ir local %d" % (i + 1),
			"%s — %s" % [f.name, f.stance()] if f else c.db.area(l.area_id).display_name))
	var known_factions: Array = w.factions.values().filter(func(f: Faction) -> bool: return f.known)
	var faction_note := "\n".join(PackedStringArray(known_factions.map(func(f: Faction) -> String: return f.describe(c.db))))
	return _menu("Viajar", "Velocidade %d. O tempo passa durante a viagem." % w.player.stat(&"speed", c.db), [
		section("Locais descobertos", places, "" if places else "Nenhum ainda. Use Explorar."),
		section("Facções conhecidas", [], faction_note if faction_note else "Nenhuma ainda."),
		section("Pessoas — destinos mais próximos", options), section("", [opt("← Voltar", "voltar")])])

static func _wait(c: Commands) -> Dictionary:
	var options: Array = []
	for h: int in [1, 4, 8, 24, 72]:
		options.append(opt("Esperar %d h" % h, "esperar %d" % h))
	return _menu("Passar o tempo", "Vida e mana se recuperam; oficinas produzem uma vez por dia.", [
		section("Quanto tempo?", options), section("", [opt("← Voltar", "voltar")])])

# ---------------------------------------------------------------- combate

static func _combat(c: Commands) -> Dictionary:
	var w := c.world
	var p := w.player
	var combat := w.combat
	var living: Array = []
	for i in combat.enemies.size():
		if combat.enemies[i].alive():
			living.append(i)
	var intro := "Você: vida %d/%d · mana %d/%d · armadura %d\n" % [p.hp(c.db), p.stat(&"max_hp", c.db), p.mana(c.db), p.stat(&"max_mana", c.db), p.stat(&"armor", c.db)]
	intro += combat.describe()
	if not p.equipped.has("weapon"):
		intro += "\n(Você está desarmado: equipe uma arma no Inventário depois do combate, ou use as magias.)"
	# Escolha de alvo de uma magia
	if c.page == "lancar" and c.focus_spell >= 0 and c.focus_spell < p.spells.size():
		var spell: Dictionary = p.spells[c.focus_spell]
		var targets: Array = []
		for i in living:
			targets.append(opt(combat.enemies[i].display_name(), "lancar %d %d" % [c.focus_spell + 1, i + 1]))
		return _menu("Lançar: " + spell.name, _spell_summary(c, spell) + "\n\n" + intro, [section("Alvo", targets), section("", [opt("← Voltar", "voltar")])])
	var attacks: Array = []
	for i in living:
		var u: CombatUnit = combat.enemies[i]
		attacks.append(opt("%s · vida %d/%d" % [u.display_name(), int(u.hp()), int(u.max_hp())], "atacar %d" % (i + 1),
			"Golpe corpo a corpo com a arma equipada."))
	var spells: Array = []
	for i in p.spells.size():
		var cost := SpellBuilder.cost_of(p.spells[i], c.db, p)
		spells.append(opt("%s (%d mana)" % [p.spells[i].name, cost], "menu lancar %d" % (i + 1), _spell_summary(c, p.spells[i]),
			"" if p.mana(c.db) >= cost else "Mana insuficiente."))
	var items: Array = []
	for i in p.inventory.size():
		var def := c.db.item(p.inventory[i].def_id)
		if def.heal_amount > 0:
			items.append(opt("%s%s" % [p.inventory[i].full_name(c.db), " x%d" % p.inventory[i].qty if p.inventory[i].qty > 1 else ""], "usar %d" % (i + 1),
				"Cura %d de vida. Gasta a rodada." % def.heal_amount, "Tóxica." if float(p.inventory[i].data.get("toxicity", 0.0)) > 0.5 else ""))
	var captures: Array = []
	for i in living:
		var u: CombatUnit = combat.enemies[i]
		if u.animal == null:
			continue
		var why := combat.capture_block(u)
		captures.append(opt("Capturar %s" % u.display_name(), "capturar %d" % (i + 1), "Leva para o curral. Errar gasta a rodada.", why))
		for j in p.inventory.size():
			var def := c.db.item(p.inventory[j].def_id)
			if def.capture_bonus > 0.0:
				captures.append(opt("Capturar com %s" % def.display_name, "capturar %d %d" % [i + 1, j + 1], "Consome 1.", why))
	var menu := _menu("COMBATE", intro, [section("Atacar", attacks), section("Magias", spells, "" if spells else "Você não sabe nenhuma magia."),
		section("Curar-se", items, "" if items else "Nada para usar."), section("Escapar", [opt("Fugir", "fugir", "Depende da sua Velocidade em relação à deles.")])])
	if not captures.is_empty():
		menu.sections.insert(1, section("Capturar", captures))
	return menu

# ---------------------------------------------------------------- explorar

static func _explore(c: Commands) -> Dictionary:
	var w := c.world
	var ex := Exploration.new(w)
	var known := ex.known_locations()
	var neighbors := w.reachable_neighbors()
	var places: Array = []
	for neighbor: Dictionary in neighbors:
		if not neighbor.discovered:
			continue
		if int(neighbor.id) == World.BASE_LOCATION_ID:
			places.append(opt("⌂ Base (%.1f h)" % neighbor.hours, "ir local 0", "Caminho direto para a base."))
			continue
		var loc: Location = w.locations[int(neighbor.id)]
		var glyph: String = "F" if loc.kind == &"faction_base" else AsciiArt.AREA_GLYPH.get(loc.area_id, "?")
		var index := known.find(loc) + 1
		places.append(opt("%s %s (%.1f h)" % [glyph, neighbor.name, neighbor.hours], "explorar conhecida %d" % index,
			"Caminho direto a partir daqui."))
	if w.current_location_id == World.UNKNOWN_LOCATION_ID:
		places.append(opt("⌂ Voltar à base", "ir local 0", "Retorne à base para retomar os caminhos do mapa."))

	var distant: Array = []
	for i in known.size():
		var l := known[i]
		if neighbors.any(func(n: Dictionary) -> bool: return int(n.id) == l.id):
			continue
		var path := w.path_between(w.current_location_id, l.id)
		var glyph: String = "F" if l.kind == &"faction_base" else AsciiArt.AREA_GLYPH.get(l.area_id, "?")
		if path.is_empty():
			distant.append(opt("%s %s ⚠ sem rota" % [glyph, l.name], "", "Você conhece o lugar, mas não há caminho descoberto até ele."))
		else:
			distant.append(opt("%s %s (via %d trechos)" % [glyph, l.name, path.size()], "ir local %d" % (i + 1),
				"Rota: " + w.describe_path(path)))
	if not w.at_base() and not neighbors.any(func(n: Dictionary) -> bool: return int(n.id) == World.BASE_LOCATION_ID):
		var base_path := w.path_between(w.current_location_id, World.BASE_LOCATION_ID)
		if not base_path.is_empty():
			distant.append(opt("⌂ Base (via %d trechos)" % base_path.size(), "ir local 0",
				"Rota: " + w.describe_path(base_path)))

	var enemies: Array = [opt("Inimigos aleatórios", "explorar inimigos aleatorio", "Pode vir com tag de facção."),
		opt("Feras (predadores)", "explorar inimigos feras", "Animais perigosos; derrotá-los rende carne e couro.")]
	for a: ArchetypeDef in EnemyFactory.hostile_archetypes(c.db):
		enemies.append(opt(a.display_name, "explorar inimigos " + a.id, a.personality))
	for f: Faction in w.factions.values():
		if f.known:
			enemies.append(opt("Facção: %s" % f.name, "explorar inimigos faccao %d" % f.id, f.describe(c.db)))
	var left := w.locations.filter(func(l: Location) -> bool: return not l.discovered).size()
	var here := "na base"
	if not w.at_base():
		var current := w.current_location()
		here = "em " + current.name if current else "entre lugares conhecidos"
	var intro := "Você está %s. Lugares por descobrir: %d." % [here, left]
	var menu := _menu("Explorar", intro, [
		section("Ações", [
			opt("Explorar os arredores", "explorar aqui", "Pode revelar caminhos para áreas vizinhas e achar recursos."),
			opt("Explorar aleatoriamente", "explorar aleatorio", "Pode achar recursos, pessoas ou inimigos."),
			opt("Procurar pessoas", "explorar pessoas", "Leva você até alguém.")]),
		section("Ir para (vizinhos)", places, "" if places else "Nenhum caminho conhecido. Explore os arredores."),
		section("Lugares distantes", distant, "" if distant else "Só há vizinhos — ou nenhum outro lugar conhecido."),
		section("Procurar inimigos", enemies, "Atacar quem não era hostil piora a relação com a facção."),
		section("", [opt("← Voltar", "voltar")])])
	menu["ascii_art"] = AsciiArt.world_map_connected(w, 23)
	return menu

# ---------------------------------------------------------------- animais

static func _animals(c: Commands) -> Dictionary:
	var w := c.world
	var db := c.db
	var ranch := Ranch.new(w)
	var p := w.player
	var sections: Array = []
	var space := ranch.capacity() - w.livestock.size() - w.breeding.size()
	# Escolha do objetivo do cruzamento
	if c.arg.contains(":"):
		var pair := c.arg.split(":")
		var attrs: Array = [["meat", "Mais carne"], ["hide", "Melhor couro"], ["docility", "Mais dócil"], ["fertility", "Mais fértil"], ["vigor", "Mais vigor"]]
		var goals: Array = [opt("Sem objetivo", "cruzar animal %s %s" % [pair[0], pair[1]], "O filhote herda a média dos pais.")]
		for a: Array in attrs:
			goals.append(opt(a[1], "cruzar animal %s %s %s" % [pair[0], pair[1], a[0]], "Sobe esse atributo, com um pequeno custo nos outros."))
		return _menu("Cruzar %s × %s" % [pair[0], pair[1]], "Cada geração em cativeiro fica mais mansa. O filhote nasce em %d dias." % (Ranch.BREED_DAYS), [
			section("Objetivo", goals), section("", [opt("← Cancelar", "menu animais")])])
	var seen: Array = []
	for i in w.sightings.size():
		var a: Animal = w.sightings[i]
		var tools: Array = []
		for j in p.inventory.size():
			var def := db.item(p.inventory[j].def_id)
			if def.capture_bonus > 0.0:
				tools.append(opt("Capturar com %s" % def.display_name, "capturar %d %d" % [i + 1, j + 1], "+%d%% de chance. Consome 1." % int(def.capture_bonus * 100.0),
					"" if space > 0 else "Sem espaço no curral."))
		var actions: Array = [opt("Observar", "observar %d" % (i + 1), "Mostra temperamento e atributos."),
			opt("Caçar", "cacar %d" % (i + 1), "Combate; rende carne, couro e outros itens."),
			opt("Capturar (%d%%)" % int(ranch.capture_chance(a, 0.0) * 100.0), "capturar %d" % (i + 1), "Leva para o curral para domesticar.",
				"" if space > 0 else "Sem espaço: construa um curral.")] + tools
		sections.append(section("Avistado: " + a.display_name(db), actions, a.describe(db)))
	var selected := c.arg if c.arg.begins_with("c") else ""
	for i in w.livestock.size():
		var a: Animal = w.livestock[i]
		var key := "c%d" % (i + 1)
		var def := db.species(a.species)
		var food: Array = []
		for j in p.inventory.size():
			var item := p.inventory[j]
			var feeds: bool = false
			for f in db.item(item.def_id).feeds:
				if TagTree.any_is_a(db, a.tags, f):
					feeds = true
			if feeds:
				food.append(opt("Domesticar com %s" % item.full_name(db), "domesticar %s %d" % [key, j + 1], "Rende bem mais. Consome 1.",
					"" if def.domesticable and not a.domesticated() else "Não se aplica."))
		var actions: Array = [opt("Domesticar", "domesticar " + key, "1 h. Ações repetidas vão acalmando o animal.",
			"" if def.domesticable and not a.domesticated() else ("Já é domesticado." if a.domesticated() else "Esta espécie não aceita domesticação."))] + food
		if selected == "":
			actions.append(opt("Escolher para cruzar", "menu animais " + key, "Depois escolha o parceiro.", "" if a.domesticated() else "Precisa estar domesticado."))
		elif selected != key:
			var mate_index := selected.trim_prefix("c").to_int() - 1
			var mate: Animal = w.livestock[mate_index] if mate_index >= 0 and mate_index < w.livestock.size() else null
			var why := "" if a.domesticated() and mate != null and mate.species == a.species else "Precisa ser domesticado e da mesma espécie."
			actions.append(opt("Cruzar com %s" % selected, "menu animais %s:%s" % [selected, key], "", why))
		else:
			actions.append(opt("● Selecionado (clique para cancelar)", "menu animais"))
		actions.append(opt("Abater", "abater " + key, "Rende carne e couro conforme os atributos."))
		actions.append(opt("Soltar", "soltar " + key))
		sections.append(section("%s %s" % [key, a.display_name(db)], actions, a.describe(db) + "\nAtributos: carne %.2f · couro %.2f · fertilidade %.2f · vigor %.2f" % [
			a.attrs.get("meat", 1.0), a.attrs.get("hide", 1.0), a.attrs.get("fertility", 1.0), a.attrs.get("vigor", 1.0)]))
		seen.append(key)
	var traps := Traps.new(w)
	var trap := traps.here()
	var trap_options: Array = [opt("Armar armadilha aqui", "armadilha colocar", "Usa uma do inventário ou %d materiais." % w.rules.trap_cost, traps.place_block())]
	if not trap.is_empty():
		trap_options = [opt("Desmontar a armadilha" if trap.animal.is_empty() else "Recolher o animal preso", "armadilha recolher")]
	var placed: PackedStringArray = []
	for t: Dictionary in w.traps:
		placed.append("%s%s" % [traps.place_name(int(t.location)), "" if t.animal.is_empty() else " (pegou algo!)"])
	var trap_section := section("Armadilhas %d/%d" % [w.traps.size(), w.rules.trap_limit], trap_options,
		"Pegam animais ariscos, que fogem em vez de atacar." + ("" if placed.is_empty() else "\nArmadas em: " + ", ".join(placed)))
	if sections.is_empty():
		sections.append(section("", [], "Nenhum animal à vista nem no curral. Explore para avistar bichos; construa um curral para guardá-los."))
	sections.append(trap_section)
	sections.append(section("", [opt("← Voltar", "voltar")]))
	return _menu("Animais", "Curral %d/%d · filhotes a caminho: %d\nTemperamento depende da espécie, da área e do indivíduo; predadores são mais arredios e presas, acuadas." % [
		w.livestock.size() + w.breeding.size(), ranch.capacity(), w.breeding.size()], sections)

# ---------------------------------------------------------------- plantas

static func _plants(c: Commands) -> Dictionary:
	var w := c.world
	var db := c.db
	var farm := Farming.new(w)
	var p := w.player
	if c.arg.contains(":"):
		var pair := c.arg.split(":")
		var goals: Array = [opt("Sem objetivo", "cruzar planta %s %s" % [pair[0], pair[1]])]
		for a: Array in [["yield", "Mais rendimento"], ["growth", "Cresce mais rápido"], ["hardiness", "Mais resistente"], ["quality", "Mais qualidade"], ["toxicidade", "Menos toxina"]]:
			goals.append(opt(a[1], "cruzar planta %s %s %s" % [pair[0], pair[1], a[0]]))
		return _menu("Cruzar plantas %s × %s" % [pair[0], pair[1]], "O cruzamento rende sementes (a própria fruta) com atributos misturados. Plante-as para melhorar a linhagem.", [
			section("Objetivo", goals), section("", [opt("← Cancelar", "menu plantas")])])
	var sections: Array = []
	for i in w.plots.size():
		var pl: Plant = w.plots[i]
		var n := str(i + 1)
		var ripe := pl.ripe(db)
		var actions: Array = [opt("Colher", "colher " + n, "Rende frutos que também servem de semente.", "" if ripe else "Ainda não está madura.")]
		if c.arg == "":
			actions.append(opt("Escolher para cruzar", "menu plantas " + n, "Depois escolha outra da mesma espécie.", "" if ripe and not pl.pollinated else "Precisa estar madura e não cruzada neste ciclo."))
		elif c.arg == n:
			actions.append(opt("● Selecionada (clique para cancelar)", "menu plantas"))
		else:
			var other: Plant = w.plots[c.arg.to_int() - 1] if c.arg.is_valid_int() and c.arg.to_int() <= w.plots.size() else null
			var why := "" if other != null and other.species == pl.species and ripe and not pl.pollinated else "Precisa ser da mesma espécie e estar madura."
			actions.append(opt("Cruzar com %s" % c.arg, "menu plantas %s:%s" % [c.arg, n], "", why))
		sections.append(section("%s. %s" % [n, db.plant(pl.species).display_name], actions, pl.describe(db)))
	var seeds: Array = []
	for j in p.inventory.size():
		if p.inventory[j].data.has("plant"):
			seeds.append(opt("Plantar %s" % p.inventory[j].describe(db), "plantar %d" % (j + 1), "Usa 1 unidade.",
				"" if w.plots.size() < farm.capacity() else "Sem canteiro livre (construa uma horta)."))
	sections.append(section("Para plantar", seeds, "" if seeds else "Frutas e raízes achadas exploração podem ser plantadas."))
	sections.append(section("", [opt("← Voltar", "voltar")]))
	return _menu("Plantas", "Canteiros %d/%d. Plantas atraem animais — e os predadores deles. Defesa na base protege o curral." % [w.plots.size(), farm.capacity()], sections)

# ---------------------------------------------------------------- evoluir

static func _grow(c: Commands) -> Dictionary:
	var w := c.world
	var db := c.db
	var p := w.player
	var sections: Array = []
	if not p.skill_offers.is_empty():
		var offer: Dictionary = p.skill_offers[0]
		var picks: Array = []
		for i in offer.options.size():
			picks.append(opt(Progression.describe_skill(offer.options[i], db), "escolher %d" % (i + 1), "Gerada a partir das suas mutações, corpo e hábitos."))
		sections.append(section("★ Escolha uma habilidade (nível %d)" % int(offer.level), picks))
	var known: PackedStringArray = []
	for sk in p.skills:
		known.append(Progression.describe_skill(sk, db))
	sections.append(section("Suas habilidades", [], "\n".join(known) if not known.is_empty() else "Nenhuma ainda. Subir de nível oferece opções."))
	var train: Array = []
	var mult := w.training_multiplier()
	for stat: String in _train_order():
		train.append(opt("Treinar %s" % _train_label(stat), "treinar " + stat, "4 h%s." % (" · treino acelerado pela base (x%.1f)" % mult if mult > 1.0 else "")))
	sections.append(section("Treinar sozinho", train, "Também melhora usando: lutar treina força, gastar mana treina regeneração."))
	var jail: Array = []
	for npc in w.prisoners():
		for i in npc.skills.size():
			jail.append(opt("%s: %s" % [npc.name, Progression.describe_skill(npc.skills[i], db)], "aprender %d %d" % [npc.id, i + 1], "6 h, sem custo.",
				"Você já conhece algo igual ou melhor." if Progression.skill_known(p, npc.skills[i]) else ""))
		jail.append(opt("Libertar %s" % npc.name, "libertar %d" % npc.id))
	sections.append(section("Prisioneiros (%d/%d celas)" % [w.prisoners().size(), w.base.capacity_of(&"prisao")], jail,
		"Inimigos derrotados só são presos se houver cela livre; senão as habilidades deles se perdem." if jail.is_empty() else ""))
	sections.append(section("", [opt("← Voltar", "voltar")]))
	return _menu("Evoluir", "Nível %d · xp %d/%d" % [p.level, p.xp, Progression.xp_needed(p.level)], sections)
