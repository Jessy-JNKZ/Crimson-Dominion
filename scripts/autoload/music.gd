extends Node

## Autoload "Music" : musique de bataille, jingles de victoire/défaite,
## ambiances de terrain et musique de fin, par-dessus la musique de scène
## (voir MusicUtil, groupe "scene_music"). La musique de scène n'est jamais
## arrêtée : elle est seulement baissée (ducking) le temps d'une bataille, puis
## remontée (voir end_session).
##
## Tirage aléatoire au lancement d'une bataille : parmi 3 morceaux pour un
## assaut, 2 pour la défense de l'Empire ; le Roi Démon a le sien.

const ASSAULT_TRACKS := [
	"res://audio/music/battle_assault_a.ogg",
	"res://audio/music/battle_assault_b.ogg",
	"res://audio/music/battle_assault_c.ogg",
]
const RAID_TRACKS := [
	"res://audio/music/battle_raid_a.ogg",
	"res://audio/music/battle_raid_b.ogg",
]
const DEMON_KING_TRACK := "res://audio/music/battle_demon_king.ogg"
const VICTORY_JINGLE := "res://audio/music/jingle_victory.ogg"
const DEFEAT_JINGLE := "res://audio/music/jingle_defeat.ogg"
const ENDING_TRACK := "res://audio/music/le_dominion_des_cendres.ogg"
## Ambiance de fond par terrain du mini-jeu (voir BattleMap.TERRAIN_GROUND) ;
## un terrain absent d'ici reste sans ambiance.
const AMBIENCE := {
	"storm": "res://audio/ambience/storm.ogg",
	"forest": "res://audio/ambience/forest.ogg",
	"ruins": "res://audio/ambience/tombs.ogg",
	"canyon": "res://audio/ambience/tombs.ogg",
}

const BATTLE_DB := -7.0
const JINGLE_DB := -4.0
const ENDING_DB := -5.0
const AMBIENCE_DB := -16.0
const SILENT_DB := -60.0

var _battle: AudioStreamPlayer
var _jingle: AudioStreamPlayer
var _ambience: AudioStreamPlayer
var _ending: AudioStreamPlayer
var _ambience_key: String = ""
var _scene_ducked: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_battle = _make_player()
	_jingle = _make_player()
	_ambience = _make_player()
	_ending = _make_player()
	# Un changement de scène (menu, Empire, Carte) coupe tout ce qui a été lancé ici.
	get_tree().root.child_entered_tree.connect(func(n: Node) -> void:
		if n != self and not (n is Window):
			reset_all()
	)


func _make_player() -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Music"
	p.volume_db = SILENT_DB
	add_child(p)
	return p


func _load(path: String, loop: bool) -> AudioStream:
	if not ResourceLoader.exists(path):
		return null
	var s: AudioStream = load(path)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = loop
	return s


## Musique choisie pour une bataille : "raid" (défense de l'Empire) ou
## "assault" ; le Roi Démon a toujours la sienne.
func pick_battle_track(kind: String, enemy_race: String) -> String:
	if enemy_race == "demon_king":
		return DEMON_KING_TRACK
	var pool: Array = RAID_TRACKS if kind == "raid" else ASSAULT_TRACKS
	return String(pool[_rng.randi_range(0, pool.size() - 1)])


func start_battle(kind: String, enemy_race: String) -> void:
	var stream: AudioStream = _load(pick_battle_track(kind, enemy_race), true)
	if stream == null:
		return
	_duck_scene(true)
	_jingle.stop()
	_battle.stream = stream
	_battle.volume_db = SILENT_DB
	_battle.play()
	_fade(_battle, BATTLE_DB, 1.2)


## Fond sonore du terrain courant du mini-jeu ("" ou terrain sans ambiance :
## coupe l'ambiance en cours).
func set_ambience(terrain: String) -> void:
	if terrain == _ambience_key:
		return
	_ambience_key = terrain
	if not AMBIENCE.has(terrain):
		_fade(_ambience, SILENT_DB, 0.8, true)
		return
	var stream: AudioStream = _load(String(AMBIENCE[terrain]), true)
	if stream == null:
		return
	_ambience.stream = stream
	_ambience.volume_db = SILENT_DB
	_ambience.play()
	_fade(_ambience, AMBIENCE_DB, 1.2)


## Fin de bataille : la musique de combat et l'ambiance s'arrêtent, le
## jingle de victoire ou de défaite prend le relais.
func play_jingle(victory: bool) -> void:
	_fade(_battle, SILENT_DB, 0.6, true)
	set_ambience("")
	var stream: AudioStream = _load(VICTORY_JINGLE if victory else DEFEAT_JINGLE, false)
	if stream == null:
		return
	_duck_scene(true)
	_jingle.stream = stream
	_jingle.volume_db = JINGLE_DB
	_jingle.play()


## Termine la "session" de bataille : coupe tout et remonte la musique de
## scène. Sans effet si rien n'a été lancé.
func end_session() -> void:
	_fade(_ending, SILENT_DB, 1.5, true)
	_fade(_battle, SILENT_DB, 0.8, true)
	_fade(_jingle, SILENT_DB, 1.2, true)
	set_ambience("")
	_duck_scene(false)


## Musique de la cinématique de fin (après le Roi Démon) : remplace la musique
## de scène, qui reste baissée.
func play_ending() -> void:
	var stream: AudioStream = _load(ENDING_TRACK, true)
	if stream == null:
		return
	_fade(_battle, SILENT_DB, 0.6, true)
	set_ambience("")
	_duck_scene(true)
	_ending.stream = stream
	_ending.volume_db = SILENT_DB
	_ending.play()
	_fade(_ending, ENDING_DB, 2.0)


func _duck_scene(duck: bool) -> void:
	if duck == _scene_ducked:
		return
	_scene_ducked = duck
	for p in get_tree().get_nodes_in_group("scene_music"):
		if is_instance_valid(p):
			_fade(p as AudioStreamPlayer, SILENT_DB if duck else 0.0, 1.0)


func _fade(player: AudioStreamPlayer, target_db: float, duration: float, stop_at_end: bool = false) -> void:
	if not player.playing and stop_at_end:
		return
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(player, "volume_db", target_db, duration)
	if stop_at_end:
		tw.tween_callback(player.stop)


## Coupe immédiatement musique de bataille, jingle, ambiance et fin : appelé à
## chaque changement de scène (les lecteurs de la scène précédente sont libérés
## avec elle, la nouvelle scène lance sa propre musique).
func reset_all() -> void:
	for p in [_battle, _jingle, _ambience, _ending]:
		p.stop()
		p.volume_db = SILENT_DB
	_ambience_key = ""
	_scene_ducked = false
