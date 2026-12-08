extends Node2D

## Racine de main.tscn : la vue Empire. Gère la grille (dont la taille
## grandit avec le niveau du Trône), le placement des bâtiments
## (prévisualisation fantôme + validation), la caméra, la pause, et fait le
## lien entre la Hud (actions du joueur) et les systèmes (ResourceManager,
## ArmyManager, QuestManager, SaveManager).

const AUTOSAVE_INTERVAL := 20.0
## Fréquence à laquelle la récolte des gisements de la Carte du monde
## (bois/pierre/fer postés) est répercutée dans ResourceManager pendant que
## le joueur est ici, dans l'Empire — voir WorldMapTicker. Assez court pour
## que la barre de ressources donne une impression de temps réel, sans
## réécrire le fichier de sauvegarde à chaque frame pour autant.
const WORLD_MAP_TICK_INTERVAL := 2.0
const MUSIC_PATH := "res://audio/music/candlelit_crimson_hall.ogg"
## Délai (secondes) entre la validation d'une étape du tutoriel et
## l'apparition du dialogue suivant (voir QuestManager.pending_dialogue_chain
## / _check_pending_tutorial_dialogue) — laisse au joueur un instant pour
## voir la bannière "Quête accomplie" avant qu'Ashvael n'enchaîne.
const TUTORIAL_DIALOGUE_DELAY := 3.0
## Voir _refresh_tutorial_highlight : assez court pour suivre l'ouverture/
## fermeture du tiroir Bâtiments ou un changement d'onglet sans latence
## perceptible, assez long pour rester négligeable en coût.
const TUTORIAL_HIGHLIGHT_REFRESH_INTERVAL := 0.3
## Corruption vampirique progressive du sol de l'Empire (demandé) : à partir
## de la case du Trône, un rayon en cellules qui grandit avec le temps RÉEL
## passé avec le jeu OUVERT depuis sa pose (voir SaveManager.
## empire_corruption_seconds/_refresh_empire_corruption), jusqu'à recouvrir
## toute la grille — 1 case de rayon supplémentaire toutes les
## EMPIRE_CORRUPTION_SECONDS_PER_CELL_RADIUS secondes. Continue de croître
## pendant que le joueur est sur la Carte du monde (temps réel toujours en
## cours, l'application tourne) mais PAS pendant que le jeu est fermé (voir
## TimeManager.clamp_elapsed_to_session — même règle que empire_last_tick_unix
## pour la production, voir EmpireTicker).
const EMPIRE_CORRUPTION_SECONDS_PER_CELL_RADIUS := 60.0
## Fréquence à laquelle on vérifie si de nouvelles cellules sont entrées dans
## le rayon corrompu pendant que la scène est ouverte — pas besoin d'être
## rapide vu la lenteur de la progression elle-même (voir constante
## ci-dessus), juste assez pour que le joueur la VOIE avancer "petit à
## petit" sans avoir à rouvrir la scène.
## Relevé de 5s à 30s (signalé à l'audit) : chaque appel de
## _refresh_empire_corruption() déclenche SaveManager.add_empire_corruption_
## seconds(), qui relit et réécrit l'INTÉGRALITÉ du fichier de sauvegarde
## (carte du monde comprise) juste pour deux compteurs de temps — à 60s par
## cellule de rayon (voir EMPIRE_CORRUPTION_SECONDS_PER_CELL_RADIUS), un pas
## de 30s reste totalement imperceptible sur la progression visuelle tout en
## divisant par 6 la fréquence d'écriture disque.
const EMPIRE_CORRUPTION_TICK_INTERVAL := 30.0
## Cimetière d'ouverture (voir _spawn_graveyard/GraveMarker) : disposition
## fournie explicitement par le joueur (coordonnées de grille A;B, deux
## tentatives algorithmiques précédentes rejetées) — voir GRAVEYARD_GRAVE_
## CELLS/GRAVEYARD_MASTER_CELL ci-dessous, converties de son repère A;B
## (A=x, 1..14 de gauche à droite ; B=15-y, 1..14 du coin bas vers le coin
## droit) vers des coordonnées de grille standard (0-indexées). Suppose un
## Trône Nv.1 (grille 14x14, voir BuildingData.grid_size_for_level) — c'est
## la seule taille de grille sur laquelle une toute nouvelle partie démarre.
## GRAVEYARD_THRALL_COUNT tombes (au total, choisies au hasard parmi
## GRAVEYARD_GRAVE_CELLS) accorderont un Thrall — SEUL (voir _on_grave_
## clicked : pas d'Os ni de Sang en plus sur ces tombes-là, contrairement
## aux autres qui n'accordent jamais de Thrall).
const GRAVEYARD_MASTER_CELL := Vector2i(0, 6) # coin haut-gauche de son emprise 2x2
const GRAVEYARD_GRAVE_CELLS := [
	Vector2i(2, 11), Vector2i(4, 11), Vector2i(6, 11), Vector2i(8, 11), Vector2i(10, 11),
	Vector2i(2, 9), Vector2i(4, 9), Vector2i(6, 9), Vector2i(8, 9), Vector2i(10, 9),
	Vector2i(2, 4), Vector2i(4, 4), Vector2i(6, 4), Vector2i(8, 4), Vector2i(10, 4),
	Vector2i(2, 2), Vector2i(4, 2), Vector2i(6, 2), Vector2i(8, 2), Vector2i(10, 2),
]
const GRAVEYARD_THRALL_COUNT := 2
## Rééquilibré (signalé : impossible d'enchaîner tout le tutoriel d'une traite,
## bloqué à la Guilde faute de Sang) : le tutoriel dépense au minimum 300 Sang
## (Charnier 120 + Crypte 100 + un Thrall 20 + Guilde 60) et 215 Os (Puits 60 +
## Crypte 80 + Thrall 15 + Guilde 60) pour ne toucher que les 18 tombes à
## butin. Avec l'ancien 15-30 par tombe, le Sang total tombait à 270 dans le
## pire des cas (moins que nécessaire, et il fallait TOUT fouiller) ; il est
## désormais d'au moins 540 Sang et 360 Os — même en tirant les pires
## valeurs, une bonne moitié des tombes suffit, sans avoir à attendre le Puits.
const GRAVEYARD_REWARD_BONE := Vector2(20.0, 35.0) # min/max par tombe fouillée
const GRAVEYARD_REWARD_BLOOD := Vector2(30.0, 50.0)

var grid_node: BuildGrid
## Calque de corruption (voir GroundCorruptionLayer, déjà utilisé côté Carte
## du monde pour le même effet visuel) posé entre grid_node et
## buildings_container — voir _setup_ground_corruption/_refresh_empire_corruption.
var _ground_corruption: GroundCorruptionLayer
## Lignes de quadrillage + coloration du pourtour (Mur d'Os) — voir
## GridOverlay, ajouté APRÈS _ground_corruption pour rester visible
## par-dessus le sol vampirique même une fois une cellule corrompue (demandé :
## "la grille de placement des bâtiments doit être visible au-dessus du sol
## vampirique") ; BuildGrid lui-même ne les dessine plus (voir son propre
## commentaire de _draw).
var _grid_overlay: GridOverlay
var buildings_container: Node2D
var camera: IsoCamera
var hud: Hud
var _night_tint: ColorRect
var pause_menu: PauseMenu
var ghost: PlacementGhost

var placing_data: BuildingData = null
var placing_mirrored: bool = false
var moving_building: Building = null
var _move_original_cell: Vector2i = Vector2i.ZERO
var _left_press_pos: Vector2 = Vector2.ZERO
var throne_building: Building = null
var throne_level: int = 1
## Nombre de tombes normales encore à fouiller (voir _spawn_graveyard/
## _on_grave_clicked) — une fois à 0, enchaîne sur dlg_intro, le dialogue
## d'introduction "habituel" que ce cimetière précède désormais.
var graveyard_remaining: int = 0
## Ids de BuildingData.is_unique déjà construits (voir GameData.buildable_
## buildings/Hud.set_built_unique_ids) — même rôle que throne_building/
## hud.set_throne_placed, mais générique plutôt que câblé en dur sur le
## Trône, pour tout bâtiment limité à 1 exemplaire (ex. la Guilde).
var built_unique_ids: Dictionary = {}
## Empêche deux _check_pending_tutorial_dialogue() concurrents de se marcher
## dessus (chacun attend TUTORIAL_DIALOGUE_DELAY avant de consommer la file).
var _tutorial_dialogue_pending: bool = false


