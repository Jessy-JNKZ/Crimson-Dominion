class_name Building
extends Node2D

## Un bâtiment placé sur la grille de l'empire. Visuel "bloc extrudé" en
## vue 3/4 : un losange (toit) + deux faces latérales assombries, dessinés
## en code à partir de BuildingData (placeholder, remplaçable par de vrais
## sprites plus tard sans toucher à la logique ci-dessous).
##
## Jusqu'à data.max_servants unités (n'importe quel type possédé, pas
## seulement des Thralls) peuvent être assignées à chaque emplacement de
## service : pendant la construction, elles accélèrent le chantier ; une
## fois le bâtiment achevé, elles boostent sa production/stockage/logement.

signal clicked(building: Building)

const SERVANT_BONUS_PER_UNIT := 0.25
## Seule l'Arène des Thralls pratique désormais l'évolution. Les autres
## affinités de bâtiment restent des bonus de production, pas des recettes.
const EVOLUTION_BLOOD := {"war": "blood_orc"}
## Rituels de l'Autel du Sang (voir BuildingData.brewable_bloods/can_brew_
## blood/brew_blood) : un Sang spécial par rang de puissance, dans le même
## ordre que celui des campements du Monde qui les procurent normalement
## (voir VillageMarker.RACE_POWER_MULT/world_map_generator.VILLAGE_DISTANCE_
## TIER, du plus commun/faible — Orc — au plus rare/redoutable — Démon) :
## demandé ("plus le sang est de haut rang plus le temps de production sera
## élevé"), coût en ressources ET durée croissants avec le rang. "sacrifice"
## (Sang de Démon seulement) : 1 Thrall LIBRE, en écho à la description de
## l'Autel ("le sang d'orc et le VÔTRE se mêlent en un rituel interdit") —
## un rituel qui invoque le Sang le plus redoutable du jeu exige de payer
## d'un peu du vôtre, pas seulement de ressources. Valeurs de départ, à
## ajuster librement : aucune autre partie du code n'en dépend.
const BLOOD_RECIPES := {
	"blood_orc": {"cost": {"blood": 150.0}, "seconds": 30.0},
	"blood_elf": {"cost": {"blood": 250.0, "bone_dust": 50.0}, "seconds": 60.0},
	"blood_werewolf": {"cost": {"blood": 350.0, "bone_dust": 120.0}, "seconds": 100.0},
	"blood_witch": {"cost": {"blood": 500.0, "bone_dust": 200.0}, "seconds": 150.0},
	"blood_demon": {"cost": {"blood": 700.0, "bone_dust": 300.0}, "seconds": 220.0, "sacrifice_unit": "thrall"},
}
## Premier palier d'évolution (voir evolve_servant) : une vraie UnitData
## (data/units/thrall_ascendant.tres) comme n'importe quelle autre, obtenue
## en consommant un Thrall LIBRE de l'armée — jamais un serviteur assigné
## (demandé : "le bouton évoluer doit automatiquement utiliser un thrall de
## libre sans avoir besoin de le mettre dans le bâtiment").
const ASCENDANT_UNIT_ID := "thrall_ascendant"
## Coût du SECOND palier (voir can_ascend_servant/ascend_servant), dans la
## même ressource que le premier (EVOLUTION_BLOOD) — trois fois plus cher,
## un second palier devant rester nettement plus rare que le premier.
const ASCEND_BLOOD_COST := 3
const PROGRESS_SHADER := preload("res://assets/shaders/building_progress.gdshader")
## Hauteur PARTAGÉE par _progress et _production_icon_frame (voir
## _build_visuals) — demandé ("l'image... doit être aussi haute que la
## hauteur de la barre") : les deux sont dimensionnés à partir de CETTE seule
## valeur, jamais l'un sans l'autre, pour qu'ils restent alignés quoi qu'il
## arrive.
const PRODUCTION_ROW_HEIGHT := 16.0
const PRODUCTION_ROW_GAP := 3.0

var data: BuildingData
var level: int = 1
var cell: Vector2i = Vector2i.ZERO
var is_building: bool = true
var time_left: float = 0.0
var mirrored: bool = false # image en miroir horizontal, choisie au placement (touche R)
var assigned_units: Array[String] = [] # un id d'unité par emplacement occupé
## Parallèle à assigned_units : vrai uniquement pour les ouvriers ajoutés
## pendant le chantier en cours. Persisté pour les chantiers interrompus par
## un changement de scène ; les servants antérieurs à une amélioration restent.
var construction_staff_flags: Array[bool] = []
## File d'entraînement PROPRE à ce bâtiment (voir ArmyManager.MAX_QUEUE,
## queue_train/_tick_train_queue) — [{"unit_id": String, "time_left": float,
## "total": float}]. Corrige un bug signalé : une seule file de 4
## emplacements était jusqu'ici partagée par TOUS les bâtiments
## d'entraînement du jeu (ArmyManager.queue, globale). Jamais sauvegardée
## (comme l'ancienne file globale) : une exhumation en cours au moment de
## quitter la partie est simplement perdue avec son bâtiment, voir despawn()
## pour le remboursement à la destruction volontaire.
var train_queue: Array = []

## Quantité (unités de data.produces_resource) restant à produire du lot
## manuel en cours — voir data.manual_production/start_manual_production,
## ResourceManager._on_tick (qui ne fait avancer un bâtiment
## manual_production que tant que ceci est > 0, et le décrémente au même
## rythme que la production réellement créditée). 0 = inactif : contrairement
## à un producteur passif classique, un bâtiment manual_production ne produit
## RIEN tant qu'aucun lot n'a été lancé.
var production_batch_remaining: float = 0.0
## Taille du lot en cours, nécessaire pour afficher « produit / lancé ».
## Conservée lors des changements de scène comme le reliquat ci-dessus.
var production_batch_total: float = 0.0

var _corners: Dictionary = {}
var _height: float = 0.0
var _hovered: bool = false

var _button: Button
var _sprite_button: TextureButton
var _sprite_material: ShaderMaterial
var _icon: Label
var _level_label: Label
var _servant_label: Label
## Barre au-dessus du bâtiment (voir _build_visuals) : montre la construction
## (progression réelle, comme avant), sinon l'entraînement (tête de
## train_queue, progression réelle) ou la production (manuelle en cours ou
## passive continue), sous forme d'un cycle qui se répète toutes les
## 60/production_per_min secondes — voir current_activity/
## _refresh_activity_visual. Désormais créée pour TOUS les bâtiments (avant :
## seulement ceux sans sprite_path, la construction s'affichait ailleurs —
## voir _update_build_progress_visual — pour les autres) : demandé ("une
## barre de production... au-dessus de l'image du bâtiment").
var _progress: ProgressBar
## Icône (ressource ou unité) accolée à _progress — voir current_activity.
## _production_icon_frame (cadre doré, voir UiTheme.framed_portrait_stylebox
## — demandé) est ce qu'on affiche/masque et positionne ; _production_icon
## (le TextureRect à l'intérieur) ne reçoit que la texture à afficher. Les
## deux partagent la MÊME hauteur que _progress (demandé : "l'image... doit
## être aussi haute que la hauteur de la barre") — voir PRODUCTION_ROW_HEIGHT.
var _production_icon_frame: PanelContainer
var _production_icon: TextureRect
## Accumulateur PUREMENT visuel du cycle de production affiché par
## _progress/_production_icon (voir current_activity) — sans le moindre lien
## avec le calcul réel de production (ResourceManager._on_tick), qui reste
## seul maître des ressources effectivement créditées.
var _passive_cycle_time: float = 0.0

## Faux uniquement pour l'ancre du Trône affichée sur la Carte du monde (voir
## use_world_map_z_index/world_map_controller._place_player_empire) : cette
## instance-là est seule sur son terrain (pas de bâtiment voisin avec qui
## régler un ordre de recouvrement précis, contrairement à l'Empire) et doit
## au contraire participer normalement au y-sort de `entities`, comme
## VillageMarker/ResourceNode — sans quoi son z_index (voir _update_z_index,
## calé sur sa position Y absolue dans le monde, potentiellement énorme)
## l'affiche systématiquement AU-DESSUS des drapeaux de troupe (WorldTroop),
## qui n'ont qu'un z_index fixe de 10, même quand un drapeau la traverse à
## l'écran (signalé en jeu).
var _use_screen_depth_z: bool = true


