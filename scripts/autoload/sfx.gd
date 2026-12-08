extends Node

## Autoload "Sfx" : catalogue d'événements sonores du jeu et lecture avec un
## petit pool de lecteurs (bus "SFX", donc soumis au curseur "Effets sonores"
## des Paramètres). Chaque événement (voir EVENTS) désigne un ou plusieurs
## fichiers (choisis au hasard pour éviter la répétition), un volume, une
## plage de hauteur et un délai minimal entre deux lectures.
##
## Sons : packs CC0 de Kenney (UI Audio, Impact Sounds, RPG Audio — voir
## audio/sfx/LICENSE_KENNEY.txt) et achat.mp3 fourni. Un fichier absent est
## ignoré sans erreur : on peut donc remplacer/ajouter des sons en éditant
## simplement ce catalogue.
##
## Tous les boutons du jeu reçoivent automatiquement un son de survol et de
## clic (voir _on_node_added) ; un bouton peut s'en exclure avec
## set_meta("sfx_silent", true).

const BASE := "res://audio/sfx/"
const POOL_SIZE := 14

## files : chemins relatifs à BASE ; db : volume ; pitch : [min, max] ;
## gap : secondes minimum entre deux lectures de cet événement.
const EVENTS := {
	# ------------------------------------------------------------ interface --
	"ui_hover": {"files": ["ui/rollover1.ogg", "ui/rollover2.ogg", "ui/rollover3.ogg"], "db": -20.0, "pitch": [0.95, 1.05], "gap": 0.05},
	"ui_click": {"files": ["ui/click1.ogg", "ui/click2.ogg", "ui/click3.ogg"], "db": -9.0, "pitch": [0.96, 1.04], "gap": 0.04},
	"ui_error": {"files": ["impact/impactTin_medium_000.ogg", "impact/impactTin_medium_001.ogg"], "db": -10.0, "pitch": [0.72, 0.8], "gap": 0.15},
	"ui_open": {"files": ["rpg/bookOpen.ogg"], "db": -9.0, "pitch": [0.98, 1.02], "gap": 0.1},
	"ui_close": {"files": ["rpg/bookClose.ogg"], "db": -9.0, "pitch": [0.98, 1.02], "gap": 0.1},
	"ui_confirm": {"files": ["rpg/metalLatch.ogg"], "db": -8.0, "pitch": [0.95, 1.05], "gap": 0.1},
	"ui_toggle": {"files": ["ui/switch1.ogg", "ui/switch2.ogg"], "db": -12.0, "pitch": [0.95, 1.05], "gap": 0.05},
	"ui_tick": {"files": ["ui/mouserelease1.ogg"], "db": -22.0, "pitch": [0.9, 1.1], "gap": 0.05},
	"ui_notify": {"files": ["impact/impactBell_heavy_000.ogg"], "db": -13.0, "pitch": [1.55, 1.65], "gap": 0.3},
	"banner_quest": {"files": ["impact/impactBell_heavy_002.ogg"], "db": -6.0, "pitch": [1.0, 1.0], "gap": 0.5},
	"banner_age": {"files": ["impact/impactBell_heavy_004.ogg"], "db": -3.0, "pitch": [0.8, 0.8], "gap": 0.5},
	"tech_badge": {"files": ["impact/impactGlass_light_001.ogg"], "db": -10.0, "pitch": [1.2, 1.2], "gap": 0.5},
	"pause_open": {"files": ["rpg/bookOpen.ogg"], "db": -8.0, "pitch": [0.85, 0.85], "gap": 0.2},
	# ------------------------------------------------------------- dialogues --
	"dlg_open": {"files": ["rpg/bookOpen.ogg"], "db": -10.0, "pitch": [0.9, 0.9], "gap": 0.2},
	"dlg_close": {"files": ["rpg/bookClose.ogg"], "db": -10.0, "pitch": [0.9, 0.9], "gap": 0.2},
	"dlg_blip": {"files": ["ui/click5.ogg"], "db": -26.0, "pitch": [0.9, 1.1], "gap": 0.045},
	"dlg_choice": {"files": ["ui/click2.ogg"], "db": -8.0, "pitch": [0.9, 0.9], "gap": 0.1},
	# ---------------------------------------------------------------- Empire --
	"build_place": {"files": ["impact/impactWood_heavy_000.ogg", "impact/impactWood_heavy_001.ogg", "impact/impactWood_heavy_002.ogg"], "db": -4.0, "pitch": [0.9, 1.05], "gap": 0.1},
	"build_complete": {"files": ["impact/impactBell_heavy_001.ogg"], "db": -6.0, "pitch": [1.0, 1.0], "gap": 0.3},
	"upgrade_start": {"files": ["rpg/chop.ogg"], "db": -6.0, "pitch": [0.9, 1.0], "gap": 0.2},
	"upgrade_done": {"files": ["impact/impactBell_heavy_003.ogg"], "db": -6.0, "pitch": [1.1, 1.1], "gap": 0.3},
	"building_destroy": {"files": ["impact/impactWood_heavy_003.ogg", "impact/impactPlate_heavy_002.ogg"], "db": -4.0, "pitch": [0.8, 0.9], "gap": 0.2},
	"building_pick": {"files": ["rpg/cloth1.ogg"], "db": -8.0, "pitch": [0.95, 1.05], "gap": 0.1},
	"building_drop": {"files": ["impact/impactWood_light_000.ogg", "impact/impactWood_light_001.ogg"], "db": -6.0, "pitch": [0.95, 1.05], "gap": 0.1},
	"grave_dig": {"files": ["impact/impactSoft_medium_000.ogg", "impact/impactSoft_medium_001.ogg", "impact/impactSoft_medium_002.ogg"], "db": -5.0, "pitch": [0.85, 1.0], "gap": 0.1},
	"tomb_open": {"files": ["rpg/creak1.ogg", "rpg/creak2.ogg"], "db": -3.0, "pitch": [0.7, 0.8], "gap": 0.5},
	"purchase": {"files": ["ui/achat.mp3"], "db": -8.0, "pitch": [1.0, 1.0], "gap": 0.15},
	"coins": {"files": ["rpg/handleCoins.ogg", "rpg/handleCoins2.ogg"], "db": -8.0, "pitch": [0.95, 1.05], "gap": 0.1},
	"craft": {"files": ["rpg/metalPot1.ogg", "rpg/metalPot2.ogg", "rpg/metalPot3.ogg"], "db": -8.0, "pitch": [0.9, 1.1], "gap": 0.1},
	"servant_assign": {"files": ["rpg/cloth2.ogg", "rpg/cloth3.ogg"], "db": -10.0, "pitch": [0.95, 1.05], "gap": 0.08},
	"servant_evolve": {"files": ["impact/impactBell_heavy_003.ogg"], "db": -8.0, "pitch": [1.3, 1.3], "gap": 0.4},
	"queue_add": {"files": ["rpg/bookPlace1.ogg", "rpg/bookPlace2.ogg"], "db": -10.0, "pitch": [0.95, 1.05], "gap": 0.08},
	"queue_cancel": {"files": ["rpg/bookFlip1.ogg"], "db": -10.0, "pitch": [0.9, 1.0], "gap": 0.08},
	"unit_trained": {"files": ["rpg/drawKnife1.ogg"], "db": -8.0, "pitch": [0.95, 1.05], "gap": 0.15},
	"tech_start": {"files": ["rpg/bookFlip2.ogg"], "db": -8.0, "pitch": [0.9, 0.9], "gap": 0.2},
	"tech_done": {"files": ["impact/impactGlass_medium_000.ogg"], "db": -6.0, "pitch": [1.0, 1.0], "gap": 0.3},
	"guild_reward": {"files": ["rpg/handleCoins.ogg"], "db": -6.0, "pitch": [1.0, 1.0], "gap": 0.3},
	"night_falls": {"files": ["impact/impactBell_heavy_000.ogg"], "db": -8.0, "pitch": [0.6, 0.6], "gap": 1.0},
	"day_breaks": {"files": ["impact/impactGlass_light_000.ogg"], "db": -12.0, "pitch": [0.8, 0.8], "gap": 1.0},
	# ------------------------------------------------------- Carte du monde --
	"troop_send": {"files": ["rpg/beltHandle1.ogg"], "db": -8.0, "pitch": [0.95, 1.05], "gap": 0.15},
	"troop_recall": {"files": ["rpg/beltHandle2.ogg"], "db": -8.0, "pitch": [0.95, 1.05], "gap": 0.15},
	"troop_arrive": {"files": ["impact/footstep_grass_000.ogg", "impact/footstep_grass_001.ogg", "impact/footstep_grass_002.ogg"], "db": -8.0, "pitch": [0.9, 1.0], "gap": 0.2},
	"assault_launch": {"files": ["rpg/drawKnife3.ogg"], "db": -4.0, "pitch": [0.85, 0.85], "gap": 0.3},
	"raid_arrive": {"files": ["impact/impactPlate_heavy_004.ogg"], "db": -4.0, "pitch": [0.8, 0.8], "gap": 0.5},
	"raid_repelled": {"files": ["impact/impactMetal_heavy_001.ogg"], "db": -5.0, "pitch": [1.0, 1.0], "gap": 0.5},
	"raid_breach": {"files": ["impact/impactWood_heavy_004.ogg"], "db": -3.0, "pitch": [0.65, 0.65], "gap": 0.5},
	"ending_rumble": {"files": ["impact/impactSoft_heavy_000.ogg"], "db": -2.0, "pitch": [0.4, 0.4], "gap": 1.0},
	# --------------------------------------------- mini-jeu de commandement --
	"mg_open": {"files": ["impact/impactPlate_heavy_000.ogg"], "db": -4.0, "pitch": [0.8, 0.8], "gap": 0.5},
	"mg_phase_transition": {"files": ["impact/impactBell_heavy_003.ogg"], "db": -6.0, "pitch": [0.75, 0.75], "gap": 0.4},
	"mg_choice_0": {"files": ["impact/impactPlate_medium_000.ogg", "impact/impactPlate_medium_001.ogg"], "db": -6.0, "pitch": [0.95, 1.05], "gap": 0.1},
	"mg_choice_1": {"files": ["rpg/drawKnife2.ogg"], "db": -6.0, "pitch": [0.95, 1.05], "gap": 0.1},
	"mg_choice_2": {"files": ["impact/impactMetal_heavy_000.ogg"], "db": -4.0, "pitch": [0.8, 0.85], "gap": 0.1},
	"mg_move_hold": {"files": ["impact/impactPlate_light_000.ogg"], "db": -10.0, "pitch": [0.9, 1.0], "gap": 0.2},
	"mg_move_advance": {"files": ["impact/footstep_grass_003.ogg", "impact/footstep_grass_004.ogg"], "db": -8.0, "pitch": [0.9, 1.0], "gap": 0.2},
	"mg_move_charge": {"files": ["impact/impactPunch_medium_000.ogg"], "db": -6.0, "pitch": [0.85, 0.95], "gap": 0.2},
	"mg_move_flank": {"files": ["rpg/cloth4.ogg"], "db": -8.0, "pitch": [0.9, 1.0], "gap": 0.2},
	"mg_move_retreat": {"files": ["impact/footstep_snow_000.ogg", "impact/footstep_snow_001.ogg"], "db": -10.0, "pitch": [0.9, 1.0], "gap": 0.2},
	"mg_good": {"files": ["impact/impactGlass_medium_001.ogg"], "db": -6.0, "pitch": [1.0, 1.0], "gap": 0.2},
	"mg_bad": {"files": ["impact/impactPunch_heavy_000.ogg"], "db": -4.0, "pitch": [0.8, 0.8], "gap": 0.2},
	"mg_neutral": {"files": ["impact/impactSoft_medium_001.ogg"], "db": -10.0, "pitch": [0.9, 0.9], "gap": 0.2},
	"mg_win_crushing": {"files": ["impact/impactBell_heavy_004.ogg"], "db": -3.0, "pitch": [1.0, 1.0], "gap": 0.5},
	"mg_win": {"files": ["impact/impactBell_heavy_002.ogg"], "db": -4.0, "pitch": [1.0, 1.0], "gap": 0.5},
	"mg_lose_advantage": {"files": ["impact/impactWood_heavy_002.ogg"], "db": -4.0, "pitch": [0.8, 0.8], "gap": 0.5},
	"mg_lose": {"files": ["impact/impactWood_heavy_004.ogg"], "db": -3.0, "pitch": [0.6, 0.6], "gap": 0.5},
	"fx_firework": {"files": ["impact/impactGlass_light_002.ogg"], "db": -14.0, "pitch": [1.3, 1.6], "gap": 0.08},
	"fx_pop": {"files": ["impact/impactGeneric_light_001.ogg"], "db": -12.0, "pitch": [1.4, 1.7], "gap": 0.1},
	"mg_loss_toll": {"files": ["impact/impactBell_heavy_000.ogg"], "db": -7.0, "pitch": [0.5, 0.5], "gap": 0.5},
}

