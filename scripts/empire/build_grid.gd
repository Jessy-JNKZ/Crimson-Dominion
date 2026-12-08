class_name BuildGrid
extends Node2D

## Modèle de la grille constructible : dessin de fond + occupation des
## cellules par les Building placés. La taille n'est plus fixe : elle grandit
## avec le niveau du Trône (voir empire_view.gd). La logique d'occupation
## reste en coordonnées de grille entières ; seul l'affichage passe par
## IsoGrid pour obtenir la vue 3/4.

signal resized

var grid_w: int = 12
var grid_h: int = 12
var origin: Vector2 = IsoGrid.origin_for_grid(grid_h)
var occupied: Dictionary = {} # Vector2i -> Node (Building en vue Empire, ResourceNode/VillageMarker sur la Carte du monde)

## Si défini (Callable(cell: Vector2i) -> Texture2D), chaque cellule est
## peinte individuellement avec la texture renvoyée (biomes de la carte du
## monde, voir world_map_controller._biome_texture_for_cell) au lieu du
## remplissage uni par défaut. Laissé vide ailleurs (Empire, Assaut) pour ne
## rien changer à leur rendu. texture_repeat est mis à ENABLED dès que ce
## champ est défini (voir resize/_draw_biome_cells) : une texture carrée
## plaquée sur un quad losange plus long qu'elle se répète plutôt que de
## s'étirer/flouter sur toute la longueur d'une bande fusionnée.
var biome_texture_fn: Callable = Callable()

## Nombre de cellules couvertes par une largeur/hauteur pleine de la texture
## de biome (voir _draw_biome_cells) avant qu'elle ne se répète — les UV sont
## calculés à partir de la position ABSOLUE de la cellule dans la grille
## (cell / BIOME_TEXTURE_COVERAGE_CELLS), pas relative au début de chaque
## bande fusionnée : deux bandes distinctes du même biome (colonnes
## différentes, ou séparées par un autre biome) continuent alors le MÊME
## motif au lieu de le répéter depuis son coin à chaque bande — c'est ce qui
## donnait l'effet de grille très marqué (une petite image, visiblement
## identique, recommençant à chaque cellule).
const BIOME_TEXTURE_COVERAGE_CELLS := 24.0

## Si true (Empire uniquement, voir empire_view._setup_ground), étend la
## texture de biome BIEN AU-DELÀ des limites de la grille elle-même,
## légèrement assombrie (BACKGROUND_TINT) — demandé pour que le losange
## jouable ne semble plus flotter sur un fond gris neutre. Laissé à false
## partout ailleurs (Carte du monde : la caméra reste bornée à la grille,
## donc rien à voir au-delà de toute façon).
var extend_biome_background: bool = false
const BACKGROUND_EXTEND_CELLS := 40
const BACKGROUND_TINT := Color(0.5, 0.5, 0.5, 1.0)

## Les lignes de quadrillage restent utiles dans l'Empire (visualiser les
## cellules exactes pour placer un bâtiment) mais alourdissaient
## inutilement la lecture de la Carte du monde ("effet grille") — voir
## world_map_controller.gd, qui met ce champ à false juste après avoir créé
## sa propre instance de BuildGrid. Simple DONNÉE lue par GridOverlay (voir
## ce script) : plus dessinée ICI (voir le commentaire sur _draw ci-dessous).
var draw_grid_lines: bool = true

## Teinte tout le pourtour de la grille (1 case de large, voir is_on_perimeter)
## pendant le placement d'un bâtiment perimeter_only (Mur d'Os, demandé :
## "colore la zone disponible pour les murs d'os lors du placement") — piloté
## par empire_view._start_placement/_on_move_requested/_cancel_placement.
## Une seule bande de bord suffit à représenter la zone valide quelle que
## soit l'orientation (normale ou miroir, voir IsoGrid.mirrored_size) d'un
## Mur d'Os 1x4 : sa case d'ancrage touche TOUJOURS un bord dès qu'elle est
## sur la colonne/rangée 0 ou la dernière, quelle que soit sa position le
## long de ce bord (voir is_on_perimeter, qui ne teste que cell.x/cell.y et
## la taille, jamais les cases intermédiaires). Simple DONNÉE lue par
## GridOverlay (voir ce script) : plus dessinée ICI, même raison.
var highlight_perimeter: bool = false
const PERIMETER_HIGHLIGHT_COLOR := Color(0.86, 0.72, 0.4, 0.28)