func setup(p_data: BuildingData, p_level: int, p_cell: Vector2i, p_time_left: float = -1.0, p_mirrored: bool = false) -> void:
	data = p_data
	level = p_level
	cell = p_cell
	mirrored = p_mirrored
	_corners = IsoGrid.footprint_corners(effective_size())
	_height = IsoGrid.block_height(effective_size())
	_update_z_index()
	_build_visuals()
	if p_time_left < 0.0:
		time_left = data.build_seconds_for_level(level)
	else:
		time_left = p_time_left
	is_building = time_left > 0.0
	_refresh()
	_update_build_progress_visual()
	if not is_building:
		_register()


## Change l'orientation miroir d'un bâtiment déjà posé (voir touche R pendant
## un déplacement, empire_view._on_move_requested) : ne fait rien si elle
## n'a pas changé (seuls les bâtiments habillés d'une image en tirent un
## effet visuel, voir effective_size() — sans effet sur un bloc procédural),
## sinon reconstruit entièrement le visuel avec la nouvelle empreinte.
func set_mirrored(new_mirrored: bool) -> void:
	if new_mirrored == mirrored:
		return
	_clear_visuals()
	mirrored = new_mirrored
	_corners = IsoGrid.footprint_corners(effective_size())
	_height = IsoGrid.block_height(effective_size())
	_update_z_index()
	_build_visuals()
	_refresh()
	_update_build_progress_visual()
	queue_redraw()


func _clear_visuals() -> void:
	if _button != null:
		_button.queue_free()
		_button = null
	if _sprite_button != null:
		_sprite_button.queue_free()
		_sprite_button = null
	_sprite_material = null
	if _icon != null:
		_icon.queue_free()
		_icon = null
	if _servant_label != null:
		_servant_label.queue_free()
		_servant_label = null
	if _level_label != null:
		_level_label.queue_free()
		_level_label = null
	if _progress != null:
		_progress.queue_free()
		_progress = null
	if _production_icon_frame != null:
		_production_icon_frame.queue_free()
		_production_icon_frame = null
		_production_icon = null


## Taille d'empreinte réellement occupée sur la grille : identique à
## data.size, sauf en miroir sur un bâtiment habillé d'une image, où le
## losange (et donc les cellules réservées) est le vrai reflet de
## l'original — largeur et hauteur de grille échangées (voir
## IsoGrid.mirrored_size).
func effective_size() -> Vector2i:
	return IsoGrid.mirrored_size(data.size, mirrored and data.sprite_path != "")


## Corrige le mauvais ordre d'affichage devant/derrière entre bâtiments
## voisins (signalé en jeu, captures à l'appui) : buildings_container trie
## ses enfants par Y-sort (position.y), mais `position` d'un Building est
## ancré à la pointe HAUTE de son losange (voir IsoGrid.cell_to_world/
## footprint_corners), pas à sa pointe BASSE — la seule qui doit vraiment
## déterminer la profondeur à l'écran. Deux bâtiments d'empreintes
## différentes peuvent donc avoir leurs pointes hautes dans le bon ordre
## alors que leurs pointes basses (donc leur silhouette réelle) se
## chevauchent à l'envers. z_index prime toujours sur le Y-sort dans Godot
## (CanvasItem) : le fixer explicitement à partir de la pointe BASSE
## (position.y + _corners["bottom"].y) règle l'ordre une bonne fois pour
## toutes, le Y-sort du conteneur ne servant plus que de repli en cas
## d'égalité exacte. Rappelé à chaque frame (_process) plutôt qu'aux seuls
## points d'entrée connus (setup/set_mirrored) : la position elle-même
## change ailleurs (empire_view.gd, lors d'un déplacement) sans passer par
## une méthode dédiée sur Building.
func _update_z_index() -> void:
	if not _use_screen_depth_z:
		return
	z_index = int(round(position.y + _corners.get("bottom", Vector2.ZERO).y))


## Voir _use_screen_depth_z. À appeler AVANT setup() (setup() appelle déjà
## _update_z_index() une première fois) pour que z_index reste à sa valeur
## par défaut (0), au lieu d'être calé une seule fois sur la position Y
## avant que ce correctif ne s'applique.
func use_world_map_z_index() -> void:
	_use_screen_depth_z = false


