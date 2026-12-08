class_name FogOfWar
extends Node2D

## Brouillard de guerre sur la Carte du monde : masque en noir toutes les
## cellules non encore explorées. Une cellule dévoilée le reste pour le
## reste de la visite (pas de mémoire entre deux visites, puisque la carte
## elle-même est régénérée à chaque fois). Faute d'un système de
## déplacement de troupes animé sur la carte, c'est la position de la
## caméra qui sert d'éclaireur : le brouillard se dissipe autour de la zone
## que le joueur parcourt du regard, en plus d'un cercle dévoilé d'emblée
## autour du Trône.
##
## Deux instances de cette classe existent (voir world_map_controller.gd) :
## `fog`, VISIBLE (draws_visually = true, voir setup), et `_asset_fog`, un
## second brouillard jamais ajouté à l'arbre — purement une zone de mémoire
## (plus grande, voir ASSET_LOAD_RADIUS/ASSET_TROOP_RADIUS) qui ne fait que
## répondre à is_revealed(), sans jamais rien dessiner. Le suivi bas niveau
## (_revealed, un booléen par cellule — nécessaire pour is_revealed() et la
## sauvegarde, voir get/set_revealed_indices) reste donc identique pour les
## deux ; seul draws_visually détermine si un masque GPU (voir plus bas) est
## en plus tenu à jour pour l'AFFICHAGE.
##
## Rendu (draws_visually only) : un unique quad couvrant toute la grille,
## dessiné UNE SEULE FOIS (voir _draw), avec un ShaderMaterial
## (fog_of_war.gdshader) qui calcule la couleur/opacité du brouillard à
## partir d'un masque de révélation — une petite image (MASK_SIZE²,
## indépendante de la taille de la grille) mise à jour à chaque révélation
## en y peignant un cercle doux (voir _paint_mask_circle), jamais en
## redessinant la grille entière. Remplace l'ancien système qui dessinait un
## quad par cellule/bande de brouillard à CHAQUE révélation (des milliers
## d'appels de dessin sur la carte 360x360, très coûteux, signalé) par un
## seul draw_polygon() (posé une fois) + une mise à jour de texture bon
## marché (quelques dizaines de pixels) à chaque révélation.
const FOG_COLOR := Color(0.02, 0.012, 0.016, 0.88)
const FOG_SHADER_PATH := "res://assets/shaders/fog_of_war.gdshader"

## Résolution du masque de révélation, indépendante de la taille de la
## grille (360x360 cellules) : une image bien plus petite suffit puisque le
## contour du brouillard est de toute façon adouci (dégradé), et reste bon
## marché à modifier à chaque révélation (quelques dizaines de pixels par
## cercle peint, jamais la grille entière).
const MASK_SIZE := 256

var grid: BuildGrid
var _revealed: PackedByteArray = PackedByteArray()

var _draws_visually: bool = false
var _mask_image: Image
var _mask_texture: ImageTexture


func setup(p_grid: BuildGrid, draws_visually: bool = false) -> void:
	grid = p_grid
	_revealed.resize(grid.grid_w * grid.grid_h)
	_draws_visually = draws_visually
	if _draws_visually:
		_mask_image = Image.create(MASK_SIZE, MASK_SIZE, false, Image.FORMAT_R8)
		_mask_image.fill(Color(0, 0, 0, 0))
		_mask_texture = ImageTexture.create_from_image(_mask_image)
		var mat := ShaderMaterial.new()
		mat.shader = load(FOG_SHADER_PATH)
		mat.set_shader_parameter("fog_color", FOG_COLOR)
		material = mat
	queue_redraw()


func is_revealed(cell: Vector2i) -> bool:
	if grid == null or cell.x < 0 or cell.y < 0 or cell.x >= grid.grid_w or cell.y >= grid.grid_h:
		return false
	return _revealed[cell.y * grid.grid_w + cell.x] != 0