## Ne fait jamais rétrécir la grille : une fois une cellule débloquée, elle
## le reste (des bâtiments peuvent déjà l'occuper).
##
## Renvoie le décalage (en cases) à appliquer à tout ce qui est indexé par
## cellule ABSOLUE en dehors de cette grille (Building.cell, GraveMarker.cell,
## GroundCorruptionLayer.cells côté empire_view.gd) — voir son appelant,
## empire_view._resize_grid_for_throne_level. Bug corrigé (signalé : la zone
## semble s'étendre vers le bas au lieu de tout autour) : cell(0,0) restait
## toujours le même coin FIXE du losange (voir IsoGrid.origin_for_grid, qui ne
## dépend que de grid_h) pendant qu'on agrandissait grid_w/grid_h — la
## nouvelle surface s'ajoutait donc entièrement du côté des coordonnées
## croissantes (bas/droite), jamais de l'autre. En décalant de moitié
## (`occupied` ici, le reste chez l'appelant) la position de tout ce qui
## existait déjà, le contenu retombe au centre de la grille agrandie : la
## nouvelle surface se répartit alors également des deux côtés.
func resize(new_w: int, new_h: int) -> Vector2i:
	var w: int = maxi(grid_w, new_w)
	var h: int = maxi(grid_h, new_h)
	if w == grid_w and h == grid_h:
		return Vector2i.ZERO
	var shift := Vector2i((w - grid_w) / 2, (h - grid_h) / 2)
	if shift != Vector2i.ZERO:
		var shifted: Dictionary = {}
		for cell: Vector2i in occupied:
			shifted[cell + shift] = occupied[cell]
		occupied = shifted
	grid_w = w
	grid_h = h
	origin = IsoGrid.origin_for_grid(grid_h)
	queue_redraw()
	resized.emit()
	return shift


## Ne dessine plus QUE le fond (biome/couleur unie) — les lignes de
## quadrillage et la coloration du pourtour (Mur d'Os) sont désormais à la
## charge de GridOverlay (voir ce script), un CanvasItem à part ajouté par
## empire_view.gd APRÈS _ground_corruption (le sol vampirique) pour rester
## visible PAR-DESSUS lui (demandé : "la grille de placement des bâtiments
## doit être visible au-dessus du sol vampirique") — dessinées ici, dans le
## MÊME _draw() que ce fond, l'ordre de l'arbre de scène (BuildGrid AVANT
## _ground_corruption, pour que le fond reste EN DESSOUS de la corruption)
## les aurait forcément fait disparaître avec lui sous toute cellule
## corrompue.
func _draw() -> void:
	if biome_texture_fn.is_valid():
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		if extend_biome_background:
			_draw_biome_background()
		_draw_biome_cells()
	else:
		var poly := PackedVector2Array([
			cell_to_world(Vector2i(0, 0)),
			cell_to_world(Vector2i(grid_w, 0)),
			cell_to_world(Vector2i(grid_w, grid_h)),
			cell_to_world(Vector2i(0, grid_h)),
		])
		draw_colored_polygon(poly, Color(0.09, 0.03, 0.05, 1.0))


## Fusionne les cellules consécutives utilisant la MÊME texture d'une
## colonne en un seul quad plutôt qu'un par cellule : le bruit de Perlin
## varie doucement (voir world_map_controller._biome_texture_for_cell), donc
## un même biome forme de longues bandes contiguës. Sur la carte 4x plus
## grande (360x360 = 129 600 cellules), dessiner une cellule à la fois ici
## bloquait le thread principal plusieurs secondes à l'ouverture de la carte
## (gel signalé au chargement) — le même résultat visuel avec un ordre de
## grandeur de moins d'appels de dessin dans le cas courant. UV calculés à
## partir de la position ABSOLUE de la cellule (voir
## BIOME_TEXTURE_COVERAGE_CELLS) plutôt que de repartir de 0 à chaque bande :
## avec texture_repeat mis à ENABLED (voir _draw), la grande illustration
## fournie reste continue d'une bande à l'autre au lieu de se répéter depuis
## son coin à chaque cellule/bande (effet de grille signalé).
## Un seul grand quad (la texture de la cellule (0,0) — pour l'Empire,
## biome_texture_fn renvoie toujours la même quelle que soit la cellule, voir
## empire_view._setup_ground) débordant très largement de la grille dans les
## 4 directions, assombri (BACKGROUND_TINT) pour rester nettement en retrait
## par rapport au losange jouable dessiné par-dessus juste après. UV calculés
## de la même façon que _draw_biome_cells (position absolue / COVERAGE), donc
## le motif reste continu entre le fond et la grille elle-même — pas de
## coupure visible à la frontière.
func _draw_biome_background() -> void:
	var tex: Texture2D = biome_texture_fn.call(Vector2i(0, 0))
	if tex == null:
		return
	var x0 := -BACKGROUND_EXTEND_CELLS
	var y0 := -BACKGROUND_EXTEND_CELLS
	var x1 := grid_w + BACKGROUND_EXTEND_CELLS
	var y1 := grid_h + BACKGROUND_EXTEND_CELLS
	var quad := PackedVector2Array([
		cell_to_world(Vector2i(x0, y0)),
		cell_to_world(Vector2i(x1, y0)),
		cell_to_world(Vector2i(x1, y1)),
		cell_to_world(Vector2i(x0, y1)),
	])
	var u0: float = float(x0) / BIOME_TEXTURE_COVERAGE_CELLS
	var u1: float = float(x1) / BIOME_TEXTURE_COVERAGE_CELLS
	var v0: float = float(y0) / BIOME_TEXTURE_COVERAGE_CELLS
	var v1: float = float(y1) / BIOME_TEXTURE_COVERAGE_CELLS
	var uvs := PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)])
	var colors := PackedColorArray([BACKGROUND_TINT, BACKGROUND_TINT, BACKGROUND_TINT, BACKGROUND_TINT])
	draw_polygon(quad, colors, uvs, tex)


