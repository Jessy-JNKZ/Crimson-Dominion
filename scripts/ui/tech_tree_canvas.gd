class_name TechTreeCanvas
extends Control

## Rendu de l'arbre technologique en UN SEUL graphe à branches — production
## et militaire entremêlés (demandé), avec un seul passage par ère (chaque
## avancée d'ère n'a qu'un seul exemplaire, un seul prérequis réel).
##
## Position : chaque nœud est placé à (tier * TIER_WIDTH, branch *
## BRANCH_HEIGHT). branch = 0 est LE TRONC (uniquement les technologies qui
## mènent réellement d'une ère à la suivante — bâtiment débloqué, avancée
## d'ère, utilitaire — jamais un buff, demandé) ; branch > 0 des bâtiments
## (ou de leurs buffs dérivés) sur des branches parallèles sous le tronc ;
## branch < 0 des BUFFS, toujours en dérivation au-dessus du tronc, jamais
## dessus. Chaque branche parallèle/de buff est calée sur la MÊME rangée
## que sa chaîne de dépendance (voir data/techs/*.tres) pour qu'aucune ligne
## n'ait à traverser le tronc ou une autre branche (demandé : pas de croisement).
## Des lignes relient chaque techno à ses prérequis, dorées si acquises,
## grises sinon. Se redessine entièrement à chaque rebuild() (rechercher
## une techno, changer de langue...).

signal tech_pressed(tech_id: String)
## Survol d'une techno de BÂTIMENT (voir _tech_category) : le Hud affiche
## alors une info-bulle avec la description du bâtiment (identique à celle
## du panneau bâtiment, sans les stats/coûts) — voir Hud._show_tech_tooltip.
signal tech_hover_started(tech_id: String)
signal tech_hover_ended

## Réduits (étaient 240/192) — demandé : moins de distance vide entre les
## cases maintenant que branches parallèles et buffs sont calés sur la
## rangée de leur propre chaîne plutôt que dispersés.
const TIER_WIDTH := 214.0
const BRANCH_HEIGHT := 168.0
const NODE_SIZE := Vector2(190, 150)
const MARGIN := Vector2(24, 24)
const AGE_HEADER_HEIGHT := 34.0

## Catégorie d'une TechData, purement dérivée de ses champs existants (pas de
## nouveau champ dédié sur la ressource) — détermine son habillage visuel
## (voir _build_node) : une technologie de BÂTIMENT (unlocks_building
## renseigné), de BUFF (passive_type renseigné, un simple bonus numérique)
## et d'EXTRACTION (bg_resource_id renseigné — voir TechData.bg_resource_id,
## déjà posé sur les technologies d'extraction de minerai pour leur image de
## fond) ne se ressemblent plus, demandé pour les distinguer d'un coup
## d'œil. Plus de catégorie AGE dédiée (voir historique) : les anciens
## blocs de passage d'ère ont été supprimés, une technologie qui fait
## progresser l'ère (voir TechManager.is_age_trigger) est désormais une
## technologie de bâtiment (ou d'extraction) comme une autre, juste avec la
## mention "Fait progresser vers l'ère suivante" en plus (voir
## _effect_description).
enum Category { BUILDING, BUFF, EXTRACTION, UTILITY }

const COL_CATEGORY_BUILDING := Color(0.78, 0.56, 0.26, 1.0)
const COL_CATEGORY_BUFF := Color(0.5, 0.46, 0.72, 1.0)
const COL_CATEGORY_EXTRACTION := Color(0.42, 0.58, 0.6, 1.0)
const COL_CATEGORY_UTILITY := Color(0.56, 0.44, 0.24, 1.0)
const COL_TRUNK_BAND := Color(0.8, 0.66, 0.36, 0.08)

## Bascule l'arbre affiché (voir Hud._select_tech_tab) : false = l'arbre
## principal, true = le second onglet "contenu à venir" (TechData.
## locked_preview) — même canevas, un filtre différent sur GameData.techs à
## chaque rebuild() plutôt que deux classes/scènes séparées.
var show_locked_preview: bool = false

var _node_rects: Dictionary = {} # tech_id -> Rect2 (position/taille du nœud, DANS cet arbre)
var _node_techs: Dictionary = {} # tech_id -> TechData rendue dans cet arbre (pour _draw)
var _age_tier_range: Dictionary = {} # age_index -> Vector2i(tier_min, tier_max), pour les séparateurs verticaux
var _trunk_y_range: Vector2 = Vector2.ZERO # (haut, bas) de la rangée branch=0, pour le bandeau de fond