func _ready() -> void:
	MusicUtil.play_looping(self, MUSIC_PATH)

	grid_node = BuildGrid.new()
	add_child(grid_node)

	_ground_corruption = preload("res://scripts/world/ground_corruption_layer.gd").new()
	add_child(_ground_corruption)

	_grid_overlay = GridOverlay.new()
	_grid_overlay.setup(grid_node)
	add_child(_grid_overlay)

	buildings_container = Node2D.new()
	buildings_container.y_sort_enabled = true
	add_child(buildings_container)

	camera = IsoCamera.new()
	add_child(camera)

	# Filtre nocturne (voir night_tint.gd/TimeManager) : sa propre CanvasLayer
	# de calque 1, ajoutée AVANT celle du Hud (juste en dessous) — le Hud
	# reste toujours au-dessus, jamais teinté (voir le commentaire d'en-tête
	# de night_tint.gd pour le détail de cet ordre).
	var night_layer := CanvasLayer.new()
	night_layer.layer = 1
	add_child(night_layer)
	_night_tint = preload("res://scripts/ui/night_tint.gd").new()
	night_layer.add_child(_night_tint)
	TimeManager.is_night_changed.connect(func(is_night: bool) -> void: _night_tint.set_night(is_night))
	# Braises et poussière en suspension au-dessus du filtre nocturne (donc
	# jamais assombries) : le Dominion respire même quand rien ne bouge.
	Fx.ambient(night_layer, "embers", 0.55)
	Fx.ambient(night_layer, "dust", 0.6)

	hud = Hud.new()
	add_child(hud)
	hud.empire_view = self
	hud.build_requested.connect(_start_placement)
	hud.upgrade_requested.connect(_on_upgrade_requested)
	hud.train_requested.connect(_on_train_requested)
	hud.attack_pressed.connect(_on_attack_pressed)
	hud.menu_requested.connect(_toggle_pause_menu)
	hud.servant_assign_requested.connect(_on_servant_assign_requested)
	hud.servant_unassign_requested.connect(_on_servant_unassign_requested)
	hud.servant_evolve_requested.connect(_on_servant_evolve_requested)
	hud.servant_ascend_requested.connect(_on_servant_ascend_requested)
	hud.brew_blood_requested.connect(_on_brew_blood_requested)
	hud.craft_requested.connect(_on_craft_requested)
	hud.produce_requested.connect(_on_produce_requested)
	hud.sacrifice_requested.connect(_on_sacrifice_requested)
	hud.tech_research_requested.connect(_on_tech_research_requested)
	hud.move_requested.connect(_on_move_requested)
	hud.destroy_requested.connect(_on_destroy_requested)
	hud.destroy_confirmed.connect(_on_destroy_confirmed)
	TechManager.age_advanced.connect(_on_tech_age_advanced)

	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	pause_menu.visible = false
	pause_menu.resume_requested.connect(_on_resume)
	pause_menu.save_requested.connect(_save_game)
	pause_menu.quit_to_menu_requested.connect(_on_quit_to_menu)

	# Rattrape le temps passé loin de l'Empire (sur la Carte du monde, ou
	# simplement le jeu fermé) AVANT de lire les bâtiments sauvegardés : sans
	# ça, chantiers et production restaient figés le temps de l'absence
	# (voir EmpireTicker). Aucun effet sur une toute nouvelle partie (pas
	# encore de bâtiments à rattraper).
	EmpireTicker.tick()

	if SaveManager.has_game_started():
		_load_game()
	else:
		_new_game()

	_setup_ground()
	_setup_ground_corruption()

	# Cimetière d'ouverture + dialogue d'introduction (voir _spawn_graveyard/
	# dlg_intro) : le joueur n'a encore ni ressources à consulter, ni
	# bâtiment à construire, ni Carte du monde à visiter tant que le drapeau
	# "intro_done" (posé par le dernier choix de dlg_intro) n'est pas là —
	# couvre aussi bien une toute nouvelle partie (jamais posé) qu'une
	# sauvegarde reprise en pleine intro.
	hud.set_chrome_visible(QuestManager.has_flag("intro_done"))
	# Voir _on_quest_flags_changed : filtre plus fin qu'intro_done seul,
	# appliqué juste après pour avoir le dernier mot sur ce même bouton.
	hud.set_map_button_visible(QuestManager.has_flag("research_tech_done"))
	QuestManager.flags_changed.connect(_on_quest_flags_changed)

	hud.set_throne_level(throne_level)
	hud.set_throne_placed(throne_building != null)
	hud.set_built_unique_ids(built_unique_ids)
	_update_camera_bounds()
	camera.position = grid_node.cell_to_world(Vector2i(grid_node.grid_w / 2, grid_node.grid_h / 2))

	var autosave := Timer.new()
	autosave.wait_time = AUTOSAVE_INTERVAL
	autosave.autostart = true
	autosave.timeout.connect(_save_game)
	add_child(autosave)

	# Sans ce minuteur, la récolte des gisements de la Carte du monde
	# (bois/pierre/fer) ne se répercutait dans ResourceManager qu'au
	# prochain passage sur la Carte (voir WorldMapTicker et
	# world_map_controller._catch_up_elapsed) — la barre de ressources de
	# l'Empire semblait alors figée pour ces ressources-là pendant tout le
	# temps passé ici. Un appel immédiat évite aussi d'attendre le premier
	# intervalle avant le tout premier rafraîchissement.
	# Un raid qui arrive PENDANT que le joueur est ici lui propose de prendre le
	# commandement de la défense (voir WorldMapTicker.raid_arrival_handler).
	WorldMapTicker.raid_arrival_handler = _on_raid_arrival
	CombatFlow.defense_power_provider = _live_defense_power
	WorldMapTicker.battle_report_handler = _on_battle_report
	# Symétrique du raid ci-dessus, mais pour une troupe ENVOYÉE par le joueur
	# qui atteint sa cible pendant qu'il est ici (voir WorldMapTicker.
	# assault_arrival_handler) — demandé : jusqu'ici résolu en silence, sans
	# la moindre chance de prendre le commandement hors de la Carte.
	WorldMapTicker.assault_arrival_handler = _on_assault_arrival
	WorldMapTicker.recover_interrupted_assaults()
	var world_map_ticker := Timer.new()
	world_map_ticker.wait_time = WORLD_MAP_TICK_INTERVAL
	world_map_ticker.autostart = true
	world_map_ticker.timeout.connect(WorldMapTicker.tick)
	add_child(world_map_ticker)
	WorldMapTicker.tick()
	# Une seule lecture, ici, au retour dans l'Empire (bug corrigé, signalé :
	# "la barre saccade toutes les 2 secondes à cause de la lecture de la
	# save") — voir _init_assault_progress/_process : la position de chaque
	# troupe encore en route est ensuite simulée localement (vitesse connue,
	# WorldTroop.SPEED) à chaque frame, comme sur la Carte du monde, plutôt
	# que sautant d'une valeur à l'autre au rythme de WorldMapTicker (2s).
	# Aucune ré-ouverture de la sauvegarde ensuite tant qu'on reste ici :
	# aucun nouvel assaut ne peut être lancé sans passer par la Carte, la
	# liste ne peut donc que RÉTRÉCIR (une arrivée, voir _on_assault_arrival).
	_init_assault_progress()

	ArmyManager.training_changed.connect(_check_first_thralls_quest)
	ArmyManager.training_changed.connect(_check_unit_tutorial_dialogues)
	hud.guild_reward_collected.connect(_on_guild_reward_collected)
	TechManager.tech_researched.connect(_on_tech_researched_tutorial)
	# Rattrape un dialogue de suite du tutoriel resté en attente (voir
	# QuestManager.pending_dialogue_chain) — typiquement l'étape 4 ou 5,
	# complétée sur la Carte du monde (aucune fenêtre de dialogue là-bas) et
	# donc jamais montrée avant ce retour dans l'Empire.
	_check_pending_tutorial_dialogue()

	# Contour animé du tutoriel (voir Hud.set_tutorial_highlight/
	# _refresh_tutorial_highlight) : un minuteur plutôt qu'un signal dédié
	# par source de changement (drapeaux, tiroir Bâtiments ouvert/fermé,
	# onglet de catégorie, tableau de la Guilde...) — bon marché, et évite
	# d'avoir à cabler une notification pour chacune de ces sources.
	var tutorial_highlight_timer := Timer.new()
	tutorial_highlight_timer.wait_time = TUTORIAL_HIGHLIGHT_REFRESH_INTERVAL
	tutorial_highlight_timer.autostart = true
	tutorial_highlight_timer.timeout.connect(_refresh_tutorial_highlight)
	add_child(tutorial_highlight_timer)
	_refresh_tutorial_highlight()


## Agrandit la grille au palier du Trône courant PUIS recentre tout ce qui
## était déjà posé (voir BuildGrid.resize, qui décale déjà son propre
## `occupied`) — sans quoi tout restait ancré au même coin du losange
## (cell(0,0), voir IsoGrid.origin_for_grid) et la nouvelle surface ne
## s'ajoutait donc que d'un côté (signalé : "s'étend vers le bas"). Repositionne
## INCONDITIONNELLEMENT (même si `shift` finit à zéro) : l'origine du losange
## dépend de grid_h (voir IsoGrid.origin_for_grid) et change donc dès que la
## grille grandit, même quand le décalage arrondit à zéro.
func _resize_grid_for_throne_level() -> void:
	var throne_data: BuildingData = GameData.get_building("throne")
	var size: int = throne_data.grid_size_for_level(throne_level)
	var old_w: int = grid_node.grid_w
	var old_h: int = grid_node.grid_h
	var shift: Vector2i = grid_node.resize(size, size)
	for b in buildings_container.get_children():
		if b is Building or b is GraveMarker:
			if b is Building and (b as Building).data.perimeter_only:
				var wall: Building = b
				# Bug corrigé (signalé, capture à l'appui : "l'emplacement reste
				# bloqué, empêchant de nouvelle construction") — BuildGrid.resize()
				# ci-dessus a déjà décalé TOUT son `occupied` de `shift`, murs
				# compris, donc à CE stade la case occupée par ce mur est encore
				# wall.cell + shift (le décalage générique) et non la case
				# épinglée sur le nouveau pourtour que _reposition_perimeter_cell
				# calcule ci-dessous — sans libérer/ré-occuper explicitement,
				# l'ancienne case (jamais réellement couverte par le mur une fois
				# repositionné) restait marquée occupée pour toujours, tandis que
				# sa vraie nouvelle case n'était jamais enregistrée du tout.
				var shifted_cell: Vector2i = wall.cell + shift
				var new_cell: Vector2i = _reposition_perimeter_cell(wall.cell, wall.effective_size(), old_w, old_h, shift)
				grid_node.free_area(shifted_cell, wall.effective_size())
				b.cell = new_cell
				grid_node.occupy(new_cell, wall.effective_size(), wall)
			else:
				b.cell += shift
			b.position = grid_node.cell_to_world(b.cell)
	if _ground_corruption != null and not _ground_corruption.cells.is_empty():
		var shifted_cells: Dictionary = {}
		for cell: Vector2i in _ground_corruption.cells:
			shifted_cells[cell + shift] = _ground_corruption.cells[cell]
		_ground_corruption.cells = shifted_cells
		_ground_corruption.queue_redraw()


## Bâtiments de défense actuellement posés (murs compris) — utilisé par
## Hud._refresh_defense_panel pour résumer les défenses de la cité (voir
## hud.empire_view, seul point d'accès de la Hud à buildings_container).
func get_defense_buildings() -> Array[Building]:
	var result: Array[Building] = []
	for b in buildings_container.get_children():
		if b is Building and (b as Building).data.is_defense:
			result.append(b)
	return result


func _live_defense_power() -> float:
	var damage := 0.0
	var hp := 0.0
	for building in get_defense_buildings():
		damage += building.defense_damage()
		hp += building.defense_hp()
	return sqrt(damage * hp)


