extends Control
## Cadre de l'assaut : seules les quatre bordures peuvent être étirées.

const TOP := preload("res://assets/images/ui/assault_frame/cadrehaut.png")
const BOTTOM := preload("res://assets/images/ui/assault_frame/cadrebas.png")
const LEFT := preload("res://assets/images/ui/assault_frame/cadregauche.png")
const RIGHT := preload("res://assets/images/ui/assault_frame/cadredroit.png")
const TOP_LEFT := preload("res://assets/images/ui/assault_frame/decohautgauche.png")
const TOP_RIGHT := preload("res://assets/images/ui/assault_frame/decohautdroite.png")
const TOP_CENTER := preload("res://assets/images/ui/assault_frame/decohautcentre.png")
const CORNER := preload("res://assets/images/ui/assault_frame/décoclassique.png")
const HORIZONTAL := preload("res://assets/images/ui/assault_frame/decohorizontale.png")
const VERTICAL := preload("res://assets/images/ui/assault_frame/decovertical.png")

const INSET := 44.0
const BORDER := 24.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 200.0 or h < 200.0:
		return
	var factor := minf(1.0, minf(w / 1600.0, h / 900.0))
	var x := INSET * factor
	var y := INSET * factor
	var border := BORDER * factor
	var right := w - x
	var bottom := h - y
	# Les extrémités se recouvrent volontairement sous les ornements.
	draw_texture_rect(TOP, Rect2(x, y, w - 2.0 * x, border), false)
	draw_texture_rect(BOTTOM, Rect2(x, bottom - border, w - 2.0 * x, border), false)
	draw_texture_rect(LEFT, Rect2(x, y, border, h - 2.0 * y), false)
	draw_texture_rect(RIGHT, Rect2(right - border, y, border, h - 2.0 * y), false)

	_draw_ornament(TOP_LEFT, Vector2(56.0 * factor, 56.0 * factor), 108.0 * factor)
	_draw_ornament(TOP_RIGHT, Vector2(w - 56.0 * factor, 56.0 * factor), 108.0 * factor)
	_draw_ornament(TOP_CENTER, Vector2(w * 0.5, 56.0 * factor), 108.0 * factor)
	_draw_ornament(CORNER, Vector2(56.0 * factor, h - 56.0 * factor), 82.0 * factor)
	_draw_ornament(CORNER, Vector2(w - 56.0 * factor, h - 56.0 * factor), 82.0 * factor)
	_draw_ornament(HORIZONTAL, Vector2(w * 0.5, h - 56.0 * factor), 58.0 * factor)
	_draw_ornament(VERTICAL, Vector2(56.0 * factor, h * 0.5), 60.0 * factor)
	_draw_ornament(VERTICAL, Vector2(w - 56.0 * factor, h * 0.5), 60.0 * factor)


func _draw_ornament(texture: Texture2D, center: Vector2, height: float) -> void:
	var aspect: float = float(texture.get_width()) / float(texture.get_height())
	var ornament_size := Vector2(height * aspect, height)
	draw_texture_rect(texture, Rect2(center - ornament_size * 0.5, ornament_size), false)
