class_name BattleMap
extends Control

signal unit_portrait_pressed(unit_id: String)
signal enemy_portrait_pressed(group: Dictionary)

## Carte du mini-jeu de commandement (voir CombatMinigame) : sol texturé et
## décor selon le terrain de la bataille (colline, forêt, rivière, pont,
## palissade, brume, murailles, canyon, ruines, marais, orage), le camp ennemi
## en toile de fond, et une pastille par type d'unité — vos unités à gauche
## (portrait de l'unité + effectif), l'ennemi à droite (portrait de son chef +
## part de sa force). La taille d'une pastille est proportionnelle à sa part
## de puissance. La troupe du joueur s'anime selon la manœuvre choisie (tenir,
## avancer, charger, contourner, se replier).

const PLAYER_START := Vector2(0.19, 0.50)
const ENEMY_POS := Vector2(0.80, 0.52)
const MOVES := {
	"hold": Vector2(0.19, 0.50),
	"advance": Vector2(0.34, 0.50),
	"charge": Vector2(0.47, 0.48),
	"flank": Vector2(0.82, 0.88),
	"retreat": Vector2(0.17, 0.58),
}
const FLANK_WAYPOINT := Vector2(0.48, 0.90)
## Échelle de la troupe selon la manœuvre (elle se resserre en mouvement).
const MOVE_SCALES := {"hold": 1.0, "advance": 0.9, "charge": 0.8, "flank": 0.65, "retreat": 1.0}
## Décalage horizontal (fraction de largeur) appliqué au DÉCOR de terrain et
## au camp ennemi (voir scene_pan/_place) — le champ de bataille "glisse" pour
## refléter la manœuvre plutôt que de rester figé pendant que seule la troupe
## du joueur bouge. Positif = décor poussé vers la droite (ex. se replier
## révèle le terrain plus loin derrière l'ennemi, qui avance dedans).
const MOVE_TERRAIN_PAN := {"hold": 0.0, "advance": -0.05, "charge": -0.09, "flank": 0.0, "retreat": 0.22}
## Décalage horizontal (fraction) de la troupe ennemie elle-même (voir
## enemy_offset), INDÉPENDANT du décor : se replier attire l'ennemi vers le
## joueur (négatif), charger le repousse légèrement (positif) — jamais assez
## pour quitter sa zone, juste de quoi vendre l'échange.
const MOVE_ENEMY_OFFSET := {"hold": Vector2.ZERO, "advance": Vector2(0.03, 0), "charge": Vector2(0.05, 0), "flank": Vector2.ZERO, "retreat": Vector2(-0.20, 0)}
const TOKEN_SPACING := Vector2(108.0, 98.0)

const UNIT_PORTRAIT_DIR := "res://assets/images/units/"
const RACE_PORTRAIT_DIR := "res://assets/images/villages/"
const CAMP_SPRITE_TEMPLATE := "res://assets/images/world_map/village_%s_1.png"
const DEMON_KING_PORTRAIT := "res://assets/images/characters/roi_demon_framed.png"
const DEMON_KING_CAMP := "res://assets/images/world_map/roi_demon.png"
const FRAME_PATH := "res://assets/images/ui/frame_unit_gold.png"
const DECOR_DIR := "res://assets/images/battle/"
const GROUND_PATHS := {
	"plains": "res://assets/images/world_map/ground_plains.png",
	"forest": "res://assets/images/world_map/ground_forest.png",
	"sand": "res://assets/images/world_map/ground_sand.png",
	"mountain": "res://assets/images/world_map/ground_mountain.png",
	"water": "res://assets/images/world_map/ground_water.png",
	"demonic": "res://assets/images/world_map/ground_demonic.png",
	"vampiric": "res://assets/images/world_map/ground_vampiric.png",
}
## Sol de base de chaque terrain ("plains" = celui de la race ennemie, voir
## RACE_GROUND).
const TERRAIN_GROUND := {
	"plains": "plains", "hill": "plains", "forest": "forest", "river": "plains",
	"fort": "plains", "fog": "plains", "walls": "vampiric", "canyon": "mountain",
	"ruins": "plains", "marsh": "sand", "storm": "plains", "bridge": "plains",
	"rain": "plains",
}
const RACE_GROUND := {"demon": "demonic", "demon_king": "demonic", "saurien": "sand", "nain": "mountain", "elf": "forest", "mort_vivant": "vampiric"}
## Teinte du portrait d'un groupe ennemi selon son trait dominant, pour
## distinguer ses groupes (ils partagent le portrait du chef de leur race).
const TAG_TINTS := {
	"tank": Color(0.72, 0.78, 0.95), "fast": Color(1.0, 0.82, 0.68),
	"ranged": Color(0.78, 1.0, 0.8), "flying": Color(0.85, 0.82, 1.1), "melee": Color(1, 1, 1),
}

static var _tex_cache: Dictionary = {}

var terrain: String = "plains"
var player_pos: Vector2 = PLAYER_START:
	set(v):
		player_pos = v
		queue_redraw()
var player_scale: float = 1.0:
	set(v):
		player_scale = v
		queue_redraw()
var flash_color: Color = Color(1, 1, 1, 0.0):
	set(v):
		flash_color = v
		queue_redraw()
## Teinte persistante posée sur toute la carte pour la phase de bataille en
## cours (voir CombatMinigame.PHASE_INFO/_show_phase_transition) — contrairement
## à flash_color (bref, sur un choix), reste affichée tant que la phase ne
## change pas, pour que l'écran entier se ressente différemment d'une phase à
## l'autre plutôt que de rester visuellement identique du début à la fin.
var phase_tint: Color = Color(0, 0, 0, 0.0):
	set(v):
		phase_tint = v
		queue_redraw()
## Décalage du DÉCOR de terrain et du camp ennemi (voir MOVE_TERRAIN_PAN,
## _draw_terrain, _draw_camp) — le champ de bataille lui-même glisse pour
## suivre la manœuvre en cours, remis à 0 entre deux manches (voir
## reset_stage).
var scene_pan: float = 0.0:
	set(v):
		scene_pan = v
		queue_redraw()
## Décalage de la troupe ennemie elle-même (voir MOVE_ENEMY_OFFSET), distinct
## de scene_pan : le camp (bâtiments) suit le décor, la troupe peut avancer ou
## reculer indépendamment de lui.
var enemy_offset: Vector2 = Vector2.ZERO:
	set(v):
		enemy_offset = v
		queue_redraw()

