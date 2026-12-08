extends Control

## Petit visage (souriant/neutre/en colère) représentant l'Humeur du peuple
## (voir ArmyManager.mood) dans la barre du haut, à côté du bouton
## Population — remplace le texte "Humeur : X%" qui vivait auparavant dans
## le panneau Population (voir Hud._refresh_population_panel), retiré de là
## pour rester visible en permanence sans avoir à ouvrir ce panneau.
## Dessiné procéduralement (pas d'asset fourni) plutôt qu'une police à
## glyphes colorés (peu fiable selon la police du thème) : un simple visage
## vectoriel, teinté par palier plutôt qu'un dégradé continu, pour rester
## lisible d'un coup d'œil.
##
## Pas de class_name : instancié via preload(...).new() (voir Hud.gd),
## ce qui évite d'avoir à attendre un passage d'import de l'éditeur headless
## juste pour enregistrer un nouveau nom de classe global.

const COL_HAPPY := Color(0.4, 0.78, 0.36, 1.0)
const COL_NEUTRAL := Color(0.85, 0.72, 0.22, 1.0)
const COL_ANGRY := Color(0.82, 0.24, 0.2, 1.0)
const COL_FACE_LINE := Color(0.12, 0.08, 0.06, 0.85)

var _mood: float = 1.0


func _ready() -> void:
	custom_minimum_size = Vector2(22, 22)
	# STOP (pas IGNORE) : signalé à l'audit UI — l'Humeur n'était visible que
	# via ce visage à 3 états (souriant/neutre/en colère) et un changement de
	# couleur du nombre de Population, sans jamais afficher le pourcentage
	# exact nulle part dans le jeu. STOP permet à ce Control de recevoir le
	# survol nécessaire à l'info-bulle posée dans set_mood ci-dessous.
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = Loc.t("Humeur : %d%%") % int(round(_mood * 100.0))


func set_mood(mood: float) -> void:
	# Toujours mise à jour, même si le redessin est ignoré ci-dessous (mood
	# quasi inchangé) : l'info-bulle doit rester exacte à tout instant.
	tooltip_text = Loc.t("Humeur : %d%%") % int(round(mood * 100.0))
	if absf(_mood - mood) < 0.001:
		return
	_mood = mood
	queue_redraw()


func _draw() -> void:
	var center: Vector2 = size / 2.0
	var radius: float = minf(size.x, size.y) / 2.0 - 1.5
	var face_color: Color = COL_HAPPY if _mood > ArmyManager.MOOD_THRESHOLD_HIGH else (COL_NEUTRAL if _mood >= ArmyManager.MOOD_THRESHOLD_LOW else COL_ANGRY)
	draw_circle(center, radius, face_color)
	draw_arc(center, radius, 0.0, TAU, 28, COL_FACE_LINE, 1.2, true)

	var eye_dx: float = radius * 0.38
	var eye_y: float = center.y - radius * 0.18
	draw_circle(Vector2(center.x - eye_dx, eye_y), radius * 0.13, COL_FACE_LINE)
	draw_circle(Vector2(center.x + eye_dx, eye_y), radius * 0.13, COL_FACE_LINE)

	# Bouche tracée comme une simple parabole plutôt qu'un arc de cercle
	# (dont le sens de courbure, en repère Y-vers-le-bas, prête facilement à
	# confusion) : curve > 0 creuse le milieu vers le bas (sourire, "∪"),
	# curve < 0 le bombe vers le haut (grimace, "∩"), curve = 0 une ligne
	# plate (neutre).
	var mouth_y: float = center.y + radius * 0.28
	var mouth_w: float = radius * 0.85
	var curve: float = 0.0
	if _mood > ArmyManager.MOOD_THRESHOLD_HIGH:
		curve = radius * 0.35
	elif _mood < ArmyManager.MOOD_THRESHOLD_LOW:
		curve = -radius * 0.35
	var pts := PackedVector2Array()
	var n := 10
	for i in range(n + 1):
		var t: float = float(i) / float(n)
		var x: float = center.x + lerp(-mouth_w / 2.0, mouth_w / 2.0, t)
		var y: float = mouth_y + curve * (1.0 - pow(2.0 * t - 1.0, 2.0))
		pts.append(Vector2(x, y))
	draw_polyline(pts, COL_FACE_LINE, 1.8, true)
