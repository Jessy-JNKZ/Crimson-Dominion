extends Button

## Emplacement de file d'entraînement encore libre, représenté par un simple
## rectangle en pointillé plutôt qu'un "+" plein (voir Hud._build_queue_slot_box)
## — le distingue visuellement d'une case de serviteur (voir
## Hud._rebuild_servant_slots) : celle-ci représente une capacité de FILE
## d'entraînement (ArmyManager.MAX_QUEUE emplacements, PROPRES à ce
## bâtiment, voir Building.train_queue), pas un emplacement de service déjà
## matérialisé.
##
## Pas de class_name : instancié via preload(...).new() (voir hud.gd), comme
## mood_smiley.gd — évite d'attendre un passage d'import de l'éditeur headless
## juste pour enregistrer un nouveau nom de classe global.

const DASH_COLOR := Color(0.72, 0.62, 0.4, 0.6)
const DASH_COLOR_HOVER := Color(0.86, 0.72, 0.4, 0.95)

var _hovered: bool = false


func _ready() -> void:
	flat = true
	focus_mode = Control.FOCUS_NONE
	var empty_sb := StyleBoxEmpty.new()
	add_theme_stylebox_override("normal", empty_sb)
	add_theme_stylebox_override("hover", empty_sb)
	add_theme_stylebox_override("pressed", empty_sb)
	add_theme_stylebox_override("focus", empty_sb)
	add_theme_stylebox_override("disabled", empty_sb)
	resized.connect(queue_redraw)
	mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
	mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())


func _draw() -> void:
	var s: Vector2 = size
	if s.x <= 0.0 or s.y <= 0.0:
		return
	var inset := 2.0
	var top_left := Vector2(inset, inset)
	var top_right := Vector2(s.x - inset, inset)
	var bottom_right := Vector2(s.x - inset, s.y - inset)
	var bottom_left := Vector2(inset, s.y - inset)
	var color: Color = DASH_COLOR_HOVER if (_hovered and not disabled) else DASH_COLOR
	draw_dashed_line(top_left, top_right, color, 1.5, 4.0)
	draw_dashed_line(top_right, bottom_right, color, 1.5, 4.0)
	draw_dashed_line(bottom_right, bottom_left, color, 1.5, 4.0)
	draw_dashed_line(bottom_left, top_left, color, 1.5, 4.0)