## Dévoile définitivement toutes les cellules à moins de radius_cells de
## center_cell (distance à vol d'oiseau, en cellules).
func reveal_circle(center_cell: Vector2i, radius_cells: int) -> void:
	if grid == null:
		return
	var y0: int = maxi(0, center_cell.y - radius_cells)
	var y1: int = mini(grid.grid_h - 1, center_cell.y + radius_cells)
	var x0: int = maxi(0, center_cell.x - radius_cells)
	var x1: int = mini(grid.grid_w - 1, center_cell.x + radius_cells)
	var r2: float = float(radius_cells * radius_cells)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var dx: float = float(x - center_cell.x)
			var dy: float = float(y - center_cell.y)
			if dx * dx + dy * dy > r2:
				continue
			_revealed[y * grid.grid_w + x] = 1
	if _draws_visually:
		_paint_mask_circle(center_cell, radius_cells)


## Un gisement/village occupe plusieurs cellules (voir BuildGrid.occupy) :
## sans ceci, reveal_circle pouvait dévoiler une partie seulement de son
## emplacement (le centre du cercle tombant près d'un bord de l'entité plutôt
## que pile sur son ancre) — l'illustration se retrouvait alors à moitié
## dans le brouillard, coupée en deux visuellement (bug signalé). Dès qu'UNE
## seule cellule du rectangle [origin, origin+size) est révélée, révèle tout
## le rectangle d'un coup — appelé par world_map_controller.gd après chaque
## reveal_circle, pour chaque entité vivante à proximité.
func reveal_footprint_if_any_revealed(origin: Vector2i, size: Vector2i) -> void:
	if grid == null:
		return
	var any_revealed := false
	for y in range(origin.y, origin.y + size.y):
		for x in range(origin.x, origin.x + size.x):
			if is_revealed(Vector2i(x, y)):
				any_revealed = true
				break
		if any_revealed:
			break
	if not any_revealed:
		return
	for y in range(origin.y, origin.y + size.y):
		for x in range(origin.x, origin.x + size.x):
			if x < 0 or y < 0 or x >= grid.grid_w or y >= grid.grid_h:
				continue
			_revealed[y * grid.grid_w + x] = 1
	if _draws_visually:
		_paint_mask_rect(origin, size)


## Indices (y * grid_w + x) des cellules révélées, pour persister l'état du
## brouillard avec le reste de la carte du monde (voir
## world_map_controller.gd / SaveManager.save_world_map).
func get_revealed_indices() -> Array:
	var result: Array = []
	for i in range(_revealed.size()):
		if _revealed[i] != 0:
			result.append(i)
	return result


## Part (0.0-1.0) de la grille déjà révélée — ajouté pour l'indicateur
## d'exploration de la barre du haut (voir world_map_controller.
## _refresh_exploration_label) : ne construit PAS de tableau intermédiaire
## comme get_revealed_indices() ci-dessus, seul le compte importe ici, et cet
## indicateur est rafraîchi sur un minuteur dédié bien plus fréquent que les
## sauvegardes (voir son appelant) — pas question d'y payer une allocation à
## chaque fois sur une grille de 360x360.
func revealed_ratio() -> float:
	if _revealed.is_empty():
		return 0.0
	var count := 0
	for i in range(_revealed.size()):
		if _revealed[i] != 0:
			count += 1
	return float(count) / float(_revealed.size())


func set_revealed_indices(indices: Array) -> void:
	for idx in indices:
		var i: int = int(idx)
		if i >= 0 and i < _revealed.size():
			_revealed[i] = 1
	if _draws_visually:
		_rebuild_mask_from_revealed()


## Reconstruit le masque GPU en une fois à partir de _revealed (chargement
## d'une sauvegarde : toute une zone déjà explorée arrive d'un coup, pas
## cercle par cercle) plutôt que de rejouer chaque révélation individuelle.
func _rebuild_mask_from_revealed() -> void:
	for my in range(MASK_SIZE):
		var gy: int = clampi(int((float(my) / float(MASK_SIZE)) * grid.grid_h), 0, grid.grid_h - 1)
		for mx in range(MASK_SIZE):
			var gx: int = clampi(int((float(mx) / float(MASK_SIZE)) * grid.grid_w), 0, grid.grid_w - 1)
			var v: float = 1.0 if _revealed[gy * grid.grid_w + gx] != 0 else 0.0
			_mask_image.set_pixel(mx, my, Color(v, v, v, v))
	_mask_texture.update(_mask_image)


