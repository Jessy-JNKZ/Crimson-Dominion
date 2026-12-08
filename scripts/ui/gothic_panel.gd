class_name GothicPanel
extends PanelContainer

## PanelContainer avec de fins liserés d'angle dorés par défaut, ou — quand
## `ornate` est activé — les coins illustrés et la décoration haute centrale
## fournis (voir pour_claude/fenetres/corner_*.png et deco_up_center.png)
## pour les grandes "side bar" du jeu (population, sangs, bâtiment, journal
## des quêtes, arbre technologique...). PAS pour les barres top/bas ni les
## petits popups (tooltips, confirmations, cartes de l'arbre technologique)
## où ces gros ornements écraseraient le contenu — voir chaque appelant
## (Hud/WorldMapController) pour qui règle `ornate = true`.

const CORNER_COLOR := Color(0.86, 0.72, 0.4, 0.95)
const CORNER_LENGTH := 9.0

## Échelle d'affichage des assets fournis (natifs bien plus grands que ce
## qu'il ne faut pour une side bar d'environ 400px de large) — voir
## _draw_ornate(). Appliquée uniformément (mêmes proportions x/y) pour ne
## jamais déformer l'ornementation.
const ORNATE_CORNER_SCALE := 0.55
const ORNATE_DECO_SCALE := 0.6
## Dépassement au-dessus du bord haut du panneau (comme le médaillon des
## fenêtres illustrées, voir UiTheme.add_top_gem_overlay) — volontairement
## modeste : les side bars de ce jeu collent de près à la barre du haut
## (voir Hud.SIDE_PANEL_TOP_GAP), un dépassement trop grand la chevaucherait.
const ORNATE_DECO_STRADDLE := 14.0

@export var ornate: bool = false

## "left"/"right"/"top"/"bottom" : côté de l'écran depuis lequel ce panneau
## glisse à l'ouverture et vers lequel il repart à la fermeture (demandé,
## pour les grandes "side bar" — Population, Sang, Bâtiment, Journal des
## quêtes...) ; "" (par défaut) garde la simple apparition en fondu de Fx
## (voir Fx._on_node_added), pour les popups/tooltips centrés où glisser
## depuis un bord n'aurait pas de sens. Posé par chaque appelant juste après
## avoir fixé anchor_left/right/top/bottom (voir SLIDE_DURATION plus bas).
@export var slide_edge: String = ""

const SLIDE_DURATION := 0.32
## Marge ajoutée à la propre taille du panneau pour le sortir COMPLÈTEMENT de
## l'écran (pas seulement à ras du bord) — un panneau collé pile au bord
## resterait visible d'un pixel une fois "sorti" sinon.
const SLIDE_MARGIN := 40.0

## Vrai UNIQUEMENT pendant la manœuvre "on force `visible` à true pour
## pouvoir animer AVANT la disparition réelle, puis on le repasse à false" de
## _on_visibility_changed ci-dessous — sert à ignorer les ré-émissions de
## visibility_changed que ce va-et-vient déclenche lui-même, sans quoi
## l'animation se relancerait indéfiniment en boucle.
var _sliding: bool = false
var _slide_tween: Tween
var _slide_target_visible: bool = false
var _slide_rest_position: Vector2

var _corner_ul: Texture2D
var _corner_ur: Texture2D
var _corner_dl: Texture2D
var _corner_dr: Texture2D
var _deco_top: Texture2D


func _ready() -> void:
	resized.connect(queue_redraw)
	if ornate:
		_corner_ul = load("res://assets/images/ui/corner_up_left.png")
		_corner_ur = load("res://assets/images/ui/corner_up_right.png")
		_corner_dl = load("res://assets/images/ui/corner_down_left.png")
		_corner_dr = load("res://assets/images/ui/corner_down_right.png")
		_deco_top = load("res://assets/images/ui/deco_up_center.png")
	if slide_edge != "":
		_slide_target_visible = visible
		_slide_rest_position = position
		visibility_changed.connect(_on_visibility_changed)


## Pilote les sidebars qui peuvent être rouvertes avant la fin de leur
## fermeture. Le changement direct de `visible` est intercepté ci-dessous,
## mais ne permet pas de distinguer un panneau en train de sortir d'un panneau
## que l'on vient de rouvrir : son ancien tween le masquait alors malgré le
## nouveau clic. Cette méthode annule et inverse proprement le mouvement.
func set_sliding_visible(should_show: bool) -> void:
	if slide_edge.is_empty():
		visible = should_show
		return
	if _slide_target_visible == should_show:
		return
	_slide_target_visible = should_show
	var was_sliding := _sliding
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	if not was_sliding:
		_slide_rest_position = position
	_sliding = true
	visible = true
	if should_show and not was_sliding:
		position = _slide_rest_position + _offscreen_delta()
	_slide_tween = create_tween()
	_slide_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var destination := _slide_rest_position if should_show else _slide_rest_position + _offscreen_delta()
	_slide_tween.tween_property(self, "position", destination, SLIDE_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if should_show else Tween.EASE_IN)
	_slide_tween.tween_callback(func() -> void:
		if should_show != _slide_target_visible:
			return
		position = _slide_rest_position
		if not should_show:
			visible = false
		_sliding = false
		_slide_tween = null
	)


func is_sliding_visible() -> bool:
	return _slide_target_visible if not slide_edge.is_empty() else visible


## `visible` passe à false INSTANTANÉMENT dès qu'un appelant le fait (partout
## dans Hud/WorldMapController) — pour glisser en sortant plutôt que de
## disparaître d'un coup, on doit intercepter CE changement, le suspendre
## (on se replace visible), jouer l'animation, puis appliquer nous-mêmes le
## visible=false pour de vrai une fois le panneau hors champ.
func _on_visibility_changed() -> void:
	if _sliding:
		return
	if visible:
		_play_slide_in()
	elif size != Vector2.ZERO: # jamais encore mis en page (tout premier _ready) : rien à animer
		_sliding = true
		visible = true
		_play_slide_out_then_hide()


