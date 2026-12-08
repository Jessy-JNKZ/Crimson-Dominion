class_name UnitInfoWindow
extends CanvasLayer

## Fiche d'unité complète (portrait, description, statistiques de combat,
## coûts/déblocage, synergies de troupe) — ouverte au CLIC sur le portrait
## d'une unité (voir Hud.make_unit_portrait, paramètre `clickable`), plutôt
## qu'une info-bulle au survol : demandé, "si il y a beaucoup d'information,
## au lieu de faire une popin... cela ouvre une fenêtre avec les infos".
## Autonome (aucune scène .tscn, instanciée à la demande puis détruite à la
## fermeture) pour rester appelable depuis n'importe quel écran — Hud,
## WorldMapController, et plus tard le mini-jeu d'assaut — sans dépendre
## d'une instance déjà présente dans la scène courante.

const PANEL_WIDTH := 560.0
const PANEL_HEIGHT := 620.0
## Même marge que toutes les autres grandes side bar "ornate" du jeu
## (Population/Bâtiment/Sangs/Ressources/Journal/Arbre technologique — voir
## chaque _build_xxx_panel de ce fichier) : signalé, cette fenêtre tranchait
## avec leur direction artistique (coins illustrés + bandeau doré) en restant
## sur le cadre nu réservé aux petits popups/tooltips.
const CONTENT_MARGIN := 34
## Marge supplémentaire réservée à DROITE seulement, en plus de CONTENT_MARGIN
## ci-dessus : signalé, l'ascenseur de la ScrollContainer se dessinait
## directement par-dessus les valeurs numériques alignées à droite de chaque
## ligne de statistique (aucun autre panneau du jeu n'aligne du texte aussi
## près du bord droit défilable).
const SCROLLBAR_CLEARANCE := 14


static func show_for(unit_data: UnitData, display_layer: int = 60) -> void:
	if unit_data == null:
		return
	var win := UnitInfoWindow.new()
	win.layer = display_layer
	win.process_mode = Node.PROCESS_MODE_ALWAYS
	# Différé (voir l'erreur "Parent node is busy setting up children" déjà
	# rencontrée ailleurs dans ce projet) : cette fenêtre peut être ouverte
	# depuis un gui_input déclenché pendant que l'arbre est lui-même en train
	# de se construire/rafraîchir (ex. juste après un _refresh_building_panel).
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(win)
	win.call_deferred("_build", unit_data)


## Les groupes ennemis du mini-jeu n'ont pas de UnitData individuel : leurs
## portraits représentent une formation entière. Afficher les renseignements
## tactiques connus sans inventer des statistiques d'unité.
static func show_enemy_group(group: Dictionary, display_layer: int = 60) -> void:
	var win := UnitInfoWindow.new()
	win.layer = display_layer
	win.process_mode = Node.PROCESS_MODE_ALWAYS
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(win)
	win.call_deferred("_build_enemy_group", group.duplicate(true))


func _build_enemy_group(group: Dictionary) -> void:
	Sfx.play("ui_open")
	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.55)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			queue_free()
	)
	add_child(backdrop)
	var panel := GothicPanel.new()
	panel.ornate = true
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -PANEL_WIDTH / 2.0
	panel.offset_right = PANEL_WIDTH / 2.0
	panel.offset_top = -210.0
	panel.offset_bottom = 210.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_padded_child(box, CONTENT_MARGIN)
	box.add_child(Hud.make_panel_title_row(String(group.get("name", "Ennemi")), func() -> void: queue_free()))
	var info := Label.new()
	info.text = Loc.t("Formation ennemie")
	info.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	box.add_child(info)
	var traits: Array[String] = []
	for tag: String in group.get("tags", []):
		traits.append(Loc.t(String(CombatTactics.UNIT_TRAIT_LABELS.get(tag, tag))))
	var traits_label := Label.new()
	traits_label.text = Loc.t("Traits tactiques : %s") % ", ".join(traits)
	traits_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(traits_label)
	var strength := Label.new()
	strength.text = Loc.t("Force restante : %d %%") % int(round(float(group.get("remaining", 1.0)) * 100.0))
	box.add_child(strength)


