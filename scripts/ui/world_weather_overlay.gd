extends Control

## Effets météo plein écran sur la Carte du monde (voir WeatherManager), même
## patron que night_tint.gd : sa propre CanvasLayer de calque 1, sous le Hud,
## ajoutée dans WorldMapController._ready(). Réutilise les mêmes sprites que le
## mini-jeu d'assaut (voir BattleMap._draw_fog/_draw_storm) pour que la météo
## se reconnaisse visuellement d'un écran à l'autre — c'est d'ailleurs cette
## même valeur (WeatherManager.current) qui est transmise en contexte de
## bataille (voir VillageMarker.battle_context) pour que le mini-jeu d'assaut
## affiche EXACTEMENT la météo en cours sur la carte.
##
## Pas de class_name : instancié via preload(...).new(), comme night_tint.gd.

const DECOR_DIR := "res://assets/images/battle/"

var _weather: String = "sunny"
var _anim_t: float = 0.0
var _bolt_alpha: float = 0.0
var _bolt_cooldown: float = 5.0
var _bolt_x: float = 0.5
var _bolt_name: String = "eclaire"
static var _tex_cache: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sync_to_viewport()
	get_viewport().size_changed.connect(_sync_to_viewport)
	_set_weather(WeatherManager.current)
	WeatherManager.weather_changed.connect(_set_weather)


func _sync_to_viewport() -> void:
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size


func _set_weather(weather: String) -> void:
	_weather = weather
	queue_redraw()


static func _tex(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[path]


func _process(delta: float) -> void:
	if _weather == "sunny":
		return
	_anim_t += delta
	if _weather == "storm":
		_bolt_alpha = maxf(0.0, _bolt_alpha - delta * 2.2)
		_bolt_cooldown -= delta
		if _bolt_cooldown <= 0.0:
			_bolt_cooldown = randf_range(5.0, 9.0)
			_bolt_alpha = 1.0
			_bolt_x = randf_range(0.2, 0.8)
			_bolt_name = ["eclaire", "eclaire2", "eclaire3"][randi() % 3]
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 0.0 or h <= 0.0:
		return
	match _weather:
		"rain":
			_draw_rain(w, h, 0.16)
		"storm":
			_draw_rain(w, h, 0.28)
			_draw_bolt(w, h)
		"fog":
			_draw_fog(w, h)


func _draw_rain(w: float, h: float, alpha: float) -> void:
	draw_rect(Rect2(0, 0, w, h), Color(0.05, 0.06, 0.1, alpha * 0.6))
	var t: Texture2D = _tex(DECOR_DIR + "pluiefaible.png")
	if t == null:
		return
	var tile_h: float = h * 1.15
	var tile_w: float = tile_h * float(t.get_width()) / float(t.get_height())
	var scroll: float = fmod(_anim_t * 260.0, tile_h)
	var x: float = 0.0
	while x < w:
		draw_texture_rect(t, Rect2(x, scroll - tile_h, tile_w, tile_h), false, Color(1, 1, 1, alpha))
		draw_texture_rect(t, Rect2(x, scroll, tile_w, tile_h), false, Color(1, 1, 1, alpha))
		x += tile_w


func _draw_bolt(w: float, h: float) -> void:
	if _bolt_alpha <= 0.0:
		return
	var bolt: Texture2D = _tex(DECOR_DIR + _bolt_name + ".png")
	if bolt != null:
		var bh: float = h * 0.95
		var bw: float = bh * float(bolt.get_width()) / float(bolt.get_height())
		draw_texture_rect(bolt, Rect2(w * _bolt_x - bw * 0.5, 0, bw, bh), false, Color(1, 1, 1, _bolt_alpha * 0.75))
	draw_rect(Rect2(0, 0, w, h), Color(0.8, 0.85, 1.0, _bolt_alpha * 0.12))


func _draw_fog(w: float, h: float) -> void:
	var names := ["brume1", "brume2", "brume3", "brume4"]
	for i in range(names.size()):
		var t: Texture2D = _tex(DECOR_DIR + names[i] + ".png")
		if t == null:
			continue
		var ht: float = h * 0.5
		var wd: float = ht * float(t.get_width()) / float(t.get_height())
		var speed: float = 10.0 + 4.0 * float(i)
		var x: float = fmod(float(i) * w * 0.3 + _anim_t * speed, w + wd) - wd
		draw_texture_rect(t, Rect2(x, h * (0.15 + 0.18 * float(i)), wd, ht), false, Color(1, 1, 1, 0.35))