func _build_visuals() -> void:
	var top: Vector2 = _corners["top"]
	var right: Vector2 = _corners["right"]
	var left: Vector2 = _corners["left"]
	var bottom: Vector2 = _corners["bottom"]
	var min_x: float = minf(minf(top.x, right.x), minf(left.x, bottom.x))
	var max_x: float = maxf(maxf(top.x, right.x), maxf(left.x, bottom.x))
	var min_y: float = top.y - _height
	var max_y: float = bottom.y

	if data.sprite_path != "":
		var sprite_height: float = _build_sprite_visual(min_x, max_x, bottom)
		if sprite_height > 0.0:
			min_y = bottom.y - sprite_height
	else:
		_build_block_button(min_x, min_y, max_x, max_y)
		var roof_center: Vector2 = (top + right + bottom + left) / 4.0 - Vector2(0, _height)
		_icon = Label.new()
		_icon.text = data.icon_text
		_icon.size = Vector2(48, 20)
		_icon.position = roof_center - Vector2(24, 10)
		_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_icon.add_theme_font_size_override("font_size", 15)
		_icon.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
		_icon.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
		_icon.add_theme_constant_override("shadow_offset_x", 1)
		_icon.add_theme_constant_override("shadow_offset_y", 1)
		add_child(_icon)

	# Étiquettes flottant AU-DESSUS du visuel (bloc ou image, quelle que soit
	# sa hauteur) et centrées sur sa largeur réelle — min_y suit déjà le haut
	# du visuel (roof pour un bloc, haut de l'image pour un sprite, voir plus
	# haut), et center_x le centre horizontal de son emprise plutôt que le
	# coin "bottom" (qui ne coïncide avec le centre que pour une empreinte
	# carrée).
	var center_x: float = (min_x + max_x) / 2.0
	_servant_label = Label.new()
	_servant_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_servant_label.size = Vector2(140, 14)
	_servant_label.position = Vector2(center_x - 70, min_y - 36)
	_servant_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_servant_label.add_theme_font_size_override("font_size", 9)
	_servant_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	add_child(_servant_label)

	_level_label = Label.new()
	_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_label.size = Vector2(140, 14)
	_level_label.position = Vector2(center_x - 70, min_y - 22)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.add_theme_font_size_override("font_size", 9)
	add_child(_level_label)

	# Créée pour TOUS les bâtiments désormais (avant : seulement ceux sans
	# sprite_path — un bâtiment habillé d'une image montrait sa construction
	# via _sprite_material à la place, voir _update_build_progress_visual,
	# INCHANGÉ) : cette barre sert maintenant aussi à l'entraînement/la
	# production une fois construit (voir current_activity/
	# _refresh_activity_visual), qui concerne tout autant les bâtiments
	# habillés d'une image (Puits de Sang, Scierie...) que les blocs
	# procéduraux.
	# Icône à GAUCHE de la barre, nettement séparée d'elle (pas superposée —
	# signalé : "l'image... est minuscule, je préfère avoir image + barre
	# séparé"), cadrée d'un liseré doré (signalé, même stylebox que les
	# portraits d'unité — voir UiTheme.framed_portrait_stylebox) et AUSSI
	# HAUTE que la barre (signalé) : les deux partagent PRODUCTION_ROW_HEIGHT,
	# la barre est décalée à droite et raccourcie d'autant pour laisser sa
	# place au cadre, toutes deux alignées sur la même rangée.
	var row_y: float = min_y - 4.0
	_production_icon_frame = PanelContainer.new()
	_production_icon_frame.add_theme_stylebox_override("panel", UiTheme.framed_portrait_stylebox(UiTheme.COL_GOLD))
	_production_icon_frame.custom_minimum_size = Vector2(PRODUCTION_ROW_HEIGHT, PRODUCTION_ROW_HEIGHT)
	_production_icon_frame.size = Vector2(PRODUCTION_ROW_HEIGHT, PRODUCTION_ROW_HEIGHT)
	_production_icon_frame.position = Vector2(min_x + 4, row_y)
	_production_icon_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_production_icon_frame.visible = false
	add_child(_production_icon_frame)
	_production_icon = TextureRect.new()
	_production_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_production_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_production_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_production_icon_frame.add_child(_production_icon)
	_progress = ProgressBar.new()
	# Le thème par défaut de Godot impose ~27px de hauteur MINIMALE à un
	# ProgressBar (marges internes de ses styleboxes "background"/"fill")
	# quel que soit le .size demandé ci-dessous — Control clampe toujours sa
	# taille réelle à ce minimum. Bug corrigé (signalé — icône minuscule et
	# désalignée d'une barre bien plus haute qu'annoncé) : sans ces
	# styleboxes compactes dédiées, la barre retombait systématiquement à
	# ~27px au lieu des PRODUCTION_ROW_HEIGHT (16px) demandés, désaccordée
	# avec le cadre de l'icône à côté.
	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0.12, 0.06, 0.07, 0.9)
	bg_style.border_color = UiTheme.COL_BORDER
	bg_style.set_border_width_all(1)
	bg_style.set_corner_radius_all(3)
	bg_style.content_margin_left = 1.0
	bg_style.content_margin_right = 1.0
	bg_style.content_margin_top = 1.0
	bg_style.content_margin_bottom = 1.0
	_progress.add_theme_stylebox_override("background", bg_style)
	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = UiTheme.COL_GOLD
	fill_style.set_corner_radius_all(2)
	fill_style.content_margin_left = 1.0
	fill_style.content_margin_right = 1.0
	fill_style.content_margin_top = 1.0
	fill_style.content_margin_bottom = 1.0
	_progress.add_theme_stylebox_override("fill", fill_style)
	_progress.custom_minimum_size = Vector2(0, PRODUCTION_ROW_HEIGHT)
	_progress.position = Vector2(min_x + 4 + PRODUCTION_ROW_HEIGHT + PRODUCTION_ROW_GAP, row_y)
	_progress.show_percentage = false
	_progress.visible = is_building
	# add_child() AVANT de fixer .size (voir plus bas) : bug corrigé (signalé
	# — barre bien plus haute que prévu, désaccordée avec le cadre de
	# l'icône). Avant d'entrer dans l'arbre, ce nœud n'a encore AUCUNE chaîne
	# de thème (aucun ancêtre pour la résoudre) — get_combined_minimum_size()
	# retombe alors sur un minimum par défaut du moteur (~27px de haut) qui
	# IGNORE les styleboxes "background"/"fill" tout juste redéfinies
	# ci-dessus, et .size = ... clampait aussitôt dessus. Une fois entré dans
	# l'arbre (add_child), le nœud hérite du thème racine (voir UiTheme.
	# theme/get_tree().root.theme) et reconnaît enfin ces styleboxes : leur
	# minimum réel (16px, voir PRODUCTION_ROW_HEIGHT) n'est alors correctement
	# pris en compte que si .size est fixé APRÈS, jamais avant.
	add_child(_progress)
	_progress.size = Vector2(max_x - min_x - 8 - PRODUCTION_ROW_HEIGHT - PRODUCTION_ROW_GAP, PRODUCTION_ROW_HEIGHT)


func _build_block_button(min_x: float, min_y: float, max_x: float, max_y: float) -> void:
	_button = Button.new()
	_button.position = Vector2(min_x, min_y)
	_button.size = Vector2(max_x - min_x, max_y - min_y)
	_button.flat = true
	_button.focus_mode = Control.FOCUS_NONE
	var empty_sb := StyleBoxEmpty.new()
	_button.add_theme_stylebox_override("normal", empty_sb)
	_button.add_theme_stylebox_override("hover", empty_sb)
	_button.add_theme_stylebox_override("pressed", empty_sb)
	_button.add_theme_stylebox_override("focus", empty_sb)
	add_child(_button)
	_button.pressed.connect(func() -> void: clicked.emit(self))
	_button.mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
	_button.mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())


## Bâtiment habillé d'une image (ex. le Trône) plutôt que du bloc iso
## procédural : la largeur suit l'emprise du bâtiment, l'image est ancrée
## par son bas sur le point bas de l'emprise et s'étend vers le haut selon
## son ratio d'origine. Le masque de clic suit le canal alpha de l'image :
## les zones transparentes laissent passer le clic vers ce qui est derrière.
func _build_sprite_visual(min_x: float, max_x: float, bottom: Vector2) -> float:
	# Voir BuildingData.level_sprite_paths (le Trône notamment) : replie sur
	# sprite_path si ce niveau n'a pas d'image dédiée.
	var tex: Texture2D = load(data.sprite_path_for_level(level))
	if tex == null:
		return 0.0
	var width: float = max_x - min_x
	var height: float = width * (float(tex.get_height()) / float(tex.get_width()))

	_sprite_button = TextureButton.new()
	_sprite_button.texture_normal = tex
	_sprite_button.ignore_texture_size = true
	_sprite_button.stretch_mode = TextureButton.STRETCH_SCALE
	_sprite_button.flip_h = mirrored
	_sprite_button.position = Vector2(min_x, bottom.y - height)
	_sprite_button.size = Vector2(width, height)
	_sprite_button.focus_mode = Control.FOCUS_NONE
	var img: Image = tex.get_image()
	if img != null:
		var mask := BitMap.new()
		mask.create_from_image_alpha(img)
		_sprite_button.texture_click_mask = mask
	_sprite_material = ShaderMaterial.new()
	_sprite_material.shader = PROGRESS_SHADER
	_sprite_material.set_shader_parameter("progress", 1.0)
	_sprite_button.material = _sprite_material
	add_child(_sprite_button)
	_sprite_button.pressed.connect(func() -> void: clicked.emit(self))
	_sprite_button.mouse_entered.connect(func() -> void: _hovered = true; queue_redraw())
	_sprite_button.mouse_exited.connect(func() -> void: _hovered = false; queue_redraw())
	return height


func _draw() -> void:
	if _corners.is_empty():
		return
	if data.sprite_path != "":
		if _hovered:
			var top: Vector2 = _corners["top"]
			var right: Vector2 = _corners["right"]
			var left: Vector2 = _corners["left"]
			var bottom: Vector2 = _corners["bottom"]
			draw_polyline(PackedVector2Array([top, right, bottom, left, top]), UiTheme.COL_HOVER_OUTLINE, 3.0)
		return
	var top: Vector2 = _corners["top"]
	var right: Vector2 = _corners["right"]
	var left: Vector2 = _corners["left"]
	var bottom: Vector2 = _corners["bottom"]
	var up := Vector2(0, -_height)

	var roof_color: Color = data.color
	var left_face: Color = data.color.darkened(0.28)
	var right_face: Color = data.color.darkened(0.45)

	draw_colored_polygon(PackedVector2Array([left, bottom, bottom + up, left + up]), left_face)
	draw_colored_polygon(PackedVector2Array([right, bottom, bottom + up, right + up]), right_face)
	draw_colored_polygon(PackedVector2Array([top + up, right + up, bottom + up, left + up]), roof_color)
	draw_polyline(PackedVector2Array([top + up, right + up, bottom + up, left + up, top + up]), Color(0, 0, 0, 0.5), 1.5)
	if _hovered:
		draw_polyline(PackedVector2Array([top + up, right + up, bottom + up, left + up, top + up]), UiTheme.COL_HOVER_OUTLINE, 3.0)