func _build(unit_data: UnitData) -> void:
	Sfx.play("ui_open")
	var backdrop := ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.55)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			queue_free()
	)
	add_child(backdrop)

	var panel := GothicPanel.new()
	panel.ornate = true
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -PANEL_WIDTH / 2.0
	panel.offset_right = PANEL_WIDTH / 2.0
	panel.offset_top = -PANEL_HEIGHT / 2.0
	panel.offset_bottom = PANEL_HEIGHT / 2.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_padded_child(scroll, CONTENT_MARGIN)

	# Marge interne supplémentaire à droite (voir SCROLLBAR_CLEARANCE) : entre
	# le contenu défilable et l'ascenseur lui-même, en plus de CONTENT_MARGIN
	# déjà posé par add_padded_child ci-dessus.
	var scroll_margin := MarginContainer.new()
	scroll_margin.add_theme_constant_override("margin_right", SCROLLBAR_CLEARANCE)
	# Bug corrigé (signalé, "le conteneur des infos n'est pas assez large") :
	# sans ce flag, une ScrollContainer ne force PAS son enfant à occuper toute
	# la largeur disponible quand le défilement horizontal est désactivé — il
	# ne reçoit que sa largeur minimale naturelle (ici ~230px, celle de
	# l'en-tête), laissant tout le reste du panneau vide à droite et forçant
	# la ligne de résumé (PV/DPS/Défense) à retomber à la ligne inutilement.
	scroll_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(scroll_margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_margin.add_child(box)

	box.add_child(Hud.make_panel_title_row(unit_data.display_name, func() -> void: queue_free()))

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	box.add_child(header)
	header.add_child(Hud.make_unit_portrait(unit_data, 84.0))

	var header_col := VBoxContainer.new()
	header_col.add_theme_constant_override("separation", 2)
	header_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(header_col)

	var class_label := Label.new()
	class_label.text = "%s · %s" % [Loc.t(unit_data.unit_class), Loc.t("Volante") if unit_data.is_flying else Loc.t("Terrestre")]
	class_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	class_label.add_theme_font_size_override("font_size", 15)
	header_col.add_child(class_label)
	var trait_label := Label.new()
	trait_label.text = Loc.t("Traits tactiques : %s") % ", ".join(CombatTactics.unit_trait_names(unit_data))
	trait_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	trait_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	header_col.add_child(trait_label)

	var dps: float = float(unit_data.damage) * TechManager.troop_damage_multiplier() / unit_data.attack_interval if unit_data.attack_interval > 0.0 else 0.0
	var summary := Label.new()
	summary.text = Loc.t("%d PV  ·  %.1f DPS  ·  %d Défense") % [unit_data.hp, dps, unit_data.defense]
	summary.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD
	header_col.add_child(summary)

	if unit_data.description != "":
		var desc := Label.new()
		desc.text = Loc.t(unit_data.description)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD
		desc.add_theme_color_override("font_color", UiTheme.COL_TEXT)
		box.add_child(desc)

	box.add_child(HSeparator.new())
	box.add_child(_section_title("Statistiques de combat"))
	box.add_child(_stat_row("Points de vie", str(unit_data.hp)))
	box.add_child(_stat_row("Attaque", Loc.t("%d (toutes les %.1fs)") % [unit_data.damage, unit_data.attack_interval]))
	box.add_child(_stat_row("Dégâts par seconde", "%.1f" % dps))
	box.add_child(_stat_row("Défense", str(unit_data.defense)))
	box.add_child(_stat_row("Portée d'attaque", "%.0f" % unit_data.attack_range))
	box.add_child(_stat_row("Vitesse de déplacement", "%.0f" % unit_data.move_speed))
	box.add_child(_stat_row("Place de logement", str(unit_data.housing_space)))

	box.add_child(HSeparator.new())
	box.add_child(_section_title("Exhumation"))
	box.add_child(_stat_row("Temps d'exhumation", Loc.t("%ds") % int(round(unit_data.train_seconds))))
	box.add_child(Hud.build_icon_cost_row(ArmyManager.train_cost(unit_data), 16.0, 10))

	var unlock_label := Label.new()
	unlock_label.text = _unlock_text(unit_data)
	unlock_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	unlock_label.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	unlock_label.add_theme_font_size_override("font_size", 12)
	box.add_child(unlock_label)

	var synergy_text := _synergy_text(unit_data)
	if synergy_text != "":
		box.add_child(HSeparator.new())
		box.add_child(_section_title("Synergies de troupe"))
		var syn_label := Label.new()
		syn_label.text = synergy_text
		syn_label.autowrap_mode = TextServer.AUTOWRAP_WORD
		syn_label.add_theme_font_size_override("font_size", 12)
		box.add_child(syn_label)


func _section_title(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = Loc.t(text)
	lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	lbl.add_theme_font_size_override("font_size", 14)
	return lbl


func _stat_row(label_text: String, value_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = Loc.t(label_text)
	lbl.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var val := Label.new()
	val.text = value_text
	val.add_theme_color_override("font_color", UiTheme.COL_TEXT)
	row.add_child(val)
	return row


func _unlock_text(unit_data: UnitData) -> String:
	var lines: Array[String] = []
	if unit_data.trained_by != "":
		var b: BuildingData = GameData.get_building(unit_data.trained_by)
		if b != null:
			lines.append(Loc.t("Exhumée depuis : %s") % Loc.t(b.display_name))
	if unit_data.unlock_tech != "":
		var t: TechData = GameData.get_tech(unit_data.unlock_tech)
		lines.append(Loc.t("Nécessite la technologie : %s") % (Loc.t(t.display_name) if t != null else unit_data.unlock_tech))
	if unit_data.unlock_flag != "":
		lines.append(Loc.t("Débloquée par un événement spécifique du monde."))
	if lines.is_empty():
		lines.append(Loc.t("Disponible dès le début de la partie."))
	return "\n".join(lines)


func _synergy_text(unit_data: UnitData) -> String:
	var parts: Array[String] = []
	if not unit_data.synergy_bonus_unit_ids.is_empty():
		var names: Array[String] = []
		for id in unit_data.synergy_bonus_unit_ids:
			var u: UnitData = GameData.get_unit(String(id))
			names.append(Loc.t(u.display_name) if u != null else String(id))
		parts.append(Loc.t("+%d%% de dégâts si accompagnée de : %s") % [int(round(unit_data.synergy_bonus_mult * 100.0)), ", ".join(names)])
	if not unit_data.synergy_penalty_unit_ids.is_empty():
		var names2: Array[String] = []
		for id in unit_data.synergy_penalty_unit_ids:
			var u2: UnitData = GameData.get_unit(String(id))
			names2.append(Loc.t(u2.display_name) if u2 != null else String(id))
		parts.append(Loc.t("-%d%% de dégâts si accompagnée de : %s") % [int(round(unit_data.synergy_penalty_mult * 100.0)), ", ".join(names2)])
	return "\n".join(parts)
