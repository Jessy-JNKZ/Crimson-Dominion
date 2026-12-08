class_name TutorialHighlight
extends Control

## Contour doré pulsant dessiné autour d'un Control cible — signale au
## joueur, pendant tout le tutoriel, l'élément sur lequel cliquer ensuite
## (voir Hud.set_tutorial_highlight, piloté par empire_view._refresh_
## tutorial_highlight). `target` peut changer ou devenir null à tout moment
## (étape terminée, panneau fermé) : ce Control lui-même ne montre/masque
## rien, il se contente de ne rien dessiner tant qu'aucune cible valide et
## visible n'est fixée.

const PULSE_SPEED := 3.2
const BASE_MARGIN := 5.0
const PULSE_MARGIN := 4.0
const COLOR := Color(1.0, 0.82, 0.25, 0.95)

var target: Control = null
var _t: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_process(true)


func _process(delta: float) -> void:
	if target != null and is_instance_valid(target) and target.is_visible_in_tree():
		_t += delta
		queue_redraw()
	elif visible:
		queue_redraw() # une dernière frame pour effacer proprement


func _draw() -> void:
	if target == null or not is_instance_valid(target) or not target.is_visible_in_tree():
		return
	var pulse: float = 0.5 + 0.5 * sin(_t * PULSE_SPEED)
	var margin: float = BASE_MARGIN + pulse * PULSE_MARGIN
	# global_position/size sont dans l'espace ÉCRAN, comme ce Control lui-même
	# (plein cadre, sans offset ni échelle propre) — pas de conversion à faire.
	var rect := Rect2(target.global_position - Vector2(margin, margin), target.size + Vector2(margin, margin) * 2.0)
	var alpha: float = COLOR.a * (0.65 + 0.35 * pulse)
	draw_rect(rect, Color(COLOR.r, COLOR.g, COLOR.b, alpha), false, 3.0 + pulse * 1.5)
	# Petit repère en pointe au-dessus, pour attirer l'œil même sur un écran
	# chargé (voir demande explicite d'une "flèche ou contour animé").
	var arrow_center_x: float = rect.position.x + rect.size.x / 2.0
	var arrow_top: float = rect.position.y - 14.0 - pulse * 4.0
	var arrow_bottom: float = rect.position.y - 4.0
	var arrow := PackedVector2Array([
		Vector2(arrow_center_x - 7.0, arrow_top),
		Vector2(arrow_center_x + 7.0, arrow_top),
		Vector2(arrow_center_x, arrow_bottom),
	])
	draw_colored_polygon(arrow, Color(COLOR.r, COLOR.g, COLOR.b, alpha))