func _process(delta: float) -> void:
	var training_delta := delta
	if is_building and level <= 1:
		training_delta = maxf(0.0, delta - time_left / (1.0 + SERVANT_BONUS_PER_UNIT * assigned_units.size()))
	_update_z_index()
	if is_building:
		var speed_mult: float = 1.0 + SERVANT_BONUS_PER_UNIT * float(assigned_units.size())
		time_left = max(time_left - delta * speed_mult, 0.0)
		if _progress != null:
			var total: float = max(data.build_seconds_for_level(level), 0.01)
			_progress.value = clampf((1.0 - time_left / total) * 100.0, 0.0, 100.0)
		_update_build_progress_visual()
		if time_left <= 0.0:
			is_building = false
			_release_construction_staff()
			Sfx.play("upgrade_done" if level > 1 else "build_complete")
			Fx.celebrate(self, Vector2(0, -50), level > 1 or data.is_town_hall)
			Fx.squash(self, 0.12, 0.7)
			if _progress != null:
				_progress.visible = false
			_update_build_progress_visual()
			_refresh()
			_register()
	_tick_train_queue(training_delta)
	if not is_building:
		_refresh_activity_visual(delta)


## Calcule ce qui est actuellement "en cours" sur ce bâtiment déjà construit
## (icône + progression 0..1), utilisé À LA FOIS par la barre au-dessus du
## bâtiment (voir _refresh_activity_visual) et son équivalent dans le
## panneau bâtiment (voir Hud._refresh_building_panel) — un seul endroit
## pour la priorité entraînement > production (manuelle en cours ou passive
## continue). Dictionnaire vide = rien en cours (bar à masquer).
## `cycle_time` (voir _passive_cycle_time) pilote le cycle affiché pour la
## production — PUREMENT visuel, sans lien avec ResourceManager._on_tick.
func current_activity(cycle_time: float) -> Dictionary:
	if is_building:
		return {}
	if not train_queue.is_empty():
		var head: Dictionary = train_queue[0]
		var total: float = maxf(float(head.get("total", 1.0)), 0.01)
		var time_left: float = float(head.get("time_left", 0.0))
		var progress: float = clampf(1.0 - time_left / total, 0.0, 1.0)
		if String(head.get("kind", "")) == "resource":
			return {
				"texture": Hud.resource_texture(String(head.get("unit_id", ""))),
				"progress": progress,
				"label": Hud.resource_display_name(String(head.get("unit_id", ""))),
			}
		var unit_data: UnitData = GameData.get_unit(String(head.get("unit_id", "")))
		return {
			"texture": Hud.unit_texture(unit_data),
			"progress": progress,
			"label": Loc.t(unit_data.display_name) if unit_data != null else "",
		}
	var producing: bool = data.produces_resource != "" and (not data.manual_production or production_batch_remaining > 0.0)
	if not producing:
		return {}
	var per_min: float = production_per_min()
	if per_min <= 0.0:
		# Voir BuildingData.requires_staff_to_produce (Carrière Bénie/Verger
		# Nocturne) : production_per_min() vaut légitimement 0 tant qu'aucun
		# serviteur n'est assigné — sans ce cas à part, la ligne d'activité
		# disparaîtrait entièrement (comme pour tout bâtiment qui n'a "rien à
		# produire") et le message d'explication (voir Hud._refresh_building_
		# panel/production_stall_reason == "no_staff") ne s'afficherait jamais.
		if data.requires_staff_to_produce and assigned_units.is_empty():
			return {
				"texture": Hud.resource_texture(data.produces_resource),
				"progress": 0.0,
				"label": Hud.resource_display_name(data.produces_resource),
			}
		return {}
	var cycle_duration: float = 60.0 / per_min
	return {
		"texture": Hud.resource_texture(data.produces_resource),
		"progress": fposmod(cycle_time, cycle_duration) / cycle_duration,
		"label": Hud.resource_display_name(data.produces_resource),
	}


## Fait vivre _progress/_production_icon une fois la construction achevée
## (voir _process) — demandé ("une barre de production... au-dessus de
## l'image du bâtiment"), pour l'entraînement ET la production (manuelle ou
## passive, Puits de Sang/Charnier Ancestral compris).
func _refresh_activity_visual(delta: float) -> void:
	if _progress == null:
		return
	var activity: Dictionary = current_activity(_passive_cycle_time)
	if activity.is_empty():
		_progress.visible = false
		_production_icon_frame.visible = false
		_passive_cycle_time = 0.0
		return
	# Bug corrigé (signalé : "les barres... continuent leur animation, alors
	# qu'ils devraient s'arrêter") : le cycle avançait même quand
	# production_stall_reason() signale un blocage (intrant manquant ou
	# plafond de stockage atteint, voir ResourceManager._on_tick, qui NE
	# crédite alors RIEN) — la barre semblait progresser alors que rien ne se
	# produisait réellement. Gelée (ni avance ni recul) tant que le blocage
	# persiste, plutôt que remise à zéro : dès qu'il se lève, elle reprend
	# exactement là où elle en était.
	if production_stall_reason() == "":
		_passive_cycle_time += delta
	_progress.value = clampf(float(activity["progress"]) * 100.0, 0.0, 100.0)
	_progress.visible = true
	_production_icon.texture = activity["texture"]
	_production_icon_frame.visible = activity["texture"] != null


## Fait avancer la tête de CETTE file (voir train_queue) — remplace l'ancien
## ArmyManager._process, qui ne faisait avancer qu'une seule tête de file
## globale quel que soit le bâtiment d'origine. Chaque bâtiment avec une
## exhumation en cours avance désormais en parallèle des autres, chacun à
## son propre rythme (ses propres serviteurs assignés, voir
## staff_multiplier).
func _tick_train_queue(delta: float) -> void:
	if train_queue.is_empty() or (is_building and level <= 1):
		return
	var completed := BuildingSimulation.advance_queue(train_queue, delta * staff_multiplier())
	BuildingSimulation.grant_completed(completed)
	for head in completed:
		if String(head.get("kind", "")) != "resource":
			Sfx.play("unit_trained")
			Fx.sparkles(self, Vector2(0, -50), 14)
	ArmyManager.training_changed.emit()


## Le logement n'est plus un mur dur : dépasser la capacité reste possible
## mais fait chuter l'Humeur (voir ArmyManager._target_mood). Seules la file
## (propre à CE bâtiment, voir train_queue) et les ressources limitent
## encore l'entraînement.
## Bug corrigé (signalé, capture à l'appui : une exhumation progressait déjà,
## décompte visible compris, alors que le bâtiment lui-même affichait encore
## "Construction en cours...") : `is_building and level <= 1` (voir
## _output_level, même distinction ailleurs dans ce fichier) ne bloque que le
## tout PREMIER chantier d'un bâtiment neuf, jamais une amélioration d'un
## bâtiment déjà achevé au moins une fois (`level > 1` pendant is_building) —
## celle-ci doit au contraire continuer à produire/entraîner à l'ancien
## niveau pendant le chantier (voir _output_level, demande explicite
## distincte : "le max de stockage ne doit pas diminuer durant
## l'amélioration").
func can_queue_train(unit_data: UnitData) -> bool:
	if unit_data == null:
		return false
	if is_building and level <= 1:
		return false
	if train_queue.size() >= ArmyManager.MAX_QUEUE:
		return false
	return ResourceManager.can_afford(train_cost(unit_data))


## La remise du Nv.2 porte sur ce bâtiment précis, y compris pendant une
## amélioration : _output_level garde le Nv.1 actif jusqu'à la fin du chantier.
func train_cost(unit_data: UnitData) -> Dictionary:
	var cost: Dictionary = ArmyManager.train_cost(unit_data)
	if data != null and data.trains_units and data.id != "thrall_arena" and _output_level() >= 2:
		for resource_id in cost:
			cost[resource_id] = int(ceil(float(cost[resource_id]) / 2.0))
	return cost


