class_name GraveMarker
extends Node2D

## Décor du cimetière d'ouverture (voir empire_view.gd._spawn_graveyard) :
## posé au tout début d'une nouvelle partie, avant même que le joueur ne
## bâtisse quoi que ce soit — remplace l'ancien pécule de départ (250 Sang,
## 200 Poussière, voir ResourceManager.START_AMOUNTS) par une fouille
## manuelle des tombes. Bien plus simple qu'un Building : pas de niveaux, de
## construction, ni de menu de construction — deux variantes fixes
## seulement (voir is_master).
##
## is_master (tombeau_matire.png) : LE tombeau d'Ashvael lui-même, en tête
## des rangées. Un clic l'ouvre (déclenche le dialogue d'éveil, voir
## empire_view._on_grave_clicked) ET le fait disparaître comme une tombe
## normale — signalé : il restait planté là indéfiniment auparavant.
##
## Tombe normale (tombe_default_vampire.png) : se "fouille" en un clic, mais
## seulement une fois le tombeau ouvert (voir QuestManager.has_flag
## "tomb_opened", posé par empire_view._on_grave_clicked) — elle disparaît
## alors et accorde sa récompense (voir reward_bone/reward_blood/
## grants_thrall, choisie par empire_view._spawn_graveyard).

signal clicked(marker: GraveMarker)

const TEX_GRAVE := preload("res://assets/images/buildings/tombe_default_vampire.png")
const TEX_MASTER := preload("res://assets/images/buildings/tombeau_matire.png")
const SIZE_GRAVE := Vector2i(1, 1)
const SIZE_MASTER := Vector2i(2, 2)

var is_master: bool = false
var cell: Vector2i = Vector2i.ZERO
var reward_bone: float = 0.0
var reward_blood: float = 0.0
var grants_thrall: bool = false

var _corners: Dictionary = {}
var _hovered: bool = false
var _button: TextureButton


func effective_size() -> Vector2i:
	return SIZE_MASTER if is_master else SIZE_GRAVE


## world_pos : déjà résolue par l'appelant (grid.cell_to_world(cell)), comme
## Building.setup — mais assignée ICI (pas après coup) pour pouvoir calculer
## le z_index tout de suite : ce décor ne bouge plus jamais une fois posé,
## inutile de le recalculer à chaque frame comme Building._update_z_index.
func setup(p_is_master: bool, p_cell: Vector2i, world_pos: Vector2, p_reward_bone: float = 0.0, p_reward_blood: float = 0.0, p_grants_thrall: bool = false) -> void:
	is_master = p_is_master
	cell = p_cell
	position = world_pos
	reward_bone = p_reward_bone
	reward_blood = p_reward_blood
	grants_thrall = p_grants_thrall
	_corners = IsoGrid.footprint_corners(effective_size())
	_build_visual()


func _build_visual() -> void:
	var tex: Texture2D = TEX_MASTER if is_master else TEX_GRAVE
	var top: Vector2 = _corners["top"]
	var right: Vector2 = _corners["right"]
	var left: Vector2 = _corners["left"]
	var bottom: Vector2 = _corners["bottom"]
	var min_x: float = minf(minf(top.x, right.x), minf(left.x, bottom.x))
	var max_x: float = maxf(maxf(top.x, right.x), maxf(left.x, bottom.x))
	var width: float = max_x - min_x
	var height: float = width * (float(tex.get_height()) / float(tex.get_width()))

	# Même technique que Building._build_sprite_visual : image ancrée par son
	# bas sur la pointe basse de l'emprise, masque de clic sur le canal
	# alpha (les zones transparentes laissent passer le clic).
	_button = TextureButton.new()
	_button.texture_normal = tex
	_button.ignore_texture_size = true
	_button.stretch_mode = TextureButton.STRETCH_SCALE
	_button.position = Vector2(min_x, bottom.y - height)
	_button.size = Vector2(width, height)
	_button.focus_mode = Control.FOCUS_NONE
	var img: Image = tex.get_image()
	if img != null:
		var mask := BitMap.new()
		mask.create_from_image_alpha(img)
		_button.texture_click_mask = mask
	add_child(_button)
	_button.pressed.connect(func() -> void: clicked.emit(self))
	_button.mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
	_button.mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())

	# Même correctif que Building._update_z_index (voir son commentaire) :
	# profondeur d'affichage fixée sur la pointe BASSE de l'emprise, pas sur
	# l'ancrage haut de `position` — sans quoi une tombe 1x1 à côté du
	# tombeau 2x2 peut s'afficher du mauvais côté.
	z_index = int(round(position.y + bottom.y))


## Même contour de survol qu'un Building habillé d'une image (voir
## Building._draw) — demandé pour que le cimetière se comporte comme le
## reste des bâtiments au survol, pas seulement visuellement statique.
func _draw() -> void:
	if not _hovered or _corners.is_empty():
		return
	var top: Vector2 = _corners["top"]
	var right: Vector2 = _corners["right"]
	var left: Vector2 = _corners["left"]
	var bottom: Vector2 = _corners["bottom"]
	draw_polyline(PackedVector2Array([top, right, bottom, left, top]), UiTheme.COL_HOVER_OUTLINE, 3.0)


func to_save_dict() -> Dictionary:
	return {
		"is_master": is_master,
		"cell_x": cell.x,
		"cell_y": cell.y,
		"reward_bone": reward_bone,
		"reward_blood": reward_blood,
		"grants_thrall": grants_thrall,
	}