var _player_groups: Array = []
var _enemy_groups: Array = []
var _enemy_race: String = "human"
var _accent: Color = UiTheme.COL_GOLD
var _tween: Tween
var _anim_t: float = 0.0
var _bolt_alpha: float = 0.0
var _bolt_x: float = 0.5
var _bolt_name: String = "eclaire"
var _bolt_cooldown: float = 1.5
var _ally_caption: String = ""
## Pourcentage AFFICHÉ de chaque groupe adverse (voir _draw_cluster), animé
## vers sa vraie valeur (share x remaining) plutôt que de sauter dessus d'un
## coup — voir update_groups/_sync_enemy_shown/_process.
var _enemy_shown: Array[float] = []
var _foe_caption: String = ""
## --- Animations de combat (voir show_hits, _process, _draw_cluster) ---------
## Éclat blanc/rouge d'un groupe qui vient d'être touché : clé "e<i>" (ennemi)
## ou "p<i>" (joueur), valeur 1 -> 0 (voir _process).
var _hit_flash: Dictionary = {}
## Élan des deux camps vers l'adversaire à chaque manche (0 = au repos, 1 = au
## contact), voir _strike_lunge.
var _lunge_p: float = 0.0
var _lunge_e: float = 0.0
## Nombres flottants ("-38 %", "ANÉANTI !") : {pos, text, color, size, age, life}
## — dessinés ici plutôt qu'en nœuds Label, pour suivre le décalage de secousse
## et disparaître avec la carte sans rien à libérer.
var _pops: Array = []
## Impacts en attente : {delay, apply: Callable} — laisse la charge des troupes
## se voir AVANT que les dégâts ne s'affichent (voir show_hits).
var _pending_hits: Array = []
## Secousse de la scène (pixels), décroît vers 0 — voir _process/_draw.
var _shake: float = 0.0
## Horloge d'apparition des pions (voir _draw_cluster) : les groupes tombent en
## place l'un après l'autre à l'ouverture, plutôt que d'être là d'emblée.
var _setup_time: float = 0.0
var _last_player_px: Vector2 = Vector2.ZERO
var _trail_distance: float = 0.0
## Effets narratifs propres à la manche, dessinés sans créer de nœuds.
var _scenario_id: String = ""
var _scenario_time: float = 0.0
var _scenario_shots: Array[Dictionary] = []


func play_scenario_intro(scenario_id: String) -> void:
	_scenario_id = scenario_id
	_scenario_time = 0.0
	_build_scenario_shots()
	queue_redraw()


func stop_scenario_intro() -> void:
	_scenario_id = ""
	_scenario_shots.clear()
	queue_redraw()


func _scenario_origin(preferred_tag: String) -> Vector2:
	for i in range(_enemy_groups.size()):
		var group: Dictionary = _enemy_groups[i]
		if preferred_tag in group.get("tags", []) and float(group.get("remaining", 1.0)) > 0.0015:
			return _group_pos(false, i) + Vector2(0, -18)
	return _cluster_center(false) + Vector2(0, -18)


func _build_scenario_shots() -> void:
	_scenario_shots.clear()
	var kind: String = ""
	var tag: String = ""
	var count: int = 0
	match _scenario_id:
		"volley":
			kind = "arrow"
			tag = "ranged"
			count = 14
		"siege_engines":
			kind = "fire"
			tag = "ranged"
			count = 3
		"sorcery":
			kind = "arcane"
			tag = "ranged"
			count = 5
		"cavalry", "war_beasts":
			kind = "charge"
			tag = "fast"
			count = 5
		"fog_ambush", "skirmish":
			kind = "shadow"
			tag = "fast"
			count = 4
		"shield_wall", "chief", "standard", "reserves", "reinforcements":
			kind = "rally"
			count = 3
	if count == 0 or size.x <= 0.0 or size.y <= 0.0:
		return
	var origin: Vector2 = _scenario_origin(tag)
	var target_center: Vector2 = _cluster_center(true)
	for i in range(count):
		var spread: float = (float(i % 5) - 2.0) * 16.0
		var row: float = float(i / 5) * 13.0
		var start: Vector2 = origin + Vector2(spread * 0.5, row)
		var target: Vector2 = target_center + Vector2(spread * 1.3, row - 12.0)
		if kind == "rally":
			start = _cluster_center(false)
			target = start
		_scenario_shots.append({"kind": kind, "start": start, "target": target, "delay": float(i) * (0.095 if kind == "arrow" else 0.24), "duration": 0.9 if kind == "arrow" else 1.15})


func _scenario_point(shot: Dictionary, t: float) -> Vector2:
	var start: Vector2 = shot["start"]
	var target: Vector2 = shot["target"]
	var kind: String = shot["kind"]
	if kind == "charge" or kind == "shadow":
		return start.lerp(target, t)
	var control: Vector2 = (start + target) * 0.5 + Vector2(0, -minf(size.y * 0.38, 130.0))
	return start * (1.0 - t) * (1.0 - t) + control * 2.0 * (1.0 - t) * t + target * t * t


func _draw_scenario_effects() -> void:
	for shot: Dictionary in _scenario_shots:
		var t: float = (_scenario_time - float(shot["delay"])) / float(shot["duration"])
		if t < 0.0 or t > 1.0:
			continue
		var kind: String = shot["kind"]
		var pos: Vector2 = _scenario_point(shot, t)
		if kind == "rally":
			var radius: float = 24.0 + t * 100.0
			draw_arc(pos, radius, 0.0, TAU, 40, Color(1.0, 0.72, 0.25, (1.0 - t) * 0.65), 3.0)
			continue
		if kind == "charge" or kind == "shadow":
			var trail_color: Color = Color(0.87, 0.71, 0.43, 0.7) if kind == "charge" else Color(0.66, 0.67, 0.84, 0.55)
			for j in range(3):
				var tail: Vector2 = _scenario_point(shot, maxf(0.0, t - 0.08 * float(j + 1)))
				draw_line(pos + Vector2(0, 9.0 * float(j - 1)), tail + Vector2(0, 9.0 * float(j - 1)), trail_color * (1.0 - float(j) * 0.22), 3.0)
			draw_circle(pos, 4.0 if kind == "charge" else 7.0, trail_color)
			continue
		if kind == "arcane" or kind == "fire":
			var glow: Color = Color(0.7, 0.4, 1.0, 0.55) if kind == "arcane" else Color(1.0, 0.37, 0.06, 0.75)
			draw_circle(pos, 14.0 if kind == "fire" else 12.0, glow * 0.35)
			draw_circle(pos, 6.0, glow)
			draw_circle(pos, 2.5, Color(1, 0.92, 0.67, 0.9))
			continue
		# Hampe et pointe orientées selon la tangente de l'arc.
		var tangent: Vector2 = (_scenario_point(shot, minf(1.0, t + 0.025)) - _scenario_point(shot, maxf(0.0, t - 0.025))).normalized()
		var side: Vector2 = tangent.orthogonal()
		draw_line(pos - tangent * 15.0, pos, Color(0.28, 0.16, 0.08), 3.0)
		draw_line(pos - tangent * 13.0, pos, Color(0.95, 0.82, 0.55), 1.2)
		draw_colored_polygon(PackedVector2Array([pos + tangent * 5.0, pos - tangent * 2.0 + side * 3.0, pos - tangent * 2.0 - side * 3.0]), Color(0.9, 0.91, 0.85))


