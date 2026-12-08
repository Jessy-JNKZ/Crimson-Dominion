class_name GridOverlay
extends Node2D

## Lignes de quadrillage + coloration du pourtour pendant le placement d'un
## Mur d'Os (voir BuildGrid.draw_grid_lines/highlight_perimeter, dont ce
## script lit les champs mais ne dessine plus rien lui-même) — un CanvasItem
## À PART, ajouté par empire_view.gd APRÈS _ground_corruption (le sol
## vampirique) pour toujours rester visible PAR-DESSUS lui, y compris sous
## une cellule déjà corrompue (demandé : "la grille de placement des
## bâtiments doit être visible au-dessus du sol vampirique"). BuildGrid
## lui-même reste avant _ground_corruption dans l'arbre (son propre fond —
## biome/couleur unie — doit lui rester EN DESSOUS de la corruption, sans
## quoi celle-ci deviendrait invisible).

const GRID_LINE_COLOR := Color(1, 1, 1, 0.1)

var grid: BuildGrid


func setup(p_grid: BuildGrid) -> void:
	grid = p_grid
	grid.resized.connect(queue_redraw)


func _draw() -> void:
	if grid == null:
		return
	if grid.highlight_perimeter:
		_draw_perimeter_highlight()
	if not grid.draw_grid_lines:
		return
	for x in range(grid.grid_w + 1):
		draw_line(grid.cell_to_world(Vector2i(x, 0)), grid.cell_to_world(Vector2i(x, grid.grid_h)), GRID_LINE_COLOR, 1.0)
	for y in range(grid.grid_h + 1):
		draw_line(grid.cell_to_world(Vector2i(0, y)), grid.cell_to_world(Vector2i(grid.grid_w, y)), GRID_LINE_COLOR, 1.0)


## Une bande fusionnée par bord (4 quads au total) plutôt qu'une case à la
## fois — voir l'ancien commentaire équivalent de BuildGrid._draw_perimeter_
## highlight (déplacé ici telle quelle).
func _draw_perimeter_highlight() -> void:
	var top_edge := PackedVector2Array([
		grid.cell_to_world(Vector2i(0, 0)), grid.cell_to_world(Vector2i(grid.grid_w, 0)),
		grid.cell_to_world(Vector2i(grid.grid_w, 1)), grid.cell_to_world(Vector2i(0, 1)),
	])
	draw_colored_polygon(top_edge, BuildGrid.PERIMETER_HIGHLIGHT_COLOR)
	var bottom_edge := PackedVector2Array([
		grid.cell_to_world(Vector2i(0, grid.grid_h - 1)), grid.cell_to_world(Vector2i(grid.grid_w, grid.grid_h - 1)),
		grid.cell_to_world(Vector2i(grid.grid_w, grid.grid_h)), grid.cell_to_world(Vector2i(0, grid.grid_h)),
	])
	draw_colored_polygon(bottom_edge, BuildGrid.PERIMETER_HIGHLIGHT_COLOR)
	var left_edge := PackedVector2Array([
		grid.cell_to_world(Vector2i(0, 0)), grid.cell_to_world(Vector2i(1, 0)),
		grid.cell_to_world(Vector2i(1, grid.grid_h)), grid.cell_to_world(Vector2i(0, grid.grid_h)),
	])
	draw_colored_polygon(left_edge, BuildGrid.PERIMETER_HIGHLIGHT_COLOR)
	var right_edge := PackedVector2Array([
		grid.cell_to_world(Vector2i(grid.grid_w - 1, 0)), grid.cell_to_world(Vector2i(grid.grid_w, 0)),
		grid.cell_to_world(Vector2i(grid.grid_w, grid.grid_h)), grid.cell_to_world(Vector2i(grid.grid_w - 1, grid.grid_h)),
	])
	draw_colored_polygon(right_edge, BuildGrid.PERIMETER_HIGHLIGHT_COLOR)
