class_name WorldTroop
extends Node2D

## Marqueur de troupe en déplacement sur la Carte du monde (aller vers un
## gisement, ou retour vers l'Empire) : avance à vitesse constante le long
## d'un CHEMIN (voir world_map_controller._compute_path, qui évite l'eau via
## AStarGrid2D — plus une simple ligne droite depuis que des étendues d'eau
## infranchissables existent), quel que soit le sens. Visuel "drapeau" —
## placeholder en attendant un vrai sprite — avec le temps de trajet restant
## affiché au-dessus.

signal arrived(troop: WorldTroop)
signal clicked(troop: WorldTroop)

const SPEED := 28.0 # pixels/s en espace monde — lent, pour laisser le temps de voir le trajet

## Bannière du joueur (voir pour_claude/zones, "drapeaux_ashvael") : uniquement
## le tissu, pas de hampe dans l'illustration — le manche (draw_line
## ci-dessous, inchangé) reste dessiné à la main, comme avant. Bannière PAR
## DÉFAUT (voir _banner_texture/set_banner_texture) — le Roi Démon (voir
## world_map_controller._send_demon_king_patrol) la remplace par la sienne
## pour qu'on ne confonde jamais ses patrouilles avec les troupes du joueur.
const DEFAULT_FLAG_TEXTURE := preload("res://assets/images/ui/troop_banner_ashvael.png")

var _banner_texture: Texture2D = DEFAULT_FLAG_TEXTURE

## Pointillés animés le long du chemin (voir _draw_path_dashes) : longueur du
## tiret/du blanc en pixels, et vitesse de défilement (indépendante de SPEED,
## purement décorative) donnant l'effet "marching ants" dans le sens du
## trajet.
const DASH_LEN := 10.0
const DASH_GAP := 8.0
const DASH_CYCLE := DASH_LEN + DASH_GAP
const DASH_SCROLL_SPEED := 24.0

var path: PackedVector2Array = PackedVector2Array()
var start_position: Vector2 = Vector2.ZERO
var target_position: Vector2 = Vector2.ZERO
## Longueur totale du chemin (somme des segments, pas la distance à vol
## d'oiseau start->target dès que le chemin contourne de l'eau) — c'est ce
## que lisent world_map_controller.gd (_catch_up_*_troop/_save_world_map) et
## WorldMapTicker (via "travel_total_dist") pour calculer un temps d'arrivée
## exact sans jamais avoir à recalculer le chemin lui-même.
var total_distance: float = 0.0
var progress: float = 0.0 # 0..1, exposé pour la sauvegarde (voir world_map_controller.gd)

var _segment_lengths: PackedFloat32Array = PackedFloat32Array()
var _dash_phase: float = 0.0
## Horloge d'animation du drapeau (balancement, rebond de marche, voir _draw)
## et distance parcourue depuis le dernier nuage de poussière (voir _process).
var _anim_t: float = 0.0
var _dust_distance: float = 0.0
var _time_label: Label
var _button: Button


## progress permet de reprendre un trajet en cours (rechargement d'une
## sauvegarde) exactement là où il en était, sans dépendre du temps écoulé.
func setup(p_path: PackedVector2Array, p_progress: float = 0.0) -> void:
	path = p_path
	if path.size() < 2:
		var only: Vector2 = path[0] if path.size() == 1 else Vector2.ZERO
		path = PackedVector2Array([only, only])
	start_position = path[0]
	target_position = path[path.size() - 1]
	_segment_lengths.clear()
	total_distance = 0.0
	for i in range(path.size() - 1):
		var d: float = path[i].distance_to(path[i + 1])
		_segment_lengths.append(d)
		total_distance += d
	progress = clampf(p_progress, 0.0, 1.0)
	position = _position_at_progress(progress)
	z_index = 10
	if _time_label == null:
		_build_visuals()
	_update_time_label()
	queue_redraw()
	# Voir reverse() : un drapeau qui n'avait pas encore bougé (progress à 0
	# — ex. bloqué en plein jour, voir _process/TimeManager.is_night) se
	# retrouve déjà "arrivé" (progress à 1) dès l'instant du rappel, puisqu'il
	# n'a physiquement nulle part où aller. Émettre "arrived" ICI plutôt que
	# d'attendre le prochain _process (lui-même bloqué tant qu'il fait jour)
	# évite qu'il reste coincé, visuellement revenu chez lui mais pas
	# considéré comme rentré, jusqu'à la nuit suivante (signalé). Les
	# appelants qui rappellent un drapeau doivent donc reconnecter leur
	# gestionnaire "arrivée retour" AVANT reverse()/setup(), pas après (voir
	# world_map_controller._on_recall_pressed).
	if progress >= 1.0:
		set_process(false)
		arrived.emit(self)