func rebuild() -> void:
	for c in get_children():
		c.queue_free()
	_node_rects.clear()
	_node_techs.clear()

	var techs: Array = GameData.techs.values().filter(func(t: TechData) -> bool: return t.locked_preview == show_locked_preview)
	var max_tier := 0
	var min_branch := 0
	var max_branch := 0
	for t: TechData in techs:
		max_tier = maxi(max_tier, t.tier)
		min_branch = mini(min_branch, t.branch)
		max_branch = maxi(max_branch, t.branch)

	# Bornes [tier min, tier max] occupées par chaque ère, pour dessiner un
	# en-tête "Âge de ..." au-dessus des colonnes correspondantes — dérivées
	# des technologies qui FONT PROGRESSER vers cette ère (voir TechManager.
	# AGE_TRIGGER_TECHS, toutes alignées sur le même tier, voir data/techs/
	# *.tres) plutôt que d'un balayage du champ TechData.age (ancienne
	# approche, abandonnée avec les blocs de passage d'ère dédiés — demandé :
	# la ligne de séparation doit se placer sur les bâtiments qui font
	# passer l'ère, pas sur une bande cosmétique indépendante). Absente pour
	# l'onglet "à venir" (show_locked_preview) : ses technologies isolées
	# n'appartiennent à aucune ère réelle.
	var age_tier_range: Dictionary = {}
	if not show_locked_preview:
		var age_start_tiers: Array[int] = [0]
		for age_idx in range(1, TechManager.AGE_TRIGGER_TECHS.size()):
			var trigger_tier := -1
			for trigger_id in TechManager.AGE_TRIGGER_TECHS[age_idx]:
				var trigger: TechData = GameData.get_tech(String(trigger_id))
				if trigger != null:
					trigger_tier = trigger.tier
					break
			if trigger_tier < 0:
				break
			age_start_tiers.append(trigger_tier)
		for i in range(age_start_tiers.size()):
			var start_tier: int = age_start_tiers[i]
			var end_tier: int = (age_start_tiers[i + 1] - 1) if i + 1 < age_start_tiers.size() else max_tier
			age_tier_range[i] = Vector2i(start_tier, end_tier)

	# branch peut être négatif (buffs, au-dessus du tronc) : row_of(branch)
	# ramène tout dans [0, max_branch - min_branch] pour le placement écran,
	# branch=0 (le tronc) n'étant plus forcément la toute première rangée.
	var row_of := func(branch: int) -> int: return branch - min_branch

	custom_minimum_size = Vector2(
		MARGIN.x * 2.0 + float(max_tier + 1) * TIER_WIDTH,
		MARGIN.y * 2.0 + AGE_HEADER_HEIGHT + float(max_branch - min_branch + 1) * BRANCH_HEIGHT
	)
	_age_tier_range = age_tier_range.duplicate()
	var trunk_row: int = row_of.call(0)
	_trunk_y_range = Vector2(
		MARGIN.y + AGE_HEADER_HEIGHT + float(trunk_row) * BRANCH_HEIGHT,
		MARGIN.y + AGE_HEADER_HEIGHT + float(trunk_row) * BRANCH_HEIGHT + NODE_SIZE.y
	)

	for age_idx in age_tier_range.keys():
		var r: Vector2i = age_tier_range[age_idx]
		var header := Label.new()
		header.text = Loc.t(String(TechManager.AGE_NAMES[age_idx])) if age_idx >= 0 and age_idx < TechManager.AGE_NAMES.size() else ""
		header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		header.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
		# Police vampirique (demandé) : les noms d'ère ("Âge de la Pierre"...)
		# ne contiennent aucun chiffre, pas besoin du découpage BBCode de
		# Hud.vampiric_title_bbcode utilisé ailleurs pour les titres mixtes.
		header.add_theme_font_override("font", UiTheme.speaker_name_font())
		header.add_theme_font_size_override("font_size", 16)
		header.position = Vector2(MARGIN.x + float(r.x) * TIER_WIDTH, 0)
		header.size = Vector2(float(r.y - r.x + 1) * TIER_WIDTH - 10.0, AGE_HEADER_HEIGHT)
		add_child(header)

	for t: TechData in techs:
		var pos: Vector2 = MARGIN + Vector2(float(t.tier) * TIER_WIDTH, AGE_HEADER_HEIGHT + float(row_of.call(t.branch)) * BRANCH_HEIGHT)
		_node_rects[t.id] = Rect2(pos, NODE_SIZE)
		_node_techs[t.id] = t
		add_child(_build_node(t, pos))

	queue_redraw()


