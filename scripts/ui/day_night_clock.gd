extends HBoxContainer

## Icône jour/nuit (soleil le jour, croissant de lune la nuit) suivie de
## l'heure in-game "HH:MM" (voir TimeManager) — même widget réutilisé dans
## la barre du haut de l'Empire (Hud) et de la Carte du monde
## (WorldMapController), mis à jour par set_time() depuis le rafraîchissement
## de chacune (même convention que mood_smiley.gd : piloté depuis l'extérieur,
## pas abonné directement à TimeManager, pour rester un simple composant
## visuel réutilisable sans dépendance cachée).
##
## Pas de class_name : instancié via preload(...).new(), comme mood_smiley.gd
## — évite d'attendre un passage d'import de l'éditeur headless juste pour
## enregistrer un nouveau nom de classe global.

const COL_SUN := Color(0.95, 0.78, 0.25, 1.0)
const COL_MOON := Color(0.75, 0.82, 0.95, 1.0)

var _is_night: bool = false
var _icon: Control
var _label: Label


func _ready() -> void:
	# STOP (pas la valeur par défaut) + info-bulle statique : signalé à
	# l'audit UI — le bonus jour/nuit (+50%/-25% sur la production ET les
	# dégâts d'assaut, voir TimeManager.night_multiplier) n'était expliqué
	# nulle part près de cette horloge elle-même, seulement dans le texte des
	# lignes de ressources des panneaux Sang/Ressources (Hud.make_resource_list_row).
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = Loc.t("La production de l'Empire et les dégâts d'assaut varient selon l'heure : +50% la nuit, -25% le jour.")
	add_theme_constant_override("separation", 4)
	_icon = Control.new()
	_icon.custom_minimum_size = Vector2(18, 18)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.draw.connect(_draw_icon)
	add_child(_icon)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", Hud.RESOURCE_LABEL_FONT_SIZE)
	add_child(_label)
	set_time(TimeManager.hour, TimeManager.is_night())


func set_time(hour: float, is_night: bool) -> void:
	var h: int = int(hour)
	var m: int = int((hour - float(h)) * 60.0)
	_label.text = "%02d:%02d" % [h, m]
	_label.add_theme_color_override("font_color", UiTheme.COL_TEXT if is_night else UiTheme.COL_TEXT_DIM)
	if _is_night != is_night or not _icon.is_node_ready():
		_is_night = is_night
		_icon.queue_redraw()


## draw_circle/draw_line appelés directement sur `_icon` (pas self) : c'est
## bien SON signal "draw" qui a déclenché cet appel (voir _ready), et un
## CanvasItem ne peut dessiner que dans son propre espace local.
func _draw_icon() -> void:
	var center: Vector2 = _icon.size / 2.0
	var radius: float = minf(_icon.size.x, _icon.size.y) / 2.0 - 1.0
	if _is_night:
		_icon.draw_circle(center, radius, COL_MOON)
		# Croissant : un second disque décalé, dans la couleur du panneau
		# (mord visuellement le premier disque plutôt qu'un vrai booléen de
		# formes — pas d'accès direct à un CanvasItem "moins" en 2D Godot).
		_icon.draw_circle(center + Vector2(radius * 0.5, -radius * 0.2), radius * 0.82, UiTheme.COL_PANEL)
	else:
		_icon.draw_circle(center, radius * 0.62, COL_SUN)
		for i in range(8):
			var angle: float = TAU * float(i) / 8.0
			var dir: Vector2 = Vector2(cos(angle), sin(angle))
			_icon.draw_line(center + dir * radius * 0.78, center + dir * radius, COL_SUN, 2.0)