## Repositionne une empreinte perimeter_only (Mur d'Os) sur le NOUVEAU
## pourtour plutôt que de simplement lui appliquer `shift` comme aux autres
## bâtiments (ce qui la laisserait à l'INTÉRIEUR du terrain agrandi, hors de
## tout bord) — demandé ("les murs d'os déjà présents seront repoussés sur
## les nouveaux contours"). Le(s) bord(s) touché(s) AVANT l'agrandissement
## (gauche/droite/haut/bas — potentiellement deux à la fois pour un coin) est
## ÉPINGLÉ sur ce même bord après coup ; l'axe qui ne touchait AUCUN bord
## suit le décalage normal comme n'importe quel autre bâtiment, pour rester à
## la même position RELATIVE le long de celui qu'il touche.
func _reposition_perimeter_cell(cell: Vector2i, size: Vector2i, old_w: int, old_h: int, shift: Vector2i) -> Vector2i:
	var new_cell: Vector2i = cell + shift
	if cell.x == 0:
		new_cell.x = 0
	elif cell.x + size.x == old_w:
		new_cell.x = grid_node.grid_w - size.x
	if cell.y == 0:
		new_cell.y = 0
	elif cell.y + size.y == old_h:
		new_cell.y = grid_node.grid_h - size.y
	return new_cell


## Habille le sol de l'Empire du MÊME sol que celui de la Carte du monde à
## l'emplacement du Trône (voir WorldMapController._biome_texture_for_cell,
## même logique de sélection — WorldMapGenerator.biome_id_at/is_water — mais
## une seule cellule ici, celle du centre de la grille GRID_W/GRID_H où le
## Trône est toujours placé, voir world_map_controller._place_player_empire)
## plutôt que l'ancien aplat uni : demandé pour que l'Empire ne semble plus
## flotter sur un fond neutre sans rapport avec son environnement réel.
## Une seule texture pour toute la grille (contrairement à la Carte du
## monde, qui traverse plusieurs biomes) : biome_texture_fn renvoie toujours
## la même, mais réutilise quand même BuildGrid._draw_biome_cells (donc le
## même mécanisme d'échantillonnage continu, voir BIOME_TEXTURE_COVERAGE_
## CELLS) plutôt qu'un simple ColorRect/TextureRect de fond.
func _setup_ground() -> void:
	var world_map: Dictionary = SaveManager.load_game().get("world_map", {})
	var biome_seed: int = int(world_map.get("biome_seed", 0))
	var center := Vector2i(WorldMapController.GRID_W / 2, WorldMapController.GRID_H / 2)
	var biome_id: String = "water" if WorldMapGenerator.is_water(center, biome_seed) else WorldMapGenerator.biome_id_at(center, biome_seed)
	var tex: Texture2D = load(String(WorldMapController.BIOME_TEXTURE_PATHS.get(biome_id, WorldMapController.BIOME_TEXTURE_PATHS["plains"])))
	grid_node.biome_texture_fn = func(_cell: Vector2i) -> Texture2D: return tex
	# Étend ce même sol (assombri) bien au-delà de la grille elle-même — voir
	# BuildGrid.extend_biome_background — pour que le losange jouable ne
	# semble plus flotter sur un fond gris neutre.
	grid_node.extend_biome_background = true
	grid_node.queue_redraw()


## Prépare le calque de corruption (texture vampirique, voir
## WorldMapController.BIOME_TEXTURE_PATHS — la MÊME que celle qui recouvre le
## territoire du joueur sur la Carte du monde, voir _corrupt_area côté
## world_map_controller.gd) puis lance sa progression : un rattrapage
## immédiat (couvre déjà tout le temps écoulé depuis la pose du Trône, y
## compris hors de l'Empire) suivi d'un minuteur qui la fait avancer sous les
## yeux du joueur pendant qu'il reste ici.
func _setup_ground_corruption() -> void:
	_ground_corruption.setup(grid_node, {"vampiric": load(String(WorldMapController.BIOME_TEXTURE_PATHS["vampiric"]))})
	_refresh_empire_corruption()
	var corruption_timer := Timer.new()
	corruption_timer.wait_time = EMPIRE_CORRUPTION_TICK_INTERVAL
	corruption_timer.autostart = true
	corruption_timer.timeout.connect(_refresh_empire_corruption)
	add_child(corruption_timer)


## Étend la corruption jusqu'au rayon (en cellules) correspondant au temps
## RÉEL passé avec le jeu OUVERT depuis la pose du Trône (voir
## SaveManager.empire_corruption_seconds/add_empire_corruption_seconds et la
## constante EMPIRE_CORRUPTION_SECONDS_PER_CELL_RADIUS) — jamais de retrait,
## seulement de nouvelles cellules ajoutées au fil du temps. Balaie le MÊME
## rectangle que le fond assombri de BuildGrid (_draw_biome_background, voir
## grid_node.extend_biome_background/BACKGROUND_EXTEND_CELLS) — PAS
## seulement la grille constructible elle-même (0..grid_w) : demandé, le sol
## vampirique doit aussi gagner le terrain alentour, pas s'arrêter pile au
## bord de la zone de construction. Rien à faire tant que le Trône n'est pas
## encore posé (throne_placed_unix à 0).
##
## Basé sur un TOTAL ACCUMULÉ (empire_corruption_seconds), pas un simple
## "temps écoulé depuis la pose" comme avant (bug corrigé, signalé : "je ne
## veux pas que le temps hors jeu soit décompté", déjà appliqué à la
## production — voir EmpireTicker.tick) : le delta réel depuis le dernier
## appel est borné à la session en cours (voir TimeManager.
## clamp_elapsed_to_session) avant d'être ajouté au total, donc jamais gonflé
## par une fermeture prolongée de l'application. Continue de croître aussi
## bien dans l'Empire que pendant que le joueur est sur la Carte du monde
## (seule la partie "jeu FERMÉ" est exclue) — ce rafraîchissement périodique
## (voir corruption_timer, appelé seulement ici, dans l'Empire) suffit à
## rattraper tout delta accumulé entre-temps au prochain retour.
func _refresh_empire_corruption() -> void:
	var start_unix: float = SaveManager.throne_placed_unix()
	if start_unix <= 0.0 or throne_building == null:
		return
	var now := Time.get_unix_time_from_system()
	var raw_delta: float = maxf(0.0, now - SaveManager.empire_corruption_last_unix())
	var delta: float = TimeManager.clamp_elapsed_to_session(raw_delta)
	var total_seconds: float = SaveManager.add_empire_corruption_seconds(delta, now)
	var radius: float = total_seconds / EMPIRE_CORRUPTION_SECONDS_PER_CELL_RADIUS
	var origin: Vector2 = Vector2(throne_building.cell) + Vector2(throne_building.effective_size()) / 2.0
	var margin: int = BuildGrid.BACKGROUND_EXTEND_CELLS
	# Bornée au rayon RÉELLEMENT atteint (bug d'optimisation corrigé, signalé
	# — audit perf) : balayer tout le rectangle -margin..grid+margin à
	# CHAQUE tick (5s), même en tout début de partie où le rayon ne couvre
	# qu'une poignée de cellules, coûtait O((grille+80)²) et grandissait avec
	# le niveau du Trône. Cette boîte englobante du cercle courant (clampée
	# aux mêmes bornes qu'avant) ramène le coût à O(rayon²) — la boucle finit
	# naturellement par retomber sur le rectangle complet une fois le rayon
	# assez grand pour le dépasser, mêmes bornes finales qu'auparavant.
	var min_x: int = maxi(-margin, int(floor(origin.x - radius)))
	var max_x: int = mini(grid_node.grid_w + margin, int(ceil(origin.x + radius)))
	var min_y: int = maxi(-margin, int(floor(origin.y - radius)))
	var max_y: int = mini(grid_node.grid_h + margin, int(ceil(origin.y + radius)))
	for x in range(min_x, max_x):
		for y in range(min_y, max_y):
			var cell := Vector2i(x, y)
			if _ground_corruption.cells.has(cell):
				continue
			if (Vector2(cell) + Vector2(0.5, 0.5)).distance_to(origin) <= radius:
				_ground_corruption.set_cell(cell, "vampiric")


func _update_camera_bounds() -> void:
	var b: Dictionary = grid_node.bounds_corners()
	camera.set_bounds(Vector2(b["left"].x, b["top"].y), Vector2(b["right"].x, b["bottom"].y))


## Déclenche la déclaration de guerre du Roi Démon (voir DialogueDatabase.
## dlg_demon_king_war) dès que le joueur atteint l'Âge de l'Argent et de l'Or
## (TechManager.AGE_NAMES[4], voir AGE_TRIGGER_TECHS — recherche de Rite de
## Sauve-Argent OU de Rite de Sauve-Avarice). Ce signal ne se déclenche
## qu'UNE SEULE fois pendant la progression réelle (jamais rejoué au
## chargement d'une sauvegarde déjà avancée, voir TechManager.research) : pas
## besoin d'un flag séparé pour éviter un doublon. Son Empire (voir
## DemonKingMarker) n'apparaît sur la Carte du monde qu'au prochain
## chargement de cette dernière (voir
## world_map_controller._maybe_spawn_demon_king, qui se base sur l'ère
## courante plutôt que sur ce signal, puisque la Carte n'est pas forcément
## chargée au moment où l'ère progresse — la recherche se fait ici, dans
## l'Empire).
func _on_tech_age_advanced(age_index: int, _age_name: String) -> void:
	if age_index == 4:
		hud.start_dialogue("dlg_demon_king_war", "")
	elif age_index == 5:
		# Suite directe de dlg_demon_king_war (voir DialogueDatabase) — son
		# dernier choix pose le flag qui rend le Roi Démon réellement
		# attaquable (voir DemonKingMarker.can_configure_assault), demandé
		# suite à l'audit : la progression technologique seule ne doit pas
		# suffire, une petite série narrative dédiée doit d'abord conclure.
		# "demon_king_confrontation_available" posé ICI, séparément du
		# dialogue lui-même (voir QuestManager.available_quests/data/quests/
		# quest_demon_king_confrontation.tres) : filet de sécurité si le
		# joueur quitte (jeu ou simplement cette boîte de dialogue) sans aller
		# au bout du choix — ce signal ne se déclenche qu'UNE SEULE fois, à la
		# progression réelle de l'ère, il ne redirait plus rien ensuite. Le
		# Journal des Quêtes permet alors de rouvrir CE MÊME dialogue depuis
		# le début à tout moment (voir Hud._rebuild_quest_journal/"Parler").
		QuestManager.set_flag("demon_king_confrontation_available")
		hud.start_dialogue("dlg_demon_king_confrontation", "quest_demon_king_confrontation")