func _draw_biome_cells() -> void:
	var white := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
	for x in range(grid_w):
		var y := 0
		while y < grid_h:
			var tex: Texture2D = biome_texture_fn.call(Vector2i(x, y))
			var run_start := y
			y += 1
			while y < grid_h and biome_texture_fn.call(Vector2i(x, y)) == tex:
				y += 1
			var quad := PackedVector2Array([
				cell_to_world(Vector2i(x, run_start)),
				cell_to_world(Vector2i(x + 1, run_start)),
				cell_to_world(Vector2i(x + 1, y)),
				cell_to_world(Vector2i(x, y)),
			])
			if tex == null:
				draw_colored_polygon(quad, Color(0.09, 0.03, 0.05, 1.0))
				continue
			var u0: float = float(x) / BIOME_TEXTURE_COVERAGE_CELLS
			var u1: float = float(x + 1) / BIOME_TEXTURE_COVERAGE_CELLS
			var v0: float = float(run_start) / BIOME_TEXTURE_COVERAGE_CELLS
			var v1: float = float(y) / BIOME_TEXTURE_COVERAGE_CELLS
			var uvs := PackedVector2Array([
				Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1),
			])
			draw_polygon(quad, white, uvs, tex)


func cell_to_world(cell: Vector2i) -> Vector2:
	return IsoGrid.cell_to_world(cell, origin)


func world_to_cell(pos: Vector2) -> Vector2i:
	return IsoGrid.world_to_cell(pos, origin)


## Les 4 sommets (espace local) du losange couvrant toute la grille actuelle,
## utiles pour borner la caméra.
func bounds_corners() -> Dictionary:
	var c: Dictionary = IsoGrid.footprint_corners(Vector2i(grid_w, grid_h))
	return {
		"top": origin + Vector2(c["top"]),
		"right": origin + c["right"],
		"bottom": origin + c["bottom"],
		"left": origin + c["left"],
	}


## Vrai si l'empreinte touche AU MOINS un des 4 bords de la grille — voir
## BuildingData.perimeter_only (Mur d'Os, demandé : "ne peuvent être placés
## que sur les contours de la zone de construction"). Un côté suffit
## (pas besoin de longer tout un bord) : une palissade en coin, qui touche
## à la fois le bord gauche ET le bord haut par exemple, reste valide.
func is_on_perimeter(cell: Vector2i, size: Vector2i) -> bool:
	return cell.x == 0 or cell.y == 0 or cell.x + size.x == grid_w or cell.y + size.y == grid_h


func is_area_free(cell: Vector2i, size: Vector2i, ignore: Node = null) -> bool:
	if cell.x < 0 or cell.y < 0:
		return false
	if cell.x + size.x > grid_w or cell.y + size.y > grid_h:
		return false
	for x in range(cell.x, cell.x + size.x):
		for y in range(cell.y, cell.y + size.y):
			var occ = occupied.get(Vector2i(x, y))
			if occ != null and occ != ignore:
				return false
	return true


func occupy(cell: Vector2i, size: Vector2i, building: Node) -> void:
	for x in range(cell.x, cell.x + size.x):
		for y in range(cell.y, cell.y + size.y):
			occupied[Vector2i(x, y)] = building


func free_area(cell: Vector2i, size: Vector2i) -> void:
	for x in range(cell.x, cell.x + size.x):
		for y in range(cell.y, cell.y + size.y):
			occupied.erase(Vector2i(x, y))