func _offscreen_delta() -> Vector2:
	match slide_edge:
		"left":
			return Vector2(-(size.x + SLIDE_MARGIN), 0.0)
		"right":
			return Vector2(size.x + SLIDE_MARGIN, 0.0)
		"top":
			return Vector2(0.0, -(size.y + SLIDE_MARGIN))
		"bottom":
			return Vector2(0.0, size.y + SLIDE_MARGIN)
		_:
			return Vector2.ZERO


func _play_slide_in() -> void:
	var rest: Vector2 = position
	position = rest + _offscreen_delta()
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "position", rest, SLIDE_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _play_slide_out_then_hide() -> void:
	var rest: Vector2 = position
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "position", rest + _offscreen_delta(), SLIDE_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		visible = false
		position = rest
		_sliding = false
	)


## À utiliser à la place de add_child() pour le contenu principal du
## panneau : garantit une marge intérieure réelle (via MarginContainer,
## plus fiable ici que les marges de StyleBox) pour que le contenu ne
## chevauche jamais les liserés/coins dessinés par _draw() — voir chaque
## appelant pour la marge à utiliser (nettement plus grande quand `ornate`
## est activé, pour dégager les coins illustrés bien plus imposants que les
## fins liserés du mode par défaut).
func add_padded_child(child: Control, margin: int = 16) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", margin)
	m.add_theme_constant_override("margin_top", margin)
	m.add_theme_constant_override("margin_right", margin)
	m.add_theme_constant_override("margin_bottom", margin)
	add_child(m)
	m.add_child(child)
	return m


## Variante pour une sidebar de largeur imposée par ses offsets. Un Control
## intermédiaire ne propage pas le minimum de ses descendants à PanelContainer.
## Cela évite qu'un texte ou une file provisoirement large agrandisse le
## panneau, puis conserve cet agrandissement par le retour de l'autowrap.
func add_fixed_padded_child(child: Control, margin: int = 16) -> MarginContainer:
	var viewport := Control.new()
	viewport.clip_contents = true
	add_child(viewport)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", margin)
	m.add_theme_constant_override("margin_top", margin)
	m.add_theme_constant_override("margin_right", margin)
	m.add_theme_constant_override("margin_bottom", margin)
	viewport.add_child(m)
	m.add_child(child)
	return m


func _draw() -> void:
	var s: Vector2 = size
	if s.x <= 0.0 or s.y <= 0.0:
		return
	if ornate:
		_draw_ornate(s)
	else:
		_corner(Vector2(2, 2), Vector2(1, 1))
		_corner(Vector2(s.x - 2, 2), Vector2(-1, 1))
		_corner(Vector2(2, s.y - 2), Vector2(1, -1))
		_corner(Vector2(s.x - 2, s.y - 2), Vector2(-1, -1))


## Les deux coins du côté COLLÉ au bord de l'écran ne sont dessinés que si ce
## panneau n'en est pas un — voir slide_edge (déjà posé sur toutes les side
## bar pour le glissement d'ouverture, donc directement réutilisable ici) :
## demandé, sur le modèle du Journal (déjà "left" — seuls ses coins gauche,
## loin du bord droit de l'écran, étaient voulus) généralisé à toutes les
## autres side bar, qui gagnaient jusqu'ici leurs QUATRE coins.
func _draw_ornate(s: Vector2) -> void:
	if _shows_left_corners():
		_draw_corner_tex(_corner_ul, Vector2(0.0, 0.0))
		_draw_corner_tex(_corner_dl, Vector2(0.0, s.y))
	if _shows_right_corners():
		_draw_corner_tex(_corner_ur, Vector2(s.x, 0.0), true)
		_draw_corner_tex(_corner_dr, Vector2(s.x, s.y), true)
	if _deco_top != null:
		var dsize: Vector2 = _deco_top.get_size() * ORNATE_DECO_SCALE
		var drect := Rect2(Vector2(s.x / 2.0 - dsize.x / 2.0, -ORNATE_DECO_STRADDLE), dsize)
		draw_texture_rect(_deco_top, drect, false)


func _shows_left_corners() -> bool:
	return slide_edge != "left"


func _shows_right_corners() -> bool:
	return slide_edge != "right"


## `origin` est le coin du PANNEAU (pas de l'image) auquel ce coin illustré
## doit se souder — (0,0) haut-gauche, (s.x,0) haut-droit, etc.
## `right_aligned` : l'image s'étend vers la GAUCHE depuis `origin` (coins
## droits) plutôt que vers la droite (coins gauches). Verticalement, seul un
## `origin.y` non nul (les deux coins du bas) indique qu'elle doit s'étendre
## vers le HAUT plutôt que vers le bas.
func _draw_corner_tex(tex: Texture2D, origin: Vector2, right_aligned: bool = false) -> void:
	if tex == null:
		return
	var csize: Vector2 = tex.get_size() * ORNATE_CORNER_SCALE
	var pos := origin
	if right_aligned:
		pos.x -= csize.x
	if origin.y > 0.0:
		pos.y -= csize.y
	draw_texture_rect(tex, Rect2(pos, csize), false)


func _corner(origin: Vector2, dir: Vector2) -> void:
	draw_line(origin, origin + Vector2(dir.x * CORNER_LENGTH, 0), CORNER_COLOR, 2.0)
	draw_line(origin, origin + Vector2(0, dir.y * CORNER_LENGTH), CORNER_COLOR, 2.0)