func _new_game() -> void:
	# Posé tout de suite (pas seulement à la prochaine autosauvegarde) : la
	# carte du monde est désormais générée et sauvegardée AVANT même
	# d'arriver ici (voir new_game_setup_controller.gd), donc has_save()
	# renvoie déjà "true" — sans ce marqueur distinct, quitter juste après
	# ce point ferait sauter le dialogue d'introduction à la prochaine
	# ouverture (has_game_started() encore "false", mais l'écran de graine
	# ne se represente pas puisqu'il ne se déclenche que depuis le menu).
	SaveManager.mark_game_started()
	throne_level = 1
	_resize_grid_for_throne_level()
	throne_building = null
	built_unique_ids = {}
	_spawn_graveyard()
	hud.start_dialogue("dlg_tomb_call", "")


## Cimetière d'ouverture (voir GraveMarker) : positions fixes fournies par
## le joueur (voir GRAVEYARD_GRAVE_CELLS/GRAVEYARD_MASTER_CELL) plutôt que
## générées par une formule — deux tentatives algorithmiques (éventail
## centré, puis bras en "L") ne correspondaient pas à ce qu'il avait en
## tête ; ses coordonnées exactes règlent la question.
##
## Exactement GRAVEYARD_THRALL_COUNT tombes (au total), choisies au hasard,
## accorderont un Thrall une fois fouillées — SEUL, sans Os ni Sang (voir
## _spawn_grave/_on_grave_clicked) — remplace les 2 Thralls jusqu'ici
## offerts à la pose du Trône (voir _handle_building_placed_quests).
func _spawn_graveyard() -> void:
	var total_graves: int = GRAVEYARD_GRAVE_CELLS.size()
	var thrall_slots: Array[int] = []
	while thrall_slots.size() < GRAVEYARD_THRALL_COUNT:
		var idx: int = randi() % total_graves
		if not thrall_slots.has(idx):
			thrall_slots.append(idx)

	for i in range(total_graves):
		var cell: Vector2i = GRAVEYARD_GRAVE_CELLS[i]
		var grants_thrall: bool = thrall_slots.has(i)
		var reward_bone: float = 0.0 if grants_thrall else randf_range(GRAVEYARD_REWARD_BONE.x, GRAVEYARD_REWARD_BONE.y)
		var reward_blood: float = 0.0 if grants_thrall else randf_range(GRAVEYARD_REWARD_BLOOD.x, GRAVEYARD_REWARD_BLOOD.y)
		_spawn_grave(false, cell, reward_bone, reward_blood, grants_thrall)
	_spawn_grave(true, GRAVEYARD_MASTER_CELL, 0.0, 0.0, false)


func _spawn_grave(is_master: bool, cell: Vector2i, reward_bone: float, reward_blood: float, grants_thrall: bool) -> GraveMarker:
	var marker := GraveMarker.new()
	buildings_container.add_child(marker)
	marker.setup(is_master, cell, grid_node.cell_to_world(cell), reward_bone, reward_blood, grants_thrall)
	grid_node.occupy(cell, marker.effective_size(), marker)
	marker.clicked.connect(_on_grave_clicked)
	if not is_master:
		graveyard_remaining += 1
	return marker


## Tombeau d'Ashvael : un clic l'ouvre (dialogue d'éveil, voir
## DialogueDatabase.dlg_awakening) ET le fait disparaître, comme une tombe
## normale (signalé : il restait planté là indéfiniment auparavant) — pose
## le drapeau "tomb_opened" (voir QuestManager), qui débloque la fouille des
## tombes normales.
## Tombe normale : ne se fouille que le tombeau une fois ouvert ; disparaît,
## accorde sa récompense (voir FloatingReward pour le retour visuel) et
## enchaîne sur dlg_intro (le dialogue d'introduction "habituel") une fois
## la dernière fouillée.
func _on_grave_clicked(marker: GraveMarker) -> void:
	if placing_data != null:
		return
	if marker.is_master:
		if QuestManager.has_flag("tomb_opened"):
			return
		QuestManager.set_flag("tomb_opened")
		Sfx.play("tomb_open")
		Fx.dust(buildings_container, marker.position, 22, Color(0.5, 0.45, 0.4))
		Fx.sparkles(buildings_container, marker.position + Vector2(0, -30), 24)
		grid_node.free_area(marker.cell, marker.effective_size())
		marker.queue_free()
		hud.start_dialogue("dlg_awakening", "")
		return
	if not QuestManager.has_flag("tomb_opened"):
		return
	Sfx.play("grave_dig")
	Fx.dust(buildings_container, marker.position, 10, Color(0.42, 0.32, 0.22))
	# Une tombe qui accorde un Thrall n'accorde RIEN d'autre (voir
	# _spawn_wedge_grave, qui met reward_bone/reward_blood à 0 pour ces
	# tombes-là) : les deux restent mutuellement exclusifs.
	var reward_entries: Array[Dictionary] = []
	if marker.grants_thrall:
		ArmyManager.grant_unit("thrall", 1)
		reward_entries.append({"unit_data": GameData.get_unit("thrall"), "amount": 1})
	else:
		ResourceManager.grant("bone_dust", marker.reward_bone)
		ResourceManager.grant("blood", marker.reward_blood)
		reward_entries.append({"resource_id": "blood", "amount": roundi(marker.reward_blood)})
		reward_entries.append({"resource_id": "bone_dust", "amount": roundi(marker.reward_bone)})
	FloatingReward.spawn(buildings_container, marker.position, reward_entries)
	grid_node.free_area(marker.cell, marker.effective_size())
	marker.queue_free()
	graveyard_remaining -= 1
	if graveyard_remaining <= 0:
		hud.start_dialogue("dlg_intro", "")


func _load_game() -> void:
	var save: Dictionary = SaveManager.load_game()
	ResourceManager.load_from_dict(save.get("resources", {}))
	QuestManager.load_from_dict(save.get("quests", {}))
	ArmyManager.load_from_dict(save.get("army", {}))
	TechManager.load_from_dict(save.get("tech", {}))
	var buildings_data: Array = save.get("buildings", [])

	throne_level = 1
	for entry: Dictionary in buildings_data:
		var d: BuildingData = GameData.get_building(String(entry.get("id", "")))
		if d != null and d.is_town_hall:
			throne_level = int(entry.get("level", 1))
	_resize_grid_for_throne_level()

	# Suspend le recalc_caps() automatique déclenché par CHAQUE bâtiment de
	# stockage au fil de cette boucle (voir ResourceManager._suspend_recalc) —
	# bug corrigé (signalé : "le Sang retombe de 501 à 500 en ouvrant la
	# carte") : sans cette suspension, un bâtiment de stockage enregistré
	# AVANT un autre (ex. l'Entrepôt avant l'Ossuaire) déclenchait un recalc
	# qui ne connaissait pas encore ce second bâtiment, retombait sur un
	# plafond trop bas pour SA ressource, et ÉCRÊTAIT DÉFINITIVEMENT le
	# montant déjà chargé (ResourceManager.load_from_dict ci-dessus) à ce
	# plafond incomplet — jamais restauré, même une fois le bon plafond
	# recalculé l'instant d'après par le second bâtiment.
	ResourceManager._suspend_recalc = true
	for entry: Dictionary in buildings_data:
		var data: BuildingData = GameData.get_building(String(entry.get("id", "")))
		if data == null:
			continue
		var cell := Vector2i(int(entry.get("cell_x", 0)), int(entry.get("cell_y", 0)))
		var b := Building.new()
		buildings_container.add_child(b)
		var t_left: float = float(entry.get("time_left", 0.0)) if bool(entry.get("is_building", false)) else 0.0
		b.setup(data, int(entry.get("level", 1)), cell, t_left, bool(entry.get("mirrored", false)))
		b.load_assigned_units(entry.get("assigned_units", []), entry.get("construction_staff_flags", null))
		b.reconcile_finished_staff()
		b.load_train_queue(entry.get("train_queue", []))
		b.production_batch_remaining = float(entry.get("production_batch_remaining", 0.0))
		b.production_batch_total = float(entry.get("production_batch_total", 0.0))
		b.position = grid_node.cell_to_world(cell)
		grid_node.occupy(cell, b.effective_size(), b)
		b.clicked.connect(_on_building_clicked)
		if data.is_town_hall:
			throne_building = b
			# Rétro-activation (demandé) : une sauvegarde existante d'AVANT
			# l'ajout de la corruption progressive n'a jamais posé cet
			# horodatage (voir SaveManager.mark_throne_placed_now, appelé
			# jusqu'ici seulement à la pose INITIALE du Trône, voir
			# _confirm_placement) — sans ce rattrapage, un Trône déjà bâti de
			# longue date ne déclencherait JAMAIS la corruption de son sol.
			if SaveManager.throne_placed_unix() <= 0.0:
				SaveManager.mark_throne_placed_now()
		if data.is_unique:
			built_unique_ids[data.id] = true
	ResourceManager._suspend_recalc = false
	ResourceManager.recalc_caps()
	for entry: Dictionary in save.get("graves", []):
		var cell := Vector2i(int(entry.get("cell_x", 0)), int(entry.get("cell_y", 0)))
		_spawn_grave(bool(entry.get("is_master", false)), cell, float(entry.get("reward_bone", 0.0)), float(entry.get("reward_blood", 0.0)), bool(entry.get("grants_thrall", false)))
	TimeManager.load_from_dict(save.get("time", {}))
	GuildManager.load_from_dict(save.get("guild", {}))
	WeatherManager.load_from_dict(save.get("weather", {}))