## Cliquable comme un ResourceNode/VillageMarker (voir
## world_map_controller._make_clickable) : ouvre le même panneau d'infos que
## le site vers lequel la troupe voyage, pour pouvoir consulter sa
## composition/ses stats — et la rappeler — sans avoir à retrouver le site
## lui-même sur une grande carte.
func _build_visuals() -> void:
	_button = Button.new()
	# Repositionné/agrandi pour couvrir la bannière x3 (voir _draw) — sans
	# quoi la zone cliquable serait restée calée sur l'ancienne petite
	# bannière, bien plus bas que le nouveau tissu.
	_button.position = Vector2(-15, -90)
	_button.size = Vector2(45, 100)
	_button.flat = true
	_button.focus_mode = Control.FOCUS_NONE
	var empty_sb := StyleBoxEmpty.new()
	_button.add_theme_stylebox_override("normal", empty_sb)
	_button.add_theme_stylebox_override("hover", empty_sb)
	_button.add_theme_stylebox_override("pressed", empty_sb)
	_button.add_theme_stylebox_override("focus", empty_sb)
	add_child(_button)
	_button.pressed.connect(func() -> void: clicked.emit(self))

	_time_label = Label.new()
	# Remonté au-dessus de la bannière x3 (voir _draw), qui monte désormais
	# bien plus haut que l'ancienne (pole_top à -78 au lieu de -26).
	_time_label.position = Vector2(-24, -110)
	_time_label.size = Vector2(48, 16)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time_label.add_theme_font_size_override("font_size", 11)
	_time_label.add_theme_color_override("font_color", Color(0.95, 0.9, 0.8, 1.0))
	_time_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_time_label.add_theme_constant_override("shadow_offset_x", 1)
	_time_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_time_label)


## Position mondiale correspondant à une fraction `p` (0..1) de la distance
## TOTALE du chemin — marche segment par segment plutôt qu'un simple lerp
## direct, puisque le chemin peut désormais compter plus de 2 points (détour
## autour d'un lac). Fonctionne aussi bien pour un `p` atteint d'un coup
## (rattrapage après une longue absence, voir _process) que frame par frame.
func _position_at_progress(p: float) -> Vector2:
	if total_distance <= 0.001 or path.size() < 2:
		return start_position
	var target_dist: float = p * total_distance
	var acc: float = 0.0
	for i in range(_segment_lengths.size()):
		var seg_len: float = _segment_lengths[i]
		if i == _segment_lengths.size() - 1 or acc + seg_len >= target_dist:
			var local_p: float = 0.0 if seg_len <= 0.001 else clampf((target_dist - acc) / seg_len, 0.0, 1.0)
			return path[i].lerp(path[i + 1], local_p)
		acc += seg_len
	return target_position


func _update_time_label() -> void:
	var remaining_dist: float = total_distance * (1.0 - progress)
	var seconds_left: int = int(ceil(remaining_dist / SPEED))
	_time_label.text = "%d:%02d" % [seconds_left / 60, seconds_left % 60]


## Avance en continu, jour ET nuit (retiré, demandé — les troupes
## s'arrêtaient jusqu'ici au lever du soleil, voir TimeManager.is_night) :
## plus aucune pause diurne, ni à l'aller ni au rappel. `_catch_up_elapsed`
## (retour sur la Carte du monde après une absence) appelle ce _process avec
## un grand delta d'un coup — désormais un simple rattrapage linéaire, sans
## avoir à se soucier du cycle jour/nuit écoulé pendant l'absence.
func _process(delta: float) -> void:
	if total_distance <= 0.001:
		progress = 1.0
	else:
		progress = clampf(progress + (SPEED * delta) / total_distance, 0.0, 1.0)
	position = _position_at_progress(progress)
	_dash_phase += DASH_SCROLL_SPEED * delta
	_anim_t += delta
	# Petit nuage de poussière tous les ~24 px parcourus, sous le porte-drapeau —
	# pas pendant un rattrapage après une longue absence (delta énorme d'un
	# coup : des dizaines de nuages d'un seul instant n'auraient aucun sens).
	if delta < 0.25 and get_parent() != null:
		_dust_distance += SPEED * delta
		if _dust_distance >= 24.0:
			_dust_distance = 0.0
			Fx.dust(get_parent(), position + Vector2(randf_range(-5.0, 5.0), 5.0), 3, Color(0.55, 0.5, 0.42))
	_update_time_label()
	# Le drapeau est en coordonnées LOCALES fixes (donc suit position tout
	# seul sans redessin, voir _draw), mais le chemin en pointillés est
	# exprimé en coordonnées MONDE (path) converties en local via `-
	# position` (voir _draw_path_dashes) : il DOIT être redessiné à chaque
	# frame, à la fois parce que `position` change (donc l'offset local
	# aussi) et pour l'animation "marching ants" elle-même.
	queue_redraw()
	if progress >= 1.0:
		set_process(false)
		arrived.emit(self)