func queue_train(unit_data: UnitData) -> bool:
	SessionLog.record("queue_train", {"building": data.id, "cell": str(cell), "unit": unit_data.id if unit_data != null else ""})
	if not can_queue_train(unit_data):
		return false
	var paid_cost: Dictionary = train_cost(unit_data)
	ResourceManager.spend(paid_cost)
	train_queue.append({"unit_id": unit_data.id, "time_left": unit_data.train_seconds, "total": unit_data.train_seconds, "paid_cost": paid_cost})
	# Voir ArmyManager.units_queued_count/register_queued_training : détecte
	# le LANCEMENT d'une exhumation (demandé — pas besoin d'attendre sa fin,
	# voir empire_view._check_first_thralls_quest) ; AVANT training_changed.emit()
	# ci-dessous, lu par ce même check pendant cette émission synchrone.
	ArmyManager.register_queued_training()
	ArmyManager.training_changed.emit()
	return true


## Annule une entrée en file (bouton "-" du panneau de bâtiment, voir
## Hud._build_queue_slot_row) et rembourse intégralement ce qui a été prélevé
## pour la lancer — les suivantes remontent d'un rang, aucun "trou" laissé
## dans la file.
## "refund_resources" (Dictionary, voir brew_blood) : cas général, plusieurs
## ressources à la fois (ex. Sang + Os pour un rituel à l'Autel), plus un
## "refund_unit" optionnel (Thrall sacrifié pour le Sang de Démon).
## "refund_unit"/"refund_resource" (singulier, voir evolve_servant/
## ascend_servant) : une évolution en cours ne rembourse PAS le coût
## (toujours nul) de l'unité mise en file, mais le Thrall/Thrall Ascendant et
## le Sang spécial réellement consommés au lancement.
## Ni l'un ni l'autre (une exhumation normale, voir queue_train) : rembourse
## via ArmyManager.train_cost(unit_data), PAS juste blood/bone_dust — bug
## corrigé au passage, une exhumation consommant un intrant rare (Mithril/
## Obsidienne/Adamantine, ou désormais un Sang spécial) ne le récupérait
## jamais en annulant.
func cancel_queued(index: int) -> bool:
	if index < 0 or index >= train_queue.size():
		return false
	var q: Dictionary = train_queue[index]
	if q.has("refund_resources"):
		for res_id in (q["refund_resources"] as Dictionary):
			ResourceManager.grant(String(res_id), float(q["refund_resources"][res_id]))
		if q.has("refund_unit"):
			ArmyManager.grant_unit(String(q["refund_unit"]), 1)
	elif q.has("refund_unit"):
		ArmyManager.grant_unit(String(q["refund_unit"]), 1)
		ResourceManager.grant(String(q.get("refund_resource", "")), float(q.get("refund_amount", 0.0)))
	else:
		var unit_data: UnitData = GameData.get_unit(String(q.get("unit_id", "")))
		if unit_data != null:
			var paid_cost: Dictionary = q.get("paid_cost", ArmyManager.train_cost(unit_data))
			for res_id in paid_cost:
				ResourceManager.grant(String(res_id), float(paid_cost[res_id]))
	train_queue.remove_at(index)
	ArmyManager.training_changed.emit()
	return true


## Sur un bâtiment habillé d'une image, fait remonter la partie colorée
## (déjà "construite") depuis le bas de l'image au fil de la construction ;
## le reste reste grisé. À la fin du chantier, l'image est entièrement
## colorée.
func _update_build_progress_visual() -> void:
	if _sprite_material == null:
		return
	if not is_building:
		_sprite_material.set_shader_parameter("progress", 1.0)
		return
	var total: float = max(data.build_seconds_for_level(level), 0.01)
	_sprite_material.set_shader_parameter("progress", clampf(1.0 - time_left / total, 0.0, 1.0))


func _refresh() -> void:
	_level_label.text = "Nv.%d" % level
	if _progress != null:
		_progress.visible = is_building
	if data.max_servants > 0:
		var evolved: int = _elite_assigned_count()
		_servant_label.text = "%d/%d (+%d)" % [assigned_units.size(), data.max_servants, evolved] if evolved > 0 else "%d/%d" % [assigned_units.size(), data.max_servants]
	else:
		_servant_label.text = ""
	queue_redraw()


## Serviteurs déjà évolués actuellement ASSIGNÉS ici (voir evolve_servant/
## ascend_servant : Thrall Ascendant et Seigneur Thrall sont désormais de
## vraies unités comme une autre, ni obtenues NI comptées via un champ à
## part — ce sont simplement celles, parmi assigned_units, dont l'id
## correspond au résultat d'un des deux paliers de CE bâtiment) — utilisé
## par staff_multiplier pour le bonus de tech (voir TechManager.
## evolution_bonus_multiplier) qu'apporte du personnel déjà évolué.
func _elite_assigned_count() -> int:
	var count := 0
	for u in assigned_units:
		if u == ASCENDANT_UNIT_ID or (data.evolution_tier2_unit != "" and u == data.evolution_tier2_unit):
			count += 1
	return count


func staff_multiplier() -> float:
	var mult: float = 1.0 + SERVANT_BONUS_PER_UNIT * float(assigned_units.size())
	if data.evolution_affinity != "":
		mult += TechManager.evolution_bonus_multiplier(data.evolution_affinity) * float(_elite_assigned_count())
	return mult


## Premier palier (voir ASCENDANT_UNIT_ID) : un Thrall LIBRE de l'armée
## (jamais un serviteur assigné ici ou ailleurs, demandé) suffit, avec le
## Sang spécial correspondant à l'affinité de CE bâtiment. Partage la file
## d'entraînement (voir train_queue/ArmyManager.MAX_QUEUE, demandé : un délai
## "comme la production d'unités") — un emplacement de file libre est donc
## requis, comme pour n'importe quelle exhumation.
func can_evolve_servant(affinity: String) -> bool:
	if data == null or data.id != "thrall_arena":
		return false
	if affinity != data.evolution_affinity or not EVOLUTION_BLOOD.has(affinity):
		return false
	# Voir can_queue_train pour le même correctif (même distinction premier
	# chantier / amélioration ultérieure).
	if is_building and level <= 1:
		return false
	if train_queue.size() >= ArmyManager.MAX_QUEUE:
		return false
	if int(ArmyManager.army.get("thrall", 0)) <= 0:
		return false
	return ResourceManager.can_afford({String(EVOLUTION_BLOOD[affinity]): 1})


## Consomme immédiatement 1 Thrall libre + 1 Sang spécial (comme queue_train
## prélève son coût au lancement, pas à l'arrivée) et place un Thrall
## Ascendant en file — octroyé par _tick_train_queue à l'identique d'une
## exhumation normale, après unit_data.train_seconds (voir
## data/units/thrall_ascendant.tres). "refund_unit"/"refund_resource" (voir
## cancel_queued) : le Thrall Ascendant ne coûte lui-même rien à entraîner
## (cost_blood/cost_bone_dust = 0), cancel_queued doit donc rembourser CE qui
## a été réellement dépensé ici, pas le coût (nul) de l'unité en file.
func evolve_servant(affinity: String) -> bool:
	SessionLog.record("evolve_servant", {"building": data.id, "cell": str(cell), "affinity": affinity})
	if not can_evolve_servant(affinity):
		return false
	if not ArmyManager.spend_unit("thrall", 1):
		return false
	var blood_id: String = String(EVOLUTION_BLOOD[affinity])
	ResourceManager.spend({blood_id: 1})
	var ascendant_data: UnitData = GameData.get_unit(ASCENDANT_UNIT_ID)
	var seconds: float = ascendant_data.train_seconds if ascendant_data != null else 10.0
	train_queue.append({
		"unit_id": ASCENDANT_UNIT_ID,
		"time_left": seconds,
		"total": seconds,
		"refund_unit": "thrall",
		"refund_resource": blood_id,
		"refund_amount": 1.0,
	})
	ArmyManager.training_changed.emit()
	return true