func _save_game() -> bool:
	return SaveManager.save_game(grid_node)


func _on_building_clicked(b: Building) -> void:
	if placing_data != null:
		return
	hud.open_building_panel(b)


func _on_upgrade_requested(b: Building) -> void:
	if not b.can_upgrade():
		return
	var cost: Dictionary = b.upgrade_cost()
	if not ResourceManager.can_afford(cost):
		return
	ResourceManager.spend(cost)
	b.start_upgrade()
	Sfx.play("purchase")
	Sfx.play("upgrade_start")
	Fx.sparkles(b, Vector2(0, -40), 16)
	hud.close_building_panel()


func _on_train_requested(data: UnitData, building: Building) -> void:
	if building.queue_train(data):
		Sfx.play("queue_add")


func _on_servant_assign_requested(b: Building, unit_id: String) -> void:
	Sfx.play("servant_assign")
	b.assign_unit(unit_id)
	hud.refresh_open_building_panel()


func _on_servant_unassign_requested(b: Building, slot_index: int) -> void:
	b.unassign_unit(slot_index)
	hud.refresh_open_building_panel()


func _on_servant_evolve_requested(b: Building, affinity: String) -> void:
	Sfx.play("servant_evolve")
	b.evolve_servant(affinity)
	hud.refresh_open_building_panel()


func _on_servant_ascend_requested(b: Building) -> void:
	b.ascend_servant()
	hud.refresh_open_building_panel()


func _on_brew_blood_requested(b: Building, blood_id: String) -> void:
	b.brew_blood(blood_id)
	hud.refresh_open_building_panel()


func _on_craft_requested(b: Building, amount: int) -> void:
	Sfx.play("craft")
	b.craft_secondary(amount)
	hud.refresh_open_building_panel()


func _on_produce_requested(b: Building, amount: int) -> void:
	Sfx.play("craft")
	b.start_manual_production(amount)
	hud.refresh_open_building_panel()


func _on_sacrifice_requested(selection: Dictionary) -> void:
	if ArmyManager.sacrifice_batch(selection):
		hud._sacrifice_selection.clear()
	hud.refresh_open_building_panel()


func _on_tech_research_requested(tech_id: String) -> void:
	TechManager.research(tech_id)
	hud.refresh_open_tech_panel()


## Calcule le total investi dans un bâtiment (somme des coûts de chaque
## niveau franchi, du niveau 1 au niveau courant) — sert de base au
## remboursement de 75% affiché dans la popin de confirmation avant
## destruction (voir Hud.show_destroy_confirm).
func _compute_refund(b: Building) -> Dictionary:
	var total: Dictionary = {}
	for lvl in range(1, b.level + 1):
		var cost: Dictionary = b.data.cost_for_level(lvl)
		for res_id in cost:
			total[res_id] = float(total.get(res_id, 0.0)) + float(cost[res_id])
	var refund: Dictionary = {}
	for res_id in total:
		var amount: int = int(floor(total[res_id] * 0.75))
		if amount > 0:
			refund[res_id] = amount
	return refund


## Demandé explicitement : "le trône ne doit pas pouvoir être supprimable" —
## le bouton "Supprimer" est déjà masqué pour lui côté Hud (voir
## _refresh_building_panel), mais ce garde reste le seul point de passage
## réel avant l'ouverture de la popin de confirmation : aucune autre voie ne
## peut donc y mener, même si le bouton redevenait visible par erreur un jour.
func _on_destroy_requested(b: Building) -> void:
	if b.data.is_town_hall:
		return
	hud.show_destroy_confirm(b, _compute_refund(b))


func _on_destroy_confirmed(b: Building, refund: Dictionary) -> void:
	Sfx.play("building_destroy")
	if not is_instance_valid(b):
		return
	while b.assigned_units.size() > 0:
		b.unassign_unit(0)
	for res_id in refund:
		ResourceManager.grant(String(res_id), float(refund[res_id]))
	grid_node.free_area(b.cell, b.effective_size())
	if b.data.is_unique:
		built_unique_ids.erase(b.data.id)
		hud.set_built_unique_ids(built_unique_ids)
	Fx.debris(buildings_container, b.position + Vector2(0, -30), 26)
	b.despawn()
	hud.close_building_panel()


func _on_attack_pressed() -> void:
	if not _save_game():
		return
	_suspend_recalc_before_teardown()
	Fx.goto_scene("res://scenes/world_map.tscn")


func _on_resume() -> void:
	pause_menu.close()
	get_tree().paused = false


func _on_quit_to_menu() -> void:
	if not _save_game():
		return
	get_tree().paused = false
	_suspend_recalc_before_teardown()
	Fx.goto_scene("res://scenes/main_menu.tscn")


## Bug corrigé (signalé : "1600 de Sang qui redescend à 500 rien qu'en
## quittant l'Empire", perte QUI RESTE en mémoire même après un aller-retour
## Empire/Carte du monde) : change_scene_to_file libère buildings_container
## bâtiment par bâtiment (voir Building._exit_tree/_unregister), et chaque
## entrepôt désenregistré déclenchait aussitôt ResourceManager.recalc_caps()
## (voir register_storage/unregister_storage, jamais suspendus ici avant ce
## correctif — seul _load_game() les suspendait, à l'ENTRÉE de l'Empire).
## Le plafond de stockage s'effondrait donc progressivement jusqu'à sa base
## PENDANT la fermeture, écrêtant `amounts` (recalc_caps clampe toujours le
## montant courant au nouveau plafond) à une fraction de sa vraie valeur —
## AVANT même que la scène suivante ne recalcule quoi que ce soit à partir
## des données sauvegardées (voir EmpireTicker._recalc_caps_from_entries, qui
## ne fait que corriger le PLAFOND ensuite, jamais le montant déjà perdu).
## Suspendu ici comme au chargement : la scène qu'on quitte n'a plus besoin
## d'aucun plafond de stockage exact, et _load_game() réarme la suspension
## proprement au prochain retour dans l'Empire.
func _suspend_recalc_before_teardown() -> void:
	ResourceManager._suspend_recalc = true


## Vrai tant qu'un mini-jeu de combat commandé par le joueur est ouvert —
## raid (_on_raid_arrival) OU assaut commandé depuis cette notification
## (_on_assault_arrival) : un seul à la fois, jamais deux mini-jeux
## superposés (demandé : "le joueur ne pouvant pas prendre le commandement
## de 2 assauts en même temps" — étendu au raid par cohérence, même
## contrainte). Renommé depuis _raid_command_open, qui ne couvrait jusqu'ici
## que les raids.
var _commanding_battle: bool = false


func _exit_tree() -> void:
	# Ne laisse jamais un gestionnaire pointer vers une scène libérée.
	if WorldMapTicker.raid_arrival_handler.is_valid() and WorldMapTicker.raid_arrival_handler.get_object() == self:
		WorldMapTicker.raid_arrival_handler = Callable()
	if CombatFlow.defense_power_provider.is_valid() and CombatFlow.defense_power_provider.get_object() == self:
		CombatFlow.defense_power_provider = Callable()
	if WorldMapTicker.battle_report_handler.is_valid() and WorldMapTicker.battle_report_handler.get_object() == self:
		WorldMapTicker.battle_report_handler = Callable()
	if WorldMapTicker.assault_arrival_handler.is_valid() and WorldMapTicker.assault_arrival_handler.get_object() == self:
		WorldMapTicker.assault_arrival_handler = Callable()


## Voir WorldMapTicker.raid_arrival_handler : notification "prendre le
## commandement" de la défense. Renvoie faux (le Commandant gère seul) si une
## défense est déjà en cours de commandement.
func _on_raid_arrival(race: String, level: int, village_name: String) -> bool:
	if _commanding_battle:
		return false
	_commanding_battle = true
	Fx.shake_camera(camera, 9.0, 0.45)
	CombatFlow.run_raid(self, race, level, village_name, func(result: Dictionary) -> void:
		_commanding_battle = false
		if bool(result.get("commanded", false)):
			return # l'écran final du mini-jeu a déjà présenté l'issue
		var won: bool = bool(result["victory"])
		hud.show_quest_complete_banner(
			Loc.t("Assaut repoussé par le Commandant") if won else Loc.t("Vos défenses ont cédé"),
			"" if won else Loc.t("Pertes : %s") % CombatFlow.loss_text(result.get("loss", {}))
		)
	)
	return true


## Voir WorldMapTicker.assault_arrival_handler : notification "prendre le
## commandement" d'un assaut lancé par le joueur, dont la troupe atteint sa
## cible pendant qu'il est dans l'Empire — un simple encart cliquable avec
## délai (voir Hud.show_assault_prompt), pas un mini-jeu qui s'ouvre tout de
## suite comme pour un raid (_on_raid_arrival ci-dessus) : une troupe envoyée
## par le joueur lui-même vers un campement distant est moins urgente qu'une
## attaque sur son Dominion. `entry` : celle reçue par le handler (valide en
## LECTURE pour construire le mini-jeu, la troupe reste figée "in_combat"
## tant que la fenêtre de commandement n'est pas retombée) — jamais réutilisée
## pour ÉCRIRE le résultat, voir WorldMapTicker.resolve_village_command qui
## recharge la sauvegarde à cet instant précis pour ça.
## Renvoie faux (demandé : "si le joueur est déjà en mini-jeu... cette
## dernière passera en automatique") si un autre combat est déjà en cours de
## commandement (raid ou assaut précédent, voir _commanding_battle) — la
## notification n'est alors même pas affichée, WorldMapTicker fait trancher
## le Commandant tout de suite plutôt que de faire patienter une notification
## que le joueur ne pourra de toute façon pas honorer avant la fin de sa
## fenêtre.
func _on_assault_arrival(entry: Dictionary) -> bool:
	var village_cell := Vector2i(int(entry.get("cell_x", 0)), int(entry.get("cell_y", 0)))
	# Arrivée : cette troupe n'est plus "en route", retirée de la barre de
	# progression QUELLE QUE SOIT la suite (commandée ou déléguée juste en
	# dessous) — voir _assault_progress_data/_push_assault_progress.
	if _assault_progress_data.erase(village_cell):
		_push_assault_progress()
	if _commanding_battle:
		return false
	var village_name: String = String(entry.get("name", ""))
	var level: int = int(entry.get("level", 1))
	hud.show_assault_prompt(village_cell, village_name, level, WorldMapTicker.assault_command_window_seconds(), func() -> void:
		# Garde-fou (voir _commanding_battle) : la notification reste peut-être
		# cliquable pendant qu'un AUTRE mini-jeu, ouvert entre-temps, occupe
		# déjà l'écran — un clic ne doit alors rien ouvrir de plus.
		if _commanding_battle:
			return
		_commanding_battle = true
		var ctx: Dictionary = WorldMapTicker.build_assault_context(entry)
		var mg: CombatMinigame = CombatMinigame.open(self, ctx)
		mg.finished.connect(func(result: Dictionary) -> void:
			_commanding_battle = false
			WorldMapTicker.resolve_village_command(village_cell, result)
		)
	)
	return true


