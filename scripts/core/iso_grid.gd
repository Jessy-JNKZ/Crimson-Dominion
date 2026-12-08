class_name IsoGrid
extends RefCounted

## Utilitaires de projection isométrique (vue 3/4, ratio 2:1) partagés par
## la vue Empire (build_grid.gd) et la Carte du monde (world_map_controller.gd).
## La logique de jeu (occupation de cellules, dégâts, etc.) reste en
## coordonnées de grille entières ; seule la position à l'écran passe par
## ces fonctions.

const TILE_W := 64.0
const TILE_H := 32.0
const BASE_BLOCK_HEIGHT := 18.0
const BLOCK_HEIGHT_PER_SIZE := 8.0


static func cell_to_world(cell: Vector2i, origin: Vector2) -> Vector2:
	return origin + Vector2(float(cell.x - cell.y) * TILE_W / 2.0, float(cell.x + cell.y) * TILE_H / 2.0)


static func world_to_cell(pos: Vector2, origin: Vector2) -> Vector2i:
	var local: Vector2 = pos - origin
	var a: float = local.x / (TILE_W / 2.0)
	var b: float = local.y / (TILE_H / 2.0)
	var cx: float = (a + b) / 2.0
	var cy: float = (b - a) / 2.0
	return Vector2i(int(floor(cx)), int(floor(cy)))


## Origine (en espace local du parent) qui centre une grille GRID_W x GRID_H
## de sorte que la pointe gauche du losange tombe en x=0.
static func origin_for_grid(grid_h: int) -> Vector2:
	return Vector2(float(grid_h) * TILE_W / 2.0, 24.0)


## Les 4 sommets du losange formé par une empreinte size_cells, en espace
## local relatif à la cellule d'ancrage (coin "haut" de l'empreinte).
static func footprint_corners(size_cells: Vector2i) -> Dictionary:
	var sx: float = float(size_cells.x)
	var sy: float = float(size_cells.y)
	return {
		"top": Vector2(0, 0),
		"right": Vector2(sx * TILE_W / 2.0, sx * TILE_H / 2.0),
		"left": Vector2(-sy * TILE_W / 2.0, sy * TILE_H / 2.0),
		"bottom": Vector2((sx - sy) * TILE_W / 2.0, (sx + sy) * TILE_H / 2.0),
	}


static func block_height(size_cells: Vector2i) -> float:
	return BASE_BLOCK_HEIGHT + BLOCK_HEIGHT_PER_SIZE * float(maxi(size_cells.x, size_cells.y) - 1)


## Le miroir horizontal (écran) d'une empreinte WxH n'est pas la même
## empreinte : puisque x_écran=(gx-gy)*k et y_écran=(gx+gy)*k, inverser
## x_écran équivaut à échanger gx et gy, donc à échanger W et H. Utilisé
## pour qu'un bâtiment en miroir réserve/dessine le vrai losange reflété,
## et non l'original juste redessiné avec l'image inversée dedans.
static func mirrored_size(size_cells: Vector2i, mirrored: bool) -> Vector2i:
	return Vector2i(size_cells.y, size_cells.x) if mirrored else size_cells
