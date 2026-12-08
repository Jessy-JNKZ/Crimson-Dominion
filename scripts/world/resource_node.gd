class_name ResourceNode
extends Node2D

## Gisement de ressource sur la carte du monde (forêt, carrière, gisement de
## fer...). Jusqu'à 4 unités (n'importe quel type possédé) peuvent y être
## envoyées : on les assigne d'abord (cases "+", comme les serviteurs de
## bâtiment — ArmyManager.spend_unit les rend indisponibles dans l'Empire
## dès cet instant), puis "Envoyer la troupe" fait apparaître un WorldTroop
## qui voyage à vitesse constante ; ce n'est qu'à son arrivée que le
## gisement est considéré occupé et commence à produire. "Ramener les
## troupes" fait le trajet inverse et ne rend les unités à l'armée qu'à
## l'arrivée à l'Empire.
##
## Chaque gisement a un niveau (1-3, tiré au hasard à la génération de la
## carte — voir world_map_controller.gd) qui multiplie sa réserve de
## départ : un gisement de niveau 3 contient bien plus de ressource qu'un
## niveau 1, visible au joueur avant même d'y envoyer une troupe.

signal depleted(node: ResourceNode)
signal changed

enum State { IDLE, STAGED, TRAVELING_OUT, PRESENT, TRAVELING_BACK }

const MAX_SERVANTS := 4
const MAX_LEVEL := 3
const LEVEL_AMOUNT_MULT := {1: 1.0, 2: 1.6, 3: 2.4}
## Voir _presence_row/Hud.make_unit_portrait — taille des portraits flottant
## au-dessus du gisement pour chaque unité présente (remplace l'ancien Label
## de lettres-icônes, demandé).
const PRESENCE_PORTRAIT_SIZE := 20.0

var data: ResourceNodeData
var level: int = 1
var remaining: float = 0.0
## Unités PRÉSENTES sur le gisement ("Unités présentes" côté side bar,
## world_map_controller._rebuild_node_slots) : les seules à contribuer au
## rendement (voir _current_rate_per_min) — jamais modifiées pendant un
## trajet, seulement à l'arrivée (on_arrived_outbound) ou au clic sur
## Rappeler (recall_selected, immédiat, voir plus bas).
var assigned_units: Array[String] = []
## Unités "en attente" : soit encore dans le panier (pas encore dépêchées,
## state STAGED ou PRESENT-en-composition), soit déjà en chemin (state
## TRAVELING_OUT = vers ce gisement — "Unités envoyées" — ou TRAVELING_BACK
## = rappelées, vers l'Empire). Ne contribuent à AUCUNE récolte tant
## qu'elles sont ici (voir _current_rate_per_min, qui ne lit
## qu'assigned_units) : jamais les deux opérations en même temps par
## construction (can_assign/can_recall_selection exigent chacun l'absence
## de l'autre trajet en cours), donc ce seul tableau suffit pour les deux.
var pending_units: Array[String] = []
var state: State = State.IDLE
## Laquelle des variantes de data.sprite_paths afficher (0/1), et si elle
## est retournée en miroir horizontal — tirés une fois pour toutes à la
## génération de la carte (voir WorldMapGenerator._roll_sprite_variant) et
## persistés, plutôt que recalculés ici à chaque instanciation.
var sprite_variant: int = 0
var sprite_mirrored: bool = false

var _corners: Dictionary = {}
var _height: float = 0.0
var _hovered: bool = false
var _icon: Label
var _level_label: Label
var _name_label: Label
var _amount_bar: ProgressBar
var _reserve_label: Label
var _presence_row: HBoxContainer


func setup(p_data: ResourceNodeData, p_level: int = 1, p_sprite_variant: int = 0, p_sprite_mirrored: bool = false) -> void:
	data = p_data
	level = clampi(p_level, 1, MAX_LEVEL)
	sprite_variant = p_sprite_variant
	sprite_mirrored = p_sprite_mirrored
	remaining = max_amount()
	_corners = IsoGrid.footprint_corners(data.size)
	_height = IsoGrid.block_height(data.size)
	_build_visuals()
	add_to_group("world_nodes")
	queue_redraw()


