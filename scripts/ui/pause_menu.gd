class_name PauseMenu
extends CanvasLayer

## Menu pause (Échap) en jeu : reprendre, sauvegarder, paramètres, ou
## revenir au menu principal. Reste actif pendant que l'arbre est en pause
## (process_mode ALWAYS) puisque c'est lui qui doit permettre de reprendre.

signal resume_requested
signal save_requested
signal quit_to_menu_requested

var _settings: SettingsPanel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 50

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	# Fond illustré fourni (voir pour_claude/fenetres, window_vertical),
	# mêmes marges de texture que scripts/menu/new_game_setup_controller.gd
	# (374x535 natif). panel_root est un Control neutre (pas directement le
	# PanelContainer, voir UiTheme.add_top_gem_overlay) qui porte les
	# ancrages : un second enfant direct du PanelContainer y perdrait son
	# ancrage manuel.
	var panel_root := Control.new()
	panel_root.anchor_left = 0.5
	panel_root.anchor_right = 0.5
	panel_root.anchor_top = 0.5
	panel_root.anchor_bottom = 0.5
	# Largeur réduite (580 -> 480, demandé) : plus proche du ratio natif de
	# window_vertical.png (374x535, ~0.7), le panneau était nettement plus
	# large que "vertical" ne le laisserait penser.
	panel_root.offset_left = -240.0
	panel_root.offset_right = 240.0
	panel_root.offset_top = -320.0
	panel_root.offset_bottom = 320.0
	add_child(panel_root)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	# content_margin_top relevé (demandé : titre + boutons un peu plus bas).
	panel.add_theme_stylebox_override("panel", UiTheme.image_panel_stylebox(UiTheme.PANEL_TALL_TEXTURE_PATH, 80.0, 155.0, 85.0, 65.0, 60.0, 180.0, 60.0, 50.0))
	panel_root.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	# Titre centré, police vampirique (voir UiTheme.speaker_name_font, même
	# police que le titre de settings_panel.gd) — plus de croix de
	# fermeture ici (demandé) : ce menu se ferme via "Reprendre" ou Échap,
	# pas besoin d'une deuxième affordance redondante.
	var title := Label.new()
	title.text = Loc.t("PAUSE")
	var title_settings := LabelSettings.new()
	title_settings.font = UiTheme.speaker_name_font()
	title_settings.font_size = 26
	title_settings.font_color = UiTheme.COL_TEXT_GOLD
	title_settings.shadow_color = Color(0, 0, 0, 0.8)
	title_settings.shadow_size = 3
	title_settings.shadow_offset = Vector2(2, 2)
	title.label_settings = title_settings
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	# Boutons ornés partagés avec le menu principal (voir Hud.make_plate_
	# button/main_menu.gd) plutôt que les boutons de thème par défaut — les
	# deux écrans les plus "vitrine" du jeu restent visuellement cohérents.
	# Largeur réduite (320 -> 280, demandé) + SHRINK_CENTER : sans lui, un
	# Button dans un VBoxContainer s'étire par défaut sur toute la largeur de
	# la rangée (axe transversal), quelle que soit sa custom_minimum_size —
	# c'est ce qui masquait jusqu'ici tout changement de largeur.
	const BTN_WIDTH := 280.0
	var resume_btn: Button = Hud.make_plate_button("Reprendre", func() -> void: resume_requested.emit(), "res://assets/images/ui/nav_play.png", BTN_WIDTH)
	resume_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(resume_btn)

	# Retour "Partie sauvegardée !" bref sur le bouton lui-même (voir
	# _flash_button_label), pas un Label séparé sous le bouton (retiré,
	# demandé) : même vide, cette rangée fantôme doublait l'espacement avec
	# "Paramètres" par rapport aux autres boutons (deux séparations de box
	# de part et d'autre plutôt qu'une seule).
	var save_btn: Button = Hud.make_plate_button("Sauvegarder", func() -> void: pass, "", BTN_WIDTH)
	save_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	save_btn.pressed.connect(func() -> void:
		save_requested.emit()
		_flash_button_label(save_btn, "Partie sauvegardée !" if SaveManager.last_save_error == OK else "Échec de la sauvegarde")
	)
	box.add_child(save_btn)

	var settings_btn: Button = Hud.make_plate_button("Paramètres", func() -> void: _settings.visible = true, "res://assets/images/ui/nav_config.png", BTN_WIDTH)
	settings_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(settings_btn)

	var quit_btn: Button = Hud.make_plate_button("Quitter vers le menu principal", func() -> void: quit_to_menu_requested.emit(), "", BTN_WIDTH)
	quit_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(quit_btn)

	_settings = SettingsPanel.new()
	_settings.anchor_left = 0.5
	_settings.anchor_right = 0.5
	_settings.anchor_top = 0.5
	_settings.anchor_bottom = 0.5
	_settings.offset_left = -260.0
	_settings.offset_right = 260.0
	_settings.offset_top = -290.0
	_settings.offset_bottom = 290.0
	_settings.visible = false
	add_child(_settings)

	# Un CanvasLayer n'hérite pas du thème posé sur get_tree().root.theme :
	# chaque Control ajouté directement dessus doit le recevoir explicitement.
	for c in get_children():
		if c is Control:
			(c as Control).theme = UiTheme.theme


## Retour visuel bref sur le bouton lui-même (voir save_btn ci-dessus,
## même principe que new_game_setup_controller._on_copy_pressed) : son
## texte passe à `text` un instant plutôt qu'un Label de confirmation
## séparé (retiré, voir historique — il doublait l'espacement avec le
## bouton suivant). Hud.make_plate_button ne pose le texte que sur un Label
## interne (content -> label), pas sur btn.text lui-même (bouton "flat",
## sans texte natif) — d'où l'accès par index plutôt que btn.text = ....
func _flash_button_label(btn: Button, text: String) -> void:
	var content: HBoxContainer = btn.get_child(1)
	var label: Label = content.get_child(0)
	var original := label.text
	label.text = Loc.t(text)
	await get_tree().create_timer(1.5).timeout
	if is_instance_valid(label):
		label.text = original


func open() -> void:
	Sfx.play("pause_open")
	visible = true


func close() -> void:
	visible = false
	_settings.visible = false


## Bug corrigé (signalé : "le menu pause doit pouvoir être fermé avec la
## touche Échap") : Échap OUVRAIT bien ce menu (voir empire_view._unhandled_
## input/world_map_controller._unhandled_input), mais ne pouvait plus jamais
## le REFERMER — ces deux gestionnaires vivent sur la racine de la scène,
## dont process_mode reste PAUSABLE par défaut (jamais mis à ALWAYS comme
## ici) : dès que get_tree().paused passe à true à l'ouverture du menu, leur
## _unhandled_input cesse purement et simplement d'être appelé, Échap ne les
## atteint donc plus tant que le jeu reste en pause. PauseMenu, lui, tourne
## en process_mode ALWAYS (voir _ready) : capte Échap lui-même pendant qu'il
## est visible, et réutilise resume_requested — le même signal que le
## bouton "Reprendre" — pour fermer exactement de la même façon.
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		# Un niveau à la fois : si les Paramètres sont ouverts PAR-DESSUS ce
		# menu, Échap les referme d'abord (comme leur bouton "Fermer"), sans
		# reprendre la partie du même coup — sans quoi la première pression
		# fermerait les deux à la fois.
		if _settings.visible:
			_settings.visible = false
			_settings.closed.emit()
		else:
			resume_requested.emit()
		get_viewport().set_input_as_handled()
