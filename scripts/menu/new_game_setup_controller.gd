extends Node2D

## Racine de new_game_setup.tscn : page affichée entre le menu principal et
## l'Empire à la création d'une nouvelle partie. Affiche une graine de
## génération (comme dans Minecraft) — modifiable, pour qu'un joueur puisse
## coller celle d'un ami et obtenir la carte du monde identique — puis, une
## fois validée, génère la carte ENTIÈRE via WorldMapGenerator (données
## seules, aucun Node visuel), la sauvegarde, et lance la partie. La lourde
## génération de world_map_controller.gd n'a alors plus qu'à LIRE cette
## carte déjà prête plutôt qu'à la produire à la volée.

const MUSIC_PATH := "res://audio/music/blood_oath_menu.ogg"

var _seed_edit: LineEdit
var _copy_btn: Button
var _loading_screen: CanvasLayer


func _ready() -> void:
	MusicUtil.play_looping(self, MUSIC_PATH)

	var ui := CanvasLayer.new()
	add_child(ui)

	var bg := ColorRect.new()
	bg.color = UiTheme.COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(center)

	# Fond illustré fourni (voir pour_claude/fenetres, window_horizontal) —
	# mêmes marges de texture que scripts/ui/settings_panel.gd (508x441
	# natif). Pas de médaillon haut centré ici (demandé, retiré).
	var panel_root := Control.new()
	panel_root.custom_minimum_size = Vector2(520, 700)
	center.add_child(panel_root)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", UiTheme.image_panel_stylebox(UiTheme.PANEL_SETTINGS_TEXTURE_PATH, 80.0, 110.0, 78.0, 51.0, 60.0, 165.0, 58.0, 40.0))
	panel_root.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)

	# Police vampirique (voir UiTheme.speaker_name_font, même police que le
	# nom du locuteur en dialogue et le titre de settings_panel.gd).
	var title := Label.new()
	title.text = Loc.t("Graine de génération")
	var title_settings := LabelSettings.new()
	title_settings.font = UiTheme.speaker_name_font()
	title_settings.font_size = 28
	title_settings.font_color = UiTheme.COL_ACCENT_HOVER
	title_settings.shadow_color = Color(0, 0, 0, 0.8)
	title_settings.shadow_size = 3
	title_settings.shadow_offset = Vector2(2, 2)
	title.label_settings = title_settings
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	var hint := Label.new()
	hint.text = Loc.t("Cette clé détermine la Carte du monde qui sera générée. Partagez-la à un autre joueur pour qu'il obtienne exactement la même carte.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", UiTheme.COL_TEXT_DIM)
	box.add_child(hint)

	# Marge gauche/droite supplémentaire (demandé) : seule la zone de la
	# graine + les boutons doit être légèrement plus étroite que le panneau
	# (titre/indice restent à la largeur normale de box, juste au-dessus).
	var controls_wrap := MarginContainer.new()
	controls_wrap.add_theme_constant_override("margin_left", 18)
	controls_wrap.add_theme_constant_override("margin_right", 18)
	box.add_child(controls_wrap)

	var controls_box := VBoxContainer.new()
	controls_box.add_theme_constant_override("separation", 16)
	controls_wrap.add_child(controls_box)

	# Rangée graine + bouton "Copier" (demandé) : copie _seed_edit.text dans
	# le presse-papier (DisplayServer.clipboard_set), avec un retour visuel
	# bref (voir _flash_copy_feedback) plutôt qu'une confirmation silencieuse.
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	controls_box.add_child(seed_row)

	_seed_edit = LineEdit.new()
	_seed_edit.text = _random_seed_text()
	_seed_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_seed_edit.custom_minimum_size = Vector2(0, 40)
	_seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_row.add_child(_seed_edit)

	_copy_btn = Button.new()
	_copy_btn.text = Loc.t("Copier")
	_copy_btn.custom_minimum_size = Vector2(0, 40)
	_copy_btn.pressed.connect(_on_copy_pressed)
	seed_row.add_child(_copy_btn)

	var reroll_btn := Button.new()
	reroll_btn.text = Loc.t("Régénérer")
	reroll_btn.pressed.connect(func() -> void: _seed_edit.text = _random_seed_text())
	controls_box.add_child(reroll_btn)

	var validate_btn := Button.new()
	validate_btn.text = Loc.t("Valider")
	validate_btn.custom_minimum_size = Vector2(0, 46)
	validate_btn.pressed.connect(_on_validate_pressed)
	controls_box.add_child(validate_btn)

	var back_btn := Button.new()
	back_btn.text = Loc.t("Retour")
	# Retour au choix de l'emplacement (voir save_slots_controller.gd), pas
	# directement au menu principal : cette page n'est atteinte QUE depuis ce
	# choix désormais (voir main_menu._on_new_game), "Retour" doit donc y
	# ramener plutôt que sauter une étape en arrière.
	back_btn.pressed.connect(func() -> void:
		SaveSlotsController.mode = "new"
		Fx.goto_scene("res://scenes/save_slots.tscn")
	)
	controls_box.add_child(back_btn)

	# Un CanvasLayer n'hérite pas du thème posé sur get_tree().root.theme :
	# chaque Control ajouté directement dessus doit le recevoir explicitement.
	for c in ui.get_children():
		if c is Control:
			(c as Control).theme = UiTheme.theme


func _random_seed_text() -> String:
	return str(randi())


## Retour visuel bref (voir PauseMenu._flash_button_label, même principe) :
## le texte du bouton passe à "Copié !" un instant plutôt qu'une
## confirmation silencieuse, facile à manquer pour une simple copie
## presse-papier.
func _on_copy_pressed() -> void:
	DisplayServer.clipboard_set(_seed_edit.text)
	_copy_btn.text = Loc.t("Copié !")
	await get_tree().create_timer(1.2).timeout
	if is_instance_valid(_copy_btn):
		_copy_btn.text = Loc.t("Copier")


func _on_validate_pressed() -> void:
	var seed_value: int = WorldMapGenerator.seed_from_text(_seed_edit.text)

	# Repart réellement de zéro : c'est ici, la validation de la graine,
	# qui marque le vrai début d'une nouvelle partie (voir main_menu.gd,
	# qui ne fait plus que naviguer jusqu'à cette page sans rien effacer,
	# au cas où le joueur revienne en arrière sans valider).
	SessionLog.record("new_game", {"seed": seed_value})
	if not SaveManager.delete_save():
		return
	ResourceManager.reset()
	QuestManager.reset()
	ArmyManager.reset()
	TechManager.reset()
	GuildManager.reset()
	TimeManager.reset()
	WeatherManager.reset()

	_show_loading_screen()
	await get_tree().process_frame
	await get_tree().process_frame

	var map_data: Dictionary = WorldMapGenerator.generate(seed_value)
	if not SaveManager.save_world_map(map_data):
		_loading_screen.queue_free()
		return

	Fx.goto_scene("res://scenes/main.tscn")


func _show_loading_screen() -> void:
	_loading_screen = CanvasLayer.new()
	_loading_screen.layer = 100
	add_child(_loading_screen)
	var dim := ColorRect.new()
	dim.color = UiTheme.COL_BG
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading_screen.add_child(dim)
	var label := Label.new()
	label.text = Loc.t("Génération de la Carte du monde...")
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", UiTheme.COL_TEXT_GOLD)
	label.theme = UiTheme.theme
	_loading_screen.add_child(label)