## Peint un cercle DOUX (dégradé sur `feather` pixels du masque, pas un
## contour net) centré sur center_cell, en préservant tout pixel déjà plus
## révélé (max plutôt qu'un remplacement direct) — deux cercles qui se
## chevauchent (Trône + troupe proche, ou deux troupes) ne doivent jamais
## faire RECULER une zone déjà dévoilée. Coûte seulement le nombre de pixels
## du masque couverts par CE cercle (quelques dizaines à quelques centaines),
## jamais la grille entière.
func _paint_mask_circle(center_cell: Vector2i, radius_cells: int) -> void:
	var mx: float = (float(center_cell.x) / float(grid.grid_w)) * MASK_SIZE
	var my: float = (float(center_cell.y) / float(grid.grid_h)) * MASK_SIZE
	var mr: float = (float(radius_cells) / float(grid.grid_w)) * MASK_SIZE
	var feather: float = maxf(2.0, mr * 0.35)
	var x0: int = maxi(0, int(floor(mx - mr - feather)))
	var x1: int = mini(MASK_SIZE - 1, int(ceil(mx + mr + feather)))
	var y0: int = maxi(0, int(floor(my - mr - feather)))
	var y1: int = mini(MASK_SIZE - 1, int(ceil(my + mr + feather)))
	var changed := false
	for py in range(y0, y1 + 1):
		for px in range(x0, x1 + 1):
			var d: float = Vector2(px - mx, py - my).length()
			if d > mr + feather:
				continue
			var v: float = 1.0 - clampf((d - (mr - feather)) / (feather * 2.0), 0.0, 1.0)
			if v <= 0.0:
				continue
			var existing: float = _mask_image.get_pixel(px, py).r
			if v > existing:
				_mask_image.set_pixel(px, py, Color(v, v, v, v))
				changed = true
	if changed:
		_mask_texture.update(_mask_image)


## Révélation instantanée (footprint d'une entité) : pas de dégradé, le
## rectangle entier passe directement à pleinement révélé — assez petit
## (2x2 à 4x3 cellules) pour qu'un contour net y soit invisible une fois
## fondu dans le cercle qui l'a déclenché.
func _paint_mask_rect(origin: Vector2i, size: Vector2i) -> void:
	var mx0: int = clampi(int((float(origin.x) / float(grid.grid_w)) * MASK_SIZE), 0, MASK_SIZE - 1)
	var my0: int = clampi(int((float(origin.y) / float(grid.grid_h)) * MASK_SIZE), 0, MASK_SIZE - 1)
	var mx1: int = clampi(int((float(origin.x + size.x) / float(grid.grid_w)) * MASK_SIZE), 0, MASK_SIZE - 1)
	var my1: int = clampi(int((float(origin.y + size.y) / float(grid.grid_h)) * MASK_SIZE), 0, MASK_SIZE - 1)
	for py in range(my0, my1 + 1):
		for px in range(mx0, mx1 + 1):
			_mask_image.set_pixel(px, py, Color(1, 1, 1, 1))
	_mask_texture.update(_mask_image)


## Dessiné UNE SEULE FOIS (voir setup) : un unique quad couvrant toute la
## grille, avec le masque de révélation comme texture liée — le shader
## (fog_of_war.gdshader) fait tout le travail par pixel. Les révélations
## suivantes ne redessinent JAMAIS ce quad, elles se contentent de mettre à
## jour la texture du masque (voir _paint_mask_circle) : queue_redraw()
## n'est donc appelé qu'ici, pas dans reveal_circle/reveal_footprint.
func _draw() -> void:
	if grid == null or not _draws_visually:
		return
	var quad := PackedVector2Array([
		grid.cell_to_world(Vector2i(0, 0)),
		grid.cell_to_world(Vector2i(grid.grid_w, 0)),
		grid.cell_to_world(Vector2i(grid.grid_w, grid.grid_h)),
		grid.cell_to_world(Vector2i(0, grid.grid_h)),
	])
	var uvs := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var white := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
	draw_polygon(quad, white, uvs, _mask_texture)