func _build_visuals() -> void:
	var top: Vector2 = _corners["top"]
	var right: Vector2 = _corners["right"]
	var left: Vector2 = _corners["left"]
	var bottom: Vector2 = _corners["bottom"]

	# Étiquettes empilées AU-DESSUS du gisement (jamais en dessous / à ras du
	# sol) et centrées sur sa largeur réelle, du plus haut (niveau) au plus
	# proche (barre de réserve).
	var min_x: float = minf(minf(top.x, right.x), minf(left.x, bottom.x))
	var max_x: float = maxf(maxf(top.x, right.x), maxf(left.x, bottom.x))
	var center_x: float = (min_x + max_x) / 2.0
	var roof_top_y: float = top.y - _height

	if not data.sprite_paths.is_empty():
		# L'illustration remplace entièrement le bloc procédural (et son
		# icône-lettre, redondante sur une image détaillée) — voir _draw(),
		# qui saute le dessin du bloc coloré dans ce cas. Les étiquettes
		# gameplay (niveau, réserve, unités présentes) restent affichées :
		# elles ne sont pas dans l'image statique.
		var sprite_height: float = _build_sprite_visual(min_x, max_x, bottom)
		if sprite_height > 0.0:
			roof_top_y = bottom.y - sprite_height
	else:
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
		add_child(_icon)

	_level_label = Label.new()
	_level_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_level_label.size = Vector2(70, 14)
	# Offsets relevés (signalé : le cadre du portrait d'unité présente
	# chevauchait la barre de réserve juste en dessous, leur écart d'origine
	# ne laissant que 4px de marge — invisible dès qu'on compte l'ombre
	# portée du cadre, voir UiTheme.framed_portrait_stylebox/_flat_box
	# shadow_size) — toute la pile (niveau/nom/portraits/réserve) remontée
	# d'autant pour garder un espacement net entre chaque ligne.
	_level_label.position = Vector2(center_x - 35, roof_top_y - 84)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.add_theme_font_size_override("font_size", 9)
	_level_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	_level_label.text = "Nv.%d" % level
	add_child(_level_label)

	_name_label = Label.new()
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_label.size = Vector2(110, 14)
	_name_label.position = Vector2(center_x - 55, roof_top_y - 68)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_size_override("font_size", 9)
	_name_label.add_theme_color_override("font_color", UiTheme.COL_TEXT)
	_name_label.text = Loc.t(data.display_name)
	add_child(_name_label)

	# Portraits (voir Hud.make_unit_portrait, cadre doré inclus) plutôt qu'un
	# Label de lettres-icônes (ancienne version, demandé) : une case par
	# unité présente, jusqu'à MAX_SERVANTS.
	_presence_row = HBoxContainer.new()
	_presence_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_presence_row.add_theme_constant_override("separation", 2)
	_presence_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_presence_row.size = Vector2(90, PRESENCE_PORTRAIT_SIZE)
	_presence_row.position = Vector2(center_x - 45, roof_top_y - PRESENCE_PORTRAIT_SIZE - 30.0)
	add_child(_presence_row)

	# Barre de réserve : montre le chiffre réel (ex. "489/600") ET le
	# rendement actuel par minute plutôt qu'un simple pourcentage sans
	# unité — un Label superposé (show_percentage ne fait QUE des %, voir
	# _refresh_reserve_label) sur un ProgressBar assez haut pour l'accueillir.
	var bar_width: float = max_x - min_x - 8
	_amount_bar = ProgressBar.new()
	_amount_bar.size = Vector2(bar_width, 14)
	_amount_bar.position = Vector2(min_x + 4, roof_top_y - 24)
	_amount_bar.max_value = max_amount()
	_amount_bar.value = remaining
	_amount_bar.show_percentage = false
	# add_theme_font_size_override AVANT toute chose : un ProgressBar réserve
	# de la hauteur pour son pourcentage selon la police par défaut du thème
	# (16px) même avec show_percentage=false, sans quoi la barre s'affiche
	# bien plus haute que sa taille demandée (vérifié — voir le même
	# correctif sur village_marker.gd/_build_queue_slot_box).
	_amount_bar.add_theme_font_size_override("font_size", 9)
	add_child(_amount_bar)
	_reserve_label = Label.new()
	_reserve_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reserve_label.position = _amount_bar.position
	_reserve_label.size = _amount_bar.size
	_reserve_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reserve_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_reserve_label.add_theme_font_size_override("font_size", 9)
	_reserve_label.add_theme_color_override("font_color", Color(0.95, 0.9, 0.85, 1.0))
	_reserve_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_reserve_label.add_theme_constant_override("shadow_offset_x", 1)
	_reserve_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_reserve_label)
	_refresh_reserve_label()