## Décalage vertical à donner au ScrollContainer parent pour que LE TRONC
## (branch = 0) soit visible dès l'ouverture/le changement d'onglet — sans
## ça, un arbre avec plus de branches de buffs au-dessus que de branches de
## bâtiments en dessous (voir rebuild) pousse le tronc hors de l'écran par
## défaut (scroll_vertical = 0 montrerait surtout des buffs, pas le tronc).
## Une petite marge au-dessus (voir HEADER_MARGIN) garde l'en-tête d'ère
## visible aussi.
func trunk_scroll_y() -> float:
	const HEADER_MARGIN := 60.0
	return maxf(0.0, _trunk_y_range.x - HEADER_MARGIN)


func _tech_category(t: TechData) -> int:
	if t.passive_type != "":
		return Category.BUFF
	if t.unlocks_building != "":
		return Category.BUILDING
	if t.bg_resource_id != "":
		return Category.EXTRACTION
	return Category.UTILITY


func _build_node(t: TechData, pos: Vector2) -> Control:
	# Bug corrigé : le cadenas (voir plus bas) ajouté comme second enfant
	# DIRECT de `panel` (un PanelContainer, donc un Container) se faisait
	# étirer sur tout le rect du panneau — un Container impose sa propre
	# taille à CHACUN de ses enfants, ignorant les ancres. `panel` reste
	# l'unique enfant du wrapper (un Control nu, qui NE fait PAS ça) ; le
	# cadenas devient un sibling de `panel` dans ce wrapper, où ses ancres
	# sont enfin respectées.
	var wrapper := Control.new()
	wrapper.position = pos
	wrapper.custom_minimum_size = NODE_SIZE
	wrapper.size = NODE_SIZE

	var category: int = _tech_category(t)

	var panel := GothicPanel.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Bordure colorée par catégorie (voir COL_CATEGORY_*) posée par-dessus le
	# fond par défaut de GothicPanel — but demandé : différencier d'un coup
	# d'œil une technologie de bâtiment (ambre), de buff (violet) ou
	# d'extraction de minerai (bleu-gris, demandé), sans toucher à la classe
	# GothicPanel elle-même (partagée par tout le jeu).
	match category:
		Category.BUILDING:
			panel.add_theme_stylebox_override("panel", UiTheme.framed_portrait_stylebox(COL_CATEGORY_BUILDING, 2))
		Category.BUFF:
			panel.add_theme_stylebox_override("panel", UiTheme.framed_portrait_stylebox(COL_CATEGORY_BUFF, 2))
		Category.EXTRACTION:
			panel.add_theme_stylebox_override("panel", UiTheme.framed_portrait_stylebox(COL_CATEGORY_EXTRACTION, 2))
		Category.UTILITY:
			panel.add_theme_stylebox_override("panel", UiTheme.framed_portrait_stylebox(COL_CATEGORY_UTILITY, 2))
	wrapper.add_child(panel)

	# Illustration du bâtiment débloqué en fond de carte (demande explicite) :
	# un TextureRect en sourdine + un voile sombre, ajoutés comme PREMIERS
	# enfants de `panel` (un PanelContainer, qui empile ses enfants dans
	# l'ordre d'ajout — celui-ci se retrouve donc sous le texte/bouton
	# ajoutés plus bas, tout en restant AU-DESSUS du fond stylé du panneau).
	# bg_resource_id (ex. minerai d'une techno d'ouvraison) prioritaire sur
	# l'illustration du bâtiment débloqué quand les deux seraient possibles
	# (voir TechData.bg_resource_id) — sinon même traitement (sourdine + voile).
	var bg_path: String = UiTheme.RESOURCE_ICONS.get(t.bg_resource_id, "") if t.bg_resource_id != "" else ""
	if bg_path == "" and category == Category.BUILDING and t.unlocks_building != "":
		var unlocked: BuildingData = GameData.get_building(t.unlocks_building)
		if unlocked != null and unlocked.sprite_path != "":
			bg_path = unlocked.sprite_path
	if bg_path != "" and ResourceLoader.exists(bg_path):
		var bg := TextureRect.new()
		bg.texture = load(bg_path)
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.modulate = Color(1, 1, 1, 0.32)
		panel.add_child(bg)
		var veil := ColorRect.new()
		veil.color = Color(0, 0, 0, 0.4)
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(veil)

	var researched: bool = TechManager.is_researched(t.id)
	var available: bool = TechManager.can_research(t.id)
	var prereqs_met: bool = TechManager.prereqs_met(t.id)

	# Lisibilité demandée : un nœud dont les prérequis ne sont pas encore
	# remplis se distingue maintenant d'un coup d'œil (assombri), plutôt que
	# de ne se signaler que par un petit cadenas en coin (facile à manquer
	# sur un arbre aussi dense).
	if t.locked_preview or (not researched and not prereqs_met):
		wrapper.modulate = Color(0.68, 0.68, 0.68, 0.85)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	panel.add_padded_child(box, 8)

	var title := Label.new()
	# Identifiant (icon_text : "Cu", "①"...) retiré du titre (demandé) — le
	# nom seul suffit, la couleur/l'illustration de la carte (voir plus haut)
	# distinguent déjà sa catégorie.
	title.text = Loc.t(t.display_name)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD
	if researched:
		title.add_theme_color_override("font_color", Color(0.6, 0.85, 0.5))
	else:
		title.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	title.add_theme_font_size_override("font_size", 13)
	box.add_child(title)

	var effect_text: String = _effect_description(t)
	if effect_text != "":
		var effect := Label.new()
		effect.text = effect_text
		effect.autowrap_mode = TextServer.AUTOWRAP_WORD
		effect.add_theme_font_size_override("font_size", 11)
		effect.add_theme_color_override("font_color", Color(0.6, 0.85, 0.5))
		box.add_child(effect)

	# Marqueur "Optionnel" demandé : un buff ne conditionne plus jamais la
	# suite de l'arbre (voir data/techs/*.tres — prerequisites retravaillés
	# pour ne plus jamais pointer vers un buff, et branch < 0 les sort
	# visuellement du tronc), ce court rappel évite au joueur de croire
	# qu'il DOIT le rechercher pour avancer. Masqué une fois recherché (le
	# statut "Recherché." ci-dessous suffit alors, redondant).
	if category == Category.BUFF and not researched:
		var tag := Label.new()
		tag.text = Loc.t("Optionnel")
		tag.add_theme_font_size_override("font_size", 10)
		tag.add_theme_color_override("font_color", COL_CATEGORY_BUFF)
		box.add_child(tag)

	if researched:
		var status := Label.new()
		status.autowrap_mode = TextServer.AUTOWRAP_WORD
		status.add_theme_font_size_override("font_size", 11)
		status.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		status.text = Loc.t("Recherché.")
		box.add_child(status)
	elif t.locked_preview:
		# Onglet "contenu à venir" (voir show_locked_preview) : jamais de
		# coût/prérequis affiché, ce serait mentir sur une disponibilité que
		# ce nœud n'aura jamais dans cette mise à jour.
		var status := Label.new()
		status.autowrap_mode = TextServer.AUTOWRAP_WORD
		status.add_theme_font_size_override("font_size", 11)
		status.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
		status.text = Loc.t("Pas encore disponible dans cette mise à jour.")
		box.add_child(status)
	else:
		# Un groupe d'alternatives ("X|Y", voir TechData.prerequisites) n'est
		# manquant que si AUCUNE de ses alternatives n'est recherchée — dans
		# ce cas il est listé comme "X ou Y" (jamais "X, Y", qui laisserait
		# croire que les deux seraient requises).
		var missing: Array[String] = []
		for prereq_id in t.prerequisites:
			var alt_ids: Array = String(prereq_id).split("|")
			var any_met := false
			for alt in alt_ids:
				if TechManager.is_researched(alt):
					any_met = true
					break
			if not any_met:
				var alt_names: Array[String] = []
				for alt in alt_ids:
					var alt_data: TechData = GameData.get_tech(alt)
					alt_names.append(Loc.t(alt_data.display_name) if alt_data != null else alt)
				missing.append(Loc.t(" ou ").join(alt_names))
		if not missing.is_empty():
			var status := Label.new()
			status.autowrap_mode = TextServer.AUTOWRAP_WORD
			status.add_theme_font_size_override("font_size", 11)
			status.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
			status.text = Loc.t("Prérequis : %s") % ", ".join(missing)
			box.add_child(status)
		# Coût toujours affiché (demandé), pas seulement une fois les
		# prérequis remplis — ressource manquante écrite en rouge (voir
		# Hud.build_cost_row) : le joueur voit d'un coup d'œil laquelle
		# bloque la recherche, plutôt qu'un simple bouton "Rechercher" grisé
		# sans détail.
		box.add_child(Hud.build_cost_row(t.cost, Loc.t("Coût : "), 11))

	if not researched and prereqs_met and not t.locked_preview:
		var btn := Button.new()
		btn.text = Loc.t("Rechercher")
		btn.disabled = not available
		# Bug corrigé (signalé) : sans ça, ce bouton pouvait recevoir le
		# focus clavier par défaut dès sa création — la ScrollContainer
		# parente (voir Hud._build_tech_panel) suit alors le contrôle
		# focalisé et faisait s'ouvrir le panneau déjà défilé vers CE
		# bouton (souvent au milieu de l'arbre) plutôt qu'au tout début,
		# à gauche, comme les autres boutons de ce jeu (voir make_close_
		# button, build_corner_nav_button...).
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(func() -> void: tech_pressed.emit(t.id))
		box.add_child(btn)
	elif not researched:
		# Prérequis manquant(s) : aucun bouton "Rechercher" (voir plus haut) —
		# un cadenas en coin, plutôt qu'un nœud qui semble juste... vide,
		# rend ce verrouillage immédiatement lisible d'un coup d'œil.
		var lock := TextureRect.new()
		lock.texture = load(Hud.ICON_LOCK)
		lock.custom_minimum_size = Vector2(22, 22)
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.anchor_left = 1.0
		lock.anchor_right = 1.0
		lock.offset_left = -26.0
		lock.offset_right = -4.0
		lock.offset_top = 4.0
		lock.offset_bottom = 26.0
		wrapper.add_child(lock)

	# Info-bulle demandée pour les technologies de BÂTIMENT uniquement (voir
	# Hud._show_tech_tooltip/_hide_tech_tooltip) : la description du
	# bâtiment qu'elle débloque, identique à celle affichée dans son propre
	# panneau, sans les stats/coûts qui n'ont pas de sens tant qu'il n'est
	# pas encore construit. Bug corrigé : connecté sur `wrapper` au départ,
	# ce signal ne se déclenchait JAMAIS — `panel` (un PanelContainer, donc
	# mouse_filter STOP par défaut) est un ENFANT de wrapper qui couvre
	# exactement le même rect et passe devant lui ; Godot arrête alors la
	# notification de survol au niveau de `panel` sans jamais la faire
	# remonter à `wrapper`, son parent. Connecté sur `panel` lui-même, qui
	# est le Control qui reçoit réellement le survol.
	if category == Category.BUILDING:
		panel.mouse_entered.connect(func() -> void: tech_hover_started.emit(t.id))
		panel.mouse_exited.connect(func() -> void: tech_hover_ended.emit())

	return wrapper