## Fait rebrousser chemin à CE drapeau, depuis sa position actuelle plutôt
## que depuis son point de départ — voir world_map_controller._on_recall_pressed,
## qui rappelait jusqu'ici en faisant apparaître un SECOND drapeau pendant
## que celui-ci continuait son trajet aller et déclenchait quand même le
## combat à l'arrivée. Le chemin est simplement inversé (mêmes points, dans
## l'autre sens) et la progression complétée à l'instant présent (1-progress)
## sert de point de départ du trajet retour — setup() recalcule tout le
## reste (segments, distance totale, position) à partir de ce nouveau chemin.
func reverse() -> void:
	var reversed_path := PackedVector2Array()
	for i in range(path.size() - 1, -1, -1):
		reversed_path.append(path[i])
	setup(reversed_path, 1.0 - progress)


## Chemin complet (départ -> cible, pas seulement le tronçon restant : le
## joueur doit pouvoir voir tout le trajet emprunté, pas juste ce qui reste à
## parcourir) en pointillés animés, dessiné AVANT le drapeau pour rester
## dessous. Les positions le long du chemin sont obtenues via
## _position_at_progress (déjà capable de marcher segment par segment),
## converties de l'espace monde vers l'espace local de ce nœud via `-
## position` : path et position partagent le même repère (voir
## world_map_controller._compute_path, qui produit path en coordonnées de
## entities, le parent commun de tous les WorldTroop).
func _draw_path_dashes() -> void:
	if total_distance <= 0.001:
		return
	var color := Color(0.85, 0.71, 0.4, 0.85)
	var d: float = fmod(_dash_phase, DASH_CYCLE)
	if d > 0.0:
		d -= DASH_CYCLE
	while d < total_distance:
		var dash_start: float = maxf(d, 0.0)
		var dash_end: float = minf(d + DASH_LEN, total_distance)
		if dash_end > dash_start:
			var p0: Vector2 = _position_at_progress(dash_start / total_distance) - position
			var p1: Vector2 = _position_at_progress(dash_end / total_distance) - position
			draw_line(p0, p1, color, 2.0)
		d += DASH_CYCLE


## Bannière + manche à x3 (demande explicite) : toutes les dimensions
## ci-dessous (hauteur du manche, épaisseur du trait, taille/décalage de la
## bannière) sont l'ancienne valeur multipliée par 3 — voir aussi
## _build_visuals (case cliquable + minuteur repositionnés en conséquence).
func _draw() -> void:
	_draw_path_dashes()
	var pole_top := Vector2(0, -78)
	# Marche du porte-drapeau : le manche rebondit à chaque pas et oscille
	# légèrement, la bannière flotte en plus au bout (deux rotations imbriquées,
	# la seconde autour du sommet du manche).
	var sway: float = sin(_anim_t * 2.4) * 0.025
	var bob := Vector2(0, -absf(sin(_anim_t * 5.5)) * 2.5)
	draw_set_transform(bob, sway, Vector2.ONE)
	# Couleur dorée (demande explicite), au lieu du gris/beige d'origine.
	draw_line(Vector2.ZERO, pole_top, UiTheme.COL_GOLD, 6.0)
	draw_set_transform(bob + pole_top.rotated(sway), sway + sin(_anim_t * 3.3) * 0.05, Vector2.ONE)
	# Bannière (voir _banner_texture) accrochée en haut du manche — bug corrigé
	# (bannière décalée à droite du manche, signalé) : centrée sur l'axe du
	# manche (largeur 39, donc -19 à +20 plutôt que -3 à +36).
	draw_texture_rect(_banner_texture, Rect2(Vector2(-19, -6), Vector2(39, 96)), false)


## Remplace la bannière par défaut (voir DEFAULT_FLAG_TEXTURE) — utilisé par
## le Roi Démon pour ses patrouilles cosmétiques (voir
## world_map_controller._send_demon_king_patrol), afin qu'elles restent
## visuellement distinctes des troupes du joueur.
func set_banner_texture(tex: Texture2D) -> void:
	_banner_texture = tex
	queue_redraw()