func _toggle_pause_menu() -> void:
	if pause_menu.visible:
		_on_resume()
	else:
		pause_menu.open()
		get_tree().paused = true


# ------------------------------------------------------------- placement --
func _start_placement(data: BuildingData) -> void:
	moving_building = null
	placing_data = data
	placing_mirrored = false
	hud.close_build_menu()
	if ghost == null:
		ghost = PlacementGhost.new()
		# Dans buildings_container (comme un Building normal), pas en enfant
		# direct de empire_view : sans ça, le fantôme se dessinait toujours
		# devant TOUT bâtiment déjà posé, quelle que soit sa profondeur réelle
		# à l'écran (voir PlacementGhost._process, qui applique désormais la
		# même convention de z_index que Building — bug signalé : "l'image de
		# placement ne respecte pas le premier plan").
		buildings_container.add_child(ghost)
	ghost.set_building(data)
	ghost.visible = true
	hud.show_placement_hint()
	grid_node.highlight_perimeter = data.perimeter_only
	_grid_overlay.queue_redraw()


## Reprend le même flux fantôme/validation que le placement classique, mais
## sur un bâtiment déjà posé : celui-ci reste propriétaire de ses cases sur
## la grille pendant le glissé (is_area_free l'ignore explicitement via le
## paramètre "ignore"), il est juste masqué le temps de choisir sa nouvelle
## case. Annuler restaure l'affichage sans qu'aucun état de grille n'ait
## jamais bougé.
func _on_move_requested(b: Building) -> void:
	Sfx.play("building_pick")
	hud.close_building_panel()
	moving_building = b
	_move_original_cell = b.cell
	placing_data = b.data
	placing_mirrored = b.mirrored
	b.visible = false
	if ghost == null:
		ghost = PlacementGhost.new()
		buildings_container.add_child(ghost)
	ghost.set_building(b.data)
	ghost.set_mirrored(b.mirrored)
	ghost.visible = true
	hud.show_placement_hint()
	grid_node.highlight_perimeter = b.data.perimeter_only
	_grid_overlay.queue_redraw()


func _cancel_placement() -> void:
	if moving_building != null:
		moving_building.visible = true
		moving_building = null
	placing_data = null
	if ghost != null:
		ghost.visible = false
	hud.hide_placement_hint()
	grid_node.highlight_perimeter = false
	_grid_overlay.queue_redraw()


func _placing_effective_size() -> Vector2i:
	return IsoGrid.mirrored_size(placing_data.size, placing_mirrored and placing_data.sprite_path != "")


## Case d'ANCRAGE (coin haut de l'empreinte, voir IsoGrid.cell_to_world) sous
## la souris — décalée d'une demi-empreinte pour que ce soit le CENTRE du
## bâtiment qui suive le curseur, pas ce seul coin (bug signalé : "le curseur
## pointe le carré le plus haut du bâtiment, je voudrais qu'elle soit
## centrée") — sans ce décalage, world_to_cell(mouse_local) renvoyait
## directement la case sous la souris comme coin d'ancrage, poussant tout le
## reste d'une empreinte WxH visuellement vers le bas-droite du curseur au
## lieu de rester centrée dessus. Factorisé ici pour que l'aperçu fantôme
## (_process) et la confirmation réelle (_confirm_placement) retombent
## TOUJOURS sur exactement la même case, comme _is_placement_valid déjà
## partagé entre les deux.
func _placing_cell_at_mouse() -> Vector2i:
	var mouse_local: Vector2 = grid_node.get_local_mouse_position()
	return grid_node.world_to_cell(mouse_local) - _placing_effective_size() / 2


## Valide un emplacement pour placing_data : la case doit être libre, ET, si
## perimeter_only (voir BuildingData, Mur d'Os), toucher un bord de la zone
## constructible — factorisé ici pour que l'aperçu fantôme (_process) et la
## confirmation réelle (_confirm_placement) appliquent EXACTEMENT la même
## règle, jamais un aperçu vert sur une case que la confirmation refuserait.
func _is_placement_valid(cell: Vector2i) -> bool:
	var size: Vector2i = _placing_effective_size()
	if not grid_node.is_area_free(cell, size, moving_building):
		return false
	if placing_data.perimeter_only and not grid_node.is_on_perimeter(cell, size):
		return false
	return true


func _confirm_placement() -> void:
	var cell: Vector2i = _placing_cell_at_mouse()
	SessionLog.record("place_or_move_building", {"cell": str(cell), "building": placing_data.id if placing_data != null else "", "mirrored": placing_mirrored, "moving": moving_building != null})
	if not _is_placement_valid(cell):
		return
	if moving_building != null:
		var b := moving_building
		grid_node.free_area(_move_original_cell, b.effective_size())
		b.set_mirrored(placing_mirrored) # touche R pendant le déplacement, voir _unhandled_input
		b.cell = cell
		b.position = grid_node.cell_to_world(cell)
		grid_node.occupy(cell, b.effective_size(), b)
		Sfx.play("building_drop")
		Fx.dust(buildings_container, b.position, 12)
		Fx.squash(b, 0.08, 0.45)
		_cancel_placement()
		return
	var cost: Dictionary = placing_data.cost_for_level(1)
	if not ResourceManager.can_afford(cost):
		return
	Sfx.play("build_place")
	Sfx.play("purchase")
	ResourceManager.spend(cost)
	var b := Building.new()
	buildings_container.add_child(b)
	b.setup(placing_data, 1, cell, -1.0, placing_mirrored)
	b.position = grid_node.cell_to_world(cell)
	grid_node.occupy(cell, b.effective_size(), b)
	Fx.dust(buildings_container, b.position, 16)
	Fx.squash(b, 0.14, 0.6)
	Fx.shake_camera(camera, 3.0, 0.18)
	b.clicked.connect(_on_building_clicked)
	if placing_data.is_town_hall:
		throne_building = b
		hud.set_throne_placed(true)
		SaveManager.mark_throne_placed_now()
	if placing_data.is_unique:
		built_unique_ids[placing_data.id] = true
		hud.set_built_unique_ids(built_unique_ids)
	_handle_building_placed_quests(placing_data)
	_handle_building_placed_tutorials(placing_data)
	_cancel_placement()


## Détection des étapes 1/2 du tutoriel (voir DialogueDatabase et
## _check_first_thralls_quest pour l'étape 3) — extrait de _confirm_placement
## pour rester testable sans dépendre du placement piloté à la souris (voir
## scripts/dev/smoke_test.gd, qui appelle cette fonction directement après un
## Building.setup() manuel, comme pour tout le reste de ce test).
func _handle_building_placed_quests(data: BuildingData) -> void:
	if data.is_town_hall:
		if not QuestManager.is_completed("quest_throne"):
			QuestManager.complete("quest_throne")
			# Les 2 Thralls de départ ne viennent plus de la pose du Trône : ils
			# sont désormais accordés par la fouille du cimetière d'ouverture
			# (voir _spawn_graveyard/_on_grave_clicked), AVANT même que le Trône
			# ne soit bâti.
			hud.show_quest_complete_banner("Le Trône Écarlate")
			# Amorce la suite du tutoriel (voir _check_pending_tutorial_dialogue) :
			# quelques secondes après, Ashvael enchaîne sur le Puits de Sang.
			QuestManager.set_flag("throne_placed_done")
			QuestManager.queue_tutorial_dialogue("dlg_blood_well_intro", "quest_blood_well")
			_check_pending_tutorial_dialogue()
	elif data.id == "blood_well" and not QuestManager.is_completed("quest_blood_well"):
		QuestManager.complete("quest_blood_well")
		QuestManager.set_flag("blood_well_done")
		hud.show_quest_complete_banner("Le Puits de Sang")
		QuestManager.queue_tutorial_dialogue("dlg_sanctuary_intro", "quest_sanctuary")
		_check_pending_tutorial_dialogue()
	elif data.id == "sanctuary" and not QuestManager.is_completed("quest_sanctuary"):
		QuestManager.complete("quest_sanctuary")
		QuestManager.set_flag("sanctuary_done")
		hud.show_quest_complete_banner("Le Charnier Ancestral")
		QuestManager.queue_tutorial_dialogue("dlg_crypt_intro", "quest_crypt")
		_check_pending_tutorial_dialogue()
	elif data.id == "crypt_of_thralls" and not QuestManager.is_completed("quest_crypt"):
		QuestManager.complete("quest_crypt")
		QuestManager.set_flag("crypt_done")
		hud.show_quest_complete_banner("La Crypte des Thralls")
		QuestManager.queue_tutorial_dialogue("dlg_first_thralls_intro", "quest_first_thralls")
		_check_pending_tutorial_dialogue()
	elif data.id == "guild" and not QuestManager.is_completed("quest_guild"):
		QuestManager.complete("quest_guild")
		QuestManager.set_flag("guild_done")
		hud.show_quest_complete_banner("La Guilde des Aventuriers")
		# Garantit un contrat trivialement validable dès l'ouverture de la
		# Guilde (voir GuildManager.force_add_quest) — sans ça, le tirage
		# aléatoire habituel pourrait proposer un contrat long ou coûteux pile
		# pour cette étape du tutoriel, censée n'être qu'une prise en main
		# rapide d'accepter-puis-valider un contrat.
		GuildManager.force_add_quest("guild_q_rat_infestation")
		QuestManager.queue_tutorial_dialogue("dlg_guild_contract_intro", "quest_guild_contract")
		_check_pending_tutorial_dialogue()