func _draw() -> void:
	# Bandeau de fond sur toute la largeur du TRONC (branch = 0, voir
	# rebuild) : demandé pour que la ligne principale de progression se
	# distingue d'un coup d'œil des branches de buffs (au-dessus) et des
	# bâtiments alternatifs parallèles (en dessous), pas seulement par la
	# position relative des cases.
	if _trunk_y_range.y > _trunk_y_range.x:
		draw_rect(Rect2(0.0, _trunk_y_range.x, size.x, _trunk_y_range.y - _trunk_y_range.x), COL_TRUNK_BAND)

	# Sépare visuellement chaque ère par un vrai trait vertical, à mi-chemin
	# entre le dernier tier d'une ère et le premier de la suivante (plutôt que
	# de ne compter que sur les en-têtes en haut de colonne).
	var sorted_ages: Array = _age_tier_range.keys()
	sorted_ages.sort()
	for i in range(sorted_ages.size() - 1):
		var r: Vector2i = _age_tier_range[sorted_ages[i]]
		var r_next: Vector2i = _age_tier_range[sorted_ages[i + 1]]
		var prev_end_x: float = MARGIN.x + float(r.y) * TIER_WIDTH + NODE_SIZE.x
		var next_start_x: float = MARGIN.x + float(r_next.x) * TIER_WIDTH
		var sep_x: float = (prev_end_x + next_start_x) / 2.0
		draw_line(Vector2(sep_x, 0.0), Vector2(sep_x, size.y), UiTheme.COL_BORDER, 2.0)

	for t: TechData in _node_techs.values():
		if not _node_rects.has(t.id):
			continue
		var to_rect: Rect2 = _node_rects[t.id]
		var to_pos := Vector2(to_rect.position.x, to_rect.position.y + to_rect.size.y / 2.0)
		for prereq_id in t.prerequisites:
			# Groupe d'alternatives ("X|Y", voir TechData.prerequisites) : un
			# trait par alternative, chacune menant au même nœud — pas de
			# marque visuelle OU/ET distincte, le texte "Prérequis : X ou Y"
			# de la carte (voir plus haut) porte déjà cette information.
			for pid in String(prereq_id).split("|"):
				if not _node_rects.has(pid):
					continue
				var from_rect: Rect2 = _node_rects[pid]
				var from_pos := Vector2(from_rect.position.x + from_rect.size.x, from_rect.position.y + from_rect.size.y / 2.0)
				var line_color: Color = UiTheme.COL_GOLD if TechManager.is_researched(pid) else Color(0.4, 0.35, 0.35, 0.7)
				var mid_x: float = (from_pos.x + to_pos.x) / 2.0
				draw_line(from_pos, Vector2(mid_x, from_pos.y), line_color, 2.0)
				draw_line(Vector2(mid_x, from_pos.y), Vector2(mid_x, to_pos.y), line_color, 2.0)
				draw_line(Vector2(mid_x, to_pos.y), to_pos, line_color, 2.0)
				# Petite pointe de flèche demandée (lisibilité) : le sens de
				# la dépendance (quel nœud déverrouille quel autre) n'était
				# sinon lisible qu'en suivant le trait des yeux sur toute sa
				# longueur. Une par alternative (voir ci-dessus), pas par
				# entrée de prerequisites — chaque trait a sa propre pointe.
				var arrow_dir := Vector2(1, 0)
				draw_line(to_pos, to_pos + arrow_dir.rotated(2.6) * 7.0, line_color, 2.0)
				draw_line(to_pos, to_pos + arrow_dir.rotated(-2.6) * 7.0, line_color, 2.0)


