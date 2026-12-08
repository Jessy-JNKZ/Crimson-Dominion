class_name IsoCamera
extends Camera2D

## Caméra pan/zoom réutilisable pour les vues en 3/4 (Empire, Assaut, Carte
## du monde) : glisser avec le bouton gauche (sur une zone vide — les
## bâtiments/nœuds/villages captent leurs propres clics avant que l'événement
## n'arrive ici), central ou droit ; molette pour zoomer ; flèches/WASD pour
## se déplacer. Les limites (limit_left/right/top/bottom) peuvent être
## bornées sur la zone jouable via set_bounds() pour éviter de dériver dans
## le vide.
##
## Le glisser gauche n'engage qu'après CLICK_DRAG_THRESHOLD pixels de
## mouvement, pour rester compatible avec un clic ponctuel ailleurs (ex.
## confirmer un placement de bâtiment dans empire_view.gd, qui applique le
## même seuil sur le relâchement pour distinguer un clic d'un glisser — sans
## dépendre de l'état interne de cette caméra). Le clic droit sert aussi
## ailleurs à annuler un placement : ça reste sans conflit, ce geste étant
## instantané sur l'appui, tandis que le glisser ne fait que suivre le
## mouvement ensuite. Zoom et glisser ignorent les clics/molette démarrés
## au-dessus d'un panneau d'interface, pour que la molette dans un menu
## n'agisse plus sur la caméra en dessous.

const CLICK_DRAG_THRESHOLD := 6.0

@export var pan_speed: float = 900.0
@export var zoom_step: float = 0.1
@export var min_zoom: float = 0.45
@export var max_zoom: float = 1.5

var _dragging: bool = false
var _pending_button: int = -1
var _press_pos: Vector2
var _drag_start_mouse: Vector2
var _drag_start_cam: Vector2


func _ready() -> void:
	make_current()


func set_bounds(top_left: Vector2, bottom_right: Vector2, margin: float = 250.0) -> void:
	limit_left = int(top_left.x - margin)
	limit_top = int(top_left.y - margin)
	limit_right = int(bottom_right.x + margin)
	limit_bottom = int(bottom_right.y + margin)


## true seulement si le Control survolé fait partie d'un vrai panneau
## d'interface (Hud, menus, panneaux de la Carte du monde — tous des
## CanvasLayer), pas des boutons invisibles superposés aux bâtiments/
## gisements/villages pour capter leurs clics (ceux-ci vivent sous un
## Node2D du monde, jamais sous un CanvasLayer) : sans cette distinction,
## survoler un simple bâtiment bloquait zoom et glisser.
func _is_mouse_over_ui() -> bool:
	var hovered: Control = get_viewport().gui_get_hovered_control()
	if hovered == null:
		return false
	var n: Node = hovered
	while n != null:
		if n is CanvasLayer:
			return true
		n = n.get_parent()
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_MIDDLE or event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				if _is_mouse_over_ui():
					return
				_pending_button = event.button_index
				_press_pos = event.position
				_dragging = false
			elif event.button_index == _pending_button:
				_pending_button = -1
				_dragging = false
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			if not _is_mouse_over_ui():
				_zoom_by(zoom_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			if not _is_mouse_over_ui():
				_zoom_by(-zoom_step)
	elif event is InputEventMouseMotion and _pending_button != -1:
		if not _dragging and (event.position - _press_pos).length() >= CLICK_DRAG_THRESHOLD:
			_dragging = true
			_drag_start_mouse = event.position
			_drag_start_cam = position
		if _dragging:
			var delta: Vector2 = (event.position - _drag_start_mouse) / zoom.x
			position = _drag_start_cam - delta
			_clamp_to_limits()


func _zoom_by(amount: float) -> void:
	var z: float = clampf(zoom.x + amount, min_zoom, max_zoom)
	zoom = Vector2(z, z)


## Borne `position` elle-même aux limites (voir set_bounds), en plus du
## bornage déjà appliqué par Camera2D à l'AFFICHAGE seul. Bug corrigé
## (signalé : après un dézoom complet + glisser + un rezoom, la caméra ne
## répond plus ni à la souris ni aux flèches) : dézoomée au maximum, la vue
## dépasse largement les limites — Camera2D borne alors ce qui est affiché,
## mais `position` (cette propriété Node2D brute, jamais bornée par Camera2D
## elle-même) continuait de dériver librement à chaque pixel glissé, sans le
## moindre effet visible puisque déjà hors-limites. Une fois `position`
## dérivée à des dizaines de milliers de pixels au-delà des bornes, la
## rezoomer ne suffisait plus à s'en approcher : tout glissement ou
## déplacement au clavier ultérieur restait, lui aussi, sans effet visible
## (toujours bien au-delà des limites affichées). En clampant `position`
## elle-même ici (glisser) et dans _process (flèches), elle ne peut plus
## jamais s'éloigner plus que ce que Camera2D affiche réellement.
func _clamp_to_limits() -> void:
	position.x = clampf(position.x, float(limit_left), float(limit_right))
	position.y = clampf(position.y, float(limit_top), float(limit_bottom))


## Bug corrigé (signalé : "les touches saisies dans la console agissent sur
## le jeu, comme les mouvements de caméra") : Input.is_key_pressed()
## ci-dessous interroge l'état MATÉRIEL brut de la touche, entièrement
## indépendant du focus/de la consommation d'événements Godot — taper
## "w"/"a"/"s"/"d" (ou même les flèches, utilisées pour l'historique) dans
## un champ de texte comme celui de la Console de développement (voir
## DevConsole._input_line) déplaçait donc AUSSI la caméra en même temps,
## quoi que fasse ce champ avec la touche par ailleurs.
func _is_typing() -> bool:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	return focus_owner is LineEdit or focus_owner is TextEdit


func _process(delta: float) -> void:
	if _is_typing():
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
		dir.y += 1.0
	if dir != Vector2.ZERO:
		position += dir.normalized() * pan_speed * delta / zoom.x
		_clamp_to_limits()
