class_name DefensePanel
extends GothicPanel

## Présentation des défenses, indépendante du contrôleur de l'Empire.
signal close_requested
var _defense_summary_label: Label
var _defense_list: VBoxContainer


func _ready() -> void:
	anchor_left = 0.0
	anchor_right = 0.0
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_left = -Hud.SIDEBAR_EDGE_BLEED
	offset_right = Hud.QUEST_PANEL_WIDTH - Hud.SIDEBAR_EDGE_BLEED
	offset_top = Hud.TOP_BAR_HEIGHT + Hud.SIDE_PANEL_TOP_GAP
	offset_bottom = -Hud.BOTTOM_BAR_HEIGHT
	visible = false
	ornate = true
	slide_edge = "left"
	super._ready()

	var box := VBoxContainer.new()
	add_padded_child(box, 34)
	box.add_child(Hud.make_panel_title_row("DÉFENSES DE LA CITÉ", func() -> void: close_requested.emit()))

	_defense_summary_label = Label.new()
	_defense_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_defense_summary_label)
	box.add_child(UiTheme.build_separator())

	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_defense_list = VBoxContainer.new()
	_defense_list.add_theme_constant_override("separation", 6)
	_defense_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_defense_list)


func refresh(buildings: Array[Building]) -> void:
	for c in _defense_list.get_children():
		c.queue_free()
	var total_damage := 0.0
	var total_hp := 0.0
	var garrisoned := 0
	var slots := 0
	for b: Building in buildings:
		total_damage += b.defense_damage()
		total_hp += b.defense_hp()
		garrisoned += b.assigned_units.size()
		slots += b.data.max_servants
	_defense_summary_label.text = Loc.t("Attaque totale : %d\nPV totaux : %d\nBâtiments défensifs : %d\nDéfenseurs postés : %d/%d") % [int(round(total_damage)), int(round(total_hp)), buildings.size(), garrisoned, slots]
	if buildings.is_empty():
		var empty_label := Label.new()
		empty_label.text = Loc.t("Aucun bâtiment défensif pour l'instant.")
		_defense_list.add_child(empty_label)
		return
	for b: Building in buildings:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var name_lbl := Label.new()
		var status: String = Loc.t(" (en construction)") if b.is_building else ""
		name_lbl.text = "%s %s (Nv.%d)%s" % [b.data.icon_text, Loc.t(b.data.display_name), b.level, status]
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		row.add_child(name_lbl)
		if b.data.damage_for_level(b.level) > 0.0:
			row.add_child(Hud.make_stat_pair(Hud.StatIconScript.Kind.SWORD, str(int(round(b.defense_damage())))))
		if b.data.hp_for_level(b.level) > 0:
			row.add_child(Hud.make_stat_pair(Hud.StatIconScript.Kind.HEART, str(int(round(b.defense_hp())))))
		if b.data.max_servants > 0:
			var garrison_lbl := Label.new()
			garrison_lbl.text = "%d/%d" % [b.assigned_units.size(), b.data.max_servants]
			row.add_child(garrison_lbl)
		_defense_list.add_child(row)

