extends Node

## Autoload "AssetWarmer" : charge une bonne fois pour toutes, au tout premier
## lancement de l'application (avant même l'écran-titre), CHAQUE image du
## jeu (res://assets/images/, récursivement) — demandé, suite au correctif
## équivalent sur les seules icônes de ressources (voir UiTheme.
## _warm_resource_icons) : "il serait intéressant de charger toutes les
## images du jeu au démarrage, cela évitera les ralentissements, le jeu n'est
## pas assez lourd pour provoquer des chargements trop longs".
##
## Le souci n'est jamais le PREMIER load() d'un chemin donné (rapide, la
## texture est déjà décodée à l'import) : c'est qu'un panneau/écran qui
## n'a jamais eu besoin d'une image précise avant sa toute première ouverture
## la charge alors pendant la MÊME frame qu'une animation (glissement d'une
## side bar, apparition d'un mini-jeu...), d'où un à-coup visible ponctuel.
## Charger tout ici, un bref instant avant même le menu principal, regroupe
## ce coût en un seul endroit prévisible plutôt que de le laisser éclaté et
## imprévisible partout ailleurs dans le jeu.
##
## _warm_textures RETIENT chaque texture chargée : le cache de ResourceLoader
## ne conserve une ressource que TANT QU'une référence existe ailleurs — un
## load() dont on jette aussitôt le résultat se voit déjà libéré au moment où
## le jeu en a besoin pour de vrai, sans le moindre gain (même piège déjà
## corrigé sur UiTheme._warm_resource_icons, qui garde donc les siennes ici
## aussi plutôt que de dupliquer son propre tableau).
const ROOT_DIR := "res://assets/images/"
const EXTENSIONS := ["png", "webp", "jpg", "jpeg"]

var _warm_textures: Array[Texture2D] = []


func _ready() -> void:
	_warm_dir(ROOT_DIR)


func _warm_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var full_path: String = path + entry
		if dir.current_is_dir():
			_warm_dir(full_path + "/")
		elif EXTENSIONS.has(entry.get_extension().to_lower()):
			if ResourceLoader.exists(full_path):
				_warm_textures.append(load(full_path))
		entry = dir.get_next()
	dir.list_dir_end()
