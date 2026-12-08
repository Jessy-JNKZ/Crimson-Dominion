class_name GroundCorruptionChunk
extends Node2D

## Un morceau carré (GroundCorruptionLayer.CHUNK_SIZE de côté) du calque de
## corruption — voir GroundCorruptionLayer, qui crée un chunk par zone
## touchée à la demande plutôt qu'un unique _draw() couvrant toute la Carte.
##
## Bug de performance corrigé (signalé — saccades pendant l'éclosion de fin
## de partie) : un unique calque redessinait la TOTALITÉ de ses cellules
## corrompues à chaque queue_redraw(), même pour une seule cellule ajoutée —
## un coût qui grandissait avec l'historique total de la corruption
## (jusqu'à ~130 000 cellules sur la Carte du monde), pas avec la taille de
## l'ajout. En répartissant le dessin sur des chunks indépendants,
## GroundCorruptionLayer.set_cell ne fait plus redessiner QUE le chunk
## réellement touché — un coût borné par CHUNK_SIZE², jamais par le nombre
## total de cellules déjà corrompues ailleurs sur la Carte.

var layer: GroundCorruptionLayer
var chunk_coord: Vector2i


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED


## Même algorithme de fusion de bandes que l'ancien GroundCorruptionLayer.
## _draw() (voir son historique) — juste borné à ce seul chunk plutôt qu'à
## toute la Carte, et lisant `layer.cells`/`layer.textures` directement
## (ce chunk ne détient aucune donnée en propre, seulement le rendu).
func _draw() -> void:
	if layer == null or layer.grid == null:
		return
	var white := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE])
	var coverage: float = BuildGrid.BIOME_TEXTURE_COVERAGE_CELLS
	var size: int = GroundCorruptionLayer.CHUNK_SIZE
	var x0: int = chunk_coord.x * size
	var x1: int = x0 + size
	var y0: int = chunk_coord.y * size
	var y1: int = y0 + size
	for x in range(x0, x1):
		var y := y0
		while y < y1:
			var cell := Vector2i(x, y)
			if not layer.cells.has(cell):
				y += 1
				continue
			var run_biome: String = String(layer.cells[cell])
			var run_start := y
			y += 1
			while y < y1 and String(layer.cells.get(Vector2i(x, y), "")) == run_biome:
				y += 1
			var tex: Texture2D = layer.textures.get(run_biome)
			if tex == null:
				continue
			var quad := PackedVector2Array([
				layer.grid.cell_to_world(Vector2i(x, run_start)),
				layer.grid.cell_to_world(Vector2i(x + 1, run_start)),
				layer.grid.cell_to_world(Vector2i(x + 1, y)),
				layer.grid.cell_to_world(Vector2i(x, y)),
			])
			var u0: float = float(x) / coverage
			var u1: float = float(x + 1) / coverage
			var v0: float = float(run_start) / coverage
			var v1: float = float(y) / coverage
			var uvs := PackedVector2Array([Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)])
			draw_polygon(quad, white, uvs, tex)