## Affiche l'illustration dédiée (voir ResourceNodeData.sprite_paths) à la
## place du bloc isométrique procédural — même technique que
## Building._build_sprite_visual : ancrée par son bas sur le point bas de
## l'emprise, mise à l'échelle sur la largeur réelle du gisement, hauteur
## déduite du ratio d'origine de l'image. Retourne la hauteur obtenue (0.0
## si aucune texture n'a pu être chargée) pour que l'appelant sache où
## caler les étiquettes au-dessus.
func _build_sprite_visual(min_x: float, max_x: float, bottom: Vector2) -> float:
	if data.sprite_paths.is_empty():
		return 0.0
	var idx: int = clampi(sprite_variant, 0, data.sprite_paths.size() - 1)
	var path: String = data.sprite_paths[idx]
	if path == "":
		return 0.0
	var tex: Texture2D = load(path)
	if tex == null:
		return 0.0
	var width: float = max_x - min_x
	var height: float = width * (float(tex.get_height()) / float(tex.get_width()))
	var rect := TextureRect.new()
	rect.texture = tex
	rect.flip_h = sprite_mirrored
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.position = Vector2(min_x, bottom.y - height)
	rect.size = Vector2(width, height)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	move_child(rect, 0) # sous les étiquettes ajoutées ensuite par _build_visuals
	return height


func _draw() -> void:
	if _corners.is_empty():
		return
	var top: Vector2 = _corners["top"]
	var right: Vector2 = _corners["right"]
	var left: Vector2 = _corners["left"]
	var bottom: Vector2 = _corners["bottom"]

	if not data.sprite_paths.is_empty():
		# Le bloc coloré procédural est entièrement remplacé par l'image
		# (voir _build_visuals) — seuls les liserés de survol/occupation
		# restent dessinés, sur le contour au sol de l'emprise (pas de
		# décalage "up" : ce décalage simulait la hauteur du bloc procédural,
		# que l'image remplace déjà visuellement).
		var flat_outline := PackedVector2Array([top, right, bottom, left, top])
		if not assigned_units.is_empty():
			draw_polyline(flat_outline, UiTheme.COL_OCCUPIED_OUTLINE, 3.0)
		if _hovered:
			draw_polyline(flat_outline, UiTheme.COL_HOVER_OUTLINE, 3.5)
		return

	var up := Vector2(0, -_height)
	var left_face: Color = data.color.darkened(0.28)
	var right_face: Color = data.color.darkened(0.45)
	draw_colored_polygon(PackedVector2Array([left, bottom, bottom + up, left + up]), left_face)
	draw_colored_polygon(PackedVector2Array([right, bottom, bottom + up, right + up]), right_face)
	draw_colored_polygon(PackedVector2Array([top + up, right + up, bottom + up, left + up]), data.color)
	var outline := PackedVector2Array([top + up, right + up, bottom + up, left + up, top + up])
	draw_polyline(outline, Color(0, 0, 0, 0.5), 1.5)
	# Vert tant qu'AU MOINS une unité est présente (assigned_units), même si
	# un renfort voyage encore ou qu'un rappel partiel est en cours pour
	# d'AUTRES unités (voir _process/_current_rate_per_min — plus fiable que
	# state==PRESENT à lui seul depuis que TRAVELING_OUT/BACK peuvent
	# coexister avec des unités déjà présentes) ; l'or du survol se dessine
	# par-dessus, plus épais, pour rester visible même sur un gisement occupé.
	if not assigned_units.is_empty():
		draw_polyline(outline, UiTheme.COL_OCCUPIED_OUTLINE, 3.0)
	if _hovered:
		draw_polyline(outline, UiTheme.COL_HOVER_OUTLINE, 3.5)