## Décrit ce que la technologie apporte concrètement (bonus passif et/ou
## bâtiment débloqué), affiché directement dans la case — le joueur n'a ni à
## survoler ni à ouvrir une fenêtre séparée pour savoir à quoi elle sert.
func _effect_description(t: TechData) -> String:
	var parts: Array[String] = []
	if t.passive_type != "":
		var pct: int = int(round(t.passive_value * 100.0))
		# Bug corrigé (signalé à l'audit UI) : les 3 technologies de la branche
		# Défense (tech_defense_damage/_hp/_garrison, voir data/techs/)
		# n'avaient pas d'entrée ici — la carte affichait leur passive_type
		# brut ("defense_damage_mult") au lieu d'un libellé traduit.
		var labels := {
			"production_mult": "Production", "storage_mult": "Stockage",
			"gather_mult": "Récolte", "housing_mult": "Logement",
			"troop_damage_mult": "Dégâts des troupes",
			"evolution_war": "Bonus d'évolution Guerre", "evolution_growth": "Bonus d'évolution Nature",
			"defense_damage_mult": "Dégâts de défense", "defense_hp_mult": "PV de défense",
			"defense_garrison_mult": "Efficacité de la garnison",
		}
		var label: String = String(labels.get(t.passive_type, t.passive_type))
		parts.append("+%d%% %s" % [pct, Loc.t(label)])
	if t.unlocks_building != "":
		var b: BuildingData = GameData.get_building(t.unlocks_building)
		parts.append(Loc.t("Débloque : %s") % (Loc.t(b.display_name) if b != null else t.unlocks_building))
	if TechManager.is_age_trigger(t.id):
		parts.append(Loc.t("Fait progresser vers l'ère suivante"))
	return " | ".join(parts)
