class_name ContentDB extends RefCounted
## Carrega todos os Resources de uma ou mais pastas. Pastas posteriores sobrescrevem por id (mods).
## ATENÇÃO: .tres/.res podem embutir scripts. Só carregue mods de fontes confiáveis.

var _by_type: Dictionary = {}

static func create_default() -> ContentDB:
	var db := ContentDB.new()
	db.load_dir("res://content")
	var mods := DirAccess.open("user://mods")
	if mods:
		var names := mods.get_directories()
		names.sort()
		for mod_name in names:
			db.load_dir("user://mods/" + mod_name)
	return db

func load_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	var files := dir.get_files()
	files.sort()
	for file in files:
		# Em builds exportadas os recursos aparecem com sufixo .remap
		var clean := file.trim_suffix(".remap")
		if clean.ends_with(".tres") or clean.ends_with(".res"):
			var res := load(path.path_join(clean))
			if res is GameDef and res.id != &"":
				register(res)
	for sub in dir.get_directories():
		load_dir(path.path_join(sub))

func register(def: GameDef) -> void:
	var key: StringName = def.get_script().get_global_name()
	if not _by_type.has(key):
		_by_type[key] = {}
	_by_type[key][def.id] = def

func _get_def(type: StringName, id: StringName) -> GameDef:
	return _by_type.get(type, {}).get(id)

func all(type: StringName) -> Array:
	var list: Array = _by_type.get(type, {}).values()
	list.sort_custom(func(a: GameDef, b: GameDef) -> bool: return String(a.id) < String(b.id))
	return list

func part(id: StringName) -> BodyPartDef: return _get_def(&"BodyPartDef", id)
func mutation(id: StringName) -> MutationDef: return _get_def(&"MutationDef", id)
func gene(id: StringName) -> GeneDef: return _get_def(&"GeneDef", id)
func item(id: StringName) -> ItemDef: return _get_def(&"ItemDef", id)
func mod(id: StringName) -> ModDef: return _get_def(&"ModDef", id)
func effect(id: StringName) -> SpellEffectDef: return _get_def(&"SpellEffectDef", id)
func building(id: StringName) -> BuildingDef: return _get_def(&"BuildingDef", id)
func archetype(id: StringName) -> ArchetypeDef: return _get_def(&"ArchetypeDef", id)
func tag(id: StringName) -> TagDef: return _get_def(&"TagDef", id)
func species(id: StringName) -> AnimalSpeciesDef: return _get_def(&"AnimalSpeciesDef", id)
func plant(id: StringName) -> PlantSpeciesDef: return _get_def(&"PlantSpeciesDef", id)
func area(id: StringName) -> AreaDef: return _get_def(&"AreaDef", id)
func faction_trait(id: StringName) -> FactionTraitDef: return _get_def(&"FactionTraitDef", id)
func skill_template(id: StringName) -> SkillTemplateDef: return _get_def(&"SkillTemplateDef", id)