## Bascule le liseré doré de survol (voir world_map_controller._make_clickable,
## qui connecte mouse_entered/mouse_exited du bouton de clic superposé).
func set_hovered(v: bool) -> void:
	if _hovered != v:
		_hovered = v
		queue_redraw()


## Rendement actuel de CE gisement (unités/minute) — pas le total agrégé
## tous producteurs confondus (voir Hud.total_yield_per_min, affiché lui
## dans les side bars de ressources) : juste sa propre contribution, celle
## qui a du sens à afficher directement sur le gisement.
func _current_rate_per_min() -> float:
	# Basé uniquement sur assigned_units, jamais sur `state` : depuis qu'un
	# renfort (TRAVELING_OUT) ou un rappel partiel (TRAVELING_BACK) peuvent
	# coexister avec des unités DÉJÀ présentes, `state` ne suffit plus à lui
	# seul à dire "qui produit" — assigned_units, lui, reste toujours exact.
	if assigned_units.is_empty():
		return 0.0
	return data.gather_rate_per_servant * float(assigned_units.size()) * TechManager.gather_multiplier() * ArmyManager.mood_multiplier() * TimeManager.night_multiplier()


func _refresh_reserve_label() -> void:
	if _reserve_label == null:
		return
	_reserve_label.text = "%d/%d — %.0f/min" % [int(remaining), int(max_amount()), _current_rate_per_min()]


func _process(delta: float) -> void:
	# PAS de condition sur `state` : des unités déjà présentes continuent de
	# produire même pendant qu'un renfort voyage encore (TRAVELING_OUT) ou
	# qu'un rappel partiel emmène D'AUTRES unités (TRAVELING_BACK) — voir
	# _current_rate_per_min. assigned_units seul dit la vérité sur qui est là.
	var gathering: bool = remaining > 0.0 and not assigned_units.is_empty()
	if not gathering:
		return
	var per_sec: float = _current_rate_per_min() / 60.0
	var take: float = minf(per_sec * delta, remaining)
	if take > 0.0:
		remaining -= take
		ResourceManager.grant(data.resource_id, take)
		_amount_bar.value = remaining
	_refresh_reserve_label()
	if remaining <= 0.0:
		_on_depleted()


## Réserve MAXIMALE réelle de ce gisement, niveau pris en compte — seule
## source de vérité pour ce calcul (voir setup/_build_visuals/set_remaining
## ci-dessous, et world_map_controller._refresh_node_panel, qui affichait
## jusqu'ici data.base_amount BRUT, sans le multiplicateur de niveau : un
## gisement de niveau 3 montrait "1440/600" au lieu de "1440/1440").
func max_amount() -> float:
	return float(data.base_amount) * float(LEVEL_AMOUNT_MULT.get(level, 1.0))


## Restaure une quantité restante depuis une sauvegarde (la carte du monde
## persiste désormais entre les visites — voir world_map_controller.gd).
func set_remaining(value: float) -> void:
	remaining = clampf(value, 0.0, max_amount())
	if _amount_bar != null:
		_amount_bar.value = remaining
	_refresh_reserve_label()