## Second palier (voir BuildingData.evolution_tier2_unit/evolution_tier2_
## min_level, demandé : "Au niveau 2 de... convertir un Thrall Ascendant en
## Seigneur Thrall") : le bâtiment doit déclarer un tel palier et avoir
## atteint le niveau requis, mais la matière première reste un Thrall
## Ascendant LIBRE de l'armée — même principe que can_evolve_servant, y
## compris le partage de la file d'entraînement.
func can_ascend_servant() -> bool:
	if data == null or data.id != "thrall_arena":
		return false
	if data.evolution_tier2_unit == "":
		return false
	if level < data.evolution_tier2_min_level:
		return false
	# Voir can_queue_train pour le même correctif.
	if is_building and level <= 1:
		return false
	if train_queue.size() >= ArmyManager.MAX_QUEUE:
		return false
	if int(ArmyManager.army.get(ASCENDANT_UNIT_ID, 0)) <= 0:
		return false
	var cost_resource: String = String(EVOLUTION_BLOOD.get(data.evolution_affinity, ""))
	if cost_resource == "":
		return false
	return ResourceManager.can_afford({cost_resource: ASCEND_BLOOD_COST})


## Même principe que evolve_servant : prélève tout de suite 1 Thrall Ascendant
## libre + ASCEND_BLOOD_COST Sang spécial, puis place le second palier
## (Seigneur Thrall) en file pour unit_data.train_seconds.
func ascend_servant() -> bool:
	SessionLog.record("ascend_servant", {"building": data.id, "cell": str(cell)})
	if not can_ascend_servant():
		return false
	if not ArmyManager.spend_unit(ASCENDANT_UNIT_ID, 1):
		return false
	var blood_id: String = String(EVOLUTION_BLOOD[data.evolution_affinity])
	ResourceManager.spend({blood_id: ASCEND_BLOOD_COST})
	var lord_data: UnitData = GameData.get_unit(data.evolution_tier2_unit)
	var seconds: float = lord_data.train_seconds if lord_data != null else 10.0
	train_queue.append({
		"unit_id": data.evolution_tier2_unit,
		"time_left": seconds,
		"total": seconds,
		"refund_unit": ASCENDANT_UNIT_ID,
		"refund_resource": blood_id,
		"refund_amount": float(ASCEND_BLOOD_COST),
	})
	ArmyManager.training_changed.emit()
	return true


## Rituel de l'Autel du Sang (voir BuildingData.brewable_bloods/
## BLOOD_RECIPES) : `blood_id` doit faire partie des Sangs que CE bâtiment
## sait préparer, une recette doit exister pour lui, aucun autre rituel ne
## doit déjà être en cours (demandé : "une limitation à un rituel à la fois"
## — sa propre file, PAS partagée avec ArmyManager.MAX_QUEUE comme l'entraî-
## nement/l'évolution : la progression s'affiche uniquement via la barre
## d'activité générique en haut du panneau, voir Hud._refresh_building_panel/
## current_activity, plus de file de 4 cases en bas), le sacrifice éventuel
## (Sang de Démon) doit être possible et le coût en ressources abordable.
func can_brew_blood(blood_id: String) -> bool:
	if not data.brewable_bloods.has(blood_id):
		return false
	if not BLOOD_RECIPES.has(blood_id):
		return false
	# Voir can_queue_train pour le même correctif.
	if is_building and level <= 1:
		return false
	if not train_queue.is_empty():
		return false
	var recipe: Dictionary = BLOOD_RECIPES[blood_id]
	var sac_unit: String = String(recipe.get("sacrifice_unit", ""))
	if sac_unit != "" and int(ArmyManager.army.get(sac_unit, 0)) <= 0:
		return false
	return ResourceManager.can_afford(recipe.get("cost", {}))


## Prélève tout de suite le coût de la recette (ressources + le Thrall
## sacrifié éventuel) et place 1 unité de `blood_id` en file, pour la durée
## de la recette — remboursable intégralement en cas d'annulation (voir
## cancel_queued/"refund_resources"), comme n'importe quelle autre entrée.
func brew_blood(blood_id: String) -> bool:
	SessionLog.record("brew_blood", {"building": data.id, "cell": str(cell), "blood": blood_id})
	if not can_brew_blood(blood_id):
		return false
	var recipe: Dictionary = BLOOD_RECIPES[blood_id]
	var cost: Dictionary = recipe.get("cost", {})
	ResourceManager.spend(cost)
	var sac_unit: String = String(recipe.get("sacrifice_unit", ""))
	if sac_unit != "":
		ArmyManager.spend_unit(sac_unit, 1)
	var seconds: float = float(recipe.get("seconds", 30.0))
	var entry: Dictionary = {
		"unit_id": blood_id,
		"kind": "resource",
		"time_left": seconds,
		"total": seconds,
		"refund_resources": cost,
	}
	if sac_unit != "":
		entry["refund_unit"] = sac_unit
	train_queue.append(entry)
	ArmyManager.training_changed.emit()
	return true


## Restaure la file d'entraînement depuis une sauvegarde (voir SaveManager.
## save_game/EmpireTicker._tick_building_entry, qui la fait progresser
## pendant que ce Building n'existe pas) — sans repayer son coût, déjà
## prélevé au moment de queue_train d'origine.
func load_train_queue(entries: Array) -> void:
	train_queue.clear()
	for raw_entry in entries:
		# Copie profonde brute plutôt qu'une liste blanche de clés (comme
		# avant) : évolution/rituel de Sang (voir evolve_servant/ascend_
		# servant/brew_blood) ajoutent chacun leurs propres clés de
		# remboursement ("refund_unit"/"refund_resource"/"refund_amount", ou
		# "refund_resources" — un Dictionary imbriqué, voir cancel_queued) —
		# les lister une par une ici obligerait à revenir modifier CETTE
		# fonction à chaque nouveau type d'entrée de file. Tous les
		# consommateurs (cancel_queued, _tick_train_queue, current_activity)
		# relisent déjà chaque champ via String()/float()/int(), donc aucune
		# coercition de type n'est nécessaire ici.
		train_queue.append((raw_entry as Dictionary).duplicate(true))


## +50% la nuit (voir TimeManager.night_multiplier, demandé) — la production
## de tout l'Empire, quelle que soit la formule utilisée ci-dessous.
func production_per_min() -> float:
	if data.requires_staff_to_produce and assigned_units.is_empty():
		return 0.0
	if data.flat_yield_per_servant > 0.0:
		# Linéaire, zéro sans serviteur (voir BuildingData.flat_yield_per_servant)
		# — pas de base de niveau ni de bonus multiplicatif ici, contrairement
		# à la formule générique ci-dessous.
		return float(assigned_units.size()) * data.flat_yield_per_servant * TechManager.production_multiplier() * ArmyManager.mood_multiplier() * TimeManager.night_multiplier()
	return data.production_for_level(level) * staff_multiplier() * TechManager.production_multiplier() * ArmyManager.mood_multiplier() * TimeManager.night_multiplier()


## Puissance de tir de ce bâtiment de défense : sa base (voir
## BuildingData.level_damage) PLUS la contribution de chaque unité postée en
## garnison (voir assigned_units) — demandé ("la puissance d'unité rendra le
## bâtiment plus puissant") : un défenseur posté ajoute littéralement SES
## PROPRES dégâts (damage/attack_interval, comme au combat) à la base du
## bâtiment, pas un simple bonus en pourcentage par tête façon
## staff_multiplier. 0 pour un bâtiment sans garnison (Mur d'Os) ou qui n'est
## pas is_defense. TechManager.defense_damage_multiplier() s'applique à
## l'ensemble (base + garnison), defense_garrison_multiplier() en plus sur la
## seule contribution des défenseurs.
func defense_damage() -> float:
	if not data.is_defense or is_building:
		return 0.0
	var base: float = data.damage_for_level(level)
	var garrison: float = 0.0
	for unit_id in assigned_units:
		var u: UnitData = GameData.get_unit(unit_id)
		if u != null and u.attack_interval > 0.0:
			garrison += float(u.damage) / u.attack_interval
	return (base + garrison * TechManager.defense_garrison_multiplier()) * TechManager.defense_damage_multiplier()


