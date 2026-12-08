class_name PlacementGhost
extends Node2D

## Prévisualisation (losange translucide, vert/rouge) affichée sous la
## souris pendant le placement d'un bâtiment en vue 3/4. Si le bâtiment a
## une image (BuildingData.sprite_path), elle est aussi prévisualisée en
## transparence, ancrée comme sur le bâtiment final, et peut être mise en
## miroir (touche R, gérée par empire_view.gd).

var size_cells: Vector2i = Vector2i(1, 1)
var valid: bool = true
var mirrored: bool = false

var _building_data: BuildingData = null
var _sprite_preview: TextureRect = null


func set_building(data: BuildingData) -> void:
	_building_data = data
	size_cells = data.size
	mirrored = false
	_rebuild_sprite_preview()
	queue_redraw()


func set_footprint(cells: Vector2i) -> void:
	_building_data = null
	size_cells = cells
	if _sprite_preview != null:
		_sprite_preview.queue_free()
		_sprite_preview = null
	queue_redraw()


func set_valid(v: bool) -> void:
	if valid != v:
		valid = v
		queue_redraw()


## Même correctif que Building._update_z_index (voir son commentaire) : sans
## lui, le fantôme (ajouté comme n'importe quel Building dans buildings_
## container, voir empire_view.gd) se plaçait toujours devant tout ce qu'il
## croisait, quelle que soit sa profondeur réelle à l'écran — signalé :
## "l'image de placement ne respecte pas le premier plan". z_index prime
## toujours sur le Y-sort du conteneur dans Godot, donc TOUS ses enfants
## doivent suivre la même convention (pointe BASSE du losange, pas la
## position elle-même, ancrée à la pointe haute) pour rester cohérents entre
## eux. Recalculé à chaque frame comme pour Building, sa position changeant
## chaque frame pendant le placement (voir empire_view._process).
func _process(_delta: float) -> void:
	z_index = int(round(position.y + IsoGrid.footprint_corners(size_cells)["bottom"].y))


func set_mirrored(v: bool) -> void:
	mirrored = v
	if _building_data != null:
		size_cells = IsoGrid.mirrored_size(_building_data.size, mirrored and _building_data.sprite_path != "")
	_rebuild_sprite_preview()
	queue_redraw()


func _rebuild_sprite_preview() -> void:
	if _sprite_preview != null:
		_sprite_preview.queue_free()
		_sprite_preview = null
	if _building_data == null or _building_data.sprite_path == "":
		return
	var tex: Texture2D = load(_building_data.sprite_path)
	if tex == null:
		return
	var corners: Dictionary = IsoGrid.footprint_corners(size_cells)
	var min_x: float = minf(minf(corners["top"].x, corners["right"].x), minf(corners["left"].x, corners["bottom"].x))
	var max_x: float = maxf(maxf(corners["top"].x, corners["right"].x), maxf(corners["left"].x, corners["bottom"].x))
	var bottom: Vector2 = corners["bottom"]
	var width: float = max_x - min_x
	var height: float = width * (float(tex.get_height()) / float(tex.get_width()))

	_sprite_preview = TextureRect.new()
	_sprite_preview.texture = tex
	_sprite_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sprite_preview.stretch_mode = TextureRect.STRETCH_SCALE
	_sprite_preview.flip_h = mirrored
	_sprite_preview.position = Vector2(min_x, bottom.y - height)
	_sprite_preview.size = Vector2(width, height)
	_sprite_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sprite_preview.modulate = Color(1, 1, 1, 0.65)
	add_child(_sprite_preview)


func _draw() -> void:
	var corners: Dictionary = IsoGrid.footprint_corners(size_cells)
	var poly := PackedVector2Array([corners["top"], corners["right"], corners["bottom"], corners["left"]])
	var col: Color = Color(0.2, 1.0, 0.3, 0.35) if valid else Color(1.0, 0.2, 0.2, 0.35)
	draw_colored_polygon(poly, col)
	poly.append(corners["top"])
	draw_polyline(poly, Color(1, 1, 1, 0.6), 1.5)
