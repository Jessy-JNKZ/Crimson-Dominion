extends CanvasLayer

## Autoload "BuildWatermark". Filigrane discret en bas à droite de l'écran,
## sur TOUTES les scènes (Empire, Carte du monde, menus...) puisqu'un
## autoload persiste au travers des changements de scène — permet à un
## testeur (itch.io) de préciser quelle build il utilise dans un rapport de
## bug.
##
## Lit un simple fichier texte (voir BUILD_INFO_PATH) injecté juste avant
## l'export par le script de build — jamais versionné, jamais présent en
## éditeur — plutôt que de calculer une date au lancement, qui afficherait
## la date du jour du JOUEUR au lieu de la date de fabrication de la build.
## Reste donc invisible pendant le développement normal (aucun fichier =
## aucun filigrane).

const BUILD_INFO_PATH := "res://build_info.txt"

var _label: Label


func _ready() -> void:
	layer = 999
	process_mode = Node.PROCESS_MODE_ALWAYS

	if not FileAccess.file_exists(BUILD_INFO_PATH):
		return
	var f := FileAccess.open(BUILD_INFO_PATH, FileAccess.READ)
	if f == null:
		return
	var build_text: String = f.get_as_text().strip_edges()
	f.close()
	if build_text == "":
		return

	_label = Label.new()
	_label.text = build_text
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.4))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	_label.anchor_left = 1.0
	_label.anchor_right = 1.0
	_label.anchor_top = 1.0
	_label.anchor_bottom = 1.0
	_label.offset_left = -320.0
	_label.offset_right = -8.0
	_label.offset_top = -20.0
	_label.offset_bottom = -4.0
	add_child(_label)