## Solidité de ce bâtiment de défense : sa base (voir BuildingData.
## level_hp) PLUS les PV de chaque unité postée en garnison — même principe
## que defense_damage ci-dessus. Contrairement à defense_damage, reste
## valable même EN CONSTRUCTION (une palissade en cours de montage a déjà
## une certaine solidité) et même sans garnison (Mur d'Os, jamais garni).
func defense_hp() -> float:
	if not data.is_defense:
		return 0.0
	var base: float = float(data.hp_for_level(level))
	var garrison: float = 0.0
	for unit_id in assigned_units:
		var u: UnitData = GameData.get_unit(unit_id)
		if u != null:
			garrison += float(u.hp)
	return (base + garrison * TechManager.defense_garrison_multiplier()) * TechManager.defense_hp_multiplier()


## Vrai si la recette secondaire (voir BuildingData.secondary_produces_resource)
## est débloquée au niveau ACTUEL de ce bâtiment — voir Hud._build_craft_row,
## qui n'affiche le contrôle de fabrication que si ceci est vrai.
func can_craft_secondary() -> bool:
	return data.secondary_produces_resource != "" and level >= data.secondary_unlock_level


## Quantité maximale de secondary_produces_resource fabricable EN UN COUP
## dans l'état actuel des stocks (voir can_craft_secondary) — le plus petit
## des deux plafonds : ce que le stock d'intrant permet, et la place
## restante avant le plafond de stockage de la ressource produite. Utilisée
## par Hud pour borner le sélecteur de quantité (le joueur ne peut jamais
## demander plus que ce qui est réellement réalisable).
func max_craftable_secondary() -> int:
	if not can_craft_secondary():
		return 0
	var by_input: int = int(floor(ResourceManager.get_amount(data.secondary_consumes_resource) / data.secondary_consumes_ratio))
	var room_left: float = float(ResourceManager.get_cap(data.secondary_produces_resource)) - ResourceManager.get_amount(data.secondary_produces_resource)
	var by_output_cap: int = int(floor(maxf(0.0, room_left)))
	return maxi(0, mini(by_input, by_output_cap))


## Fabrique jusqu'à `amount` unités de secondary_produces_resource d'un coup
## (demandé : "le joueur peut sélectionner la quantité à produire dans la
## limite du possible" — voir max_craftable_secondary pour le calcul de
## cette limite) et renvoie la quantité RÉELLEMENT fabriquée (peut être
## inférieure à `amount` si les stocks ont changé entre l'affichage du
## sélecteur et le clic).
func craft_secondary(amount: int) -> int:
	var actual: int = mini(amount, max_craftable_secondary())
	if actual <= 0:
		return 0
	ResourceManager.spend({data.secondary_consumes_resource: float(actual) * data.secondary_consumes_ratio})
	ResourceManager.grant(data.secondary_produces_resource, float(actual))
	return actual


## Quantité maximale de data.produces_resource qu'un lot de production
## manuelle peut viser dans l'état actuel des stocks (voir
## data.manual_production) — bornée par la place restante sous le plafond de
## stockage et par les intrants disponibles. Le lot déjà en cours réserve
## aussi sa part d'intrants : le bouton Max ne promet ainsi jamais plus que
## ce qui est transformable avec le stock actuel. Les intrants continuent
## d'être débités au fil de la production, comme auparavant.
func max_manual_batch() -> int:
	if not data.manual_production or is_building:
		return 0
	var room_left: float = float(ResourceManager.get_cap(data.produces_resource)) - ResourceManager.get_amount(data.produces_resource) - production_batch_remaining
	var maximum: int = maxi(0, int(floor(room_left)))
	for input_id in data.consumes_resources:
		var ratio: float = float(data.consumes_resources[input_id])
		if ratio <= 0.0:
			continue
		var unreserved: float = ResourceManager.get_amount(String(input_id)) - production_batch_remaining * ratio
		maximum = mini(maximum, maxi(0, int(floor(unreserved / ratio))))
	return maximum


## Lance (ou complète, si un lot est déjà en cours) un lot de production
## manuelle de `amount` unités de data.produces_resource, et renvoie la
## quantité RÉELLEMENT ajoutée (peut être inférieure à `amount` si les stocks
## ont changé entre l'affichage du sélecteur et le clic — même principe que
## craft_secondary). Ne débite RIEN ici : les intrants éventuels sont grevés
## progressivement par ResourceManager._on_tick au fil de la production.
func start_manual_production(amount: int) -> int:
	SessionLog.record("start_manual_production", {"building": data.id, "cell": str(cell), "amount": amount})
	var actual: int = mini(amount, max_manual_batch())
	if actual <= 0:
		return 0
	if production_batch_remaining <= 0.0:
		production_batch_total = 0.0
	elif production_batch_total <= 0.0:
		# Ancienne sauvegarde : le reliquat était connu, pas la taille initiale.
		production_batch_total = production_batch_remaining
	production_batch_total += float(actual)
	production_batch_remaining += float(actual)
	return actual


## Raison ("cap", un id de ressource manquante, ou "" si aucune) pour
## laquelle CE bâtiment ne peut PAS produire ce tick — reflète EXACTEMENT les
## mêmes conditions que ResourceManager._on_tick (plafond de stockage de
## produces_resource atteint, ou un intrant de data.consumes_resources
## insuffisant), pour que Hud puisse prévenir le joueur (message rouge,
## demandé : "si le max stockable est atteint, la production sera mise en
## pause avec un message rouge") plutôt que de le laisser croire que la
## production avance silencieusement pendant qu'il regarde ailleurs — aussi
## bien pour un lot manuel en cours (voir production_batch_remaining) que
## pour un producteur passif classique (Puits de Sang, Charnier Ancestral).
## "" si rien n'est même censé produire (bâtiment manuel sans lot lancé, ou
## qui ne produit rien du tout). "no_staff" (voir BuildingData.requires_
## staff_to_produce) : cas à part, ce n'est ni un plafond ni un intrant
## manquant, Hud l'affiche donc avec son propre message ("aucun serviteur
## assigné") plutôt que via resource_display_name.
func production_stall_reason() -> String:
	if data.produces_resource == "" or is_building:
		return ""
	if data.requires_staff_to_produce and assigned_units.is_empty():
		return "no_staff"
	if data.manual_production and production_batch_remaining <= 0.0:
		return ""
	var room_left: float = float(ResourceManager.get_cap(data.produces_resource)) - ResourceManager.get_amount(data.produces_resource)
	if room_left <= 0.0:
		return "cap"
	for input_id in data.consumes_resources:
		var ratio: float = float(data.consumes_resources[input_id])
		if ratio > 0.0 and ResourceManager.get_amount(String(input_id)) < ratio:
			return String(input_id)
	return ""


func storage_bonus() -> int:
	if is_building and level <= 1:
		return 0
	return int(round(float(data.storage_for_level(_output_level())) * staff_multiplier() * TechManager.storage_multiplier()))


## Pas de staff_multiplier() ici (contrairement à production_per_min/
## storage_bonus) : le Logement fourni par un bâtiment (Crypte, Sanctuaire...)
## est un attribut structurel lié à son niveau, pas à ses serviteurs — sinon
## assigner un serviteur à la Crypte agrandirait sa propre capacité
## d'accueil, un cercle absurde vu que ce serviteur y occupe déjà une place.
func housing_bonus() -> int:
	if is_building and level <= 1:
		return 0
	return data.housing_for_level(_output_level())


## Niveau à utiliser pour tout ce qui reste enregistré/comptabilisé PENDANT
## une amélioration (storage_bonus/housing_bonus) : `level` est incrémenté
## IMMÉDIATEMENT au lancement de l'amélioration (voir start_upgrade), donc
## lire `level` tel quel ici donnerait le bonus du niveau SUIVANT en avance
## pendant tout le chantier. `level - 1` retombe forcément sur le niveau
## d'AVANT cette amélioration précise — jamais un raccourci erroné pour une
## amélioration réelle (level > 1), puisqu'un bâtiment démarre toujours à
## level=1 (voir Building.setup/BuildingData) : ce cas précis (construction
## toute neuve, jamais achevée une seule fois) est déjà écarté par le
## `if is_building and level <= 1: return 0` de storage_bonus/housing_bonus
## ci-dessus AVANT d'arriver ici, storage_for_level(0)/housing_for_level(0)
## ne clampant PAS à 0 mais au niveau 1 (voir BuildingData._idx) — les
## appeler directement pour une construction neuve donnerait donc à tort le
## bonus du Nv.1 avant même la toute première fin de chantier. N'a pas besoin
## d'être persisté : EmpireTicker.storage_bonus_for_entry/
## housing_bonus_for_entry (rattrapage des bâtiments pendant que le joueur
## est sur la Carte, où aucune instance Building n'existe) appliquent
## exactement le même raisonnement à partir des seules données sauvegardées.
func _output_level() -> int:
	return level - 1 if is_building else level


