class_name GroundCorruptionLayer
extends Node2D

## Calque séparé qui peint le sol "corrompu" (voir WorldMapController.
## BIOME_TEXTURE_PATHS "demonic"/"vampiric", _corrupt_cell) par-dessus la
## grille de biomes normale — SANS jamais la redessiner elle-même.
##
## BuildGrid._draw_biome_cells() redessine la grille ENTIÈRE (jusqu'à
## ~130 000 cellules sur une carte 360x360, avec un appel de callback —
## _biome_texture_for_cell, lui-même coûteux via WorldMapGenerator.is_water/
## biome_id_at — par cellule) à chaque queue_redraw(). Router la corruption
## par ce même mécanisme (ancienne version) déclenchait donc un redessin
## complet de la carte à chaque nouvelle cellule corrompue — même throttlé à
## une fois par seconde, CE redessin-là restait un pic de coût notable à
## chaque occurrence, d'où les gels signalés en jeu au passage d'un drapeau.
##
## Le dessin est réparti en chunks indépendants (voir GroundCorruptionChunk,
## CHUNK_SIZE) plutôt qu'un unique _draw() ici : bug de performance corrigé
## (signalé — saccades pendant l'éclosion de fin de partie, une fois `cells`
## devenu gros) — un _draw() unique recommençait du début à CHAQUE
## queue_redraw(), un coût qui grandissait avec l'HISTORIQUE total de la
## corruption, jamais avec la taille de l'ajout. set_cell ne fait désormais
## redessiner QUE le chunk réellement touché par cette cellule.

## Côté (en cases) d'un chunk de rendu — voir GroundCorruptionChunk. Assez
## petit pour qu'un redessin de chunk reste bon marché (CHUNK_SIZE² cellules
## au pire), assez grand pour ne pas multiplier le nombre de nœuds/appels de
## dessin outre mesure sur une grande carte (360/32 ≈ 12x12 chunks au total).
const CHUNK_SIZE := 32

var grid: BuildGrid
var textures: Dictionary = {} # biome_id (String) -> Texture2D
## Cellules corrompues, INDÉPENDAMMENT de leur répartition en chunks (voir
## _chunks) — reste la source de vérité unique (sauvegarde/chargement,
## lecture/réécriture externe telle quelle par empire_view.gd lors d'un
## redimensionnement symétrique de la grille de l'Empire, voir
## _resize_grid_for_throne_level). Un setter dédié invalide alors TOUS les
## chunks d'un coup (voir set ci-dessous) : une réaffectation en bloc comme
## celle-là ne dit pas QUELLES cellules ont changé, impossible d'isoler un
## sous-ensemble de chunks à redessiner dans ce cas précis — sans incidence
## sur les perfs, ce cas ne survient qu'une poignée de fois par partie (une
## montée de niveau du Trône), jamais au rythme d'une animation.
var cells: Dictionary = {}: # Vector2i -> String (biome_id)
	set(value):
		cells = value
		_redraw_all_chunks()

var _chunks: Dictionary = {} # Vector2i (coordonnée de chunk) -> GroundCorruptionChunk


func setup(p_grid: BuildGrid, p_textures: Dictionary) -> void:
	grid = p_grid
	textures = p_textures


## Ajoute (ou change) la marque d'une cellule sans jamais en retirer — voir
## WorldMapController._corrupt_cell, déjà idempotent de son côté (n'appelle
## ceci que pour une cellule RÉELLEMENT nouvelle). Ne redessine QUE le chunk
## contenant cette cellule (voir _chunk_for_cell) — jamais les autres, même
## si `cells` contient déjà des dizaines de milliers d'entrées ailleurs.
func set_cell(cell: Vector2i, biome_id: String) -> void:
	cells[cell] = biome_id
	_chunk_for_cell(cell).queue_redraw()


## Restaure toutes les cellules d'un coup (voir WorldMapController._ready,
## chargement d'une carte déjà corrompue) — redessine tous les chunks
## touchés une seule fois chacun, jamais une fois par cellule restaurée.
func load_cells(saved_cells: Dictionary) -> void:
	var touched: Dictionary = {} # Vector2i (coord chunk) -> true
	for cell: Vector2i in saved_cells:
		cells[cell] = saved_cells[cell]
		touched[_chunk_coord(cell)] = true
	for coord: Vector2i in touched:
		_chunk_for_coord(coord).queue_redraw()


func _chunk_coord(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / CHUNK_SIZE), floori(float(cell.y) / CHUNK_SIZE))


func _chunk_for_cell(cell: Vector2i) -> GroundCorruptionChunk:
	return _chunk_for_coord(_chunk_coord(cell))


## Crée le chunk à la demande (la plupart restent inexistants toute la
## partie : une carte n'est jamais corrompue en totalité) plutôt que
## d'instancier par avance les ~144 chunks d'une carte 360x360.
func _chunk_for_coord(coord: Vector2i) -> GroundCorruptionChunk:
	var chunk: GroundCorruptionChunk = _chunks.get(coord)
	if chunk == null:
		chunk = GroundCorruptionChunk.new()
		chunk.layer = self
		chunk.chunk_coord = coord
		add_child(chunk)
		_chunks[coord] = chunk
	return chunk


## Redessine tous les chunks concernés par une réaffectation EN BLOC de
## `cells` (voir le setter ci-dessus) — pas seulement les chunks déjà
## existants : un décalage (empire_view._resize_grid_for_throne_level) peut
## déplacer des cellules vers des coordonnées de chunk qui n'avaient encore
## jamais été touchées (donc sans chunk créé pour l'instant, voir
## _chunk_for_coord), ET laisser d'anciens chunks sans plus AUCUNE cellule à
## eux (à redessiner aussi, pour qu'ils redeviennent visuellement vides).
func _redraw_all_chunks() -> void:
	var needed: Dictionary = {} # Vector2i (coord chunk) -> true
	for cell: Vector2i in cells:
		needed[_chunk_coord(cell)] = true
	for coord: Vector2i in needed:
		_chunk_for_coord(coord).queue_redraw()
	for coord: Vector2i in _chunks.keys():
		if not needed.has(coord):
			(_chunks[coord] as GroundCorruptionChunk).queue_redraw()
