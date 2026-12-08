extends Node

## Autoload "SettingsManager". Volumes audio (bus Master/Music/SFX) et
## plein écran, persistés dans user://settings.json et appliqués dès le
## démarrage (avant même le menu principal).

signal settings_changed

const SAVE_PATH := "user://settings.json"

## Résolutions proposées dans Paramètres (fenêtré ; en plein écran, la
## résolution native de l'écran est utilisée quoi qu'il arrive).
const AVAILABLE_RESOLUTIONS := [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

var master_volume: float = 1.0
var music_volume: float = 1.0
var sfx_volume: float = 1.0
var fullscreen: bool = true
var resolution: Vector2i = Vector2i(1920, 1080)
## Multiplicateur de vitesse d'affichage des dialogues (voir Hud.
## TYPING_CHARS_PER_SEC/_process) — ajouté suite à l'audit UI : cette vitesse
## était jusqu'ici une constante fixe, sans réglage possible. 1.0 = vitesse
## d'origine inchangée.
var text_speed: float = 1.0


func _ready() -> void:
	_load_settings()
	_apply_settings()


## F11 bascule le plein écran depuis n'importe quel écran du jeu, en plus
## de la case à cocher du panneau Paramètres (les deux pilotent le même
## réglage persisté).
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		set_fullscreen(not fullscreen)


func set_master_volume(v: float) -> void:
	master_volume = clampf(v, 0.0, 1.0)
	_apply_settings()
	_save_settings()


func set_music_volume(v: float) -> void:
	music_volume = clampf(v, 0.0, 1.0)
	_apply_settings()
	_save_settings()


func set_sfx_volume(v: float) -> void:
	sfx_volume = clampf(v, 0.0, 1.0)
	_apply_settings()
	_save_settings()


func set_fullscreen(v: bool) -> void:
	fullscreen = v
	_apply_settings()
	_save_settings()


## Ne s'applique visuellement qu'en mode fenêtré (le plein écran utilise
## toujours la résolution native de l'écran) ; reste mémorisée pour la
## prochaine fois que le joueur repasse en fenêtré.
func set_resolution(res: Vector2i) -> void:
	resolution = res
	_apply_settings()
	_save_settings()


func set_text_speed(v: float) -> void:
	text_speed = clampf(v, 0.5, 3.0)
	settings_changed.emit()
	_save_settings()


func _apply_settings() -> void:
	_set_bus_volume("Master", master_volume)
	_set_bus_volume("Music", music_volume)
	_set_bus_volume("SFX", sfx_volume)
	if not Engine.is_editor_hint():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		if not fullscreen:
			DisplayServer.window_set_size(resolution)
			var screen_size: Vector2i = DisplayServer.screen_get_size()
			DisplayServer.window_set_position((screen_size - resolution) / 2)
	settings_changed.emit()


func _set_bus_volume(bus_name: String, linear: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.0001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))


func _save_settings() -> void:
	var data := {
		"master_volume": master_volume,
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
		"fullscreen": fullscreen,
		"resolution_x": resolution.x,
		"resolution_y": resolution.y,
		"text_speed": text_speed,
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "\t"))
		f.close()


func _load_settings() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	master_volume = float(parsed.get("master_volume", master_volume))
	music_volume = float(parsed.get("music_volume", music_volume))
	sfx_volume = float(parsed.get("sfx_volume", sfx_volume))
	fullscreen = bool(parsed.get("fullscreen", fullscreen))
	resolution = Vector2i(int(parsed.get("resolution_x", resolution.x)), int(parsed.get("resolution_y", resolution.y)))
	text_speed = float(parsed.get("text_speed", text_speed))