## Bâtiments dont la PREMIÈRE pose déclenche une aparté explicative d'Ashvael
## (demandé : "de nombreux flags de déclenchement de dialogue, servant de
## tutoriel/explication" — analyse du jeu entier, au-delà de la chaîne
## linéaire ci-dessus qui s'arrête à "L'Éclaireur"/send_scout_done). Plusieurs
## bâtiments partagent volontairement le même flag/dialogue (ex. Entrepôt/
## Ossuaire/Coffre-Fort Osseux) : la LEÇON est la même (le stockage), pas
## la peine de la répéter pour chaque variante posée en premier. Ni quête ni
## bannière ici (contrairement à _handle_building_placed_quests) : ce ne sont
## que des apartés, pas des objectifs à valider.
const BUILDING_TUTORIAL_DIALOGUES := {
	"warehouse": {"flag": "storage_intro_seen", "dialogue": "dlg_storage_intro"},
	"ossuary": {"flag": "storage_intro_seen", "dialogue": "dlg_storage_intro"},
	"bone_vault": {"flag": "storage_intro_seen", "dialogue": "dlg_storage_intro"},
	"wall": {"flag": "defense_intro_seen", "dialogue": "dlg_defense_intro"},
	"bone_spire": {"flag": "defense_intro_seen", "dialogue": "dlg_defense_intro"},
	"blood_tower": {"flag": "defense_intro_seen", "dialogue": "dlg_defense_intro"},
	"bastion_de_fer": {"flag": "defense_intro_seen", "dialogue": "dlg_defense_intro"},
	"scierie": {"flag": "transformation_intro_seen", "dialogue": "dlg_transformation_intro"},
	"briqueterie": {"flag": "transformation_intro_seen", "dialogue": "dlg_transformation_intro"},
	"acierie": {"flag": "transformation_intro_seen", "dialogue": "dlg_transformation_intro"},
	"night_orchard": {"flag": "staffed_production_intro_seen", "dialogue": "dlg_staffed_production_intro"},
	"blessed_quarry": {"flag": "staffed_production_intro_seen", "dialogue": "dlg_staffed_production_intro"},
	"reposoir_serviteurs": {"flag": "housing_intro_seen", "dialogue": "dlg_housing_intro"},
	"blood_altar": {"flag": "blood_altar_intro_seen", "dialogue": "dlg_blood_altar_intro"},
	"sacrificial_altar": {"flag": "sacrifice_intro_seen", "dialogue": "dlg_sacrifice_intro"},
	"summoning_ritual": {"flag": "summoning_intro_seen", "dialogue": "dlg_summoning_intro"},
	"thrall_arena": {"flag": "thrall_arena_intro_seen", "dialogue": "dlg_thrall_arena_intro"},
}


func _handle_building_placed_tutorials(data: BuildingData) -> void:
	var entry: Dictionary = BUILDING_TUTORIAL_DIALOGUES.get(data.id, {})
	if entry.is_empty():
		return
	var flag: String = String(entry["flag"])
	if QuestManager.has_flag(flag):
		return
	QuestManager.set_flag(flag)
	QuestManager.queue_tutorial_dialogue(String(entry["dialogue"]), "")
	_check_pending_tutorial_dialogue()


## Pendant de BUILDING_TUTORIAL_DIALOGUES, mais pour la toute première fois
## que le joueur POSSÈDE une unité d'un type donné (voir ArmyManager.army) —
## déclenché par ArmyManager.training_changed (même signal que _check_first_
## thralls_quest, émis dès la mise en file ET à l'octroi final, voir Building.
## _tick_train_queue/queue_train), pas par la construction du bâtiment qui
## l'entraîne : ces unités n'existent pas encore à la pose du bâtiment, le
## joueur doit d'abord en exhumer/évoluer une pour "la rencontrer". Un seul
## déclenchement par appel (return dès qu'un flag est posé) : suffisant en
## pratique (deux unités inédites achevant leur exhumation exactement la même
## frame est un cas limite négligeable), et évite d'empiler plusieurs
## dialogues d'un coup dans la file (voir QuestManager.pending_dialogue_chain).
const UNIT_TUTORIAL_DIALOGUES := [
	{"units": ["garde_dairain"], "flag": "garde_dairain_seen", "dialogue": "dlg_garde_dairain_first"},
	{"units": ["loup_garou"], "flag": "loup_garou_seen", "dialogue": "dlg_loup_garou_first"},
	{"units": ["banshee"], "flag": "banshee_seen", "dialogue": "dlg_banshee_first"},
	{"units": ["nightwing"], "flag": "nightwing_seen", "dialogue": "dlg_nightwing_first"},
	{"units": ["silver_reaper"], "flag": "silver_reaper_seen", "dialogue": "dlg_silver_reaper_first"},
	{"units": ["gold_warden"], "flag": "gold_warden_seen", "dialogue": "dlg_gold_warden_first"},
	{"units": ["thrall_ascendant"], "flag": "thrall_ascendant_seen", "dialogue": "dlg_thrall_ascendant_first"},
	{"units": ["void_wraith", "dread_progenitor", "adamant_colossus"], "flag": "summon_first_seen", "dialogue": "dlg_summon_first"},
]


func _check_unit_tutorial_dialogues() -> void:
	for entry: Dictionary in UNIT_TUTORIAL_DIALOGUES:
		var flag: String = String(entry["flag"])
		if QuestManager.has_flag(flag):
			continue
		var owned := false
		for unit_id in (entry["units"] as Array):
			if int(ArmyManager.army.get(String(unit_id), 0)) > 0:
				owned = true
				break
		if owned:
			QuestManager.set_flag(flag)
			QuestManager.queue_tutorial_dialogue(String(entry["dialogue"]), "")
			_check_pending_tutorial_dialogue()
			return


## Détecte le LANCEMENT de la toute première exhumation par le JOUEUR (voir
## ArmyManager.units_queued_count/register_queued_training) — déclenché par
## ArmyManager.training_changed (émis dès Building.queue_train, pas
## seulement à la fin de la fabrication : demande explicite, la quête ne
## doit pas attendre que le thrall sorte de la file). Bug corrigé (voir
## historique) : comparait auparavant ArmyManager.total_army_count() à 2 (le
## nombre offert par le cimetière d'ouverture, voir GRAVEYARD_THRALL_COUNT)
## sur un simple army_changed, ce qui validait la quête à tort dès qu'un
## army_changed quelconque survenait (ex. assigner un serviteur ailleurs) SI
## la Population avait déjà dépassé 2 par un autre moyen qu'un entraînement.
func _check_first_thralls_quest() -> void:
	if QuestManager.is_completed("quest_first_thralls") or not QuestManager.has_flag("crypt_done"):
		return
	if ArmyManager.units_queued_count <= 0:
		return
	QuestManager.complete("quest_first_thralls")
	QuestManager.set_flag("first_thralls_done")
	hud.show_quest_complete_banner("Les Premiers Thralls")
	QuestManager.queue_tutorial_dialogue("dlg_guild_intro", "quest_guild")
	_check_pending_tutorial_dialogue()


## Détecte la toute première VALIDATION d'un contrat de Guilde par le joueur
## (voir Hud.guild_reward_collected, émis uniquement au clic "Récupérer" —
## GuildManager.validate_quest) — étape "Premier Contrat" du tutoriel (voir
## _handle_building_placed_quests, qui force un contrat trivialement
## validable dès la construction de la Guilde).
func _on_guild_reward_collected(_guild_quest_id: String) -> void:
	Sfx.play("guild_reward")
	if QuestManager.is_completed("quest_guild_contract") or not QuestManager.has_flag("guild_done"):
		return
	QuestManager.complete("quest_guild_contract")
	QuestManager.set_flag("guild_contract_done")
	hud.show_quest_complete_banner("Premier Contrat")
	# Voir GuildManager.reset/_on_tick : le tableau restait volontairement
	# vide (hormis le contrat forcé ci-dessus) tant que cette étape n'était
	# pas terminée — l'alimentation normale (un contrat aléatoire par délai)
	# ne démarre qu'à partir de maintenant.
	GuildManager.begin_normal_feed()
	QuestManager.queue_tutorial_dialogue("dlg_research_tech_intro", "quest_research_tech")
	_check_pending_tutorial_dialogue()


## Détecte la toute première technologie recherchée par le joueur (voir
## TechManager.tech_researched, émis par TechManager.research) — étape "Le
## Savoir du Dominion" du tutoriel, qui enchaîne enfin sur l'ouverture de la
## Carte du monde (voir _on_quest_flags_changed, drapeau "research_tech_done").
func _on_tech_researched_tutorial(_tech_id: String) -> void:
	if QuestManager.is_completed("quest_research_tech") or not QuestManager.has_flag("guild_contract_done"):
		return
	QuestManager.complete("quest_research_tech")
	QuestManager.set_flag("research_tech_done")
	hud.show_quest_complete_banner("Le Savoir du Dominion")
	# Contrat de transition garanti : ses 3 points de Technologie financent
	# Trésorerie + la branche matériaux même si le premier choix était autre.
	GuildManager.force_add_quest("guild_q_human_veilleur")
	QuestManager.queue_tutorial_dialogue("dlg_send_gather_intro", "quest_send_gather")
	_check_pending_tutorial_dialogue()