func is_depleted() -> bool:
	return remaining <= 0.0


## Restaure state/assigned_units/pending_units depuis une sauvegarde sans
## reproduire les effets de bord d'assign_unit (les unités ont déjà été
## prélevées de l'armée au moment de l'assignation d'origine).
func load_state(p_state: int, units: Array, pending: Array = []) -> void:
	state = p_state
	assigned_units.clear()
	for u in units:
		assigned_units.append(String(u))
	pending_units.clear()
	for u in pending:
		pending_units.append(String(u))
	_refresh_presence_label()
	queue_redraw()


## Autorise à composer un envoi (panier, pas encore dépêché) aussi bien à
## vide (IDLE) que déjà occupé (PRESENT, un renfort) — mais jamais pendant
## qu'un trajet (aller OU retour) est déjà en cours : un seul panier/trajon
## à la fois par gisement, pour rester simple et sans faille (voir
## can_recall_selection, qui exige symétriquement l'absence de panier en
## cours avant d'autoriser un rappel).
func can_assign() -> bool:
	if is_depleted():
		return false
	if assigned_units.size() + pending_units.size() >= MAX_SERVANTS:
		return false
	return state == State.IDLE or state == State.STAGED or state == State.PRESENT


## Ajoute une unité au panier (IDLE -> STAGED pour un premier envoi, ou
## PRESENT reste PRESENT pour un renfort en préparation) : rejoint
## pending_units ("Unités envoyées" une fois réellement dépêchée, voir
## begin_travel_out/can_send) et NE contribue à aucune récolte tant qu'elle
## n'est pas arrivée (voir on_arrived_outbound, _current_rate_per_min).
## Message d'avertissement expliquant pourquoi ce TYPE de gisement est
## fermé à toute assignation pour l'instant (technologie manquante, voir
## ResourceNodeData.required_tech) — "" si l'exploitation est ouverte (à au
## moins un type d'unité, voir can_assign_unit_type pour la restriction PAR
## unité). Affiché tel quel dans la side bar plutôt qu'une case "+" muette
## (voir world_map_controller._rebuild_node_slots).
func gathering_block_reason() -> String:
	if data.required_tech != "" and not TechManager.is_researched(data.required_tech):
		var tech: TechData = GameData.get_tech(data.required_tech)
		var tech_name: String = Loc.t(tech.display_name) if tech != null else data.required_tech
		return Loc.t("Technologie requise : %s") % tech_name
	return ""


## Cette unité PRÉCISE peut-elle travailler ce gisement ? Combine la
## fermeture globale du type de gisement (gathering_block_reason) et la
## liste blanche par unité (voir ResourceNodeData.allowed_unit_ids).
func can_assign_unit_type(unit_id: String) -> bool:
	if gathering_block_reason() != "":
		return false
	if data.allowed_unit_ids.is_empty():
		return true
	return data.allowed_unit_ids.has(unit_id)


func assign_unit(unit_id: String) -> bool:
	if not can_assign():
		return false
	if not can_assign_unit_type(unit_id):
		return false
	if not ArmyManager.spend_unit(unit_id, 1):
		return false
	# Compté à part (voir ArmyManager.assigned_army) : une unité en route ou
	# postée sur un gisement travaille, elle n'a pas disparu de la
	# Population pour autant — reste "assignée" durant tout le trajet et la
	# présence, jusqu'à un rappel effectif (voir on_arrived_home) ou une
	# annulation avant départ (voir unassign_pending juste en dessous).
	ArmyManager.mark_assigned(unit_id, 1)
	pending_units.append(unit_id)
	if state == State.IDLE:
		state = State.STAGED
	_refresh_presence_label()
	queue_redraw()
	changed.emit()
	return true


