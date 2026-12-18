class_name Tags extends RefCounted
## Nomes legíveis das características corporais. Mods podem usar tags novas.
const LABELS := {
	&"alado": "asas", &"chifrudo": "chifres", &"garras": "garras", &"visao_agucada": "visão aguçada",
	&"escamoso": "escamas", &"felino": "natureza felina", &"aquatico": "brânquias", &"venenoso": "veneno",
	&"arcano": "afinidade arcana", &"peludo": "pelagem", &"cascos": "cascos", &"patas": "patas digitígradas",
}

static func label(tag: StringName) -> String:
	return LABELS.get(tag, String(tag))
