class_name Folders extends RefCounted
## Pastas do jogador no sistema, abertas sem precisar sair do jogo.

const PATHS := {"saves": "user://saves", "mods": "user://mods", "logs": "user://logs", "dados": "user://"}

const MODS_README := """COMO INSTALAR MODS
1. Crie uma pasta aqui dentro (ex.: mods/meu_mod).
2. Coloque arquivos .tres nela (copie um de res://content e mude o id e os campos).
3. No menu principal do jogo, clique em "Recarregar mods".
Um arquivo com o mesmo id de um conteúdo do jogo o substitui.

ATENÇÃO: arquivos .tres podem executar código. Só instale mods de fontes confiáveis.
"""

static func ensure() -> void:
	for key: String in ["saves", "mods", "logs"]:
		DirAccess.make_dir_recursive_absolute(PATHS[key])
	var readme := "user://mods/LEIAME.txt"
	if not FileAccess.file_exists(readme):
		var f := FileAccess.open(readme, FileAccess.WRITE)
		if f:
			f.store_string(MODS_README)

## Abre no gerenciador de arquivos e devolve uma mensagem com o caminho.
static func open(key: String) -> String:
	if not PATHS.has(key):
		return "Pastas: " + ", ".join(PATHS.keys())
	ensure()
	var path := ProjectSettings.globalize_path(PATHS[key])
	if OS.shell_show_in_file_manager(path, true) != OK:
		return "Não consegui abrir. A pasta é: " + path
	return "Pasta aberta: " + path