func can_assign_slot() -> bool:
	return data.max_servants > 0 and assigned_units.size() < data.max_servants and (is_building or data.supports_permanent_staff())


## Assigne une unité (n'importe quel type possédé, pas seulement des
## Thralls) au premier emplacement libre. Fonctionne aussi pendant la
## construction, où chaque serviteur accélère le chantier au lieu de
## booster une production qui n'existe pas encore.
func assign_unit(unit_id: String) -> bool:
	SessionLog.record("assign_unit", {"building": data.id, "cell": str(cell), "unit": unit_id})
	if not can_assign_slot():
		return false
	if not ArmyManager.spend_unit(unit_id, 1):
		return false
	# Compté à part (voir ArmyManager.assigned_army) : un serviteur travaille
	# ici, il n'a pas disparu de la Population pour autant.
	ArmyManager.mark_assigned(unit_id, 1)
	assigned_units.append(unit_id)
	construction_staff_flags.append(is_building)
	_on_staffing_changed()
	return true


func unassign_unit(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= assigned_units.size():
		return false
	var unit_id: String = assigned_units[slot_index]
	assigned_units.remove_at(slot_index)
	if slot_index < construction_staff_flags.size():
		construction_staff_flags.remove_at(slot_index)
	ArmyManager.refund_unit(unit_id, 1)
	ArmyManager.mark_unassigned(unit_id, 1)
	_on_staffing_changed()
	return true


## Restaure les emplacements assignés depuis une sauvegarde, sans retoucher
## à ArmyManager (le total de l'armée sauvegardé reflète déjà le
## prélèvement fait au moment de l'assignation d'origine).
func load_assigned_units(units: Array, saved_flags: Variant = null) -> void:
	assigned_units.clear()
	construction_staff_flags.clear()
	var has_flags: bool = saved_flags is Array and saved_flags.size() == units.size()
	for index in range(units.size()):
		if assigned_units.size() >= data.max_servants:
			break
		assigned_units.append(String(units[index]))
		# Ancienne sauvegarde : tout le personnel d'une première construction
		# avait été ajouté pour ce chantier ; pendant une amélioration, mieux
		# vaut conserver les serviteurs préexistants faute d'information.
		construction_staff_flags.append(bool(saved_flags[index]) if has_flags else is_building and level <= 1)
	_refresh()


func _release_construction_staff() -> void:
	for index in range(construction_staff_flags.size() - 1, -1, -1):
		if construction_staff_flags[index]:
			unassign_unit(index)


## Répare les anciennes sauvegardes avec personnel caché sur un bâtiment
## achevé (slot 1 : deux Thralls dans la Crypte). Préserve les producteurs et
## garnisons réellement utilisables une fois le bâtiment terminé.
func reconcile_finished_staff() -> void:
	if is_building:
		return
	if not data.supports_permanent_staff():
		for index in range(assigned_units.size() - 1, -1, -1):
			unassign_unit(index)
	else:
		_release_construction_staff()


func _on_staffing_changed() -> void:
	_refresh()
	if data.is_storage:
		ResourceManager.recalc_caps()
	if data.trains_units or data.provides_housing:
		ArmyManager.recalc_housing()


## Voir BuildingData.level_required_tech/level_required_age (le Trône,
## notamment : chaque montée de niveau exige d'avoir atteint l'ère
## correspondante) — Hud distingue ce cas précis d'un simple manque de
## ressources pour afficher un message dédié (voir Hud._refresh_building_
## panel), donc cette fonction reste la source de vérité unique plutôt que
## dupliquer la condition.
func can_upgrade() -> bool:
	if is_building or level >= data.max_level():
		return false
	var required_tech: String = data.required_tech_for_level(level + 1)
	if required_tech != "" and not TechManager.is_researched(required_tech):
		return false
	var required_age: int = data.required_age_for_level(level + 1)
	return required_age < 0 or TechManager.current_age_index() >= required_age


func upgrade_cost() -> Dictionary:
	return data.cost_for_level(level + 1)


## Bug corrigé (signalé : "le max de stockage ne doit pas diminuer durant
## l'amélioration", capture Carte du monde à l'appui) : appelait auparavant
## _unregister() ici, retirant ce bâtiment de ResourceManager.storages/
## ArmyManager.housing_providers pour toute la durée du chantier — le
## plafond de stockage (ou le Logement) qu'il fournissait tombait donc à
## ZÉRO le temps de l'amélioration au lieu de rester à son ancien niveau,
## avant de ne remonter qu'au niveau SUIVANT une fois le chantier fini.
## Reste désormais enregistré en continu ; storage_bonus/housing_bonus
## utilisent _output_level() pour continuer à donner l'ANCIEN bonus tant que
## is_building reste vrai, le nouveau ne s'appliquant qu'à l'achèvement (voir
## _process, qui appelle _register() une fois de plus à ce moment précis —
## sans risque de doublon, voir ResourceManager.register_storage/
## ArmyManager.register_housing_provider, tous deux idempotents).
func start_upgrade() -> void:
	SessionLog.record("start_upgrade", {"building": data.id, "cell": str(cell), "level": level})
	if not can_upgrade():
		return
	level += 1
	# Reconstruit le visuel : certains bâtiments (voir BuildingData.
	# level_sprite_paths, le Trône notamment) changent d'image selon leur
	# niveau — sans ceci, la montée de niveau restait invisible tant qu'aucun
	# autre chemin de code n'appelait _build_visuals().
	_clear_visuals()
	_build_visuals()
	time_left = data.build_seconds_for_level(level)
	is_building = time_left > 0.0
	_refresh()
	_update_build_progress_visual()
	if not is_building:
		_register()


func _register() -> void:
	if data.produces_resource != "":
		ResourceManager.register_producer(self)
	if data.is_storage:
		ResourceManager.register_storage(self)
	if data.trains_units or data.provides_housing:
		ArmyManager.register_housing_provider(self)


func _unregister() -> void:
	ResourceManager.unregister_producer(self)
	if data.is_storage:
		ResourceManager.unregister_storage(self)
	if data.trains_units or data.provides_housing:
		ArmyManager.unregister_housing_provider(self)


## Rembourse toute exhumation encore en file (voir train_queue) avant de
## disparaître — sans ceci, détruire un bâtiment d'entraînement en pleine
## exhumation effaçait silencieusement les ressources déjà dépensées (la
## file, propre à ce bâtiment, disparaît avec lui).
func despawn() -> void:
	while not train_queue.is_empty():
		cancel_queued(0)
	_unregister()
	queue_free()


## Bug corrigé : rien n'appelait _unregister() quand ce Node quittait
## l'arbre autrement que via despawn() — notamment tout changement de scène
## (Carte du monde, Menu), qui libère TOUTE l'Empire d'un coup sans passer
## par despawn() bâtiment par bâtiment. ResourceManager.producers/storages
## et ArmyManager.housing_providers gardaient donc indéfiniment des
## références maintenant invalides une fois hors de l'Empire — filtrées à
## la lecture par is_instance_valid() (jamais crashé), mais le tableau lui-
## même ne redevenait jamais vide, ce qui empêchait tout code s'y fiant pour
## détecter "aucun Building vivant" (voir Hud.total_yield_per_min, dont le
## repli sur les données sauvegardées ne se déclenchait donc jamais).
func _exit_tree() -> void:
	_unregister()
