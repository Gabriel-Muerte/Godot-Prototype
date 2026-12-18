class_name Menus extends RefCounted
## Descreve o menu atual como dados. Não altera o jogo: cada botão é um comando de texto.
## {title, intro, nav: [opção], sections: [{title, note, options: [opção]}], input?, grid?}
## opção = {label, cmd, hint, reason}  (reason != "" deixa o botão desativado)

const NAV := [["", "Base"], ["pessoas", "Pessoas"], ["inventario", "Inventário"], ["magias", "Magias"],
	["construir", "Construir"], ["moradores", "Moradores"], ["personagem", "Personagem"], ["viajar", "Viajar"]]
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
			_: menu = _home(c)
	for entry: Array in NAV:
		var label: String = entry[1]
		if entry[0] == "":
			label = "Menu da base" if c.at_base() else "Local"
		var item := opt(label, ("menu " + entry[0]).strip_edges(), "", LOCK_REASON if c.builder else "")
		item.selected = not c.builder and c.page == entry[0]
		menu.nav.append(item)
	return menu

static func status_line(c: Commands) -> String:
	if c.creating:
		return "Criação de personagem"
	var p := c.world.player
	var db := c.db
	return "%s · Dia %d, %02d:00 · %s · Vida %d/%d · Mana %d/%d · Materiais %d" % [p.name, c.world.day(), int(c.world.hours) % 24,
		"Na base" if c.at_base() else "Fora da base", p.hp(db), p.stat(&"max_hp", db), p.mana(db), p.stat(&"max_mana", db), c.world.materials]

static func _stats_text(a: Actor, db: ContentDB) -> String:
	var out: PackedStringArray = []
	for s in ["max_hp", "max_mana", "armor", "strength", "speed", "charisma"]:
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
	return "%s · %s, %d anos · confiança %d%s" % [npc.name, arch.display_name if arch else "nascido na base",
		int(npc.age), npc.relationship.disposition, " · morador" if npc.resident else ""]

static func _people(c: Commands) -> Dictionary:
	var options: Array = []
	for npc in c.world.nearby():
		options.append(opt(_npc_label(c, npc), "menu npc %d" % npc.id, "Ver opções com esta pessoa."))
	var note := "" if options else "Ninguém por perto. Use Viajar para encontrar pessoas."
	return _menu("Pessoas por perto", "Confiança sobe com conversas e presentes (rende menos se repetir no mesmo dia).", [
		section("Ao seu alcance", options, note), section("", [opt("Viajar até alguém", "menu viajar"), opt("← Voltar", "voltar")])])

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
	var threshold := w.social.recruit_threshold(p)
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
		opt("Planejar um filho", "filho %d" % npc.id, "Chega em %d dias e herda genes dos dois." % World.GESTATION_DAYS, child_reason),
		opt("Ver ficha completa", "ver %d" % npc.id, "Mostra corpo, itens e magias no histórico."),
	])
	var gifts: Array = []
	for i in p.inventory.size():
		var item := p.inventory[i]
		var def := db.item(item.def_id)
		gifts.append(opt(item.full_name(db) + (" (equipado)" if p.equipped.values().has(item) else ""), "presentear %d %d" % [npc.id, i + 1],
			"Valor %d%s" % [def.value, " · presente ideal" if def.category == &"gift" else ""], far))
	var menu := _menu(npc.name, _npc_label(c, npc).trim_prefix(npc.name + " · "), [section("Interagir", actions),
		section("Dar um presente", gifts, "O item deixa de ser seu."), section("", [opt("← Encerrar", "voltar")])])
	menu.input = {"placeholder": "Diga algo a %s e aperte Enter" % npc.name, "prefix": "falar %d " % npc.id}
	return menu

static func _inventory(c: Commands) -> Dictionary:
	var p := c.world.player
	var db := c.db
	var options: Array = []
	for i in p.inventory.size():
		var item := p.inventory[i]
		var stats := Describe.item_stats(db, item)
		options.append(opt(item.full_name(db) + (" (equipado)" if p.equipped.values().has(item) else ""), "menu item %d" % (i + 1),
			Describe.label(Describe.CATEGORIES, db.item(item.def_id).category) + (" · " + stats if stats else "")))
	return _menu("Inventário", "Clique num item para ver o que pode fazer com ele.\nSua Força: %d" % p.stat(&"strength", db), [
		section("Itens", options, "" if options else "Inventário vazio."), section("", [opt("← Voltar", "voltar")])])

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
	return _menu(item.full_name(db), "%s\n%s\nMateriais: %d" % [Describe.item(db, def), stats, c.world.materials], sections)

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
		var cost := SpellBuilder.cost_of(p.spells[i], c.db)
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
	var cost := SpellBuilder.cost_of(spell, c.db)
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
	var total := SpellBuilder.cost_of({"components": builder.components}, db)
	var intro := "Passo 1: dê um nome. Passo 2: escolha um efeito e ajuste. Passo 3: adicione-o. Passo 4: salve.\n"
	intro += "Custo cresce com força, duração, área e alcance. Seu máximo de mana: %d.\n\n" % p.stat(&"max_mana", db)
	intro += "Nome: %s\nCusto total: %d mana" % [builder.spell_name if builder.spell_name else "(sem nome)", total]
	if total > p.stat(&"max_mana", db):
		intro += "  — MAIOR que seu máximo, você não conseguirá lançar!"
	var parts: Array = []
	for i in builder.components.size():
		var one := {"components": [builder.components[i]]}
		parts.append(opt("Remover efeito %d" % (i + 1), "magia remover %d" % (i + 1), "%s · %d mana" % [_spell_summary(c, one), SpellBuilder.cost_of(one, db)]))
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
	return _menu("Personagem", "%s, %d anos\n%s\n\n%s" % [p.name, int(p.age), _stats_text(p, db), p.body.describe(db)], [
		section("Seu corpo libera", [], free if free else "Nada especial."),
		section("Seu corpo bloqueia", [], locked if locked else "Nada."),
		section("Efeitos ativos", [], ", ".join(effects) if effects else "Nenhum."),
		section("Ajuda", [], Describe.STAT_HELP),
		section("", [opt("← Voltar", "voltar")])])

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
	return _menu("Viajar", "Velocidade %d. O tempo passa durante a viagem." % w.player.stat(&"speed", c.db), [
		section("Destinos mais próximos", options), section("", [opt("← Voltar", "voltar")])])

static func _wait(c: Commands) -> Dictionary:
	var options: Array = []
	for h: int in [1, 4, 8, 24, 72]:
		options.append(opt("Esperar %d h" % h, "esperar %d" % h))
	return _menu("Passar o tempo", "Vida e mana se recuperam; oficinas produzem uma vez por dia.", [
		section("Quanto tempo?", options), section("", [opt("← Voltar", "voltar")])])