## Annule une unité encore dans le panier — PAS encore dépêchée (state
## STAGED, ou PRESENT avec un renfort en préparation) : restituée
## instantanément, elle n'a jamais quitté l'Empire. Ne s'applique ni aux
## unités déjà "Unités envoyées" (en chemin, voir begin_travel_out — le
## panier est alors scellé, can_assign refuse d'ailleurs toute modification
## tant que TRAVELING_OUT) ni aux unités "Unités présentes" (voir
## recall_selected, qui exige une sélection explicite côté joueur).
func unassign_pending(index: int) -> bool:
	if state != State.STAGED and state != State.PRESENT:
		return false
	if index < 0 or index >= pending_units.size():
		return false
	var unit_id: String = pending_units[index]
	pending_units.remove_at(index)
	ArmyManager.refund_unit(unit_id, 1)
	ArmyManager.mark_unassigned(unit_id, 1)
	if state == State.STAGED and pending_units.is_empty():
		state = State.IDLE
	_refresh_presence_label()
	queue_redraw()
	changed.emit()
	return true


func can_send() -> bool:
	return (state == State.STAGED or state == State.PRESENT) and not pending_units.is_empty()


## Passe en trajet aller (le WorldTroop est créé par l'appelant — voir
## world_map_controller.gd — qui connaît l'ancrage de l'Empire) : le panier
## (pending_units) voyage sans toucher à assigned_units, qui continue de
## produire normalement s'il y avait déjà une troupe présente (renfort). Le
## panier est alors scellé — can_assign refuse toute nouvelle composition
## tant que TRAVELING_OUT n'est pas retombé à PRESENT (voir
## on_arrived_outbound).
func begin_travel_out() -> void:
	SessionLog.record("send_to_resource", {"resource": data.id, "position": str(position), "units": pending_units})
	if not can_send():
		return
	state = State.TRAVELING_OUT
	_refresh_presence_label()
	changed.emit()


## Un renfort encore EN ROUTE (jamais arrivé, voir on_arrived_outbound) peut
## être rappelé avant même d'atteindre le gisement — au même titre qu'un
## assaut de village peut être annulé pendant son trajet aller (voir
## VillageMarker.can_recall/WorldTroop.reverse). Contrairement à
## recall_selected (qui rappelle des unités déjà PRÉSENTES une par une),
## begin_recall_outbound fait rebrousser chemin à la totalité du panier en
## transit d'un coup — rien n'est encore "présent" à sélectionner.
## Annule tout panier ENCORE composé mais jamais envoyé (state STAGED, ou
## PRESENT avec un renfort en préparation) — appelé à la fermeture du
## panneau d'informations ou juste avant de sauvegarder la Carte du monde
## (voir world_map_controller._deselect/_save_world_map) : des unités
## ajoutées "à envoyer" mais jamais confirmées via "Envoyer la troupe" ne
## doivent pas rester engagées ni être sauvegardées comme si elles
## l'étaient — le joueur les retrouve disponibles la prochaine fois qu'il
## ouvre ce gisement, exactement comme s'il ne les avait jamais ajoutées.
## Sans effet une fois le trajet réellement engagé (TRAVELING_OUT/BACK).
func cancel_unsent_composition() -> void:
	if state != State.STAGED and not (state == State.PRESENT and not pending_units.is_empty()):
		return
	while not pending_units.is_empty():
		unassign_pending(pending_units.size() - 1)


func can_recall_outbound() -> bool:
	return state == State.TRAVELING_OUT


func begin_recall_outbound() -> void:
	if not can_recall_outbound():
		return
	state = State.TRAVELING_BACK
	_refresh_presence_label()
	changed.emit()


## Le panier rejoint enfin assigned_units et commence à contribuer au
## rendement — pas avant (voir _current_rate_per_min, qui ne lit jamais
## pending_units).
func on_arrived_outbound() -> void:
	assigned_units.append_array(pending_units)
	pending_units.clear()
	state = State.PRESENT
	_refresh_presence_label()
	queue_redraw()
	changed.emit()


