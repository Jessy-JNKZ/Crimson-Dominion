extends Control

## Petite icône vectorielle (épée/bouclier/cœur) affichée à côté d'une
## valeur d'Attaque/Défense/PV — voir Hud._build_unit_stats_row (panneau
## Population). Dessinée procéduralement (pas d'asset fourni), même
## technique que mood_smiley.gd/dashed_slot.gd.
##
## Pas de class_name : instancié via preload(...).new() (voir Hud.gd), ce
## qui évite d'avoir à attendre un passage d'import de l'éditeur headless
## juste pour enregistrer un nouveau nom de classe global.

enum Kind { SWORD, SHIELD, HEART, POWER }

const COL_SWORD := Color(0.82, 0.82, 0.86, 0.95)
const COL_SHIELD := Color(0.55, 0.72, 0.9, 0.95)
const COL_HEART := Color(0.85, 0.25, 0.3, 0.95)
## Éclair doré : utilisé pour la "puissance" d'une troupe/d'un campement
## (voir world_map_controller.gd _selection_stats/_refresh_village_panel et
## village_marker.gd power_score) — une 4e icône distincte de épée/bouclier/
## cœur pour cette statistique agrégée (PV × dégâts/s), afin qu'elle ne soit
## pas confondue avec l'Attaque brute (épée).
const COL_POWER := Color(0.95, 0.78, 0.25, 0.95)

var kind: int = Kind.SWORD


func _ready() -> void:
	custom_minimum_size = Vector2(14, 14)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Bug corrigé : un HBoxContainer étire par défaut chaque enfant sur TOUTE
	# la hauteur de la rangée (axe transversal, même bug déjà rencontré sur
	# Hud.make_close_button et le cadre du portrait de dialogue) — dans la
	# side bar d'un campement, le bouton "+/-" à côté (plus haut que 14px)
	# étirait ces icônes bien au-delà de leur hauteur carrée, les déformant
	# visiblement. SHRINK_CENTER les fige à leur taille minimale carrée,
	# centrées dans la rangée quelle que soit la hauteur des autres enfants.
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	resized.connect(queue_redraw)


func set_kind(k: int) -> void:
	if kind == k:
		return
	kind = k
	queue_redraw()


func _draw() -> void:
	match kind:
		Kind.SWORD:
			_draw_sword()
		Kind.SHIELD:
			_draw_shield()
		Kind.HEART:
			_draw_heart()
		Kind.POWER:
			_draw_power()


func _draw_sword() -> void:
	var w: float = size.x
	var h: float = size.y
	# Lame : losange allongé, pointe en haut — plus reconnaissable qu'un
	# triangle plein à cette taille (16px), surtout une fois la garde ajoutée.
	var blade := PackedVector2Array([
		Vector2(w * 0.5, h * 0.02), Vector2(w * 0.64, h * 0.52),
		Vector2(w * 0.5, h * 0.64), Vector2(w * 0.36, h * 0.52),
	])
	draw_colored_polygon(blade, COL_SWORD)
	draw_line(Vector2(w * 0.16, h * 0.64), Vector2(w * 0.84, h * 0.64), COL_SWORD, h * 0.12)
	draw_line(Vector2(w * 0.5, h * 0.66), Vector2(w * 0.5, h * 0.86), COL_SWORD, h * 0.15)
	draw_circle(Vector2(w * 0.5, h * 0.9), h * 0.09, COL_SWORD)


func _draw_shield() -> void:
	var w: float = size.x
	var h: float = size.y
	var pts := PackedVector2Array([
		Vector2(w * 0.5, h * 0.05), Vector2(w * 0.9, h * 0.22), Vector2(w * 0.9, h * 0.52),
		Vector2(w * 0.5, h * 0.95), Vector2(w * 0.1, h * 0.52), Vector2(w * 0.1, h * 0.22),
	])
	draw_colored_polygon(pts, COL_SHIELD)


func _draw_heart() -> void:
	var w: float = size.x
	var h: float = size.y
	var cx: float = w * 0.5
	var top_y: float = h * 0.3
	var r: float = w * 0.24
	draw_circle(Vector2(cx - r, top_y), r, COL_HEART)
	draw_circle(Vector2(cx + r, top_y), r, COL_HEART)
	var pts := PackedVector2Array([
		Vector2(cx - w * 0.44, top_y), Vector2(cx, h * 0.92), Vector2(cx + w * 0.44, top_y),
	])
	draw_colored_polygon(pts, COL_HEART)


func _draw_power() -> void:
	var w: float = size.x
	var h: float = size.y
	var bolt := PackedVector2Array([
		Vector2(w * 0.58, h * 0.02), Vector2(w * 0.22, h * 0.58), Vector2(w * 0.46, h * 0.58),
		Vector2(w * 0.38, h * 0.98), Vector2(w * 0.8, h * 0.4), Vector2(w * 0.52, h * 0.4),
	])
	draw_colored_polygon(bolt, COL_POWER)
