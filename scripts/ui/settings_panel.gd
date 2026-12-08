class_name SettingsPanel
extends Control

## Panneau de paramètres réutilisable (menu principal et pause en jeu) :
## volumes Master/Musique/Effets (bus audio réels via SettingsManager) et
## plein écran.
##
## Control neutre (pas directement un PanelContainer, voir historique) :
## contient à la fois le PanelContainer habillé du cadre illustré et le
## médaillon central posé par-dessus en overlay (voir
## UiTheme.add_top_gem_overlay) — un PanelContainer force la mise en page de
## TOUS ses enfants directs, un second enfant y perdrait son ancrage manuel.

signal closed


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	custom_minimum_size = Vector2(520, 580)

	# Fond illustré fourni (voir pour_claude/fenetres, window_horizontal)
	# plutôt que GothicPanel (fond plat + fins liserés dessinés) : ce cadre
	# orné a déjà ses propres coins dorés, un second jeu de liserés par-dessus
	# aurait fait doublon.
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", UiTheme.image_panel_stylebox(UiTheme.PANEL_SETTINGS_TEXTURE_PATH, 80.0, 110.0, 78.0, 51.0, 60.0, 105.0, 58.0, 40.0))
	add_child(panel)

	# outer sépare le titre (fixe, remonté près du haut) du bloc d'options
	# (lui seul centré dans l'espace restant, voir top_spacer/bottom_spacer
	# ci-dessous) — les regrouper dans UN SEUL VBoxContainer à
	# ALIGNMENT_CENTER (voir historique) centrait aussi le titre avec eux,
	# plus bas que demandé.
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 0)
	panel.add_child(outer)

	# Titre centré horizontalement, police vampirique (voir
	# UiTheme.speaker_name_font, même police que le nom du locuteur en
	# dialogue) — remonté près du haut du cadre (petite marge, pas dans le
	# bloc d'options centré). Plus de croix de fermeture sur sa rangée
	# (déplacée en overlay, voir plus bas) : un simple Label suffit
	# désormais à le centrer horizontalement.
	var title := Label.new()
	title.text = Loc.t("PARAMÈTRES")
	var title_settings := LabelSettings.new()
	title_settings.font = UiTheme.speaker_name_font()
	title_settings.font_size = 28
	title_settings.font_color = UiTheme.COL_TEXT_GOLD
	title_settings.shadow_color = Color(0, 0, 0, 0.8)
	title_settings.shadow_size = 3
	title_settings.shadow_offset = Vector2(2, 2)
	title.label_settings = title_settings
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var title_wrap := MarginContainer.new()
	title_wrap.add_theme_constant_override("margin_top", 26)
	title_wrap.add_child(title)
	outer.add_child(title_wrap)

	# top_spacer/bottom_spacer (EXPAND_FILL) centrent verticalement box_wrap
	# dans l'espace restant sous le titre, sans toucher à la position du
	# titre lui-même. Ratios inégaux (demandé : remonter un peu les options,
	# pas le titre) : top_spacer prend moins de place que bottom_spacer, le
	# bloc d'options se retrouve donc plus haut qu'un centrage strict (1:1).
	var top_spacer := Control.new()
	top_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top_spacer.size_flags_stretch_ratio = 0.6
	outer.add_child(top_spacer)

	# Marge gauche supplémentaire (demandé) : le texte des options touchait
	# le drapé du cadre à gauche malgré le content_margin_left du fond
	# illustré (voir plus haut) — ce content_margin protège surtout la zone
	# des COINS, pas toute la hauteur du drapé qui déborde plus vers
	# l'intérieur sur les bords.
	var box_wrap := MarginContainer.new()
	box_wrap.add_theme_constant_override("margin_left", 36)
	outer.add_child(box_wrap)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box_wrap.add_child(box)

	# Remplace la croix de fermeture retirée (demandé) : un bouton "Fermer"
	# classique. Sibling de box_wrap dans `outer` (PAS un enfant de `box`,
	# voir historique) : box hérite de la marge gauche supplémentaire de
	# box_wrap (36px, voir plus haut), qui le décale par rapport au VRAI
	# centre du panneau — un CenterContainer sur toute la largeur de `outer`
	# (marges quasi symétriques du fond illustré, 60/58) le centre
	# correctement. margin_top le descend légèrement sous la ligne Langue
	# (demandé), sans dépendre de la séparation propre à `box`.
	var close_row_wrap := MarginContainer.new()
	close_row_wrap.add_theme_constant_override("margin_top", 20)
	outer.add_child(close_row_wrap)
	var close_row_center := CenterContainer.new()
	close_row_wrap.add_child(close_row_center)
	var close_row_btn := Button.new()
	close_row_btn.text = Loc.t("Fermer")
	close_row_btn.custom_minimum_size = Vector2(140, 0)
	close_row_btn.pressed.connect(func() -> void:
		visible = false
		closed.emit()
	)
	close_row_center.add_child(close_row_btn)

	var bottom_spacer := Control.new()
	bottom_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bottom_spacer.size_flags_stretch_ratio = 1.4
	outer.add_child(bottom_spacer)

	_add_slider(box, "Volume général", SettingsManager.master_volume, SettingsManager.set_master_volume)
	_add_slider(box, "Musique", SettingsManager.music_volume, SettingsManager.set_music_volume)
	_add_slider(box, "Effets sonores", SettingsManager.sfx_volume, SettingsManager.set_sfx_volume)

	# Vitesse du texte des dialogues (voir SettingsManager.text_speed/Hud._process,
	# ajouté suite à l'audit UI) : plage 0.5x-3.0x plutôt que 0-100% comme les
	# curseurs de volume ci-dessus (_add_slider ne convient pas tel quel, sa
	# mise à l'échelle est câblée pour un pourcentage 0-1) — rangée dédiée,
	# même apparence.
	var text_speed_row := HBoxContainer.new()
	text_speed_row.add_theme_constant_override("separation", 10)
	box.add_child(text_speed_row)
	var text_speed_lbl := Label.new()
	text_speed_lbl.text = Loc.t("Vitesse du texte")
	text_speed_lbl.custom_minimum_size = Vector2(140, 0)
	text_speed_row.add_child(text_speed_lbl)
	var text_speed_slider := HSlider.new()
	text_speed_slider.min_value = 50
	text_speed_slider.max_value = 300
	text_speed_slider.step = 10
	text_speed_slider.value = SettingsManager.text_speed * 100.0
	text_speed_slider.custom_minimum_size = Vector2(160, 20)
	text_speed_slider.value_changed.connect(func(v: float) -> void: SettingsManager.set_text_speed(v / 100.0))
	text_speed_row.add_child(text_speed_slider)

	# Texte + case à cocher nue (demandé), comme les lignes Résolution/Langue
	# ci-dessous — pas un CheckBox seul avec son texte intégré : CheckBox
	# hérite du StyleBox "Button" du thème (voir UiTheme._style_button), d'où
	# le bouton à bordure/pilule signalé. Les styleboxes normal/hover/pressed/
	# focus sont donc vidées ci-dessous pour ne garder que l'icône de coche.
	var fullscreen_row := HBoxContainer.new()
	fullscreen_row.add_theme_constant_override("separation", 10)
	box.add_child(fullscreen_row)
	var fullscreen_lbl := Label.new()
	fullscreen_lbl.text = Loc.t("Plein écran")
	fullscreen_lbl.custom_minimum_size = Vector2(140, 0)
	fullscreen_row.add_child(fullscreen_lbl)
	var fullscreen_check := CheckBox.new()
	fullscreen_check.button_pressed = SettingsManager.fullscreen
	fullscreen_check.toggled.connect(func(v: bool) -> void: SettingsManager.set_fullscreen(v))
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		fullscreen_check.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	fullscreen_row.add_child(fullscreen_check)

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 10)
	box.add_child(res_row)
	var res_lbl := Label.new()
	res_lbl.text = Loc.t("Résolution")
	res_lbl.custom_minimum_size = Vector2(140, 0)
	res_row.add_child(res_lbl)
	var res_option := OptionButton.new()
	for i in range(SettingsManager.AVAILABLE_RESOLUTIONS.size()):
		var r: Vector2i = SettingsManager.AVAILABLE_RESOLUTIONS[i]
		res_option.add_item("%dx%d" % [r.x, r.y], i)
		if r == SettingsManager.resolution:
			res_option.select(i)
	res_option.item_selected.connect(func(idx: int) -> void:
		SettingsManager.set_resolution(SettingsManager.AVAILABLE_RESOLUTIONS[idx])
	)
	res_row.add_child(res_option)

	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 10)
	box.add_child(lang_row)
	var lang_lbl := Label.new()
	lang_lbl.text = Loc.t("Langue")
	lang_lbl.custom_minimum_size = Vector2(140, 0)
	lang_row.add_child(lang_lbl)
	var fr_btn := Button.new()
	fr_btn.text = "Français"
	fr_btn.toggle_mode = true
	fr_btn.button_pressed = Loc.language == "fr"
	fr_btn.pressed.connect(func() -> void: _set_language("fr"))
	lang_row.add_child(fr_btn)
	var en_btn := Button.new()
	en_btn.text = "English"
	en_btn.toggle_mode = true
	en_btn.button_pressed = Loc.language == "en"
	en_btn.pressed.connect(func() -> void: _set_language("en"))
	lang_row.add_child(en_btn)



## Changer de langue recharge la scène en cours pour que tout le texte se
## reconstruise directement dans la nouvelle langue (plus simple/fiable que
## reconnecter chaque Label existant à un signal).
func _set_language(lang: String) -> void:
	if Loc.language == lang:
		return
	Loc.set_language(lang)
	get_tree().paused = false
	get_tree().reload_current_scene()


func _add_slider(parent: VBoxContainer, label_text: String, initial: float, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = Loc.t(label_text)
	lbl.custom_minimum_size = Vector2(140, 0)
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.value = initial * 100.0
	slider.custom_minimum_size = Vector2(160, 20)
	slider.value_changed.connect(func(v: float) -> void: on_change.call(v / 100.0))
	slider.drag_ended.connect(func(_changed: bool) -> void: Sfx.play("ui_confirm"))
	row.add_child(slider)