func can_recall() -> bool:
	return state == State.PRESENT and not assigned_units.is_empty()


## `indices` : sous-ensemble d'index dans assigned_units (voir
## recall_selected) — valide seulement s'il n'est pas vide, sans doublon, et
## que TOUS les index tombent dans les bornes actuelles. Un rappel ne peut
## de toute façon être lancé que depuis PRESENT (voir can_recall) : jamais
## pendant qu'un panier/trajet est déjà en cours, donc les index restent
## stables entre la sélection du joueur (côté UI) et l'appel à
## recall_selected juste après.
func can_recall_selection(indices: Array) -> bool:
	if not can_recall() or indices.is_empty():
		return false
	var seen: Dictionary = {}
	for raw_idx in indices:
		var idx: int = int(raw_idx)
		if idx < 0 or idx >= assigned_units.size() or seen.has(idx):
			return false
		seen[idx] = true
	return true


## Rappelle le SOUS-ENSEMBLE sélectionné d'unités présentes : retirées
## d'assigned_units (donc de la production, voir _current_rate_per_min) à
## l'INSTANT du clic, pas à l'arrivée — la modification de récolte
## correspondante disparaît immédiatement, exactement comme demandé. Les
## unités ne sont rendues à ArmyManager qu'à l'arrivée du drapeau retour
## (voir on_arrived_home) : jusque-là indisponibles, ni présentes ni dans
## l'Empire, en transit dans pending_units.
func recall_selected(indices: Array) -> bool:
	SessionLog.record("recall_resource_units", {"resource": data.id, "position": str(position), "indices": indices})
	if not can_recall_selection(indices):
		return false
	var sorted_indices: Array = indices.duplicate()
	sorted_indices.sort()
	sorted_indices.reverse() # du plus grand au plus petit : remove_at() sans décaler les index restants
	for raw_idx in sorted_indices:
		var idx: int = int(raw_idx)
		pending_units.append(assigned_units[idx])
		assigned_units.remove_at(idx)
	state = State.TRAVELING_BACK
	_refresh_presence_label()
	queue_redraw()
	changed.emit()
	return true


## Restitue à ArmyManager uniquement les unités RAPPELÉES (pending_units) —
## PAS tout assigned_units : un rappel partiel a pu laisser d'autres unités
## présentes, qui continuent de produire sans interruption pendant tout le
## trajet retour des unités rappelées.
func on_arrived_home() -> void:
	for unit_id in pending_units:
		ArmyManager.refund_unit(unit_id, 1)
		ArmyManager.mark_unassigned(unit_id, 1)
	pending_units.clear()
	state = State.PRESENT if not assigned_units.is_empty() else State.IDLE
	_refresh_presence_label()
	queue_redraw()
	changed.emit()


func _refresh_presence_label() -> void:
	# Le rendement affiché sur la barre de réserve dépend lui aussi de
	# state/assigned_units (voir _current_rate_per_min) : toujours
	# rafraîchi en même temps plutôt que d'ajouter un appel séparé à chacun
	# des points d'appel ci-dessous.
	_refresh_reserve_label()
	if _presence_row == null:
		return
	for c in _presence_row.get_children():
		c.queue_free()
	for unit_id in assigned_units:
		var unit_data: UnitData = GameData.get_unit(unit_id)
		_presence_row.add_child(Hud.make_unit_portrait(unit_data, PRESENCE_PORTRAIT_SIZE))


func _on_depleted() -> void:
	depleted.emit(self)
	changed.emit()


func center() -> Vector2:
	var c: Dictionary = _corners
	return global_position + (Vector2(c["top"]) + c["right"] + c["bottom"] + c["left"]) / 4.0


func contains_point_local(local_point: Vector2) -> bool:
	var c: Dictionary = _corners
	var poly := PackedVector2Array([position + Vector2(c["top"]), position + c["right"], position + c["bottom"], position + c["left"]])
	return Geometry2D.is_point_in_polygon(local_point, poly)