var _players: Array[AudioStreamPlayer] = []
var _cache: Dictionary = {}
var _last_played: Dictionary = {}
var _next: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	get_tree().node_added.connect(_on_node_added)
	TechManager.tech_researched.connect(func(_id: String) -> void: play("tech_done"))
	TimeManager.is_night_changed.connect(func(is_night: bool) -> void: play("night_falls" if is_night else "day_breaks"))


## Joue l'événement `id`. pitch_mult/db_offset ajustent ponctuellement (ex. le
## bip de dialogue plus grave pour le Roi Démon).
func play(id: String, pitch_mult: float = 1.0, db_offset: float = 0.0) -> void:
	var info: Dictionary = EVENTS.get(id, {})
	if info.is_empty():
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - float(_last_played.get(id, -100.0)) < float(info["gap"]):
		return
	var files: Array = info["files"]
	var stream: AudioStream = _stream(String(files[randi() % files.size()]))
	if stream == null:
		return
	_last_played[id] = now
	var player: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	player.stream = stream
	player.volume_db = float(info["db"]) + db_offset
	var pitch_range: Array = info["pitch"]
	player.pitch_scale = randf_range(float(pitch_range[0]), float(pitch_range[1])) * pitch_mult
	player.play()


func _stream(rel_path: String) -> AudioStream:
	if not _cache.has(rel_path):
		var path: String = BASE + rel_path
		_cache[rel_path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[rel_path]


## Fichiers référencés par le catalogue et introuvables (pour les tests).
func missing_files() -> Array[String]:
	var missing: Array[String] = []
	for id in EVENTS:
		for f in EVENTS[id]["files"]:
			if not ResourceLoader.exists(BASE + String(f)):
				missing.append(String(f))
	return missing


func _on_node_added(n: Node) -> void:
	if n is BaseButton and not n.has_meta("sfx_silent"):
		var b: BaseButton = n
		b.mouse_entered.connect(func() -> void:
			if not b.disabled:
				play("ui_hover")
		)
		b.pressed.connect(func() -> void: play("ui_click"))
