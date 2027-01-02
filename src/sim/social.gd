class_name Social extends RefCounted
## Diálogo data-driven + interações. Todas devolvem texto; o estado muda no Actor.
const RECRUIT_AT := 40
const ROMANCE_AT := 70

var db: ContentDB

func _init(content: ContentDB) -> void:
	db = content

func pick_line(npc: Actor, topic: StringName, bonus_look := 0) -> DialogueLineDef:
	var best: DialogueLineDef = null
	var rel := npc.relationship
	var attitude := clampi(rel.disposition + bonus_look, -100, 100)
	for line: DialogueLineDef in db.all(&"DialogueLineDef"):
		if line.topic != topic or attitude < line.min_disposition or attitude > line.max_disposition:
			continue
		if line.once and rel.has_flag(&"said_" + line.id):
			continue
		if line.required_memory != &"" and not rel.recalls(line.required_memory):
			continue
		if line.required_flags.any(func(f: StringName) -> bool: return not rel.has_flag(f)):
			continue
		if line.forbidden_flags.any(func(f: StringName) -> bool: return rel.has_flag(f)):
			continue
		if best == null or line.priority > best.priority:
			best = line
	return best

func talk(npc: Actor, player: Actor, day: int, bonus_look := 0) -> String:
	var line := pick_line(npc, &"conversa", bonus_look)
	var text := "..."
	var bonus := 2 + int((player.stat(&"charisma", db) - 10.0) / 5.0)
	if line:
		text = line.text.replace("{player}", player.name).replace("{npc}", npc.name)
		bonus += line.disposition_delta
		for f in line.set_flags:
			npc.relationship.set_flag(f)
		if line.once:
			npc.relationship.set_flag(&"said_" + line.id)
	npc.relationship.set_flag(&"conheceu")
	npc.relationship.change(Attributes.relation_gain(player, npc.relationship.diminishing("talk", bonus), db))
	var trained := Progression.train(player, "empathy", 1.0)
	return "%s: \"%s\"%s" % [npc.name, text, "\n" + trained if trained != "" else ""]

func give(npc: Actor, player: Actor, item: ItemInstance, day: int) -> String:
	player.inventory.erase(item)
	for slot: String in player.equipped.keys():
		if player.equipped[slot] == item:
			player.equipped.erase(slot)
	npc.inventory.append(item)
	var def := db.item(item.def_id)
	var gain := def.value / (2 if def.category == &"gift" else 5)
	npc.relationship.change(Attributes.relation_gain(player, npc.relationship.diminishing("gift", clampi(gain, 1, 20)), db))
	npc.relationship.remember(&"presente", day)
	return "%s aceita %s." % [npc.name, item.full_name(db)]

func harmed(npc: Actor, day: int) -> void:
	npc.relationship.change(-30)
	npc.relationship.remember(&"agressao", day)

## Carisma acima de 10 reduz a disposição exigida (e abaixo aumenta).
func recruit_threshold(player: Actor) -> int:
	return RECRUIT_AT - int(player.stat(&"charisma", db) - 10.0)

func can_recruit(npc: Actor, free_beds: int, threshold := RECRUIT_AT) -> String:
	if npc.resident:
		return "%s já mora na sua base." % npc.name
	if not npc.is_adult():
		return "Crianças não podem ser recrutadas."
	if npc.relationship.disposition < threshold:
		return "%s ainda não confia em você (%d/%d)." % [npc.name, npc.relationship.disposition, threshold]
	if free_beds <= 0:
		return "Não há cama livre. Construa um abrigo."
	return ""

## Romance exige adultos, sem parentesco, sem outro parceiro.
func can_romance(player: Actor, npc: Actor) -> String:
	if not player.is_adult() or not npc.is_adult():
		return "Romance só é possível entre adultos."
	if player.is_related_to(npc):
		return "Vocês são da mesma família."
	if player.partner_id not in [-1, npc.id] or npc.partner_id not in [-1, player.id]:
		return "Um de vocês já tem um compromisso."
	if npc.relationship.disposition < ROMANCE_AT:
		return "%s não sente o mesmo ainda (%d/%d)." % [npc.name, npc.relationship.disposition, ROMANCE_AT]
	return ""