static func tex(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[path]


func _init() -> void:
	custom_minimum_size = Vector2(0, 340)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	# En continu pour toute la durée de vie de cette carte (un unique
	# affichage modal d'au plus une dizaine de pastilles) : voir _process, qui
	# anime aussi bien la brume/l'orage que le pourcentage affiché de chaque
	# groupe adverse (voir _enemy_shown/update_groups) — plus simple et plus
	# robuste qu'activer/désactiver le dessin au gré de ce qui a besoin
	# d'être animé à un instant donné.
	set_process(true)


func setup(player_groups: Array, enemy_groups: Array, accent: Color, ally_caption: String = "", foe_caption: String = "", enemy_race: String = "human") -> void:
	_ally_caption = ally_caption if ally_caption != "" else Loc.t("Votre armée")
	_foe_caption = foe_caption if foe_caption != "" else Loc.t("Ennemi")
	_player_groups = player_groups
	_enemy_groups = enemy_groups
	_enemy_race = enemy_race
	_accent = accent
	player_pos = _start_pos()
	_sync_enemy_shown(true)
	_setup_time = _anim_t
	queue_redraw()


## Remplace les groupes affichés (voir CombatMinigame, appelé à chaque manche :
## la troupe du joueur comme l'armée adverse évoluent au fil de la bataille,
## voir CombatTactics.player_profile/apply_enemy_losses) — le pourcentage
## adverse ne saute pas instantanément à sa nouvelle valeur, il glisse vers
## elle (voir _enemy_shown/_process).
func update_groups(player_groups: Array, enemy_groups: Array) -> void:
	_player_groups = player_groups
	_enemy_groups = enemy_groups
	_sync_enemy_shown(false)
	queue_redraw()


## `reset_to_target` (setup, une bataille toute neuve) affiche d'emblée les
## vrais pourcentages, sans glisser depuis rien — seules les mises à jour EN
## COURS DE BATAILLE (update_groups) doivent s'animer.
func _sync_enemy_shown(reset_to_target: bool) -> void:
	_enemy_shown.resize(_enemy_groups.size())
	for i in range(_enemy_groups.size()):
		var g: Dictionary = _enemy_groups[i]
		var target: float = float(g["share"]) * float(g.get("remaining", 1.0))
		if reset_to_target or i >= _enemy_shown.size():
			_enemy_shown[i] = target


func set_terrain(kind: String) -> void:
	terrain = kind if TERRAIN_GROUND.has(kind) else "plains"
	player_pos = _start_pos()
	queue_redraw()


func _start_pos() -> Vector2:
	if terrain == "hill":
		return Vector2(0.20, 0.50)
	if terrain == "walls":
		return Vector2(0.14, 0.56)
	return PLAYER_START


## Ancrage du CAMP ennemi (bâtiments, voir _draw_camp) — sur une colline,
## l'ennemi est en contrebas (plus bas à l'écran). Suit scene_pan : le camp
## fait partie du décor, il glisse avec lui.
func _enemy_base_pos() -> Vector2:
	var p: Vector2 = Vector2(0.80, 0.66) if terrain == "hill" else ENEMY_POS
	return Vector2(p.x + scene_pan, p.y)


## Position de la TROUPE ennemie (voir _draw_cluster) : l'ancrage du camp,
## déplacé par enemy_offset — indépendant de scene_pan, une manœuvre du joueur
## (voir MOVE_ENEMY_OFFSET) peut faire avancer ou reculer la troupe sans
## déplacer le camp lui-même.
func _enemy_cluster_pos() -> Vector2:
	return _enemy_base_pos() + enemy_offset


func _move_target(move: String) -> Vector2:
	if terrain == "hill" and move == "flank":
		return Vector2(0.82, 0.30)
	if terrain == "hill" and move == "hold":
		return Vector2(0.20, 0.50)
	if terrain == "walls":
		match move:
			"hold":
				return Vector2(0.14, 0.56)
			"flank":
				return Vector2(0.55, 0.86)
			"retreat":
				return Vector2(0.12, 0.56)
	return MOVES.get(move, PLAYER_START)


## Anime la troupe du joueur vers la position de la manœuvre choisie.
## Anime la troupe du joueur vers la position de la manœuvre choisie, ET fait
## réagir le reste de la scène (voir MOVE_TERRAIN_PAN/MOVE_ENEMY_OFFSET) : le
## décor de terrain glisse, la troupe ennemie avance ou recule — la manœuvre
## se lit sur tout l'écran, pas seulement sur le pion du joueur.
func move_player(move: String, duration: float = 1.0) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var target: Vector2 = _move_target(move)
	var scale_tween := create_tween()
	scale_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	scale_tween.tween_property(self, "player_scale", float(MOVE_SCALES.get(move, 1.0)), duration)
	if move == "flank":
		var waypoint: Vector2 = Vector2(0.50, 0.18) if terrain == "hill" else FLANK_WAYPOINT
		_tween.tween_property(self, "player_pos", waypoint, duration * 0.5).set_trans(Tween.TRANS_SINE)
		_tween.tween_property(self, "player_pos", target, duration * 0.5).set_trans(Tween.TRANS_SINE)
	else:
		_tween.tween_property(self, "player_pos", target, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var pan_tween := create_tween()
	pan_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	pan_tween.tween_property(self, "scene_pan", float(MOVE_TERRAIN_PAN.get(move, 0.0)), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var enemy_tween := create_tween()
	enemy_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	enemy_tween.tween_property(self, "enemy_offset", MOVE_ENEMY_OFFSET.get(move, Vector2.ZERO), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Remet la troupe du joueur, le décor et la troupe ennemie à leur disposition
## de départ — appelé entre deux manches (voir CombatMinigame._on_next_pressed).
func reset_player(duration: float = 0.5) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.set_parallel(true)
	_tween.tween_property(self, "player_pos", _start_pos(), duration)
	_tween.tween_property(self, "player_scale", 1.0, duration)
	_tween.tween_property(self, "scene_pan", 0.0, duration)
	_tween.tween_property(self, "enemy_offset", Vector2.ZERO, duration)


func flash(good: bool) -> void:
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var col: Color = Color(0.3, 0.9, 0.35, 0.28) if good else Color(0.95, 0.2, 0.2, 0.28)
	tw.tween_property(self, "flash_color", col, 0.15)
	tw.tween_property(self, "flash_color", Color(col.r, col.g, col.b, 0.0), 0.7)


## Centre PIXEL d'un camp, sans secousse ni élan (voir _draw pour ceux-là).
func _cluster_center(is_player: bool) -> Vector2:
	var pos: Vector2 = player_pos if is_player else _enemy_cluster_pos()
	return Vector2(size.x * pos.x, size.y * pos.y)


## Décalage d'un pion par rapport au centre de son camp : la grille de
## _draw_cluster, extraite pour que les effets (voir show_hits) puissent
## retrouver la position EXACTE d'un groupe sans la recalculer à leur façon.
func _slot_offset(i: int, n: int, is_player: bool, cluster_scale: float) -> Vector2:
	var max_cols: int = 2 if (is_player and terrain == "walls") else 3
	var cols: int = mini(max_cols, n)
	var rows: int = int(ceil(float(n) / float(cols)))
	var spacing: Vector2 = TOKEN_SPACING * cluster_scale
	var col_i: int = i % cols
	var row_i: int = i / cols
	var in_row: int = mini(cols, n - row_i * cols)
	return Vector2((float(col_i) - float(in_row - 1) * 0.5) * spacing.x, (float(row_i) - float(rows - 1) * 0.5) * spacing.y)


func _group_pos(is_player: bool, i: int) -> Vector2:
	var groups: Array = _player_groups if is_player else _enemy_groups
	return _cluster_center(is_player) + _slot_offset(i, groups.size(), is_player, player_scale if is_player else 1.0)


func _group_at(point: Vector2, is_player: bool) -> Dictionary:
	var groups: Array = _player_groups if is_player else _enemy_groups
	for i in range(groups.size() - 1, -1, -1):
		var group: Dictionary = groups[i]
		var center: Vector2 = _group_pos(is_player, i)
		center.y += sin(_anim_t * 2.2 + float(i) * 1.1 + (0.0 if is_player else 1.7)) * 2.2
		center.x += (_lunge_p * 26.0 * player_scale) if is_player else (-_lunge_e * 22.0)
		var scale: float = player_scale if is_player else 1.0
		var side: float = clampf(40.0 + 40.0 * float(group.get("share", 0.0)), 46.0, 70.0) * scale
		if Rect2(center - Vector2.ONE * side * 0.5, Vector2.ONE * side).has_point(point):
			return group
	return {}


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not _group_at(event.position, true).is_empty() or not _group_at(event.position, false).is_empty() else Control.CURSOR_ARROW
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var unit_id := String(_group_at(event.position, true).get("unit_id", ""))
		if unit_id != "":
			unit_portrait_pressed.emit(unit_id)
			accept_event()
		else:
			var enemy_group := _group_at(event.position, false)
			if not enemy_group.is_empty():
				enemy_portrait_pressed.emit(enemy_group)
				accept_event()


static func _ease_out_back(x: float) -> float:
	var c1: float = 1.70158
	var c3: float = c1 + 1.0
	return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)


## Les deux camps s'élancent l'un vers l'autre puis reculent : le choc se voit
## AVANT que les dégâts ne s'affichent (voir show_hits, dont les impacts
## partent avec un léger retard).
func _strike_lunge() -> void:
	var tw_p := create_tween()
	tw_p.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw_p.tween_property(self, "_lunge_p", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw_p.tween_property(self, "_lunge_p", 0.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tw_e := create_tween()
	tw_e.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw_e.tween_interval(0.08)
	tw_e.tween_property(self, "_lunge_e", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw_e.tween_property(self, "_lunge_e", 0.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Fait vivre une manche à l'écran (voir CombatMinigame._on_choice_pressed) :
## les deux camps s'élancent, puis chaque groupe adverse touché s'illumine, est
## balafré et affiche ce qu'il vient de perdre ; un groupe anéanti explose en
## débris ; les pertes du joueur secouent toute la scène.
## `enemy_hit` : {nom de groupe: fraction perdue} (voir
## CombatTactics.apply_enemy_losses) ; `player_lost` : nombre d'unités perdues
## par le joueur cette manche.
func show_hits(enemy_hit: Dictionary, player_lost: int) -> void:
	_strike_lunge()
	var order: int = 0
	for i in range(_enemy_groups.size()):
		var g: Dictionary = _enemy_groups[i]
		var group_name: String = String(g["name"])
		if not enemy_hit.has(group_name):
			continue
		var fraction: float = float(enemy_hit[group_name])
		if fraction <= 0.004:
			continue
		var annihilated: bool = float(g.get("remaining", 1.0)) <= 0.0015
		var index: int = i
		_pending_hits.append({"delay": 0.2 + 0.09 * float(order), "apply": func() -> void:
			if index >= _enemy_groups.size():
				return
			var pos: Vector2 = _group_pos(false, index)
			_hit_flash["e%d" % index] = 1.0
			if annihilated:
				_pops.append({"pos": pos + Vector2(0, -34), "text": Loc.t("ANÉANTI !"), "color": Color(1.0, 0.3, 0.25), "size": 22, "age": 0.0, "life": 1.7})
				Fx.blood_splash(self, pos, 36, 1.3)
				Fx.smoke(self, pos, 12, Color(0.3, 0.05, 0.08))
				_shake = maxf(_shake, 9.0)
				Sfx.play("mg_bad")
			else:
				_pops.append({"pos": pos + Vector2(0, -34), "text": "-%d %%" % int(round(fraction * 100.0)), "color": Color(1.0, 0.62, 0.42), "size": 20 if fraction >= 0.3 else 15, "age": 0.0, "life": 1.3})
				Fx.blood_splash(self, pos, 10 if fraction < 0.3 else 20)
				_shake = maxf(_shake, 3.0 + 8.0 * fraction)
		})
		order += 1
	if player_lost > 0:
		_pending_hits.append({"delay": 0.32, "apply": func() -> void:
			for i in range(_player_groups.size()):
				_hit_flash["p%d" % i] = 0.85
			var center: Vector2 = _cluster_center(true)
			_pops.append({"pos": center + Vector2(0, -76), "text": Loc.t("-%d unité(s)") % player_lost, "color": Color(1.0, 0.45, 0.4), "size": 20, "age": 0.0, "life": 1.5})
			Fx.embers(self, center, 90.0, 10)
			_shake = maxf(_shake, 4.0 + minf(10.0, float(player_lost) * 2.0))
		})


func _draw_pops(offset: Vector2) -> void:
	var font: Font = get_theme_default_font()
	for pop: Dictionary in _pops:
		var age: float = float(pop["age"])
		if age < 0.0:
			continue
		var life: float = float(pop["life"])
		var t: float = clampf(age / life, 0.0, 1.0)
		var rise: float = 36.0 * (1.0 - pow(1.0 - t, 2.0))
		var pop_scale: float = _ease_out_back(clampf(age / 0.2, 0.0, 1.0))
		var alpha: float = 1.0 if t < 0.6 else 1.0 - (t - 0.6) / 0.4
		var fsize: int = int(round(float(pop["size"]) * maxf(0.2, pop_scale)))
		var base: Vector2 = (pop["pos"] as Vector2) + offset + Vector2(0, -rise)
		var col: Color = pop["color"]
		var text: String = String(pop["text"])
		draw_string(font, base + Vector2(-100 + 2, 2), text, HORIZONTAL_ALIGNMENT_CENTER, 200, fsize, Color(0, 0, 0, alpha * 0.85))
		draw_string_outline(font, base + Vector2(-100, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 200, fsize, 4, Color(0.05, 0.02, 0.02, alpha))
		draw_string(font, base + Vector2(-100, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 200, fsize, Color(col.r, col.g, col.b, alpha))


# ------------------------------------------------------------------- dessin --
func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 0.0 or h <= 0.0:
		return
	_draw_ground(w, h)
	_draw_terrain(w, h)
	if terrain == "fog":
		_draw_fog(w, h)
	elif terrain == "storm":
		_draw_storm(w, h)
	elif terrain == "rain":
		_draw_rain(w, h)
	_draw_camp(w, h)
	# Secousse et élan des camps (voir show_hits) : appliqués aux SEULS pions et
	# nombres flottants — le décor reste posé, sans quoi ses bords se
	# découvriraient à chaque secousse.
	var shake_off := Vector2.ZERO
	if _shake > 0.05:
		shake_off = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake
	_draw_cluster(_enemy_groups, _cluster_center(false) + shake_off + Vector2(-_lunge_e * 22.0, 0.0), false)
	_draw_cluster(_player_groups, _cluster_center(true) + shake_off + Vector2(_lunge_p * 26.0 * player_scale, 0.0), true, player_scale)
	_draw_scenario_effects()
	_draw_pops(shake_off)
	draw_rect(Rect2(Vector2.ZERO, size), phase_tint)
	draw_rect(Rect2(Vector2.ZERO, size), flash_color)
	draw_rect(Rect2(Vector2.ZERO, size), UiTheme.COL_BORDER, false, 2.0)


## Fait glisser phase_tint vers `color` (voir CombatMinigame._show_phase_transition) —
## un fondu plutôt qu'un changement brut, pour que le passage d'une phase à
## l'autre se voie sans être un à-coup.
func animate_phase_tint(color: Color, duration: float = 0.9) -> void:
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "phase_tint", color, duration)


func _ground_key() -> String:
	var base: String = String(TERRAIN_GROUND.get(terrain, "plains"))
	if base == "plains" and terrain == "plains":
		return String(RACE_GROUND.get(_enemy_race, "plains"))
	return base


func _draw_ground(w: float, h: float) -> void:
	var ground: Texture2D = tex(String(GROUND_PATHS[_ground_key()]))
	if ground != null:
		# Textures partagées avec les tuiles de la Carte du monde (voir
		# GROUND_PATHS), peintes pour son plan isométrique — signalé "pas dans
		# le bon sens" une fois étirées ici en fond plat : tournées de 90° via
		# une transformation de canevas (la texture SOURCE n'est pas modifiée,
		# seul son tracé à l'écran l'est) pour s'aligner sur la vue de face du
		# champ de bataille. Le rectangle local (h, w) — dimensions inversées —
		# est ce que la rotation ramène exactement sur l'écran (w, h) une fois
		# tracé ; voir le rognage ci-dessous, qui suit la même logique que
		# l'ancien recadrage mais avec les deux axes échangés en conséquence.
		var tw: float = ground.get_width()
		var th: float = ground.get_height()
		var scale: float = h / tw
		var src_th: float = minf(th, w / scale)
		draw_set_transform(Vector2(w, 0), PI * 0.5, Vector2.ONE)
		draw_texture_rect_region(ground, Rect2(0, 0, h, w), Rect2(0, (th - src_th) * 0.5, tw, src_th), Color(0.62, 0.62, 0.62))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_rect(Rect2(0, 0, w, h), Color(0.13, 0.15, 0.10))
	draw_rect(Rect2(0, 0, w, h), Color(_accent.r, _accent.g, _accent.b, 0.05))


func _draw_sprite(path: String, center: Vector2, height: float) -> void:
	var t: Texture2D = tex(path)
	if t == null:
		return
	var ratio: float = float(t.get_width()) / float(t.get_height())
	draw_texture_rect(t, Rect2(center - Vector2(height * ratio * 0.5, height), Vector2(height * ratio, height)), false)


func _decor(sprite_name: String) -> String:
	return DECOR_DIR + sprite_name + ".png"


## Pose une liste de décors [nom, x (fraction), y_bas (fraction), hauteur px],
## triés par y croissant pour que les plus proches passent devant.
## `pan` (voir scene_pan) décale chaque décor horizontalement — un seul
## paramètre pour tout le calque de terrain plutôt qu'à corriger chaque
## position une par une.
func _place(items: Array, w: float, h: float, pan: float = 0.0) -> void:
	var sorted: Array = items.duplicate()
	sorted.sort_custom(func(a: Array, b: Array) -> bool: return float(a[2]) < float(b[2]))
	for it: Array in sorted:
		_draw_sprite(_decor(String(it[0])), Vector2(w * (float(it[1]) + pan), h * float(it[2])), float(it[3]))


func _draw_terrain(w: float, h: float) -> void:
	var pan: float = scene_pan
	match terrain:
		"hill":
			_place([["coline", 0.21, 0.97, h * 0.66], ["petitrocher", 0.41, 0.92, 38.0], ["buissonvert", 0.45, 0.98, 52.0], ["rocher", 0.60, 0.97, 50.0]], w, h, pan)
		"forest":
			_place([
				["arbre1", 0.42, 0.56, 165.0], ["arbre2", 0.49, 0.50, 180.0], ["arbremort", 0.56, 0.60, 175.0],
				["arbres", 0.45, 0.80, 170.0], ["arbre3", 0.54, 0.74, 160.0], ["arbre1", 0.50, 0.95, 150.0],
				["arbre2", 0.40, 0.96, 140.0], ["arbres", 0.58, 0.46, 140.0], ["souche", 0.47, 0.68, 52.0],
				["troncsol", 0.56, 0.90, 50.0], ["buissonrouge", 0.51, 0.72, 56.0], ["buissonvert", 0.44, 0.66, 46.0],
			], w, h, pan)
		"river", "bridge":
			var band := Rect2(w * (0.49 + pan) - 52.0, h * 0.24, 104.0, h * 0.78)
			var river_tex: Texture2D = tex(_decor("riviere"))
			if river_tex != null:
				draw_texture_rect(river_tex, band, false)
			if terrain == "river":
				_place([["gue", 0.49, 0.88, 150.0], ["petitrocher", 0.39, 0.94, 36.0], ["buissonrouge", 0.60, 0.97, 54.0]], w, h, pan)
			else:
				_place([["pont", 0.49, 0.82, 175.0], ["petitrocher", 0.40, 0.96, 36.0], ["buissonvert", 0.59, 0.97, 50.0]], w, h, pan)
		"fort":
			_place([
				["palissadedroit", 0.54, 0.42, 84.0], ["palissade", 0.54, 0.58, 88.0], ["palissadecourbe", 0.54, 0.76, 86.0],
				["palissadedroit", 0.54, 0.94, 88.0], ["tour", 0.49, 0.30, 140.0], ["petitrocher", 0.38, 0.92, 34.0],
			], w, h, pan)
		"walls":
			_place([
				["tour", 0.33, 0.34, 145.0], ["porte", 0.33, 0.64, 132.0], ["murangle", 0.33, 0.95, 105.0],
				["bellier", 0.52, 0.68, 84.0], ["echelle", 0.47, 0.90, 84.0],
			], w, h, pan)
		"canyon":
			_place([
				["falaise", 0.17, 0.25, 100.0], ["falaise", 0.49, 0.23, 100.0], ["falaise", 0.81, 0.25, 100.0],
				["petitefalaise", 0.33, 0.22, 85.0], ["petitefalaise", 0.66, 0.22, 85.0],
				["falaise", 0.14, 1.12, 115.0], ["petitefalaise", 0.36, 1.10, 105.0], ["falaise", 0.62, 1.12, 115.0],
				["petitefalaise", 0.88, 1.10, 105.0],
			], w, h, pan)
		"ruins":
			_place([
				["entreeruine", 0.45, 0.64, 125.0], ["ruinediagonal", 0.55, 0.90, 112.0], ["murangle", 0.53, 0.42, 86.0],
				["rocher", 0.40, 0.96, 56.0], ["petitrocher", 0.58, 0.62, 34.0], ["buissonrouge", 0.47, 0.88, 46.0],
			], w, h, pan)
		"marsh":
			_place([
				["flaque", 0.40, 0.70, 125.0], ["flaque2", 0.49, 0.52, 112.0], ["flaque", 0.53, 0.94, 105.0],
				["arbremort", 0.42, 0.98, 110.0], ["buissonvert", 0.58, 0.68, 44.0],
			], w, h, pan)
		_:
			_place([["petitrocher", 0.36, 0.92, 34.0], ["buissonvert", 0.41, 0.60, 48.0], ["rocher", 0.62, 0.97, 46.0], ["buissonrouge", 0.29, 0.70, 44.0]], w, h, pan)


## Nappes de brume qui dérivent lentement.
func _draw_fog(w: float, h: float) -> void:
	var names := ["brume1", "brume2", "brume3", "brume4", "brume2"]
	for i in range(names.size()):
		var t: Texture2D = tex(_decor(String(names[i])))
		if t == null:
			continue
		var ht: float = h * 0.42
		var wd: float = ht * float(t.get_width()) / float(t.get_height())
		var speed: float = 6.0 + 3.0 * float(i)
		var x: float = fmod(float(i) * w * 0.27 + _anim_t * speed, w + wd) - wd
		draw_texture_rect(t, Rect2(x, h * (0.22 + 0.13 * float(i)), wd, ht), false, Color(1, 1, 1, 0.5))


## Pluie (deux couches qui défilent) et éclairs occasionnels.
func _draw_storm(w: float, h: float) -> void:
	draw_rect(Rect2(0, 0, w, h), Color(0.04, 0.05, 0.11, 0.22))
	for layer in range(2):
		var t: Texture2D = tex(_decor("pluieforte" if layer == 0 else "pluiefaible"))
		if t == null:
			continue
		var tile_h: float = h * (0.95 if layer == 0 else 1.2)
		var tile_w: float = tile_h * float(t.get_width()) / float(t.get_height())
		var scroll: float = fmod(_anim_t * (420.0 if layer == 0 else 260.0), tile_h)
		var x: float = -float(layer) * 40.0
		while x < w:
			draw_texture_rect(t, Rect2(x, scroll - tile_h, tile_w, tile_h), false, Color(1, 1, 1, 0.32))
			draw_texture_rect(t, Rect2(x, scroll, tile_w, tile_h), false, Color(1, 1, 1, 0.32))
			x += tile_w
	if _bolt_alpha > 0.0:
		var bolt: Texture2D = tex(_decor(_bolt_name))
		if bolt != null:
			var bh: float = h * 0.9
			var bw: float = bh * float(bolt.get_width()) / float(bolt.get_height())
			draw_texture_rect(bolt, Rect2(w * _bolt_x - bw * 0.5, 0, bw, bh), false, Color(1, 1, 1, _bolt_alpha))
		draw_rect(Rect2(0, 0, w, h), Color(0.8, 0.85, 1.0, _bolt_alpha * 0.25))


## Pluie simple : une seule couche, sans éclairs ni teinte sombre marquée —
## variante plus douce de _draw_storm pour la météo "rain" (voir
## WeatherManager), l'orage restant réservé au scénario "storm" plus
## dramatique (voir CombatScenarios.SCENARIOS).
func _draw_rain(w: float, h: float) -> void:
	draw_rect(Rect2(0, 0, w, h), Color(0.06, 0.07, 0.11, 0.12))
	var t: Texture2D = tex(_decor("pluiefaible"))
	if t == null:
		return
	var tile_h: float = h * 1.1
	var tile_w: float = tile_h * float(t.get_width()) / float(t.get_height())
	var scroll: float = fmod(_anim_t * 220.0, tile_h)
	var x: float = 0.0
	while x < w:
		draw_texture_rect(t, Rect2(x, scroll - tile_h, tile_w, tile_h), false, Color(1, 1, 1, 0.22))
		draw_texture_rect(t, Rect2(x, scroll, tile_w, tile_h), false, Color(1, 1, 1, 0.22))
		x += tile_w


func _process(delta: float) -> void:
	_anim_t += delta
	if _scenario_id != "":
		var previous: float = _scenario_time
		_scenario_time += delta
		for shot: Dictionary in _scenario_shots:
			var impact: float = float(shot["delay"]) + float(shot["duration"])
			if previous < impact and _scenario_time >= impact:
				match String(shot["kind"]):
					"arrow", "charge", "shadow":
						Fx.dust(self, shot["target"], 3, Color(0.7, 0.62, 0.48))
					"fire":
						Fx.embers(self, shot["target"], 28.0, 8)
						Fx.dust(self, shot["target"], 7, Color(0.62, 0.42, 0.26))
					"arcane":
						Fx.sparkles(self, shot["target"], 6)
		if _scenario_time >= 3.5:
			_scenario_time = 0.0
			_build_scenario_shots()
	if terrain == "storm":
		_bolt_alpha = maxf(0.0, _bolt_alpha - delta * 2.2)
		_bolt_cooldown -= delta
		if _bolt_cooldown <= 0.0:
			_bolt_cooldown = randf_range(3.0, 6.5)
			_bolt_alpha = 1.0
			_bolt_x = randf_range(0.25, 0.75)
			_bolt_name = ["eclaire", "eclaire2", "eclaire3"][randi() % 3]
	# Rattrape le pourcentage AFFICHÉ de chaque groupe adverse vers sa vraie
	# valeur (voir update_groups) à vitesse constante (~0.35 de part par
	# seconde) : un groupe qui vient de perdre la moitié de sa force voit son
	# pourcentage glisser jusqu'en bas plutôt que de sauter dessus d'un coup.
	for i in range(mini(_enemy_shown.size(), _enemy_groups.size())):
		var g: Dictionary = _enemy_groups[i]
		var target: float = float(g["share"]) * float(g.get("remaining", 1.0))
		_enemy_shown[i] = move_toward(_enemy_shown[i], target, delta * 0.35)
	# Impacts en attente (voir show_hits), éclats qui s'éteignent, nombres
	# flottants qui vieillissent, secousse qui retombe.
	var still_pending: Array = []
	for hit: Dictionary in _pending_hits:
		hit["delay"] = float(hit["delay"]) - delta
		if float(hit["delay"]) <= 0.0:
			(hit["apply"] as Callable).call()
		else:
			still_pending.append(hit)
	_pending_hits = still_pending
	for key in _hit_flash.keys():
		var left: float = float(_hit_flash[key]) - delta * 2.2
		if left <= 0.0:
			_hit_flash.erase(key)
		else:
			_hit_flash[key] = left
	for pop: Dictionary in _pops:
		pop["age"] = float(pop["age"]) + delta
	_pops = _pops.filter(func(p: Dictionary) -> bool: return float(p["age"]) < float(p["life"]))
	_shake = maxf(0.0, _shake - delta * 24.0)
	# Sillage de poussière derrière la troupe du joueur pendant une manœuvre
	# (voir move_player) : un pion qui glisse sans rien soulever paraît collé
	# au décor.
	var player_px: Vector2 = _cluster_center(true)
	if _last_player_px != Vector2.ZERO:
		_trail_distance += player_px.distance_to(_last_player_px)
		if _trail_distance >= 34.0:
			_trail_distance = 0.0
			Fx.dust(self, player_px + Vector2(-34.0 * player_scale, 34.0 * player_scale), 4, Color(0.6, 0.52, 0.42))
	_last_player_px = player_px
	queue_redraw()


## Le camp ennemi en toile de fond, au-dessus de ses pastilles (pas pour la
## défense d'un Empire, où le décor est déjà celui des murailles).
func _draw_camp(w: float, h: float) -> void:
	if terrain == "walls":
		return
	var base: Vector2 = _enemy_base_pos()
	var pos: Vector2 = Vector2(w * base.x, h * base.y)
	var rows: int = int(ceil(float(_enemy_groups.size()) / 3.0))
	var bottom: float = pos.y - float(rows - 1) * TOKEN_SPACING.y * 0.5 - 78.0
	var path: String = DEMON_KING_CAMP if _enemy_race == "demon_king" else (CAMP_SPRITE_TEMPLATE % _enemy_race)
	_draw_sprite(path, Vector2(pos.x, maxf(bottom, 70.0)), 84.0)


func _portrait_for(group: Dictionary, is_player: bool) -> Texture2D:
	if is_player:
		return tex(UNIT_PORTRAIT_DIR + String(group.get("unit_id", "")) + ".png") if group.has("unit_id") else null
	if _enemy_race == "demon_king":
		return tex(DEMON_KING_PORTRAIT)
	return tex(RACE_PORTRAIT_DIR + _enemy_race + ".png")


func _draw_cluster(groups: Array, center: Vector2, is_player: bool, cluster_scale: float = 1.0) -> void:
	if groups.is_empty():
		return
	var n: int = groups.size()
	var max_cols: int = 2 if (is_player and terrain == "walls") else 3
	var cols: int = mini(max_cols, n)
	var rows: int = int(ceil(float(n) / float(cols)))
	var font: Font = get_theme_default_font()
	var caption: String = _ally_caption if is_player else _foe_caption
	var caption_col: Color = Color(0.55, 0.88, 0.55) if is_player else Color(0.95, 0.5, 0.45)
	var spacing: Vector2 = TOKEN_SPACING * cluster_scale
	var show_names: bool = n <= 6
	var top: float = center.y - float(rows - 1) * spacing.y * 0.5 - 52.0 * cluster_scale
	draw_string(font, Vector2(center.x - 60, top), caption, HORIZONTAL_ALIGNMENT_CENTER, 120, 13, caption_col)
	var frame: Texture2D = tex(FRAME_PATH)
	for i in range(n):
		var g: Dictionary = groups[i]
		var flash_key: String = ("p%d" if is_player else "e%d") % i
		# Apparition à l'ouverture : chaque pion tombe en place avec un rebond, les
		# alliés d'abord puis l'ennemi (voir _setup_time).
		var appear: float = (_anim_t - _setup_time - 0.12 * float(i) - (0.0 if is_player else 0.3)) / 0.5
		if appear <= 0.0:
			continue
		var pop_scale: float = _ease_out_back(clampf(appear, 0.0, 1.0))
		var p: Vector2 = center + _slot_offset(i, n, is_player, cluster_scale)
		var dead_now: bool = (int(g.get("count", 0)) <= 0) if is_player else (float(g.get("remaining", 1.0)) <= 0.0015)
		# Respiration au repos (décalée d'un groupe à l'autre, en opposition de phase
		# entre les deux camps) : un groupe vivant ne reste jamais figé.
		if not dead_now:
			p.y += sin(_anim_t * 2.2 + float(i) * 1.1 + (0.0 if is_player else 1.7)) * 2.2
		var side: float = clampf(40.0 + 40.0 * float(g["share"]), 46.0, 70.0) * cluster_scale
		var half := Vector2(side, side) * 0.5
		draw_set_transform_matrix(Transform2D(0.0, Vector2(pop_scale, pop_scale), 0.0, p * (1.0 - pop_scale)))
		# Un groupe anéanti (voir CombatTactics.apply_enemy_losses côté ennemi,
		# comptage à 0 côté joueur — les deux se rejoignent ici) reste affiché,
		# assombri, avec une grande croix rouge par-dessus (demandé) : disparaître
		# purement et simplement effacerait la trace visuelle qu'il a existé.
		var shown_pct: float = _enemy_shown[i] if (not is_player and i < _enemy_shown.size()) else float(g["share"])
		var dead: bool = (int(g.get("count", 0)) <= 0) if is_player else (shown_pct <= 0.0015)
		var portrait: Texture2D = _portrait_for(g, is_player)
		if portrait != null:
			var tint := Color(1, 1, 1)
			if not is_player:
				tint = TAG_TINTS.get(_dominant_tag(g), Color(1, 1, 1))
			if dead:
				tint = Color(tint.r * 0.32, tint.g * 0.32, tint.b * 0.32, 0.85)
			if frame != null:
				draw_texture_rect(frame, Rect2(p - half - Vector2(3, 3), Vector2(side + 6, side + 6)), false, Color(0.5, 0.5, 0.5) if dead else Color(1, 1, 1))
			draw_texture_rect(portrait, Rect2(p - half + Vector2(5, 5), Vector2(side - 10, side - 10)), false, tint)
		else:
			var base: Color = g["color"] if g.has("color") else Color(0.3, 0.55, 0.35)
			if dead:
				var grey: float = (base.r + base.g + base.b) / 3.0 * 0.4
				base = Color(grey, grey, grey)
			draw_circle(p, side * 0.5, base)
			draw_arc(p, side * 0.5, 0.0, TAU, 32, Color(1, 1, 1, 0.8), 2.0)
			draw_string(font, p + Vector2(-side * 0.5, 6), String(g["glyph"]), HORIZONTAL_ALIGNMENT_CENTER, side, 18, Color(1, 1, 1))
		if dead:
			var inset: float = side * 0.14
			var tl: Vector2 = p - half + Vector2(inset, inset)
			var tr: Vector2 = p + Vector2(half.x - inset, -half.y + inset)
			var bl: Vector2 = p + Vector2(-half.x + inset, half.y - inset)
			var br: Vector2 = p + half - Vector2(inset, inset)
			var cross_w: float = maxf(4.0, side * 0.11)
			for line in [[tl, br], [tr, bl]]:
				draw_line(line[0], line[1], Color(0.05, 0.02, 0.02, 0.9), cross_w + 3.0)
				draw_line(line[0], line[1], Color(0.85, 0.12, 0.1, 0.95), cross_w)
		# Éclat d'impact (voir show_hits) : voile clair (ennemi) ou rouge (joueur)
		# + trois balafres qui se tracent d'un trait dans les premiers instants.
		var hit_left: float = float(_hit_flash.get(flash_key, 0.0))
		if hit_left > 0.0:
			var area := Rect2(p - half, Vector2(side, side))
			draw_rect(area, Color(1.0, 0.25, 0.2, hit_left * 0.5) if is_player else Color(1.0, 0.95, 0.85, hit_left * 0.6))
			var reach: float = clampf((1.0 - hit_left) * 6.0, 0.0, 1.0)
			if reach < 1.0 or hit_left > 0.55:
				for k in range(3):
					var shift: float = (float(k) - 1.0) * side * 0.26
					var from: Vector2 = p + Vector2(-half.x * 0.85 + shift, -half.y * 0.9)
					var to: Vector2 = p + Vector2(half.x * 0.85 + shift, half.y * 0.9)
					draw_line(from, from.lerp(to, maxf(reach, 0.05)), Color(1, 1, 1, minf(1.0, hit_left * 1.6)), 2.0 + 3.0 * hit_left)
		# Pastille : effectif (joueur) ou glyphe du groupe (ennemi).
		var badge: String = ("×%d" % int(g.get("count", 0))) if is_player else String(g["glyph"])
		if is_player and int(g.get("count", 0)) <= 0:
			badge = ""
		if badge != "":
			var badge_size := Vector2(24.0 + 8.0 * float(badge.length() - 1), 18.0)
			var badge_pos: Vector2 = p + half - badge_size * 0.7
			draw_rect(Rect2(badge_pos, badge_size), Color(0.05, 0.03, 0.04, 0.92))
			draw_rect(Rect2(badge_pos, badge_size), UiTheme.COL_BORDER, false, 1.5)
			draw_string(font, badge_pos + Vector2(0, 13), badge, HORIZONTAL_ALIGNMENT_CENTER, badge_size.x, 12, Color(1, 1, 1))
		var y: float = side * 0.5 + 15.0
		if show_names:
			draw_multiline_string(font, p + Vector2(-52, y), String(g["name"]), HORIZONTAL_ALIGNMENT_CENTER, 104, 11, 2, Color(0.6, 0.58, 0.56) if dead else Color(0.92, 0.88, 0.82))
			y += 27.0 if String(g["name"]).length() > 15 else 13.0
		if not is_player:
			draw_string(font, p + Vector2(-52, y), "%d %%" % int(round(shown_pct * 100.0)), HORIZONTAL_ALIGNMENT_CENTER, 104, 12, Color(0.7, 0.35, 0.32) if dead else UiTheme.COL_TEXT_GOLD)
		draw_set_transform_matrix(Transform2D.IDENTITY)


func _dominant_tag(group: Dictionary) -> String:
	for t in ["tank", "flying", "fast", "ranged"]:
		if (group.get("tags", []) as Array).has(t):
			return t
	return "melee"