## Contour animé (voir Hud.set_tutorial_highlight/TutorialHighlight) autour
## de l'élément que le tutoriel demande de cliquer ENSUITE — dérivé de la
## même progression de drapeaux que le reste du tutoriel (voir
## QuestManager.tutorial_required_building_id et les drapeaux "*_done" posés
## ci-dessus), rappelé par un minuteur court (voir TUTORIAL_HIGHLIGHT_REFRESH_
## INTERVAL) plutôt que sur chaque source de changement individuellement.
## Ne couvre QUE les éléments fiablement retrouvables ici (boutons de la
## barre du haut, tiroir Bâtiments) — les étapes qui demandent d'interagir
## avec un bâtiment déjà posé sur la grille (former un thrall, accepter un
## contrat à la Guilde) restent sans contour dédié, la restriction du menu
## et les bannières de quête suffisant déjà à les rendre repérables.
## Masqué tant qu'un dialogue est affiché (voir Hud.is_dialogue_active) ET
## tant que le dialogue de l'étape en cours n'a pas été refermé (voir les
## drapeaux "*_intro_seen") — demandé : le contour ne doit apparaître qu'UNE
## FOIS le dialogue de la quête terminé, jamais pendant ni avant (le premier
## seul ne suffit pas : sans le second, la cible suivante s'allumait déjà
## pendant le court délai — voir TUTORIAL_DIALOGUE_DELAY — précédant
## l'ouverture réelle du dialogue qui la présente).
func _refresh_tutorial_highlight() -> void:
	if not QuestManager.has_flag("intro_done") or QuestManager.has_flag("send_scout_done") or hud.is_dialogue_active():
		hud.set_tutorial_highlight(null)
		return

	var building_id: String = QuestManager.tutorial_required_building_id()
	if building_id != "":
		hud.set_tutorial_highlight(_tutorial_highlight_for_building(building_id))
		return

	if not QuestManager.has_flag("guild_done"):
		hud.set_tutorial_highlight(null) # "former le premier thrall" : pas de cible fiable
		return

	if not QuestManager.has_flag("guild_contract_done"):
		# Accepter le contrat se fait sur le bâtiment lui-même (pas de cible
		# fiable) ; le valider, une fois accepté, se fait depuis le Journal.
		var accepted: bool = GuildManager.active_ids.has("guild_q_rat_infestation")
		hud.set_tutorial_highlight(hud.get_quests_button() if accepted else null)
		return

	if not QuestManager.has_flag("research_tech_intro_seen"):
		hud.set_tutorial_highlight(null)
		return

	if not QuestManager.has_flag("research_tech_done"):
		hud.set_tutorial_highlight(hud.get_tech_button())
		return

	if not QuestManager.has_flag("send_gather_intro_seen"):
		hud.set_tutorial_highlight(null)
		return

	if not QuestManager.has_flag("send_gather_done") or not QuestManager.has_flag("send_scout_done"):
		hud.set_tutorial_highlight(hud.get_map_nav_button())
		return

	hud.set_tutorial_highlight(null)


## Le bâtiment demandé (voir tutorial_required_building_id) peut être dans
## une catégorie du tiroir Bâtiments différente de celle actuellement
## affichée (ex. la Crypte des Thralls est en "Militaire", pas "Production")
## — priorité, dans l'ordre : ouvrir le tiroir, puis basculer sur le bon
## onglet, puis enfin la carte elle-même une fois visible.
func _tutorial_highlight_for_building(building_id: String) -> Control:
	if not hud.is_build_menu_open():
		return hud.get_build_menu_button()
	var data: BuildingData = GameData.get_building(building_id)
	if data != null and hud.get_current_build_category() != data.category:
		return hud.get_category_button(data.category)
	var card: Control = hud.find_build_card(building_id)
	return card if card != null else hud.get_build_menu_button()


## Consomme le prochain dialogue de suite du tutoriel (voir QuestManager.
## pending_dialogue_chain) après le délai demandé — appelé aussi bien juste
## après l'action qui vient de le mettre en attente (déjà dans l'Empire) que
## depuis _ready() (retour depuis la Carte du monde, où l'étape 4/5 a pu être
## complétée sans qu'aucun dialogue n'ait pu s'y afficher). _tutorial_dialogue_pending
## évite deux appels concurrents de se marcher dessus.
func _check_pending_tutorial_dialogue() -> void:
	if _tutorial_dialogue_pending or QuestManager.pending_dialogue_chain.is_empty():
		return
	_tutorial_dialogue_pending = true
	await get_tree().create_timer(TUTORIAL_DIALOGUE_DELAY).timeout
	while hud.is_dialogue_active():
		await get_tree().create_timer(1.0).timeout
	var entry: Dictionary = QuestManager.pop_pending_dialogue()
	_tutorial_dialogue_pending = false
	if entry.is_empty():
		return
	hud.start_dialogue(String(entry.get("dialogue_id", "")), String(entry.get("quest_id", "")))


## Fait réapparaître la Hud (voir hud.set_chrome_visible ci-dessus) dès que
## "intro_done" est posé — appelé à chaque changement de drapeau, pas
## seulement celui-là, donc sans effet tant qu'il n'y est pas encore.
func _on_quest_flags_changed() -> void:
	if QuestManager.has_flag("intro_done"):
		hud.set_chrome_visible(true)
	# APRÈS set_chrome_visible (qui rend, lui, ce même bouton visible dès
	# "intro_done") pour garder le dernier mot sur ce filtre plus fin —
	# masqué jusqu'à l'étape du tutoriel qui en a besoin (demandé).
	hud.set_map_button_visible(QuestManager.has_flag("research_tech_done"))


func _unhandled_input(event: InputEvent) -> void:
	if hud.is_dialogue_active():
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if placing_data != null:
			_cancel_placement()
		else:
			_toggle_pause_menu()
		return
	if placing_data == null:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_R:
		# Fonctionne aussi bien au placement initial que pendant un
		# déplacement (voir _on_move_requested) : la rotation choisie n'est
		# appliquée au vrai bâtiment qu'à la confirmation (voir
		# _confirm_placement), le fantôme seul reflète l'aperçu jusque-là.
		placing_mirrored = not placing_mirrored
		if ghost != null:
			ghost.set_mirrored(placing_mirrored)
		return
	if event is InputEventMouseButton:
		# Clic gauche : ne confirme le placement qu'au relâchement, et
		# seulement si la souris n'a pas bougé au-delà du seuil de
		# IsoCamera.CLICK_DRAG_THRESHOLD — au-delà, ce geste a servi à
		# déplacer la caméra (glisser sur une zone vide), pas à placer.
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_left_press_pos = event.position
			elif (event.position - _left_press_pos).length() < IsoCamera.CLICK_DRAG_THRESHOLD:
				_confirm_placement()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			_cancel_placement()


func _process(_delta: float) -> void:
	if placing_data != null and ghost != null:
		var cell: Vector2i = _placing_cell_at_mouse()
		ghost.position = grid_node.cell_to_world(cell)
		ghost.set_valid(_is_placement_valid(cell))

	if throne_building != null and is_instance_valid(throne_building):
		if not throne_building.is_building and throne_building.level != throne_level:
			throne_level = throne_building.level
			_resize_grid_for_throne_level() # recentre déjà tout ce qui est posé
			_update_camera_bounds()
			hud.set_throne_level(throne_level)

	if not _assault_progress_data.is_empty():
		_push_assault_progress()


## Voir WorldMapTicker.battle_report_handler : une troupe arrivée pendant que le
## joueur est ici est résolue automatiquement (le Commandant) — le résultat et
## le butin s'affichent pour ne pas passer inaperçus.
## Bug corrigé (signalé) : une défaite affichait "Quête accomplie : Défaite
## contre X" — ce n'est pas une quête. Même notification en haut à droite que
## sur la Carte du monde désormais (voir Hud.show_battle_toast/
## build_battle_toast_card), `report` ayant déjà exactement la forme attendue
## (voir WorldMapTicker._reports).
func _on_battle_report(report: Dictionary) -> void:
	hud.show_battle_toast(report)


## Alimente Hud.refresh_assault_progress (demandé : "je veux une notification
## en haut à droite avec une barre de progression... il peut avoir plusieurs
## assauts en même temps") avec toutes les troupes actuellement EN ROUTE vers
## un campement — relit la sauvegarde à chaque appel (comme WorldMapTicker
## lui-même, jamais un état gardé en mémoire ici) plutôt que de dépendre d'un
## VillageMarker vivant, qui n'existe pas tant que la Carte du monde n'est pas
## la scène active.
## cell (Vector2i) -> {"village": String, "race": String, "start_progress":
## float, "start_unix": float, "total_dist": float} — une entrée par troupe
## "traveling_out" lue UNE FOIS (voir _init_assault_progress), simulée
## ensuite localement à chaque frame (voir _process) plutôt que relue.
var _assault_progress_data: Dictionary = {}


## Lit la sauvegarde une seule fois pour amorcer _assault_progress_data (voir
## son commentaire) : chaque troupe encore en route part de sa progression
## RÉELLE à CET instant (start_progress/start_unix), que _process extrapole
## ensuite à la vitesse connue (WorldTroop.SPEED) sans plus jamais rouvrir le
## fichier — bug corrigé (signalé) : relire toutes les WORLD_MAP_TICK_INTERVAL
## (2s) faisait sauter la barre d'une valeur à l'autre au lieu de glisser.
func _init_assault_progress() -> void:
	var villages: Array = SaveManager.load_game().get("world_map", {}).get("villages", [])
	var now: float = Time.get_unix_time_from_system()
	for raw in villages:
		var v: Dictionary = raw
		if String(v.get("state", "")) == "traveling_out":
			var cell := Vector2i(int(v.get("cell_x", 0)), int(v.get("cell_y", 0)))
			_assault_progress_data[cell] = {
				"village": String(v.get("name", "")), "race": String(v.get("race", "human")),
				"start_progress": float(v.get("travel_progress", 0.0)), "start_unix": now,
				"total_dist": maxf(1.0, float(v.get("travel_total_dist", 1.0))),
			}
	_push_assault_progress()


## Reconstruit la liste affichée (voir Hud.refresh_assault_progress) à partir
## de la progression EXTRAPOLÉE de chaque entrée de _assault_progress_data —
## appelé à chaque frame par _process, jamais depuis une lecture de fichier.
func _push_assault_progress() -> void:
	var now: float = Time.get_unix_time_from_system()
	var entries: Array = []
	for cell in _assault_progress_data:
		var d: Dictionary = _assault_progress_data[cell]
		var elapsed: float = now - float(d["start_unix"])
		var progress: float = clampf(float(d["start_progress"]) + (WorldTroop.SPEED * elapsed) / float(d["total_dist"]), 0.0, 1.0)
		entries.append({"cell": cell, "village": d["village"], "race": d["race"], "progress": progress})
	hud.refresh_assault_progress(entries)
